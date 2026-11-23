package com.faris.noor.adhan

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.batoulapps.adhan.CalculationMethod
import com.batoulapps.adhan.CalculationParameters
import com.batoulapps.adhan.Coordinates
import com.batoulapps.adhan.HighLatitudeRule
import com.batoulapps.adhan.Madhab
import com.batoulapps.adhan.PrayerTimes
import com.batoulapps.adhan.data.DateComponents
import com.faris.noor.reminders.ReminderBridge
import com.faris.noor.widgets.WidgetStore
import org.json.JSONObject
import java.util.Calendar
import java.util.Date

/**
 * Listens for device boot, manual clock change, timezone/DST change, or app update.
 * Recomputes the next 7 days of Adhan, Iqama, and Pre-Adhan events natively via
 * com.batoulapps.adhan so alarms survive even if Flutter is never opened.
 */
class BootAndTimeReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent?) {
        // Always re-register saved Azkar & Salawat reminders and refresh widgets on boot/time change
        ReminderBridge.rescheduleSavedAlarms(context)
        WidgetStore.refreshAll(context)

        val settings = AlarmStore.loadSettingsJson(context)
        if (settings != null) {
            val recomputed = recomputeSevenDaysNatively(settings)
            if (recomputed.isNotEmpty()) {
                AlarmStore.cancelAllInAlarmManager(context)
                AlarmStore.saveEvents(context, recomputed)
                AlarmStore.scheduleAllInAlarmManager(context, recomputed)
                return
            }
        }
        // Fallback: re-register already persisted future events
        val existing = AlarmStore.loadEvents(context)
        if (existing.isNotEmpty()) {
            AlarmStore.scheduleAllInAlarmManager(context, existing)
        }
    }

    private fun recomputeSevenDaysNatively(settings: JSONObject): List<ScheduledAlarmEvent> {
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

                if (preAdhanEnabled) {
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

    private fun resolveParameters(settings: JSONObject): CalculationParameters {
        val method = when (settings.optString("method", "egyptian")) {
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
        params.madhab = if (settings.optString("madhab", "shafi") == "hanafi") {
            Madhab.HANAFI
        } else {
            Madhab.SHAFI
        }
        params.highLatitudeRule = when (settings.optString("highLatRule", "middleOfTheNight")) {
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
