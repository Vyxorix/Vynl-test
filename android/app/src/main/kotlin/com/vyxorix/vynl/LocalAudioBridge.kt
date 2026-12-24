package com.vyxorix.vynl

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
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

    fun handleActivityResult(
        requestCode: Int,
        resultCode: Int,
        data: Intent?,
    ): Boolean {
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

    fun dispose() {
        pendingPermissionResult = null
        pendingArtworkResult = null
        executor.shutdownNow()
    }

    companion object {
        const val CHANNEL_NAME = "com.vyxorix.vynl/local_audio"
        private const val REQUEST_CODE_AUDIO = 4201
        private const val REQUEST_CODE_NOTIFICATIONS = 4202
        private const val REQUEST_CODE_ARTWORK_PICKER = 4203
        private const val PREFS_NAME = "vynl_native_permissions"
        private const val KEY_ASKED_PERMISSION = "asked_media_audio_permission"
        private const val KEY_ASKED_NOTIFICATIONS = "asked_notification_permission"
        private const val ARTWORK_CACHE_DIR = "vynl_artwork"
        private const val PLAYLIST_ART_DIR = "vynl_playlist_art"
        private const val MAX_ARTWORK_PX = 512

        private const val STATUS_GRANTED = "granted"
        private const val STATUS_DENIED = "denied"
        private const val STATUS_PERMANENTLY_DENIED = "permanentlyDenied"
    }
}
