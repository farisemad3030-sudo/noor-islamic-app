package com.faris.noor.widgets

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import com.batoulapps.adhan.CalculationParameters
import com.batoulapps.adhan.Coordinates
import com.batoulapps.adhan.PrayerTimes
import com.batoulapps.adhan.data.DateComponents
import com.faris.noor.adhan.AlarmStore
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import java.util.Date

data class WidgetPrayerSnapshot(
    val cityName: String,
    val nextPrayerTitleAr: String,
    val nextPrayerTimeMs: Long,
    val fajrMs: Long,
    val dhuhrMs: Long,
    val asrMs: Long,
    val maghribMs: Long,
    val ishaMs: Long,
)

data class WidgetZikrItem(
    val categoryTitle: String,
    val text: String,
    val count: Int,
    val doneCount: Int = 0,
    val deepLinkRoute: String = "/azkar",
)

object WidgetStore {
    private const val PREFS_NAME = "noor_widget_prefs_v1"
    private const val KEY_THEME = "widget_theme" // "dark" | "light"
    private const val KEY_SHOW_STRIP = "show_prayers_strip"
    private const val KEY_ZIKR_MODE = "zikr_mode" // "auto" | "morning" | "evening" | "sleep" | "after_prayer" | "tasbeeh"
    private const val KEY_ZIKR_INDEX = "zikr_index"
    private const val KEY_ZIKR_DONE_COUNT = "zikr_done_count"
    private const val KEY_ZIKR_POOLS = "zikr_pools_json"
    private const val KEY_PENDING_ROUTE = "pending_launch_route"

