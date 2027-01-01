package com.vyxorix.vynl

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.security.NetworkSecurityPolicy
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import okhttp3.Cookie
import okhttp3.CookieJar
import okhttp3.Headers
import okhttp3.HttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.RequestBody.Companion.toRequestBody
import org.schabi.newpipe.extractor.NewPipe
import org.schabi.newpipe.extractor.ServiceList
import org.schabi.newpipe.extractor.channel.ChannelInfo
import org.schabi.newpipe.extractor.channel.ChannelInfoItem
import org.schabi.newpipe.extractor.channel.tabs.ChannelTabInfo
import org.schabi.newpipe.extractor.channel.tabs.ChannelTabs
import org.schabi.newpipe.extractor.downloader.Downloader
import org.schabi.newpipe.extractor.downloader.Request
import org.schabi.newpipe.extractor.downloader.Response
import org.schabi.newpipe.extractor.exceptions.HttpResponseException
import org.schabi.newpipe.extractor.exceptions.ReCaptchaException
import org.schabi.newpipe.extractor.playlist.PlaylistInfo
import org.schabi.newpipe.extractor.playlist.PlaylistInfoItem
import org.schabi.newpipe.extractor.search.SearchInfo
import org.schabi.newpipe.extractor.services.youtube.YoutubeParsingHelper
import org.schabi.newpipe.extractor.services.youtube.linkHandler.YoutubeSearchQueryHandlerFactory
import org.schabi.newpipe.extractor.stream.AudioStream
import org.schabi.newpipe.extractor.stream.DeliveryMethod
import org.schabi.newpipe.extractor.stream.StreamInfo
import org.schabi.newpipe.extractor.stream.StreamInfoItem
import java.io.BufferedOutputStream
import java.io.BufferedReader
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.io.InputStreamReader
import java.io.RandomAccessFile
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.LinkedHashMap
import java.util.concurrent.Callable
import java.util.concurrent.ExecutionException
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong

/**
 * Direct on-device YouTube / YouTube Music extractor powered by NewPipeExtractor.
 *
 * Guarantees:
 * - Zero Vynl backend servers; requests go directly from user device IP.
 * - App-private cookie jar (CONSENT / VISITOR_INFO1_LIVE / PREF), never
 *   exported in backups and clearable anytime via clearCookies().
 * - Serialized stream extraction + minimum search spacing.
 * - Immediate circuit-breaker backoff on HTTP 429 / 403 / ReCaptchaException.
 */
