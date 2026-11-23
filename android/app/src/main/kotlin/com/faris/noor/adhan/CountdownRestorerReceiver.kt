package com.faris.noor.adhan

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Automatically re-pins the persistent Prayer & Countdown notification if the user
 * swipes it away or presses "Clear All" while countdown notifications are enabled.
 */
class CountdownRestorerReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (AlarmStore.isCountdownEnabled(context)) {
            AlarmStore.updateCountdownNotification(context)
        }
    }
}
