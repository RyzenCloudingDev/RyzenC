package com.ryzen.ryzengx.gfn

import android.content.Context
import okhttp3.FormBody
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONObject
import java.util.concurrent.TimeUnit

data class Provider(val idpId: String, val code: String, val name: String, val streamingUrl: String, val priority: Int)

data class DeviceChallenge(
    val deviceCode: String,
    val userCode: String,
    val verificationUri: String,
    val verificationUriComplete: String,
    val expiresAtMs: Long,
    var intervalSec: Int,
    val provider: Provider,
)

/** Sessão da conta NVIDIA guardada no aparelho (armazenamento privado do app). */
class AuthSession(
    var accessToken: String,
    var refreshToken: String?,
    var idToken: String?,
    var expiresAt: Long,
    var clientToken: String?,
    var clientTokenExpiresAt: Long,
    val userId: String,
    var displayName: String,
    var email: String?,
    val provider: Provider,
) {
    /** Token usado nas chamadas do CloudMatch (GFNJWT). */
    val serviceToken: String get() = idToken ?: accessToken

    fun toJson(): JSONObject = JSONObject()
        .put("accessToken", accessToken).put("refreshToken", refreshToken).put("idToken", idToken)
        .put("expiresAt", expiresAt).put("clientToken", clientToken).put("clientTokenExpiresAt", clientTokenExpiresAt)
        .put("userId", userId).put("displayName", displayName).put("email", email)
        .put(
            "provider",
            JSONObject().put("idpId", provider.idpId).put("code", provider.code).put("name", provider.name)
                .put("url", provider.streamingUrl).put("priority", provider.priority),
        )

    companion object {
        fun fromJson(o: JSONObject): AuthSession {
            val p = o.getJSONObject("provider")
            return AuthSession(
                o.getString("accessToken"),
                o.optString("refreshToken").ifEmpty { null },
                o.optString("idToken").ifEmpty { null },
                o.optLong("expiresAt"),
                o.optString("clientToken").ifEmpty { null },
                o.optLong("clientTokenExpiresAt"),
                o.getString("userId"),
                o.optString("displayName", "Usuário"),
                o.optString("email").ifEmpty { null },
                Provider(p.getString("idpId"), p.getString("code"), p.optString("name"), p.getString("url"), p.optInt("priority")),
            )
        }
    }
}

/** Login NVIDIA por código de dispositivo (o mesmo fluxo do OpenNOW) e renovação dos tokens. */
class GfnAuth(ctx: Context) {
    private val prefs = ctx.applicationContext.getSharedPreferences("ryzen_gfn", Context.MODE_PRIVATE)
    private val http: OkHttpClient = Http.client
    private var challenge: DeviceChallenge? = null

    var session: AuthSession? = null
        private set

    val deviceId: String
        get() {
            var id = prefs.getString("deviceId", null)
            if (id == null) {
                id = GfnConst.newDeviceId()
                prefs.edit().putString("deviceId", id).apply()
            }
            return id
        }

    init {
        prefs.getString("session", null)?.let {
            try { session = AuthSession.fromJson(JSONObject(it)) } catch (_: Throwable) { session = null }
        }
    }

    private fun save() {
        val s = session
        if (s == null) prefs.edit().remove("session").apply()
        else prefs.edit().putString("session", s.toJson().toString()).apply()
    }

    fun logout() {
        session = null
        challenge = null
        save()
    }

    // ---------- provedores ----------

    fun providers(): List<Provider> {
        val req = Request.Builder().url(GfnConst.URL_SERVICE_URLS)
            .header("Accept", "application/json").header("User-Agent", GfnConst.UA_GFN).build()
        http.newCall(req).execute().use { r ->
            if (!r.isSuccessful) throw GfnException("providers", "Falha ao listar provedores (HTTP ${r.code})")
            val arr = JSONObject(r.body!!.string()).getJSONObject("gfnServiceInfo").getJSONArray("gfnServiceEndpoints")
            val out = ArrayList<Provider>()
            for (i in 0 until arr.length()) {
                val e = arr.getJSONObject(i)
                val idp = e.optString("idpId"); val code = e.optString("loginProviderCode")
                val url = e.optString("streamingServiceUrl")
                if (idp.isEmpty() || code.isEmpty() || !url.startsWith("https://")) continue
                out.add(Provider(idp, code, e.optString("loginProviderDisplayName", code), url, e.optInt("loginProviderPriority")))
            }
            if (out.isEmpty()) throw GfnException("providers", "Nenhum provedor GeForce NOW disponível")
            return out.sortedBy { it.priority }
        }
    }

    // ---------- código de dispositivo ----------