internal class OnlineAudioBridge(
    private val context: Context,
) {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val searchExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private val streamExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private val downloadExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private val thumbExecutor: ExecutorService = Executors.newFixedThreadPool(3)
    private val cancelDownload = AtomicBoolean(false)

    private val cookieJar = VynlSessionCookieJar(context)
    private val httpClient: OkHttpClient =
        OkHttpClient.Builder()
            .cookieJar(cookieJar)
            .connectTimeout(8, TimeUnit.SECONDS)
            .readTimeout(15, TimeUnit.SECONDS)
            .writeTimeout(15, TimeUnit.SECONDS)
            .followRedirects(true)
            .build()
    private val streamProxy =
        LocalOkHttpStreamProxy(
            client = httpClient,
            headersProvider = ::headersForStream,
        )

    @Volatile private var initialized: Boolean = false
    @Volatile private var backoffUntilMs: Long = 0L
    @Volatile private var lastBackoffReason: String? = null
    @Volatile private var lastSearchAtMs: Long = 0L

    private fun ensureInitialized() {
        if (initialized) return
        synchronized(this) {
            if (!initialized) {
                NewPipe.init(OkHttpNewPipeDownloader(httpClient))
                initialized = true
            }
        }
    }

    fun onMethodCall(
        call: MethodCall,
        result: MethodChannel.Result,
    ) {
        when (call.method) {
            "getStatus" -> result.success(buildStatusMap())
            "resetBackoff" -> {
                backoffUntilMs = 0L
                lastBackoffReason = null
                result.success(buildStatusMap())
            }
            "clearCookies" -> {
                cookieJar.clearAll()
                result.success(true)
            }
            "search" -> {
                val query = call.argument<String>("query")?.trim().orEmpty()
                val filter = call.argument<String>("filter") ?: "music_songs"
                if (query.length < 2) {
                    result.success(emptyMap<String, Any?>())
                    return
                }
                checkBackoffOrRun(result, searchExecutor) {
                    enforceSearchSpacing()
                    performSearch(query, filter)
                }
            }
            "resolveStream" -> {
                val url = call.argument<String>("url")?.trim().orEmpty()
                if (url.isEmpty()) {
                    result.error("INVALID_URL", "Missing track URL.", null)
                    return
                }
                checkBackoffOrRun(result, streamExecutor) {
                    performResolveStream(url)
                }
            }
            "getPlaylist" -> {
                val url = call.argument<String>("url")?.trim().orEmpty()
                if (url.isEmpty()) {
                    result.error("INVALID_URL", "Missing playlist URL.", null)
                    return
                }
                checkBackoffOrRun(result, searchExecutor) {
                    performGetPlaylist(url)
                }
            }
            "getArtist" -> {
                val url = call.argument<String>("url")?.trim().orEmpty()
                if (url.isEmpty()) {
                    result.error("INVALID_URL", "Missing artist URL.", null)
                    return
                }
                checkBackoffOrRun(result, searchExecutor) {
                    performGetArtist(url)
                }
            }
            "getInternalDownloadsDir" -> {
                val dir = File(context.filesDir, "vynl_downloads")
                if (!dir.exists()) dir.mkdirs()
                result.success(dir.absolutePath)
            }
            "cacheThumbnail" -> {
                val url = call.argument<String>("url")?.trim().orEmpty()
                val cacheKey = call.argument<String>("cacheKey")?.trim().orEmpty()
                if (url.isEmpty() || cacheKey.isEmpty()) {
                    result.success(null)
                    return
                }
                thumbExecutor.execute {
                    val path = runCatching { downloadThumbnail(url, cacheKey) }.getOrNull()
                    mainHandler.post { result.success(path) }
                }
            }
            "downloadAudioStream" -> {
                val streamUrl = call.argument<String>("streamUrl")?.trim().orEmpty()
                val destinationPath = call.argument<String>("destinationPath")?.trim().orEmpty()
                val tempPath = call.argument<String>("tempPath")?.trim().orEmpty()
                if (streamUrl.isEmpty() || destinationPath.isEmpty() || tempPath.isEmpty()) {
                    result.error("INVALID_ARGS", "Missing download arguments.", null)
                    return
                }
                cancelDownload.set(false)
                downloadExecutor.execute {
                    try {
                        val map = performDownloadAudio(streamUrl, destinationPath, tempPath)
                        mainHandler.post { result.success(map) }
                    } catch (e: Throwable) {
                        mainHandler.post {
                            handleError(result, e)
                        }
                    }
                }
            }
            "cancelDownload" -> {
                cancelDownload.set(true)
                result.success(true)
            }
            "probeStreamStatus" -> {
                val streamUrl = call.argument<String>("streamUrl")?.trim().orEmpty()
                if (streamUrl.isEmpty()) {
                    result.success(null)
                    return
                }
                thumbExecutor.execute {
                    val summary = probeStreamStatus(streamUrl)
                    mainHandler.post { result.success(summary) }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun buildStatusMap(): Map<String, Any?> {
        val remainingSec = ((backoffUntilMs - System.currentTimeMillis()) / 1000L).coerceAtLeast(0L)
        return mapOf(
            "extractorVersion" to EXTRACTOR_VERSION,
            "backoffRemainingSec" to remainingSec,
            "backoffReason" to if (remainingSec > 0L) lastBackoffReason else null,
        )
    }

    private fun checkBackoffOrRun(
        result: MethodChannel.Result,
        executor: ExecutorService,
        work: () -> Any?,
    ) {
        val remainingSec = ((backoffUntilMs - System.currentTimeMillis()) / 1000L)
        if (remainingSec > 0L) {
            result.error(
                "BACKOFF_ACTIVE",
                lastBackoffReason
                    ?: "Temporarily paused after rate limiting. Wait a few minutes or toggle Airplane Mode for a fresh mobile IP.",
                mapOf("backoffRemainingSec" to remainingSec),
            )
            return
        }
        executor.execute {
            try {
                ensureInitialized()
                val out = work()
                mainHandler.post { result.success(out) }
            } catch (e: Throwable) {
                mainHandler.post { handleError(result, e) }
            }
        }
    }

    private fun enforceSearchSpacing() {
        val now = System.currentTimeMillis()
        val elapsed = now - lastSearchAtMs
        if (elapsed in 0 until MIN_SEARCH_SPACING_MS) {
            try {
                Thread.sleep(MIN_SEARCH_SPACING_MS - elapsed)
            } catch (_: InterruptedException) {
            }
        }
        lastSearchAtMs = System.currentTimeMillis()
    }

    private fun handleError(
        result: MethodChannel.Result,
        error: Throwable,
    ) {
        val msg = error.message.orEmpty()
        when {
            error is ReCaptchaException ||
                msg.contains("429") ||
                msg.contains("Too Many Requests", ignoreCase = true) ||
                msg.contains("not a bot", ignoreCase = true) -> {
                triggerBackoff(
                    "Temporarily paused by the online service. Wait a few minutes or toggle Airplane Mode for a fresh connection.",
                )
                result.error("RATE_LIMITED", lastBackoffReason, buildStatusMap())
            }
            error is HttpResponseException && msg.contains("403") -> {
                triggerBackoff(
                    "The online service declined this request (403). Wait a few minutes, toggle Airplane Mode, or update Vynl if it persists.",
                )
                result.error("FORBIDDEN", lastBackoffReason, buildStatusMap())
            }
            msg.contains("403") -> {
                triggerBackoff(
                    "The online service declined this request (403). Wait a few minutes, toggle Airplane Mode, or update Vynl if it persists.",
                )
                result.error("FORBIDDEN", lastBackoffReason, buildStatusMap())
            }
            else -> {
                result.error(
                    "EXTRACTOR_ERROR",
                    if (msg.isNotBlank()) msg else "Online source unavailable right now.",
                    buildStatusMap(),
                )
            }
        }
    }

    private fun triggerBackoff(reason: String) {
        backoffUntilMs = System.currentTimeMillis() + BACKOFF_DURATION_MS
        lastBackoffReason = reason
    }

    private fun performSearch(
        query: String,
        filter: String,
    ): Map<String, Any?> {
        val yt = ServiceList.YouTube
        val contentFilter =
            when (filter) {
                "music_playlists" -> YoutubeSearchQueryHandlerFactory.MUSIC_PLAYLISTS
                "playlists" -> YoutubeSearchQueryHandlerFactory.PLAYLISTS
                "music_artists" -> YoutubeSearchQueryHandlerFactory.MUSIC_ARTISTS
                "artists" -> YoutubeSearchQueryHandlerFactory.CHANNELS
                "all" -> YoutubeSearchQueryHandlerFactory.ALL
                else -> YoutubeSearchQueryHandlerFactory.MUSIC_SONGS
            }
        val handler = yt.searchQHFactory.fromQuery(query, listOf(contentFilter), "")
        val info = SearchInfo.getInfo(yt, handler)

        val tracks = ArrayList<Map<String, Any?>>()
        val playlists = ArrayList<Map<String, Any?>>()
        val artists = ArrayList<Map<String, Any?>>()

        for (item in info.relatedItems) {
            when (item) {
                is StreamInfoItem -> {
                    val thumb = pickBestThumb(item.thumbnails.map { it.url })
                    val durationMs = (item.duration.coerceAtLeast(0L)) * 1000L
                    if (durationMs in 1L..30_000L && item.name.contains("#shorts", true)) {
                        continue
                    }
                    tracks.add(
                        mapOf(
                            "id" to extractVideoId(item.url),
                            "url" to item.url,
                            "title" to item.name,
                            "artist" to (item.uploaderName ?: "Online"),
                            "artistUrl" to item.uploaderUrl,
                            "durationMs" to durationMs,
                            "thumbnailUrl" to thumb,
                        ),
                    )
                }
                is PlaylistInfoItem -> {
                    playlists.add(
                        mapOf(
                            "id" to extractPlaylistId(item.url),
                            "url" to item.url,
                            "title" to item.name,
                            "uploader" to (item.uploaderName ?: "Online"),
                            "streamCount" to item.streamCount,
                            "thumbnailUrl" to pickBestThumb(item.thumbnails.map { it.url }),
                        ),
                    )
                }
                is ChannelInfoItem -> {
                    artists.add(
                        mapOf(
                            "id" to sha256Short(item.url),
                            "url" to item.url,
                            "name" to item.name,
                            "streamCount" to item.streamCount,
                            "thumbnailUrl" to pickBestThumb(item.thumbnails.map { it.url }),
                        ),
                    )
                }
            }
        }

        return mapOf(
            "tracks" to tracks,
            "playlists" to playlists,
            "artists" to artists,
        )
    }

    private fun performResolveStream(url: String): Map<String, Any?> {
        val info = StreamInfo.getInfo(ServiceList.YouTube, url)
        val allUrlStreams: List<AudioStream> =
            info.audioStreams.filter { it.isUrl && it.content.isNotBlank() }
        val progressiveStreams =
            allUrlStreams.filter { it.deliveryMethod == DeliveryMethod.PROGRESSIVE_HTTP }
        val audioStreams =
            if (progressiveStreams.isNotEmpty()) progressiveStreams else allUrlStreams

        if (audioStreams.isEmpty()) {
            throw IllegalStateException("No playable audio stream found.")
        }

        // Strongly prefer progressive M4A/AAC (~128 kbps) for universal
        // Android ExoPlayer decoding; keep a ranked fallback URL too.
        val ranked =
            audioStreams.sortedByDescending { s ->
                val fmt = s.format?.name.orEmpty()
                val fmtScore =
                    when {
                        fmt.equals("M4A", true) -> 400
                        fmt.equals("MP3", true) -> 300
                        fmt.equals("OPUS", true) -> 200
                        fmt.equals("WEBMA_OPUS", true) -> 180
                        else -> 50
                    }
                val bitrate = s.averageBitrate
                val brScore = if (bitrate in 96..192) bitrate else bitrate / 2
                fmtScore + brScore
            }
        val chosen = ranked.first()
        val fallback = ranked.drop(1).firstOrNull { it.content != chosen.content }

        val streamUrl = chosen.content
        val ext = chosen.format?.suffix?.takeIf { it.isNotBlank() } ?: "m4a"
        val expireSec =
            Regex("[?&]expire=(\\d+)").find(streamUrl)?.groupValues?.getOrNull(1)?.toLongOrNull()
        val expiresMs =
            if (expireSec != null && expireSec > 0L) {
                expireSec * 1000L
            } else {
                System.currentTimeMillis() + DEFAULT_STREAM_TTL_MS
            }

        val relatedTracks = ArrayList<Map<String, Any?>>()
        val relatedPlaylists = ArrayList<Map<String, Any?>>()
        for (item in info.relatedItems) {
            when (item) {
                is StreamInfoItem -> {
                    if (relatedTracks.size >= 15) continue
                    relatedTracks.add(
                        mapOf(
                            "id" to extractVideoId(item.url),
                            "url" to item.url,
                            "title" to item.name,
                            "artist" to (item.uploaderName ?: "Online"),
                            "artistUrl" to item.uploaderUrl,
                            "durationMs" to (item.duration.coerceAtLeast(0L)) * 1000L,
                            "thumbnailUrl" to pickBestThumb(item.thumbnails.map { it.url }),
                        ),
                    )
                }
                is PlaylistInfoItem -> {
                    if (relatedPlaylists.size >= 8) continue
                    relatedPlaylists.add(
                        mapOf(
                            "id" to extractPlaylistId(item.url),
                            "url" to item.url,
                            "title" to item.name,
                            "uploader" to (item.uploaderName ?: "Online"),
                            "streamCount" to item.streamCount,
                            "thumbnailUrl" to pickBestThumb(item.thumbnails.map { it.url }),
                        ),
                    )
                }
            }
        }

        val proxyUrl =
            try {
                streamProxy.register(streamUrl, ext)
            } catch (e: Throwable) {
                streamProxy.recordRegisterError(e)
                null
            }
        val fallbackExt = fallback?.format?.suffix?.takeIf { it.isNotBlank() } ?: ext
        val fallbackProxyUrl = fallback?.let {
            try {
                streamProxy.register(it.content, fallbackExt)
            } catch (e: Throwable) {
                streamProxy.recordRegisterError(e)
                null
            }
        }

        return mapOf(
            "streamUrl" to streamUrl,
            "proxyUrl" to proxyUrl,
            "fallbackStreamUrl" to fallback?.content,
            "fallbackProxyUrl" to fallbackProxyUrl,
            "headers" to headersForStream(streamUrl),
            "extension" to ext,
            "codec" to chosen.codec,
            "bitrateKbps" to chosen.averageBitrate,
            "sampleRateHz" to 0,
            "expiresAtMs" to expiresMs,
            "relatedTracks" to relatedTracks,
            "relatedPlaylists" to relatedPlaylists,
        )
    }

    /**
     * Metadata-only playlist load: NEVER calls StreamInfo.getInfo() for tracks.
     */
    private fun performGetPlaylist(url: String): Map<String, Any?> {
        val info = PlaylistInfo.getInfo(ServiceList.YouTube, url)
        val tracks = ArrayList<Map<String, Any?>>()
        for (item in info.relatedItems) {
            if (item is StreamInfoItem) {
                tracks.add(
                    mapOf(
                        "id" to extractVideoId(item.url),
                        "url" to item.url,
                        "title" to item.name,
                        "artist" to (item.uploaderName ?: "Online"),
                        "artistUrl" to item.uploaderUrl,
                        "durationMs" to (item.duration.coerceAtLeast(0L)) * 1000L,
                        "thumbnailUrl" to pickBestThumb(item.thumbnails.map { it.url }),
                    ),
                )
            }
        }
        return mapOf(
            "id" to extractPlaylistId(url),
            "url" to url,
            "title" to info.name,
            "uploader" to (info.uploaderName ?: "Online"),
            "thumbnailUrl" to pickBestThumb(info.thumbnails.map { it.url }),
            "tracks" to tracks,
        )
    }

    /**
     * Metadata-only artist loader (never pre-fetches audio streams).
     */
    private fun performGetArtist(url: String): Map<String, Any?> {
        val service = ServiceList.YouTube
        val info = ChannelInfo.getInfo(service, url)
        val tabHandler =
            info.tabs.firstOrNull {
                it.contentFilters.contains(ChannelTabs.TRACKS)
            } ?: info.tabs.firstOrNull {
                it.contentFilters.contains(ChannelTabs.VIDEOS)
            }
        val tracks = ArrayList<Map<String, Any?>>()
        if (tabHandler != null) {
            val tabInfo = ChannelTabInfo.getInfo(service, tabHandler)
            for (item in tabInfo.relatedItems) {
                if (item is StreamInfoItem) {
                    tracks.add(
                        mapOf(
                            "id" to extractVideoId(item.url),
                            "url" to item.url,
                            "title" to item.name,
                            "artist" to (item.uploaderName ?: info.name),
                            "artistUrl" to (item.uploaderUrl ?: url),
                            "durationMs" to (item.duration.coerceAtLeast(0L)) * 1000L,
                            "thumbnailUrl" to pickBestThumb(item.thumbnails.map { it.url }),
                        ),
                    )
                }
            }
        }
        return mapOf(
            "id" to sha256Short(url),
            "url" to url,
            "name" to info.name,
            "thumbnailUrl" to pickBestThumb(info.avatars.map { it.url }),
            "tracks" to tracks,
        )
    }

    private fun downloadThumbnail(url: String, cacheKey: String): String? {
        val normalizedUrl = if (url.startsWith("//")) "https:$url" else url
        if (!normalizedUrl.startsWith("http")) return null
        val dir = File(context.filesDir, "vynl_artwork")
        if (!dir.exists()) dir.mkdirs()
        val hash = sha256Short(cacheKey)
        val target = File(dir, "online_$hash.jpg")
        if (target.exists() && target.length() > 0L) {
            return target.absolutePath
        }
        val req = okhttp3.Request.Builder()
            .url(normalizedUrl)
            .header("User-Agent", DEFAULT_MEDIA_USER_AGENT)
            .get()
            .build()
        httpClient.newCall(req).execute().use { resp ->
            if (!resp.isSuccessful) return null
            val bytes = resp.body?.bytes() ?: return null
            if (bytes.isEmpty()) return null
            FileOutputStream(target).use { out ->
                out.write(bytes)
                out.flush()
            }
        }
        return target.absolutePath
    }

    private fun performDownloadAudio(
        streamUrl: String,
        destinationPath: String,
        tempPath: String,
    ): Map<String, Any?> {
        val destFile = File(destinationPath)
        val tempFile = File(tempPath)
        destFile.parentFile?.mkdirs()

        val streamHeaders = headersForStream(streamUrl)

        // Probe total content length so we can fetch in parallel Range chunks
        // (dramatically faster when the server throttles single connections).
        val contentLen = probeContentLength(streamUrl, streamHeaders)
        if (contentLen > MIN_PARALLEL_BYTES) {
            val parallelResult =
                try {
                    downloadParallelRanges(
                        streamUrl,
                        streamHeaders,
                        tempFile,
                        destFile,
                        contentLen,
                    )
                } catch (e: ReCaptchaException) {
                    tempFile.delete()
                    throw e
                } catch (e: HttpResponseException) {
                    tempFile.delete()
                    throw e
                } catch (_: Throwable) {
                    // Remove any pre-allocated partial file before falling back
                    // so single-stream download never sends Range at EOF (416).
                    tempFile.delete()
                    null
                }
            if (parallelResult != null) {
                return parallelResult
            }
        }

        return downloadSingleStream(
            streamUrl = streamUrl,
            streamHeaders = streamHeaders,
            tempFile = tempFile,
            destFile = destFile,
            contentLen = contentLen,
            allowRangeRetry = true,
        )
    }

    private fun downloadSingleStream(
        streamUrl: String,
        streamHeaders: Map<String, String>,
        tempFile: File,
        destFile: File,
        contentLen: Long,
        allowRangeRetry: Boolean,
    ): Map<String, Any?> {
        val existingBytes =
            if (contentLen > 0L && tempFile.exists() && tempFile.length() in 1L until contentLen) {
                tempFile.length()
            } else {
                0L
            }
        if (existingBytes == 0L && tempFile.exists()) {
            tempFile.delete()
        }
        val reqBuilder = okhttp3.Request.Builder()
            .url(streamUrl)
            .applyHeaders(streamHeaders)
            .header("Accept-Encoding", "identity")
            .get()
        if (existingBytes > 0L) {
            reqBuilder.header("Range", "bytes=$existingBytes-")
        }

        var retryFreshAfter416 = false
        val resultMap =
            httpClient.newCall(reqBuilder.build()).execute().use { resp ->
                if (resp.code == 416 && existingBytes > 0L && allowRangeRetry) {
                    retryFreshAfter416 = true
                    return@use null
                }
                if (resp.code == 429) {
                    tempFile.delete()
                    throw ReCaptchaException("Rate limited downloading audio", streamUrl)
                }
                if (resp.code == 403) {
                    tempFile.delete()
                    throw HttpResponseException("HTTP 403 Forbidden for $streamUrl")
                }
                if (!resp.isSuccessful && resp.code != 206) {
                    if (resp.code == 404 || resp.code == 410 || resp.code == 416) {
                        tempFile.delete()
                    }
                    throw IllegalStateException("Download HTTP ${resp.code}")
                }

                val append = resp.code == 206 && existingBytes > 0L
                val respBody = resp.body ?: throw IllegalStateException("Empty download body")
                val bodyLen = respBody.contentLength().coerceAtLeast(0L)
                val totalBytes = if (append && bodyLen > 0L) existingBytes + bodyLen else bodyLen
                var written = if (append) existingBytes else 0L

                FileOutputStream(tempFile, append).use { out ->
                    respBody.byteStream().use { input ->
                        val buffer = ByteArray(64 * 1024)
                        while (true) {
                            if (cancelDownload.get()) {
                                return@use mapOf("cancelled" to true, "bytesDownloaded" to written)
                            }
                            val read = input.read(buffer)
                            if (read <= 0) break
                            out.write(buffer, 0, read)
                            written += read
                        }
                        out.flush()
                    }
                }

                if (written <= 0L || (contentLen > 0L && written < contentLen)) {
                    tempFile.delete()
                    throw IllegalStateException("Incomplete download ($written/$contentLen bytes)")
                }
                finalizeDownload(tempFile, destFile, written, totalBytes)
            }
        if (retryFreshAfter416) {
            tempFile.delete()
            return downloadSingleStream(
                streamUrl = streamUrl,
                streamHeaders = streamHeaders,
                tempFile = tempFile,
                destFile = destFile,
                contentLen = contentLen,
                allowRangeRetry = false,
            )
        }
        return resultMap ?: throw IllegalStateException("Empty download result")
    }

    private fun probeContentLength(
        streamUrl: String,
        streamHeaders: Map<String, String>,
    ): Long {
        val fromQuery =
            Regex("[?&]clen=(\\d+)").find(streamUrl)?.groupValues?.getOrNull(1)?.toLongOrNull()
        if (fromQuery != null && fromQuery > 0L) {
            return fromQuery
        }
        return runCatching {
            val req = okhttp3.Request.Builder()
                .url(streamUrl)
                .applyHeaders(streamHeaders)
                .header("Accept-Encoding", "identity")
                .header("Range", "bytes=0-0")
                .get()
                .build()
            httpClient.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful && resp.code != 206) {
                    return 0L
                }
                val cr = resp.header("Content-Range")
                cr?.substringAfter('/')?.toLongOrNull()
                    ?: if (resp.code == 200) resp.body?.contentLength() ?: 0L else 0L
            }
        }.getOrDefault(0L)
    }

    private fun downloadParallelRanges(
        streamUrl: String,
        streamHeaders: Map<String, String>,
        tempFile: File,
        destFile: File,
        totalLength: Long,
    ): Map<String, Any?> {
        RandomAccessFile(tempFile, "rw").use { raf ->
            raf.setLength(totalLength)
        }
        val chunkSize = 2L * 1024L * 1024L // 2 MB chunks with 2 threads to stay gentle on CDN.
        val ranges = ArrayList<Pair<Long, Long>>()
        var start = 0L
        while (start < totalLength) {
            val end = (start + chunkSize - 1L).coerceAtMost(totalLength - 1L)
            ranges.add(start to end)
            start = end + 1L
        }
        val writtenTotal = AtomicLong(0L)
        val pool = Executors.newFixedThreadPool(2)
        try {
            val tasks = ranges.map { (rStart, rEnd) ->
                Callable<Boolean> {
                    if (cancelDownload.get()) return@Callable false
                    val req = okhttp3.Request.Builder()
                        .url(streamUrl)
                        .applyHeaders(streamHeaders)
                        .header("Accept-Encoding", "identity")
                        .header("Range", "bytes=$rStart-$rEnd")
                        .get()
                        .build()
                    httpClient.newCall(req).execute().use { resp ->
                        if (resp.code == 429) {
                            throw ReCaptchaException("Rate limited downloading audio", streamUrl)
                        }
                        if (resp.code == 403) {
                            throw HttpResponseException("HTTP 403 Forbidden for $streamUrl")
                        }
                        if (resp.code != 206) {
                            throw IllegalStateException("Range HTTP ${resp.code}")
                        }
                        val body = resp.body ?: throw IllegalStateException("Empty range body")
                        RandomAccessFile(tempFile, "rw").use { raf ->
                            raf.seek(rStart)
                            val buf = ByteArray(64 * 1024)
                            body.byteStream().use { input ->
                                while (true) {
                                    if (cancelDownload.get()) return@Callable false
                                    val n = input.read(buf)
                                    if (n <= 0) break
                                    raf.write(buf, 0, n)
                                    writtenTotal.addAndGet(n.toLong())
                                }
                            }
                        }
                    }
                    true
                }
            }
            val futures = pool.invokeAll(tasks)
            for (f in futures) {
                val ok =
                    try {
                        f.get()
                    } catch (e: ExecutionException) {
                        throw e.cause ?: e
                    }
                if (!ok) {
                    tempFile.delete()
                    return mapOf("cancelled" to true, "bytesDownloaded" to writtenTotal.get())
                }
            }
        } finally {
            pool.shutdownNow()
        }
        val written = writtenTotal.get()
        if (written < totalLength) {
            tempFile.delete()
            throw IllegalStateException("Incomplete parallel download ($written/$totalLength bytes)")
        }
        return finalizeDownload(tempFile, destFile, written, totalLength)
    }

    private fun headersForStream(url: String): Map<String, String> {
        return when {
            YoutubeParsingHelper.isVisionOsStreamingUrl(url) ->
                mapOf("User-Agent" to YoutubeParsingHelper.getVisionOsUserAgent(null))
            YoutubeParsingHelper.isWebStreamingUrl(url) ->
                mapOf(
                    "User-Agent" to DEFAULT_MEDIA_USER_AGENT,
                    "Origin" to "https://www.youtube.com",
                    "Referer" to "https://www.youtube.com",
                    "Sec-Fetch-Dest" to "empty",
                    "Sec-Fetch-Mode" to "cors",
                    "Sec-Fetch-Site" to "cross-site",
                )
            else -> mapOf("User-Agent" to DEFAULT_MEDIA_USER_AGENT)
        }
    }

    private fun probeStreamStatus(url: String): String {
        val headers = headersForStream(url)
        val proxyDiag = streamProxy.lastDiagnostic
        val cleartext127 = runCatching {
            NetworkSecurityPolicy.getInstance().isCleartextTrafficPermitted("127.0.0.1")
        }.getOrNull()
        val clientTag = when {
            YoutubeParsingHelper.isVisionOsStreamingUrl(url) -> "visionos"
            YoutubeParsingHelper.isWebStreamingUrl(url) -> "web"
            else -> "other"
        }
        val req0 = okhttp3.Request.Builder()
            .url(url)
            .applyHeaders(headers)
            .header("Accept-Encoding", "identity")
            .header("Range", "bytes=0-0")
            .get()
            .build()
        return try {
            val (code0, ct, cr) = httpClient.newCall(req0).execute().use { resp ->
                Triple(
                    resp.code,
                    resp.header("Content-Type")?.substringBefore(';').orEmpty(),
                    resp.header("Content-Range").orEmpty(),
                )
            }
            val totalLen = cr.substringAfter('/').toLongOrNull() ?: 0L
            val midPart =
                if (code0 == 206 && totalLen > 1_048_576L) {
                    val reqMid = okhttp3.Request.Builder()
                        .url(url)
                        .applyHeaders(headers)
                        .header("Accept-Encoding", "identity")
                        .header("Range", "bytes=1048576-1048576")
                        .get()
                        .build()
                    val codeMid = runCatching {
                        httpClient.newCall(reqMid).execute().use { it.code }
                    }.getOrNull()
                    " mid=${codeMid ?: "err"}"
                } else {
                    ""
                }
            "HTTP $code0 client=$clientTag ct=$ct cr=$cr$midPart " +
                "cleartext127=$cleartext127 proxy=[$proxyDiag]"
        } catch (e: Throwable) {
            "Probe error: ${e.javaClass.simpleName}: ${e.message.orEmpty()} " +
                "cleartext127=$cleartext127 proxy=[$proxyDiag]"
        }
    }

    private fun finalizeDownload(
        tempFile: File,
        destFile: File,
        written: Long,
        totalBytes: Long,
    ): Map<String, Any?> {
        if (destFile.exists()) destFile.delete()
        if (!tempFile.renameTo(destFile)) {
            tempFile.copyTo(destFile, overwrite = true)
            tempFile.delete()
        }
        val digest = MessageDigest.getInstance("SHA-256")
        destFile.inputStream().use { input ->
            val buf = ByteArray(64 * 1024)
            while (true) {
                val r = input.read(buf)
                if (r <= 0) break
                digest.update(buf, 0, r)
            }
        }
        val sha256 = digest.digest().joinToString("") { "%02x".format(it) }
        return mapOf(
            "cancelled" to false,
            "filePath" to destFile.absolutePath,
            "bytesDownloaded" to written,
            "totalBytes" to if (totalBytes > 0L) totalBytes else written,
            "sha256" to sha256,
        )
    }

    private fun pickBestThumb(urls: List<String>): String? {
        if (urls.isEmpty()) return null
        val cleaned = urls.mapNotNull { raw ->
            val trimmed = raw.trim()
            val full = when {
                trimmed.startsWith("https://") || trimmed.startsWith("http://") -> trimmed
                trimmed.startsWith("//") -> "https:$trimmed"
                else -> null
            } ?: return@mapNotNull null
            upgradeThumbToHd(full)
        }
        return cleaned.lastOrNull()
    }

    private fun upgradeThumbToHd(url: String): String {
        if (url.contains("googleusercontent.com") || url.contains("ggpht.com")) {
            val re = Regex("=w\\d+-h\\d+[^/?&]*|=s\\d+[^/?&]*")
            if (re.containsMatchIn(url)) {
                return url.replaceFirst(re, "=w1080-h1080-l90-rj")
            }
        }
        if (url.contains("i.ytimg.com/vi/")) {
            return url
                .replace("/default.jpg", "/sddefault.jpg")
                .replace("/mqdefault.jpg", "/sddefault.jpg")
        }
        return url
    }

    private fun extractVideoId(url: String): String {
        val marker = "v="
        val idx = url.indexOf(marker)
        if (idx >= 0) {
            return url.substring(idx + marker.length).substringBefore('&').take(24)
        }
        return url.substringAfterLast('/').substringBefore('?').take(24)
    }

    private fun extractPlaylistId(url: String): String {
        val marker = "list="
        val idx = url.indexOf(marker)
        if (idx >= 0) {
            return url.substring(idx + marker.length).substringBefore('&').take(48)
        }
        return sha256Short(url)
    }

    private fun sha256Short(raw: String): String {
        val digest = MessageDigest.getInstance("SHA-256")
            .digest(raw.toByteArray(Charsets.UTF_8))
        return digest.take(10).joinToString("") { "%02x".format(it) }
    }

    fun dispose() {
        cancelDownload.set(true)
        streamProxy.dispose()
        searchExecutor.shutdownNow()
        streamExecutor.shutdownNow()
        downloadExecutor.shutdownNow()
        thumbExecutor.shutdownNow()
    }

    companion object {
        const val CHANNEL_NAME = "com.vyxorix.vynl/online_audio"
        const val EXTRACTOR_VERSION = "0.27.3"
        private const val MIN_SEARCH_SPACING_MS = 800L
        private const val BACKOFF_DURATION_MS = 180_000L
        private const val DEFAULT_STREAM_TTL_MS = 4 * 60 * 60 * 1000L
        private const val MIN_PARALLEL_BYTES = 512 * 1024L
        private const val DEFAULT_MEDIA_USER_AGENT =
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:153.0) Gecko/20100101 Firefox/153.0"
    }
}

private class OkHttpNewPipeDownloader(
    private val client: OkHttpClient,
) : Downloader() {
    override fun execute(request: Request): Response {
        val httpMethod = request.httpMethod()
        val url = request.url()
        val headers = request.headers()
        val dataToSend = request.dataToSend()

        val headerBuilder = Headers.Builder()
        var hasUserAgent = false
        for ((key, values) in headers) {
            if (key.equals("User-Agent", ignoreCase = true)) {
                hasUserAgent = true
            }
            for (value in values) {
                headerBuilder.add(key, value)
            }
        }
        if (!hasUserAgent) {
            headerBuilder.add("User-Agent", DEFAULT_USER_AGENT)
        }

        val body =
            if (dataToSend != null) {
                val contentType =
                    headers["Content-Type"]?.firstOrNull() ?: "application/octet-stream"
                dataToSend.toRequestBody(contentType.toMediaType())
            } else if (httpMethod.equals("POST", ignoreCase = true)) {
                "".toRequestBody(null)
            } else {
                null
            }

        val okReq =
            okhttp3.Request.Builder()
                .url(url)
                .headers(headerBuilder.build())
                .method(httpMethod, body)
                .build()

        client.newCall(okReq).execute().use { resp ->
            if (resp.code == 429) {
                throw ReCaptchaException("reCaptcha Challenge requested", url)
            }
            val bodyString = resp.body?.string().orEmpty()
            val responseHeaders = HashMap<String, List<String>>()
            for (name in resp.headers.names()) {
                responseHeaders[name] = resp.headers.values(name)
            }
            return Response(
                resp.code,
                resp.message,
                responseHeaders,
                bodyString,
                resp.request.url.toString(),
            )
        }
    }

    companion object {
        private const val DEFAULT_USER_AGENT =
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:153.0) Gecko/20100101 Firefox/153.0"
    }
}

