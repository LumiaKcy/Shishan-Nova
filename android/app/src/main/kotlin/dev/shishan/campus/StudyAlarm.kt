package dev.shishan.campus

import android.app.*
import android.content.*
import org.json.JSONArray

class StudyAlarm : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = update(context, null)

    companion object {
        fun notifyUser(c: Context, id: Int, title: String, body: String) {
            val n = c.getSystemService(NotificationManager::class.java)
            if (!n.areNotificationsEnabled()) return
            n.createNotificationChannel(NotificationChannel("campus", "学习与生活提醒", NotificationManager.IMPORTANCE_HIGH))
            val launch = PendingIntent.getActivity(c, 48, Intent(c, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
            n.notify(id, Notification.Builder(c, "campus")
                .setSmallIcon(android.R.drawable.ic_popup_reminder).setContentTitle(title)
                .setContentText(body).setContentIntent(launch).setAutoCancel(true)
                .setVisibility(Notification.VISIBILITY_PRIVATE).build())
        }

        fun update(c: Context, payload: String?) {
            val store = c.getSharedPreferences("study", Context.MODE_PRIVATE)
            val original = store.getString("events", "[]")
            if (payload != null && payload == original) return
            val manager = c.getSystemService(AlarmManager::class.java)
            val alarm = PendingIntent.getBroadcast(c, 471, Intent(c, StudyAlarm::class.java), PendingIntent.FLAG_IMMUTABLE)
            val queue = JSONArray(payload ?: original ?: "[]")
            val now = System.currentTimeMillis()
            while (queue.length() > 0) {
                val event = queue.getJSONObject(0)
                val at = event.getLong("at")
                if (at > now) break
                if (payload == null && now - at < 900000L) {
                    notifyUser(c, event.toString().hashCode(), event.getString("title"), event.getString("body"))
                }
                queue.remove(0)
            }
            store.edit().putString("events", queue.toString()).apply()
            if (queue.length() == 0) {
                manager.cancel(alarm)
            } else {
                manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, queue.getJSONObject(0).getLong("at"), alarm)
            }
        }
    }
}
