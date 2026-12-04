package com.faris.noor.reminders

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import com.faris.noor.MainActivity
import com.faris.noor.R

class ReminderAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra("id", 71000)
        val title = intent.getStringExtra("title") ?: "تذكير من نور"
        val body = intent.getStringExtra("body") ?: "اذكر الله يذكرك"
        val kind = intent.getStringExtra("kind") ?: "azkar"

        ReminderBridge.ensureChannel(context)
        postReminderNotification(context, id, title, body, kind)
        // Auto-extend rolling 7-day reminders schedule when < 3 days remain
        ReminderBridge.ensureRollingWindowScheduled(context, forceRecompute = false)
    }

    companion object {
        private fun routeForKind(kind: String): String = when (kind) {
            "morning" -> "/azkar/category/cat_27"
            "evening" -> "/azkar/category/cat_28"
            "sleep" -> "/azkar/category/cat_29"
            "salawat" -> "/extras/tasbeeh"
            else -> "/azkar"
        }

        fun postReminderNotification(
            context: Context,
            id: Int,
            title: String,
            body: String,
            kind: String,
        ) {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val openIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra("noor_reminder_kind", kind)
                putExtra("noor_open_route", routeForKind(kind))
            }
            val openPi = PendingIntent.getActivity(
                context,
                id,
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, ReminderBridge.CHANNEL_REMINDERS)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context)
            }

            builder
                .setSmallIcon(R.drawable.ic_noor_notif)
                .setColor(0xFF0B3D2E.toInt())
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(Notification.BigTextStyle().bigText(body))
                .setAutoCancel(true)
                .setContentIntent(openPi)

            nm.notify(id, builder.build())
        }
    }
}
