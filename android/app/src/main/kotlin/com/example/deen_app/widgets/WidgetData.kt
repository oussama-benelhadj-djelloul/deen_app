package com.example.deen_app.widgets

import android.content.Context
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONObject
import java.util.Calendar

// Data the Flutter app precomputed for the widgets (lib/widget_sync.dart):
// prayer times for the coming days and a schedule of adhkar.
class WidgetData(
    val location: String,
    private val prayers: List<Pair<Long, String>>,
    private val adhkar: List<Triple<Long, String, String>>,
) {
    data class Prayer(val name: String, val time: Long)

    // The first prayer after [now]
    fun nextPrayer(now: Long): Prayer? =
        prayers.firstOrNull { it.first > now }?.let { Prayer(it.second, it.first) }

    // The six times of the day containing [now]
    fun todayPrayers(now: Long): List<Prayer> {
        val day = dayKey(now)
        return prayers.filter { dayKey(it.first) == day }.map { Prayer(it.second, it.first) }
    }

    // The dhikr scheduled for [now]: (label, text)
    fun currentDhikr(now: Long): Pair<String, String>? =
        adhkar.lastOrNull { it.first <= now }?.let { it.second to it.third }

    companion object {
        private const val KEY = "deen_widget_data"

        fun load(context: Context): WidgetData? {
            val raw = HomeWidgetPlugin.getData(context).getString(KEY, null) ?: return null
            return try {
                val json = JSONObject(raw)
                val p = json.getJSONArray("prayers")
                val a = json.getJSONArray("adhkar")
                WidgetData(
                    location = json.optString("location"),
                    prayers = (0 until p.length()).map {
                        val e = p.getJSONArray(it)
                        e.getLong(0) to e.getString(1)
                    },
                    adhkar = (0 until a.length()).map {
                        val e = a.getJSONArray(it)
                        Triple(e.getLong(0), e.getString(1), e.getString(2))
                    },
                )
            } catch (e: Exception) {
                null
            }
        }

        private fun dayKey(millis: Long): Int {
            val c = Calendar.getInstance().apply { timeInMillis = millis }
            return c.get(Calendar.YEAR) * 1000 + c.get(Calendar.DAY_OF_YEAR)
        }

        // 24-hour time without a leading zero on the hour, as in the app
        fun formatTime(millis: Long): String {
            val c = Calendar.getInstance().apply { timeInMillis = millis }
            return "${c.get(Calendar.HOUR_OF_DAY)}:%02d".format(c.get(Calendar.MINUTE))
        }

        // Same wording as the app: "بعد ساعة و20 دقيقة"
        fun countdown(target: Long, now: Long): String {
            val totalMinutes = Math.ceil((target - now) / 60000.0).toInt()
            if (totalMinutes <= 0) return "حان الآن"
            val hours = totalMinutes / 60
            val minutes = totalMinutes % 60
            val parts = mutableListOf<String>()
            if (hours > 0) parts += arabicCount(hours, "ساعة", "ساعتين", "ساعات")
            if (minutes > 0) parts += arabicCount(minutes, "دقيقة", "دقيقتين", "دقائق")
            return "بعد " + parts.joinToString(" و")
        }

        private fun arabicCount(n: Int, one: String, two: String, few: String) = when {
            n == 1 -> one
            n == 2 -> two
            n <= 10 -> "$n $few"
            else -> "$n $one"
        }
    }
}

// App colors (Tailwind zinc), mirrored for dark mode like lib/design.dart
class WidgetColors(dark: Boolean) {
    val zinc400 = if (dark) 0xFF71717B.toInt() else 0xFF9F9FA9.toInt()
    val zinc500 = if (dark) 0xFF9F9FA9.toInt() else 0xFF71717B.toInt()
    val zinc600 = if (dark) 0xFFD4D4D8.toInt() else 0xFF52525C.toInt()
    val zinc700 = if (dark) 0xFFE4E4E7.toInt() else 0xFF3F3F47.toInt()
    val foreground = if (dark) 0xFFFFFFFF.toInt() else 0xFF000000.toInt()
}