/**
 * Lightweight app-private cookie jar preserving YouTube session continuity
 * (CONSENT, VISITOR_INFO1_LIVE, PREF). Never logged and never exported in backups.
 */
private class VynlSessionCookieJar(
    context: Context,
) : CookieJar {
    private val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    private val memory = HashMap<String, MutableMap<String, String>>()

    init {
        synchronized(this) {
            for ((key, value) in prefs.all) {
                if (value is String && key.contains('|')) {
                    val host = key.substringBefore('|')
                    val name = key.substringAfter('|')
                    memory.getOrPut(host) { HashMap() }[name] = value
                }
            }
            // Seed minimal consent cookie so requests stay on the player payload.
            val ytMap = memory.getOrPut("youtube.com") { HashMap() }
            if (!ytMap.containsKey("CONSENT")) {
                ytMap["CONSENT"] = "YES+cb"
                prefs.edit().putString("youtube.com|CONSENT", "YES+cb").apply()
            }
        }
    }

    override fun saveFromResponse(url: HttpUrl, cookies: List<Cookie>) {
        val domainKey = normalizeDomain(url.host)
        synchronized(this) {
            val map = memory.getOrPut(domainKey) { HashMap() }
            val editor = prefs.edit()
            for (cookie in cookies) {
                if (cookie.name == "CONSENT" ||
                    cookie.name == "VISITOR_INFO1_LIVE" ||
                    cookie.name == "PREF" ||
                    cookie.name == "SOCS"
                ) {
                    map[cookie.name] = cookie.value
                    editor.putString("$domainKey|${cookie.name}", cookie.value)
                }
            }
            editor.apply()
        }
    }

    override fun loadForRequest(url: HttpUrl): List<Cookie> {
        val domainKey = normalizeDomain(url.host)
        val out = ArrayList<Cookie>()
        synchronized(this) {
            val map = memory[domainKey] ?: return emptyList()
            for ((name, value) in map) {
                val cookie =
                    Cookie.Builder()
                        .name(name)
                        .value(value)
                        .domain(domainKey)
                        .path("/")
                        .build()
                out.add(cookie)
            }
        }
        return out
    }

    fun clearAll() {
        synchronized(this) {
            memory.clear()
            prefs.edit().clear().apply()
        }
    }

    private fun normalizeDomain(host: String): String {
        val lower = host.lowercase()
        return when {
            lower.endsWith("youtube.com") -> "youtube.com"
            lower.endsWith("googlevideo.com") -> "googlevideo.com"
            else -> lower
        }
    }

    companion object {
        private const val PREFS_NAME = "vynl_online_cookies"
    }
}

