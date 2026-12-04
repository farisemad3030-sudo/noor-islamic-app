package com.faris.noor.adhan

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import com.faris.noor.MainActivity
import com.faris.noor.R
import com.faris.noor.widgets.WidgetStore

class AdhanAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val type = intent.getStringExtra("type") ?: "ADHAN"
        val prayer = intent.getStringExtra("prayer") ?: "fajr"
        val prayerTitleAr = intent.getStringExtra("prayerTitleAr") ?: "الصلاة"
        val sound = intent.getStringExtra("sound")
            ?: if (type == "IQAMA") "iqama_chime" else "adhan_full"
        val id = intent.getIntExtra("id", 9100)

        try {
            AlarmStore.ensureChannels(context)

            if (type == "PRE_ADHAN") {
                postPreAdhanNotification(context, id, prayerTitleAr)
            } else {
                AdhanPlaybackService.start(
                    context = context,
                    type = type,
                    prayer = prayer,
                    prayerTitleAr = prayerTitleAr,
                    sound = sound
                )
            }
        } catch (_: Exception) {
            // Isolate playback/notification failure so rolling reschedule still executes.
        }

        // Auto-extend rolling 7-day alarm schedule when < 3 days remain, then refresh
        // the persistent countdown notification & home-screen widgets.
        try {
            AlarmStore.ensureRollingWindowScheduled(context, forceRecompute = false)
        } catch (_: Exception) {
        }
        try {
            AlarmStore.updateCountdownNotification(context)
        } catch (_: Exception) {
        }
        try {
            WidgetStore.refreshAll(context)
        } catch (_: Exception) {
        }
    }

    private fun postPreAdhanNotification(context: Context, id: Int, prayerTitleAr: String) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val openIntent = Intent(context, MainActivity::class.java)
        val openPi = PendingIntent.getActivity(
            context,
            id,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, AlarmStore.CHANNEL_PRE_ADHAN)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }

        builder
            .setSmallIcon(R.drawable.ic_noor_notif)
            .setColor(0xFF0B3D2E.toInt())
            .setContentTitle("اقترب وقت صلاة $prayerTitleAr")
            .setContentText("تذكير بالاستعداد للصلاة والوضوء")
            .setAutoCancel(true)
            .setContentIntent(openPi)

        nm.notify(id, builder.build())
    }
}
