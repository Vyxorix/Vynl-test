package com.vyxorix.vynl

import android.content.Intent
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private var localAudioBridge: LocalAudioBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val bridge = LocalAudioBridge(this)
        localAudioBridge = bridge

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            LocalAudioBridge.CHANNEL_NAME,
        ).setMethodCallHandler { call, result ->
            bridge.onMethodCall(call, result)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        val handled =
            localAudioBridge?.handlePermissionResult(
                requestCode = requestCode,
                permissions = permissions,
                grantResults = grantResults,
            ) == true
        if (!handled) {
            super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(
        requestCode: Int,
        resultCode: Int,
        data: Intent?,
    ) {
        val handled =
            localAudioBridge?.handleActivityResult(
                requestCode = requestCode,
                resultCode = resultCode,
                data = data,
            ) == true
        if (!handled) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun onDestroy() {
        localAudioBridge?.dispose()
        localAudioBridge = null
        super.onDestroy()
    }
}
