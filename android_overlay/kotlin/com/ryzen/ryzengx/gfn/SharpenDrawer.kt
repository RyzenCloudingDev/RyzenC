package com.ryzen.ryzengx.gfn

import org.webrtc.RendererCommon
import org.webrtc.RyzenSharpen

/**
 * Drawer de nitidez (CAS). A lógica de GL fica em org.webrtc.RyzenSharpen, porque o GlGenericDrawer
 * da biblioteca é package-private. Aqui só delegamos a interface pública GlDrawer.
 * amount: 0 desligado … 1 máximo.
 */
class SharpenDrawer private constructor(
    private val impl: RyzenSharpen,
) : RendererCommon.GlDrawer by impl.drawer {
    constructor(amount: Float) : this(RyzenSharpen(amount))

    fun set(v: Float) = impl.set(v)
}
