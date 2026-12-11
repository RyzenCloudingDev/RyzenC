package com.ryzen.ryzengx.gfn

import okhttp3.Request
import org.json.JSONObject
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.Socket
import java.net.URI
import java.util.concurrent.Callable
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/** Uma zona (região) de servidores do GeForce NOW. */
class Zone(val id: String, val url: String) {
    @Volatile var pingMs: Int = -1 // -1 = não respondeu
    @Volatile var queue: Int? = null // posição na fila; null = sem dado
}

/**
 * Região automática: descobre as zonas da conta (/v2/serverInfo), mede o ping até cada uma e consulta a fila
 * (PrintedWaste, o mesmo serviço que o OpenNOW usa), e escolhe a melhor combinação de ping e fila.
 */
class GfnRegions(private val auth: GfnAuth) {
    private val http = Http.client

    companion object {
        private const val URL_QUEUE = "https://api.printedwaste.com/gfn/queue/"

        /** Zonas acima disso só entram se nenhuma outra responder abaixo. */
        private const val MAX_GOOD_PING_MS = 120

        /** Cada posição na fila custa isto em "ms equivalentes" (200 na fila = +100 ms). */
        private const val QUEUE_MS_PER_POSITION = 0.5

        /** Filas enormes não devem anular um ping excelente. */
        private const val QUEUE_CAP = 600
    }

    // ---------- zonas ----------

    fun zones(): List<Zone> {
        val a = auth.ensureFresh()
        val base = a.provider.streamingUrl.let { if (it.endsWith("/")) it else "$it/" }
        val req = Request.Builder().url("${base}v2/serverInfo")
            .header("Accept", "application/json")
            .header("User-Agent", GfnConst.UA_WS)
            .header("Authorization", "GFNJWT ${a.serviceToken}")
            .header("nv-client-id", GfnConst.LCARS_CLIENT_ID)
            .header("nv-client-type", "BROWSER")
            .header("nv-client-streamer", "WEBRTC")
            .header("nv-client-version", GfnConst.CLIENT_VERSION)
            .header("nv-device-os", "WINDOWS")
            .header("nv-device-type", "DESKTOP")
            .header("x-device-id", auth.deviceId)
            .get().build()
        http.newCall(req).execute().use { r ->
            if (!r.isSuccessful) throw GfnException("regions", "Falha ao listar as regiões (HTTP ${r.code})")
            val meta = JSONObject(r.body?.string().orEmpty()).optJSONArray("metaData")
                ?: throw GfnException("regions", "A NVIDIA não devolveu a lista de regiões")
            val out = LinkedHashMap<String, Zone>()
            for (i in 0 until meta.length()) {
                val e = meta.optJSONObject(i) ?: continue
                val key = e.optString("key")
                val value = e.optString("value")
                if (key.isEmpty() || key.equals("gfn-regions", ignoreCase = true)) continue
                if (!value.startsWith("https://")) continue
                val u = if (value.endsWith("/")) value else "$value/"
                if (!out.containsKey(u)) out[u] = Zone(key, u)
            }
            if (out.isEmpty()) throw GfnException("regions", "Nenhuma região disponível para esta conta")
            return out.values.toList()
        }
    }

    // ---------- ping ----------

    /** Menor tempo de conexão TCP (porta 443) em 3 tentativas, depois de resolver o DNS. */
    private fun tcpPing(url: String): Int {
        val host = try { URI(url).host } catch (_: Throwable) { null } ?: return -1
        val addr = try { InetAddress.getByName(host) } catch (_: Throwable) { return -1 }
        var best = Int.MAX_VALUE
        repeat(3) {
            val s = Socket()
            val t0 = System.nanoTime()
            try {
                s.connect(InetSocketAddress(addr, 443), 2500)
                val ms = ((System.nanoTime() - t0) / 1_000_000).toInt()
                if (ms < best) best = ms
            } catch (_: Throwable) {
            } finally {
                try { s.close() } catch (_: Throwable) {}
            }
        }
        return if (best == Int.MAX_VALUE) -1 else best
    }

    // ---------- fila ----------

    private fun zoneKeys(z: Zone): Set<String> {
        val host = try { URI(z.url).host.orEmpty() } catch (_: Throwable) { "" }
        return setOf(z.id.uppercase(), host.substringBefore('.').uppercase()).filter { it.isNotEmpty() }.toSet()
    }

    private fun firstInt(o: JSONObject): Int? {
        for (k in listOf("QueuePosition", "queuePosition", "queue_position", "queue", "position")) {
            val v = o.opt(k)
            if (v is Number) return v.toInt()
            if (v is String) v.toIntOrNull()?.let { return it }
        }
        return null
    }

    /** Fila por zona (chave em maiúsculas). Qualquer falha devolve vazio: a fila é só um desempate. */
    private fun queues(): Map<String, Int> {
        return try {
            val req = Request.Builder().url(URL_QUEUE)
                .header("Accept", "application/json")
                .header("User-Agent", "RyzenCloud/1.0")
                .get().build()
            val client = http.newBuilder().callTimeout(5, TimeUnit.SECONDS).build()
            client.newCall(req).execute().use { r ->
                if (!r.isSuccessful) return emptyMap()
                val root = JSONObject(r.body?.string().orEmpty())
                val data = root.optJSONObject("data") ?: root
                val out = HashMap<String, Int>()
                val keys = data.keys()
                while (keys.hasNext()) {
                    val k = keys.next()
                    when (val v = data.opt(k)) {
                        is JSONObject -> firstInt(v)?.let { q -> out[k.uppercase()] = q }
                        is Number -> out[k.uppercase()] = v.toInt()
                    }
                }
                out
            }
        } catch (_: Throwable) {
            emptyMap()
        }
    }

    /** Mede o ping de todas as zonas em paralelo e preenche a fila (só para a conta NVIDIA; parceiros não têm fila pública). */
    fun measure(zs: List<Zone>) {
        val pool = Executors.newFixedThreadPool(8)
        try {
            val useQueue = auth.session?.provider?.code.equals("NVIDIA", ignoreCase = true)
            val qf = if (useQueue) pool.submit(Callable { queues() }) else null
            val pf = zs.map { z -> pool.submit(Runnable { z.pingMs = tcpPing(z.url) }) }
            for (f in pf) try { f.get(8, TimeUnit.SECONDS) } catch (_: Throwable) {}
            val q: Map<String, Int> = (try { qf?.get(6, TimeUnit.SECONDS) } catch (_: Throwable) { null }) ?: emptyMap()
            for (z in zs) z.queue = zoneKeys(z).firstNotNullOfOrNull { q[it] }
        } finally {
            pool.shutdownNow()
        }
    }

    // ---------- escolha ----------

    private fun score(z: Zone): Double =
        z.pingMs + minOf(z.queue ?: 0, QUEUE_CAP) * QUEUE_MS_PER_POSITION

    /** Zonas que responderam, da melhor para a pior ("ping + peso da fila"); as de ping alto ficam por último. */
    fun ranked(zs: List<Zone>): List<Zone> {
        val ok = zs.filter { it.pingMs >= 0 }
        val (near, far) = ok.partition { it.pingMs <= MAX_GOOD_PING_MS }
        return near.sortedBy { score(it) } + far.sortedBy { score(it) }
    }

    /** A melhor zona (menor "ping + peso da fila"). */
    fun pick(zs: List<Zone>): Zone? = ranked(zs).firstOrNull()
}
