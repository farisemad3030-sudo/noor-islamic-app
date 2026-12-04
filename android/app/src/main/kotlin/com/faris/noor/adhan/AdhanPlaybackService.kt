package com.faris.noor.adhan

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.view.View
import android.widget.RemoteViews
import com.faris.noor.R
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class AdhanPlaybackService : Service() {

    private var mediaPlayer: MediaPlayer? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var audioFocusRequest: AudioFocusRequest? = null
    private var legacyAudioFocusListener: AudioManager.OnAudioFocusChangeListener? = null

    companion object {
        const val ACTION_START = "com.faris.noor.ACTION_ADHAN_START"
        const val ACTION_STOP = "com.faris.noor.ACTION_ADHAN_STOP"
        const val ACTION_PRAYED = "com.faris.noor.ACTION_ADHAN_PRAYED"

        const val AUDIO_MODE_RESPECT_SILENT = "respect_silent"
        const val AUDIO_MODE_FAJR_ALARM_ONLY = "fajr_alarm_only"
        const val AUDIO_MODE_ALWAYS_ALARM = "always_alarm"

        @Volatile
        private var isServiceRunning: Boolean = false

        fun start(
            context: Context,
            type: String,
            prayer: String,
            prayerTitleAr: String,
            sound: String,
            displayStyle: String? = null,
            audioMode: String? = null
        ) {
            val intent = Intent(context, AdhanPlaybackService::class.java).apply {
                action = ACTION_START
                putExtra("type", type)
                putExtra("prayer", prayer)
                putExtra("prayerTitleAr", prayerTitleAr)
                putExtra("sound", sound)
                if (displayStyle != null) {
                    putExtra("displayStyle", displayStyle)
                }
                if (audioMode != null) {
                    putExtra("audioMode", audioMode)
                }
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (_: Exception) {
                // Guard against Android 12+ ForegroundServiceStartNotAllowedException
                // when OEM battery saver restricts background FGS start.
            }
        }

        fun stop(context: Context) {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.cancel(AlarmStore.NOTIF_ID_BANNER)
            if (!isServiceRunning) {
                nm.cancel(AlarmStore.NOTIF_ID_PLAYBACK)
                return
            }
            try {
                context.stopService(Intent(context, AdhanPlaybackService::class.java))
            } catch (_: Exception) {
                // Service already stopped or unreachable from background
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        isServiceRunning = true
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopPlaybackAndService()
                return START_NOT_STICKY
            }
            ACTION_PRAYED -> {
                val prayer = intent.getStringExtra("prayer") ?: "fajr"
                val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
                AlarmStore.recordPrayedFromLockScreen(this, prayer, today)
                stopPlaybackAndService()
                return START_NOT_STICKY
            }
        }

        val type = intent?.getStringExtra("type") ?: "ADHAN"
        val prayer = intent?.getStringExtra("prayer") ?: "fajr"
        val prayerTitleAr = intent?.getStringExtra("prayerTitleAr") ?: "الصلاة"
        val sound = intent?.getStringExtra("sound")
            ?: if (type == "IQAMA") "iqama_chime" else "adhan_full"
        val settingsJson = AlarmStore.loadSettingsJson(this)
        val savedStyle = settingsJson?.optString("adhanDisplayStyle", "fullscreen") ?: "fullscreen"
        val displayStyle = intent?.getStringExtra("displayStyle") ?: savedStyle
        val isBannerOnly = displayStyle == "banner"

        val savedAudioMode = settingsJson?.optString("adhanAudioMode", AUDIO_MODE_RESPECT_SILENT)
            ?: AUDIO_MODE_RESPECT_SILENT
        val audioMode = intent?.getStringExtra("audioMode") ?: savedAudioMode

        val useAlarmStream = when (audioMode) {
            AUDIO_MODE_ALWAYS_ALARM -> true
            AUDIO_MODE_FAJR_ALARM_ONLY -> prayer == "fajr" && type == "ADHAN"
            else -> false
        }
        val shouldPlayAudio = useAlarmStream || !isPhoneSilencedOrDnd()

        AlarmStore.ensureChannels(this)
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        // Always clear any legacy secondary banner ID so ONLY ONE notification ever appears.
        nm.cancel(AlarmStore.NOTIF_ID_BANNER)

        if (!shouldPlayAudio) {
            // Phone is on Silent / Vibrate / DND (e.g. during a lecture) and user respects silent mode.
            // Satisfy Android's startForegroundService contract, then detach and leave ONE quiet
            // auto-cancellable notification with no lingering foreground service or sound.
            val quietNotif = buildAdhanNotification(
                type = type,
                prayer = prayer,
                prayerTitleAr = prayerTitleAr,
                isBannerOnly = true,
                isAudioPlaying = false,
                useAlarmStream = false
            )
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    AlarmStore.NOTIF_ID_PLAYBACK,
                    quietNotif,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
                )
            } else {
                startForeground(AlarmStore.NOTIF_ID_PLAYBACK, quietNotif)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_DETACH)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(false)
            }
            nm.notify(AlarmStore.NOTIF_ID_PLAYBACK, quietNotif)
            stopSelf()
            return START_NOT_STICKY
        }

        acquireWakeLock()

        // Single unified foreground notification (ID = 9001) — eliminates duplicate Adhan alerts
        // and uses standard Android notification actions for large, unclipped 48dp touch targets.
        val notification = buildAdhanNotification(
            type = type,
            prayer = prayer,
            prayerTitleAr = prayerTitleAr,
            isBannerOnly = isBannerOnly,
            isAudioPlaying = true,
            useAlarmStream = useAlarmStream
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                AlarmStore.NOTIF_ID_PLAYBACK,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
            )
        } else {
            startForeground(AlarmStore.NOTIF_ID_PLAYBACK, notification)
        }

        if (!isBannerOnly) {
            // Launch lock-screen overlay activity when user chose Full-Screen style
            try {
                val activityIntent = Intent(this, AdhanActivity::class.java).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                    putExtra("type", type)
                    putExtra("prayer", prayer)
                    putExtra("prayerTitleAr", prayerTitleAr)
                }
                startActivity(activityIntent)
            } catch (_: Exception) {
                // Full-screen intent on notification handles locked screen presentation
            }
        }

        startAudioPlayback(soundKey = sound, useAlarmStream = useAlarmStream)
        return START_NOT_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        val existing = AlarmStore.loadEvents(applicationContext)
        if (existing.isNotEmpty()) {
            AlarmStore.scheduleAllInAlarmManager(applicationContext, existing)
        }
        super.onTaskRemoved(rootIntent)
    }

    private fun isPhoneSilencedOrDnd(): Boolean {
        return try {
            val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            if (am.ringerMode != AudioManager.RINGER_MODE_NORMAL) {
                return true
            }
            if (am.getStreamVolume(AudioManager.STREAM_NOTIFICATION) <= 0) {
                return true
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                val filter = nm.currentInterruptionFilter
                if (filter != NotificationManager.INTERRUPTION_FILTER_ALL &&
                    filter != NotificationManager.INTERRUPTION_FILTER_UNKNOWN
                ) {
                    return true
                }
            }
            false
        } catch (_: Exception) {
            false
        }
    }

    private fun buildAdhanNotification(
        type: String,
        prayer: String,
        prayerTitleAr: String,
        isBannerOnly: Boolean,
        isAudioPlaying: Boolean,
        useAlarmStream: Boolean
    ): Notification {
        val openTargetIntent = if (isBannerOnly) {
            Intent(this, com.faris.noor.MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            }
        } else {
            Intent(this, AdhanActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                putExtra("type", type)
                putExtra("prayer", prayer)
                putExtra("prayerTitleAr", prayerTitleAr)
            }
        }
        val contentPi = PendingIntent.getActivity(
            this,
            9010,
            openTargetIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val stopIntent = Intent(this, AdhanPlaybackService::class.java).apply {
            action = ACTION_STOP
        }
        val stopPi = PendingIntent.getService(
            this,
            9011,
            stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val prayedIntent = Intent(this, AdhanPlaybackService::class.java).apply {
            action = ACTION_PRAYED
            putExtra("prayer", prayer)
        }
        val prayedPi = PendingIntent.getService(
            this,
            9012,
            prayedIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val title = if (type == "IQAMA") {
            "إقامة صلاة $prayerTitleAr"
        } else {
            "حان الآن أذان $prayerTitleAr"
        }
        val subtitle = when {
            !isAudioPlaying -> "تم كتم الصوت احتراماً للوضع الصامت"
            type == "IQAMA" -> "حان الآن موعد إقامة الصلاة"
            else -> "حيّ على الصلاة · حيّ على الفلاح"
        }

        val channelId = if (isBannerOnly) {
            AlarmStore.CHANNEL_ADHAN_BANNER
        } else {
            AlarmStore.CHANNEL_ALARM
        }

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, channelId)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        val compactViews = RemoteViews(packageName, R.layout.notif_adhan_compact).apply {
            setTextViewText(R.id.tv_compact_title, title)
            setTextViewText(R.id.tv_compact_subtitle, subtitle)
            setOnClickPendingIntent(R.id.btn_compact_stop, stopPi)
            setOnClickPendingIntent(R.id.btn_compact_prayed, prayedPi)
            setViewVisibility(R.id.btn_compact_stop, if (isAudioPlaying) View.VISIBLE else View.GONE)
            setViewVisibility(R.id.btn_compact_prayed, if (isAudioPlaying) View.GONE else View.VISIBLE)
        }

        val expandedViews = RemoteViews(packageName, R.layout.notif_adhan_banner).apply {
            setTextViewText(R.id.tv_banner_title, title)
            setTextViewText(R.id.tv_banner_subtitle, subtitle)
            setOnClickPendingIntent(R.id.btn_banner_stop, stopPi)
            setOnClickPendingIntent(R.id.btn_banner_prayed, prayedPi)
            setViewVisibility(R.id.btn_banner_stop, if (isAudioPlaying) View.VISIBLE else View.GONE)
            setViewVisibility(R.id.btn_banner_prayed, View.VISIBLE)
        }

        builder
            .setSmallIcon(R.drawable.ic_noor_notif)
            .setContentTitle(title)
            .setContentText(subtitle)
            .setTicker(title)
            .setColor(0xFF0B3D2E.toInt())
            .setCategory(if (useAlarmStream) Notification.CATEGORY_ALARM else Notification.CATEGORY_REMINDER)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(isAudioPlaying && !isBannerOnly)
            .setAutoCancel(!isAudioPlaying)
            .setOnlyAlertOnce(false)
            .setContentIntent(contentPi)
            .setDeleteIntent(stopPi)
            .setCustomContentView(compactViews)
            .setCustomBigContentView(expandedViews)
            .setCustomHeadsUpContentView(expandedViews)

        if (!isBannerOnly && isAudioPlaying) {
            builder.setFullScreenIntent(contentPi, true)
        }

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            @Suppress("DEPRECATION")
            builder.setPriority(Notification.PRIORITY_HIGH)
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }

        return builder.build()
    }

    private fun startAudioPlayback(soundKey: String, useAlarmStream: Boolean) {
        releaseMediaPlayer()
        val rawResId = when (soundKey) {
            "adhan_makkah" -> R.raw.adhan_makkah
            "adhan_alafasy" -> R.raw.adhan_alafasy
            "iqama_short_1", "adhan_short" -> R.raw.iqama_short_1
            "iqama_short_2" -> R.raw.iqama_short_2
            "iqama_chime" -> R.raw.iqama_chime
            else -> R.raw.adhan_full
        }

        try {
            val afd = resources.openRawResourceFd(rawResId) ?: run {
                stopPlaybackAndService()
                return
            }
            val attrs = AudioAttributes.Builder()
                .setUsage(
                    if (useAlarmStream) AudioAttributes.USAGE_ALARM
                    else AudioAttributes.USAGE_NOTIFICATION
                )
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            requestAdhanAudioFocus(attrs, useAlarmStream)

            val mp = MediaPlayer()
            mp.setAudioAttributes(attrs)
            afd.use { descriptor ->
                mp.setDataSource(descriptor.fileDescriptor, descriptor.startOffset, descriptor.length)
            }
            mp.isLooping = false
            mp.setOnCompletionListener {
                stopPlaybackAndService()
            }
            mp.setOnErrorListener { _, _, _ ->
                stopPlaybackAndService()
                true
            }
            mp.prepare()
            mp.start()
            mediaPlayer = mp
        } catch (_: Exception) {
            stopPlaybackAndService()
        }
    }

    private fun requestAdhanAudioFocus(attrs: AudioAttributes, useAlarmStream: Boolean) {
        try {
            val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                    .setAudioAttributes(attrs)
                    .setAcceptsDelayedFocusGain(false)
                    .setWillPauseWhenDucked(false)
                    .build()
                audioFocusRequest = req
                am.requestAudioFocus(req)
            } else {
                @Suppress("DEPRECATION")
                val listener = AudioManager.OnAudioFocusChangeListener { }
                legacyAudioFocusListener = listener
                @Suppress("DEPRECATION")
                am.requestAudioFocus(
                    listener,
                    if (useAlarmStream) AudioManager.STREAM_ALARM else AudioManager.STREAM_NOTIFICATION,
                    AudioManager.AUDIOFOCUS_GAIN_TRANSIENT
                )
            }
        } catch (_: Exception) {
            // Best-effort audio focus request
        }
    }

    private fun abandonAdhanAudioFocus() {
        try {
            val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                audioFocusRequest?.let { am.abandonAudioFocusRequest(it) }
                audioFocusRequest = null
            } else {
                @Suppress("DEPRECATION")
                legacyAudioFocusListener?.let { am.abandonAudioFocus(it) }
                legacyAudioFocusListener = null
            }
        } catch (_: Exception) {
        }
    }

    private fun acquireWakeLock() {
        try {
            if (wakeLock?.isHeld == true) return
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock = pm.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "noor:AdhanPlaybackWakeLock"
            ).apply {
                acquire(5 * 60 * 1000L) // Max 5 minutes safety timeout (covers 4:02 Makkah Adhan)
            }
        } catch (_: Exception) {
        }
    }

    private fun releaseMediaPlayer() {
        try {
            mediaPlayer?.let {
                if (it.isPlaying) it.stop()
                it.release()
            }
        } catch (_: Exception) {
        }
        mediaPlayer = null
        abandonAdhanAudioFocus()
    }

    private fun cleanupPlaybackState() {
        releaseMediaPlayer()
        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
            }
        } catch (_: Exception) {
        }
        wakeLock = null
        sendBroadcast(Intent("com.faris.noor.ACTION_ADHAN_DISMISSED").setPackage(packageName))
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(AlarmStore.NOTIF_ID_BANNER)
    }

    private fun stopPlaybackAndService() {
        cleanupPlaybackState()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
    }

    override fun onDestroy() {
        isServiceRunning = false
        cleanupPlaybackState()
        super.onDestroy()
    }
}
