package dev.shishan.campus.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.util.TypedValue
import android.widget.RemoteViews
import dev.shishan.campus.MainActivity
import dev.shishan.campus.R
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter

private val HM: DateTimeFormatter = DateTimeFormatter.ofPattern("HH:mm")
private val DAYS = arrayOf("一", "二", "三", "四", "五", "六", "日")
private const val ACTION_TICK = "dev.shishan.campus.widget.TICK"

/** 两种尺寸共用：渲染、点击打开应用、按上下课时刻安排下一次刷新。 */
abstract class ScheduleWidgetBase : AppWidgetProvider() {
    abstract fun render(context: Context, m: WidgetMoment, s: WidgetSchedule): RemoteViews
    open fun renderSized(context: Context, m: WidgetMoment, s: WidgetSchedule, width: Int, height: Int): RemoteViews = render(context, m, s)

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) {
        refreshAll(context)
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        refreshAll(context)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            ACTION_TICK, Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED -> refreshAll(context)
        }
    }

    override fun onEnabled(context: Context) = refreshAll(context)

    companion object {
        private data class WidgetEntry(
            val cls: Class<out ScheduleWidgetBase>,
            val create: () -> ScheduleWidgetBase,
        )

        private val providers = mapOf(
            "small" to WidgetEntry(ScheduleWidgetSmall::class.java, ::ScheduleWidgetSmall),
            "medium" to WidgetEntry(ScheduleWidgetMedium::class.java, ::ScheduleWidgetMedium),
        )

        /** 应用推送新课表或时间到点时调用：重绘所有已放置的小部件，并预约下一次刷新。 */
        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val schedule = WidgetSchedule.load(context)
            val moment = WidgetMoment.of(schedule, LocalDateTime.now())
            var placed = false
            for (entry in providers.values) {
                val ids = manager.getAppWidgetIds(ComponentName(context, entry.cls))
                if (ids.isEmpty()) continue
                placed = true
                for (id in ids) {
                    val provider = entry.create()
                    val options = manager.getAppWidgetOptions(id)
                    fun sized(w: Int, h: Int): RemoteViews = provider.renderSized(context, moment, schedule, w, h).also {
                        it.setOnClickPendingIntent(R.id.widget_root, openApp(context))
                    }
                    val views = if (Build.VERSION.SDK_INT >= 31) {
                        @Suppress("DEPRECATION")
                        val exact = options.getParcelableArrayList<SizeF>(AppWidgetManager.OPTION_APPWIDGET_SIZES)
                        val sizes = exact?.filter { it.width.isFinite() && it.height.isFinite() && it.width > 0 && it.height > 0 }?.distinct()?.take(16)
                        val fallback = if (provider is ScheduleWidgetSmall) listOf(SizeF(110f, 110f), SizeF(240f, 200f))
                            else listOf(SizeF(250f, 110f), SizeF(400f, 220f), SizeF(400f, 320f))
                        RemoteViews((sizes?.takeIf { it.isNotEmpty() } ?: fallback).associateWith { sized(it.width.toInt(), it.height.toInt()) })
                    } else {
                        val portrait = sized(options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 156), options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 156))
                        val landscape = sized(options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, 250), options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 156))
                        RemoteViews(landscape, portrait)
                    }
                    manager.updateAppWidget(id, views)
                }
            }
            if (placed) scheduleNext(context, moment.nextRefresh())
        }

        /** 查询桌面固定能力及各规格小部件当前已放置数量。 */
        fun status(context: Context): Map<String, Any> {
            val manager = AppWidgetManager.getInstance(context)
            return mapOf(
                "canPin" to manager.isRequestPinAppWidgetSupported,
                "smallCount" to manager.getAppWidgetIds(ComponentName(context, ScheduleWidgetSmall::class.java)).size,
                "mediumCount" to manager.getAppWidgetIds(ComponentName(context, ScheduleWidgetMedium::class.java)).size,
            )
        }

        /** 请求系统桌面固定指定规格（small/medium）小部件；启动器不支持或参数无效返回 false。 */
        fun requestPin(context: Context, size: String): Boolean {
            val entry = providers[size] ?: return false
            val manager = AppWidgetManager.getInstance(context)
            if (!manager.isRequestPinAppWidgetSupported) return false
            return manager.requestPinAppWidget(ComponentName(context, entry.cls), null, null)
        }

        private fun openApp(context: Context): PendingIntent = PendingIntent.getActivity(
            context, 0,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

        /** 非精确闹钟，不需要额外权限；系统可能延后几分钟，另有 30 分钟周期刷新兜底。 */
        private fun scheduleNext(context: Context, at: LocalDateTime) {
            val alarm = context.getSystemService(AlarmManager::class.java) ?: return
            val pi = PendingIntent.getBroadcast(
                context, 1,
                Intent(context, ScheduleWidgetSmall::class.java).setAction(ACTION_TICK),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            val millis = at.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli() + 5_000
            alarm.set(AlarmManager.RTC, millis, pi)
        }

        /** 小尺寸写全日期；4×2 标题旁空间有限，只写星期。 */
        fun header(m: WidgetMoment, s: WidgetSchedule, withDate: Boolean = true): String {
            val d = m.now.toLocalDate()
            val weekday = "周${DAYS[d.dayOfWeek.value - 1]}"
            val day = if (withDate) "${d.monthValue}月${d.dayOfMonth}日 $weekday" else weekday
            return when {
                m.week != null -> "$day · 第${m.week}周"
                s.ready && m.noStartDate -> "$day · 未设开学日期"
                else -> day
            }
        }

        /** 今天没有更多课时的说明（上完 / 没课 / 未开学 / 未导入）。 */
        fun idleText(context: Context, m: WidgetMoment, s: WidgetSchedule): Pair<String, String> {
            if (!s.ready) return context.getString(R.string.widget_not_ready) to context.getString(R.string.widget_not_ready_hint)
            if (m.outOfTerm) return "不在教学周内" to "开学日期可在应用课表 ⋮ 中修改"
            val title = if (m.today.isEmpty()) "今天没课" else "今天的课上完了"
            val first = m.tomorrow.firstOrNull()
            val hint = if (first != null) "明天 ${first.from.format(HM)} ${first.name}" else "明天也没有课"
            return title to hint
        }

        fun time(c: WidgetCourse) = "${c.from.format(HM)}–${c.to.format(HM)}"
        fun place(c: WidgetCourse) = c.room.ifBlank { "教室待定" }
    }
}

