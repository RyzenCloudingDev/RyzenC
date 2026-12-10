package com.ryzen.ryzengx.gfn

import java.security.MessageDigest
import java.util.UUID

/** Constantes e utilitários do protocolo GeForce NOW (portados do OpenNOW). */
object GfnConst {
    const val CLIENT_ID = "q61ddeJrVt7O90Nl-P-N7I36yctih4Ml6FyXLrb6j-U"
    const val SCOPES = "openid consent email tk_client age"
    const val UA_DECK =
        "Mozilla/5.0 (X11; Linux x86_64; Steam Deck) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36"
    const val UA_GFN =
        "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36 " +
            "NVIDIACEFClient/HEAD/7b92719716 GFN-PC/2.0.87.131"
    const val UA_BIFROST = "GFN-PC/30.0 (Windows NT 10.0) BifrostClientSDK/4.9 (38495286)"
    const val UA_WS =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/131.0.0.0 Safari/537.36"
    const val LCARS_CLIENT_ID = "ec7e38d4-03af-4b58-b131-cfb0495903ab"
    const val CLIENT_VERSION = "2.0.87.131"
    const val ORIGIN = "https://play.geforcenow.com"

    const val URL_SERVICE_URLS = "https://pcs.geforcenow.com/v1/serviceUrls"
    const val URL_DEVICE_AUTHORIZE = "https://login.nvidia.com/device/authorize"
    const val URL_TOKEN = "https://login.nvidia.com/token"
    const val URL_CLIENT_TOKEN = "https://login.nvidia.com/client_token"
    const val URL_USERINFO = "https://login.nvidia.com/userinfo"
    const val URL_PUBLIC_CATALOG =
        "https://static.nvidiagrid.net/supported-public-game-list/locales/gfnpc-en-US.json"

    fun newDeviceId(): String {
        val d = MessageDigest.getInstance("SHA-256").digest(UUID.randomUUID().toString().toByteArray())
        return d.joinToString("") { "%02x".format(it) }
    }

    fun nowMs(): Long = System.currentTimeMillis()
}

class GfnException(val code: String, message: String) : Exception(message)
