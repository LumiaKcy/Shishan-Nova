package dev.shishan.campus.widget

import android.content.Context
import org.json.JSONObject
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.temporal.ChronoUnit

/** 应用推送的精简课表；只在本机 SharedPreferences 中保存，不含账号信息。 */
data class WidgetCourse(
    val name: String,
    val room: String,
    val day: Int,
    val from: LocalTime,
    val to: LocalTime,
    val weeks: List<Int>,
)

data class WidgetSchedule(val ready: Boolean, val start: LocalDate?, val courses: List<WidgetCourse>) {
    /** 与应用一致：第 1 周从开学日期所在周起，超出 1–30 周视为不在教学周。 */
    fun week(date: LocalDate): Int? {
        val start = start ?: return null
        val days = ChronoUnit.DAYS.between(start, date)
        if (days < 0) return null
        val w = (days / 7 + 1).toInt()
        return if (w in 1..30) w else null
    }

    fun coursesOn(date: LocalDate): List<WidgetCourse> {
        if (start != null && week(date) == null) return emptyList()
        val w = week(date)
        return courses.filter { c ->
            c.day == date.dayOfWeek.value && (w == null || c.weeks.isEmpty() || c.weeks.contains(w))
        }.sortedBy { it.from }
    }

    companion object {
        private const val PREFS = "schedule_widget"
        private const val KEY = "payload"

        fun save(context: Context, json: String) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY, json).apply()
        }

        fun load(context: Context): WidgetSchedule =
            parse(context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, null))

        fun parse(raw: String?): WidgetSchedule {
            if (raw.isNullOrEmpty()) return WidgetSchedule(false, null, emptyList())
            return try {
                val o = JSONObject(raw)
                if (!o.optBoolean("ready")) return WidgetSchedule(false, null, emptyList())
                val start = o.optString("start").takeIf { it.isNotEmpty() && it != "null" }?.let(LocalDate::parse)
                val arr = o.optJSONArray("courses")
                val list = buildList {
                    for (i in 0 until (arr?.length() ?: 0)) {
                        val c = arr!!.getJSONObject(i)
                        val weeks = c.optJSONArray("w")
                        add(WidgetCourse(
                            name = c.optString("n"),
                            room = c.optString("r"),
                            day = c.optInt("d"),
                            from = LocalTime.parse(c.getString("f")),
                            to = LocalTime.parse(c.getString("t")),
                            weeks = (0 until (weeks?.length() ?: 0)).map { weeks!!.getInt(it) },
                        ))
                    }
                }
                WidgetSchedule(true, start, list)
            } catch (_: Exception) {
                WidgetSchedule(false, null, emptyList())
            }
        }
    }
}

enum class CourseState { DONE, LIVE, NEXT }

/** 某一时刻的展示状态：今天的课各自处于什么阶段，以及今天上完后明天的安排。 */
data class WidgetMoment(
    val now: LocalDateTime,
    val week: Int?,
    val noStartDate: Boolean,
    val outOfTerm: Boolean,
    val today: List<Pair<WidgetCourse, CourseState>>,
    val tomorrow: List<WidgetCourse>,
) {
    val remaining get() = today.filter { it.second != CourseState.DONE }
    val live get() = today.firstOrNull { it.second == CourseState.LIVE }?.first
    val next get() = today.firstOrNull { it.second == CourseState.NEXT }?.first

    /** 下一次需要刷新的时刻：最近的上课/下课时间，否则明天零点。 */
    fun nextRefresh(): LocalDateTime {
        val t = now.toLocalTime()
        val boundary = today.flatMap { listOf(it.first.from, it.first.to) }.filter { it.isAfter(t) }.minOrNull()
        return if (boundary != null) now.toLocalDate().atTime(boundary)
        else now.toLocalDate().plusDays(1).atStartOfDay().plusMinutes(1)
    }

    companion object {
        fun of(s: WidgetSchedule, now: LocalDateTime): WidgetMoment {
            val date = now.toLocalDate()
            val t = now.toLocalTime()
            val today = s.coursesOn(date).map { c ->
                c to when {
                    !t.isBefore(c.to) -> CourseState.DONE
                    !t.isBefore(c.from) -> CourseState.LIVE
                    else -> CourseState.NEXT
                }
            }
            return WidgetMoment(
                now = now,
                week = s.week(date),
                noStartDate = s.start == null,
                outOfTerm = s.start != null && s.week(date) == null,
                today = today,
                tomorrow = s.coursesOn(date.plusDays(1)),
            )
        }
    }
}
