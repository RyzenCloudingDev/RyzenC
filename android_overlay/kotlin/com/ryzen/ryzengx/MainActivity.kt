package com.ryzen.ryzengx

import android.annotation.SuppressLint
import android.app.PictureInPictureParams
import android.bluetooth.BluetoothManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.util.Rational
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import com.ryzen.ryzengx.gfn.GfnAccounts
import com.ryzen.ryzengx.gfn.GfnEngine
import com.ryzen.ryzengx.gfn.GfnException
import com.ryzen.ryzengx.gfn.GfnHolder
import com.ryzen.ryzengx.gfn.GfnInput
import com.ryzen.ryzengx.gfn.GfnVideoViewFactory
import com.ryzen.ryzengx.gfn.StreamPrefs
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.util.concurrent.Executors

/**
 * Activity do Ryzen: ponte Flutter <-> motor GeForce NOW (Kotlin) e captura de teclado, mouse e controle
 * durante o jogo. Tudo vai direto ao servidor pelo canal de entrada do WebRTC.
 */
@SuppressLint("NewApi", "MissingPermission")
class MainActivity : FlutterActivity() {
    private val ui = Handler(Looper.getMainLooper())
    private val io = Executors.newCachedThreadPool()
    private var channel: MethodChannel? = null
    private lateinit var engine: GfnEngine

    private var streaming = false
    private var inPip = false
    private var pipRatio = Rational(16, 9)
    private var keysGate = true
    private var sens = 1f
    private var mouseAccX = 0f
    private var mouseAccY = 0f
    private var mouseButtons = 0
    private var flushPending = false

    // controle: físico + virtual (tela)
    private var hwButtons = 0
    private var hwLt = 0; private var hwRt = 0
    private var digLt = 0; private var digRt = 0 // L2/R2 digitais (controles que mandam tecla)
    private val trigRest = HashMap<Long, Float>() // repouso calibrado de cada gatilho analógico
    private var hwLx = 0; private var hwLy = 0; private var hwRx = 0; private var hwRy = 0
    private var vButtons = 0
    private var vLt = 0; private var vRt = 0
    private var vLx = 0; private var vLy = 0; private var vRx = 0; private var vRy = 0
    private val held = HashSet<Int>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        val ch = MethodChannel(messenger, "ryzen/gfn")
        channel = ch
        engine = GfnEngine(applicationContext) { name, json ->
            ui.post { ch.invokeMethod("event", mapOf("name" to name, "json" to json.toString())) }
        }
        GfnHolder.engine = engine
        val accounts = GfnAccounts(engine.auth)
        flutterEngine.platformViewsController.registry.registerViewFactory("ryzen/gfn_view", GfnVideoViewFactory(messenger))

