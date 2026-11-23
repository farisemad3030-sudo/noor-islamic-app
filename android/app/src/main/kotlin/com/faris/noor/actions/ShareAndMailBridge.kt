package com.faris.noor.actions

import android.app.Activity
import android.content.Context
import android.content.Intent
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
                val subject = call.argument<String>("subject") ?: "الإبلاغ عن خطأ — تطبيق نور"
                val body = call.argument<String>("body") ?: ""
                val ok = openMailComposer(subject, body)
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

    private fun openMailComposer(subject: String, body: String): Boolean {
        return try {
            val mailUri = Uri.parse(
                "mailto:?subject=${Uri.encode(subject)}&body=${Uri.encode(body)}"
            )
            val intent = Intent(Intent.ACTION_SENDTO, mailUri).apply {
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
}