private fun okhttp3.Request.Builder.applyHeaders(
    headers: Map<String, String>,
): okhttp3.Request.Builder {
    for ((k, v) in headers) {
        header(k, v)
    }
    return this
}

/**
 * In-process loopback-only (127.0.0.1) HTTP relay so ExoPlayer streams online
 * audio through the exact same OkHttp client, HTTP/2 stack, TLS, and per-client
 * headers used for verified offline saves. Protected by random per-stream tokens.
 */
private class LocalOkHttpStreamProxy(
    private val client: OkHttpClient,
    private val headersProvider: (String) -> Map<String, String>,
) {
    private data class ProxiedStream(
        val upstreamUrl: String,
        val extension: String,
    )

    private val lock = Any()
    private val secureRandom = SecureRandom()
    private val streams =
        object : LinkedHashMap<String, ProxiedStream>(16, 0.75f, true) {
            override fun removeEldestEntry(
                eldest: MutableMap.MutableEntry<String, ProxiedStream>?,
            ): Boolean = size > MAX_STREAMS
        }
    private val workerPool: ExecutorService =
        Executors.newCachedThreadPool { r ->
            Thread(r, "vynl-proxy-worker").apply { isDaemon = true }
        }

    private val trace = ArrayDeque<String>()

    @Volatile private var serverSocket: ServerSocket? = null
    @Volatile private var port: Int = 0
    @Volatile private var acceptThread: Thread? = null
    @Volatile private var disposed: Boolean = false

    val lastDiagnostic: String
        get() = synchronized(trace) {
            if (trace.isEmpty()) "unused" else trace.joinToString(" -> ")
        }

    fun recordRegisterError(error: Throwable) {
        record("reg_err:${error.javaClass.simpleName}:${error.message.orEmpty()}")
    }

    private fun record(stage: String) {
        synchronized(trace) {
            trace.addLast(stage)
            while (trace.size > MAX_TRACE_ENTRIES) {
                trace.removeFirst()
            }
        }
    }

    fun register(upstreamUrl: String, extension: String): String {
        ensureStarted()
        val rawBytes = ByteArray(16)
        secureRandom.nextBytes(rawBytes)
        val token = rawBytes.joinToString("") { "%02x".format(it) }
        val safeExt = extension.lowercase().filter { it.isLetterOrDigit() }.ifEmpty { "m4a" }
        synchronized(streams) {
            streams[token] = ProxiedStream(upstreamUrl, safeExt)
        }
        record("reg:127.0.0.1:$port.$safeExt")
        return "http://127.0.0.1:$port/s/$token.$safeExt"
    }

    private fun ensureStarted() {
        synchronized(lock) {
            if (disposed) {
                throw IllegalStateException("Stream proxy disposed")
            }
            val existing = serverSocket
            if (existing != null && !existing.isClosed) {
                return
            }
            // Bind explicitly to IPv4 127.0.0.1 so register() never disagrees
            // with an IPv6 ::1 loopback address returned by getLoopbackAddress().
            val bindAddr = InetAddress.getByName("127.0.0.1")
            val socket = ServerSocket(0, 16, bindAddr)
            serverSocket = socket
            port = socket.localPort
            record("bind:${socket.inetAddress.hostAddress}:$port")
            val thread = Thread({
                while (!socket.isClosed && !disposed) {
                    val clientSocket =
                        try {
                            socket.accept()
                        } catch (e: IOException) {
                            if (!disposed) {
                                record("accept_err:${e.javaClass.simpleName}")
                            }
                            break
                        }
                    record("accepted")
                    workerPool.execute { handleClient(clientSocket) }
                }
            }, "vynl-proxy-accept")
            thread.isDaemon = true
            acceptThread = thread
            thread.start()
        }
    }

    private fun handleClient(socket: Socket) {
        socket.use { sock ->
            sock.soTimeout = 10_000
            val out = BufferedOutputStream(sock.getOutputStream(), IO_BUFFER_BYTES)
            try {
                val reader = BufferedReader(InputStreamReader(sock.getInputStream(), Charsets.ISO_8859_1))
                val requestLine = reader.readLine()
                if (requestLine == null) {
                    record("empty_req")
                    return
                }
                val parts = requestLine.split(' ')
                if (parts.size < 2) {
                    record("bad_req")
                    writeSimpleResponse(out, 400, "Bad Request")
                    return
                }
                val method = parts[0].uppercase()
                if (method != "GET" && method != "HEAD") {
                    record("bad_method:$method")
                    writeSimpleResponse(out, 405, "Method Not Allowed")
                    return
                }
                val path = parts[1].substringBefore('?')
                var rangeHeader: String? = null
                var headerCount = 0
                while (headerCount < 64) {
                    val line = reader.readLine() ?: break
                    if (line.isEmpty()) break
                    headerCount++
                    val colon = line.indexOf(':')
                    if (colon > 0) {
                        val name = line.substring(0, colon).trim()
                        if (name.equals("Range", ignoreCase = true)) {
                            rangeHeader = line.substring(colon + 1).trim()
                        }
                    }
                }
                if (!path.startsWith("/s/")) {
                    record("bad_path")
                    writeSimpleResponse(out, 404, "Not Found")
                    return
                }
                val token = path.removePrefix("/s/").substringBefore('.')
                val target = synchronized(streams) { streams[token] }
                if (target == null) {
                    record("token_miss")
                    writeSimpleResponse(out, 404, "Not Found")
                    return
                }
                record("req:$method:${target.extension}:r=${rangeHeader ?: "none"}")

                val reqBuilder = okhttp3.Request.Builder()
                    .url(target.upstreamUrl)
                    .applyHeaders(headersProvider(target.upstreamUrl))
                    .header("Accept-Encoding", "identity")
                if (!rangeHeader.isNullOrBlank()) {
                    reqBuilder.header("Range", rangeHeader)
                }
                if (method == "HEAD") {
                    reqBuilder.head()
                } else {
                    reqBuilder.get()
                }

                client.newCall(reqBuilder.build()).execute().use { resp ->
                    val ct = resp.header("Content-Type")?.takeIf { it.isNotBlank() }
                        ?: defaultMimeType(target.extension)
                    val cr = resp.header("Content-Range").orEmpty()
                    val body = resp.body
                    val contentLen = body?.contentLength() ?: -1L
                    val reason = resp.message.ifBlank {
                        when (resp.code) {
                            200 -> "OK"
                            206 -> "Partial Content"
                            403 -> "Forbidden"
                            404 -> "Not Found"
                            416 -> "Range Not Satisfiable"
                            else -> "Status"
                        }
                    }
                    record(
                        "HTTP ${resp.code} r=${rangeHeader ?: "none"} " +
                            "ct=${ct.substringBefore(';')} cr=$cr",
                    )

                    val headerText = StringBuilder()
                        .append("HTTP/1.1 ").append(resp.code).append(' ').append(reason).append("\r\n")
                        .append("Content-Type: ").append(ct).append("\r\n")
                        .append("Accept-Ranges: bytes\r\n")
                    if (cr.isNotEmpty()) {
                        headerText.append("Content-Range: ").append(cr).append("\r\n")
                    }
                    if (contentLen >= 0L) {
                        headerText.append("Content-Length: ").append(contentLen).append("\r\n")
                    }
                    headerText.append("Connection: close\r\n\r\n")
                    out.write(headerText.toString().toByteArray(Charsets.ISO_8859_1))
                    out.flush()

                    if (method == "HEAD" || body == null) {
                        return
                    }
                    var sent = 0L
                    try {
                        body.byteStream().use { input ->
                            val buf = ByteArray(IO_BUFFER_BYTES)
                            while (!disposed) {
                                val n = input.read(buf)
                                if (n <= 0) break
                                out.write(buf, 0, n)
                                sent += n.toLong()
                            }
                            out.flush()
                        }
                        if (sent > 0L) {
                            record("sent:$sent")
                        }
                    } catch (_: IOException) {
                        // Normal when ExoPlayer seeks or skips and closes the socket.
                        if (sent > 0L) {
                            record("sent_abort:$sent")
                        }
                    }
                }
            } catch (e: Throwable) {
                record("ERR:${e.javaClass.simpleName}:${e.message.orEmpty()}")
                runCatching { writeSimpleResponse(out, 502, "Bad Gateway") }
            }
        }
    }

    private fun writeSimpleResponse(out: BufferedOutputStream, code: Int, reason: String) {
        val raw = "HTTP/1.1 $code $reason\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        out.write(raw.toByteArray(Charsets.ISO_8859_1))
        out.flush()
    }

    private fun defaultMimeType(ext: String): String =
        when (ext.lowercase()) {
            "m4a", "mp4", "aac" -> "audio/mp4"
            "mp3" -> "audio/mpeg"
            "opus", "webm", "weba" -> "audio/webm"
            "ogg", "oga" -> "audio/ogg"
            else -> "application/octet-stream"
        }

    fun dispose() {
        disposed = true
        synchronized(lock) {
            runCatching { serverSocket?.close() }
            serverSocket = null
        }
        synchronized(streams) {
            streams.clear()
        }
        workerPool.shutdownNow()
    }

    companion object {
        private const val MAX_STREAMS = 16
        private const val MAX_TRACE_ENTRIES = 8
        private const val IO_BUFFER_BYTES = 64 * 1024
    }
}
