package com.faris.noor.adhan

import android.app.AlarmManager
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import com.faris.noor.R
import com.faris.noor.widgets.WidgetStore
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

class AdhanBridge(private val context: Context) : MethodChannel.MethodCallHandler {

    private var previewPlayer: MediaPlayer? = null

    companion object {
        const val CHANNEL_NAME = "app/adhan"

        fun register(messenger: BinaryMessenger, context: Context) {
            AlarmStore.ensureChannels(context)
            val channel = MethodChannel(messenger, CHANNEL_NAME)
            channel.setMethodCallHandler(AdhanBridge(context.applicationContext))
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "schedule" -> handleSchedule(call, result)
            "cancelAll" -> {
                AlarmStore.cancelAllInAlarmManager(context)
                AlarmStore.saveEvents(context, emptyList())
                AdhanPlaybackService.stop(context)
                result.success(true)
            }
            "checkStatus" -> result.success(checkStatus())
            "openSettings" -> {
                val which = call.argument<String>("which") ?: "notifications"
                openSystemSettings(which)
                result.success(true)
            }
            "triggerTestAlarm" -> {
                val type = call.argument<String>("type") ?: "ADHAN"
                val prayer = call.argument<String>("prayer") ?: "asr"
                val prayerTitleAr = call.argument<String>("prayerTitleAr") ?: "العصر"
                val sound = call.argument<String>("sound")
                    ?: if (type == "IQAMA") "iqama_chime" else "adhan_full"
                val displayStyle = call.argument<String>("displayStyle")
                val audioMode = call.argument<String>("audioMode")
                val delaySeconds = call.argument<Int>("delaySeconds") ?: 0
                if (delaySeconds <= 0) {
                    AdhanPlaybackService.start(
                        context = context,
                        type = type,
                        prayer = prayer,
                        prayerTitleAr = prayerTitleAr,
                        sound = sound,
                        displayStyle = displayStyle,
                        audioMode = audioMode
                    )
                } else {
                    val triggerAt = System.currentTimeMillis() + delaySeconds * 1000L
                    val testEvent = ScheduledAlarmEvent(
                        id = 88880 + (if (type == "IQAMA") 2 else 1),
                        type = type,
                        prayer = prayer,
                        prayerTitleAr = prayerTitleAr,
                        epochMs = triggerAt,
                        sound = sound
                    )
                    AlarmStore.scheduleAllInAlarmManager(context, listOf(testEvent))
                }
                result.success(true)
            }
            "stopPlayback" -> {
                stopPreviewPlayer()
                AdhanPlaybackService.stop(context)
                result.success(true)
            }
            "previewSound" -> {
                val sound = call.argument<String>("sound") ?: "adhan_full"
                playPreviewSound(sound)
                result.success(true)
            }
            "stopPreview" -> {
                stopPreviewPlayer()
                result.success(true)
            }
            "consumePrayedLogs" -> {
                result.success(AlarmStore.consumePrayedLogs(context))
            }
            else -> result.notImplemented()
        }
    }

