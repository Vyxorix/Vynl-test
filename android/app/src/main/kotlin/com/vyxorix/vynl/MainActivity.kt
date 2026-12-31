package com.vyxorix.vynl

import android.content.Intent
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private var localAudioBridge: LocalAudioBridge? = null
    private var audioEffectsBridge: AudioEffectsBridge? = null
    private var appSecurityBridge: AppSecurityBridge? = null
    private var platformActionsBridge: PlatformActionsBridge? = null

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

        val effectsBridge = AudioEffectsBridge(this)
        audioEffectsBridge = effectsBridge
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            AudioEffectsBridge.CHANNEL_NAME,
        ).setMethodCallHandler { call, result ->
            effectsBridge.onMethodCall(call, result)
        }
        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            AudioEffectsBridge.VISUALIZER_CHANNEL_NAME,
        ).setStreamHandler(effectsBridge)

        val securityBridge = AppSecurityBridge(this)
        appSecurityBridge = securityBridge
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            AppSecurityBridge.CHANNEL_NAME,
        ).setMethodCallHandler { call, result ->
            securityBridge.onMethodCall(call, result)
        }

        val actionsBridge = PlatformActionsBridge(applicationContext)
        actionsBridge.recordLaunchIntent(intent)
        platformActionsBridge = actionsBridge
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            PlatformActionsBridge.METHOD_CHANNEL,
        ).setMethodCallHandler { call, result ->
            actionsBridge.onMethodCall(call, result)
        }
        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            PlatformActionsBridge.EVENT_CHANNEL,
        ).setStreamHandler(actionsBridge)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        platformActionsBridge?.handleNewIntent(intent)
    }

    override fun onPause() {
        audioEffectsBridge?.pauseVisualizer()
        super.onPause()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        val effectsHandled =
            audioEffectsBridge?.handlePermissionResult(
                requestCode = requestCode,
                grantResults = grantResults,
            ) == true
        if (effectsHandled) {
            return
        }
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
        platformActionsBridge?.dispose()
        platformActionsBridge = null
        appSecurityBridge?.dispose()
        appSecurityBridge = null
        audioEffectsBridge?.dispose()
        audioEffectsBridge = null
        localAudioBridge?.dispose()
        localAudioBridge = null
        super.onDestroy()
    }
}
