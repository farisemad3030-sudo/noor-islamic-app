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

    override fun onReceive(context: Context, intent: Intent?) {
        AlarmStore.ensureRollingWindowScheduled(context, forceRecompute = true)
        ReminderBridge.ensureRollingWindowScheduled(context, forceRecompute = true)
        WidgetStore.refreshAll(context)
    }
}
