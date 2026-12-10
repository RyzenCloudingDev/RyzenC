package com.ryzen.ryzengx.gfn

import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.net.InetAddress
import java.net.ServerSocket
import java.net.SocketTimeoutException
import java.net.URLDecoder

/**
 * Contas de lojas (Steam, Epic Games) ligadas ao GeForce NOW, no mesmo esquema do OpenNOW:
 * a NVIDIA devolve o link de login da loja, o navegador entra lá e a loja volta para um endereço
 * local (localhost) onde o app espera; depois o app confere a conexão na conta da NVIDIA.
 */
class GfnAccounts(private val auth: GfnAuth) {
    private val http = Http.client
    private val jsonType = "application/json".toMediaType()

    private class Attempt(val provider: String, val server: ServerSocket) {
        @Volatile var cancelled = false
        @Volatile var received = false
        @Volatile var error: String? = null
    }

    @Volatile private var pending: Attempt? = null

    private companion object {
        const val GRAPHQL = "https://games.geforce.com/graphql"
        const val ALS = "https://als.geforcenow.com/v1"
        const val QUERY =
            "{ userAccount { subscriptions { id } storesData { store accountLinkingData { userDisplayName expiresIn " +
                "userIdentifier accountSyncingData { totalNumberOfSyncedGfnGames syncState syncDate } } } } }"
        const val UA = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/128.0.0.0 Safari/537.36 GFN-PC/2.0.87.131"
        val PORTS = intArrayOf(2259, 6460, 7119, 8870, 9096)
        val PROVIDERS = linkedMapOf("STEAM" to "Steam", "EPIC" to "Epic Games")
    }

    private fun norm(v: String): String {
        val s = v.trim().uppercase().replace(' ', '_').replace('-', '_')
        return when (s) {
            "EPIC_GAMES", "EPIC_GAMES_STORE" -> "EPIC"
            else -> s
        }
    }

    private fun JSONObject?.str(key: String): String =
        if (this == null || isNull(key)) "" else optString(key)

    private fun alsReq(url: String, token: String): Request.Builder = Request.Builder().url(url)
        .header("Accept", "application/json, text/plain, */*")
        .header("Authorization", "Bearer $token")
        .header("Origin", GfnConst.ORIGIN).header("Referer", GfnConst.ORIGIN + "/")
        .header("User-Agent", UA)

    // ---------- estado das contas ----------

    fun list(): String {
        val token = auth.ensureFresh().serviceToken
        val body = JSONObject().put("query", QUERY).toString()
        val req = Request.Builder().url(GRAPHQL)
            .header("Accept", "application/json, text/plain, */*")
            .header("Authorization", "GFNJWT $token")
            .header("Origin", GfnConst.ORIGIN).header("Referer", GfnConst.ORIGIN + "/")
            .header("User-Agent", UA)
            .header("nv-client-id", GfnConst.LCARS_CLIENT_ID).header("nv-client-type", "NATIVE")
            .header("nv-client-version", GfnConst.CLIENT_VERSION).header("nv-client-streamer", "NVIDIA-CLASSIC")
            .header("nv-device-os", "WINDOWS").header("nv-device-type", "DESKTOP")
            .header("nv-device-make", "GENERIC").header("nv-device-model", "PC")
            .header("nv-browser-type", "CHROME")
            .post(body.toRequestBody(jsonType)).build()
        http.newCall(req).execute().use { r ->
            val raw = r.body?.string().orEmpty()
            if (r.code == 401 || r.code == 403) throw GfnException("auth", "A NVIDIA recusou o login (HTTP ${r.code}). Entre de novo.")
            if (!r.isSuccessful) throw GfnException("accounts", "Falha ao consultar as contas (HTTP ${r.code})")
            val account = try { JSONObject(raw).getJSONObject("data").getJSONObject("userAccount") }
            catch (_: Throwable) { throw GfnException("accounts", "Resposta inesperada da NVIDIA ao consultar as contas") }
            val stores = account.optJSONArray("storesData") ?: JSONArray()
            val out = JSONArray()
            for ((code, label) in PROVIDERS) {
                var found: JSONObject? = null
                for (i in 0 until stores.length()) {
                    val s = stores.optJSONObject(i) ?: continue
                    if (norm(s.str("store")) == code) { found = s; break }
                }
                val link = found?.optJSONObject("accountLinkingData")
                val sync = link?.optJSONObject("accountSyncingData")
                val expiresIn = link.str("expiresIn").toLongOrNull()
                // 0 e -1 significam "sem validade"; outro valor <= 0 é um vínculo vencido
                val expired = found != null && expiresIn != null && expiresIn != 0L && expiresIn != -1L && expiresIn <= 0L
                out.put(
                    JSONObject().put("provider", code).put("label", label)
                        .put("connected", found != null).put("expired", expired)
                        .put("displayName", link.str("userDisplayName"))
                        .put("syncState", sync.str("syncState"))
                        .put("syncedGames", sync?.optInt("totalNumberOfSyncedGfnGames", 0) ?: 0),
                )
            }
            return JSONObject().put("accounts", out).toString()
        }
    }

