package com.ryzen.ryzengx.gfn

import okhttp3.MediaType.Companion.toMediaType
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.net.URI
import java.util.Locale
import java.util.TimeZone
import java.util.UUID

class IceServerCfg(val urls: List<String>, val username: String?, val credential: String?)

/** Estado de uma sessão no CloudMatch. */
class SessionInfo(
    val sessionId: String,
    val status: Int, // 1 preparando/fila, 2 pronta, 3 em jogo, 7 encerrada
    val queuePosition: Int?,
    val seatSetupStep: Int?,
    val controlBase: String,
    val signalingUrl: String?,
    val mediaIp: String?,
    val mediaPort: Int,
    val iceServers: List<IceServerCfg>,
    val gpuType: String?,
    val serverLocation: String?,
)

data class StreamPrefs(
    val width: Int = 1920,
    val height: Int = 1080,
    val fps: Int = 60,
    val maxKbps: Int = 30000,
    val codec: String = "H264",
    val language: String = "en_US",
    /** "auto" = melhor ping/fila; ou o id de uma zona (ex.: NP-AMS-04); "" = padrão da conta. */
    val region: String = "auto",
    /** Preenchido pelo motor depois de escolher a zona. */
    val zoneUrl: String? = null,
)

private const val UA_BROWSER =
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/150.0.0.0 Safari/537.36"

class GfnCloudMatch(private val auth: GfnAuth) {
    private val http = Http.client
    private val text = "text/plain".toMediaType()
    private val json = "application/json".toMediaType()

    /**
     * browser = true usa a identidade de navegador Chrome (como o OpenNOW faz no CREATE de sessões WebRTC
     * da NVIDIA); a identidade "nativa" pode ser recusada ou receber um assento RTSPS em vez de WebRTC.
     */
    private fun headers(rb: Request.Builder, token: String, browser: Boolean = false): Request.Builder {
        val ua = if (browser) UA_BROWSER else GfnConst.UA_BIFROST
        rb.header("User-Agent", ua)
            .header("Authorization", "GFNJWT $token")
            .header("nv-client-id", GfnConst.LCARS_CLIENT_ID)
            .header("nv-client-streamer", if (browser) "WEBRTC" else "NVIDIA-CLASSIC")
            .header("nv-client-type", if (browser) "BROWSER" else "NATIVE")
            .header("nv-client-version", GfnConst.CLIENT_VERSION)
            .header("nv-device-os", "WINDOWS")
            .header("nv-device-type", "DESKTOP")
            .header("nv-device-make", "UNKNOWN")
            .header("nv-device-model", "UNKNOWN")
            .header("x-device-id", auth.deviceId)
            .header("x-nv-client-identity", ua)
        if (browser) rb.header("nv-browser-type", "CHROME")
        return rb
    }

    private fun baseOf(a: AuthSession): String {
        val u = a.provider.streamingUrl
        return if (u.endsWith("/")) u else "$u/"
    }

    // ---------- criar ----------

