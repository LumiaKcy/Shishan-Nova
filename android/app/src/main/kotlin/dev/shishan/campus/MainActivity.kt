package dev.shishan.campus

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import android.webkit.CookieManager
import android.webkit.WebStorage
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import dev.shishan.campus.widget.ScheduleWidgetBase
import dev.shishan.campus.widget.WidgetSchedule
import java.io.File

class MainActivity : FlutterActivity() {
    private var pendingAlerts: MethodChannel.Result? = null

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 481) {
            pendingAlerts?.success(grantResults.firstOrNull() == 0)
            pendingAlerts = null
        }
    }
    private var pendingMediaResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.shishan.campus/library_seats")
            .setMethodCallHandler { call, result ->
                if (call.method !in setOf("connect", "loans")) {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                kotlin.concurrent.thread {
                    val response = runCatching {
                        if (call.method == "loans") LoanReader.read() else SeatSession.connect()
                    }
                    runOnUiThread {
                        if (response.isSuccess) result.success(response.getOrNull())
                        else result.error("offline","Library unavailable",null)
                    }
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.shishan.campus/power")
            .setMethodCallHandler { call, result ->
                if (call.method != "current") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                kotlin.concurrent.thread {
                    val response = runCatching { PowerReader.read() }.getOrNull()
                    runOnUiThread { result.success(response) }
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.shishan.campus/alerts")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "schedule" -> { StudyAlarm.update(this, call.arguments as String); result.success(null) }
                    "enable" -> {
                        if (android.os.Build.VERSION.SDK_INT >= 33 && checkSelfPermission("android.permission.POST_NOTIFICATIONS") != 0 && pendingAlerts == null) {
                            pendingAlerts = result
                            requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"), 481)
                        } else result.success(getSystemService(android.app.NotificationManager::class.java).areNotificationsEnabled())
                    }
                    "status" -> result.success(StudyAlarm.status(this))
                    "test" -> { StudyAlarm.test(this); result.success(null) }
                    "low" -> { StudyAlarm.notifyUser(this, 482, "宿舍余额不足", call.arguments as String); result.success(null) }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.shishan.campus/official_session")
            .setMethodCallHandler { call, result ->
                if (call.method == "flush") {
                    try {
                        CookieManager.getInstance().flush()
                        result.success(null)
                    } catch (error: RuntimeException) {
                        result.error("flush_failed", "School session was not saved", null)
                    }
                    return@setMethodCallHandler
                }
                if (call.method != "clear") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    val cookies = CookieManager.getInstance()
                    cookies.removeAllCookies {
                        try {
                            cookies.flush()
                            WebStorage.getInstance().deleteAllData()
                            result.success(null)
                        } catch (error: RuntimeException) {
                            result.error("clear_failed", "School session cleanup failed", null)
                        }
                    }
                } catch (error: RuntimeException) {
                    result.error("clear_failed", "School session cleanup failed", null)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.shishan.campus/running")
            .setMethodCallHandler { call, result ->
                if (call.method != "summary" && call.method != "attendance") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val args = call.arguments as? Map<*, *> ?: emptyMap<Any, Any>()
                kotlin.concurrent.thread {
                    val response = runCatching { RunningReader.read(call.method, args) }.getOrNull()
                    runOnUiThread { result.success(response) }
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.shishan.campus/academic")
            .setMethodCallHandler { call, result ->
                val args = call.arguments as? Map<*, *>
                if (args == null || call.method != "query") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                kotlin.concurrent.thread {
                    val response = runCatching { AcademicReader.query(args) }.getOrNull()
                    runOnUiThread { result.success(response) }
                }
            }
        // 课程表小部件：同步课表 JSON、查询放置状态、请求桌面固定与跳转应用权限设置。
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.shishan.campus/schedule_widget")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "update" -> {
                        val json = call.argument<String>("json").orEmpty()
                        WidgetSchedule.save(applicationContext, json)
                        ScheduleWidgetBase.refreshAll(applicationContext)
                        result.success(null)
                    }
                    "status" -> result.success(ScheduleWidgetBase.status(applicationContext))
                    "pin" -> {
                        val size = call.argument<String>("size").orEmpty()
                        result.success(ScheduleWidgetBase.requestPin(applicationContext, size))
                    }
                    "openSettings" -> {
                        try {
                            startActivity(
                                Intent(
                                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                    Uri.fromParts("package", packageName, null),
                                )
                            )
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.shishan.campus/official_links")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "open" -> {
                        val address = call.argument<String>("url")
                        val uri = address?.let(Uri::parse)
                        val host = uri?.host.orEmpty()
                        if (uri == null || uri.scheme != "https" || uri.userInfo != null ||
                            !(host == "hzau.edu.cn" || host.endsWith(".hzau.edu.cn"))) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        try {
                            startActivity(Intent(Intent.ACTION_VIEW, uri).addCategory(Intent.CATEGORY_BROWSABLE))
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    "dial" -> {
                        val phone = call.argument<String>("phone")
                        if (phone !in OFFICIAL_PHONES) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        try {
                            startActivity(Intent(Intent.ACTION_DIAL, Uri.fromParts("tel", phone, null)))
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.shishan.campus/media")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickScheduleBackground" -> {
                        pendingMediaResult?.success(null)
                        pendingMediaResult = result
                        try {
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "image/*"
                            }
                            startActivityForResult(intent, REQUEST_PICK_BG)
                        } catch (_: Exception) {
                            pendingMediaResult?.success(null)
                            pendingMediaResult = null
                        }
                    }
                    "clearScheduleBackground" -> {
                        deleteOldBackgrounds()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQUEST_PICK_BG) {
            val pending = pendingMediaResult
            pendingMediaResult = null
            val uri = data?.data
            if (pending == null) return
            if (resultCode != Activity.RESULT_OK || uri == null) {
                pending.success(null)
                return
            }
            try {
                val copied = copyBackgroundToFilesDir(uri)
                pending.success(copied)
            } catch (_: Exception) {
                pending.success(null)
            }
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun copyBackgroundToFilesDir(uri: Uri): String? {
        val resolver = applicationContext.contentResolver
        resolver.openInputStream(uri)?.use { input ->
            val target = File(filesDir, "schedule_bg_${System.currentTimeMillis()}.img")
            val buffer = ByteArray(16 * 1024)
            var total = 0L
            target.outputStream().use { out ->
                while (true) {
                    val read = input.read(buffer)
                    if (read <= 0) break
                    total += read
                    if (total > MAX_BG_BYTES) {
                        target.delete()
                        return null
                    }
                    out.write(buffer, 0, read)
                }
            }
            deleteOldBackgrounds(keep = target.name)
            return target.absolutePath
        }
        return null
    }

    private fun deleteOldBackgrounds(keep: String? = null) {
        filesDir.listFiles()?.forEach { file ->
            if (file.name.startsWith("schedule_bg_") && file.name != keep) {
                file.delete()
            }
        }
    }

    private companion object {
        const val REQUEST_PICK_BG = 4101
        const val MAX_BG_BYTES = 20L * 1024 * 1024
        val OFFICIAL_PHONES = setOf(
            "027-87671141",
            "027-87671142",
            "027-87671181",
            "027-87280875",
            "027-87284389",
        )
    }
}