/** 2×2：正在上 / 下一节课，一眼看到要去哪。 */
class ScheduleWidgetSmall : ScheduleWidgetBase() {
    override fun render(context: Context, m: WidgetMoment, s: WidgetSchedule): RemoteViews {
        return renderSized(context, m, s, 156, 156)
    }
    override fun renderSized(context: Context, m: WidgetMoment, s: WidgetSchedule, width: Int, height: Int): RemoteViews {
        val v = RemoteViews(context.packageName, if (height < 150) R.layout.widget_schedule_small_compact else R.layout.widget_schedule_small)
        if (height < 150) v.setViewVisibility(R.id.widget_header, View.GONE)
        if (width >= 240 && height >= 200) {
            v.setTextViewTextSize(R.id.widget_title, TypedValue.COMPLEX_UNIT_SP, 22f)
            v.setTextViewTextSize(R.id.widget_detail, TypedValue.COMPLEX_UNIT_SP, 16f)
            v.setTextViewTextSize(R.id.widget_header, TypedValue.COMPLEX_UNIT_SP, 13f)
        }
        v.setTextViewText(R.id.widget_header, header(m, s))
        val c = m.live ?: m.next
        if (c == null) {
            val (title, hint) = idleText(context, m, s)
            v.setTextViewText(R.id.widget_badge, if (s.ready) "今天" else "课表")
            v.setTextViewText(R.id.widget_title, title)
            v.setTextViewText(R.id.widget_detail, hint)
            v.setViewVisibility(R.id.widget_footer, View.GONE)
            return v
        }
        val live = c == m.live
        v.setTextViewText(R.id.widget_badge, if (live) "进行中" else "下一节")
        v.setTextViewText(R.id.widget_title, c.name)
        v.setTextViewText(R.id.widget_detail, "${time(c)}\n${place(c)}")
        val after = m.remaining.size - 1
        v.setViewVisibility(R.id.widget_footer, if (height < 150) View.GONE else View.VISIBLE)
        v.setTextViewText(R.id.widget_footer, if (after > 0) "之后还有 $after 节" else "今天最后一节")
        return v
    }
}