    private fun body(appId: String, title: String, p: StreamPrefs, platform: String = "Windows", accountLinked: Boolean = false): JSONObject {
        val tzMs = TimeZone.getDefault().getOffset(System.currentTimeMillis()).toLong()
        val meta = JSONArray()
            .put(JSONObject().put("key", "wssignaling").put("value", "1"))
            .put(JSONObject().put("key", "SubSessionId").put("value", UUID.randomUUID().toString()))
            .put(JSONObject().put("key", "surroundAudioInfo").put("value", "2"))
            .put(JSONObject().put("key", "GSStreamerType").put("value", "WebRTC"))
        val features = JSONObject()
            .put("reflex", p.fps >= 120).put("bitDepth", 0).put("cloudGsync", false).put("enabledL4S", false)
            .put("supportedHidDevices", 0).put("profile", 0).put("fallbackToLogicalResolution", false)
            .put("chromaFormat", 0).put("prefilterMode", 0).put("prefilterSharpness", 0)
            .put("prefilterNoiseReduction", 0).put("hudStreamingMode", 0)
            .put("mouseMovementFlags", 0).put("trueHdr", false).put("hidDevices", JSONObject.NULL)
        val monitor = JSONObject()
            .put("monitorId", 0).put("positionX", 0).put("positionY", 0)
            .put("widthInPixels", p.width).put("heightInPixels", p.height).put("framesPerSecond", p.fps)
            .put("sdrHdrMode", 0).put("displayData", JSONObject.NULL).put("hdr10PlusGamingData", JSONObject.NULL)
            .put("dpi", 96)
        val req = JSONObject()
            .put("appId", appId.toLongOrNull() ?: 0L)
            .put("internalTitle", title)
            .put("availableSupportedControllers", JSONArray().put(2))
            .put("preferredController", 2)
            .put("networkTestSessionId", JSONObject.NULL)
            .put("parentSessionId", JSONObject.NULL)
            .put("clientIdentification", "GFN-PC")
            .put("deviceHashId", auth.deviceId)
            .put("clientVersion", "30.0")
            .put("sdkVersion", "1.0")           // modo WebRTC (compatibilidade do OpenNOW)
            .put("streamerVersion", 1)
            .put("clientPlatformName", platform)
            .put("clientRequestMonitorSettings", JSONArray().put(monitor))
            .put("useOps", true)
            .put("audioMode", 2)
            .put("metaData", meta)
            .put("sdrHdrMode", 0)
            .put("clientDisplayHdrCapabilities", JSONObject.NULL)
            .put("surroundAudioInfo", 0)
            .put("remoteControllersBitmap", 1)
            .put("clientTimezoneOffset", tzMs)
            .put("enhancedStreamMode", 1)
            .put("appLaunchMode", 1)
            .put("secureRTSPSupported", false)
            .put("partnerCustomData", JSONObject.NULL)
            .put("accountLinked", accountLinked)
            .put("enablePersistingInGameSettings", true)
            .put("userAge", 25)
            .put("requestedStreamingFeatures", features)
        return JSONObject().put("sessionRequestData", req)
    }

    fun create(appId: String, title: String, prefs: StreamPrefs, accountLinked: Boolean = false): SessionInfo {
        var a = auth.ensureFresh()
        val base = prefs.zoneUrl?.let { if (it.endsWith("/")) it else "$it/" } ?: baseOf(a)
        val browser = a.provider.code.equals("NVIDIA", ignoreCase = true)
        val url = "${base}v2/session?keyboardLayout=en-US&languageCode=${prefs.language}"
        var attempt = 0
        var refreshed = false
        while (true) {
            val payload = body(appId, title, prefs, if (browser) "browser" else "Windows", accountLinked).toString()
            val req = headers(Request.Builder().url(url), a.serviceToken, browser)
                .post(payload.toRequestBody(if (browser) json else text)).build()
            http.newCall(req).execute().use { r ->
                val raw = r.body?.string().orEmpty()
                val o = try { JSONObject(raw) } catch (_: Throwable) { JSONObject() }
                val code = o.optJSONObject("requestStatus")?.optInt("statusCode", -1) ?: -1
                val status = o.optJSONObject("requestStatus")
                val desc = status?.optString("statusDescription").orEmpty()
                // limite de sessões: a NVIDIA responde isso até com HTTP 403, então vem antes do teste de login
                val conflict = code == 11 || desc.uppercase().contains("SESSION_LIMIT")
                if (conflict && attempt == 0) {
                    attempt++
                    stopAllActive(a)
                    Thread.sleep(2000) // dá tempo de o servidor liberar a vaga
                    return@use
                }
                // sem direito de acesso (zona ou jogo): não adianta renovar o login
                if (desc.uppercase().contains("ENTITLEMENT")) throw GfnException("entitlement", friendly(desc, code))
                if ((r.code == 401 || r.code == 403) && !conflict) {
                    if (!refreshed) {
                        // uma tentativa com token renovado à força antes de desistir
                        refreshed = true
                        a = auth.ensureFresh(force = true)
                        return@use
                    }
                    val d = desc.ifEmpty { raw.replace(Regex("\\s+"), " ").take(120) }
                    throw GfnException(
                        "auth",
                        "A NVIDIA recusou o login (HTTP ${r.code})" + (if (d.isNotEmpty()) " [$d]" else "") + ". Entre de novo.",
                    )
                }
                if (!r.isSuccessful || code != 1) {
                    val d = o.optJSONObject("requestStatus")?.optString("statusDescription").orEmpty()
                    throw GfnException("session_error", friendly(d.ifEmpty { "HTTP ${r.code}" }, code))
                }
                return parse(o.getJSONObject("session"), base)
            }
        }
    }

