package com.faris.noor.adhan

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.SystemClock
import android.widget.RemoteViews
import com.batoulapps.adhan.CalculationMethod
import com.batoulapps.adhan.CalculationParameters
import com.batoulapps.adhan.Coordinates
import com.batoulapps.adhan.HighLatitudeRule
import com.batoulapps.adhan.Madhab
import com.batoulapps.adhan.PrayerTimes
import com.batoulapps.adhan.data.DateComponents
import com.faris.noor.MainActivity
import com.faris.noor.R
import com.faris.noor.widgets.WidgetStore
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import java.util.Date

data class ScheduledAlarmEvent(
    val id: Int,
    val type: String,          // "ADHAN", "IQAMA", "PRE_ADHAN"
    val prayer: String,        // "fajr", "dhuhr", "asr", "maghrib", "isha"
    val prayerTitleAr: String, // "الفجر", ...
    val epochMs: Long,
    val sound: String,         // "adhan_full", "adhan_short", "iqama_chime"
)

object AlarmStore {
    private const val PREFS_NAME = "noor_alarm_store"
    private const val KEY_EVENTS = "scheduled_events_json"
    private const val KEY_SETTINGS = "calculation_settings_json"
    private const val KEY_PRAYED_LOGS = "native_prayed_logs_json"
    private const val KEY_COUNTDOWN_ENABLED = "countdown_notif_enabled"

    const val CHANNEL_ALARM = "noor_adhan_alarm_channel"
    const val CHANNEL_ADHAN_BANNER = "noor_adhan_banner_v3"
    const val CHANNEL_PRE_ADHAN = "noor_pre_adhan_channel"
    const val CHANNEL_COUNTDOWN = "noor_prayer_bar_v2"
    const val NOTIF_ID_PLAYBACK = 9001
    const val NOTIF_ID_COUNTDOWN = 9002
    const val NOTIF_ID_BANNER = 9003

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        val alarmChannel = NotificationChannel(
            CHANNEL_ALARM,
            "الأذان والإقامة (شاشة كاملة)",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "تنبيهات الأذان والإقامة بملء الشاشة"
            setSound(null, null) // MediaPlayer plays the full audio respecting user audio mode
            enableVibration(true)
            vibrationPattern = longArrayOf(0L, 200L, 120L, 200L)
            lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
        }

        val bannerChannel = NotificationChannel(
            CHANNEL_ADHAN_BANNER,
            "إشعار الأذان العلوي",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "إشعار علوي عند دخول وقت الصلاة مع أزرار الإيقاف وتسجيل الصلاة (يحترم الوضع الصامت)"
            setSound(null, null) // Adhan audio plays via MediaPlayer respecting ringer/DND mode
            enableVibration(true)
            vibrationPattern = longArrayOf(0L, 220L, 120L, 220L)
            setBypassDnd(false)
            lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
        }

        val preChannel = NotificationChannel(
            CHANNEL_PRE_ADHAN,
            "التنبيه قبل الأذان",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "تذكير قبل دخول وقت الصلاة"
            enableVibration(true)
        }

        val countdownChannel = NotificationChannel(
            CHANNEL_COUNTDOWN,
            "العد التنازلي للصلاة القادمة",
            NotificationManager.IMPORTANCE_DEFAULT
        ).apply {
            description = "إشعار ثابت يعرض الصلاة القادمة والعد التنازلي ومواقيت اليوم"
            setShowBadge(false)
            setSound(null, null)
            enableVibration(false)
            lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
        }

