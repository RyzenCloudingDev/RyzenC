package com.ryzen.ryzengx.gfn

import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONObject
import java.net.URI
import java.security.cert.X509Certificate
import java.util.Timer
import java.util.TimerTask
import java.util.concurrent.TimeUnit
import javax.net.ssl.HostnameVerifier
import javax.net.ssl.HttpsURLConnection
import javax.net.ssl.SSLSession

/** Sinalização WSS do GeForce NOW (/nvst/sign_in). Portada de signaling.rs do OpenNOW. */
class GfnSignaling(
    private val signalingUrl: String,
    private val sessionId: String,
    private val width: Int,
    private val height: Int,
    private val cb: Callback,
) {
    interface Callback {
        fun onOffer(sdp: String)
        fun onCandidate(candidate: String, sdpMid: String?, sdpMLineIndex: Int)
        fun onClosed(reason: String)
    }

    private val peerName = "peer-" + (1..12).joinToString("") { "%02x".format((Math.random() * 256).toInt()) }
    private var peerId = 0L
    private var remoteId = 1L
    private var ack = 0L
    private var ws: WebSocket? = null
    private var timer: Timer? = null
    @Volatile private var closed = false

    private fun url(): String {
        val u = URI(signalingUrl)
        var path = u.rawPath.trimEnd('/')
        if (!path.endsWith("/sign_in")) path += "/sign_in"
        val auth = u.rawAuthority
        return "wss://$auth$path?peer_id=$peerName&version=3.0&peer_role=1&pairing_id=$sessionId"
    }

    /** Aceita IP literal só quando o certificado é *.nvidiagrid.net (o servidor devolve o IP direto). */
    private val verifier = HostnameVerifier { host, session: SSLSession ->
        if (HttpsURLConnection.getDefaultHostnameVerifier().verify(host, session)) true
        else {
            val literal = host.contains(':') || host.matches(Regex("\\d{1,3}(\\.\\d{1,3}){3}"))
            val ok = try {
                (session.peerCertificates.firstOrNull() as? X509Certificate)?.subjectAlternativeNames
                    ?.any { (it[0] as? Int) == 2 && (it[1] as? String)?.endsWith("nvidiagrid.net") == true } == true
            } catch (_: Throwable) { false }
            literal && ok
        }
    }

    fun connect() {
        val client: OkHttpClient = Http.client.newBuilder()
            .readTimeout(0, TimeUnit.MILLISECONDS).hostnameVerifier(verifier).build()
        val req = Request.Builder().url(url().replaceFirst("wss://", "https://"))
            .header("Origin", GfnConst.ORIGIN).header("User-Agent", GfnConst.UA_WS)
            .header("Sec-WebSocket-Protocol", "x-nv-sessionid.$sessionId").build()
        ws = client.newWebSocket(req, object : WebSocketListener() {
            override fun onOpen(webSocket: WebSocket, response: Response) {
                send(peerInfo())
                timer = Timer(true).also {
                    it.schedule(object : TimerTask() { override fun run() { send(JSONObject().put("hb", 1)) } }, 5000, 5000)
                }
            }
            override fun onMessage(webSocket: WebSocket, text: String) { handle(text) }
            override fun onClosing(webSocket: WebSocket, code: Int, reason: String) { finish("close_code=$code") }
            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
                finish("falha na sinalização (${response?.code ?: t.javaClass.simpleName})")
            }
        })
    }

    private fun finish(reason: String) {
        if (closed) return
        closed = true
        timer?.cancel()
        cb.onClosed(reason)
    }

    fun close() {
        closed = true
        timer?.cancel()
        try { ws?.close(1000, "bye") } catch (_: Throwable) {}
    }

    @Synchronized private fun send(o: JSONObject) { ws?.send(o.toString()) }

    private fun peerInfo(): JSONObject {
        ack++
        return JSONObject().put("ackid", ack).put(
            "peer_info",
            JSONObject().put("browser", "Chrome").put("browserVersion", "131.0.0.0").put("connected", true)
                .put("id", peerId).put("name", peerName).put("peer_role", 1)
                .put("resolution", "${width}x$height").put("version", 3).put("signalingVersion", "3.0"),
        )
    }

    private fun peerMessage(payload: JSONObject): JSONObject {
        ack++
        return JSONObject().put("ackid", ack).put(
            "peer_msg", JSONObject().put("from", peerId).put("to", remoteId).put("msg", payload.toString()),
        )
    }

    fun sendAnswer(sdp: String, nvstSdp: String) {
        send(peerMessage(JSONObject().put("type", "answer").put("sdp", sdp).put("nvstSdp", nvstSdp)))
    }

    fun sendCandidate(candidate: String, sdpMid: String?, sdpMLineIndex: Int) {
        send(peerMessage(JSONObject().put("candidate", candidate).put("sdpMid", sdpMid ?: JSONObject.NULL).put("sdpMLineIndex", sdpMLineIndex)))
    }

    private fun handle(text: String) {
        val p = try { JSONObject(text) } catch (_: Throwable) { return }
        val info = p.optJSONObject("peer_info")
        if (info != null && info.optString("name") == peerName && info.has("id")) peerId = info.optLong("id")
        if (p.has("ackid") && (info == null || info.optLong("id", -1) != peerId)) send(JSONObject().put("ack", p.optLong("ackid")))
        if (p.optLong("hb", 0) != 0L) { send(JSONObject().put("hb", 1)); return }
        if (p.optString("error") == "peerRemoved") { finish("peer-removed"); return }
        if (p.has("error") && !p.isNull("error")) { finish("o servidor recusou a sinalização"); return }
        val pm = p.optJSONObject("peer_msg") ?: return
        val msg = pm.optString("msg")
        if (pm.has("from")) remoteId = pm.optLong("from")
        if (msg.trim() == "BYE") { finish("bye"); return }
        val payload = try { JSONObject(msg) } catch (_: Throwable) { return }
        if (payload.optString("type") == "offer") {
            val sdp = payload.optString("sdp")
            if (sdp.isNotEmpty() && sdp.length <= 512 * 1024) cb.onOffer(sdp)
        } else if (payload.has("candidate") && payload.opt("candidate") is String) {
            val mid = if (payload.isNull("sdpMid")) null else payload.optString("sdpMid")
            val idx = if (payload.has("sdpMLineIndex") && !payload.isNull("sdpMLineIndex")) payload.optInt("sdpMLineIndex") else 0
            cb.onCandidate(payload.getString("candidate"), mid, idx)
        }
    }
}
