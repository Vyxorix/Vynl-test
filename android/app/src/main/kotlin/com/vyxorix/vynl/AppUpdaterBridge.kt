package com.vyxorix.vynl

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Handles app-private APK storage, Android package-installer handoff via
 * scoped FileProvider, and safe HTTPS external link opening for releases.
 */
internal class AppUpdaterBridge(
    private val context: Context,
) {
    fun onMethodCall(
        call: MethodCall,
        result: MethodChannel.Result,
    ) {
        when (call.method) {
            "getUpdatesDir" -> {
                val dir = updatesDir()
                if (!dir.exists()) {
                    dir.mkdirs()
                }
                result.success(dir.absolutePath)
            }
            "canRequestPackageInstalls" -> {
                val allowed =
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        context.packageManager.canRequestPackageInstalls()
                    } else {
                        true
                    }
                result.success(allowed)
            }
            "openInstallPermissionSettings" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    val intent =
                        Intent(
                            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                            Uri.parse("package:${context.packageName}"),
                        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    runCatching { context.startActivity(intent) }
                }
                result.success(null)
            }
            "installApk" -> {
                val path = call.argument<String>("path")?.trim().orEmpty()
                result.success(launchApkInstaller(path))
            }
            "openUrl" -> {
                val url = call.argument<String>("url")?.trim().orEmpty()
                result.success(openHttpsUrl(url))
            }
            "clearUpdatesDir" -> {
                val dir = updatesDir()
                if (dir.exists()) {
                    dir.listFiles()?.forEach { file -> runCatching { file.delete() } }
                }
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun updatesDir(): File = File(context.cacheDir, UPDATES_FOLDER)

    private fun launchApkInstaller(rawPath: String): Boolean {
        if (rawPath.isEmpty()) return false
        return runCatching {
            val dir = updatesDir().canonicalFile
            val file = File(rawPath).canonicalFile
            if (!file.exists() || !file.isFile) return false
            if (!file.extension.equals("apk", ignoreCase = true)) return false
            if (!file.path.startsWith(dir.path + File.separator)) return false
            val authority = "${context.packageName}.fileprovider"
            val contentUri = FileProvider.getUriForFile(context, authority, file)
            val intent =
                Intent(Intent.ACTION_VIEW)
                    .setDataAndType(contentUri, APK_MIME_TYPE)
                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(intent)
            true
        }.getOrDefault(false)
    }

    private fun openHttpsUrl(rawUrl: String): Boolean {
        val uri = runCatching { Uri.parse(rawUrl) }.getOrNull() ?: return false
        if (!uri.scheme.equals("https", ignoreCase = true)) return false
        return runCatching {
            val intent =
                Intent(Intent.ACTION_VIEW, uri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(intent)
            true
        }.getOrDefault(false)
    }

    fun dispose() {}

    companion object {
        const val CHANNEL_NAME = "com.vyxorix.vynl/app_updater"
        private const val UPDATES_FOLDER = "vynl_updates"
        private const val APK_MIME_TYPE = "application/vnd.android.package-archive"
    }
}
