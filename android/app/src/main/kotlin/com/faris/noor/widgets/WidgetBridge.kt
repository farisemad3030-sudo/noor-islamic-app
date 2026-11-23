package com.faris.noor.widgets

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class WidgetBridge(private val context: Context) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL_NAME = "app/widgets"

        fun register(messenger: BinaryMessenger, context: Context) {
            val channel = MethodChannel(messenger, CHANNEL_NAME)
            channel.setMethodCallHandler(WidgetBridge(context.applicationContext))
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getConfig" -> result.success(WidgetStore.getConfigMap(context))
            "saveConfig" -> {
                val theme = call.argument<String>("theme") ?: "dark"
                val showStrip = call.argument<Boolean>("showPrayersStrip") ?: true
                val zikrMode = call.argument<String>("zikrMode") ?: "auto"
                WidgetStore.saveConfig(context, theme, showStrip, zikrMode)
                result.success(true)
            }
            "syncAzkarPools" -> {
                val json = call.argument<String>("json") ?: "{}"
                WidgetStore.saveAzkarPoolsJson(context, json)
                result.success(true)
            }
            "refreshAll" -> {
                WidgetStore.refreshAll(context)
                result.success(true)
            }
            "pinPrayerWidget" -> {
                result.success(requestPin(NextPrayerWidgetProvider::class.java))
            }
            "pinZikrWidget" -> {
                result.success(requestPin(DailyZikrWidgetProvider::class.java))
            }
            "consumeLaunchRoute" -> {
                result.success(WidgetStore.consumePendingLaunchRoute(context))
            }
            else -> result.notImplemented()
        }
    }

    private fun requestPin(providerClass: Class<*>): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        val mgr = AppWidgetManager.getInstance(context)
        if (!mgr.isRequestPinAppWidgetSupported) return false
        return try {
            mgr.requestPinAppWidget(ComponentName(context, providerClass), null, null)
        } catch (_: Exception) {
            false
        }
    }
}