    fun loginStart(): DeviceChallenge {
        val prov = providers().let { l -> l.firstOrNull { it.code == "NVIDIA" } ?: l.first() }
        val form = FormBody.Builder()
            .add("client_id", GfnConst.CLIENT_ID).add("scope", GfnConst.SCOPES).add("device_id", deviceId)
            .add("display_name", "Ryzen").add("idp_id", prov.idpId).build()
        val req = Request.Builder().url(GfnConst.URL_DEVICE_AUTHORIZE).post(form)
            .header("Accept", "application/json, text/plain, */*")
            .header("Origin", GfnConst.ORIGIN).header("Referer", GfnConst.ORIGIN + "/")
            .header("User-Agent", GfnConst.UA_DECK).header("x-device-id", deviceId)
            .header("nv-client-id", GfnConst.CLIENT_ID).header("nv-client-streamer", "WEBRTC")
            .header("nv-client-type", "BROWSER").header("nv-client-platform-name", "browser")
            .header("nv-browser-type", "CHROME").header("nv-device-os", "STEAMOS")
            .header("nv-device-type", "CONSOLE").header("nv-device-model", "STEAMDECK")
            .header("nv-device-make", "VALVE").build()
        http.newCall(req).execute().use { r ->
            val txt = r.body?.string().orEmpty()
            if (!r.isSuccessful) throw GfnException("login", "A NVIDIA recusou o pedido de login (HTTP ${r.code})")
            val o = JSONObject(txt)
            val life = o.optLong("expires_in", 600).coerceIn(1, 3600)
            val c = DeviceChallenge(
                o.getString("device_code"), o.getString("user_code"), o.getString("verification_uri"),
                o.getString("verification_uri_complete"), GfnConst.nowMs() + life * 1000,
                o.optInt("interval", 5).coerceIn(1, 3600), prov,
            )
            challenge = c
            return c
        }
    }

    /** Uma consulta ao servidor. Devolve pending | slow_down | authorized | expired | denied | error. */
    fun loginPoll(): String {
        val c = challenge ?: return "expired"
        if (GfnConst.nowMs() > c.expiresAtMs) { challenge = null; return "expired" }
        val form = FormBody.Builder()
            .add("grant_type", "urn:ietf:params:oauth:grant-type:device_code")
            .add("device_code", c.deviceCode).add("client_id", GfnConst.CLIENT_ID).build()
        val req = Request.Builder().url(GfnConst.URL_TOKEN).post(form)
            .header("Accept", "application/json, text/plain, */*")
            .header("Origin", GfnConst.ORIGIN).header("Referer", GfnConst.ORIGIN + "/")
            .header("User-Agent", GfnConst.UA_DECK).build()
        // Falha de rede (DNS, sinal, app voltando do navegador): não é erro do login, tenta de novo no próximo ciclo.
        val resp = try { http.newCall(req).execute() } catch (_: java.io.IOException) { return "pending" }
        resp.use { r ->
            val o = try { JSONObject(r.body?.string().orEmpty()) } catch (_: Throwable) { JSONObject() }
            if (!r.isSuccessful) {
                return when (o.optString("error")) {
                    "authorization_pending" -> "pending"
                    "slow_down" -> { c.intervalSec = (c.intervalSec + 5).coerceAtMost(3600); "slow_down" }
                    "expired_token" -> { challenge = null; "expired" }
                    "access_denied" -> { challenge = null; "denied" }
                    else -> { challenge = null; "error" }
                }
            }
            val access = o.getString("access_token")
            val life = o.optLong("expires_in", 3600)
            val s = AuthSession(
                access, o.optString("refresh_token").ifEmpty { null }, o.optString("id_token").ifEmpty { null },
                GfnConst.nowMs() + life * 1000, o.optString("client_token").ifEmpty { null }, 0L,
                "", "Usuário", null, c.provider,
            )
            // identidade: id_token (JWT) ou /userinfo
            val (uid, name, mail) = identity(s)
            val full = AuthSession(
                s.accessToken, s.refreshToken, s.idToken, s.expiresAt, s.clientToken, 0L, uid, name, mail, c.provider,
            )
            try { ensureClientToken(full) } catch (_: Throwable) { /* fica para depois */ }
            session = full
            challenge = null
            save()
            return "authorized"
        }
    }

    val challengeIntervalSec: Int get() = challenge?.intervalSec ?: 5

    private fun identity(s: AuthSession): Triple<String, String, String?> {
        jwtClaims(s.idToken ?: s.accessToken)?.let { j ->
            val sub = j.optString("sub")
            if (sub.isNotEmpty()) {
                val mail = j.optString("email").ifEmpty { null }
                val name = j.optString("preferred_username").ifEmpty { mail?.substringBefore('@') ?: "Usuário" }
                return Triple(sub, name, mail)
            }
        }
        val req = Request.Builder().url(GfnConst.URL_USERINFO)
            .header("Accept", "application/json").header("Authorization", "Bearer ${s.accessToken}")
            .header("Origin", "https://nvfile").header("User-Agent", GfnConst.UA_DECK).build()
        http.newCall(req).execute().use { r ->
            if (!r.isSuccessful) throw GfnException("login", "Não foi possível ler a conta NVIDIA (HTTP ${r.code})")
            val o = JSONObject(r.body!!.string())
            val mail = o.optString("email").ifEmpty { null }
            return Triple(
                o.getString("sub"),
                o.optString("preferred_username").ifEmpty { mail?.substringBefore('@') ?: "Usuário" },
                mail,
            )
        }
    }