        nm.deleteNotificationChannel("noor_countdown_channel")
        nm.deleteNotificationChannel("noor_adhan_banner_v2")
        nm.createNotificationChannels(
            listOf(alarmChannel, bannerChannel, preChannel, countdownChannel)
        )
    }

    fun saveEvents(context: Context, events: List<ScheduledAlarmEvent>) {
        val arr = JSONArray()
        for (e in events) {
            val obj = JSONObject().apply {
                put("id", e.id)
                put("type", e.type)
                put("prayer", e.prayer)
                put("prayerTitleAr", e.prayerTitleAr)
                put("epochMs", e.epochMs)
                put("sound", e.sound)
            }
            arr.put(obj)
        }
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_EVENTS, arr.toString())
            .apply()
    }

    fun loadEvents(context: Context): List<ScheduledAlarmEvent> {
        val raw = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_EVENTS, null) ?: return emptyList()
        return try {
            val arr = JSONArray(raw)
            buildList {
                for (i in 0 until arr.length()) {
                    val o = arr.getJSONObject(i)
                    add(
                        ScheduledAlarmEvent(
                            id = o.getInt("id"),
                            type = o.getString("type"),
                            prayer = o.getString("prayer"),
                            prayerTitleAr = o.optString("prayerTitleAr", o.getString("prayer")),
                            epochMs = o.getLong("epochMs"),
                            sound = o.optString("sound", "adhan_full"),
                        )
                    )
                }
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    fun saveSettingsJson(context: Context, settingsJson: String, countdownEnabled: Boolean) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_SETTINGS, settingsJson)
            .putBoolean(KEY_COUNTDOWN_ENABLED, countdownEnabled)
            .apply()
    }

    fun loadSettingsJson(context: Context): JSONObject? {
        val raw = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_SETTINGS, null) ?: return null
        return try {
            JSONObject(raw)
        } catch (_: Exception) {
            null
        }
    }

    fun isCountdownEnabled(context: Context): Boolean {
        return context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getBoolean(KEY_COUNTDOWN_ENABLED, false)
    }

    fun recordPrayedFromLockScreen(context: Context, prayer: String, dateIso: String) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val arr = try {
            JSONArray(prefs.getString(KEY_PRAYED_LOGS, "[]"))
        } catch (_: Exception) {
            JSONArray()
        }
        arr.put(JSONObject().apply {
            put("prayer", prayer)
            put("date", dateIso)
            put("timestamp", System.currentTimeMillis())
        })
        prefs.edit().putString(KEY_PRAYED_LOGS, arr.toString()).apply()
    }

    fun consumePrayedLogs(context: Context): List<Map<String, Any>> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_PRAYED_LOGS, null) ?: return emptyList()
        prefs.edit().remove(KEY_PRAYED_LOGS).apply()
        return try {
            val arr = JSONArray(raw)
            buildList {
                for (i in 0 until arr.length()) {
                    val o = arr.getJSONObject(i)
                    add(
                        mapOf(
                            "prayer" to o.getString("prayer"),
                            "date" to o.getString("date"),
                            "timestamp" to o.getLong("timestamp"),
                        )
                    )
                }
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    fun scheduleAllInAlarmManager(context: Context, events: List<ScheduledAlarmEvent>) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val now = System.currentTimeMillis()
        val canExact = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            am.canScheduleExactAlarms()
        } else {
            true
        }

        for (event in events) {
            if (event.epochMs <= now) continue
            val intent = Intent(context, AdhanAlarmReceiver::class.java).apply {
                action = "com.faris.noor.ACTION_PRAYER_ALARM"
                putExtra("id", event.id)
                putExtra("type", event.type)
                putExtra("prayer", event.prayer)
                putExtra("prayerTitleAr", event.prayerTitleAr)
                putExtra("epochMs", event.epochMs)
                putExtra("sound", event.sound)
            }
            val pi = PendingIntent.getBroadcast(
                context,
                event.id,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            try {
                if (event.type == "PRE_ADHAN") {
                    // Use exact-while-idle for silent Pre-Adhan alerts so they don't hijack
                    // the OS status-bar "next alarm clock" indicator.
                    if (canExact && Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, event.epochMs, pi)
                    } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, event.epochMs, pi)
                    } else {
                        am.set(AlarmManager.RTC_WAKEUP, event.epochMs, pi)
                    }
                } else if (canExact) {
                    val showIntent = Intent(context, MainActivity::class.java)
                    val showPi = PendingIntent.getActivity(
                        context,
                        0,
                        showIntent,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                    )
                    val clockInfo = AlarmManager.AlarmClockInfo(event.epochMs, showPi)
                    am.setAlarmClock(clockInfo, pi)
                } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, event.epochMs, pi)
                } else {
                    am.set(AlarmManager.RTC_WAKEUP, event.epochMs, pi)
                }
            } catch (_: SecurityException) {
                am.set(AlarmManager.RTC_WAKEUP, event.epochMs, pi)
            }
        }

        updateCountdownNotification(context, events)
    }

    fun cancelAllInAlarmManager(context: Context) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        for (event in loadEvents(context)) {
            val intent = Intent(context, AdhanAlarmReceiver::class.java).apply {
                action = "com.faris.noor.ACTION_PRAYER_ALARM"
            }
            val pi = PendingIntent.getBroadcast(
                context,
                event.id,
                intent,
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
            )
            if (pi != null) {
                am.cancel(pi)
                pi.cancel()
            }
        }
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(NOTIF_ID_COUNTDOWN)
    }

    fun updateCountdownNotification(context: Context, events: List<ScheduledAlarmEvent> = loadEvents(context)) {
        ensureChannels(context)
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (!isCountdownEnabled(context)) {
            nm.cancel(NOTIF_ID_COUNTDOWN)
            return
        }

        val snap = WidgetStore.computePrayerSnapshot(context)
        val openIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val openPi = PendingIntent.getActivity(
            context,
            101,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val restoreIntent = Intent(context, CountdownRestorerReceiver::class.java).apply {
            action = "com.faris.noor.ACTION_RESTORE_COUNTDOWN"
            setPackage(context.packageName)
        }
        val restorePi = PendingIntent.getBroadcast(
            context,
            102,
            restoreIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val remainingMs = (snap.nextPrayerTimeMs - System.currentTimeMillis())
            .coerceAtLeast(1000L)
        val baseElapsed = SystemClock.elapsedRealtime() + remainingMs

        val views = RemoteViews(context.packageName, R.layout.notif_prayer_bar)
        views.setTextViewText(
            R.id.tv_bar_next_prayer,
            "الصلاة القادمة: ${snap.nextPrayerTitleAr} · ${WidgetStore.formatTime12Ar(snap.nextPrayerTimeMs)}"
        )
        views.setTextViewText(R.id.tv_bar_city, "نور · ${snap.cityName}")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            views.setChronometerCountDown(R.id.chronometer_bar, true)
        }
        views.setChronometer(R.id.chronometer_bar, baseElapsed, null, true)
        views.setTextViewText(R.id.tv_bar_fajr, "الفجر\n${WidgetStore.formatCompactTime(snap.fajrMs)}")
        views.setTextViewText(R.id.tv_bar_dhuhr, "الظهر\n${WidgetStore.formatCompactTime(snap.dhuhrMs)}")
        views.setTextViewText(R.id.tv_bar_asr, "العصر\n${WidgetStore.formatCompactTime(snap.asrMs)}")
        views.setTextViewText(R.id.tv_bar_maghrib, "المغرب\n${WidgetStore.formatCompactTime(snap.maghribMs)}")
        views.setTextViewText(R.id.tv_bar_isha, "العشاء\n${WidgetStore.formatCompactTime(snap.ishaMs)}")

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            android.app.Notification.Builder(context, CHANNEL_COUNTDOWN)
        } else {
            @Suppress("DEPRECATION")
            android.app.Notification.Builder(context)
        }

        builder
            .setSmallIcon(R.drawable.ic_noor_notif)
            .setContentTitle("الصلاة القادمة: ${snap.nextPrayerTitleAr}")
            .setContentText("نور · ${snap.cityName}")
            .setWhen(snap.nextPrayerTimeMs)
            .setShowWhen(true)
            .setUsesChronometer(true)
            .setOngoing(true)
            .setAutoCancel(false)
            .setOnlyAlertOnce(true)
            .setVisibility(android.app.Notification.VISIBILITY_PUBLIC)
            .setContentIntent(openPi)
            .setDeleteIntent(restorePi)
            .setCustomContentView(views)
            .setCustomBigContentView(views)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            builder.setChronometerCountDown(true)
        }

        val notif = builder.build()
        notif.flags = notif.flags or
            android.app.Notification.FLAG_ONGOING_EVENT or
            android.app.Notification.FLAG_NO_CLEAR

        nm.notify(NOTIF_ID_COUNTDOWN, notif)
    }

    /**
     * Ensures at least 3 days of future Adhan/Iqama alarms remain scheduled in AlarmManager.
     * When [forceRecompute] is true (e.g. boot, timezone/DST change) or remaining horizon
     * drops below 3 days, recomputes a fresh 7-day rolling schedule natively via
     * `com.batoulapps.adhan` so alarms never silently expire after 7 days without opening the app.
     */
    fun ensureRollingWindowScheduled(context: Context, forceRecompute: Boolean = false) {
        val now = System.currentTimeMillis()
        val horizonMs = 3L * 24L * 3600_000L
        val existing = loadEvents(context)
        val latestFuture = existing.maxOfOrNull { it.epochMs } ?: 0L
        if (!forceRecompute && latestFuture >= now + horizonMs) {
            return
        }

        val settings = loadSettingsJson(context)
        if (settings != null) {
            val recomputed = recomputeSevenDaysNatively(settings)
            if (recomputed.isNotEmpty()) {
                cancelAllInAlarmManager(context)
                saveEvents(context, recomputed)
                scheduleAllInAlarmManager(context, recomputed)
                return
            }
        }
        if (existing.isNotEmpty()) {
            scheduleAllInAlarmManager(context, existing)
        }
    }

    fun recomputeSevenDaysNatively(settings: JSONObject): List<ScheduledAlarmEvent> {
        val lat = settings.optDouble("lat", Double.NaN)
        val lng = settings.optDouble("lng", Double.NaN)
        if (lat.isNaN() || lng.isNaN()) return emptyList()

        val coordinates = Coordinates(lat, lng)
        val params = resolveParameters(settings)
        val dstOffsetHours = settings.optInt("dstOffsetHours", 0)
        val dstMs = dstOffsetHours * 3600_000L

        val prayersMeta = listOf(
            Triple("fajr", "الفجر", 1),
            Triple("dhuhr", "الظهر", 2),
            Triple("asr", "العصر", 3),
            Triple("maghrib", "المغرب", 4),
            Triple("isha", "العشاء", 5)
        )

        val now = System.currentTimeMillis()
        val events = mutableListOf<ScheduledAlarmEvent>()
        val cal = Calendar.getInstance()

        for (dayOffset in 0 until 7) {
            val dayCal = (cal.clone() as Calendar).apply {
                add(Calendar.DAY_OF_YEAR, dayOffset)
            }
            val year = dayCal.get(Calendar.YEAR)
            val month = dayCal.get(Calendar.MONTH) + 1
            val day = dayCal.get(Calendar.DAY_OF_MONTH)
            val dateComp = DateComponents(year, month, day)
            val prayerTimes = PrayerTimes(coordinates, dateComp, params)

            val rawDates: Map<String, Date> = mapOf(
                "fajr" to prayerTimes.fajr,
                "dhuhr" to prayerTimes.dhuhr,
                "asr" to prayerTimes.asr,
                "maghrib" to prayerTimes.maghrib,
                "isha" to prayerTimes.isha
            )

            val daySeed = (year % 100) * 10000 + month * 100 + day

            for ((key, titleAr, pIdx) in prayersMeta) {
                val baseDate = rawDates[key] ?: continue
                val pCfg = settings.optJSONObject("prayers")?.optJSONObject(key)
                val adhanEnabled = pCfg?.optBoolean("adhanEnabled", true) ?: true
                val iqamaEnabled = pCfg?.optBoolean("iqamaEnabled", true) ?: true
                val iqamaOffsetMin = pCfg?.optInt("iqamaOffsetMin", defaultIqama(key)) ?: defaultIqama(key)
                val preAdhanEnabled = pCfg?.optBoolean("preAdhanEnabled", false) ?: false
                val preAdhanOffsetMin = pCfg?.optInt("preAdhanOffsetMin", 10) ?: 10
                val minuteAdjust = pCfg?.optInt("minuteAdjustment", 0) ?: 0
                val adhanSound = pCfg?.optString("adhanSound", "adhan_full") ?: "adhan_full"
                val iqamaSound = pCfg?.optString("iqamaSound", "iqama_chime") ?: "iqama_chime"

                val adhanEpoch = baseDate.time + dstMs + (minuteAdjust * 60_000L)

                if (preAdhanEnabled && preAdhanOffsetMin > 0) {
                    val preEpoch = adhanEpoch - (preAdhanOffsetMin * 60_000L)
                    if (preEpoch > now) {
                        events.add(
                            ScheduledAlarmEvent(
                                id = daySeed * 100 + pIdx * 10 + 1,
                                type = "PRE_ADHAN",
                                prayer = key,
                                prayerTitleAr = titleAr,
                                epochMs = preEpoch,
                                sound = "iqama_chime"
                            )
                        )
                    }
                }

                if (adhanEnabled && adhanEpoch > now) {
                    events.add(
                        ScheduledAlarmEvent(
                            id = daySeed * 100 + pIdx * 10 + 2,
                            type = "ADHAN",
                            prayer = key,
                            prayerTitleAr = titleAr,
                            epochMs = adhanEpoch,
                            sound = adhanSound
                        )
                    )
                }

                if (iqamaEnabled && iqamaOffsetMin > 0) {
                    val iqamaEpoch = adhanEpoch + (iqamaOffsetMin * 60_000L)
                    if (iqamaEpoch > now) {
                        events.add(
                            ScheduledAlarmEvent(
                                id = daySeed * 100 + pIdx * 10 + 3,
                                type = "IQAMA",
                                prayer = key,
                                prayerTitleAr = titleAr,
                                epochMs = iqamaEpoch,
                                sound = iqamaSound
                            )
                        )
                    }
                }
            }
        }

        return events.sortedBy { it.epochMs }
    }

    fun resolveParameters(settings: JSONObject?): CalculationParameters {
        val method = when (settings?.optString("method", "egyptian")) {
            "ummAlQura" -> CalculationMethod.UMM_AL_QURA
            "muslimWorldLeague" -> CalculationMethod.MUSLIM_WORLD_LEAGUE
            "karachi" -> CalculationMethod.KARACHI
            "dubai" -> CalculationMethod.DUBAI
            "qatar" -> CalculationMethod.QATAR
            "kuwait" -> CalculationMethod.KUWAIT
            "northAmerica" -> CalculationMethod.NORTH_AMERICA
            "moonsightingCommittee" -> CalculationMethod.MOON_SIGHTING_COMMITTEE
            else -> CalculationMethod.EGYPTIAN
        }
        val params = method.parameters
        params.madhab = if (settings?.optString("madhab", "shafi") == "hanafi") {
            Madhab.HANAFI
        } else {
            Madhab.SHAFI
        }
        params.highLatitudeRule = when (settings?.optString("highLatRule", "middleOfTheNight")) {
            "seventhOfTheNight" -> HighLatitudeRule.SEVENTH_OF_THE_NIGHT
            "twilightAngle" -> HighLatitudeRule.TWILIGHT_ANGLE
            else -> HighLatitudeRule.MIDDLE_OF_THE_NIGHT
        }
        return params
    }

    private fun defaultIqama(prayer: String): Int = when (prayer) {
        "fajr" -> 20
        "maghrib" -> 10
        else -> 15
    }
}