    private fun playPreviewSound(soundKey: String) {
        stopPreviewPlayer()
        val rawResId = when (soundKey) {
            "adhan_makkah" -> R.raw.adhan_makkah
            "adhan_alafasy" -> R.raw.adhan_alafasy
            "iqama_short_1", "adhan_short" -> R.raw.iqama_short_1
            "iqama_short_2" -> R.raw.iqama_short_2
            "iqama_chime" -> R.raw.iqama_chime
            else -> R.raw.adhan_full
        }
        try {
            val afd = context.resources.openRawResourceFd(rawResId) ?: return
            val mp = MediaPlayer()
            mp.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build()
            )
            mp.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
            afd.close()
            mp.isLooping = false
            mp.setOnCompletionListener { stopPreviewPlayer() }
            mp.setOnErrorListener { _, _, _ ->
                stopPreviewPlayer()
                true
            }
            mp.prepare()
            mp.start()
            previewPlayer = mp
        } catch (_: Exception) {
            stopPreviewPlayer()
        }
    }

    private fun stopPreviewPlayer() {
        try {
            previewPlayer?.let {
                if (it.isPlaying) it.stop()
                it.release()
            }
        } catch (_: Exception) {
        }
        previewPlayer = null
    }

    private fun handleSchedule(call: MethodCall, result: MethodChannel.Result) {
        val rawList = call.argument<List<Map<String, Any>>>("events") ?: emptyList()
        val settingsMap = call.argument<Map<String, Any>>("settings")
        val countdownEnabled = call.argument<Boolean>("countdownEnabled") ?: false

        val events = rawList.mapNotNull { item ->
            val id = (item["id"] as? Number)?.toInt() ?: return@mapNotNull null
            val type = item["type"] as? String ?: "ADHAN"
            val prayer = item["prayer"] as? String ?: "fajr"
            val prayerTitleAr = item["prayerTitleAr"] as? String ?: prayer
            val epochMs = (item["epochMs"] as? Number)?.toLong() ?: return@mapNotNull null
            val sound = item["sound"] as? String ?: "adhan_full"
            ScheduledAlarmEvent(
                id = id,
                type = type,
                prayer = prayer,
                prayerTitleAr = prayerTitleAr,
                epochMs = epochMs,
                sound = sound
            )
        }

        if (settingsMap != null) {
            AlarmStore.saveSettingsJson(
                context,
                JSONObject(settingsMap).toString(),
                countdownEnabled
            )
        }

        AlarmStore.cancelAllInAlarmManager(context)
        AlarmStore.saveEvents(context, events)
        AlarmStore.scheduleAllInAlarmManager(context, events)
        WidgetStore.refreshAll(context)
        result.success(events.size)
    }

    private fun checkStatus(): Map<String, Any> {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager

        val notificationsAllowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            nm.areNotificationsEnabled()
        } else {
            true
        }

        val exactAlarmsAllowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            am.canScheduleExactAlarms()
        } else {
            true
        }

        val fullScreenIntentAllowed = if (Build.VERSION.SDK_INT >= 34) {
            nm.canUseFullScreenIntent()
        } else {
            true
        }

        val batteryOptimizationDisabled = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            pm.isIgnoringBatteryOptimizations(context.packageName)
        } else {
            true
        }

        val alarmVol = audio.getStreamVolume(AudioManager.STREAM_ALARM)
        val alarmMax = audio.getStreamMaxVolume(AudioManager.STREAM_ALARM).coerceAtLeast(1)
        val dndFilter = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            nm.currentInterruptionFilter
        } else {
            NotificationManager.INTERRUPTION_FILTER_ALL
        }
        val dndBlocking = dndFilter == NotificationManager.INTERRUPTION_FILTER_NONE
        val alarmVolumeOk = alarmVol > 0 && !dndBlocking

        val settingsJson = AlarmStore.loadSettingsJson(context)
        val locationSet = settingsJson != null &&
            settingsJson.has("lat") &&
            settingsJson.has("lng")

        return mapOf(
            "locationSet" to locationSet,
            "notificationsAllowed" to notificationsAllowed,
            "exactAlarmsAllowed" to exactAlarmsAllowed,
            "fullScreenIntentAllowed" to fullScreenIntentAllowed,
            "batteryOptimizationDisabled" to batteryOptimizationDisabled,
            "alarmVolumeOk" to alarmVolumeOk,
            "alarmVolumePercent" to ((alarmVol * 100) / alarmMax),
            "manufacturer" to (Build.MANUFACTURER ?: "Android"),
            "scheduledCount" to AlarmStore.loadEvents(context).count { it.epochMs > System.currentTimeMillis() }
        )
    }

    private fun openSystemSettings(which: String) {
        if (which == "autostart") {
            openOemAutoStartSettings()
            return
        }
        val pkgUri = Uri.parse("package:${context.packageName}")
        val intent = when (which) {
            "notifications" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                        putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                    }
                } else {
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, pkgUri)
                }
            }
            "exact_alarm" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, pkgUri)
                } else {
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, pkgUri)
                }
            }
            "full_screen_intent" -> {
                if (Build.VERSION.SDK_INT >= 34) {
                    Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, pkgUri)
                } else {
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, pkgUri)
                }
            }
            "battery_optimization" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, pkgUri)
                } else {
                    Intent(Settings.ACTION_SETTINGS)
                }
            }
            "sound" -> Intent(Settings.ACTION_SOUND_SETTINGS)
            "location" -> Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS)
            else -> Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, pkgUri)
        }.apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }

        try {
            context.startActivity(intent)
        } catch (_: Exception) {
            val fallback = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, pkgUri).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(fallback)
        }
    }

    private fun openOemAutoStartSettings() {
        val oemIntents = listOf(
            // Xiaomi / Redmi / POCO (MIUI & HyperOS)
            Intent().setComponent(
                ComponentName(
                    "com.miui.securitycenter",
                    "com.miui.permcenter.autostart.AutoStartManagementActivity"
                )
            ),
            Intent().setComponent(
                ComponentName(
                    "com.miui.powerkeeper",
                    "com.miui.powerkeeper.ui.HiddenAppsConfigActivity"
                )
            ).apply {
                putExtra("package_name", context.packageName)
                putExtra("package_label", "نور")
            },
            // Huawei / Honor
            Intent().setComponent(
                ComponentName(
                    "com.huawei.systemmanager",
                    "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity"
                )
            ),
            // OPPO / Realme / OnePlus
            Intent().setComponent(
                ComponentName(
                    "com.oplus.safecenter",
                    "com.oplus.safecenter.permission.startup.StartupAppListActivity"
                )
            ),
            Intent().setComponent(
                ComponentName(
                    "com.coloros.safecenter",
                    "com.coloros.safecenter.permission.startup.StartupAppListActivity"
                )
            ),
            // Vivo
            Intent().setComponent(
                ComponentName(
                    "com.iqoo.secure",
                    "com.iqoo.secure.ui.phoneoptimize.AddWhiteListActivity"
                )
            ),
            // Samsung Device Care Battery
            Intent().setComponent(
                ComponentName(
                    "com.samsung.android.lool",
                    "com.samsung.android.sm.battery.ui.BatteryActivity"
                )
            )
        )

        val pm = context.packageManager
        for (candidate in oemIntents) {
            candidate.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            if (pm.resolveActivity(candidate, 0) != null) {
                try {
                    context.startActivity(candidate)
                    return
                } catch (_: Exception) {
                    // Try next OEM target
                }
            }
        }

        // Fallback to App Info screen where user can enable Background/Autostart
        val pkgUri = Uri.parse("package:${context.packageName}")
        val fallback = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, pkgUri).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(fallback)
    }
}