        ch.setMethodCallHandler { call, result ->
            fun <T> async(block: () -> T) {
                io.execute {
                    try { val r = block(); ui.post { result.success(r) } }
                    catch (e: GfnException) { ui.post { result.error(e.code, e.message, null) } }
                    catch (e: Throwable) { ui.post { result.error("erro", e.message ?: e.javaClass.simpleName, null) } }
                }
            }
            when (call.method) {
                "authState" -> {
                    val s = engine.auth.session
                    result.success(JSONObject().put("loggedIn", s != null).put("name", s?.displayName ?: "").put("email", s?.email ?: "").toString())
                }
                "loginStart" -> async {
                    val c = engine.auth.loginStart()
                    JSONObject().put("userCode", c.userCode).put("verificationUri", c.verificationUri)
                        .put("verificationUriComplete", c.verificationUriComplete).put("interval", c.intervalSec)
                        .put("expiresAt", c.expiresAtMs).toString()
                }
                "loginPoll" -> async {
                    JSONObject().put("status", engine.auth.loginPoll()).put("interval", engine.auth.challengeIntervalSec).toString()
                }
                "openUrl" -> {
                    try {
                        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(call.argument<String>("url"))).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(true)
                    } catch (e: Throwable) { result.success(false) }
                }
                "regions" -> async { engine.listRegions() }
                "status" -> result.success(deviceStatus())
                "accountsList" -> async { accounts.list() }
                "accountLinkStart" -> async { accounts.startLink(call.argument<String>("provider") ?: "") }
                "accountLinkPoll" -> async { accounts.pollLink() }
                "accountSync" -> async { accounts.sync(call.argument<String>("provider") ?: "") }
                "accountUnlink" -> async { accounts.unlink(call.argument<String>("provider") ?: "") }
                "logout" -> async { engine.logout(); true }
                "start" -> {
                    val prefs = StreamPrefs(
                        call.argument<Int>("width") ?: 1920, call.argument<Int>("height") ?: 1080,
                        call.argument<Int>("fps") ?: 60, call.argument<Int>("maxKbps") ?: 30000,
                        call.argument<String>("codec") ?: "H264", call.argument<String>("language") ?: "en_US",
                        call.argument<String>("region") ?: "auto",
                    )
                    sens = (call.argument<Double>("sens") ?: 1.0).toFloat()
                    resetInput()
                    streaming = true; keysGate = true
                    pipRatio = ratioOf(prefs.width, prefs.height)
                    updatePip()
                    capture(true)
                    engine.start(call.argument<String>("appId") ?: "", call.argument<String>("title") ?: "", prefs)
                    result.success(true)
                }
                "stop" -> { stopStreaming(); result.success(true) }
                "sens" -> { sens = (call.argument<Double>("value") ?: 1.0).toFloat(); result.success(true) }
                "keysGate" -> {
                    keysGate = call.argument<Boolean>("on") == true
                    if (!keysGate) { releaseAll() }
                    capture(keysGate)
                    result.success(true)
                }
                "mouseMove" -> {
                    engine.mouseMove(call.argument<Int>("dx") ?: 0, call.argument<Int>("dy") ?: 0); result.success(true)
                }
                "mouseButton" -> {
                    engine.mouseButton(call.argument<Int>("button") ?: 1, call.argument<Boolean>("down") == true); result.success(true)
                }
                "key" -> {
                    val vk = call.argument<Int>("vk") ?: 0
                    val down = call.argument<Boolean>("down") == true
                    if (vk != 0 && keysGate) {
                        if (down) { if (held.add(vk)) engine.key(vk, 0, true) }
                        else if (held.remove(vk)) engine.key(vk, 0, false)
                    }
                    result.success(true)
                }
                "vpad" -> {
                    vButtons = call.argument<Int>("buttons") ?: 0
                    vLt = call.argument<Int>("lt") ?: 0; vRt = call.argument<Int>("rt") ?: 0
                    vLx = call.argument<Int>("lx") ?: 0; vLy = call.argument<Int>("ly") ?: 0
                    vRx = call.argument<Int>("rx") ?: 0; vRy = call.argument<Int>("ry") ?: 0
                    padFlush(); result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    // ---------- estado do aparelho (barra do topo: bateria, rede, bluetooth) ----------
    private fun deviceStatus(): String {
        val o = JSONObject()
        runCatching {
            val i = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
            val lvl = i?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
            val scale = i?.getIntExtra(BatteryManager.EXTRA_SCALE, 100) ?: 100
            val st = i?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
            o.put("battery", if (lvl >= 0 && scale > 0) lvl * 100 / scale else -1)
            o.put("charging", st == BatteryManager.BATTERY_STATUS_CHARGING || st == BatteryManager.BATTERY_STATUS_FULL)
        }
        runCatching {
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            val caps = cm.getNetworkCapabilities(cm.activeNetwork)
            o.put("net", when {
                caps == null -> "none"
                caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) || caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) -> "wifi"
                caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> "mobile"
                else -> "other"
            })
        }
        runCatching {
            val bt = (getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager).adapter
            o.put("bt", bt != null && bt.isEnabled)
        }
        return o.toString()
    }

