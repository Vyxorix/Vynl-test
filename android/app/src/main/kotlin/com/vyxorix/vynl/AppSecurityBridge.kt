package com.vyxorix.vynl

import android.app.Activity
import android.content.pm.PackageManager
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Native Android platform biometric bridge for optional app lock.
 * Uses Android's built-in BiometricPrompt (API 28+) with zero extra SDKs.
 */
internal class AppSecurityBridge(
    private val activity: Activity,
) {
    private var activeCancellation: CancellationSignal? = null

    fun onMethodCall(
        call: MethodCall,
        result: MethodChannel.Result,
    ) {
        when (call.method) {
            "canUseBiometric" -> result.success(evaluateBiometricAvailable())
            "authenticateBiometric" -> {
                val reason = call.argument<String>("reason") ?: "Unlock Vynl"
                authenticate(reason, result)
            }
            else -> result.notImplemented()
        }
    }

    private fun evaluateBiometricAvailable(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val manager = activity.getSystemService(BiometricManager::class.java)
                ?: return false
            val status =
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    manager.canAuthenticate(
                        BiometricManager.Authenticators.BIOMETRIC_STRONG or
                            BiometricManager.Authenticators.BIOMETRIC_WEAK,
                    )
                } else {
                    @Suppress("DEPRECATION")
                    manager.canAuthenticate()
                }
            return status == BiometricManager.BIOMETRIC_SUCCESS
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            return activity.packageManager.hasSystemFeature(
                PackageManager.FEATURE_FINGERPRINT,
            )
        }
        return false
    }

    private fun authenticate(
        reason: String,
        result: MethodChannel.Result,
    ) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P ||
            !evaluateBiometricAvailable()
        ) {
            result.success(false)
            return
        }
        activeCancellation?.cancel()
        val cancellation = CancellationSignal()
        activeCancellation = cancellation

        var completed = false
        val finish: (Boolean) -> Unit = { success ->
            if (!completed) {
                completed = true
                if (activeCancellation === cancellation) {
                    activeCancellation = null
                }
                result.success(success)
            }
        }

        try {
            val executor = ContextCompat.getMainExecutor(activity)
            val builder =
                BiometricPrompt.Builder(activity)
                    .setTitle("Unlock Vynl")
                    .setDescription(reason)
                    .setNegativeButton(
                        "Use PIN",
                        executor,
                    ) { _, _ -> finish(false) }

            builder.build().authenticate(
                cancellation,
                executor,
                object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(
                        authResult: BiometricPrompt.AuthenticationResult?,
                    ) {
                        finish(true)
                    }

                    override fun onAuthenticationError(
                        errorCode: Int,
                        errString: CharSequence?,
                    ) {
                        finish(false)
                    }

                    override fun onAuthenticationFailed() {
                        // Keep prompt open so Android handles retry limits.
                    }
                },
            )
        } catch (_: Exception) {
            finish(false)
        }
    }

    fun dispose() {
        activeCancellation?.cancel()
        activeCancellation = null
    }

    companion object {
        const val CHANNEL_NAME = "com.vyxorix.vynl/app_security"
    }
}
