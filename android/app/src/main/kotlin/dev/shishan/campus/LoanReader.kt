package dev.shishan.campus

import android.net.Uri
import android.util.Base64
import android.webkit.CookieManager
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

/** Read only the signed-in user's loan summary, without persisting portal tickets. */
internal object LoanReader {
    private const val portal = "portal-paas.hzau.edu.cn"
    private val loginHosts = setOf("cas-paas.hzau.edu.cn", "cas.hzau.edu.cn", "authx-service.hzau.edu.cn")

    private fun connection(url: URL) = (url.openConnection() as HttpURLConnection).apply {
        instanceFollowRedirects = false
        useCaches = false
        connectTimeout = 5000
        readTimeout = 8000
    }

    private fun authenticate(): String? {
        val jar = CookieManager.getInstance()
        var url = URL("https://cas-paas.hzau.edu.cn/cas/login?service=https%3A%2F%2F$portal%2F")
        repeat(10) {
            require(url.protocol == "https" && url.userInfo == null && url.port in listOf(-1, 443))
            if (url.host == portal) {
                val ticket = Uri.parse(url.toString()).getQueryParameter("ticket") ?: return null
                val claims = Base64.decode(ticket.split('.')[1], Base64.URL_SAFE or Base64.NO_WRAP)
                return JSONObject(String(claims, Charsets.UTF_8)).getString("idToken").takeIf { it.isNotBlank() }
            }
            require(url.host in loginHosts)
            val conn = connection(url)
            try {
                val address = url.toString()
                jar.getCookie(address)?.let { conn.setRequestProperty("Cookie", it) }
                val status = conn.responseCode
                conn.headerFields.entries.filter { it.key.equals("Set-Cookie", true) }
                    .flatMap { it.value }.forEach { jar.setCookie(address, it) }
                if (status == 200) return null
                require(status in listOf(301, 302, 303, 307, 308))
                url = URL(url, requireNotNull(conn.getHeaderField("Location")))
            } finally {
                conn.disconnect()
            }
        }
        return null
    }

    fun read(): String? {
        val token = authenticate() ?: return null
        val conn = connection(URL("https://portal-service.hzau.edu.cn/v2/personalData/getMyBooks"))
        try {
            conn.setRequestProperty("X-Device-Info", "PC")
            conn.setRequestProperty("X-Terminal-Info", "PC")
            conn.setRequestProperty("X-Id-Token", token)
            conn.setRequestProperty("Accept", "application/json")
            if (conn.responseCode == 401) return null
            require(conn.responseCode == 200)
            return conn.inputStream.bufferedReader().use { it.readText() }
        } finally {
            conn.disconnect()
        }
    }
}