    fun setPendingLaunchRoute(context: Context, route: String?) {
        val editor = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).edit()
        if (route.isNullOrBlank()) {
            editor.remove(KEY_PENDING_ROUTE)
        } else {
            editor.putString(KEY_PENDING_ROUTE, route)
        }
        editor.apply()
    }

    fun consumePendingLaunchRoute(context: Context): String? {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val route = prefs.getString(KEY_PENDING_ROUTE, null)
        if (route != null) {
            prefs.edit().remove(KEY_PENDING_ROUTE).apply()
        }
        return route
    }

    fun isDarkTheme(context: Context): Boolean {
        return context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_THEME, "dark") != "light"
    }

    fun showPrayersStrip(context: Context): Boolean {
        return context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getBoolean(KEY_SHOW_STRIP, true)
    }

    fun getZikrMode(context: Context): String {
        return context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_ZIKR_MODE, "auto") ?: "auto"
    }

    fun saveConfig(
        context: Context,
        theme: String,
        showStrip: Boolean,
        zikrMode: String,
    ) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_THEME, if (theme == "light") "light" else "dark")
            .putBoolean(KEY_SHOW_STRIP, showStrip)
            .putString(KEY_ZIKR_MODE, zikrMode)
            .putInt(KEY_ZIKR_INDEX, 0)
            .putInt(KEY_ZIKR_DONE_COUNT, 0)
            .apply()
        refreshAll(context)
    }

    fun getConfigMap(context: Context): Map<String, Any> {
        return mapOf(
            "theme" to if (isDarkTheme(context)) "dark" else "light",
            "showPrayersStrip" to showPrayersStrip(context),
            "zikrMode" to getZikrMode(context),
        )
    }

    fun saveAzkarPoolsJson(context: Context, json: String) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_ZIKR_POOLS, json)
            .apply()
        refreshAll(context)
    }

    fun advanceZikrIndex(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val next = (prefs.getInt(KEY_ZIKR_INDEX, 0) + 1) % 1000
        prefs.edit()
            .putInt(KEY_ZIKR_INDEX, next)
            .putInt(KEY_ZIKR_DONE_COUNT, 0)
            .apply()
    }

    /** Records one recitation tap on the widget; auto-advances when target count is reached. */
    fun recordReadTap(context: Context) {
        val current = resolveCurrentZikr(context)
        val nextDone = current.doneCount + 1
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (nextDone >= current.count) {
            val nextIdx = (prefs.getInt(KEY_ZIKR_INDEX, 0) + 1) % 1000
            prefs.edit()
                .putInt(KEY_ZIKR_INDEX, nextIdx)
                .putInt(KEY_ZIKR_DONE_COUNT, 0)
                .apply()
        } else {
            prefs.edit()
                .putInt(KEY_ZIKR_DONE_COUNT, nextDone)
                .apply()
        }
    }

    private fun routeForBucket(bucket: String): String = when (bucket) {
        "morning" -> "/azkar/category/cat_27"
        "evening" -> "/azkar/category/cat_28"
        "sleep" -> "/azkar/category/cat_29"
        "after_prayer" -> "/azkar/category/cat_25"
        "tasbeeh" -> "/extras/tasbeeh"
        else -> "/azkar"
    }

    /**
     * Loads verified verbatim Hisn al-Muslim pools directly from the SHA-256 locked
     * Flutter asset `assets/data/azkar.json` if Flutter hasn't synced them yet.
     * Guarantees zero unverified/hardcoded religious text in Kotlin.
     */
    private fun ensurePoolsLoadedFromBundledAsset(context: Context): String? {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val existing = prefs.getString(KEY_ZIKR_POOLS, null)
        if (!existing.isNullOrBlank()) return existing

        return try {
            val raw = context.assets.open("flutter_assets/assets/data/azkar.json")
                .bufferedReader(Charsets.UTF_8)
                .use { it.readText() }
            val root = JSONObject(raw)
            val categories = root.optJSONArray("categories") ?: return null

            val bucketCategoryIds = mapOf(
                "morning" to ("cat_27" to "أذكار الصباح"),
                "evening" to ("cat_28" to "أذكار المساء"),
                "sleep" to ("cat_29" to "أذكار النوم"),
                "after_prayer" to ("cat_25" to "أذكار بعد الصلاة"),
                "tasbeeh" to ("cat_131" to "تسبيح وذكر"),
            )
            val byId = mutableMapOf<String, JSONArray>()
            for (i in 0 until categories.length()) {
                val cat = categories.getJSONObject(i)
                val id = cat.optString("id")
                if (id.isNotEmpty()) {
                    byId[id] = cat.optJSONArray("items") ?: JSONArray()
                }
            }

            val pools = JSONObject()
            for ((bucket, pair) in bucketCategoryIds) {
                val (catId, label) = pair
                val srcItems = byId[catId] ?: continue
                val arr = JSONArray()
                val limit = srcItems.length().coerceAtMost(20)
                for (j in 0 until limit) {
                    val item = srcItems.getJSONObject(j)
                    arr.put(
                        JSONObject().apply {
                            put("category", label)
                            put("text", item.optString("text"))
                            put("count", item.optInt("count", 1).coerceAtLeast(1))
                        }
                    )
                }
                if (arr.length() > 0) {
                    pools.put(bucket, arr)
                }
            }

            val built = pools.toString()
            if (pools.length() > 0) {
                prefs.edit().putString(KEY_ZIKR_POOLS, built).apply()
                built
            } else {
                null
            }
        } catch (_: Exception) {
            null
        }
    }

    fun resolveCurrentZikr(context: Context): WidgetZikrItem {
        val mode = getZikrMode(context)
        val effectiveBucket = if (mode == "auto") {
            val hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
            when {
                hour in 4..14 -> "morning"
                hour in 15..20 -> "evening"
                else -> "sleep"
            }
        } else {
            mode
        }
        val route = routeForBucket(effectiveBucket)

        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val index = prefs.getInt(KEY_ZIKR_INDEX, 0)
        val done = prefs.getInt(KEY_ZIKR_DONE_COUNT, 0).coerceAtLeast(0)
        val rawPools = ensurePoolsLoadedFromBundledAsset(context)

        if (!rawPools.isNullOrBlank()) {
            try {
                val root = JSONObject(rawPools)
                val arr = root.optJSONArray(effectiveBucket)
                    ?: root.optJSONArray("morning")
                if (arr != null && arr.length() > 0) {
                    val obj = arr.getJSONObject(index % arr.length())
                    val target = obj.optInt("count", 1).coerceAtLeast(1)
                    return WidgetZikrItem(
                        categoryTitle = obj.optString("category", labelForBucket(effectiveBucket)),
                        text = obj.optString("text", ""),
                        count = target,
                        doneCount = done.coerceAtMost(target),
                        deepLinkRoute = route,
                    )
                }
            } catch (_: Exception) {
                // Fall through to minimal safe placeholder
            }
        }
        return WidgetZikrItem(
            categoryTitle = labelForBucket(effectiveBucket),
            text = "افتح تطبيق نور لعرض أذكار حصن المسلم الموثّقة.",
            count = 1,
            doneCount = 0,
            deepLinkRoute = route,
        )
    }

    private fun labelForBucket(bucket: String): String = when (bucket) {
        "morning" -> "أذكار الصباح"
        "evening" -> "أذكار المساء"
        "sleep" -> "أذكار النوم"
        "after_prayer" -> "أذكار بعد الصلاة"
        else -> "تسبيح وذكر"
    }

    fun computePrayerSnapshot(context: Context): WidgetPrayerSnapshot {
        val settings = AlarmStore.loadSettingsJson(context)
        val lat = settings?.optDouble("lat", 30.0444)?.takeIf { !it.isNaN() } ?: 30.0444
        val lng = settings?.optDouble("lng", 31.2357)?.takeIf { !it.isNaN() } ?: 31.2357
        val cityName = settings?.optString("cityName", "القاهرة") ?: "القاهرة"
        val dstMs = (settings?.optInt("dstOffsetHours", 0) ?: 0) * 3600_000L

        val coords = Coordinates(lat, lng)
        val params = AlarmStore.resolveParameters(settings)

        val nowMs = System.currentTimeMillis()
        val todayCal = Calendar.getInstance()
        val todayTimes = computeDayMap(todayCal, coords, params, settings, dstMs)

        val ordered = listOf(
            "fajr" to "الفجر",
            "dhuhr" to "الظهر",
            "asr" to "العصر",
            "maghrib" to "المغرب",
            "isha" to "العشاء",
        )

        var nextTitle = "الفجر"
        var nextTimeMs = 0L
        for ((key, titleAr) in ordered) {
            val t = todayTimes[key] ?: continue
            if (t > nowMs) {
                nextTitle = titleAr
                nextTimeMs = t
                break
            }
        }

        if (nextTimeMs == 0L) {
            val tomorrowCal = (todayCal.clone() as Calendar).apply {
                add(Calendar.DAY_OF_YEAR, 1)
            }
            val tomorrowTimes = computeDayMap(tomorrowCal, coords, params, settings, dstMs)
            nextTitle = "الفجر"
            nextTimeMs = tomorrowTimes["fajr"] ?: (nowMs + 3600_000L)
        }

        return WidgetPrayerSnapshot(
            cityName = cityName,
            nextPrayerTitleAr = nextTitle,
            nextPrayerTimeMs = nextTimeMs,
            fajrMs = todayTimes["fajr"] ?: nowMs,
            dhuhrMs = todayTimes["dhuhr"] ?: nowMs,
            asrMs = todayTimes["asr"] ?: nowMs,
            maghribMs = todayTimes["maghrib"] ?: nowMs,
            ishaMs = todayTimes["isha"] ?: nowMs,
        )
    }

    private fun computeDayMap(
        cal: Calendar,
        coords: Coordinates,
        params: CalculationParameters,
        settings: JSONObject?,
        dstMs: Long,
    ): Map<String, Long> {
        val dc = DateComponents(
            cal.get(Calendar.YEAR),
            cal.get(Calendar.MONTH) + 1,
            cal.get(Calendar.DAY_OF_MONTH),
        )
        val pt = PrayerTimes(coords, dc, params)
        val raw = mapOf(
            "fajr" to pt.fajr,
            "dhuhr" to pt.dhuhr,
            "asr" to pt.asr,
            "maghrib" to pt.maghrib,
            "isha" to pt.isha,
        )
        return raw.mapValues { (key, date: Date) ->
            val adjMin = settings?.optJSONObject("prayers")
                ?.optJSONObject(key)
                ?.optInt("minuteAdjustment", 0) ?: 0
            date.time + dstMs + adjMin * 60_000L
        }
    }

    fun formatTime12Ar(epochMs: Long): String {
        val cal = Calendar.getInstance().apply { timeInMillis = epochMs }
        val h24 = cal.get(Calendar.HOUR_OF_DAY)
        val min = cal.get(Calendar.MINUTE)
        val h12 = if (h24 % 12 == 0) 12 else h24 % 12
        val period = if (h24 < 12) "ص" else "م"
        val raw = String.format("%d:%02d %s", h12, min, period)
        return toArabicDigits(raw)
    }

    fun formatCompactTime(epochMs: Long): String {
        val cal = Calendar.getInstance().apply { timeInMillis = epochMs }
        val h24 = cal.get(Calendar.HOUR_OF_DAY)
        val min = cal.get(Calendar.MINUTE)
        val h12 = if (h24 % 12 == 0) 12 else h24 % 12
        val raw = String.format("%d:%02d", h12, min)
        return toArabicDigits(raw)
    }

    fun toArabicDigits(input: String): String {
        val sb = StringBuilder(input.length)
        for (ch in input) {
            sb.append(
                when (ch) {
                    '0' -> '٠'
                    '1' -> '١'
                    '2' -> '٢'
                    '3' -> '٣'
                    '4' -> '٤'
                    '5' -> '٥'
                    '6' -> '٦'
                    '7' -> '٧'
                    '8' -> '٨'
                    '9' -> '٩'
                    else -> ch
                }
            )
        }
        return sb.toString()
    }

    fun refreshAll(context: Context) {
        val mgr = AppWidgetManager.getInstance(context)
        val prayerIds = mgr.getAppWidgetIds(
            ComponentName(context, NextPrayerWidgetProvider::class.java)
        )
        if (prayerIds.isNotEmpty()) {
            NextPrayerWidgetProvider.updateWidgets(context, mgr, prayerIds)
        }

        val zikrIds = mgr.getAppWidgetIds(
            ComponentName(context, DailyZikrWidgetProvider::class.java)
        )
        if (zikrIds.isNotEmpty()) {
            DailyZikrWidgetProvider.updateWidgets(context, mgr, zikrIds)
        }
    }
}
