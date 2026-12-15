package dev.shishan.campus

import android.webkit.CookieManager
import java.net.HttpURLConnection
import java.net.URL

/** Use the same session and exact hosts as the registered teaching pages.
 * No redirects: a login response belongs to the official authentication flow.
 */
internal object AcademicReader {
    private const val teaching = "http://byjxyt.hzau.edu.cn"
    private const val grades = "http://jwgl.hzau.edu.cn"
    private data class Resource(val root: String, val path: String, val menu: String, val index: String = path)
    private val resources = mapOf(
        "timetable" to Resource(teaching, "/kbcx/xskbcx_cxXsKb.html", "N2151", "/kbcx/xskbcx_cxXskbcxIndex.html"),
        "scores" to Resource(grades, "/cjcx/cjcx_cxDgXscj.html", "N305005"),
        "exams" to Resource(teaching, "/kwgl/kscx_cxXsksxxIndex.html", "N358105")
    )

    fun query(args: Map<*, *>): String? {
        val kind = args["kind"] as String
        val resource = resources[kind] ?: return null
        val year = args["year"] as Int
        val term = args["semester"] as Int
        val page = args["page"] as Int
        require(year in 2000..2100 && term in 1..2 && page in 1..50)
        val grid = kind != "timetable"
        val action = if (grid) "doType=query&" else ""
        val target = resource.root + resource.path + "?" + action + "gnmkdm=" + resource.menu
        val cookies = CookieManager.getInstance().getCookie(target)?.takeIf { it.isNotBlank() } ?: return null
        val conn = URL(target).openConnection() as HttpURLConnection
        try {
            conn.instanceFollowRedirects = false
            conn.useCaches = false
            conn.connectTimeout = 4000
            conn.readTimeout = 8000
            conn.requestMethod = "POST"
            conn.doOutput = true
            conn.setRequestProperty("Cookie", cookies)
            conn.setRequestProperty("Referer", resource.root + resource.index + "?gnmkdm=" + resource.menu + "&layout=default")
            conn.setRequestProperty("X-Requested-With", "XMLHttpRequest")
            conn.setRequestProperty("Accept", "application/json")
            conn.setRequestProperty("Content-Type", "application/x-www-form-urlencoded; charset=UTF-8")
            val body = "xnm=$year&xqm=" + (if (term == 1) "3" else "12") +
                (if (grid) "&queryModel.currentPage=$page&queryModel.showCount=100" else "")
            conn.outputStream.use { it.write(body.toByteArray()) }
            if (conn.responseCode != 200) return null
            return conn.inputStream.bufferedReader(Charsets.UTF_8).use { reader ->
                val b = CharArray(8192)
                val data = StringBuilder()
                while (true) {
                    val count = reader.read(b)
                    if (count < 0) break
                    if (data.length + count > 2000000) return null
                    data.append(b, 0, count)
                }
                data.toString().takeIf { it.trimStart().startsWith("{") }
            }
        } finally {
            conn.disconnect()
        }
    }
}
