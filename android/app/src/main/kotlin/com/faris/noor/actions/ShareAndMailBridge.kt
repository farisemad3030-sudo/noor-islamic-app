package com.faris.noor.actions

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.hardware.GeomagneticField
import android.net.Uri
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference

class ShareAndMailBridge(
    private val context: Context,
    private val activityRef: WeakReference<Activity>?,
) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL_NAME = "app/noor_actions"
        const val SUPPORT_EMAIL = "FarisEmad2019@gmail.com"
        const val SUPPORT_WHATSAPP_DIGITS = "201020933516"

        fun register(messenger: BinaryMessenger, activity: Activity) {
            val channel = MethodChannel(messenger, CHANNEL_NAME)
            channel.setMethodCallHandler(
                ShareAndMailBridge(activity.applicationContext, WeakReference(activity))
            )
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "shareText" -> {
                val text = call.argument<String>("text") ?: ""
                val subject = call.argument<String>("subject") ?: "نور"
                val ok = sharePlainText(subject, text)
                result.success(ok)
            }
            "reportError" -> {
                val email = call.argument<String>("email")?.trim()?.ifEmpty { SUPPORT_EMAIL }
                    ?: SUPPORT_EMAIL
                val subject = call.argument<String>("subject") ?: "الإبلاغ عن خطأ — تطبيق نور"
                val body = call.argument<String>("body") ?: ""
                val ok = openMailComposer(email, subject, body)
                result.success(ok)
            }
            "reportErrorWhatsApp" -> {
                val phone = call.argument<String>("phone") ?: SUPPORT_WHATSAPP_DIGITS
                val message = call.argument<String>("message") ?: ""
                val ok = openWhatsAppReport(phone, message)
                result.success(ok)
            }
            "setKeepScreenOn" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                val activity = activityRef?.get()
                if (activity != null) {
                    activity.runOnUiThread {
                        if (enabled) {
                            activity.window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            activity.window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                    }
                    result.success(true)
                } else {
                    result.success(false)
                }
            }
            "getMagneticDeclination" -> {
                val lat = (call.argument<Number>("lat"))?.toFloat()
                val lng = (call.argument<Number>("lng"))?.toFloat()
                val alt = (call.argument<Number>("alt"))?.toFloat() ?: 0f
                if (lat == null || lng == null) {
                    result.success(0.0)
                } else {
                    val field = GeomagneticField(lat, lng, alt, System.currentTimeMillis())
                    result.success(field.declination.toDouble())
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun sharePlainText(subject: String, text: String): Boolean {
        return try {
            val sendIntent = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_SUBJECT, subject)
                putExtra(Intent.EXTRA_TEXT, text)
            }
            val chooser = Intent.createChooser(sendIntent, subject).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(chooser)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun openMailComposer(email: String, subject: String, body: String): Boolean {
        return try {
            val mailUri = Uri.parse(
                "mailto:${Uri.encode(email)}?subject=${Uri.encode(subject)}&body=${Uri.encode(body)}"
            )
            val intent = Intent(Intent.ACTION_SENDTO, mailUri).apply {
                putExtra(Intent.EXTRA_EMAIL, arrayOf(email))
                putExtra(Intent.EXTRA_SUBJECT, subject)
                putExtra(Intent.EXTRA_TEXT, body)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            if (intent.resolveActivity(context.packageManager) != null) {
                context.startActivity(intent)
                true
            } else {
                false
            }
        } catch (_: Exception) {
            false
        }
    }

    private fun openWhatsAppReport(phone: String, message: String): Boolean {
        val digits = phone.filter { it.isDigit() }.ifEmpty { SUPPORT_WHATSAPP_DIGITS }
        val waUri = Uri.parse("https://wa.me/$digits?text=${Uri.encode(message)}")
        val pm = context.packageManager

        // Prefer native WhatsApp / WhatsApp Business directly, then fall back to generic https handoff.
        val candidates = listOf(
            Intent(Intent.ACTION_VIEW, waUri).setPackage("com.whatsapp"),
            Intent(Intent.ACTION_VIEW, waUri).setPackage("com.whatsapp.w4b"),
            Intent(Intent.ACTION_VIEW, waUri),
        )
        for (intent in candidates) {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            if (intent.resolveActivity(pm) != null) {
                try {
                    context.startActivity(intent)
                    return true
                } catch (_: Exception) {
                    // Try next handler
                }
            }
        }
        return false
    }
}
