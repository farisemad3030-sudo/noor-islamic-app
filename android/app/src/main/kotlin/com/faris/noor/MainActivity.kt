package com.faris.noor

import android.content.Intent
import android.os.Build
import android.os.Bundle
import com.faris.noor.actions.ShareAndMailBridge
import com.faris.noor.adhan.AdhanBridge
import com.faris.noor.reminders.ReminderBridge
import com.faris.noor.updater.AppUpdateBridge
import com.faris.noor.widgets.WidgetBridge
import com.faris.noor.widgets.WidgetStore
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : AudioServiceActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            // Prevent Xiaomi HyperOS / MIUI ForceDark from inverting Flutter images.
            window.decorView.isForceDarkAllowed = false
        }
        captureLaunchRoute(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureLaunchRoute(intent)
    }

    companion object {
        private val ALLOWED_LAUNCH_ROUTES = setOf(
            "/home",
            "/quran",
            "/azkar",
            "/more",
            "/prayer-times",
            "/prayer-settings",
            "/reminder-check",
            "/extras/qibla",
            "/extras/tasbeeh",
            "/extras/names",
            "/extras/tracker",
            "/extras/reminders",
            "/extras/widgets",
            "/extras/sources",
        )
    }

    private fun captureLaunchRoute(intent: Intent?) {
        val route = intent?.getStringExtra("noor_open_route")?.trim()
        if (!route.isNullOrBlank() && route in ALLOWED_LAUNCH_ROUTES) {
            WidgetStore.setPendingLaunchRoute(applicationContext, route)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        AdhanBridge.register(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
        ShareAndMailBridge.register(flutterEngine.dartExecutor.binaryMessenger, this)
        ReminderBridge.register(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
        WidgetBridge.register(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
        AppUpdateBridge.register(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
    }
}
