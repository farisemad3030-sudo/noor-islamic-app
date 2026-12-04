package com.faris.noor.reminders

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import com.batoulapps.adhan.Coordinates
import com.batoulapps.adhan.PrayerTimes
import com.batoulapps.adhan.data.DateComponents
import com.faris.noor.adhan.AlarmStore
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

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
        private const val KEY_SETTINGS = "reminder_settings_json"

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

        /**
         * Ensures at least 3 days of future Azkar & Salawat reminders remain scheduled.
         * Recomputes a fresh 7-day rolling schedule natively when [forceRecompute] is true
         * (boot/time/DST change) or remaining horizon drops below 3 days.
         */
        fun ensureRollingWindowScheduled(context: Context, forceRecompute: Boolean = false) {
            ensureChannel(context)
            val now = System.currentTimeMillis()
            val horizonMs = 3L * 24L * 3600_000L
            val existing = loadEvents(context)
            val latestFuture = existing.maxOfOrNull { it.epochMs } ?: 0L
            if (!forceRecompute && latestFuture >= now + horizonMs) {
                return
            }

            val remSettings = loadSettingsJson(context)
            if (remSettings != null) {
                val recomputed = recomputeSevenDaysNatively(context, remSettings)
                cancelAllInAlarmManager(context)
                saveEvents(context, recomputed)
                if (recomputed.isNotEmpty()) {
                    scheduleInAlarmManager(context, recomputed)
                }
                return
            }

            if (existing.isNotEmpty()) {
                scheduleInAlarmManager(context, existing)
            }
        }

        fun rescheduleSavedAlarms(context: Context) {
            ensureRollingWindowScheduled(context, forceRecompute = true)
        }

        private fun saveSettingsJson(context: Context, json: String) {
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putString(KEY_SETTINGS, json)
                .apply()
        }

        private fun loadSettingsJson(context: Context): JSONObject? {
            val raw = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .getString(KEY_SETTINGS, null) ?: return null
            return try {
                JSONObject(raw)
            } catch (_: Exception) {
                null
            }
        }

        private fun recomputeSevenDaysNatively(
            context: Context,
            rem: JSONObject,
        ): List<ScheduledReminderEvent> {
            val prayerSettings = AlarmStore.loadSettingsJson(context)
            val lat = prayerSettings?.optDouble("lat", 30.0444)?.takeIf { !it.isNaN() } ?: 30.0444
            val lng = prayerSettings?.optDouble("lng", 31.2357)?.takeIf { !it.isNaN() } ?: 31.2357
            val dstMs = (prayerSettings?.optInt("dstOffsetHours", 0) ?: 0) * 3600_000L
            val fajrAdjMs = (prayerSettings?.optJSONObject("prayers")
                ?.optJSONObject("fajr")
                ?.optInt("minuteAdjustment", 0) ?: 0) * 60_000L
            val asrAdjMs = (prayerSettings?.optJSONObject("prayers")
                ?.optJSONObject("asr")
                ?.optInt("minuteAdjustment", 0) ?: 0) * 60_000L

            val coords = Coordinates(lat, lng)
            val params = AlarmStore.resolveParameters(prayerSettings)

            val morningEnabled = rem.optBoolean("morningEnabled", true)
            val morningAfterFajrMin = rem.optInt("morningAfterFajrMin", 20).coerceIn(0, 120)
            val eveningEnabled = rem.optBoolean("eveningEnabled", true)
            val eveningAfterAsrMin = rem.optInt("eveningAfterAsrMin", 20).coerceIn(0, 120)
            val sleepEnabled = rem.optBoolean("sleepEnabled", true)
            val sleepHour = rem.optInt("sleepHour", 22).coerceIn(0, 23)
            val sleepMinute = rem.optInt("sleepMinute", 30).coerceIn(0, 59)
            val salawatEnabled = rem.optBoolean("salawatEnabled", true)
            val salawatInterval = rem.optInt("salawatIntervalHours", 2).coerceIn(1, 12)
            val salawatStart = rem.optInt("salawatStartHour", 8).coerceIn(0, 23)
            val salawatEnd = rem.optInt("salawatEndHour", 22).coerceIn(0, 23)

            val now = System.currentTimeMillis()
            val events = mutableListOf<ScheduledReminderEvent>()
            val baseCal = Calendar.getInstance()

            for (d in 0 until 7) {
                val dayCal = (baseCal.clone() as Calendar).apply {
                    add(Calendar.DAY_OF_YEAR, d)
                }
                val year = dayCal.get(Calendar.YEAR)
                val month = dayCal.get(Calendar.MONTH) + 1
                val day = dayCal.get(Calendar.DAY_OF_MONTH)
                val daySeed = (year % 100) * 10000 + month * 100 + day

                val pt = PrayerTimes(coords, DateComponents(year, month, day), params)

                if (morningEnabled) {
                    val t = pt.fajr.time + dstMs + fajrAdjMs + morningAfterFajrMin * 60_000L
                    if (t > now) {
                        events.add(
                            ScheduledReminderEvent(
                                id = 70000000 + daySeed * 100 + 1,
                                kind = "morning",
                                title = "أذكار الصباح",
                                body = "حان وقت أذكار الصباح — حصّن يومك بذكر الله.",
                                epochMs = t
                            )
                        )
                    }
                }

                if (eveningEnabled) {
                    val t = pt.asr.time + dstMs + asrAdjMs + eveningAfterAsrMin * 60_000L
                    if (t > now) {
                        events.add(
                            ScheduledReminderEvent(
                                id = 70000000 + daySeed * 100 + 2,
                                kind = "evening",
                                title = "أذكار المساء",
                                body = "حان وقت أذكار المساء — طمأنينة وحفظٌ بإذن الله.",
                                epochMs = t
                            )
                        )
                    }
                }

                if (sleepEnabled) {
                    val sleepCal = (dayCal.clone() as Calendar).apply {
                        set(Calendar.HOUR_OF_DAY, sleepHour)
                        set(Calendar.MINUTE, sleepMinute)
                        set(Calendar.SECOND, 0)
                        set(Calendar.MILLISECOND, 0)
                    }
                    val t = sleepCal.timeInMillis
                    if (t > now) {
                        events.add(
                            ScheduledReminderEvent(
                                id = 70000000 + daySeed * 100 + 3,
                                kind = "sleep",
                                title = "أذكار النوم",
                                body = "اختم يومك بأذكار النوم وقراءة المعوذات وآية الكرسي.",
                                epochMs = t
                            )
                        )
                    }
                }

                if (salawatEnabled && salawatStart <= salawatEnd) {
                    var slot = 0
                    var h = salawatStart
                    while (h <= salawatEnd) {
                        slot++
                        val sCal = (dayCal.clone() as Calendar).apply {
                            set(Calendar.HOUR_OF_DAY, h)
                            set(Calendar.MINUTE, 0)
                            set(Calendar.SECOND, 0)
                            set(Calendar.MILLISECOND, 0)
                        }
                        val t = sCal.timeInMillis
                        if (t > now) {
                            events.add(
                                ScheduledReminderEvent(
                                    id = 70000000 + daySeed * 100 + 10 + slot,
                                    kind = "salawat",
                                    title = "صلّ على النبي ﷺ",
                                    body = "اللَّهُمَّ صَلِّ وَسَلِّمْ وَبَارِكْ عَلَى نَبِيِّنَا مُحَمَّدٍ.",
                                    epochMs = t
                                )
                            )
                        }
                        h += salawatInterval
                    }
                }
            }

            return events.sortedBy { it.epochMs }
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
                try {
                    if (canExact && Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, e.epochMs, pi)
                    } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, e.epochMs, pi)
                    } else {
                        am.set(AlarmManager.RTC_WAKEUP, e.epochMs, pi)
                    }
                } catch (_: SecurityException) {
                    am.set(AlarmManager.RTC_WAKEUP, e.epochMs, pi)
                }
            }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "schedule" -> {
                val rawList = call.argument<List<Map<String, Any>>>("events") ?: emptyList()
                val settingsJson = call.argument<String>("settingsJson")
                if (!settingsJson.isNullOrBlank()) {
                    saveSettingsJson(context, settingsJson)
                }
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
                val settingsJson = call.argument<String>("settingsJson")
                if (!settingsJson.isNullOrBlank()) {
                    saveSettingsJson(context, settingsJson)
                }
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
