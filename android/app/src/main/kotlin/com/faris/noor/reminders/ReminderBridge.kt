package com.faris.noor.reminders

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

data class ScheduledReminderEvent(
    val id: Int,
    val kind: String,
    val title: String,
    val body: String,
    val epochMs: Long,
)

class ReminderBridge(private val context: Context) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL_NAME = "app/reminders"
        const val ACTION_ZIKR_REMINDER = "com.faris.noor.ACTION_ZIKR_REMINDER"
        const val CHANNEL_REMINDERS = "noor_azkar_reminders_channel"
        private const val PREFS_NAME = "noor_reminders_store"
        private const val KEY_EVENTS = "scheduled_reminders_json"

        fun register(messenger: BinaryMessenger, context: Context) {
            ensureChannel(context)
            val channel = MethodChannel(messenger, CHANNEL_NAME)
            channel.setMethodCallHandler(ReminderBridge(context.applicationContext))
        }

        fun ensureChannel(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val channel = NotificationChannel(
                CHANNEL_REMINDERS,
                "تذكيرات الأذكار والصلاة على النبي ﷺ",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "تنبيهات أذكار الصباح والمساء والنوم والصلاة على النبي ﷺ"
                enableVibration(true)
            }
            nm.createNotificationChannel(channel)
        }

        fun rescheduleSavedAlarms(context: Context) {
            ensureChannel(context)
            val events = loadEvents(context)
            if (events.isNotEmpty()) {
                scheduleInAlarmManager(context, events)
            }
        }

        private fun saveEvents(context: Context, events: List<ScheduledReminderEvent>) {
            val arr = JSONArray()
            for (e in events) {
                arr.put(
                    JSONObject().apply {
                        put("id", e.id)
                        put("kind", e.kind)
                        put("title", e.title)
                        put("body", e.body)
                        put("epochMs", e.epochMs)
                    }
                )
            }
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putString(KEY_EVENTS, arr.toString())
                .apply()
        }

        private fun loadEvents(context: Context): List<ScheduledReminderEvent> {
            val raw = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .getString(KEY_EVENTS, null) ?: return emptyList()
            return try {
                val arr = JSONArray(raw)
                buildList {
                    for (i in 0 until arr.length()) {
                        val o = arr.getJSONObject(i)
                        add(
                            ScheduledReminderEvent(
                                id = o.getInt("id"),
                                kind = o.optString("kind", "azkar"),
                                title = o.optString("title", "تذكير من نور"),
                                body = o.optString("body", ""),
                                epochMs = o.getLong("epochMs")
                            )
                        )
                    }
                }
            } catch (_: Exception) {
                emptyList()
            }
        }

        private fun buildPendingIntent(
            context: Context,
            event: ScheduledReminderEvent,
        ): PendingIntent {
            val intent = Intent(context, ReminderAlarmReceiver::class.java).apply {
                action = ACTION_ZIKR_REMINDER
                putExtra("id", event.id)
                putExtra("kind", event.kind)
                putExtra("title", event.title)
                putExtra("body", event.body)
            }
            return PendingIntent.getBroadcast(
                context,
                event.id,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }

        private fun cancelAllInAlarmManager(context: Context) {
            val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val existing = loadEvents(context)
            for (e in existing) {
                val pi = buildPendingIntent(context, e)
                am.cancel(pi)
                pi.cancel()
            }
        }

        private fun scheduleInAlarmManager(
            context: Context,
            events: List<ScheduledReminderEvent>,
        ) {
            val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val now = System.currentTimeMillis()
            val canExact = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                am.canScheduleExactAlarms()
            } else {
                true
            }

            for (e in events) {
                if (e.epochMs <= now) continue
                val pi = buildPendingIntent(context, e)
                if (canExact && Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, e.epochMs, pi)
                } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, e.epochMs, pi)
                } else {
                    am.set(AlarmManager.RTC_WAKEUP, e.epochMs, pi)
                }
            }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "schedule" -> {
                val rawList = call.argument<List<Map<String, Any>>>("events") ?: emptyList()
                val events = rawList.mapNotNull { item ->
                    val id = (item["id"] as? Number)?.toInt() ?: return@mapNotNull null
                    val epochMs = (item["epochMs"] as? Number)?.toLong() ?: return@mapNotNull null
                    val kind = item["kind"] as? String ?: "azkar"
                    val title = item["title"] as? String ?: "تذكير من نور"
                    val body = item["body"] as? String ?: ""
                    ScheduledReminderEvent(id, kind, title, body, epochMs)
                }
                cancelAllInAlarmManager(context)
                saveEvents(context, events)
                scheduleInAlarmManager(context, events)
                result.success(events.count { it.epochMs > System.currentTimeMillis() })
            }
            "cancelAll" -> {
                cancelAllInAlarmManager(context)
                saveEvents(context, emptyList())
                result.success(true)
            }
            "sendTest" -> {
                val title = call.argument<String>("title") ?: "صلّ على النبي ﷺ"
                val body = call.argument<String>("body")
                    ?: "اللَّهُمَّ صَلِّ وَسَلِّمْ وَبَارِكْ عَلَى نَبِيِّنَا مُحَمَّدٍ"
                val kind = call.argument<String>("kind") ?: "salawat"
                ensureChannel(context)
                ReminderAlarmReceiver.postReminderNotification(
                    context = context,
                    id = 79999,
                    title = title,
                    body = body,
                    kind = kind
                )
                result.success(true)
            }
            "scheduledCount" -> {
                val now = System.currentTimeMillis()
                val count = loadEvents(context).count { it.epochMs > now }
                result.success(count)
            }
            else -> result.notImplemented()
        }
    }
}
