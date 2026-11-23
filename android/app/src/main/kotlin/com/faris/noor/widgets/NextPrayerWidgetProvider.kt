package com.faris.noor.widgets

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
import com.faris.noor.MainActivity
import com.faris.noor.R

class NextPrayerWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        updateWidgets(context, appWidgetManager, appWidgetIds)
    }

    companion object {
        fun updateWidgets(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetIds: IntArray,
        ) {
            val snap = WidgetStore.computePrayerSnapshot(context)
            val isDark = WidgetStore.isDarkTheme(context)
            val showStrip = WidgetStore.showPrayersStrip(context)
            val layoutId = if (isDark) {
                R.layout.widget_next_prayer_dark
            } else {
                R.layout.widget_next_prayer_light
            }

            val openIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val openPi = PendingIntent.getActivity(
                context,
                81001,
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            val remainingMs = (snap.nextPrayerTimeMs - System.currentTimeMillis())
                .coerceAtLeast(1000L)
            val baseElapsed = SystemClock.elapsedRealtime() + remainingMs

            for (appWidgetId in appWidgetIds) {
                val views = RemoteViews(context.packageName, layoutId)
                views.setOnClickPendingIntent(R.id.widget_root, openPi)
                views.setTextViewText(R.id.tv_city, "نور · ${snap.cityName}")
                views.setTextViewText(
                    R.id.tv_next_prayer_name,
                    "صلاة ${snap.nextPrayerTitleAr}"
                )
                views.setTextViewText(
                    R.id.tv_next_prayer_time,
                    WidgetStore.formatTime12Ar(snap.nextPrayerTimeMs)
                )

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    views.setChronometerCountDown(R.id.chronometer_next, true)
                }
                views.setChronometer(R.id.chronometer_next, baseElapsed, null, true)

                views.setViewVisibility(
                    R.id.prayers_strip,
                    if (showStrip) View.VISIBLE else View.GONE
                )
                if (showStrip) {
                    views.setTextViewText(
                        R.id.tv_fajr,
                        "الفجر\n${WidgetStore.formatCompactTime(snap.fajrMs)}"
                    )
                    views.setTextViewText(
                        R.id.tv_dhuhr,
                        "الظهر\n${WidgetStore.formatCompactTime(snap.dhuhrMs)}"
                    )
                    views.setTextViewText(
                        R.id.tv_asr,
                        "العصر\n${WidgetStore.formatCompactTime(snap.asrMs)}"
                    )
                    views.setTextViewText(
                        R.id.tv_maghrib,
                        "المغرب\n${WidgetStore.formatCompactTime(snap.maghribMs)}"
                    )
                    views.setTextViewText(
                        R.id.tv_isha,
                        "العشاء\n${WidgetStore.formatCompactTime(snap.ishaMs)}"
                    )
                }

                appWidgetManager.updateAppWidget(appWidgetId, views)
            }
        }
    }
}
