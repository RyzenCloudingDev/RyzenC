package com.ryzen.ryzengx.gfn

import android.content.Context
import android.media.AudioAttributes
import okhttp3.Request
import org.json.JSONArray
import org.json.JSONObject
import org.webrtc.AudioTrack
import org.webrtc.DataChannel
import org.webrtc.DefaultVideoDecoderFactory
import org.webrtc.DefaultVideoEncoderFactory
import org.webrtc.EglBase
import org.webrtc.IceCandidate
import org.webrtc.MediaConstraints
import org.webrtc.MediaStream
import org.webrtc.PeerConnection
import org.webrtc.PeerConnectionFactory
import org.webrtc.RTCStatsReport
import org.webrtc.RtpReceiver
import org.webrtc.RtpTransceiver
import org.webrtc.SdpObserver
import org.webrtc.SessionDescription
import org.webrtc.VideoSink
import org.webrtc.VideoTrack
import org.webrtc.audio.JavaAudioDeviceModule
import java.nio.ByteBuffer
import java.util.concurrent.Executors

/** Motor de streaming GeForce NOW: login, sessão no CloudMatch, WebRTC e entrada. */
class GfnEngine(private val app: Context, private val emit: (String, JSONObject) -> Unit) {
    val auth = GfnAuth(app)
    private val cm = GfnCloudMatch(auth)
    private val accounts = GfnAccounts(auth)
    private val regions = GfnRegions(auth)
    val egl: EglBase by lazy { EglBase.create() }
    private val exec = Executors.newSingleThreadExecutor()
    private val input = GfnInput()

    private var factory: PeerConnectionFactory? = null
    private var pc: PeerConnection? = null
    private var signaling: GfnSignaling? = null
    private var reliable: DataChannel? = null
    private var partial: DataChannel? = null
    private var statsCh: DataChannel? = null
    @Volatile private var videoTrack: VideoTrack? = null
    @Volatile private var sink: VideoSink? = null
    @Volatile private var gen = 0
    @Volatile private var info: SessionInfo? = null
    private var prefs = StreamPrefs()
    private val pendingCands = ArrayList<IceCandidate>()
    private var remoteSet = false
    private var offerSdp = ""
    private var statsTimer: java.util.Timer? = null
    private var lastBytes = 0L
    private var lastBytesAt = 0L

    // ---------- vídeo ----------
    fun attachSink(s: VideoSink?) {
        videoTrack?.let { t -> sink?.let { old -> try { t.removeSink(old) } catch (_: Throwable) {} } }
        sink = s
        if (s != null) videoTrack?.addSink(s)
    }

    private fun ev(name: String, o: JSONObject = JSONObject()) = emit(name, o)
    private fun stage(s: String) = ev("stage", JSONObject().put("stage", s))
    private fun fail(g: Int, msg: String) {
        if (g != gen) return
        ev("error", JSONObject().put("message", msg))
        teardown(stopRemote = true)
    }

    // ---------- iniciar / parar ----------
    fun start(appId: String, title: String, p: StreamPrefs) {
        val g = ++gen
        teardown(stopRemote = true)
        prefs = p
        exec.execute { run(g, appId, title, p) }
    }

    fun stop() {
        gen++
        teardown(stopRemote = true)
    }