    // ---------- ciclo ----------
    private fun stopStreaming() {
        releaseAll()
        capture(false)
        streaming = false
        updatePip()
        engine.stop()
    }

    // ---------- janela flutuante (picture-in-picture) ----------
    // Ao sair do app (Home, gesto, trocar de app) com um jogo aberto, o vídeo continua numa janela
    // flutuante e a sessão segue rodando. Fechar a janela (X) encerra o jogo.

    private fun canPip() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
        packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)

    /** O PiP só aceita proporções entre 1:2,39 e 2,39:1. */
    private fun ratioOf(w: Int, h: Int): Rational {
        if (w <= 0 || h <= 0) return Rational(16, 9)
        val r = w.toFloat() / h
        return when {
            r > 2.39f -> Rational(239, 100)
            r < 1f / 2.39f -> Rational(100, 239)
            else -> Rational(w, h)
        }
    }

    private fun pipParams(): PictureInPictureParams? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return null
        val b = PictureInPictureParams.Builder().setAspectRatio(pipRatio)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            b.setAutoEnterEnabled(streaming).setSeamlessResizeEnabled(false)
        }
        return b.build()
    }

    private fun updatePip() {
        if (!canPip()) return
        pipParams()?.let { runCatching { setPictureInPictureParams(it) } }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (streaming && canPip() && !isInPictureInPictureMode) {
            pipParams()?.let { runCatching { enterPictureInPictureMode(it) } }
        }
    }

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        inPip = isInPictureInPictureMode
        if (inPip) {
            releaseAll()
            capture(false)
        } else if (streaming && keysGate) {
            capture(true)
        }
        channel?.invokeMethod("pip", isInPictureInPictureMode)
    }

    override fun onStop() {
        super.onStop()
        // Parou com a janela flutuante e a tela ligada: o usuário fechou o PiP no X. Encerra o jogo.
        // (Com a tela apagada o jogo segue como estava.)
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        if (inPip && streaming && pm.isInteractive) {
            inPip = false
            stopStreaming()
            finishAndRemoveTask()
        }
    }

    override fun onDestroy() {
        if (::engine.isInitialized) engine.stop()
        super.onDestroy()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus && streaming && keysGate) capture(true)
    }

    private fun resetInput() {
        held.clear(); hwButtons = 0; hwLt = 0; hwRt = 0; hwLx = 0; hwLy = 0; hwRx = 0; hwRy = 0
        digLt = 0; digRt = 0; trigRest.clear()
        vButtons = 0; vLt = 0; vRt = 0; vLx = 0; vLy = 0; vRx = 0; vRy = 0; mouseButtons = 0
        mouseAccX = 0f; mouseAccY = 0f
    }

    private fun releaseAll() {
        for (vk in held.toList()) engine.key(vk, 0, false)
        held.clear()
        if (mouseButtons != 0) {
            for (b in 1..5) if ((mouseButtons and (1 shl b)) != 0) engine.mouseButton(b, false)
            mouseButtons = 0
        }
        hwButtons = 0; hwLt = 0; hwRt = 0; hwLx = 0; hwLy = 0; hwRx = 0; hwRy = 0
        digLt = 0; digRt = 0
        padFlush()
    }

    // ---------- teclado e controle ----------
    private fun isPadKey(e: KeyEvent): Boolean {
        val s = e.source
        return (s and InputDevice.SOURCE_GAMEPAD) == InputDevice.SOURCE_GAMEPAD ||
            (s and InputDevice.SOURCE_JOYSTICK) == InputDevice.SOURCE_JOYSTICK || KeyEvent.isGamepadButton(e.keyCode)
    }

    private fun isPcKey(e: KeyEvent): Boolean {
        if ((e.source and InputDevice.SOURCE_KEYBOARD) != InputDevice.SOURCE_KEYBOARD) return false
        return when (e.keyCode) {
            KeyEvent.KEYCODE_BACK, KeyEvent.KEYCODE_HOME, KeyEvent.KEYCODE_APP_SWITCH, KeyEvent.KEYCODE_POWER,
            KeyEvent.KEYCODE_VOLUME_UP, KeyEvent.KEYCODE_VOLUME_DOWN, KeyEvent.KEYCODE_VOLUME_MUTE,
            KeyEvent.KEYCODE_MENU, KeyEvent.KEYCODE_SEARCH, KeyEvent.KEYCODE_UNKNOWN -> false
            else -> true
        }
    }

    override fun dispatchKeyEvent(e: KeyEvent): Boolean {
        if (!streaming) return super.dispatchKeyEvent(e)
        val down = e.action == KeyEvent.ACTION_DOWN
        if (isPadKey(e)) {
            if (e.keyCode == KeyEvent.KEYCODE_BUTTON_MODE) {
                if (down && e.repeatCount == 0) channel?.invokeMethod("menu", null)
                return true
            }
            if (!keysGate) return super.dispatchKeyEvent(e)
            if (e.keyCode == KeyEvent.KEYCODE_BUTTON_L2 || e.keyCode == KeyEvent.KEYCODE_BUTTON_R2) {
                if (e.repeatCount == 0) {
                    val v = if (down) 255 else 0
                    if (e.keyCode == KeyEvent.KEYCODE_BUTTON_L2) digLt = v else digRt = v
                    padFlush()
                }
                return true
            }
            val bit = padBit(e.keyCode)
            if (bit == 0) return super.dispatchKeyEvent(e)
            hwButtons = if (down) hwButtons or bit else hwButtons and bit.inv()
            if (down && (hwButtons and (GfnInput.START or GfnInput.BACK)) == (GfnInput.START or GfnInput.BACK)) {
                hwButtons = 0; padFlush(); channel?.invokeMethod("menu", null); return true
            }
            padFlush()
            return true
        }
        if (!keysGate || !isPcKey(e)) return super.dispatchKeyEvent(e)
        val vk = windowsKeyCode(e.keyCode) ?: return true
        if (down) {
            if (e.repeatCount != 0 || !held.add(vk)) return true
            engine.key(vk, mods(e), true)
        } else if (e.action == KeyEvent.ACTION_UP && held.remove(vk)) {
            engine.key(vk, mods(e), false)
        }
        return true
    }

    private fun mods(e: KeyEvent): Int {
        var m = 0
        val k = e.keyCode
        if (e.isShiftPressed && k != KeyEvent.KEYCODE_SHIFT_LEFT && k != KeyEvent.KEYCODE_SHIFT_RIGHT) m = m or 1
        if (e.isCtrlPressed && k != KeyEvent.KEYCODE_CTRL_LEFT && k != KeyEvent.KEYCODE_CTRL_RIGHT) m = m or 2
        if (e.isAltPressed && k != KeyEvent.KEYCODE_ALT_LEFT && k != KeyEvent.KEYCODE_ALT_RIGHT) m = m or 4
        if (e.isMetaPressed && k != KeyEvent.KEYCODE_META_LEFT && k != KeyEvent.KEYCODE_META_RIGHT) m = m or 8
        return m
    }

    private fun padBit(code: Int): Int = when (code) {
        KeyEvent.KEYCODE_BUTTON_A -> GfnInput.A
        KeyEvent.KEYCODE_BUTTON_B -> GfnInput.B
        KeyEvent.KEYCODE_BUTTON_X -> GfnInput.X
        KeyEvent.KEYCODE_BUTTON_Y -> GfnInput.Y
        KeyEvent.KEYCODE_BUTTON_L1 -> GfnInput.LB
        KeyEvent.KEYCODE_BUTTON_R1 -> GfnInput.RB
        KeyEvent.KEYCODE_BUTTON_SELECT -> GfnInput.BACK
        KeyEvent.KEYCODE_BUTTON_START -> GfnInput.START
        KeyEvent.KEYCODE_BUTTON_THUMBL -> GfnInput.L3
        KeyEvent.KEYCODE_BUTTON_THUMBR -> GfnInput.R3
        KeyEvent.KEYCODE_DPAD_UP -> GfnInput.DPAD_UP
        KeyEvent.KEYCODE_DPAD_DOWN -> GfnInput.DPAD_DOWN
        KeyEvent.KEYCODE_DPAD_LEFT -> GfnInput.DPAD_LEFT
        KeyEvent.KEYCODE_DPAD_RIGHT -> GfnInput.DPAD_RIGHT
        else -> 0
    }

    // ---------- analógicos e mouse ----------
    override fun dispatchGenericMotionEvent(ev: MotionEvent): Boolean {
        if (streaming && keysGate) {
            if ((ev.source and InputDevice.SOURCE_CLASS_JOYSTICK) != 0 && ev.action == MotionEvent.ACTION_MOVE) { joystick(ev); return true }
            if (isMouse(ev) && mouse(ev)) return true
        }
        return super.dispatchGenericMotionEvent(ev)
    }

    private fun isMouse(ev: MotionEvent) = ev.isFromSource(InputDevice.SOURCE_MOUSE) ||
        (Build.VERSION.SDK_INT >= 26 && ev.isFromSource(InputDevice.SOURCE_MOUSE_RELATIVE))

    private fun joystick(ev: MotionEvent) {
        val dev = ev.device
        fun has(a: Int) = dev?.getMotionRange(a, ev.source) != null
        fun dz(v: Float) = if (Math.abs(v) < 0.1f) 0f else v.coerceIn(-1f, 1f)
        // Gatilho analógico -> 0..255. O repouso é o menor valor já visto naquele eixo: uns controles
        // repousam em -1, outros em 0, e o Android às vezes informa 0 antes do 1º evento real. Converter
        // pela faixa (-1..1 -> 0..1) deixava o gatilho "meio apertado" (≈127) em repouso, e o jogo clicava sozinho.
        // Zona morta de 12% para o ruído de gatilho novo/sensível não virar clique.
        fun trig(a: Int): Int {
            val d = dev ?: return 0
            val range = d.getMotionRange(a, ev.source) ?: return 0
            val v = ev.getAxisValue(a)
            val key = (d.id.toLong() shl 8) or a.toLong()
            val rest = minOf(trigRest[key] ?: v, v)
            trigRest[key] = rest
            val span = range.max - rest
            if (span < 0.2f) return 0
            val n = ((v - rest) / span).coerceIn(0f, 1f)
            if (n < 0.12f) return 0
            return (((n - 0.12f) / 0.88f) * 255f).toInt().coerceIn(0, 255)
        }
        hwLx = (dz(ev.getAxisValue(MotionEvent.AXIS_X)) * 32767).toInt()
        hwLy = (-dz(ev.getAxisValue(MotionEvent.AXIS_Y)) * 32767).toInt() // XInput: cima positivo
        val newStyle = has(MotionEvent.AXIS_LTRIGGER) || has(MotionEvent.AXIS_RTRIGGER) || has(MotionEvent.AXIS_BRAKE) || has(MotionEvent.AXIS_GAS)
        if (newStyle) {
            hwRx = (dz(ev.getAxisValue(MotionEvent.AXIS_Z)) * 32767).toInt()
            hwRy = (-dz(ev.getAxisValue(MotionEvent.AXIS_RZ)) * 32767).toInt()
            hwLt = maxOf(trig(MotionEvent.AXIS_LTRIGGER), trig(MotionEvent.AXIS_BRAKE))
            hwRt = maxOf(trig(MotionEvent.AXIS_RTRIGGER), trig(MotionEvent.AXIS_GAS))
        } else {
            val rx = has(MotionEvent.AXIS_RX) && has(MotionEvent.AXIS_RY)
            hwRx = (dz(ev.getAxisValue(if (rx) MotionEvent.AXIS_RX else MotionEvent.AXIS_Z)) * 32767).toInt()
            hwRy = (-dz(ev.getAxisValue(if (rx) MotionEvent.AXIS_RY else MotionEvent.AXIS_RZ)) * 32767).toInt()
        }
        val hx = ev.getAxisValue(MotionEvent.AXIS_HAT_X); val hy = ev.getAxisValue(MotionEvent.AXIS_HAT_Y)
        var b = hwButtons and (GfnInput.DPAD_UP or GfnInput.DPAD_DOWN or GfnInput.DPAD_LEFT or GfnInput.DPAD_RIGHT).inv()
        if (hy < -0.5f) b = b or GfnInput.DPAD_UP
        if (hy > 0.5f) b = b or GfnInput.DPAD_DOWN
        if (hx < -0.5f) b = b or GfnInput.DPAD_LEFT
        if (hx > 0.5f) b = b or GfnInput.DPAD_RIGHT
        hwButtons = b
        padFlush()
    }

    private fun padFlush() {
        if (!streaming) return
        fun pick(a: Int, b: Int) = if (a != 0) a else b
        engine.pad(
            hwButtons or vButtons, maxOf(hwLt, digLt, vLt), maxOf(hwRt, digRt, vRt),
            pick(hwLx, vLx), pick(hwLy, vLy), pick(hwRx, vRx), pick(hwRy, vRy),
        )
    }

    private val flush = Runnable {
        flushPending = false
        val ix = mouseAccX.toInt(); val iy = mouseAccY.toInt()
        if (ix != 0 || iy != 0) { mouseAccX -= ix; mouseAccY -= iy; engine.mouseMove(ix, iy) }
    }

    private fun mouse(ev: MotionEvent): Boolean {
        when (ev.actionMasked) {
            MotionEvent.ACTION_MOVE, MotionEvent.ACTION_HOVER_MOVE -> {
                val relative = Build.VERSION.SDK_INT >= 26 && ev.isFromSource(InputDevice.SOURCE_MOUSE_RELATIVE)
                if (!relative) return false
                var dx = 0f; var dy = 0f
                for (h in 0..ev.historySize) {
                    dx += if (h < ev.historySize) ev.getHistoricalX(h) else ev.x
                    dy += if (h < ev.historySize) ev.getHistoricalY(h) else ev.y
                }
                mouseAccX += dx * sens; mouseAccY += dy * sens
                if (!flushPending) { flushPending = true; ui.postDelayed(flush, 4) }
            }
            MotionEvent.ACTION_DOWN, MotionEvent.ACTION_UP, MotionEvent.ACTION_BUTTON_PRESS, MotionEvent.ACTION_BUTTON_RELEASE -> {
                val b = ev.buttonState
                fun edge(mask: Int, id: Int) {
                    val now = (b and mask) != 0; val was = (mouseButtons and (1 shl id)) != 0
                    if (now != was) { engine.mouseButton(id, now); mouseButtons = if (now) mouseButtons or (1 shl id) else mouseButtons and (1 shl id).inv() }
                }
                edge(MotionEvent.BUTTON_PRIMARY, 1); edge(MotionEvent.BUTTON_TERTIARY, 2); edge(MotionEvent.BUTTON_SECONDARY, 3)
                edge(MotionEvent.BUTTON_BACK, 4); edge(MotionEvent.BUTTON_FORWARD, 5)
            }
            MotionEvent.ACTION_SCROLL -> {
                // Windows: 120 por "clique"; para baixo = negativo
                engine.wheel((ev.getAxisValue(MotionEvent.AXIS_HSCROLL) * 120).toInt(), (ev.getAxisValue(MotionEvent.AXIS_VSCROLL) * 120).toInt())
            }
        }
        return true
    }

    private fun findFlutterView(v: View?): FlutterView? {
        if (v is FlutterView) return v
        if (v is ViewGroup) for (i in 0 until v.childCount) findFlutterView(v.getChildAt(i))?.let { return it }
        return null
    }

    /** Captura do mouse: some o ponteiro e chega só o deslocamento (Android 8+). */
    private fun capture(on: Boolean) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        ui.post {
            val t = findFlutterView(window.decorView) ?: return@post
            if (on && streaming && keysGate) {
                t.setOnCapturedPointerListener { _, ev -> mouse(ev); true }
                t.requestFocus(); t.requestPointerCapture()
            } else {
                t.setOnCapturedPointerListener(null)
                if (t.hasPointerCapture()) t.releasePointerCapture()
            }
        }
    }

    // códigos de tecla do Windows (virtual-key)
    private fun windowsKeyCode(code: Int): Int? = when (code) {
        in KeyEvent.KEYCODE_A..KeyEvent.KEYCODE_Z -> 65 + code - KeyEvent.KEYCODE_A
        in KeyEvent.KEYCODE_0..KeyEvent.KEYCODE_9 -> 48 + code - KeyEvent.KEYCODE_0
        in KeyEvent.KEYCODE_F1..KeyEvent.KEYCODE_F12 -> 112 + code - KeyEvent.KEYCODE_F1
        in KeyEvent.KEYCODE_NUMPAD_0..KeyEvent.KEYCODE_NUMPAD_9 -> 96 + code - KeyEvent.KEYCODE_NUMPAD_0
        KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> 13
        KeyEvent.KEYCODE_ESCAPE -> 27
        KeyEvent.KEYCODE_SPACE -> 32
        KeyEvent.KEYCODE_TAB -> 9
        KeyEvent.KEYCODE_DEL -> 8
        KeyEvent.KEYCODE_FORWARD_DEL -> 46
        KeyEvent.KEYCODE_SHIFT_LEFT, KeyEvent.KEYCODE_SHIFT_RIGHT -> 16
        KeyEvent.KEYCODE_CTRL_LEFT, KeyEvent.KEYCODE_CTRL_RIGHT -> 17
        KeyEvent.KEYCODE_ALT_LEFT, KeyEvent.KEYCODE_ALT_RIGHT -> 18
        KeyEvent.KEYCODE_DPAD_LEFT -> 37
        KeyEvent.KEYCODE_DPAD_UP -> 38
        KeyEvent.KEYCODE_DPAD_RIGHT -> 39
        KeyEvent.KEYCODE_DPAD_DOWN -> 40
        KeyEvent.KEYCODE_PAGE_UP -> 33
        KeyEvent.KEYCODE_PAGE_DOWN -> 34
        KeyEvent.KEYCODE_MOVE_HOME -> 36
        KeyEvent.KEYCODE_MOVE_END -> 35
        KeyEvent.KEYCODE_INSERT -> 45
        KeyEvent.KEYCODE_CAPS_LOCK -> 20
        KeyEvent.KEYCODE_COMMA -> 188
        KeyEvent.KEYCODE_PERIOD -> 190
        KeyEvent.KEYCODE_SLASH -> 191
        KeyEvent.KEYCODE_SEMICOLON -> 186
        KeyEvent.KEYCODE_APOSTROPHE -> 222
        KeyEvent.KEYCODE_LEFT_BRACKET -> 219
        KeyEvent.KEYCODE_RIGHT_BRACKET -> 221
        KeyEvent.KEYCODE_BACKSLASH -> 220
        KeyEvent.KEYCODE_MINUS -> 189
        KeyEvent.KEYCODE_EQUALS -> 187
        KeyEvent.KEYCODE_GRAVE -> 192
        else -> null
    }
}
