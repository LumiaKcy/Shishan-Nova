package dev.shishan.campus

import android.app.Activity
import android.content.res.Configuration
import android.graphics.Color
import android.os.Bundle
import android.util.TypedValue
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import dev.shishan.campus.widget.ScheduleWidgetMedium
import dev.shishan.campus.widget.ScheduleWidgetSmall
import dev.shishan.campus.widget.WidgetMoment
import dev.shishan.campus.widget.WidgetSchedule
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime

/**
 * 仅 debug 包：用真实 RemoteViews 按手机桌面 2×2 / 4×2 尺寸渲染课程表小部件的各个场景，
 * 供没有可放小部件桌面的模拟器检查布局。adb shell am start -n dev.shishan.campus/.WidgetPreviewActivity
 */
class WidgetPreviewActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val tablet = intent.getBooleanExtra("tablet", false)
        val previewHeight = if (tablet) 340 else intent.getIntExtra("height", 156)
        val night = (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
        val monday = LocalDate.of(2026, 9, 7) // 第 1 周周一；2026-11-11 为第 10 周周三
        val wed = LocalDate.of(2026, 11, 11)
        val json = """{"v":1,"ready":true,"term":"2026-2027-1","start":"$monday","courses":[
          {"n":"高等数学 A","r":"一教 A102","d":3,"s":3,"f":"10:00","t":"11:40","w":[]},
          {"n":"程序设计基础","r":"信息楼 402","d":3,"s":5,"f":"14:30","t":"16:10","w":[]},
          {"n":"大学英语","r":"人文楼 305","d":3,"s":7,"f":"16:30","t":"18:10","w":[]},
          {"n":"中国近现代史纲要（示例长课程名）","r":"","d":3,"s":9,"f":"19:00","t":"20:35","w":[]},
          {"n":"植物学","r":"三教 B203","d":4,"s":1,"f":"08:00","t":"09:40","w":[]},
          {"n":"体育","r":"狮子山运动场","d":2,"s":1,"f":"08:00","t":"09:40","w":[10]}]}"""
        val ready = WidgetSchedule.parse(json)
        val empty = WidgetSchedule.parse("""{"v":1,"ready":false}""")
        val scenes = listOf(
            "上课前 07:30" to (ready to wed.atTime(7, 30)),
            "上课中 10:20" to (ready to wed.atTime(10, 20)),
            "课间 11:50" to (ready to wed.atTime(11, 50)),
            "全部上完 21:00 → 明天" to (ready to wed.atTime(21, 0)),
            "周五没课 → 周六也没课" to (ready to LocalDate.of(2026, 11, 13).atTime(9, 0)),
            "未导入课表" to (empty to wed.atTime(9, 0)),
        )
        val dp = { v: Int -> TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), resources.displayMetrics).toInt() }
        val column = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(dp(12), dp(12), dp(12), dp(12)) }
        column.setBackgroundColor(if (night) Color.rgb(20, 24, 22) else Color.rgb(120, 140, 160))
        for ((label, scene) in scenes) {
            val (schedule, at) = scene
            val m = WidgetMoment.of(schedule, at)
            column.addView(TextView(this).apply { text = label; setTextColor(Color.WHITE); textSize = 12f; setPadding(0, dp(10), 0, dp(4)) })
            val row = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
            for ((w, views) in listOf((if (tablet) 280 else 156) to ScheduleWidgetSmall().renderSized(this, m, schedule, if (tablet) 280 else 156, previewHeight), 0 to ScheduleWidgetMedium().renderSized(this, m, schedule, if (tablet) 600 else 300, previewHeight))) {
                val frame = FrameLayout(this)
                frame.addView(views.apply(this, frame))
                row.addView(frame, if (w > 0) LinearLayout.LayoutParams(dp(w), dp(previewHeight)).apply { marginEnd = dp(10) } else LinearLayout.LayoutParams(0, dp(previewHeight), 1f))
            }
            column.addView(row)
        }
        setContentView(ScrollView(this).apply { addView(column) })
    }
}