    private fun run(g: Int, appId: String, title: String, p: StreamPrefs) {
        try {
            stage("auth"); auth.ensureFresh()
            stage("session")
            // conta de loja conectada (Epic/Steam): avisa a sessão para abrir o jogo já logado nela
            val linked = try { accounts.hasLinkedAccount() } catch (_: Throwable) { false }
            // zonas na ordem de preferência; se uma recusar a sessão, tenta a próxima melhor
            val cands = candidates(g, p)
            if (g != gen) return
            var created: SessionInfo? = null
            for ((i, c) in cands.withIndex()) {
                c.zone?.let { z ->
                    ev("region", JSONObject().put("name", z.id).put("ping", z.pingMs).put("queue", z.queue ?: -1).put("auto", p.region == "auto"))
                }
                try {
                    created = cm.create(appId, title, c.prefs, linked)
                    break
                } catch (e: GfnException) {
                    val recusou = e.code in listOf("session_error", "entitlement", "auth")
                    if (!recusou || i == cands.lastIndex) throw e
                }
            }
            var s: SessionInfo = created ?: throw GfnException("regions", "Nenhuma região aceitou a sessão")
            info = s
            val t0 = System.currentTimeMillis()
            var readySince = 0L
            while (g == gen) {
                if (s.status == 7) throw GfnException("ended", "A sessão foi encerrada pelo servidor.")
                if ((s.status == 2 || s.status == 3) && s.signalingUrl != null) break
                if (s.status == 2 || s.status == 3) {
                    if (readySince == 0L) readySince = System.currentTimeMillis()
                    if (System.currentTimeMillis() - readySince > 20_000)
                        throw GfnException("nowebrtc", "O servidor não ofereceu conexão WebRTC para esta sessão.")
                }
                if (s.queuePosition != null) {
                    stage("queue")
                    ev("queue", JSONObject().put("position", s.queuePosition))
                } else ev("queue", JSONObject().put("position", 0))
                if (System.currentTimeMillis() - t0 > 25 * 60_000) throw GfnException("timeout", "O servidor demorou demais para liberar a sessão.")
                Thread.sleep(1500)
                if (g != gen) return
                s = cm.poll(s.sessionId, s.controlBase)
                info = s
            }
            if (g != gen) return
            connect(g, s)
        } catch (e: GfnException) {
            fail(g, e.message ?: "Erro")
        } catch (e: Throwable) {
            fail(g, "Falha: ${e.message ?: e.javaClass.simpleName}")
        }
    }

    // ---------- região ----------
    private class Cand(val prefs: StreamPrefs, val zone: Zone?)

    /**
     * Zonas a tentar, na ordem: automática = todas as que responderam, da melhor (ping + fila) para a pior;
     * fixa = só a escolhida. Só se a lista de zonas nem puder ser obtida o app usa o servidor padrão da conta.
     */
    private fun candidates(g: Int, p: StreamPrefs): List<Cand> {
        if (p.region.isEmpty()) return listOf(Cand(p, null))
        stage("region")
        val zs = try { regions.zones() } catch (_: Throwable) { return listOf(Cand(p, null)) }
        if (p.region != "auto") {
            val z = zs.firstOrNull { it.id == p.region }
                ?: throw GfnException("regions", "A região ${p.region} não está disponível para a sua conta. Escolha outra em Config.")
            return listOf(Cand(p.copy(zoneUrl = z.url), z))
        }
        regions.measure(zs)
        val order = regions.ranked(zs)
        if (order.isEmpty()) throw GfnException("regions", "Nenhuma região respondeu ao teste de ping. Verifique a sua internet.")
        return order.map { Cand(p.copy(zoneUrl = it.url), it) }
    }

    /** Lista as zonas com ping e fila (tela de configurações). */
    fun listRegions(): String {
        val zs = regions.zones()
        regions.measure(zs)
        val arr = JSONArray()
        zs.sortedBy { if (it.pingMs < 0) Int.MAX_VALUE else it.pingMs }.forEach {
            arr.put(JSONObject().put("id", it.id).put("ping", it.pingMs).put("queue", it.queue ?: -1))
        }
        return JSONObject().put("zones", arr).put("best", regions.pick(zs)?.id ?: "").toString()
    }