    private fun friendly(desc: String, code: Int): String = when {
        desc.uppercase().contains("SESSION_LIMIT") || code == 11 -> "Você já tem uma sessão aberta em outro aparelho."
        desc.uppercase().contains("ENTITLEMENT") ->
            "Sua conta não tem acesso a este jogo. Entre em play.geforcenow.com com a mesma conta, aceite os termos, ative o plano e conecte a Epic ou a Steam. Depois tente de novo. ($desc)"
        desc.uppercase().contains("INSUFFICIENT_PLAYABILITY") -> "Este jogo não está disponível para a sua conta."
        else -> "O servidor recusou a sessão: $desc"
    }

    // ---------- consultar / encerrar ----------

    fun poll(sessionId: String, controlBase: String): SessionInfo {
        val a = auth.ensureFresh()
        val req = headers(Request.Builder().url("${controlBase}v2/session/$sessionId"), a.serviceToken).get().build()
        http.newCall(req).execute().use { r ->
            val raw = r.body?.string().orEmpty()
            if (r.code == 401 || r.code == 403) throw GfnException("auth", "Login da NVIDIA recusado (HTTP ${r.code}).")
            if (r.code == 404) throw GfnException("gone", "A sessão foi encerrada no servidor.")
            if (!r.isSuccessful) throw GfnException("poll", "Falha ao consultar a sessão (HTTP ${r.code})")
            val o = JSONObject(raw)
            val code = o.optJSONObject("requestStatus")?.optInt("statusCode", -1) ?: -1
            if (code != 1) throw GfnException("poll", o.optJSONObject("requestStatus")?.optString("statusDescription") ?: "Resposta inválida")
            return parse(o.getJSONObject("session"), controlBase)
        }
    }

    fun stop(sessionId: String, controlBase: String) {
        val a = auth.ensureFresh()
        val req = headers(Request.Builder().url("${controlBase}v2/session/$sessionId"), a.serviceToken).delete().build()
        try { http.newCall(req).execute().close() } catch (_: Throwable) {}
    }

    /** Encerra sessões abertas deste login (evita o erro de limite de sessões). */
    fun stopAllActive(a: AuthSession = auth.ensureFresh()) {
        val base = baseOf(a)
        try {
            val req = headers(Request.Builder().url("${base}v2/session"), a.serviceToken).get().build()
            http.newCall(req).execute().use { r ->
                if (!r.isSuccessful) return
                val arr = JSONObject(r.body?.string().orEmpty()).optJSONArray("sessions") ?: return
                for (i in 0 until arr.length()) {
                    val s = arr.getJSONObject(i)
                    val id = s.optString("sessionId")
                    val st = s.optInt("status")
                    if (id.isEmpty() || st !in 1..6) continue
                    val ctl = s.optJSONObject("sessionControlInfo")?.optString("ip").orEmpty()
                    stop(id, if (ctl.isNotEmpty()) "https://$ctl/" else base)
                }
            }
        } catch (_: Throwable) {}
    }

    // ---------- interpretação da resposta ----------

    private fun parse(s: JSONObject, fallbackBase: String): SessionInfo {
        val id = s.getString("sessionId")
        val status = s.optInt("status")
        val conns = s.optJSONArray("connectionInfo") ?: JSONArray()
        val ctlIp = s.optJSONObject("sessionControlInfo")?.optString("ip").orEmpty()
        val controlBase = if (ctlIp.isNotEmpty() && !ctlIp.contains('/')) "https://$ctlIp/" else fallbackBase
        var queue: Int? = null
        for (src in listOf(
            s.optJSONObject("seatSetupInfo")?.opt("queuePosition"), s.opt("queuePosition"),
            s.optJSONObject("sessionProgress")?.opt("queuePosition"), s.optJSONObject("progressInfo")?.opt("queuePosition"),
        )) {
            val v = (src as? Number)?.toInt()
            if (v != null && v > 0) { queue = v; break }
        }
        val list = (0 until conns.length()).map { conns.getJSONObject(it) }
        val sig = pickSignaling(list)
        val media = pickMedia(list)
        return SessionInfo(
            id, status, queue, s.optJSONObject("seatSetupInfo")?.optInt("seatSetupStep"),
            controlBase, sig, media?.first, media?.second ?: 0, iceServers(s),
            s.optString("gpuType").ifEmpty { null }, s.optString("serverLocation").ifEmpty { null },
        )
    }

