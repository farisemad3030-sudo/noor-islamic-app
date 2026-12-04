package com.faris.noor.updater

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.NotificationCompat
import androidx.core.content.FileProvider
import com.faris.noor.MainActivity
import com.faris.noor.R
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Native Android bridge for GitHub Releases in-app self-update:
 * - Reads installed versionName & versionCode from PackageManager
 * - Checks/opens Android 8+ REQUEST_INSTALL_PACKAGES permission
 * - Launches the system APK installer via FileProvider
 * - Posts an Android notification when a newer GitHub Release is detected
 */
class AppUpdateBridge(private val context: Context) : MethodChannel.MethodCallHandler {

    companion object {
        private const val CHANNEL = "app/updater"
        private const val UPDATE_NOTIF_CHANNEL_ID = "noor_app_updates_channel"
        private const val UPDATE_NOTIF_ID = 9401

        fun register(messenger: BinaryMessenger, context: Context) {
            val channel = MethodChannel(messenger, CHANNEL)
            channel.setMethodCallHandler(AppUpdateBridge(context.applicationContext))
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getAppVersion" -> handleGetAppVersion(result)
            "canInstallPackages" -> result.success(canInstallPackages())
            "openInstallPermissionSettings" -> handleOpenInstallPermissionSettings(result)
            "installApk" -> handleInstallApk(call, result)
            "showUpdateNotification" -> handleShowUpdateNotification(call, result)
            else -> result.notImplemented()
        }
    }

    private fun handleGetAppVersion(result: MethodChannel.Result) {
        try {
            val pm = context.packageManager
            val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.getPackageInfo(context.packageName, PackageManager.PackageInfoFlags.of(0))
            } else {
                @Suppress("DEPRECATION")
                pm.getPackageInfo(context.packageName, 0)
            }
            val versionName = info.versionName ?: "1.0.0"
            val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                info.longVersionCode
            } else {
                @Suppress("DEPRECATION")
                info.versionCode.toLong()
            }
            result.success(
                mapOf(
                    "versionName" to versionName,
                    "versionCode" to versionCode.toInt()
                )
            )
        } catch (e: Exception) {
            result.error("VERSION_ERR", e.message, null)
        }
    }

    private fun canInstallPackages(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.packageManager.canRequestPackageInstalls()
        } else {
            true
        }
    }

    private fun handleOpenInstallPermissionSettings(result: MethodChannel.Result) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val intent = Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:${context.packageName}")
                ).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                context.startActivity(intent)
            }
            result.success(true)
        } catch (e: Exception) {
            result.error("SETTINGS_ERR", e.message, null)
        }
    }

    private fun handleInstallApk(call: MethodCall, result: MethodChannel.Result) {
        val filePath = call.argument<String>("filePath")
        if (filePath.isNullOrBlank()) {
            result.error("INVALID_ARG", "Missing filePath", null)
            return
        }
        val apkFile = File(filePath)
        if (!apkFile.exists() || !apkFile.isFile || apkFile.length() <= 0L) {
            result.error("FILE_NOT_FOUND", "APK file not found or empty", null)
            return
        }
        try {
            // Strict canonical path containment: only install .apk files inside app's <cache>/updates/
            val allowedDir = File(context.cacheDir, "updates").canonicalFile
            val canonicalApk = apkFile.canonicalFile
            val allowedPrefix = allowedDir.path + File.separator
            if (!canonicalApk.path.startsWith(allowedPrefix) ||
                !canonicalApk.name.lowercase().endsWith(".apk")
            ) {
                result.error("UNTRUSTED_PATH", "APK path outside allowed updates cache", null)
                return
            }

            val contentUri = FileProvider.getUriForFile(
                context,
                "${context.packageName}.fileprovider",
                canonicalApk
            )
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(contentUri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
            result.success(true)
        } catch (e: Exception) {
            result.error("INSTALL_ERR", e.message, null)
        }
    }

    private fun handleShowUpdateNotification(call: MethodCall, result: MethodChannel.Result) {
        val version = call.argument<String>("version")?.trim().orEmpty()
        val notes = call.argument<String>("notes")?.trim().orEmpty()
        try {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val ch = NotificationChannel(
                    UPDATE_NOTIF_CHANNEL_ID,
                    "تحديثات تطبيق نور",
                    NotificationManager.IMPORTANCE_DEFAULT
                ).apply {
                    description = "إشعار عند توفر إصدار جديد من تطبيق نور للتحميل المباشر"
                }
                nm.createNotificationChannel(ch)
            }

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                putExtra("noor_open_route", "/more")
            }
            val pi = PendingIntent.getActivity(
                context,
                UPDATE_NOTIF_ID,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            val title = if (version.isNotEmpty()) {
                "تحديث جديد لتطبيق نور (الإصدار $version)"
            } else {
                "تحديث جديد متاح لتطبيق نور"
            }
            val body = if (notes.isNotEmpty()) {
                notes.lineSequence().firstOrNull { it.isNotBlank() }?.take(120)
                    ?: "اضغط لفتح التطبيق وتحميل التحديث الآن"
            } else {
                "اضغط لفتح التطبيق وتحميل التحديث والتثبيت المباشر"
            }

            val notif = NotificationCompat.Builder(context, UPDATE_NOTIF_CHANNEL_ID)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setAutoCancel(true)
                .setContentIntent(pi)
                .setPriority(NotificationCompat.PRIORITY_DEFAULT)
                .build()

            nm.notify(UPDATE_NOTIF_ID, notif)
            result.success(true)
        } catch (e: Exception) {
            // Best-effort (e.g. if POST_NOTIFICATIONS wasn't granted yet)
            result.success(false)
        }
    }
}
