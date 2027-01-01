package com.vyxorix.vynl

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

internal class LocalAudioBridge(
    private val activity: Activity,
) {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor: ExecutorService = Executors.newSingleThreadExecutor()
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingArtworkResult: MethodChannel.Result? = null
    private var pendingLrcResult: MethodChannel.Result? = null
    private var pendingBackupSaveResult: MethodChannel.Result? = null
    private var pendingBackupSaveContent: String? = null
    private var pendingBackupPickResult: MethodChannel.Result? = null
    private var pendingBinarySaveResult: MethodChannel.Result? = null
    private var pendingBinarySaveBytes: ByteArray? = null
    private var pendingBinarySaveName: String? = null

    fun onMethodCall(
        call: MethodCall,
        result: MethodChannel.Result,
    ) {
        when (call.method) {
            "checkPermission" -> result.success(evaluatePermissionStatus())
            "requestPermission" -> handleRequestPermission(result)
            "requestNotificationPermission" -> {
                requestNotificationPermissionIfNeeded()
                result.success(true)
            }
            "openAppSettings" -> result.success(openApplicationSettings())
            "pickPlaylistArtwork" -> handlePickPlaylistArtwork(result)
            "pickLrcFile" -> handlePickLrcFile(result)
            "saveBackupFile" -> {
                val fileName = call.argument<String>("fileName") ?: "vynl_backup.json"
                val content = call.argument<String>("content").orEmpty()
                handleSaveBackupFile(fileName, content, result)
            }
            "pickBackupFile" -> handlePickBackupFile(result)
            "saveBinaryFile" -> {
                val fileName = call.argument<String>("fileName") ?: "vynl-recap.png"
                val mimeType = call.argument<String>("mimeType") ?: "image/png"
                val bytes = call.argument<ByteArray>("bytes")
                if (bytes == null || bytes.isEmpty()) {
                    result.error("INVALID_DATA", "No bytes to save", null)
                } else {
                    handleSaveBinaryFile(fileName, mimeType, bytes, result)
                }
            }
            "getAudioInfo" -> {
                val contentUri = call.argument<String>("contentUri")
                val filePath = call.argument<String>("filePath")
                runInBackground(result) { readAudioTechnicalInfo(contentUri, filePath) }
            }
            "getNetworkStatus" -> result.success(evaluateNetworkStatus())
            "getStorageInfo" -> {
                val downloadDir = call.argument<String>("downloadDir")
                runInBackground(result) { collectStorageInfo(downloadDir) }
            }
            "clearArtworkCache" -> runInBackground(result) { clearArtworkCacheDir() }
            "clearPartialDownloads" -> {
                runInBackground(result) { clearPartialDownloadFiles() }
            }
            "computeFileSha256" -> {
                val filePath = call.argument<String>("filePath")
                runInBackground(result) { computeFileSha256Hex(filePath) }
            }
            "deleteManagedFile" -> {
                val filePath = call.argument<String>("filePath")
                val allowedRoots = call.argument<List<String>>("allowedRoots").orEmpty()
                runInBackground(result) { deleteFileIfWithinRoots(filePath, allowedRoots) }
            }
            "scanMediaInventory" -> {
                val minDurationMs = (call.argument<Number>("minDurationMs")?.toLong()) ?: 5000L
                runInBackground(result) {
                    queryMediaInventory(minDurationMs)
                }
            }
            "extractMetadataBatch" -> {
                val items = call.argument<List<Map<String, Any?>>>("items").orEmpty()
                runInBackground(result) {
                    extractMetadataForBatch(items)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun requiredAudioPermission(): String {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
    }

    private fun evaluatePermissionStatus(): String {
        val permission = requiredAudioPermission()
        val granted =
            ContextCompat.checkSelfPermission(activity, permission) ==
                PackageManager.PERMISSION_GRANTED
        if (granted) {
            return STATUS_GRANTED
        }

        val prefs = activity.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val hasAskedBefore = prefs.getBoolean(KEY_ASKED_PERMISSION, false)
        if (!hasAskedBefore) {
            return STATUS_DENIED
        }

        val canShowRationale = ActivityCompat.shouldShowRequestPermissionRationale(
            activity,
            permission,
        )
        return if (canShowRationale) STATUS_DENIED else STATUS_PERMANENTLY_DENIED
    }

    private fun handleRequestPermission(result: MethodChannel.Result) {
        val permission = requiredAudioPermission()
        val granted =
            ContextCompat.checkSelfPermission(activity, permission) ==
                PackageManager.PERMISSION_GRANTED
        if (granted) {
            result.success(STATUS_GRANTED)
            return
        }

        if (pendingPermissionResult != null) {
            result.error("PERMISSION_IN_PROGRESS", "Permission request already active", null)
            return
        }

        activity
            .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putBoolean(KEY_ASKED_PERMISSION, true)
            .apply()

        pendingPermissionResult = result
        ActivityCompat.requestPermissions(activity, arrayOf(permission), REQUEST_CODE_AUDIO)
    }

    fun handlePermissionResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != REQUEST_CODE_AUDIO) {
            return false
        }

        val pending = pendingPermissionResult ?: return true
        pendingPermissionResult = null

        val granted =
            grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        if (granted) {
            pending.success(STATUS_GRANTED)
            return true
        }

        val permission =
            permissions.firstOrNull() ?: requiredAudioPermission()
        val showRationale =
            ActivityCompat.shouldShowRequestPermissionRationale(activity, permission)
        pending.success(if (showRationale) STATUS_DENIED else STATUS_PERMANENTLY_DENIED)
        return true
    }

    private fun requestNotificationPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            return
        }
        val permission = Manifest.permission.POST_NOTIFICATIONS
        val granted =
            ContextCompat.checkSelfPermission(activity, permission) ==
                PackageManager.PERMISSION_GRANTED
        if (granted) {
            return
        }
        val prefs = activity.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (prefs.getBoolean(KEY_ASKED_NOTIFICATIONS, false)) {
            return
        }
        prefs.edit().putBoolean(KEY_ASKED_NOTIFICATIONS, true).apply()
        ActivityCompat.requestPermissions(
            activity,
            arrayOf(permission),
            REQUEST_CODE_NOTIFICATIONS,
        )
    }

    private fun openApplicationSettings(): Boolean {
        return try {
            val intent =
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.fromParts("package", activity.packageName, null),
                )
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            activity.startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun <T> runInBackground(
        result: MethodChannel.Result,
        task: () -> T,
    ) {
        executor.execute {
            try {
                val output = task()
                mainHandler.post { result.success(output) }
            } catch (sec: SecurityException) {
                mainHandler.post {
                    result.error("PERMISSION_DENIED", sec.message, null)
                }
            } catch (e: Exception) {
                mainHandler.post {
                    result.error("SCAN_ERROR", e.message ?: "Local audio scan failed", null)
                }
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun queryMediaInventory(minDurationMs: Long): List<Map<String, Any?>> {
        val resolver = activity.applicationContext.contentResolver
        val projection = buildList {
            add(MediaStore.Audio.Media._ID)
            add(MediaStore.Audio.Media.DATA)
            add(MediaStore.Audio.Media.DISPLAY_NAME)
            add(MediaStore.Audio.Media.TITLE)
            add(MediaStore.Audio.Media.ARTIST)
            add(MediaStore.Audio.Media.ALBUM)
            add(MediaStore.Audio.Media.ALBUM_ID)
            add(MediaStore.Audio.Media.DURATION)
            add(MediaStore.Audio.Media.TRACK)
            add(MediaStore.Audio.Media.DATE_ADDED)
            add(MediaStore.Audio.Media.DATE_MODIFIED)
            add(MediaStore.Audio.Media.SIZE)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                add(MediaStore.Audio.Media.RELATIVE_PATH)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                add(MediaStore.Audio.Media.GENRE)
            }
        }.toTypedArray()

        val selection =
            "${MediaStore.Audio.Media.IS_MUSIC} != 0 AND ${MediaStore.Audio.Media.DURATION} >= ?"
        val selectionArgs = arrayOf(minDurationMs.toString())
        val sortOrder = "${MediaStore.Audio.Media.DATE_MODIFIED} DESC"

        val items = ArrayList<Map<String, Any?>>()
        resolver.query(
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
            projection,
            selection,
            selectionArgs,
            sortOrder,
        )?.use { cursor ->
            val idIdx = cursor.getColumnIndex(MediaStore.Audio.Media._ID)
            val dataIdx = cursor.getColumnIndex(MediaStore.Audio.Media.DATA)
            val nameIdx = cursor.getColumnIndex(MediaStore.Audio.Media.DISPLAY_NAME)
            val titleIdx = cursor.getColumnIndex(MediaStore.Audio.Media.TITLE)
            val artistIdx = cursor.getColumnIndex(MediaStore.Audio.Media.ARTIST)
            val albumIdx = cursor.getColumnIndex(MediaStore.Audio.Media.ALBUM)
            val albumIdIdx = cursor.getColumnIndex(MediaStore.Audio.Media.ALBUM_ID)
            val durationIdx = cursor.getColumnIndex(MediaStore.Audio.Media.DURATION)
            val trackIdx = cursor.getColumnIndex(MediaStore.Audio.Media.TRACK)
            val addedIdx = cursor.getColumnIndex(MediaStore.Audio.Media.DATE_ADDED)
            val modifiedIdx = cursor.getColumnIndex(MediaStore.Audio.Media.DATE_MODIFIED)
            val sizeIdx = cursor.getColumnIndex(MediaStore.Audio.Media.SIZE)
            val relPathIdx =
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    cursor.getColumnIndex(MediaStore.Audio.Media.RELATIVE_PATH)
                } else {
                    -1
                }
            val genreIdx =
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    cursor.getColumnIndex(MediaStore.Audio.Media.GENRE)
                } else {
                    -1
                }

            while (cursor.moveToNext()) {
                val id = if (idIdx >= 0) cursor.getLong(idIdx) else -1L
                if (id < 0L) continue

                val contentUri =
                    Uri.withAppendedPath(
                        MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                        id.toString(),
                    ).toString()

                val rawData = if (dataIdx >= 0) cursor.getString(dataIdx) else null
                val displayName = if (nameIdx >= 0) cursor.getString(nameIdx) else null
                val relPath = if (relPathIdx >= 0) cursor.getString(relPathIdx) else null
                val filePath =
                    when {
                        !rawData.isNullOrBlank() -> rawData
                        !relPath.isNullOrBlank() && !displayName.isNullOrBlank() ->
                            "/$relPath$displayName".replace("//", "/")
                        else -> contentUri
                    }

                val folderPath = extractParentFolder(filePath)
                val rawTrack = if (trackIdx >= 0) cursor.getInt(trackIdx) else 0
                val trackNumber =
                    if (rawTrack > 0) {
                        val normalized = rawTrack % 1000
                        if (normalized > 0) normalized else null
                    } else {
                        null
                    }

                val dateAddedSec = if (addedIdx >= 0) cursor.getLong(addedIdx) else 0L
                val dateModifiedSec = if (modifiedIdx >= 0) cursor.getLong(modifiedIdx) else 0L

                items.add(
                    mapOf(
                        "mediaStoreId" to id,
                        "contentUri" to contentUri,
                        "filePath" to filePath,
                        "folderPath" to folderPath,
                        "title" to if (titleIdx >= 0) cursor.getString(titleIdx) else null,
                        "artist" to if (artistIdx >= 0) cursor.getString(artistIdx) else null,
                        "album" to if (albumIdx >= 0) cursor.getString(albumIdx) else null,
                        "albumId" to if (albumIdIdx >= 0) cursor.getLong(albumIdIdx) else null,
                        "durationMs" to if (durationIdx >= 0) cursor.getLong(durationIdx) else 0L,
                        "trackNumber" to trackNumber,
                        "genre" to if (genreIdx >= 0) cursor.getString(genreIdx) else null,
                        "dateAddedMs" to dateAddedSec * 1000L,
                        "dateModifiedMs" to dateModifiedSec * 1000L,
                        "fileSizeBytes" to if (sizeIdx >= 0) cursor.getLong(sizeIdx) else 0L,
                    ),
                )
            }
        }
        return items
    }

    private fun extractMetadataForBatch(
        items: List<Map<String, Any?>>,
    ): List<Map<String, Any?>> {
        val context = activity.applicationContext
        val artworkDir = File(context.cacheDir, ARTWORK_CACHE_DIR).apply {
            if (!exists()) mkdirs()
        }

        val enriched = ArrayList<Map<String, Any?>>(items.size)
        for (item in items) {
            val contentUri = item["contentUri"] as? String
            val filePath = item["filePath"] as? String

            var title: String? = null
            var artist: String? = null
            var album: String? = null
            var durationMs: Long? = null
            var trackNumber: Int? = null
            var genre: String? = null
            var artworkPath: String? = null

            val retriever = MediaMetadataRetriever()
            try {
                val opened = setRetrieverSource(context, retriever, contentUri, filePath)
                if (opened) {
                    title = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_TITLE)
                    artist =
                        retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ARTIST)
                            ?: retriever.extractMetadata(
                                MediaMetadataRetriever.METADATA_KEY_ALBUMARTIST,
                            )
                    album = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ALBUM)
                    durationMs =
                        retriever
                            .extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                            ?.toLongOrNull()
                    trackNumber = parseTrackNumber(
                        retriever.extractMetadata(
                            MediaMetadataRetriever.METADATA_KEY_CD_TRACK_NUMBER,
                        ),
                    )
                    genre = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_GENRE)

                    val embeddedBytes = retriever.embeddedPicture
                    if (embeddedBytes != null && embeddedBytes.isNotEmpty()) {
                        artworkPath = cacheArtworkBytes(artworkDir, embeddedBytes)
                    } else {
                        artworkPath = findSidecarFolderArtwork(artworkDir, filePath)
                    }
                }
            } catch (_: Exception) {
                // Safely ignore malformed or inaccessible audio tags.
            } finally {
                try {
                    retriever.release()
                } catch (_: Exception) {
                }
            }

            enriched.add(
                mapOf(
                    "filePath" to filePath,
                    "title" to title,
                    "artist" to artist,
                    "album" to album,
                    "durationMs" to durationMs,
                    "trackNumber" to trackNumber,
                    "genre" to genre,
                    "artworkPath" to artworkPath,
                ),
            )
        }
        return enriched
    }

    private fun setRetrieverSource(
        context: Context,
        retriever: MediaMetadataRetriever,
        contentUri: String?,
        filePath: String?,
    ): Boolean {
        if (!contentUri.isNullOrBlank()) {
            try {
                retriever.setDataSource(context, Uri.parse(contentUri))
                return true
            } catch (_: Exception) {
            }
        }
        if (!filePath.isNullOrBlank() && File(filePath).exists()) {
            try {
                retriever.setDataSource(filePath)
                return true
            } catch (_: Exception) {
            }
        }
        return false
    }

    private fun findSidecarFolderArtwork(
        artworkDir: File,
        filePath: String?,
    ): String? {
        if (filePath.isNullOrBlank()) return null
        val parent = File(filePath).parentFile ?: return null
        if (!parent.exists() || !parent.isDirectory) return null
        val candidates =
            arrayOf(
                "cover.jpg",
                "folder.jpg",
                "front.jpg",
                "album.jpg",
                "cover.png",
                "folder.png",
            )
        for (name in candidates) {
            val file = File(parent, name)
            if (file.exists() && file.isFile && file.length() in 1L..(4L * 1024L * 1024L)) {
                try {
                    return cacheArtworkBytes(artworkDir, file.readBytes())
                } catch (_: Exception) {
                }
            }
        }
        return null
    }

    private fun cacheArtworkBytes(
        artworkDir: File,
        bytes: ByteArray,
    ): String? {
        return try {
            val hash = sha256Hex(bytes)
            val target = File(artworkDir, "$hash.jpg")
            if (target.exists() && target.length() > 0L) {
                return target.absolutePath
            }

            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) {
                return null
            }

            val sampleSize = computeInSampleSize(bounds.outWidth, bounds.outHeight, MAX_ARTWORK_PX)
            val decodeOpts = BitmapFactory.Options().apply { inSampleSize = sampleSize }
            val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, decodeOpts)
                ?: return null
            try {
                FileOutputStream(target).use { out ->
                    bitmap.compress(Bitmap.CompressFormat.JPEG, 88, out)
                }
            } finally {
                bitmap.recycle()
            }
            target.absolutePath
        } catch (_: Exception) {
            null
        }
    }

    private fun computeInSampleSize(
        width: Int,
        height: Int,
        maxDimension: Int,
    ): Int {
        var sample = 1
        while (width / sample > maxDimension * 2 || height / sample > maxDimension * 2) {
            sample *= 2
        }
        return sample
    }

    private fun sha256Hex(bytes: ByteArray): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(bytes)
        return digest.joinToString("") { "%02x".format(it) }
    }

    private fun parseTrackNumber(raw: String?): Int? {
        if (raw.isNullOrBlank()) return null
        val beforeSlash = raw.trim().substringBefore('/').trim()
        val parsed = beforeSlash.toIntOrNull() ?: return null
        return if (parsed > 0) parsed else null
    }

    private fun extractParentFolder(filePath: String): String {
        val file = File(filePath)
        val parent = file.parent
        return if (!parent.isNullOrBlank()) parent else "/"
    }

    private fun handlePickPlaylistArtwork(result: MethodChannel.Result) {
        if (pendingArtworkResult != null) {
            result.error("PICKER_IN_PROGRESS", "Artwork picker already active", null)
            return
        }
        try {
            pendingArtworkResult = result
            val intent =
                Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "image/*"
                }
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQUEST_CODE_ARTWORK_PICKER)
        } catch (e: Exception) {
            pendingArtworkResult = null
            result.error("PICKER_ERROR", e.message ?: "Unable to open image picker", null)
        }
    }

    private fun handlePickLrcFile(result: MethodChannel.Result) {
        if (pendingLrcResult != null) {
            result.error("PICKER_IN_PROGRESS", "Lyrics picker already active", null)
            return
        }
        try {
            pendingLrcResult = result
            val intent =
                Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "*/*"
                    putExtra(
                        Intent.EXTRA_MIME_TYPES,
                        arrayOf("text/plain", "application/octet-stream", "*/*"),
                    )
                }
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQUEST_CODE_LRC_PICKER)
        } catch (e: Exception) {
            pendingLrcResult = null
            result.error("PICKER_ERROR", e.message ?: "Unable to open file picker", null)
        }
    }

    private fun handleSaveBackupFile(
        fileName: String,
        content: String,
        result: MethodChannel.Result,
    ) {
        if (pendingBackupSaveResult != null) {
            result.error("PICKER_IN_PROGRESS", "Backup save already active", null)
            return
        }
        try {
            pendingBackupSaveResult = result
            pendingBackupSaveContent = content
            val intent =
                Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "application/octet-stream"
                    putExtra(Intent.EXTRA_TITLE, fileName)
                }
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQUEST_CODE_BACKUP_SAVE)
        } catch (e: Exception) {
            pendingBackupSaveResult = null
            pendingBackupSaveContent = null
            result.error("BACKUP_ERROR", e.message ?: "Unable to save backup", null)
        }
    }

    private fun handleSaveBinaryFile(
        fileName: String,
        mimeType: String,
        bytes: ByteArray,
        result: MethodChannel.Result,
    ) {
        if (pendingBinarySaveResult != null) {
            result.error("PICKER_IN_PROGRESS", "Save picker already active", null)
            return
        }
        try {
            pendingBinarySaveResult = result
            pendingBinarySaveBytes = bytes
            pendingBinarySaveName = fileName
            val intent =
                Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = mimeType
                    putExtra(Intent.EXTRA_TITLE, fileName)
                }
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQUEST_CODE_BINARY_SAVE)
        } catch (e: Exception) {
            pendingBinarySaveResult = null
            pendingBinarySaveBytes = null
            pendingBinarySaveName = null
            result.error("SAVE_ERROR", e.message ?: "Unable to save file", null)
        }
    }

    private fun handlePickBackupFile(result: MethodChannel.Result) {
        if (pendingBackupPickResult != null) {
            result.error("PICKER_IN_PROGRESS", "Backup picker already active", null)
            return
        }
        try {
            pendingBackupPickResult = result
            val intent =
                Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "*/*"
                }
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQUEST_CODE_BACKUP_PICK)
        } catch (e: Exception) {
            pendingBackupPickResult = null
            result.error("BACKUP_ERROR", e.message ?: "Unable to open backup picker", null)
        }
    }

    fun handleActivityResult(
        requestCode: Int,
        resultCode: Int,
        data: Intent?,
    ): Boolean {
        if (requestCode == REQUEST_CODE_BACKUP_SAVE) {
            val pending = pendingBackupSaveResult ?: return true
            val content = pendingBackupSaveContent.orEmpty()
            pendingBackupSaveResult = null
            pendingBackupSaveContent = null
            val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
            if (uri == null) {
                pending.success(null)
                return true
            }
            runInBackground(pending) {
                writeBackupFile(uri, content)
            }
            return true
        }
        if (requestCode == REQUEST_CODE_BINARY_SAVE) {
            val pending = pendingBinarySaveResult ?: return true
            val bytes = pendingBinarySaveBytes
            val name = pendingBinarySaveName ?: "vynl-recap.png"
            pendingBinarySaveResult = null
            pendingBinarySaveBytes = null
            pendingBinarySaveName = null
            val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
            if (uri == null || bytes == null) {
                pending.success(null)
                return true
            }
            runInBackground(pending) {
                activity.contentResolver.openOutputStream(uri)?.use { stream ->
                    stream.write(bytes)
                    stream.flush()
                } ?: throw IllegalStateException("Unable to open output stream")
                name
            }
            return true
        }
        if (requestCode == REQUEST_CODE_BACKUP_PICK) {
            val pending = pendingBackupPickResult ?: return true
            pendingBackupPickResult = null
            val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
            if (uri == null) {
                pending.success(null)
                return true
            }
            runInBackground(pending) {
                readPickedBackupFile(uri)
            }
            return true
        }
        if (requestCode == REQUEST_CODE_LRC_PICKER) {
            val pending = pendingLrcResult ?: return true
            pendingLrcResult = null
            val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
            if (uri == null) {
                pending.success(null)
                return true
            }
            runInBackground(pending) {
                readPickedLrcFile(uri)
            }
            return true
        }
        if (requestCode != REQUEST_CODE_ARTWORK_PICKER) {
            return false
        }
        val pending = pendingArtworkResult ?: return true
        pendingArtworkResult = null

        val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
        if (uri == null) {
            pending.success(null)
            return true
        }
        runInBackground(pending) {
            copyPickedArtwork(uri)
        }
        return true
    }

    private fun readAudioTechnicalInfo(
        contentUri: String?,
        filePath: String?,
    ): Map<String, Any?> {
        val context = activity.applicationContext
        var mimeType: String? = null
        var bitrateBps: Int? = null
        var sampleRateHz: Int? = null
        var bitsPerSample: Int? = null
        var channelCount: Int? = null
        var fileSizeBytes: Long? = null

        if (!filePath.isNullOrBlank()) {
            val file = File(filePath)
            if (file.exists() && file.isFile) {
                fileSizeBytes = file.length()
            }
        }

        val retriever = MediaMetadataRetriever()
        try {
            when {
                !contentUri.isNullOrBlank() ->
                    retriever.setDataSource(context, Uri.parse(contentUri))
                !filePath.isNullOrBlank() -> retriever.setDataSource(filePath)
                else -> return emptyMap()
            }
            mimeType = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_MIMETYPE)
            bitrateBps =
                retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_BITRATE)
                    ?.toIntOrNull()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                sampleRateHz =
                    retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_SAMPLERATE)
                        ?.toIntOrNull()
                bitsPerSample =
                    retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_BITS_PER_SAMPLE)
                        ?.toIntOrNull()
            }
        } catch (_: Exception) {
            // Fall through to MediaExtractor best-effort read.
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
            }
        }

        val extractor = android.media.MediaExtractor()
        try {
            when {
                !contentUri.isNullOrBlank() ->
                    extractor.setDataSource(context, Uri.parse(contentUri), null)
                !filePath.isNullOrBlank() -> extractor.setDataSource(filePath)
            }
            for (i in 0 until extractor.trackCount) {
                val format = extractor.getTrackFormat(i)
                val trackMime =
                    if (format.containsKey(android.media.MediaFormat.KEY_MIME)) {
                        format.getString(android.media.MediaFormat.KEY_MIME)
                    } else {
                        null
                    }
                if (trackMime?.startsWith("audio/") == true) {
                    if (mimeType.isNullOrBlank()) mimeType = trackMime
                    if (sampleRateHz == null &&
                        format.containsKey(android.media.MediaFormat.KEY_SAMPLE_RATE)
                    ) {
                        sampleRateHz = format.getInteger(android.media.MediaFormat.KEY_SAMPLE_RATE)
                    }
                    if (channelCount == null &&
                        format.containsKey(android.media.MediaFormat.KEY_CHANNEL_COUNT)
                    ) {
                        channelCount =
                            format.getInteger(android.media.MediaFormat.KEY_CHANNEL_COUNT)
                    }
                    if (bitsPerSample == null &&
                        Build.VERSION.SDK_INT >= Build.VERSION_CODES.N &&
                        format.containsKey(android.media.MediaFormat.KEY_PCM_ENCODING)
                    ) {
                        val enc = format.getInteger(android.media.MediaFormat.KEY_PCM_ENCODING)
                        bitsPerSample =
                            when {
                                enc == android.media.AudioFormat.ENCODING_PCM_16BIT -> 16
                                enc == android.media.AudioFormat.ENCODING_PCM_FLOAT -> 32
                                Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                                    enc == android.media.AudioFormat.ENCODING_PCM_24BIT_PACKED -> 24
                                Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                                    enc == android.media.AudioFormat.ENCODING_PCM_32BIT -> 32
                                else -> null
                            }
                    }
                    break
                }
            }
        } catch (_: Exception) {
            // Return only values actually extracted.
        } finally {
            try {
                extractor.release()
            } catch (_: Exception) {
            }
        }

        return mapOf(
            "mimeType" to mimeType,
            "bitrateBps" to bitrateBps,
            "sampleRateHz" to sampleRateHz,
            "bitsPerSample" to bitsPerSample,
            "channelCount" to channelCount,
            "fileSizeBytes" to fileSizeBytes,
            "filePath" to filePath,
        )
    }

    private fun writeBackupFile(uri: Uri, content: String): String {
        val context = activity.applicationContext
        context.contentResolver.openOutputStream(uri, "wt")?.use { out ->
            out.write(content.toByteArray(Charsets.UTF_8))
            out.flush()
        } ?: throw IllegalStateException("Could not open backup destination")
        return queryDisplayName(uri) ?: "vynl_backup"
    }

    private fun readPickedBackupFile(uri: Uri): Map<String, Any?>? {
        val context = activity.applicationContext
        val maxBytes = 10 * 1024 * 1024
        val content =
            context.contentResolver.openInputStream(uri)?.use { stream ->
                val out = java.io.ByteArrayOutputStream()
                val buf = ByteArray(16 * 1024)
                var total = 0
                while (true) {
                    val read = stream.read(buf)
                    if (read <= 0) break
                    total += read
                    if (total > maxBytes) {
                        throw IllegalArgumentException("Backup file exceeds 10 MB limit")
                    }
                    out.write(buf, 0, read)
                }
                out.toString(Charsets.UTF_8.name())
            } ?: return null
        if (content.isBlank()) return null
        return mapOf(
            "name" to (queryDisplayName(uri) ?: "vynl_backup"),
            "content" to content,
        )
    }

    private fun queryDisplayName(uri: Uri): String? {
        return try {
            activity.applicationContext.contentResolver.query(
                uri,
                arrayOf(android.provider.OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) cursor.getString(0) else null
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun readPickedLrcFile(uri: Uri): Map<String, Any?>? {
        val context = activity.applicationContext
        val maxBytes = 512 * 1024
        val content =
            context.contentResolver.openInputStream(uri)?.use { stream ->
                val out = java.io.ByteArrayOutputStream()
                val buf = ByteArray(8 * 1024)
                var total = 0
                while (true) {
                    val read = stream.read(buf)
                    if (read <= 0) break
                    val remaining = maxBytes - total
                    if (remaining <= 0) break
                    val toWrite = minOf(read, remaining)
                    out.write(buf, 0, toWrite)
                    total += toWrite
                }
                out.toString(Charsets.UTF_8.name())
            } ?: return null
        if (content.isBlank()) return null

        var displayName = "imported.lrc"
        try {
            context.contentResolver.query(
                uri,
                arrayOf(android.provider.OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val raw = cursor.getString(0)
                    if (!raw.isNullOrBlank()) displayName = raw
                }
            }
        } catch (_: Exception) {
        }
        return mapOf(
            "name" to displayName,
            "content" to content,
        )
    }

    private fun copyPickedArtwork(uri: Uri): String? {
        val context = activity.applicationContext
        val bytes =
            context.contentResolver.openInputStream(uri)?.use { stream ->
                stream.readBytes()
            } ?: return null
        if (bytes.isEmpty()) return null
        val targetDir = File(context.filesDir, PLAYLIST_ART_DIR).apply {
            if (!exists()) mkdirs()
        }
        return cacheArtworkBytes(targetDir, bytes)
    }

    private fun evaluateNetworkStatus(): String {
        return try {
            val cm =
                activity.applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE)
                    as? ConnectivityManager ?: return "none"
            val network = cm.activeNetwork ?: return "none"
            val caps = cm.getNetworkCapabilities(network) ?: return "none"
            if (!caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)) {
                return "none"
            }
            when {
                caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
                    caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) -> "wifi"
                caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> "cellular"
                else -> "other"
            }
        } catch (_: Exception) {
            "none"
        }
    }

    private fun collectStorageInfo(activeDownloadDir: String?): Map<String, Any?> {
        val context = activity.applicationContext
        val artworkDir = File(context.cacheDir, ARTWORK_CACHE_DIR)
        val playlistArtDir = File(context.filesDir, PLAYLIST_ART_DIR)
        val locations = listDownloadLocations(context)

        val scannedDirs = LinkedHashSet<String>()
        for (loc in locations) {
            val p = loc["path"] as? String
            if (!p.isNullOrBlank()) scannedDirs.add(p)
        }
        if (!activeDownloadDir.isNullOrBlank()) {
            scannedDirs.add(activeDownloadDir)
        }

        var completedDownloadBytes = 0L
        var partialDownloadBytes = 0L
        for (dirPath in scannedDirs) {
            val dir = File(dirPath)
            if (!dir.exists() || !dir.isDirectory) continue
            dir.walkTopDown().forEach { file ->
                if (file.isFile) {
                    if (file.name.endsWith(".part")) {
                        partialDownloadBytes += file.length()
                    } else {
                        completedDownloadBytes += file.length()
                    }
                }
            }
        }

        val dbFile = context.getDatabasePath("vynl_library.db")
        val dbBytes =
            listOf(
                dbFile,
                File("${dbFile.path}-wal"),
                File("${dbFile.path}-shm"),
            ).sumOf { if (it.exists()) it.length() else 0L }

        val targetForStat =
            if (!activeDownloadDir.isNullOrBlank() && File(activeDownloadDir).exists()) {
                File(activeDownloadDir)
            } else {
                context.filesDir
            }
        val (freeBytes, totalBytes) = readStatFs(targetForStat)

        return mapOf(
            "artworkCacheBytes" to folderSizeBytes(artworkDir),
            "playlistArtBytes" to folderSizeBytes(playlistArtDir),
            "downloadsBytes" to completedDownloadBytes,
            "partialDownloadBytes" to partialDownloadBytes,
            "databaseBytes" to dbBytes,
            "freeBytes" to freeBytes,
            "totalBytes" to totalBytes,
            "downloadLocations" to locations,
        )
    }

    private fun listDownloadLocations(context: Context): List<Map<String, Any?>> {
        val result = ArrayList<Map<String, Any?>>()
        val internalDir = File(context.filesDir, DOWNLOADS_DIR_NAME).apply {
            if (!exists()) mkdirs()
        }
        val (internalFree, _) = readStatFs(internalDir)
        result.add(
            mapOf(
                "id" to "app_internal",
                "label" to "App internal storage",
                "path" to internalDir.absolutePath,
                "freeBytes" to internalFree,
                "isRemovable" to false,
            ),
        )

        val externalDirs = context.getExternalFilesDirs(Environment.DIRECTORY_MUSIC)
        externalDirs.forEachIndexed { index, dir ->
            if (dir != null) {
                val managedDir = File(dir, DOWNLOADS_DIR_NAME).apply {
                    if (!exists()) mkdirs()
                }
                val (free, _) = readStatFs(managedDir)
                val isRemovable =
                    try {
                        Environment.isExternalStorageRemovable(dir)
                    } catch (_: Exception) {
                        index > 0
                    }
                result.add(
                    mapOf(
                        "id" to if (index == 0) "app_external" else "app_external_$index",
                        "label" to if (isRemovable) "SD card (app folder)" else "Device storage (app folder)",
                        "path" to managedDir.absolutePath,
                        "freeBytes" to free,
                        "isRemovable" to isRemovable,
                    ),
                )
            }
        }
        return result
    }

    private fun clearArtworkCacheDir(): Long {
        val artworkDir = File(activity.applicationContext.cacheDir, ARTWORK_CACHE_DIR)
        if (!artworkDir.exists()) return 0L
        var freed = 0L
        artworkDir.listFiles()?.forEach { file ->
            if (file.isFile) {
                val size = file.length()
                if (file.delete()) {
                    freed += size
                }
            }
        }
        return freed
    }

    private fun clearPartialDownloadFiles(): Long {
        val context = activity.applicationContext
        val roots = LinkedHashSet<String>()
        listDownloadLocations(context).forEach { loc ->
            val p = loc["path"] as? String
            if (!p.isNullOrBlank()) roots.add(p)
        }

        var freed = 0L
        for (root in roots) {
            val dir = File(root)
            if (!dir.exists() || !dir.isDirectory) continue
            dir.walkTopDown().forEach { file ->
                if (file.isFile && file.name.endsWith(".part")) {
                    val size = file.length()
                    if (file.delete()) {
                        freed += size
                    }
                }
            }
        }
        return freed
    }

    private fun computeFileSha256Hex(filePath: String?): String? {
        if (filePath.isNullOrBlank()) return null
        val file = File(filePath)
        if (!file.exists() || !file.isFile) return null
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(16 * 1024)
            while (true) {
                val read = input.read(buffer)
                if (read <= 0) break
                digest.update(buffer, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    private fun deleteFileIfWithinRoots(
        filePath: String?,
        allowedRoots: List<String>,
    ): Boolean {
        if (filePath.isNullOrBlank() || allowedRoots.isEmpty()) return false
        return try {
            val target = File(filePath).canonicalFile
            val isAllowed = allowedRoots.any { rawRoot ->
                if (rawRoot.isBlank()) return@any false
                val root = File(rawRoot).canonicalFile
                val rootPrefix = if (root.path.endsWith(File.separator)) {
                    root.path
                } else {
                    root.path + File.separator
                }
                target.path.startsWith(rootPrefix)
            }
            if (!isAllowed) {
                false
            } else if (target.exists() && target.isFile) {
                target.delete()
            } else {
                false
            }
        } catch (_: Exception) {
            false
        }
    }

    private fun folderSizeBytes(dir: File): Long {
        if (!dir.exists()) return 0L
        var total = 0L
        dir.walkTopDown().forEach { file ->
            if (file.isFile) total += file.length()
        }
        return total
    }

    private fun readStatFs(dir: File): Pair<Long, Long> {
        return try {
            val stat = StatFs(dir.absolutePath)
            Pair(stat.availableBytes, stat.totalBytes)
        } catch (_: Exception) {
            Pair(0L, 0L)
        }
    }

    fun dispose() {
        pendingPermissionResult = null
        pendingArtworkResult = null
        pendingLrcResult = null
        pendingBackupSaveResult = null
        pendingBackupSaveContent = null
        pendingBackupPickResult = null
        pendingBinarySaveResult = null
        pendingBinarySaveBytes = null
        pendingBinarySaveName = null
        executor.shutdownNow()
    }

    companion object {
        const val CHANNEL_NAME = "com.vyxorix.vynl/local_audio"
        private const val REQUEST_CODE_AUDIO = 4201
        private const val REQUEST_CODE_NOTIFICATIONS = 4202
        private const val REQUEST_CODE_ARTWORK_PICKER = 4203
        private const val REQUEST_CODE_LRC_PICKER = 4204
        private const val REQUEST_CODE_BACKUP_SAVE = 4205
        private const val REQUEST_CODE_BACKUP_PICK = 4206
        private const val REQUEST_CODE_BINARY_SAVE = 4207
        private const val PREFS_NAME = "vynl_native_permissions"
        private const val KEY_ASKED_PERMISSION = "asked_media_audio_permission"
        private const val KEY_ASKED_NOTIFICATIONS = "asked_notification_permission"
        private const val ARTWORK_CACHE_DIR = "vynl_artwork"
        private const val PLAYLIST_ART_DIR = "vynl_playlist_art"
        private const val DOWNLOADS_DIR_NAME = "vynl_downloads"
        private const val MAX_ARTWORK_PX = 512

        private const val STATUS_GRANTED = "granted"
        private const val STATUS_DENIED = "denied"
        private const val STATUS_PERMANENTLY_DENIED = "permanentlyDenied"
    }
}
