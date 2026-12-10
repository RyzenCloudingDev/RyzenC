package com.ryzen.ryzengx.gfn

import android.content.Context
import android.graphics.Color
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import org.webrtc.EglBase
import org.webrtc.RendererCommon
import org.webrtc.SurfaceViewRenderer
import kotlin.math.roundToInt

object GfnHolder { var engine: GfnEngine? = null }

private fun amountOf(level: Int) = when (level) { 1 -> 0.35f; 2 -> 0.6f; 3 -> 0.9f; else -> 0f }

/**
 * Vídeo do jogo. O Flutter força a view nativa a ocupar a tela inteira, e nesse caso o
 * SurfaceViewRenderer ignora o SCALE_ASPECT_FIT: o EglRenderer recorta o quadro para a proporção
 * da view, e o jogo aparece ampliado. Por isso o renderer fica dentro de um FrameLayout preto e
 * nós mesmos damos a ele o tamanho certo:
 *  - preencher desligado: retângulo centralizado com a proporção do stream (barras pretas, sem corte);
 *  - preencher ligado: tela inteira, recortando as bordas sem esticar.
 */
class GfnVideoView(ctx: Context, messenger: BinaryMessenger, id: Int, args: Map<*, *>?) :
    PlatformView, MethodChannel.MethodCallHandler, RendererCommon.RendererEvents {
    private val engine = GfnHolder.engine!!
    private val container = FrameLayout(ctx).apply { setBackgroundColor(Color.BLACK) }
    private val renderer = SurfaceViewRenderer(ctx)
    private val drawer = SharpenDrawer(amountOf((args?.get("sharp") as? Number)?.toInt() ?: 2))
    private val channel = MethodChannel(messenger, "ryzen/gfn_view_$id")

    private var fill = args?.get("fill") == true
    private var frameW = 0
    private var frameH = 0

    init {
        renderer.init(engine.egl.eglBaseContext, this, EglBase.CONFIG_PLAIN, drawer)
        renderer.setEnableHardwareScaler(true)
        renderer.setScalingType(RendererCommon.ScalingType.SCALE_ASPECT_FIT)
        container.addView(
            renderer,
            FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT, Gravity.CENTER),
        )
        container.addOnLayoutChangeListener { _, l, t, r, b, oldL, oldT, oldR, oldB ->
            if (r - l != oldR - oldL || b - t != oldB - oldT) container.post { applyLayout() }
        }
        engine.attachSink(renderer)
        channel.setMethodCallHandler(this)
    }

    // Chamado na thread de render quando o stream muda de resolução (inclusive no 1º quadro).
    override fun onFrameResolutionChanged(videoWidth: Int, videoHeight: Int, rotation: Int) {
        val (w, h) = if (rotation % 180 == 0) videoWidth to videoHeight else videoHeight to videoWidth
        container.post {
            frameW = w
            frameH = h
            applyLayout()
        }
    }

    override fun onFirstFrameRendered() {}

    private fun applyLayout() {
        val cw = container.width
        val ch = container.height
        val match = ViewGroup.LayoutParams.MATCH_PARENT
        val (w, h) = if (fill || frameW <= 0 || frameH <= 0 || cw <= 0 || ch <= 0) {
            match to match
        } else {
            val frameAspect = frameW.toFloat() / frameH
            val viewAspect = cw.toFloat() / ch
            if (frameAspect > viewAspect) cw to (cw / frameAspect).roundToInt()
            else (ch * frameAspect).roundToInt() to ch
        }
        val lp = renderer.layoutParams as FrameLayout.LayoutParams
        if (lp.width != w || lp.height != h) {
            lp.width = w
            lp.height = h
            lp.gravity = Gravity.CENTER
            renderer.layoutParams = lp
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "sharp" -> drawer.set(amountOf((call.arguments as? Number)?.toInt() ?: 0))
            "fill" -> {
                fill = call.arguments == true
                applyLayout()
            }
        }
        result.success(null)
    }

    override fun getView(): View = container

    override fun dispose() {
        channel.setMethodCallHandler(null)
        engine.attachSink(null)
        renderer.release()
    }
}

class GfnVideoViewFactory(private val messenger: BinaryMessenger) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView =
        GfnVideoView(context, messenger, viewId, args as? Map<*, *>)
}