/** 4×2：今日课表，最多三行（开始时间、课程名、教室），正在上的一行高亮；已上完的课让位给后面的课。 */
class ScheduleWidgetMedium : ScheduleWidgetBase() {
    private val rows = listOf(
        intArrayOf(R.id.row0, R.id.row0_time, R.id.row0_name, R.id.row0_room),
        intArrayOf(R.id.row1, R.id.row1_time, R.id.row1_name, R.id.row1_room),
        intArrayOf(R.id.row2, R.id.row2_time, R.id.row2_name, R.id.row2_room),
        intArrayOf(R.id.row3, R.id.row3_time, R.id.row3_name, R.id.row3_room),
        intArrayOf(R.id.row4, R.id.row4_time, R.id.row4_name, R.id.row4_room),
        intArrayOf(R.id.row5, R.id.row5_time, R.id.row5_name, R.id.row5_room),
    )

    override fun render(context: Context, m: WidgetMoment, s: WidgetSchedule): RemoteViews {
        return renderSized(context, m, s, 300, 156)
    }
    override fun renderSized(context: Context, m: WidgetMoment, s: WidgetSchedule, width: Int, height: Int): RemoteViews {
        val expanded = width >= 400 && height >= 220
        val v = RemoteViews(context.packageName, if (expanded) R.layout.widget_schedule_medium_expanded else R.layout.widget_schedule_medium)
        v.setTextViewText(R.id.widget_header, header(m, s, withDate = expanded))
        val left = m.remaining.size
        v.setTextViewText(R.id.widget_badge, when {
            !s.ready -> "课表"
            m.today.isEmpty() -> "今天没课"
            left == 0 -> "已上完"
            else -> "还有 $left 节"
        })
        // 今天还有课：从第一节未结束的课开始列；否则列明天的课。
        val showTomorrow = s.ready && left == 0 && m.tomorrow.isNotEmpty()
        val items: List<Pair<WidgetCourse, CourseState?>> = when {
            left > 0 -> m.remaining.map { it.first to it.second }
            showTomorrow -> m.tomorrow.map { it to null }
            else -> emptyList()
        }
        v.setViewVisibility(R.id.widget_section, if (showTomorrow) View.VISIBLE else View.GONE)
        v.setTextViewText(R.id.widget_section, if (m.today.isEmpty()) "今天没课 · 明天" else "今天的课上完了 · 明天")
        val scale = context.resources.configuration.fontScale.coerceAtLeast(1f)
        val rowHeight = (20 + 20 * scale).toInt()
        val overhead = ((if (showTomorrow) 86 else 64) * scale).toInt()
        val maxRows = if (expanded) ((height - overhead) / rowHeight).coerceIn(1, 6)
            else if (height < 140) { if (showTomorrow) 1 else 2 } else if (showTomorrow) 2 else 3
        for ((i, ids) in rows.take(if (expanded) 6 else 3).withIndex()) {
            val item = items.getOrNull(i)
            if (item == null || i >= maxRows) { v.setViewVisibility(ids[0], View.GONE); continue }
            val (c, state) = item
            v.setViewVisibility(ids[0], View.VISIBLE)
            v.setInt(ids[0], "setBackgroundResource", if (state == CourseState.LIVE) R.drawable.widget_chip else R.drawable.widget_card)
            v.setTextViewText(ids[1], if (expanded) time(c) else c.from.format(HM))
            v.setTextViewText(ids[2], c.name)
            v.setTextViewText(ids[3], place(c))
        }
        if (items.isEmpty()) {
            val (title, hint) = idleText(context, m, s)
            v.setViewVisibility(R.id.widget_empty, View.VISIBLE)
            v.setTextViewText(R.id.widget_empty_title, title)
            v.setTextViewText(R.id.widget_empty_hint, hint)
        } else {
            v.setViewVisibility(R.id.widget_empty, View.GONE)
        }
        return v
    }
}