    /** true se há conta de loja (Steam/Epic) conectada e não vencida: o jogo então abre já logado nela. */
    fun hasLinkedAccount(): Boolean {
        val arr = JSONObject(list()).getJSONArray("accounts")
        for (i in 0 until arr.length()) {
            val a = arr.getJSONObject(i)
            if (a.getBoolean("connected") && !a.getBoolean("expired")) return true
        }
        return false
    }

    // ---------- vincular ----------

    private fun bind(): ServerSocket {
        for (port in PORTS) {
            try { return ServerSocket(port, 4, InetAddress.getByName("127.0.0.1")) } catch (_: Throwable) {}
        }
        throw GfnException("accounts", "Nenhuma porta local livre para receber o retorno da loja.")
    }

    fun startLink(provider: String): String {
        val p = norm(provider)
        val label = PROVIDERS[p] ?: throw GfnException("accounts", "Loja não suportada.")
        val token = auth.ensureFresh().serviceToken
        pending?.let { it.cancelled = true; runCatching { it.server.close() } }
        pending = null
        val server = bind()
        var loginUrl = ""
        try {
            val url = "$ALS/login_url".toHttpUrl().newBuilder()
                .addQueryParameter("platform", p)
                .addQueryParameter("redirect_uri", "http://localhost:${server.localPort}/")
                .addQueryParameter("client_id", "gfn-pc").build()
            http.newCall(alsReq(url.toString(), token).get().build()).execute().use { r ->
                val raw = r.body?.string().orEmpty()
                if (r.code == 401 || r.code == 403) throw GfnException("auth", "A NVIDIA recusou o login (HTTP ${r.code}). Entre de novo.")
                if (!r.isSuccessful) {
                    throw GfnException(
                        "accounts",
                        if (p == "STEAM") "A NVIDIA não aceitou vincular a Steam por aqui (HTTP ${r.code}). Se ela já estiver conectada pelo site do GeForce NOW, use Sincronizar."
                        else "A NVIDIA não devolveu o link de login de $label (HTTP ${r.code}).",
                    )
                }
                loginUrl = try { JSONObject(raw).getString("login_url") }
                catch (_: Throwable) { throw GfnException("accounts", "Resposta incompleta da NVIDIA ao pedir o link de $label.") }
            }
        } catch (e: Throwable) {
            runCatching { server.close() }
            throw e
        }
        val at = Attempt(p, server)
        pending = at
        Thread({ waitCallback(at) }, "ryzen-account-link").apply { isDaemon = true }.start()
        return JSONObject().put("provider", p).put("loginUrl", loginUrl).toString()
    }

    private fun query(target: String): Map<String, String> {
        val q = target.substringAfter('?', "")
        if (q.isEmpty()) return emptyMap()
        val m = HashMap<String, String>()
        for (part in q.split('&')) {
            if (part.isEmpty()) continue
            val k = part.substringBefore('=')
            val v = part.substringAfter('=', "")
            m[URLDecoder.decode(k, "UTF-8")] = try { URLDecoder.decode(v, "UTF-8") } catch (_: Throwable) { v }
        }
        return m
    }