    private fun jwtClaims(jwt: String): JSONObject? = try {
        val part = jwt.split('.')[1]
        JSONObject(String(android.util.Base64.decode(part, android.util.Base64.URL_SAFE or android.util.Base64.NO_PADDING or android.util.Base64.NO_WRAP)))
    } catch (_: Throwable) { null }

    private fun ensureClientToken(s: AuthSession) {
        if (s.clientToken != null && s.clientTokenExpiresAt > GfnConst.nowMs() + 5 * 60_000) return
        val req = Request.Builder().url(GfnConst.URL_CLIENT_TOKEN)
            .header("Accept", "application/json, text/plain, */*").header("Authorization", "Bearer ${s.accessToken}")
            .header("Origin", GfnConst.ORIGIN).header("Referer", GfnConst.ORIGIN + "/")
            .header("User-Agent", GfnConst.UA_DECK).build()
        http.newCall(req).execute().use { r ->
            if (!r.isSuccessful) throw GfnException("token", "Falha ao obter o client token (HTTP ${r.code})")
            val o = JSONObject(r.body!!.string())
            s.clientToken = o.getString("client_token")
            val life = o.optLong("expires_in", 0L)
            s.clientTokenExpiresAt = GfnConst.nowMs() + (if (life > 100000) life else life * 1000)
        }
    }

    // ---------- renovação ----------

    /** Garante um token válido (renova se faltar menos de 10 min). Lança GfnException("auth") se o login caiu. */
    @Synchronized
    fun ensureFresh(force: Boolean = false): AuthSession {
        val s = session ?: throw GfnException("auth", "Entre na sua conta NVIDIA.")
        if (!force && s.expiresAt - GfnConst.nowMs() > 10 * 60_000) return s
        var definitive = true
        val tries = ArrayList<FormBody>()
        if (s.clientToken != null && s.clientTokenExpiresAt > GfnConst.nowMs()) {
            tries.add(
                FormBody.Builder().add("grant_type", "urn:ietf:params:oauth:grant-type:client_token")
                    .add("client_token", s.clientToken!!).add("client_id", GfnConst.CLIENT_ID).add("sub", s.userId).build(),
            )
        }
        if (s.refreshToken != null) {
            tries.add(
                FormBody.Builder().add("grant_type", "refresh_token").add("refresh_token", s.refreshToken!!)
                    .add("client_id", GfnConst.CLIENT_ID).build(),
            )
        }
        if (force && tries.isEmpty()) return s // nada para renovar: segue com o token atual
        for (form in tries) {
            try {
                val req = Request.Builder().url(GfnConst.URL_TOKEN).post(form)
                    .header("Accept", "application/json, text/plain, */*")
                    .header("Origin", GfnConst.ORIGIN).header("Referer", GfnConst.ORIGIN + "/")
                    .header("User-Agent", GfnConst.UA_DECK).build()
                http.newCall(req).execute().use { r ->
                    val o = try { JSONObject(r.body?.string().orEmpty()) } catch (_: Throwable) { JSONObject() }
                    if (r.isSuccessful && o.has("access_token")) {
                        s.accessToken = o.getString("access_token")
                        o.optString("refresh_token").takeIf { it.isNotEmpty() }?.let { s.refreshToken = it }
                        o.optString("id_token").takeIf { it.isNotEmpty() }?.let { s.idToken = it }
                        s.expiresAt = GfnConst.nowMs() + o.optLong("expires_in", 3600) * 1000
                        o.optString("client_token").takeIf { it.isNotEmpty() }?.let { s.clientToken = it }
                        try { ensureClientToken(s) } catch (_: Throwable) {}
                        save()
                        return s
                    }
                    if (r.code >= 500 || r.code == 429) definitive = false
                }
            } catch (_: java.io.IOException) { definitive = false }
        }
        if (s.expiresAt > GfnConst.nowMs() && !definitive) return s // ainda vale; só a renovação falhou por rede
        if (definitive && tries.isNotEmpty()) { logout() }
        throw GfnException("auth", "O login da NVIDIA expirou. Entre de novo.")
    }
}

object Http {
    val client: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS).readTimeout(30, TimeUnit.SECONDS).writeTimeout(30, TimeUnit.SECONDS)
        .build()
}
