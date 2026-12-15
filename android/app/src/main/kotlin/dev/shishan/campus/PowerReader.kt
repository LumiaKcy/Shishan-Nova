package dev.shishan.campus

import android.net.Uri
import android.webkit.CookieManager
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

/** Follow the school's mobile SSO flow with the existing portal session.
 * Never forward a service bearer to a redirect, or accept a caller-supplied user ID.
 */
internal object PowerReader {
    private const val host = "sdgl.hzau.edu.cn"
    private const val api = "https://$host/api"
    private const val callback = "$api/sso/mobile/callback"
    private val hosts = setOf(host, "cas.hzau.edu.cn", "cas-paas.hzau.edu.cn", "authx-service.hzau.edu.cn")

    private fun connect(url: URL) = (url.openConnection() as HttpURLConnection).apply {
        instanceFollowRedirects = false
        useCaches = false
        connectTimeout = 5000
        readTimeout = 8000
    }

    private fun authenticate(): String? {
        val cookies = CookieManager.getInstance()
        var url = URL("$api/sso/mobile/login?service=$callback&targetUrl=$callback")
        repeat(10) {
            require(url.protocol == "https" && url.host in hosts && url.userInfo == null &&
                (url.port == -1 || url.port == 443))
            if (url.host == host && url.path.startsWith("/mobile")) {
                return Uri.parse(url.toString()).getQueryParameter("token")?.takeIf { it.isNotBlank() }
            }
            val conn = connect(url)
            try {
                val address = url.toString()
                cookies.getCookie(address)?.let { conn.setRequestProperty("Cookie", it) }
                val status = conn.responseCode
                conn.headerFields.entries.filter { it.key.equals("Set-Cookie", true) }
                    .flatMap { it.value }.forEach { cookies.setCookie(address, it) }
                if (status == 200 && url.host != host) return null
                require(status in listOf(301,302,303,307,308))
                url = URL(url, requireNotNull(conn.getHeaderField("Location")))
            } finally {
                conn.disconnect()
            }
        }
        return null
    }

    private fun get(path: String, token: String): JSONObject? {
        val conn = connect(URL(api + path))
        try {
            conn.setRequestProperty("Authorization", "Bearer $token")
            conn.setRequestProperty("Accept", "application/json")
            if (conn.responseCode == 401) return null
            require(conn.responseCode == 200)
            val raw = conn.inputStream.bufferedReader().use { it.readText() }
            val body = JSONObject(raw)
            if (body.optInt("code") == 401) return null
            require(body.getInt("code") == 200)
            return body
        } finally {
            conn.disconnect()
        }
    }

    fun read(): Map<String,String> {
        val login = mapOf("status" to "login")
        val token = authenticate() ?: return login
        val info = get("/getInfo", token) ?: return login
        val user = info.getJSONObject("user")
        val id = user.getString("userId")
        require(id.matches(Regex("[0-9]+")))
        val response = get("/base/roomUser/selectRoomListByUserId?userId=$id", token) ?: return login
        val rooms = response.getJSONArray("data")
        if (rooms.length() == 0) return mapOf("status" to "empty")
        // Match the default selection in the official mobile client.
        val room = rooms.getJSONObject(0)
        val result = mutableMapOf("status" to "ok", "username" to user.optString("userName"))
        for (key in listOf("buildingName","floorNum","roomNo","balance")) {
            require(!room.isNull(key))
            result[key] = room.getString(key).trim()
        }
        return result
    }
}
