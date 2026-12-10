package com.ryzen.ryzengx.gfn

import java.net.InetAddress

/** Ajustes de SDP necessários para falar com o servidor GFN usando o WebRTC padrão do Android. */
object SdpUtil {
    private val NL = Regex("\r?\n")

    fun attribute(sdp: String, name: String): String? {
        val p = "a=$name:"
        return sdp.split(NL).firstOrNull { it.startsWith(p) }?.substring(p.length)?.trim()
    }

    private fun isPrivate(ip: String): Boolean {
        val a = try { InetAddress.getByName(ip) } catch (_: Throwable) { return true }
        return a.isAnyLocalAddress || a.isLoopbackAddress || a.isLinkLocalAddress || a.isSiteLocalAddress ||
            (a.address.size == 16 && (a.address[0].toInt() and 0xfe) == 0xfc)
    }

    private fun isLiteral(s: String) = s.contains(':') || s.matches(Regex("\\d{1,3}(\\.\\d{1,3}){3}"))

    /** Servidor devolve nomes como 80-250-97-40.dominio: o IP vem nos quatro primeiros números. */
    fun resolveHost(host: String): String {
        if (isLiteral(host)) return host
        host.substringBefore('.').split('-').takeIf { it.size == 4 }?.let { p ->
            val n = p.map { it.toIntOrNull() }
            if (n.all { it != null && it in 0..255 }) return n.joinToString(".")
        }
        return InetAddress.getByName(host).hostAddress ?: host
    }

    /** Candidato UDP "host" com IP privado/nome → troca pelo endereço de mídia informado pela sessão. */
    fun fixCandidate(line: String, mediaIp: String?, mediaPort: Int): String? {
        val raw = line.trim().removePrefix("a=")
        val t = raw.split(Regex("\\s+")).toMutableList()
        if (t.size < 8 || !t[0].startsWith("candidate:")) return raw
        if (!t[2].equals("udp", ignoreCase = true)) return null // só UDP
        if (mediaIp != null && mediaPort > 0 && t[7] == "host") {
            val needs = !isLiteral(t[4]) || isPrivate(t[4])
            if (needs) { t[4] = mediaIp; t[5] = mediaPort.toString() }
        }
        return t.joinToString(" ")
    }

    fun normalizeOffer(sdp: String, mediaIp: String?, mediaPort: Int): String {
        val out = ArrayList<String>()
        for (l in sdp.split(NL)) {
            if (l.isEmpty()) continue
            if (l.startsWith("a=candidate:")) {
                val f = fixCandidate(l, mediaIp, mediaPort) ?: continue
                out.add("a=$f")
            } else out.add(l)
        }
        return out.joinToString("\r\n") + "\r\n"
    }

    /** Deixa só o codec de vídeo escolhido (e o RTX dele). Se o servidor não oferecer, não mexe. */
    fun preferVideoCodec(sdp: String, codec: String): String {
        val want = if (codec.equals("H265", true)) listOf("H265", "HEVC") else listOf(codec.uppercase())
        val lines = sdp.split(NL).filter { it.isNotEmpty() }
        val out = ArrayList<String>()
        var i = 0
        while (i < lines.size) {
            if (!lines[i].startsWith("m=video")) { out.add(lines[i]); i++; continue }
            var j = i + 1
            while (j < lines.size && !lines[j].startsWith("m=")) j++
            val section = lines.subList(i, j)
            out.addAll(filterVideo(section, want))
            i = j
        }
        return out.joinToString("\r\n") + "\r\n"
    }

    private fun filterVideo(section: List<String>, want: List<String>): List<String> {
        val rtpmap = Regex("^a=rtpmap:(\\d+) ([^/]+)/")
        val apt = Regex("^a=fmtp:(\\d+) .*apt=(\\d+)")
        val keep = LinkedHashSet<String>()
        for (l in section) rtpmap.find(l)?.let { if (want.any { w -> w.equals(it.groupValues[2], true) }) keep.add(it.groupValues[1]) }
        if (keep.isEmpty()) return section
        for (l in section) apt.find(l)?.let { if (it.groupValues[2] in keep) keep.add(it.groupValues[1]) }
        val ptLine = Regex("^a=(rtpmap|fmtp|rtcp-fb):(\\d+)")
        val res = ArrayList<String>()
        for (l in section) {
            if (l.startsWith("m=video")) {
                val p = l.split(' ')
                res.add((p.take(3) + p.drop(3).filter { it in keep }).joinToString(" "))
                continue
            }
            val m = ptLine.find(l)
            if (m != null && m.groupValues[2] !in keep) continue
            res.add(l)
        }
        return res
    }

