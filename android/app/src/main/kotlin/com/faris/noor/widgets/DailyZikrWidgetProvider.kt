package com.faris.noor.widgets

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import com.faris.noor.MainActivity
import com.faris.noor.R

class DailyZikrWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        updateWidgets(context, appWidgetManager, appWidgetIds)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            ACTION_NEXT_ZIKR -> {
                WidgetStore.advanceZikrIndex(context)
                refreshNow(context)
            }
            ACTION_READ_ZIKR -> {
                WidgetStore.recordReadTap(context)
                refreshNow(context)
            }
        }
    }

    private fun refreshNow(context: Context) {
        val mgr = AppWidgetManager.getInstance(context)
        val ids = mgr.getAppWidgetIds(
            ComponentName(context, DailyZikrWidgetProvider::class.java)
        )
        if (ids.isNotEmpty()) {
            updateWidgets(context, mgr, ids)
        }
    }

    companion object {
        const val ACTION_NEXT_ZIKR = "com.faris.noor.ACTION_WIDGET_NEXT_ZIKR"
        const val ACTION_READ_ZIKR = "com.faris.noor.ACTION_WIDGET_READ_ZIKR"

        fun updateWidgets(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetIds: IntArray,
        ) {
            val zikr = WidgetStore.resolveCurrentZikr(context)
            val isDark = WidgetStore.isDarkTheme(context)
            val layoutId = if (isDark) {
                R.layout.widget_daily_zikr_dark
            } else {
                R.layout.widget_daily_zikr_light
            }

            // Deep-link directly to the exact Azkar category shown on the widget
            val openIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra("noor_open_route", zikr.deepLinkRoute)
            }
            val openPi = PendingIntent.getActivity(
                context,
                82001 + zikr.deepLinkRoute.hashCode(),
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            val readIntent = Intent(context, DailyZikrWidgetProvider::class.java).apply {
                action = ACTION_READ_ZIKR
                setPackage(context.packageName)
            }
            val readPi = PendingIntent.getBroadcast(
                context,
                82003,
                readIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            val nextIntent = Intent(context, DailyZikrWidgetProvider::class.java).apply {
                action = ACTION_NEXT_ZIKR
                setPackage(context.packageName)
            }
            val nextPi = PendingIntent.getBroadcast(
                context,
                82002,
                nextIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            val countText = if (zikr.count == 1) {
                "مرة واحدة"
            } else {
                "المطلوب: ${WidgetStore.toArabicDigits(zikr.count.toString())}"
            }

            val doneAr = WidgetStore.toArabicDigits(zikr.doneCount.toString())
            val totalAr = WidgetStore.toArabicDigits(zikr.count.toString())
            val readButtonLabel = if (zikr.count == 1) {
                "قرأت ✓"
            } else {
                "قرأت ✓  ($doneAr / $totalAr)"
            }

            for (appWidgetId in appWidgetIds) {
                val views = RemoteViews(context.packageName, layoutId)
                views.setOnClickPendingIntent(R.id.tv_zikr_text, openPi)
                views.setOnClickPendingIntent(R.id.zikr_header_row, openPi)
                views.setOnClickPendingIntent(R.id.btn_read_zikr, readPi)
                views.setOnClickPendingIntent(R.id.btn_next_zikr, nextPi)

                views.setTextViewText(R.id.tv_zikr_category, zikr.categoryTitle)
                views.setTextViewText(R.id.tv_zikr_count, countText)
                views.setTextViewText(R.id.tv_zikr_text, zikr.text)
                views.setTextViewText(R.id.btn_read_zikr, readButtonLabel)
                appWidgetManager.updateAppWidget(appWidgetId, views)
            }
        }
    }
}
