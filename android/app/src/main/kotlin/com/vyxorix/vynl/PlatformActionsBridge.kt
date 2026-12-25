package com.vyxorix.vynl

import android.content.Intent
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Delivers verified `vynl://` deep-link and app-shortcut URIs to Flutter.
 */
internal class PlatformActionsBridge : EventChannel.StreamHandler {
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
        if (data.scheme != "vynl") {
            return null
        }
        return data.toString()
    }

    companion object {
        const val METHOD_CHANNEL = "com.vyxorix.vynl/platform_actions"
        const val EVENT_CHANNEL = "com.vyxorix.vynl/platform_actions_events"
    }
}
