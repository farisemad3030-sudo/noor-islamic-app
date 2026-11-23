package com.faris.noor.widgets

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import com.batoulapps.adhan.CalculationMethod
import com.batoulapps.adhan.CalculationParameters
import com.batoulapps.adhan.Coordinates
import com.batoulapps.adhan.HighLatitudeRule
import com.batoulapps.adhan.Madhab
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
        val rawPools = prefs.getString(KEY_ZIKR_POOLS, null)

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
                        text = obj.optString("text", fallbackZikrList(effectiveBucket).first().text),
                        count = target,
                        doneCount = done.coerceAtMost(target),
                        deepLinkRoute = route,
                    )
                }
            } catch (_: Exception) {
                // Fall back to authentic verified built-in Hisn al-Muslim pool
            }
        }
        val list = fallbackZikrList(effectiveBucket)
        val chosen = list[index % list.size]
        return chosen.copy(
            doneCount = done.coerceAtMost(chosen.count),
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

    private fun fallbackZikrList(bucket: String): List<WidgetZikrItem> = when (bucket) {
        "evening" -> listOf(
            WidgetZikrItem("أذكار المساء", "أَمْسَيْنَا وَأَمْسَى الْمُلْكُ لِلَّهِ، وَالْحَمْدُ لِلَّهِ، لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ.", 1),
            WidgetZikrItem("أذكار المساء", "اللَّهُمَّ بِكَ أَمْسَيْنَا، وَبِكَ أَصْبَحْنَا، وَبِكَ نَحْيَا، وَبِكَ نَمُوتُ، وَإِلَيْكَ الْمَصِيرُ.", 1),
            WidgetZikrItem("أذكار المساء", "بِسْمِ اللَّهِ الَّذِي لَا يَضُرُّ مَعَ اسْمِهِ شَيْءٌ فِي الْأَرْضِ وَلَا فِي السَّمَاءِ وَهُوَ السَّمِيعُ الْعَلِيمُ.", 3),
            WidgetZikrItem("أذكار المساء", "رَضِيتُ بِاللَّهِ رَبًّا، وَبِالْإِسْلَامِ دِينًا، وَبِمُحَمَّدٍ صَلَّى اللَّهُ عَلَيْهِ وَسَلَّمَ نَبِيًّا.", 3),
            WidgetZikrItem("أذكار المساء", "حَسْبِيَ اللَّهُ لَا إِلَهَ إِلَّا هُوَ عَلَيْهِ تَوَكَّلْتُ وَهُوَ رَبُّ الْعَرْشِ الْعَظِيمِ.", 7),
            WidgetZikrItem("أذكار المساء", "أَعُوذُ بِكَلِمَاتِ اللَّهِ التَّامَّاتِ مِنْ شَرِّ مَا خَلَقَ.", 3),
        )
        "sleep" -> listOf(
            WidgetZikrItem("أذكار النوم", "بِاسْمِكَ رَبِّي وَضَعْتُ جَنْبِي، وَبِكَ أَرْفَعُهُ، فَإِنْ أَمْسَكْتَ نَفْسِي فَارْحَمْهَا، وَإِنْ أَرْسَلْتَهَا فَاحْفَظْهَا بِمَا تَحْفَظُ بِهِ عِبَادَكَ الصَّالِحِينَ.", 1),
            WidgetZikrItem("أذكار النوم", "اللَّهُمَّ قِنِي عَذَابَكَ يَوْمَ تَبْعَثُ عِبَادَكَ.", 3),
            WidgetZikrItem("أذكار النوم", "بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا.", 1),
            WidgetZikrItem("أذكار النوم", "سُبْحَانَ اللَّهِ (ثلاثاً وثلاثين)، وَالْحَمْدُ لِلَّهِ (ثلاثاً وثلاثين)، وَاللَّهُ أَكْبَرُ (أربعاً وثلاثين).", 33),
            WidgetZikrItem("أذكار النوم", "الْحَمْدُ لِلَّهِ الَّذِي أَطْعَمَنَا وَسَقَانَا، وَكَفَانَا، وَآوَانَا، فَكَمْ مِمَّنْ لَا كَافِيَ لَهُ وَلَا مُؤْوِيَ.", 1),
            WidgetZikrItem("أذكار النوم", "اللَّهُمَّ إِنَّكَ خَلَقْتَ نَفْسِي وَأَنْتَ تَوَفَّاهَا، لَكَ مَمَاتُهَا وَمَحْيَاهَا.", 1),
        )
        "after_prayer" -> listOf(
            WidgetZikrItem("أذكار بعد الصلاة", "أَسْتَغْفِرُ اللَّهَ (ثلاثاً)، اللَّهُمَّ أَنْتَ السَّلَامُ وَمِنْكَ السَّلَامُ، تَبَارَكْتَ يَا ذَا الْجَلَالِ وَالْإِكْرَامِ.", 1),
            WidgetZikrItem("أذكار بعد الصلاة", "لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ.", 1),
            WidgetZikrItem("أذكار بعد الصلاة", "اللَّهُمَّ أَعِنِّي عَلَى ذِكْرِكَ، وَشُكْرِكَ، وَحُسْنِ عِبَادَتِكَ.", 1),
            WidgetZikrItem("أذكار بعد الصلاة", "سُبْحَانَ اللَّهِ، وَالْحَمْدُ لِلَّهِ، وَاللَّهُ أَكْبَرُ (ثلاثاً وثلاثين).", 33),
        )
        "tasbeeh" -> listOf(
            WidgetZikrItem("تسبيح وذكر", "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ، سُبْحَانَ اللَّهِ الْعَظِيمِ.", 100),
            WidgetZikrItem("تسبيح وذكر", "لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ.", 100),
            WidgetZikrItem("تسبيح وذكر", "أَسْتَغْفِرُ اللَّهَ الْعَظِيمَ وَأَتُوبُ إِلَيْهِ.", 100),
            WidgetZikrItem("تسبيح وذكر", "لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ.", 33),
            WidgetZikrItem("تسبيح وذكر", "اللَّهُمَّ صَلِّ وَسَلِّمْ وَبَارِكْ عَلَى نَبِيِّنَا مُحَمَّدٍ.", 100),
        )
        else -> listOf(
            WidgetZikrItem("أذكار الصباح", "أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ، وَالْحَمْدُ لِلَّهِ، لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ.", 1),
            WidgetZikrItem("أذكار الصباح", "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ: عَدَدَ خَلْقِهِ، وَرِضَا نَفْسِهِ، وَزِنَةَ عَرْشِهِ، وَمِدَادَ كَلِمَاتِهِ.", 3),
            WidgetZikrItem("أذكار الصباح", "بِسْمِ اللَّهِ الَّذِي لَا يَضُرُّ مَعَ اسْمِهِ شَيْءٌ فِي الْأَرْضِ وَلَا فِي السَّمَاءِ وَهُوَ السَّمِيعُ الْعَلِيمُ.", 3),
            WidgetZikrItem("أذكار الصباح", "اللَّهُمَّ بِكَ أَصْبَحْنَا، وَبِكَ أَمْسَيْنَا، وَبِكَ نَحْيَا، وَبِكَ نَمُوتُ، وَإِلَيْكَ النُّشُورُ.", 1),
            WidgetZikrItem("أذكار الصباح", "رَضِيتُ بِاللَّهِ رَبًّا، وَبِالْإِسْلَامِ دِينًا، وَبِمُحَمَّدٍ صَلَّى اللَّهُ عَلَيْهِ وَسَلَّمَ نَبِيًّا.", 3),
            WidgetZikrItem("أذكار الصباح", "يَا حَيُّ يَا قَيُّومُ بِرَحْمَتِكَ أَسْتَغِيثُ أَصْلِحْ لِي شَأْنِي كُلَّهُ وَلَا تَكِلْنِي إِلَى نَفْسِي طَرْفَةَ عَيْنٍ.", 1),
        )
    }

    fun computePrayerSnapshot(context: Context): WidgetPrayerSnapshot {
        val settings = AlarmStore.loadSettingsJson(context)
        val lat = settings?.optDouble("lat", 30.0444)?.takeIf { !it.isNaN() } ?: 30.0444
        val lng = settings?.optDouble("lng", 31.2357)?.takeIf { !it.isNaN() } ?: 31.2357
        val cityName = settings?.optString("cityName", "القاهرة") ?: "القاهرة"
        val dstMs = (settings?.optInt("dstOffsetHours", 0) ?: 0) * 3600_000L

        val coords = Coordinates(lat, lng)
        val params = resolveParameters(settings)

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

    private fun resolveParameters(settings: JSONObject?): CalculationParameters {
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
