package com.faris.noor.adhan

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.widget.RemoteViews
import com.faris.noor.R
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class AdhanPlaybackService : Service() {

    private var mediaPlayer: MediaPlayer? = null
    private var wakeLock: PowerManager.WakeLock? = null

    companion object {
        const val ACTION_START = "com.faris.noor.ACTION_ADHAN_START"
        const val ACTION_STOP = "com.faris.noor.ACTION_ADHAN_STOP"
        const val ACTION_PRAYED = "com.faris.noor.ACTION_ADHAN_PRAYED"

        fun start(
            context: Context,
            type: String,
            prayer: String,
            prayerTitleAr: String,
            sound: String,
            displayStyle: String? = null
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
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stop(context: Context) {
            val intent = Intent(context, AdhanPlaybackService::class.java).apply {
                action = ACTION_STOP
            }
            context.startService(intent)
        }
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
        val savedStyle = AlarmStore.loadSettingsJson(this)
            ?.optString("adhanDisplayStyle", "fullscreen") ?: "fullscreen"
        val displayStyle = intent?.getStringExtra("displayStyle") ?: savedStyle
        val isBannerOnly = displayStyle == "banner"

        AlarmStore.ensureChannels(this)
        acquireWakeLock()

        val notification = buildForegroundNotification(
            type = type,
            prayer = prayer,
            prayerTitleAr = prayerTitleAr,
            isBannerOnly = isBannerOnly,
            asHeadsUpPopup = false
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

        if (isBannerOnly) {
            // Post a fresh non-ongoing high-importance heads-up banner so MIUI & Android 12+
            // always pop the floating banner down immediately at the top of the screen.
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.cancel(AlarmStore.NOTIF_ID_BANNER)
            val headsUp = buildForegroundNotification(
                type = type,
                prayer = prayer,
                prayerTitleAr = prayerTitleAr,
                isBannerOnly = true,
                asHeadsUpPopup = true
            )
            nm.notify(AlarmStore.NOTIF_ID_BANNER, headsUp)
        } else {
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

        startAudioPlayback(sound)
        return START_NOT_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        // Ensure scheduled future alarms survive when user swipes app from Recents
        val existing = AlarmStore.loadEvents(applicationContext)
        if (existing.isNotEmpty()) {
            AlarmStore.scheduleAllInAlarmManager(applicationContext, existing)
        }
        super.onTaskRemoved(rootIntent)
    }

    private fun buildForegroundNotification(
        type: String,
        prayer: String,
        prayerTitleAr: String,
        isBannerOnly: Boolean,
        asHeadsUpPopup: Boolean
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
            if (asHeadsUpPopup) 9020 else 9010,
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
        val subtitle = if (type == "IQAMA") {
            "حان الآن موعد إقامة الصلاة"
        } else {
            "حيّ على الصلاة · حيّ على الفلاح"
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

        val stopAction = Notification.Action.Builder(
            android.R.drawable.ic_media_pause,
            "إيقاف الأذان",
            stopPi
        ).build()

        val prayedAction = Notification.Action.Builder(
            android.R.drawable.checkbox_on_background,
            "صلّيت ✓",
            prayedPi
        ).build()

        builder
            .setSmallIcon(R.drawable.ic_noor_notif)
            .setContentTitle(title)
            .setContentText(subtitle)
            .setTicker(title)
            .setColor(0xFF0B3D2E.toInt())
            .setCategory(if (isBannerOnly) Notification.CATEGORY_CALL else Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(!asHeadsUpPopup)
            .setAutoCancel(asHeadsUpPopup)
            .setOnlyAlertOnce(false)
            .setGroup(if (asHeadsUpPopup) "noor_adhan_banner_popup" else "noor_adhan_fg_service")
            .setGroupAlertBehavior(Notification.GROUP_ALERT_ALL)
            .setContentIntent(contentPi)

        if (isBannerOnly) {
            // Custom branded emerald & gold floating Adhan banner layout
            val bannerViews = RemoteViews(packageName, R.layout.notif_adhan_banner)
            bannerViews.setTextViewText(R.id.tv_banner_title, title)
            bannerViews.setTextViewText(R.id.tv_banner_subtitle, subtitle)
            bannerViews.setOnClickPendingIntent(R.id.btn_banner_prayed, prayedPi)
            bannerViews.setOnClickPendingIntent(R.id.btn_banner_stop, stopPi)
            bannerViews.setOnClickPendingIntent(R.id.banner_root, contentPi)
            builder
                .setCustomContentView(bannerViews)
                .setCustomHeadsUpContentView(bannerViews)
                .setCustomBigContentView(bannerViews)
        } else {
            builder
                .setStyle(Notification.BigTextStyle().bigText(subtitle))
                .addAction(prayedAction)
                .addAction(stopAction)
                .setFullScreenIntent(contentPi, true)
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }

        return builder.build()
    }

    private fun startAudioPlayback(soundKey: String) {
        releaseMediaPlayer()
        val rawResId = when (soundKey) {
            "adhan_short" -> R.raw.adhan_short
            "iqama_chime" -> R.raw.iqama_chime
            else -> R.raw.adhan_full
        }

        try {
            val afd = resources.openRawResourceFd(rawResId) ?: run {
                stopPlaybackAndService()
                return
            }
            val mp = MediaPlayer()
            mp.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build()
            )
            mp.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
            afd.close()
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

    private fun acquireWakeLock() {
        try {
            if (wakeLock?.isHeld == true) return
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock = pm.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "noor:AdhanPlaybackWakeLock"
            ).apply {
                acquire(4 * 60 * 1000L) // Max 4 minutes safety timeout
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
    }

    private fun stopPlaybackAndService() {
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
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
    }

    override fun onDestroy() {
        releaseMediaPlayer()
        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
            }
        } catch (_: Exception) {
        }
        super.onDestroy()
    }
}
