package dev.shishan.campus

import android.app.*
import android.content.*
import android.os.Build
import android.os.PowerManager
import org.json.JSONArray

class StudyAlarm : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ACTION_TEST) {
            val late = (System.currentTimeMillis() - intent.getLongExtra("at", 0)) / 1000
            notifyUser(context, 483, "测试提醒", if (late < 5) "准时送达" else "比预定时间晚了 $late 秒")
        } else {
            update(context, null)
        }
    }

    companion object {
        private const val ACTION_TEST = "dev.shishan.campus.TEST_ALERT"
        private const val DEFAULT_WINDOW = 900_000L

        fun notifyUser(c: Context, id: Int, title: String, body: String) {
            val n = c.getSystemService(NotificationManager::class.java)
            if (!n.areNotificationsEnabled()) return
            n.createNotificationChannel(NotificationChannel("campus", "学习与生活提醒", NotificationManager.IMPORTANCE_HIGH))
            val launch = PendingIntent.getActivity(c, 48, Intent(c, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
            n.notify(id, Notification.Builder(c, "campus")
                .setSmallIcon(android.R.drawable.ic_popup_reminder).setContentTitle(title)
                .setContentText(body).setContentIntent(launch).setAutoCancel(true)
                .setCategory(Notification.CATEGORY_REMINDER)
                .setVisibility(Notification.VISIBILITY_PRIVATE).build())
        }

        private fun exactAllowed(manager: AlarmManager) =
            Build.VERSION.SDK_INT < 31 || manager.canScheduleExactAlarms()

        /** 普通的 setAndAllowWhileIdle 从 Android 12 起会被系统合并推迟，提醒必须用精确闹钟。 */
        private fun arm(manager: AlarmManager, at: Long, intent: PendingIntent) {
            if (exactAllowed(manager)) {
                try {
                    manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
                    return
                } catch (_: SecurityException) {
                    // 检查之后权限被收回，退回非精确闹钟。
                }
            }
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
        }

        fun status(c: Context): Map<String, Boolean> = mapOf(
            "exact" to exactAllowed(c.getSystemService(AlarmManager::class.java)),
            "unrestricted" to c.getSystemService(PowerManager::class.java)
                .isIgnoringBatteryOptimizations(c.packageName),
        )

        /** 与课程提醒走同一条定时路径，供用户在自己的手机上确认是否准时。 */
        fun test(c: Context) {
            val at = System.currentTimeMillis() + 60_000
            arm(
                c.getSystemService(AlarmManager::class.java), at,
                PendingIntent.getBroadcast(
                    c, 472,
                    Intent(c, StudyAlarm::class.java).setAction(ACTION_TEST).putExtra("at", at),
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                ),
            )
        }

        /** [payload] 为空表示闹钟到点、开机或时间变化；否则是应用同步来的新列表。 */
        fun update(c: Context, payload: String?) {
            val store = c.getSharedPreferences("study", Context.MODE_PRIVATE)
            val original = store.getString("events", null) ?: "[]"
            val manager = c.getSystemService(AlarmManager::class.java)
            val alarm = PendingIntent.getBroadcast(c, 471, Intent(c, StudyAlarm::class.java), PendingIntent.FLAG_IMMUTABLE)
            val now = System.currentTimeMillis()

            // 新列表不含已到点的提醒，先把旧列表里还没发出的补发，避免打开应用时被顶掉。
            val pending = JSONArray(original)
            while (pending.length() > 0) {
                val event = pending.getJSONObject(0)
                val at = event.getLong("at")
                if (at > now) break
                if (payload != "[]" && now < event.optLong("until", at + DEFAULT_WINDOW)) {
                    notifyUser(c, event.toString().hashCode(), event.getString("title"), event.getString("body"))
                }
                pending.remove(0)
            }

            val queue = if (payload == null) pending else JSONArray(payload)
            while (queue.length() > 0 && queue.getJSONObject(0).getLong("at") <= now) queue.remove(0)
            val next = queue.toString()
            if (next != original) store.edit().putString("events", next).apply()

            // 列表没变也重新设置：强行停止或系统清理后，已注册的闹钟会消失。
            if (queue.length() == 0) manager.cancel(alarm)
            else arm(manager, queue.getJSONObject(0).getLong("at"), alarm)
        }
    }
}
