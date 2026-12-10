package com.ryzen.ryzengx.gfn

import android.content.Context
import android.view.View
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import org.webrtc.EglBase
import org.webrtc.RendererCommon
import org.webrtc.SurfaceViewRenderer

object GfnHolder { var engine: GfnEngine? = null }

private fun amountOf(level: Int) = when (level) { 1 -> 0.35f; 2 -> 0.6f; 3 -> 0.9f; else -> 0f }

class GfnVideoView(ctx: Context, messenger: BinaryMessenger, id: Int, args: Map<*, *>?) :
    PlatformView, MethodChannel.MethodCallHandler {
    private val engine = GfnHolder.engine!!
    private val renderer = SurfaceViewRenderer(ctx)
    private val drawer = SharpenDrawer(amountOf((args?.get("sharp") as? Number)?.toInt() ?: 2))
    private val channel = MethodChannel(messenger, "ryzen/gfn_view_$id")

    init {
        renderer.init(engine.egl.eglBaseContext, null, EglBase.CONFIG_PLAIN, drawer)
        renderer.setEnableHardwareScaler(true)
        renderer.setScalingType(
            if (args?.get("fill") == true) RendererCommon.ScalingType.SCALE_ASPECT_FILL
            else RendererCommon.ScalingType.SCALE_ASPECT_FIT,
        )
        engine.attachSink(renderer)
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "sharp" -> drawer.set(amountOf((call.arguments as? Number)?.toInt() ?: 0))
            "fill" -> renderer.setScalingType(
                if (call.arguments == true) RendererCommon.ScalingType.SCALE_ASPECT_FILL else RendererCommon.ScalingType.SCALE_ASPECT_FIT,
            )
        }
        result.success(null)
    }

    override fun getView(): View = renderer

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
