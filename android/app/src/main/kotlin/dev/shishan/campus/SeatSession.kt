package dev.shishan.campus

import android.webkit.CookieManager
import java.net.URL

/** Only read-only SSO redirects use the shared portal session. */
internal object SeatSession {
    private const val host = "libseat.hzau.edu.cn"
    private val allowed = setOf(host,"cas.hzau.edu.cn","cas-paas.hzau.edu.cn","authx-service.hzau.edu.cn")

    fun connect(): String? {
        val jar = CookieManager.getInstance()
        val home = "https://$host/self"
        var url = URL(home)
        var attempted = false
        repeat(12) {
            require(url.host in allowed && url.userInfo == null && url.port in listOf(-1,443))
            if (url.protocol == "http" && url.host == host) url = URL("https://$host" + url.file)
            require(url.protocol == "https")
            if (url.host == host && url.path == "/login") {
                if (attempted) return null
                attempted = true
                url = URL("https://cas.hzau.edu.cn/cas/login?service=http://$host/cas")
            }
            val address = url.toString()
            val conn = url.openConnection() as java.net.HttpURLConnection
            try {
                conn.instanceFollowRedirects = false
                conn.useCaches = false
                conn.connectTimeout = 5000
                conn.readTimeout = 8000
                jar.getCookie(address)?.let { conn.setRequestProperty("Cookie",it) }
                val status = conn.responseCode
                conn.headerFields.entries.filter { it.key.equals("Set-Cookie",true) }
                    .flatMap { it.value }.forEach { jar.setCookie(address,it) }
                if (status == 200) {
                    if (url.host != host) return null
                    if (url.path == "/self") return jar.getCookie(home)
                    url = URL(home)
                } else {
                    require(status in listOf(301,302,303,307,308))
                    url = URL(url,requireNotNull(conn.getHeaderField("Location")))
                }
            } finally {
                conn.disconnect()
            }
        }
        return null
    }
}