    private fun isRtsp(res: String) = res.startsWith("rtsp://") || res.startsWith("rtsps://")

    private fun signalingFor(c: JSONObject): String? {
        val usage = c.optInt("usage")
        if (usage != 14 && usage != 16) return null
        val res = c.optString("resourcePath").ifEmpty { "/nvst/" }
        val native = usage == 16 || c.optInt("appLevelProtocol") in listOf(1, 6)
        val absolute = res.startsWith("wss://") || res.startsWith("https://") || isRtsp(res)
        val ip = c.optString("ip")
        return try {
            if (absolute) {
                val u = URI(if (isRtsp(res)) "wss://" + res.substringAfter("://") else res)
                val host = u.host ?: return null
                if (isRtsp(res)) "wss://$host/nvst/"
                else "wss://$host${if (u.port > 0) ":${u.port}" else ""}${u.rawPath.ifEmpty { "/nvst/" }}"
            } else {
                if (!res.startsWith("/") || ip.isEmpty() || ip == "0.0.0.0") return null
                val host = if (ip.contains(':') && !ip.startsWith("[")) "[$ip]" else ip
                val port = c.optInt("port", 0)
                "wss://$host${if (!native && port in 1..65535) ":$port" else ""}$res"
            }
        } catch (_: Throwable) { null }
    }

    private fun pickSignaling(l: List<JSONObject>): String? {
        val first = l.filter {
            val res = it.optString("resourcePath")
            res.startsWith("wss://") || res.startsWith("https://") ||
                (it.optInt("usage") == 14 && it.optInt("appLevelProtocol") !in listOf(1, 6) && !isRtsp(res))
        }
        for (c in first + l.filter { it.optInt("usage") == 14 } + l.filter { it.optInt("usage") == 16 }) {
            signalingFor(c)?.let { return it }
        }
        return null
    }

    private fun mediaOf(c: JSONObject): Pair<String, Int>? {
        var ip = c.optString("ip")
        val res = c.optString("resourcePath")
        if (ip.isEmpty() && res.contains("://")) ip = try { URI(res).host ?: "" } catch (_: Throwable) { "" }
        var port = c.optInt("port", 0)
        if (port == 0 && res.contains("://")) port = try { URI(res).port } catch (_: Throwable) { 0 }
        return if (ip.isNotEmpty() && port in 1..65535) ip to port else null
    }

    private fun pickMedia(l: List<JSONObject>): Pair<String, Int>? {
        for (u in listOf(2, 17)) l.filter { it.optInt("usage") == u }.firstNotNullOfOrNull { mediaOf(it) }?.let { return it }
        return l.filter {
            val res = it.optString("resourcePath")
            it.optInt("usage") == 14 && it.optInt("appLevelProtocol") !in listOf(1, 6) && !isRtsp(res)
        }.mapNotNull { mediaOf(it) }.maxByOrNull { it.second }
    }

    private fun iceServers(s: JSONObject): List<IceServerCfg> {
        val arr = s.optJSONObject("iceServerConfiguration")?.optJSONArray("iceServers")
        val out = ArrayList<IceServerCfg>()
        if (arr != null) for (i in 0 until arr.length()) {
            val e = arr.getJSONObject(i)
            val urls = ArrayList<String>()
            when (val u = e.opt("urls")) {
                is JSONArray -> for (j in 0 until u.length()) urls.add(u.getString(j))
                is String -> urls.add(u)
            }
            if (urls.isNotEmpty()) out.add(IceServerCfg(urls, e.optString("username").ifEmpty { null }, e.optString("credential").ifEmpty { null }))
        }
        if (out.isEmpty()) {
            out.add(IceServerCfg(listOf("stun:stun.l.google.com:19302"), null, null))
            out.add(IceServerCfg(listOf("stun:stun1.l.google.com:19302"), null, null))
        }
        return out
    }
}
