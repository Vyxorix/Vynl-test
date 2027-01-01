package com.vyxorix.vynl

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.audiofx.BassBoost
import android.media.audiofx.DynamicsProcessing
import android.media.audiofx.Equalizer
import android.media.audiofx.Virtualizer
import android.media.audiofx.Visualizer
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.math.hypot
import kotlin.math.log10

internal class AudioEffectsBridge(
    private val activity: Activity,
) : EventChannel.StreamHandler {
    private val mainHandler = Handler(Looper.getMainLooper())
    private var eventSink: EventChannel.EventSink? = null
    private var pendingVisualizerPermissionResult: MethodChannel.Result? = null

    private var currentSessionId: Int = 0
    private var dynamicsProcessing: DynamicsProcessing? = null
    private var legacyEqualizer: Equalizer? = null
    private var bassBoost: BassBoost? = null
    private var virtualizer: Virtualizer? = null
    private var visualizer: Visualizer? = null
    private var visualizerRequested: Boolean = false

    private var eqBackend: String = BACKEND_NONE
    private var eqSupported: Boolean = false
    private var preampSupported: Boolean = false
    private var balanceSupported: Boolean = false
    private var bassBoostSupported: Boolean = false
    private var virtualizerSupported: Boolean = false
    private var bandCount: Int = 0
    private var centerFrequenciesHz: List<Int> = emptyList()
    private var minGainDb: Double = -12.0
    private var maxGainDb: Double = 12.0

    fun onMethodCall(
        call: MethodCall,
        result: MethodChannel.Result,
    ) {
        when (call.method) {
            "attachSession" -> {
                val sessionId = (call.argument<Number>("sessionId")?.toInt()) ?: 0
                attachToSession(sessionId)
                result.success(buildCapabilitiesMap())
            }
            "getCapabilities" -> result.success(buildCapabilitiesMap())
            "refreshOutputDevice" -> result.success(detectActiveOutputDevice())
            "applySettings" -> {
                applySettings(
                    enabled = call.argument<Boolean>("enabled") ?: false,
                    preampDb = (call.argument<Number>("preampDb")?.toDouble()) ?: 0.0,
                    balance = (call.argument<Number>("balance")?.toDouble()) ?: 0.0,
                    bandGainsDb = call.argument<List<Number>>("bandGainsDb")
                        ?.map { it.toDouble() }
                        .orEmpty(),
                    bassBoostStrength = (call.argument<Number>("bassBoost")?.toDouble()) ?: 0.0,
                    virtualizerStrength = (call.argument<Number>("virtualizer")?.toDouble()) ?: 0.0,
                )
                result.success(buildCapabilitiesMap())
            }
            "checkVisualizerPermission" -> result.success(hasVisualizerPermission())
            "requestVisualizerPermission" -> requestVisualizerPermission(result)
            "setVisualizerEnabled" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                visualizerRequested = enabled
                val active = updateVisualizerState()
                result.success(
                    mapOf(
                        "active" to active,
                        "hasPermission" to hasVisualizerPermission(),
                    ),
                )
            }
            else -> result.notImplemented()
        }
    }

    override fun onListen(
        arguments: Any?,
        events: EventChannel.EventSink?,
    ) {
        eventSink = events
        updateVisualizerState()
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
        releaseVisualizer()
    }

    fun pauseVisualizer() {
        releaseVisualizer()
    }

    fun handlePermissionResult(
        requestCode: Int,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != REQUEST_CODE_VISUALIZER) {
            return false
        }
        val pending = pendingVisualizerPermissionResult ?: return true
        pendingVisualizerPermissionResult = null
        val granted =
            grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
        if (granted) {
            updateVisualizerState()
        }
        pending.success(granted)
        return true
    }

    private fun attachToSession(sessionId: Int) {
        if (sessionId == currentSessionId && (eqSupported || bassBoostSupported || virtualizerSupported)) {
            return
        }
        releaseAllEffects()
        currentSessionId = sessionId
        if (sessionId <= 0) {
            return
        }

        setupEqualizer(sessionId)
        setupBassBoost(sessionId)
        setupVirtualizer(sessionId)
        updateVisualizerState()
    }

    private fun setupEqualizer(sessionId: Int) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            try {
                val config =
                    DynamicsProcessing.Config.Builder(
                        DynamicsProcessing.VARIANT_FAVOR_FREQUENCY_RESOLUTION,
                        2,
                        false,
                        0,
                        false,
                        0,
                        true,
                        ISO_10_BAND_CUTOFF_HZ.size,
                        false,
                    ).build()
                val dp = DynamicsProcessing(0, sessionId, config)
                val eq = dp.getPostEqByChannelIndex(0)
                for (i in ISO_10_BAND_CUTOFF_HZ.indices) {
                    val band = eq.getBand(i)
                    band.isEnabled = true
                    band.cutoffFrequency = ISO_10_BAND_CUTOFF_HZ[i].toFloat()
                    band.gain = 0f
                    eq.setBand(i, band)
                }
                eq.isEnabled = true
                dp.setPostEqAllChannelsTo(eq)
                dp.enabled = false
                dynamicsProcessing = dp
                eqBackend = BACKEND_DYNAMICS_PROCESSING
                eqSupported = true
                preampSupported = true
                balanceSupported = true
                bandCount = ISO_10_BAND_CUTOFF_HZ.size
                centerFrequenciesHz = ISO_10_BAND_CENTER_HZ
                minGainDb = -12.0
                maxGainDb = 12.0
                return
            } catch (_: Throwable) {
                releaseDynamicsProcessing()
            }
        }

        try {
            val eq = Equalizer(0, sessionId)
            val bands = eq.numberOfBands.toInt()
            val range = eq.bandLevelRange
            val centers = ArrayList<Int>(bands)
            for (i in 0 until bands) {
                centers.add((eq.getCenterFreq(i.toShort()) / 1000).coerceAtLeast(1))
            }
            eq.enabled = false
            legacyEqualizer = eq
            eqBackend = BACKEND_LEGACY_EQUALIZER
            eqSupported = bands > 0
            preampSupported = false
            balanceSupported = false
            bandCount = bands
            centerFrequenciesHz = centers
            minGainDb = if (range.size >= 2) range[0] / 100.0 else -15.0
            maxGainDb = if (range.size >= 2) range[1] / 100.0 else 15.0
        } catch (_: Throwable) {
            releaseLegacyEqualizer()
        }
    }

    private fun setupBassBoost(sessionId: Int) {
        try {
            val bb = BassBoost(0, sessionId)
            val supported = bb.strengthSupported
            bb.enabled = false
            if (supported) {
                bassBoost = bb
                bassBoostSupported = true
            } else {
                bb.release()
                bassBoostSupported = false
            }
        } catch (_: Throwable) {
            bassBoost?.release()
            bassBoost = null
            bassBoostSupported = false
        }
    }

    private fun setupVirtualizer(sessionId: Int) {
        try {
            val virt = Virtualizer(0, sessionId)
            val supported = virt.strengthSupported
            virt.enabled = false
            if (supported) {
                virtualizer = virt
                virtualizerSupported = true
            } else {
                virt.release()
                virtualizerSupported = false
            }
        } catch (_: Throwable) {
            virtualizer?.release()
            virtualizer = null
            virtualizerSupported = false
        }
    }

    private fun applySettings(
        enabled: Boolean,
        preampDb: Double,
        balance: Double,
        bandGainsDb: List<Double>,
        bassBoostStrength: Double,
        virtualizerStrength: Double,
    ) {
        val clampedPreamp = preampDb.coerceIn(-12.0, 12.0).toFloat()
        val clampedBalance = balance.coerceIn(-1.0, 1.0).toFloat()
        val leftAttenDb = if (clampedBalance > 0f) -24f * clampedBalance else 0f
        val rightAttenDb = if (clampedBalance < 0f) -24f * (-clampedBalance) else 0f

        val dp = dynamicsProcessing
        if (dp != null) {
            try {
                if (enabled) {
                    dp.setInputGainByChannelIndex(0, clampedPreamp + leftAttenDb)
                    dp.setInputGainByChannelIndex(1, clampedPreamp + rightAttenDb)
                } else {
                    dp.setInputGainAllChannelsTo(0f)
                }
                val eq = dp.getPostEqByChannelIndex(0)
                for (i in 0 until bandCount) {
                    val band = eq.getBand(i)
                    val targetGain =
                        if (enabled && i < bandGainsDb.size) {
                            bandGainsDb[i].coerceIn(minGainDb, maxGainDb).toFloat()
                        } else {
                            0f
                        }
                    band.isEnabled = enabled
                    band.gain = targetGain
                    eq.setBand(i, band)
                }
                eq.isEnabled = enabled
                dp.setPostEqAllChannelsTo(eq)
                dp.enabled = enabled
            } catch (_: Throwable) {
                // Keep playback unaffected if OEM DSP rejects an update.
            }
        }

        val eq = legacyEqualizer
        if (eq != null) {
            try {
                for (i in 0 until bandCount) {
                    val gainDb =
                        if (enabled && i < bandGainsDb.size) {
                            bandGainsDb[i].coerceIn(minGainDb, maxGainDb)
                        } else {
                            0.0
                        }
                    val millibels = (gainDb * 100.0).toInt().toShort()
                    eq.setBandLevel(i.toShort(), millibels)
                }
                eq.enabled = enabled
            } catch (_: Throwable) {
            }
        }

        val bb = bassBoost
        if (bb != null && bassBoostSupported) {
            try {
                val strength = (bassBoostStrength.coerceIn(0.0, 1.0) * 1000.0).toInt().toShort()
                bb.setStrength(if (enabled) strength else 0)
                bb.enabled = enabled && strength > 0
            } catch (_: Throwable) {
            }
        }

        val virt = virtualizer
        if (virt != null && virtualizerSupported) {
            try {
                val strength = (virtualizerStrength.coerceIn(0.0, 1.0) * 1000.0).toInt().toShort()
                virt.setStrength(if (enabled) strength else 0)
                virt.enabled = enabled && strength > 0
            } catch (_: Throwable) {
            }
        }
    }

    private fun hasVisualizerPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            activity,
            Manifest.permission.RECORD_AUDIO,
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun requestVisualizerPermission(result: MethodChannel.Result) {
        if (hasVisualizerPermission()) {
            result.success(true)
            return
        }
        if (pendingVisualizerPermissionResult != null) {
            result.error("PERMISSION_IN_PROGRESS", "Permission dialog already open", null)
            return
        }
        pendingVisualizerPermissionResult = result
        ActivityCompat.requestPermissions(
            activity,
            arrayOf(Manifest.permission.RECORD_AUDIO),
            REQUEST_CODE_VISUALIZER,
        )
    }

    private fun updateVisualizerState(): Boolean {
        if (!visualizerRequested || eventSink == null || currentSessionId <= 0 || !hasVisualizerPermission()) {
            releaseVisualizer()
            return false
        }
        if (visualizer != null) {
            return true
        }
        return try {
            val sizeRange = Visualizer.getCaptureSizeRange()
            val captureSize =
                sizeRange.getOrNull(1)?.coerceAtMost(512)?.coerceAtLeast(sizeRange[0]) ?: 256
            val captureRate = (Visualizer.getMaxCaptureRate() / 2).coerceAtMost(20000)

            val vis = Visualizer(currentSessionId)
            vis.captureSize = captureSize
            vis.setDataCaptureListener(
                object : Visualizer.OnDataCaptureListener {
                    override fun onWaveFormDataCapture(
                        visualizer: Visualizer?,
                        waveform: ByteArray?,
                        samplingRate: Int,
                    ) {
                    }

                    override fun onFftDataCapture(
                        visualizer: Visualizer?,
                        fft: ByteArray?,
                        samplingRate: Int,
                    ) {
                        if (fft == null || fft.size < 4) return
                        val bars = computeNormalizedBars(fft, VISUALIZER_BAR_COUNT)
                        mainHandler.post {
                            eventSink?.success(bars)
                        }
                    }
                },
                captureRate,
                false,
                true,
            )
            vis.enabled = true
            visualizer = vis
            true
        } catch (_: Throwable) {
            releaseVisualizer()
            false
        }
    }

    private fun computeNormalizedBars(
        fft: ByteArray,
        barCount: Int,
    ): List<Double> {
        val bins = (fft.size / 2) - 1
        if (bins <= 0) return List(barCount) { 0.0 }
        val result = ArrayList<Double>(barCount)
        for (bar in 0 until barCount) {
            val start = ((bar.toDouble() / barCount) * bins).toInt().coerceIn(0, bins - 1)
            val end = (((bar + 1).toDouble() / barCount) * bins).toInt().coerceIn(start + 1, bins)
            var peak = 0.0
            for (k in start until end) {
                val re = fft[k * 2].toDouble()
                val im = fft[k * 2 + 1].toDouble()
                val mag = hypot(re, im)
                if (mag > peak) peak = mag
            }
            val db = if (peak > 1e-4) 20.0 * log10(peak / 128.0) else -60.0
            val normalized = ((db + 48.0) / 48.0).coerceIn(0.0, 1.0)
            result.add(normalized)
        }
        return result
    }

    private fun detectActiveOutputDevice(): Map<String, Any?> {
        return try {
            val am =
                activity.applicationContext.getSystemService(Context.AUDIO_SERVICE)
                    as? AudioManager ?: return defaultSpeakerDevice()
            val devices = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
            val usbDevice =
                devices.firstOrNull {
                    it.type == AudioDeviceInfo.TYPE_USB_DEVICE ||
                        it.type == AudioDeviceInfo.TYPE_USB_HEADSET ||
                        it.type == AudioDeviceInfo.TYPE_USB_ACCESSORY
                }
            val btDevice =
                devices.firstOrNull {
                    it.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP ||
                        (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                            it.type == AudioDeviceInfo.TYPE_BLE_HEADSET)
                }
            val wiredDevice =
                devices.firstOrNull {
                    it.type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES ||
                        it.type == AudioDeviceInfo.TYPE_WIRED_HEADSET
                }
            when {
                usbDevice != null -> buildDeviceMap("usb", "USB audio", usbDevice)
                btDevice != null -> buildDeviceMap("bluetooth", "Bluetooth audio", btDevice)
                wiredDevice != null -> buildDeviceMap("wired", "Wired headphones", wiredDevice)
                else -> defaultSpeakerDevice()
            }
        } catch (_: Throwable) {
            defaultSpeakerDevice()
        }
    }

    private fun buildDeviceMap(
        id: String,
        label: String,
        device: AudioDeviceInfo,
    ): Map<String, Any?> {
        val rawProduct = device.productName?.toString()?.trim()
        val productName = if (!rawProduct.isNullOrBlank()) rawProduct else null
        val maxRate = device.sampleRates.maxOrNull()
        val sampleRateHint =
            if (maxRate != null && maxRate > 0) {
                if (maxRate % 1000 == 0) {
                    "${maxRate / 1000} kHz max"
                } else {
                    "${"%.1f".format(maxRate / 1000.0)} kHz max"
                }
            } else {
                null
            }
        val encSet = device.encodings.toSet()
        val encodingHint =
            when {
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                    encSet.contains(android.media.AudioFormat.ENCODING_PCM_32BIT) -> "PCM 32-bit"
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                    encSet.contains(android.media.AudioFormat.ENCODING_PCM_24BIT_PACKED) -> "PCM 24-bit"
                encSet.contains(android.media.AudioFormat.ENCODING_PCM_FLOAT) -> "PCM Float"
                encSet.contains(android.media.AudioFormat.ENCODING_PCM_16BIT) -> "PCM 16-bit"
                else -> null
            }
        return mapOf(
            "id" to id,
            "label" to label,
            "productName" to productName,
            "sampleRateHint" to sampleRateHint,
            "encodingHint" to encodingHint,
        )
    }

    private fun defaultSpeakerDevice(): Map<String, Any?> =
        mapOf("id" to "speaker", "label" to "Phone speaker")

    private fun buildCapabilitiesMap(): Map<String, Any?> {
        return mapOf(
            "sessionAttached" to (currentSessionId > 0),
            "eqSupported" to eqSupported,
            "eqBackend" to eqBackend,
            "preampSupported" to preampSupported,
            "balanceSupported" to balanceSupported,
            "bassBoostSupported" to bassBoostSupported,
            "virtualizerSupported" to virtualizerSupported,
            "bandCount" to bandCount,
            "centerFrequenciesHz" to centerFrequenciesHz,
            "minGainDb" to minGainDb,
            "maxGainDb" to maxGainDb,
            "visualizerPermissionGranted" to hasVisualizerPermission(),
            "visualizerSupported" to (currentSessionId > 0),
            "activeDevice" to detectActiveOutputDevice(),
        )
    }

    private fun releaseVisualizer() {
        try {
            visualizer?.enabled = false
            visualizer?.release()
        } catch (_: Throwable) {
        }
        visualizer = null
    }

    private fun releaseDynamicsProcessing() {
        try {
            dynamicsProcessing?.release()
        } catch (_: Throwable) {
        }
        dynamicsProcessing = null
    }

    private fun releaseLegacyEqualizer() {
        try {
            legacyEqualizer?.release()
        } catch (_: Throwable) {
        }
        legacyEqualizer = null
    }

    private fun releaseAllEffects() {
        releaseVisualizer()
        releaseDynamicsProcessing()
        releaseLegacyEqualizer()
        try {
            bassBoost?.release()
        } catch (_: Throwable) {
        }
        bassBoost = null
        try {
            virtualizer?.release()
        } catch (_: Throwable) {
        }
        virtualizer = null
        eqBackend = BACKEND_NONE
        eqSupported = false
        preampSupported = false
        balanceSupported = false
        bassBoostSupported = false
        virtualizerSupported = false
        bandCount = 0
        centerFrequenciesHz = emptyList()
    }

    fun dispose() {
        pendingVisualizerPermissionResult = null
        eventSink = null
        releaseAllEffects()
        currentSessionId = 0
    }

    companion object {
        const val CHANNEL_NAME = "com.vyxorix.vynl/audio_effects"
        const val VISUALIZER_CHANNEL_NAME = "com.vyxorix.vynl/audio_visualizer"
        private const val REQUEST_CODE_VISUALIZER = 4205
        private const val BACKEND_NONE = "none"
        private const val BACKEND_DYNAMICS_PROCESSING = "dynamics_processing"
        private const val BACKEND_LEGACY_EQUALIZER = "legacy_equalizer"
        private const val VISUALIZER_BAR_COUNT = 24
        private val ISO_10_BAND_CENTER_HZ =
            listOf(31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000)
        private val ISO_10_BAND_CUTOFF_HZ =
            listOf(45, 90, 180, 355, 710, 1400, 2800, 5600, 11200, 20000)
    }
}