    private fun waitCallback(at: Attempt) {
        val deadline = System.currentTimeMillis() + 300_000
        try {
            at.server.soTimeout = 1000
            while (!at.cancelled && System.currentTimeMillis() < deadline) {
                val sock = try { at.server.accept() } catch (_: SocketTimeoutException) { continue }
                var done = false
                try {
                    sock.soTimeout = 2000
                    val buf = ByteArray(8192)
                    val n = sock.getInputStream().read(buf)
                    val line = if (n > 0) String(buf, 0, n).lineSequence().firstOrNull().orEmpty() else ""
                    val target = line.split(' ').getOrNull(1) ?: "/"
                    val q = query(target)
                    val relevant = q.containsKey("platform") || q.containsKey("error") ||
                        q.containsKey("display_name") || q.containsKey("expires_in")
                    val out = sock.getOutputStream()
                    if (!relevant) {
                        out.write("HTTP/1.1 204 No Content\r\nConnection: close\r\n\r\n".toByteArray())
                    } else {
                        val err = q["error"]
                        val actual = q["platform"]?.let { norm(it) }
                        val failed = err != null || actual != at.provider
                        if (err != null) at.error = "A loja recusou a conexão ($err)."
                        else if (actual != at.provider) at.error = "O retorno veio de outra loja."
                        else at.received = true
                        val loc = "https://static-als.nvidia.com/result?platform=${at.provider}&ui_locales=en_US" +
                            if (failed) "&error=accountlink_fail" else ""
                        out.write("HTTP/1.1 302 Found\r\nLocation: $loc\r\nConnection: close\r\nContent-Length: 0\r\n\r\n".toByteArray())
                        out.flush()
                        done = true
                    }
                } catch (_: Throwable) {
                } finally {
                    runCatching { sock.close() }
                }
                if (done) return
            }
            if (!at.cancelled) at.error = "Tempo esgotado esperando a loja. Tente conectar de novo."
        } catch (e: Throwable) {
            if (!at.cancelled) at.error = e.message ?: "Falha ao receber o retorno da loja."
        } finally {
            runCatching { at.server.close() }
        }
    }

    /** status: pending | complete | error | none */
    fun pollLink(): String {
        val at = pending ?: return JSONObject().put("status", "none").toString()
        at.error?.let {
            pending = null
            return JSONObject().put("status", "error").put("message", it).toString()
        }
        if (!at.received) return JSONObject().put("status", "pending").put("phase", "waiting_store").toString()
        val accounts = JSONObject(list()).getJSONArray("accounts")
        for (i in 0 until accounts.length()) {
            val a = accounts.getJSONObject(i)
            if (a.getString("provider") == at.provider && a.getBoolean("connected") && !a.getBoolean("expired")) {
                pending = null
                return JSONObject().put("status", "complete").put("provider", at.provider).toString()
            }
        }
        return JSONObject().put("status", "pending").put("phase", "verifying_account").toString()
    }

    // ---------- sincronizar e desconectar ----------

    fun sync(provider: String): String {
        val p = norm(provider)
        if (p !in PROVIDERS) throw GfnException("accounts", "Loja não suportada.")
        val token = auth.ensureFresh().serviceToken
        val req = alsReq("$ALS/sync/$p", token).header("Content-Type", "application/json")
            .post("{}".toRequestBody(jsonType)).build()
        http.newCall(req).execute().use { r ->
            if (r.code == 401 || r.code == 403) throw GfnException("auth", "A NVIDIA recusou o login (HTTP ${r.code}). Entre de novo.")
            if (r.code != 202) throw GfnException("accounts", "A NVIDIA não aceitou a sincronização (HTTP ${r.code}).")
        }
        return JSONObject().put("ok", true).toString()
    }

    fun unlink(provider: String): String {
        val p = norm(provider)
        if (p !in PROVIDERS) throw GfnException("accounts", "Loja não suportada.")
        val token = auth.ensureFresh().serviceToken
        http.newCall(alsReq("$ALS/linking/$p", token).delete().build()).execute().use { r ->
            if (r.code == 401 || r.code == 403) throw GfnException("auth", "A NVIDIA recusou o login (HTTP ${r.code}). Entre de novo.")
            if (!r.isSuccessful && r.code != 404) throw GfnException("accounts", "Não foi possível desconectar (HTTP ${r.code}).")
        }
        return JSONObject().put("ok", true).toString()
    }
}
