package com.vyxorix.vynl

import android.content.Context
import android.content.Intent
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Delivers verified `vynl://` deep-link and app-shortcut URIs to Flutter and
 * pushes Now Playing snapshots to the home-screen widget.
 */
internal class PlatformActionsBridge(
    private val context: Context,
) : EventChannel.StreamHandler {
    private var initialUri: String? = null
    private var eventSink: EventChannel.EventSink? = null

    fun recordLaunchIntent(intent: Intent?) {
        val uri = extractSupportedUri(intent) ?: return
        initialUri = uri
    }

    fun handleNewIntent(intent: Intent?) {
        val uri = extractSupportedUri(intent) ?: return
        val sink = eventSink
        if (sink != null) {
            sink.success(uri)
        } else {
            initialUri = uri
        }
    }

    fun onMethodCall(
        call: MethodCall,
        result: MethodChannel.Result,
    ) {
        when (call.method) {
            "consumeInitialUri" -> {
                val uri = initialUri
                initialUri = null
                result.success(uri)
            }
            "updateNowPlayingWidget" -> {
                val title = call.argument<String>("title")
                val artist = call.argument<String>("artist")
                val artworkPath = call.argument<String>("artworkPath")
                val isPlaying = call.argument<Boolean>("isPlaying") ?: false
                VynlNowPlayingWidgetProvider.updateFromPlayback(
                    context = context,
                    title = title,
                    artist = artist,
                    artworkPath = artworkPath,
                    isPlaying = isPlaying,
                )
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    override fun onListen(
        arguments: Any?,
        events: EventChannel.EventSink?,
    ) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    fun dispose() {
        eventSink = null
    }

    private fun extractSupportedUri(intent: Intent?): String? {
        if (intent?.action != Intent.ACTION_VIEW) {
            return null
        }
        val data = intent.data ?: return null
        val scheme = data.scheme?.lowercase() ?: return null
        return when (scheme) {
            "vynl" -> data.toString()
            "content", "file" -> {
                val mime = intent.type?.lowercase().orEmpty()
                if (mime.startsWith("audio/") || isAudioPath(data.path)) {
                    data.toString()
                } else {
                    null
                }
            }
            else -> null
        }
    }

    private fun isAudioPath(rawPath: String?): Boolean {
        val lower = rawPath?.lowercase() ?: return false
        return lower.endsWith(".mp3") ||
            lower.endsWith(".flac") ||
            lower.endsWith(".wav") ||
            lower.endsWith(".m4a") ||
            lower.endsWith(".aac") ||
            lower.endsWith(".ogg") ||
            lower.endsWith(".opus") ||
            lower.endsWith(".alac")
    }

    companion object {
        const val METHOD_CHANNEL = "com.vyxorix.vynl/platform_actions"
        const val EVENT_CHANNEL = "com.vyxorix.vynl/platform_actions_events"
    }
}
