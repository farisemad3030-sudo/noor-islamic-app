package com.faris.noor.adhan

import android.app.Activity
import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class AdhanActivity : Activity() {

    private var prayerKey: String = "fajr"

    private val dismissReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            finish()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        configureLockScreenWindow()

        val type = intent?.getStringExtra("type") ?: "ADHAN"
        prayerKey = intent?.getStringExtra("prayer") ?: "fajr"
        val prayerTitleAr = intent?.getStringExtra("prayerTitleAr") ?: "الصلاة"

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(
                dismissReceiver,
                IntentFilter("com.faris.noor.ACTION_ADHAN_DISMISSED"),
                Context.RECEIVER_NOT_EXPORTED
            )
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            registerReceiver(
                dismissReceiver,
                IntentFilter("com.faris.noor.ACTION_ADHAN_DISMISSED")
            )
        }

        setContentView(buildContentView(type, prayerTitleAr))
    }

    private fun configureLockScreenWindow() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
            val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
            km.requestDismissKeyguard(this, null)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD
            )
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    private fun buildContentView(type: String, prayerTitleAr: String): View {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            layoutDirection = View.LAYOUT_DIRECTION_RTL
            setPadding(dp(28), dp(48), dp(28), dp(48))
            background = GradientDrawable(
                GradientDrawable.Orientation.TOP_BOTTOM,
                intArrayOf(
                    Color.parseColor("#072A20"),
                    Color.parseColor("#0B3D2E"),
                    Color.parseColor("#125640")
                )
            )
        }

        // Top badge
        val badgeText = if (type == "IQAMA") "حان الآن موعد الإقامة" else "حان الآن موعد الأذان"
        val badge = TextView(this).apply {
            text = badgeText
            setTextColor(Color.parseColor("#F3E2B3"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setPadding(dp(18), dp(8), dp(18), dp(8))
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(24).toFloat()
                setColor(Color.parseColor("#26C8A24B"))
                setStroke(dp(1), Color.parseColor("#C8A24B"))
            }
        }
        root.addView(
            badge,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply { bottomMargin = dp(28) }
        )

        // Circular gold emblem with prayer name
        val circle = TextView(this).apply {
            text = prayerTitleAr
            setTextColor(Color.parseColor("#F3E2B3"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 32f)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#1FC8A24B"))
                setStroke(dp(2), Color.parseColor("#C8A24B"))
            }
        }
        root.addView(
            circle,
            LinearLayout.LayoutParams(dp(152), dp(152)).apply {
                bottomMargin = dp(22)
            }
        )

        // Current clock time
        val nowTime = SimpleDateFormat("hh:mm a", Locale("ar")).format(Date())
        val clockView = TextView(this).apply {
            text = nowTime
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 36f)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
        }
        root.addView(
            clockView,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply { bottomMargin = dp(10) }
        )

        val subtitle = TextView(this).apply {
            text = if (type == "IQAMA") {
                "أقيموا صفوفكم يرحمكم الله"
            } else {
                "حيّ على الصلاة · حيّ على الفلاح"
            }
            setTextColor(Color.parseColor("#CBE5DB"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
            gravity = Gravity.CENTER
        }
        root.addView(
            subtitle,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply { bottomMargin = dp(28) }
        )

        // Muted alarm stream warning banner if needed
        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (audio.getStreamVolume(AudioManager.STREAM_ALARM) == 0) {
            val warn = TextView(this).apply {
                text = "تنبيه: مستوى صوت المنبّه (Alarm) مكتوم على هاتفك"
                setTextColor(Color.parseColor("#FCA5A5"))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
                gravity = Gravity.CENTER
                setPadding(dp(14), dp(8), dp(14), dp(8))
            }
            root.addView(
                warn,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                ).apply { bottomMargin = dp(18) }
            )
        }

        // Primary "صلّيت ✓" button
        val prayedBtn = Button(this).apply {
            text = "صلّيت ✓"
            setTextColor(Color.parseColor("#072A20"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 18f)
            typeface = Typeface.DEFAULT_BOLD
            isAllCaps = false
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(28).toFloat()
                setColor(Color.parseColor("#C8A24B"))
            }
            setOnClickListener {
                val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
                AlarmStore.recordPrayedFromLockScreen(this@AdhanActivity, prayerKey, today)
                AdhanPlaybackService.stop(this@AdhanActivity)
                finish()
            }
        }
        root.addView(
            prayedBtn,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                dp(56)
            ).apply { bottomMargin = dp(14) }
        )

        // Secondary "إيقاف الصوت" button
        val stopBtn = Button(this).apply {
            text = if (type == "IQAMA") "إيقاف التنبيه" else "إيقاف الأذان"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
            typeface = Typeface.DEFAULT_BOLD
            isAllCaps = false
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(28).toFloat()
                setColor(Color.parseColor("#1FFFFFFF"))
                setStroke(dp(1), Color.parseColor("#E7CE8A"))
            }
            setOnClickListener {
                AdhanPlaybackService.stop(this@AdhanActivity)
                finish()
            }
        }
        root.addView(
            stopBtn,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                dp(52)
            )
        )

        return root
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        if (keyCode == KeyEvent.KEYCODE_VOLUME_DOWN || keyCode == KeyEvent.KEYCODE_VOLUME_UP) {
            AdhanPlaybackService.stop(this)
            finish()
            return true
        }
        return super.onKeyDown(keyCode, event)
    }

    override fun onDestroy() {
        try {
            unregisterReceiver(dismissReceiver)
        } catch (_: Exception) {
        }
        super.onDestroy()
    }

    private fun dp(value: Int): Int =
        TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            resources.displayMetrics
        ).toInt()
}
