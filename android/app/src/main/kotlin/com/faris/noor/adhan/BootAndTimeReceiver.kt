package com.faris.noor.adhan

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.faris.noor.reminders.ReminderBridge
import com.faris.noor.widgets.WidgetStore

/**
 * Listens for device boot, manual clock change, timezone/DST change, or app update.
 * Recomputes the next 7 days of Adhan, Iqama, Pre-Adhan, and Azkar/Salawat reminders
 * natively via com.batoulapps.adhan so alarms survive even if Flutter is never opened.
 */
class BootAndTimeReceiver : BroadcastReceiver() {

    companion object {
        private val ALLOWED_ACTIONS = setOf(
            Intent.ACTION_BOOT_COMPLETED,
            "android.intent.action.QUICKBOOT_POWERON",
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_DATE_CHANGED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
        )
    }

    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (action !in ALLOWED_ACTIONS) return

        try {
            AlarmStore.ensureRollingWindowScheduled(context, forceRecompute = true)
        } catch (_: Exception) {
        }
        try {
            ReminderBridge.ensureRollingWindowScheduled(context, forceRecompute = true)
        } catch (_: Exception) {
        }
        try {
            WidgetStore.refreshAll(context)
        } catch (_: Exception) {
        }
    }
}