    // ---------- WebRTC ----------
    private fun factory(): PeerConnectionFactory {
        factory?.let { return it }
        PeerConnectionFactory.initialize(PeerConnectionFactory.InitializationOptions.builder(app).createInitializationOptions())
        val adm = JavaAudioDeviceModule.builder(app)
            .setUseStereoOutput(true)
            .setAudioAttributes(
                AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MOVIE).build(),
            ).createAudioDeviceModule()
        val f = PeerConnectionFactory.builder()
            .setVideoDecoderFactory(DefaultVideoDecoderFactory(egl.eglBaseContext))
            .setVideoEncoderFactory(DefaultVideoEncoderFactory(egl.eglBaseContext, true, true))
            .setAudioDeviceModule(adm)
            .createPeerConnectionFactory()
        factory = f
        return f
    }

    private fun connect(g: Int, s: SessionInfo) {
        stage("signaling")
        val sig = GfnSignaling(s.signalingUrl!!, s.sessionId, prefs.width, prefs.height, object : GfnSignaling.Callback {
            override fun onOffer(sdp: String) { if (g == gen) exec.execute { onOffer(g, sdp) } }
            override fun onCandidate(candidate: String, sdpMid: String?, sdpMLineIndex: Int) {
                if (g == gen) exec.execute { onRemoteCandidate(g, candidate, sdpMid, sdpMLineIndex) }
            }
            override fun onClosed(reason: String) {
                if (g != gen) return
                ev("state", JSONObject().put("state", "closed").put("message", reason))
                teardown(stopRemote = true)
            }
        })
        signaling = sig
        sig.connect()
        // se a oferta não chegar em 30 s, desiste
        val myGen = g
        Thread {
            Thread.sleep(30_000)
            if (myGen == gen && pc == null && signaling === sig) fail(myGen, "O servidor não respondeu à sinalização (sem oferta WebRTC).")
        }.start()
    }

    private fun onOffer(g: Int, rawOffer: String) {
        if (g != gen || pc != null) return
        try {
            stage("webrtc")
            val s = info ?: return
            offerSdp = rawOffer
            val ip = s.mediaIp?.let { SdpUtil.resolveHost(it) }
            var sdp = SdpUtil.normalizeOffer(rawOffer, ip, s.mediaPort)
            sdp = SdpUtil.preferVideoCodec(sdp, prefs.codec)
            val ice = s.iceServers.map {
                val b = PeerConnection.IceServer.builder(it.urls)
                if (it.username != null) b.setUsername(it.username)
                if (it.credential != null) b.setPassword(it.credential)
                b.createIceServer()
            }
            val cfg = PeerConnection.RTCConfiguration(ice).apply {
                sdpSemantics = PeerConnection.SdpSemantics.UNIFIED_PLAN
                bundlePolicy = PeerConnection.BundlePolicy.MAXBUNDLE
                rtcpMuxPolicy = PeerConnection.RtcpMuxPolicy.REQUIRE
                continualGatheringPolicy = PeerConnection.ContinualGatheringPolicy.GATHER_CONTINUALLY
            }
            val conn = factory().createPeerConnection(cfg, observer(g, ip, s.mediaPort)) ?: throw GfnException("pc", "Não foi possível criar a conexão WebRTC")
            pc = conn
            // mesma ordem do cliente oficial: stats, entrada confiável, entrada parcialmente confiável
            statsCh = conn.createDataChannel("stats_channel", DataChannel.Init().apply { ordered = false; maxRetransmits = 0 })
            reliable = conn.createDataChannel("input_channel_v1", DataChannel.Init().apply { ordered = true })
            partial = conn.createDataChannel("input_channel_partially_reliable", DataChannel.Init().apply {
                ordered = false; maxRetransmitTimeMs = SdpUtil.partialThreshold(rawOffer)
            })
            reliable!!.registerObserver(object : DataChannel.Observer {
                override fun onBufferedAmountChange(p0: Long) {}
                override fun onStateChange() { checkInputReady(g) }
                override fun onMessage(b: DataChannel.Buffer) {
                    val bytes = ByteArray(b.data.remaining()); b.data.get(bytes)
                    if (input.handshake(bytes) != null) checkInputReady(g)
                }
            })
            partial!!.registerObserver(object : DataChannel.Observer {
                override fun onBufferedAmountChange(p0: Long) {}
                override fun onStateChange() { checkInputReady(g) }
                override fun onMessage(b: DataChannel.Buffer) {}
            })
            conn.setRemoteDescription(object : Obs() {
                override fun onSetSuccess() {
                    remoteSet = true
                    synchronized(pendingCands) { pendingCands.forEach { conn.addIceCandidate(it) }; pendingCands.clear() }
                    conn.createAnswer(object : Obs() {
                        override fun onCreateSuccess(d: SessionDescription) {
                            conn.setLocalDescription(object : Obs() {
                                override fun onSetSuccess() {
                                    try {
                                        val nvst = SdpUtil.nvstAnswer(offerSdp, d.description, prefs.width, prefs.height, prefs.fps, prefs.maxKbps)
                                        signaling?.sendAnswer(d.description, nvst)
                                        stage("ice")
                                    } catch (e: Throwable) { fail(g, e.message ?: "Erro no SDP") }
                                }
                                override fun onSetFailure(e: String) { fail(g, "setLocalDescription: $e") }
                            }, d)
                        }
                        override fun onCreateFailure(e: String) { fail(g, "createAnswer: $e") }
                    }, MediaConstraints())
                }
                override fun onSetFailure(e: String) { fail(g, "setRemoteDescription: $e") }
            }, SessionDescription(SessionDescription.Type.OFFER, sdp))
        } catch (e: Throwable) {
            fail(g, e.message ?: "Erro na negociação")
        }
    }

    private fun onRemoteCandidate(g: Int, cand: String, mid: String?, idx: Int) {
        if (g != gen) return
        val s = info
        val fixed = SdpUtil.fixCandidate(cand, s?.mediaIp?.let { try { SdpUtil.resolveHost(it) } catch (_: Throwable) { null } }, s?.mediaPort ?: 0) ?: return
        val c = IceCandidate(mid ?: "0", idx, fixed)
        val conn = pc
        if (conn == null || !remoteSet) synchronized(pendingCands) { pendingCands.add(c); return }
        conn.addIceCandidate(c)
    }

    private fun observer(g: Int, mediaIp: String?, mediaPort: Int) = object : PeerConnection.Observer {
        override fun onSignalingChange(p0: PeerConnection.SignalingState?) {}
        override fun onIceConnectionChange(st: PeerConnection.IceConnectionState?) {
            if (g != gen) return
            when (st) {
                PeerConnection.IceConnectionState.CONNECTED, PeerConnection.IceConnectionState.COMPLETED -> {
                    stage("connected")
                    ev("state", JSONObject().put("state", "connected"))
                    startStats(g)
                }
                PeerConnection.IceConnectionState.FAILED -> fail(g, "Falha de rede ao conectar ao servidor (ICE).")
                PeerConnection.IceConnectionState.DISCONNECTED -> ev("state", JSONObject().put("state", "unstable"))
                else -> {}
            }
        }
        override fun onIceConnectionReceivingChange(p0: Boolean) {}
        override fun onIceGatheringChange(p0: PeerConnection.IceGatheringState?) {}
        override fun onIceCandidate(c: IceCandidate) {
            if (g == gen) signaling?.sendCandidate(c.sdp, c.sdpMid, c.sdpMLineIndex)
        }
        override fun onIceCandidatesRemoved(p0: Array<out IceCandidate>?) {}
        override fun onAddStream(p0: MediaStream?) {}
        override fun onRemoveStream(p0: MediaStream?) {}
        override fun onDataChannel(p0: DataChannel?) {}
        override fun onRenegotiationNeeded() {}
        override fun onAddTrack(r: RtpReceiver?, p1: Array<out MediaStream>?) {}
        override fun onTrack(t: RtpTransceiver?) {
            val tr = t?.receiver?.track() ?: return
            if (tr is VideoTrack) {
                videoTrack = tr
                tr.setEnabled(true)
                sink?.let { tr.addSink(it) }
            } else if (tr is AudioTrack) tr.setEnabled(true)
        }
    }

    private open class Obs : SdpObserver {
        override fun onCreateSuccess(d: SessionDescription) {}
        override fun onSetSuccess() {}
        override fun onCreateFailure(e: String) {}
        override fun onSetFailure(e: String) {}
    }

    private fun checkInputReady(g: Int) {
        if (g != gen) return
        val ok = reliable?.state() == DataChannel.State.OPEN && partial?.state() == DataChannel.State.OPEN && input.ready
        if (ok) ev("input", JSONObject().put("ready", true))
    }

    // ---------- estatísticas ----------
    private fun startStats(g: Int) {
        statsTimer?.cancel()
        statsTimer = java.util.Timer(true).also { t ->
            t.schedule(object : java.util.TimerTask() {
                override fun run() {
                    if (g != gen) { cancel(); return }
                    pc?.getStats { r -> if (g == gen) parseStats(r) }
                }
            }, 1000, 2000)
        }
    }

    private fun parseStats(r: RTCStatsReport) {
        val o = JSONObject()
        var bytes = -1L
        for (st in r.statsMap.values) {
            val m = st.members
            when (st.type) {
                "inbound-rtp" -> if (m["kind"] == "video") {
                    (m["frameWidth"] as? Number)?.let { o.put("w", it.toInt()) }
                    (m["frameHeight"] as? Number)?.let { o.put("h", it.toInt()) }
                    (m["framesPerSecond"] as? Number)?.let { o.put("fps", it.toInt()) }
                    (m["packetsLost"] as? Number)?.let { o.put("lost", it.toInt()) }
                    (m["jitter"] as? Number)?.let { o.put("jitterMs", (it.toDouble() * 1000).toInt()) }
                    bytes = (m["bytesReceived"] as? Number)?.toLong() ?: -1L
                }
                "candidate-pair" -> if (m["state"] == "succeeded" && m["nominated"] == true) {
                    (m["currentRoundTripTime"] as? Number)?.let { o.put("rttMs", (it.toDouble() * 1000).toInt()) }
                }
            }
        }
        val now = System.currentTimeMillis()
        if (bytes >= 0 && lastBytesAt > 0 && now > lastBytesAt) {
            o.put("kbps", ((bytes - lastBytes) * 8 / (now - lastBytesAt)).toInt())
        }
        if (bytes >= 0) { lastBytes = bytes; lastBytesAt = now }
        ev("stats", o)
    }

    // ---------- entrada ----------
    private fun sendReliable(b: ByteArray) {
        val ch = reliable ?: return
        if (ch.state() != DataChannel.State.OPEN) return
        ch.send(DataChannel.Buffer(ByteBuffer.wrap(b), true))
    }

    private fun sendPartial(b: ByteArray) {
        val ch = partial
        if (ch == null || ch.state() != DataChannel.State.OPEN) { sendReliable(b); return }
        ch.send(DataChannel.Buffer(ByteBuffer.wrap(b), true))
    }

    val inputReady: Boolean get() = input.ready && reliable?.state() == DataChannel.State.OPEN
    fun key(vk: Int, mods: Int, down: Boolean) { if (inputReady) sendReliable(input.key(vk, mods, down)) }
    fun mouseMove(dx: Int, dy: Int) { if (inputReady && (dx != 0 || dy != 0)) sendPartial(input.mouseMove(dx, dy)) }
    fun mouseButton(b: Int, down: Boolean) { if (inputReady) sendReliable(input.mouseButton(b, down)) }
    fun wheel(dx: Int, dy: Int) { if (inputReady) sendReliable(input.mouseWheel(dx, dy)) }
    fun pad(buttons: Int, lt: Int, rt: Int, lx: Int, ly: Int, rx: Int, ry: Int) {
        if (inputReady) sendPartial(input.gamepad(0, buttons, lt, rt, lx, ly, rx, ry))
    }

    // ---------- limpeza ----------
    private fun teardown(stopRemote: Boolean) {
        statsTimer?.cancel(); statsTimer = null
        try { signaling?.close() } catch (_: Throwable) {}
        signaling = null
        videoTrack?.let { t -> sink?.let { try { t.removeSink(it) } catch (_: Throwable) {} } }
        videoTrack = null
        try { reliable?.unregisterObserver(); partial?.unregisterObserver() } catch (_: Throwable) {}
        try { pc?.close() } catch (_: Throwable) {}
        pc = null; reliable = null; partial = null; statsCh = null
        remoteSet = false; synchronized(pendingCands) { pendingCands.clear() }
        input.reset(); lastBytesAt = 0L
        val s = info
        info = null
        if (stopRemote && s != null) Thread { try { cm.stop(s.sessionId, s.controlBase) } catch (_: Throwable) {} }.start()
    }

    fun logout() { stop(); auth.logout() }
}
