package dev.shishan.campus

import android.webkit.CookieManager
import java.net.URL
import javax.net.ssl.HttpsURLConnection

// Reuse the school session to enter the student running report directly.
internal object RunningReader {
    private const val summary = "https://tygl.hzau.edu.cn/main.php?module=stu&title=stu_sun_score"
    private const val detail = "https://tygl.hzau.edu.cn/api.php?module=stu&file=ajax_stu&title=stu_sun_score&action=getRecordDetail&isAjax=1"

    private const val host = "tygl.hzau.edu.cn"
    private val allowed = setOf(host, "cas.hzau.edu.cn", "cas-paas.hzau.edu.cn", "authx-service.hzau.edu.cn")

    private fun login(): Boolean {
        val jar = CookieManager.getInstance()
        var url = URL("https://cas-paas.hzau.edu.cn/cas/login?service=https%3A%2F%2F$host%2F")
        repeat(10) {
            require(url.protocol == "https" && url.host in allowed && url.userInfo == null && url.port in listOf(-1, 443))
            val address = url.toString()
            val c = url.openConnection() as HttpsURLConnection
            try {
                c.instanceFollowRedirects = false
                c.useCaches = false
                c.connectTimeout = 4000
                c.readTimeout = 5000
                jar.getCookie(address)?.let { c.setRequestProperty("Cookie", it) }
                val status = c.responseCode
                c.headerFields.entries.filter { it.key.equals("Set-Cookie", true) }
                    .flatMap { it.value }.forEach { jar.setCookie(address, it) }
                if (status == 200) return url.host == host
                if (status !in listOf(301,302,303,307,308)) return false
                url = URL(url, c.getHeaderField("Location") ?: return false)
            } finally {
                c.disconnect()
            }
        }
        return false
    }

    fun read(method: String, args: Map<*, *>): String? {
        if (method == "attendance") return request(method, args)
        val page = request(method, args)
        if (page != null && page.contains("学号") && page.contains("环湖跑")) return page
        return if (login()) request(method, args) else null
    }

    private fun request(method: String, args: Map<*, *>): String? {
        val details = method == "attendance"
        val target = if (details) detail else summary
        val cookie = CookieManager.getInstance().getCookie(target)?.takeIf { it.isNotBlank() } ?: return null
        val connection = URL(target).openConnection() as HttpsURLConnection
        try {
            connection.instanceFollowRedirects = false
            connection.useCaches = false
            connection.connectTimeout = 4000
            connection.readTimeout = 6000
            connection.setRequestProperty("Cookie", cookie)
            if (details) {
                val id = args["studentId"] as String
                val date = args["date"] as String
                val term = args["term"] as String
                val page = args["page"] as Int
                require(id.matches(Regex("[0-9]{5,20}")) && page in 1..10)
                require(date.matches(Regex("20[0-9]{2}-[0-9]{2}-[0-9]{2}")))
                require(term.matches(Regex("20[0-9]{2}-[0-9]{4}-[12]")))
                connection.requestMethod = "POST"
                connection.doOutput = true
                connection.setRequestProperty("Referer", summary)
                connection.setRequestProperty("Content-Type", "application/x-www-form-urlencoded; charset=UTF-8")
                val body = "stuNo=$id&eventNo=801&detailDate=$date&detailYearTerm=$term&trgtPage=$page&pageSize=20"
                connection.outputStream.use { it.write(body.toByteArray()) }
            }
            if (connection.responseCode != 200) return null
            return connection.inputStream.bufferedReader(Charsets.UTF_8).use { reader ->
                val buffer = CharArray(8192)
                val data = StringBuilder()
                while (true) {
                    val n = reader.read(buffer)
                    if (n < 0) break
                    if (data.length + n > 600000) return null
                    data.append(buffer, 0, n)
                }
                data.toString()
            }
        } finally {
            connection.disconnect()
        }
    }
}