    /** Resposta "NVST" que acompanha o answer padrão (porta do sdp.rs do OpenNOW). */
    fun nvstAnswer(offer: String, answer: String, width: Int, height: Int, fps: Int, maxKbps: Int): String {
        val ufrag = attribute(answer, "ice-ufrag")?.takeIf { it.isNotEmpty() }
        val pwd = attribute(answer, "ice-pwd")?.takeIf { it.isNotEmpty() }
        val fp = answer.split(NL).firstNotNullOfOrNull { l ->
            l.removePrefix("a=fingerprint:sha-256 ").takeIf { l.startsWith("a=fingerprint:sha-256 ") }?.trim()
        }?.takeIf { it.isNotEmpty() }
        if (ufrag == null || pwd == null || fp == null) throw GfnException("sdp", "A resposta WebRTC local não tem credenciais ICE/fingerprint")
        val threshold = (attribute(offer, "ri.partialReliableThresholdMs")?.toIntOrNull() ?: 30).also {
            if (it <= 0 || it > 65535) throw GfnException("sdp", "Limite de confiabilidade parcial inválido")
        }
        val hid = mask(offer, "ri.hidDeviceMask", -1L)
        val partialHid = mask(offer, "ri.enablePartiallyReliableTransferHid", hid)
        val partialPad = mask(offer, "ri.enablePartiallyReliableTransferGamepad", 15L)
        val maximum = maxKbps.coerceIn(1000, 200_000)
        val minimum = minOf(maximum, 5000)
        val initial = maxOf(minimum, maximum / 4)
        val frameTime = maxOf(950_000 / maxOf(fps, 1), 1000)
        val l = ArrayList<String>()
        l += listOf(
            "v=0", "o=SdpTest test_id_13 14 IN IPv4 127.0.0.1", "s=-", "t=0 0",
            "a=general.icePassword:$pwd", "a=general.iceUserNameFragment:$ufrag", "a=general.dtlsFingerprint:$fp",
        )
        l += NvstVideoAttrs.LINES
        l += "a=video.framePacing.pid.minTargetFrameTimeUs:$frameTime"
        if (fps > 60) {
            l += listOf(
                "a=vqos.resControl.dfc.useClientFpsPerf:0", "a=bwe.iirFilterFactor:8",
                "a=video.encoderFeatureSetting:47", "a=video.encoderPreset:6", "a=vqos.maxStreamFpsEstimate:$fps",
            )
            when {
                fps == 90 -> l += listOf("a=video.fbcDynamicFpsGrabTimeoutMs:9", "a=vqos.resControl.cpmRtc.decodeTimeThresholdMs:11")
                fps == 120 -> l += listOf("a=video.fbcDynamicFpsGrabTimeoutMs:6", "a=vqos.resControl.cpmRtc.decodeTimeThresholdMs:9")
                fps >= 240 -> l += listOf("a=video.fbcDynamicFpsGrabTimeoutMs:18", "a=vqos.resControl.cpmRtc.decodeTimeThresholdMs:9")
            }
        }
        l += listOf(
            "a=packetPacing.numGroups:${if (fps == 120) 3 else 5}",
            "a=video.clientViewportWd:$width", "a=video.clientViewportHt:$height", "a=video.maxFPS:$fps",
            "a=video.bitDepth:8", "a=video.initialBitrateKbps:$initial", "a=video.initialPeakBitrateKbps:$initial",
            "a=vqos.bw.maximumBitrateKbps:$maximum", "a=vqos.bw.minimumBitrateKbps:$minimum",
            "a=vqos.bw.peakBitrateKbps:$maximum", "a=vqos.bw.serverPeakBitrateKbps:$maximum",
            "a=vqos.grc.maximumBitrateKbps:$maximum",
            "m=audio 0 RTP/AVP", "a=msid:audio", "m=application 0 RTP/AVP", "a=msid:input_1",
            "a=ri.partialReliableThresholdMs:$threshold", "a=ri.hidDeviceMask:$hid",
            "a=ri.enablePartiallyReliableTransferGamepad:$partialPad", "a=ri.enablePartiallyReliableTransferHid:$partialHid",
            "",
        )
        return l.joinToString("\n")
    }

    private fun mask(offer: String, name: String, fallback: Long): Long {
        val v = attribute(offer, name) ?: return fallback and 0xFFFFFFFFL
        val p = when {
            v.startsWith("0x") -> v.substring(2).toLongOrNull(16)
            v == "-1" -> 0xFFFFFFFFL
            else -> v.toLongOrNull()
        } ?: throw GfnException("sdp", "Máscara de entrada inválida")
        return p and 0xFFFFFFFFL
    }

    fun partialThreshold(offer: String): Int = attribute(offer, "ri.partialReliableThresholdMs")?.toIntOrNull()?.takeIf { it in 1..65535 } ?: 30
}
