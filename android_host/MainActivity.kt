package com.ryzen.ryzengx

import android.annotation.TargetApi
import android.content.Context
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.webkit.WebView
import com.xstreaming.RyzenEngine
import com.xstreaming.RyzenNativeView
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

// Activity do Ryzen dentro do app hospedeiro (XStreaming). Duas partes:
// 1) WebView (modos Celular e Controle, e apps): captura nativa do mouse para o site do xCloud.
// 2) Motor (modo PC): a sessão roda no motor do XStreaming e o vídeo numa view nativa. Teclado e mouse
//    físicos vão DIRETO ao motor pelos relatórios de mouse e teclado do protocolo do xCloud (teclas em
//    códigos do Windows), e o controle vai como gamepad. Nada passa pelo site.
// Captura nativa do mouse para o WebView do jogo (Android 8+).
// Com a captura ativa o ponteiro some, não bate mais na borda da tela e o Android entrega só o movimento
// relativo. Mandamos esse movimento (e botões/rolagem) para o JavaScript da página, que o transforma em
// eventos de mouse para o jogo (ver assets/js/ryzen_stream.js: __ryzenRel, __ryzenBtn, __ryzenWheel).
class MainActivity : FlutterActivity() {
    private var web: WebView? = null
    private var accX = 0f
    private var accY = 0f
    private var flushPending = false
    private var lastButtons = 0
    private var keySim = false   // false: entrega a tecla REAL ao WebView; true: simula por JavaScript
    private var captureActive = false // captura de ponteiro realmente ligada (não basta web != null)
    private var keysGate = true  // false = menu do app aberto: teclas seguem o fluxo normal (Flutter)
    private val ui = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null

    // ---- modo PC (motor) ----
    private var engineMode = false   // sessão do motor aberta
    private var engineMkb = false    // jogo aceita mouse e teclado (relatórios MKB); senão vira controle
    private var engineSens = 1f      // multiplicador do mouse
    private var engineView: View? = null
    private var mkbAccX = 0f
    private var mkbAccY = 0f
    private var mkbButtons = 0
    private var mkbFlushPending = false
    private val heldKeys = mutableSetOf<Int>()          // teclas (código Windows) pressionadas no jogo
    private val padKeys = DoubleArray(17)              // botões do controle físico
    private val padHat = DoubleArray(17)               // direcional (hat) e gatilhos analógicos
    private val padAxes = DoubleArray(4)               // analógicos do controle físico
    private val kbBtn = DoubleArray(17)                // teclado como controle (jogos sem MKB)
    private val kbAxes = DoubleArray(4)
    private val mouseBtn = DoubleArray(2)              // mouse como gatilhos (jogos sem MKB)
    private val mouseLook = DoubleArray(2)             // mouse como analógico direito (jogos sem MKB)
    private var lookWindow = 0L
    private val lookReset = Runnable { mouseLook.fill(0.0); padFlush() }

    // Cada modo do site (PC / Celular / Controle) usa uma pasta de dados do WebView própria: login, cookies, localStorage
    // e as preferências que o site guarda (como "mouse e teclado ligado") não se misturam entre os modos.
    // Tem que ser definido ANTES de existir qualquer WebView no processo; por isso trocar de modo fecha o app.
    override fun onCreate(savedInstanceState: Bundle?) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            try {
                val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                // gameMode: 0 PC, 1 Celular, 2 Controle (o Flutter grava int como Long). Sem ele, usa o antigo desktopUa.
                var mode = -1L
                try { mode = prefs.getLong("flutter.gameMode", -1L) } catch (e: Throwable) {}
                if (mode < 0L) mode = if (prefs.getBoolean("flutter.desktopUa", true)) 0L else 1L
                WebView.setDataDirectorySuffix(when (mode) { 1L -> "celular"; 2L -> "controle"; else -> "pc" })
            } catch (e: Throwable) {
                // já havia WebView neste processo ou formato inesperado: segue com a pasta padrão
            }
        }
        super.onCreate(savedInstanceState)
    }

    // Teclado físico com o mouse capturado (jogo aberto): o Flutter/WebView não entrega as teclas ao site do jogo,
    // então mandamos cada tecla para o JavaScript (window.__ryzenKey), que cria os eventos de teclado.
    // Botões de controle, voltar, volume etc. continuam normais.
    // Só intercepta quando a captura está ativa E o menu do app está fechado (keysGate): antes disso o teclado
    // era engolido mesmo com a interface do app na frente, e uma tecla solta no menu "matava" o teclado do jogo.
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (engineMode) {
            val r = engineKey(event)
            if (r != null) return r
            return super.dispatchKeyEvent(event)
        }
        if (!captureActive || !keysGate || !isPcKey(event)) {
            return super.dispatchKeyEvent(event)
        }
        val w = ensureWeb() ?: return super.dispatchKeyEvent(event)
        if (!keySim) {
            // tecla real: vai direto ao WebView (sem passar pelo Flutter) e chega ao site como tecla de verdade
            if (!w.hasFocus()) w.requestFocus()
            w.dispatchKeyEvent(event)
        } else if (event.action == KeyEvent.ACTION_DOWN || event.action == KeyEvent.ACTION_UP) {
            val down = event.action == KeyEvent.ACTION_DOWN
            val rep = event.repeatCount > 0
            w.evaluateJavascript(
                "window.__ryzenKey&&window.__ryzenKey($down,${event.keyCode},${event.metaState},$rep)", null)
        }
        return true
    }

    // O WebView pode ser recriado pelo Flutter (rotação, mudança de config, rebuild da platform view).
    // Se `web` aponta para uma view morta, as teclas e o mouse morrem juntos — procure de novo e refaça a captura.
    private fun ensureWeb(): WebView? {
        val w = web
        if (w != null && w.isAttachedToWindow) return w
        val nw = findWebView(window.decorView)
        if (nw == null) {
            web = null
            return null
        }
        web = nw
        nw.isFocusable = true
        nw.isFocusableInTouchMode = true
        nw.requestFocus()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            nw.setOnCapturedPointerListener { _, event -> onCaptured(event) }
            if (captureActive) {
                try { nw.requestPointerCapture() } catch (e: Throwable) {}
            }
        }
        return nw
    }

    // Ao voltar o foco para a janela (notificação, diálogo do sistema, permission prompt),
    // o WebView pode ter perdido o input connection — sem isso o teclado morre até reiniciar.
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus && engineMode && keysGate) engineCapture(true)
        if (hasFocus && captureActive) {
            val w = web
            if (w != null && w.isAttachedToWindow) w.requestFocus()
        }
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

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // --- motor do XStreaming (modo PC) ---
        val eng = MethodChannel(messenger, "ryzen/engine")
        RyzenEngine.start(application)
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "ryzen/native_view", com.xstreaming.RyzenNativeViewFactory(messenger))
        RyzenEngine.setEvents { name, json ->
            runOnUiThread { eng.invokeMethod("event", mapOf("name" to name, "json" to json)) }
        }
        eng.setMethodCallHandler { call, result ->
            if (call.method == "call") {
                RyzenEngine.call(call.argument<String>("cmd")!!, call.argument<String>("args")) { ok, json ->
                    runOnUiThread {
                        if (ok) result.success(json) else result.error("engine", json, null)
                    }
                }
            } else result.notImplemented()
        }

        // --- navegador com o motor do Firefox (GeckoView): sites que exigem memória isolada ---
        // Pelo nome da classe, para compilar mesmo com a etapa 04_gecko desligada (aí devolve false).
        MethodChannel(messenger, "ryzen/gecko").setMethodCallHandler { call, result ->
            if (call.method == "open") {
                try {
                    Class.forName("org.mozilla.geckoview.GeckoRuntime")
                    val intent = android.content.Intent(this, Class.forName("com.xstreaming.RyzenGeckoActivity"))
                    intent.putExtra("url", call.argument<String>("url"))
                    intent.putExtra("desktop", call.argument<Boolean>("desktop") != false)
                    startActivity(intent)
                    result.success(true)
                } catch (t: Throwable) {
                    result.success(false)
                }
            } else result.notImplemented()
        }

        val ch = MethodChannel(messenger, "ryzengx/pointer")
        channel = ch
        ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    // sessão do motor: {on, mkb, sens}
                    "engine" -> {
                        val on = call.argument<Boolean>("on") == true
                        if (on) {
                            engineMkb = call.argument<Boolean>("mkb") == true
                            engineSens = (call.argument<Double>("sens") ?: 1.0).toFloat()
                            engineMode = true
                            keysGate = true
                            heldKeys.clear()
                            padReset()
                            engineCapture(true)
                        } else engineStop()
                        result.success(true)
                    }
                    "engineSens" -> {
                        engineSens = ((call.arguments as? Double) ?: 1.0).toFloat()
                        result.success(true)
                    }
                    "capture" -> result.success(startCapture())
                    "keyMode" -> {
                        keySim = call.arguments == true
                        result.success(true)
                    }
                    "keysGate" -> {
                        keysGate = call.arguments == true
                        if (engineMode) {
                            if (!keysGate) {
                                // menu aberto: solta tudo no jogo e devolve o ponteiro
                                releaseKeys(); flushMkb(); padReset()
                                if (mkbButtons != 0) { mkbButtons = 0; sendMouse(0, 0, 0, 0, 0) }
                            }
                            engineCapture(keysGate)
                        }
                        result.success(true)
                    }
                    "release" -> {
                        stopCapture()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun findWebView(v: View?): WebView? {
        if (v == null) return null
        if (v is WebView) return v
        if (v is ViewGroup) {
            for (i in 0 until v.childCount) {
                val r = findWebView(v.getChildAt(i))
                if (r != null) return r
            }
        }
        return null
    }

    @TargetApi(Build.VERSION_CODES.O)
    private fun startCapture(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        val w = findWebView(window.decorView) ?: return false
        web = w
        accX = 0f
        accY = 0f
        lastButtons = 0
        captureActive = true
        keysGate = true // nova sessão: teclado liberado para o jogo (menu sempre abre fechado)
        w.isFocusable = true
        w.isFocusableInTouchMode = true
        w.requestFocus()
        w.setOnCapturedPointerListener { _, event -> onCaptured(event) }
        w.requestPointerCapture()
        return true
    }

    @TargetApi(Build.VERSION_CODES.O)
    private fun stopCapture() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        captureActive = false
        val w = web ?: return
        // solta no jogo qualquer tecla que tenha ficado pressionada (keyup perdido = tecla travada)
        try { w.evaluateJavascript("window.__ryzenKeysRelease&&window.__ryzenKeysRelease()", null) } catch (e: Throwable) {}
        w.releasePointerCapture()
        w.setOnCapturedPointerListener(null)
        web = null
    }

    @TargetApi(Build.VERSION_CODES.O)
    private fun onCaptured(e: MotionEvent): Boolean {
        val w = web ?: return false
        val now = e.buttonState
        val diff = now xor lastButtons
        if (diff != 0) {
            if ((diff and MotionEvent.BUTTON_PRIMARY) != 0) sendButton(w, 0, (now and MotionEvent.BUTTON_PRIMARY) != 0)
            if ((diff and MotionEvent.BUTTON_TERTIARY) != 0) sendButton(w, 1, (now and MotionEvent.BUTTON_TERTIARY) != 0)
            if ((diff and MotionEvent.BUTTON_SECONDARY) != 0) sendButton(w, 2, (now and MotionEvent.BUTTON_SECONDARY) != 0)
            lastButtons = now
        }
        if (e.actionMasked == MotionEvent.ACTION_SCROLL) {
            val v = e.getAxisValue(MotionEvent.AXIS_VSCROLL)
            if (v != 0f) {
                val d = -v * 100f
                w.evaluateJavascript("window.__ryzenWheel&&window.__ryzenWheel($d)", null)
            }
        } else {
            accX += e.x
            accY += e.y
            if (!flushPending) {
                flushPending = true
                ui.postDelayed({ flush() }, 8)
            }
        }
        return true
    }

    private fun flush() {
        flushPending = false
        val w = web ?: return
        val dx = accX
        val dy = accY
        accX = 0f
        accY = 0f
        if (dx != 0f || dy != 0f) {
            w.evaluateJavascript("window.__ryzenRel&&window.__ryzenRel($dx,$dy)", null)
        }
    }

    private fun sendButton(w: WebView, button: Int, down: Boolean) {
        w.evaluateJavascript("window.__ryzenBtn&&window.__ryzenBtn($button,$down)", null)
    }

    // ======================= MODO PC: MOTOR =======================

    override fun dispatchGenericMotionEvent(ev: MotionEvent): Boolean {
        if (engineMode && keysGate && (ev.source and InputDevice.SOURCE_CLASS_JOYSTICK) != 0 &&
            ev.action == MotionEvent.ACTION_MOVE) {
            joystick(ev)
            return true
        }
        if (engineMode && keysGate && isMouse(ev)) {
            if (engineMouse(ev)) return true
        }
        return super.dispatchGenericMotionEvent(ev)
    }

    private fun isMouse(ev: MotionEvent) = ev.isFromSource(InputDevice.SOURCE_MOUSE) ||
        (Build.VERSION.SDK_INT >= 26 && ev.isFromSource(InputDevice.SOURCE_MOUSE_RELATIVE))

    private fun isPadKey(e: KeyEvent): Boolean {
        val s = e.source
        if ((s and InputDevice.SOURCE_GAMEPAD) == InputDevice.SOURCE_GAMEPAD ||
            (s and InputDevice.SOURCE_JOYSTICK) == InputDevice.SOURCE_JOYSTICK) return true
        return KeyEvent.isGamepadButton(e.keyCode)
    }

    /** null = segue o fluxo normal (Flutter); true = consumido. */
    private fun engineKey(e: KeyEvent): Boolean? {
        val down = e.action == KeyEvent.ACTION_DOWN
        if (isPadKey(e)) {
            // Home do controle (ou Select+Start): abre/fecha o menu do app
            if (e.keyCode == KeyEvent.KEYCODE_BUTTON_MODE) {
                if (down && e.repeatCount == 0) channel?.invokeMethod("menu", null)
                return true
            }
            if (!keysGate) return null // menu aberto: o controle navega no menu do app
            val i = padIndex(e.keyCode)
            if (i < 0) return null
            padKeys[i] = if (down) 1.0 else 0.0
            if (down && padKeys[8] > 0 && padKeys[9] > 0) {
                padKeys.fill(0.0); padFlush()
                channel?.invokeMethod("menu", null)
                return true
            }
            padFlush()
            return true
        }
        if (!keysGate || !isPcKey(e)) return null
        if (engineMkb) {
            val code = windowsKeyCode(e.keyCode) ?: return true
            if (down) {
                if (e.repeatCount != 0 || !heldKeys.add(code)) return true
                sendKey(true, code, e.keyCode)
            } else if (e.action == KeyEvent.ACTION_UP && heldKeys.remove(code)) {
                sendKey(false, code, e.keyCode)
            }
            return true
        }
        // jogo sem mouse e teclado: o teclado vira um controle (WASD, espaço, setas...)
        kbAsPad(e.keyCode, down)
        return true
    }

    private fun sendKey(pressed: Boolean, code: Int, android: Int) {
        val o = JSONObject().put("pressed", pressed).put("keyCode", code).put("key", android.toString())
        RyzenEngine.call("nativeKeyboard", o.toString()) { _, _ -> }
    }

    private fun releaseKeys() {
        for (c in heldKeys.toList()) sendKey(false, c, 0)
        heldKeys.clear()
    }

    private fun sendMouse(x: Int, y: Int, wx: Int, wy: Int, buttons: Int) {
        // No protocolo do xCloud, Relative = 0 é movimento relativo (deslocamento).
        val o = JSONObject().put("X", x).put("Y", y).put("WheelX", wx).put("WheelY", wy)
            .put("Buttons", buttons and 0x1f).put("Relative", 0)
        RyzenEngine.call("nativeMouse", o.toString()) { _, _ -> }
    }

    private val mkbFlush = Runnable { flushMkb() }

    private fun flushMkb() {
        ui.removeCallbacks(mkbFlush)
        mkbFlushPending = false
        val ix = mkbAccX.toInt()
        val iy = mkbAccY.toInt()
        if (ix == 0 && iy == 0) return
        mkbAccX -= ix; mkbAccY -= iy
        sendMouse(ix, iy, 0, 0, mkbButtons)
    }

    private fun engineMouse(ev: MotionEvent): Boolean {
        when (ev.actionMasked) {
            MotionEvent.ACTION_MOVE, MotionEvent.ACTION_HOVER_MOVE -> {
                var dx = 0f
                var dy = 0f
                val relative = Build.VERSION.SDK_INT >= 26 && ev.isFromSource(InputDevice.SOURCE_MOUSE_RELATIVE)
                if (!relative) return false // sem captura não há deslocamento confiável
                for (h in 0..ev.historySize) {
                    dx += if (h < ev.historySize) ev.getHistoricalX(h) else ev.x
                    dy += if (h < ev.historySize) ev.getHistoricalY(h) else ev.y
                }
                if (engineMkb) {
                    mkbButtons = ev.buttonState
                    mkbAccX += dx * engineSens
                    mkbAccY += dy * engineSens
                    if (!mkbFlushPending) { mkbFlushPending = true; ui.postDelayed(mkbFlush, 4) }
                } else if (dx != 0f || dy != 0f) {
                    val now = System.currentTimeMillis()
                    if (now - lookWindow > 16) { mouseLook.fill(0.0); lookWindow = now }
                    mouseLook[0] = (mouseLook[0] + dx / 18.0 * engineSens).coerceIn(-1.0, 1.0)
                    mouseLook[1] = (mouseLook[1] + dy / 18.0 * engineSens).coerceIn(-1.0, 1.0)
                    ui.removeCallbacks(lookReset)
                    ui.postDelayed(lookReset, 24)
                    padFlush()
                }
            }
            MotionEvent.ACTION_DOWN, MotionEvent.ACTION_UP,
            MotionEvent.ACTION_BUTTON_PRESS, MotionEvent.ACTION_BUTTON_RELEASE -> {
                val b = ev.buttonState
                if (engineMkb) {
                    flushMkb()
                    mkbButtons = b
                    sendMouse(0, 0, 0, 0, b)
                } else {
                    mouseBtn[0] = if ((b and MotionEvent.BUTTON_PRIMARY) != 0) 1.0 else 0.0
                    mouseBtn[1] = if ((b and MotionEvent.BUTTON_SECONDARY) != 0) 1.0 else 0.0
                    padFlush()
                }
            }
            MotionEvent.ACTION_SCROLL -> {
                if (engineMkb) {
                    flushMkb()
                    sendMouse(0, 0, (ev.getAxisValue(MotionEvent.AXIS_HSCROLL) * 120).toInt(),
                        (ev.getAxisValue(MotionEvent.AXIS_VSCROLL) * 120).toInt(), ev.buttonState)
                }
            }
        }
        return true
    }

    private fun joystick(ev: MotionEvent) {
        val dev = ev.device
        fun has(axis: Int) = dev?.getMotionRange(axis, ev.source) != null
        fun dz(v: Float) = if (Math.abs(v) < 0.1f) 0.0 else v.toDouble().coerceIn(-1.0, 1.0)
        fun trig(axis: Int): Double {
            val v = ev.getAxisValue(axis)
            val min = dev?.getMotionRange(axis, ev.source)?.min ?: 0f
            return (if (min < 0f) (v + 1f) / 2f else v).toDouble().coerceIn(0.0, 1.0)
        }
        padAxes[0] = dz(ev.getAxisValue(MotionEvent.AXIS_X))
        padAxes[1] = dz(ev.getAxisValue(MotionEvent.AXIS_Y))
        val newStyle = has(MotionEvent.AXIS_LTRIGGER) || has(MotionEvent.AXIS_RTRIGGER) ||
            has(MotionEvent.AXIS_BRAKE) || has(MotionEvent.AXIS_GAS)
        if (newStyle) {
            padAxes[2] = dz(ev.getAxisValue(MotionEvent.AXIS_Z))
            padAxes[3] = dz(ev.getAxisValue(MotionEvent.AXIS_RZ))
            padHat[6] = maxOf(if (has(MotionEvent.AXIS_LTRIGGER)) trig(MotionEvent.AXIS_LTRIGGER) else 0.0,
                if (has(MotionEvent.AXIS_BRAKE)) trig(MotionEvent.AXIS_BRAKE) else 0.0)
            padHat[7] = maxOf(if (has(MotionEvent.AXIS_RTRIGGER)) trig(MotionEvent.AXIS_RTRIGGER) else 0.0,
                if (has(MotionEvent.AXIS_GAS)) trig(MotionEvent.AXIS_GAS) else 0.0)
        } else {
            val useRx = has(MotionEvent.AXIS_RX) && has(MotionEvent.AXIS_RY)
            padAxes[2] = dz(ev.getAxisValue(if (useRx) MotionEvent.AXIS_RX else MotionEvent.AXIS_Z))
            padAxes[3] = dz(ev.getAxisValue(if (useRx) MotionEvent.AXIS_RY else MotionEvent.AXIS_RZ))
        }
        val hx = ev.getAxisValue(MotionEvent.AXIS_HAT_X)
        val hy = ev.getAxisValue(MotionEvent.AXIS_HAT_Y)
        padHat[12] = if (hy < -0.5f) 1.0 else 0.0
        padHat[13] = if (hy > 0.5f) 1.0 else 0.0
        padHat[14] = if (hx < -0.5f) 1.0 else 0.0
        padHat[15] = if (hx > 0.5f) 1.0 else 0.0
        padFlush()
    }

    private fun padIndex(code: Int): Int = when (code) {
        KeyEvent.KEYCODE_BUTTON_A -> 0
        KeyEvent.KEYCODE_BUTTON_B -> 1
        KeyEvent.KEYCODE_BUTTON_X -> 2
        KeyEvent.KEYCODE_BUTTON_Y -> 3
        KeyEvent.KEYCODE_BUTTON_L1 -> 4
        KeyEvent.KEYCODE_BUTTON_R1 -> 5
        KeyEvent.KEYCODE_BUTTON_L2 -> 6
        KeyEvent.KEYCODE_BUTTON_R2 -> 7
        KeyEvent.KEYCODE_BUTTON_SELECT -> 8
        KeyEvent.KEYCODE_BUTTON_START -> 9
        KeyEvent.KEYCODE_BUTTON_THUMBL -> 10
        KeyEvent.KEYCODE_BUTTON_THUMBR -> 11
        KeyEvent.KEYCODE_DPAD_UP -> 12
        KeyEvent.KEYCODE_DPAD_DOWN -> 13
        KeyEvent.KEYCODE_DPAD_LEFT -> 14
        KeyEvent.KEYCODE_DPAD_RIGHT -> 15
        else -> -1
    }

    /** Teclado como controle (só em jogos que não aceitam mouse e teclado). */
    private fun kbAsPad(code: Int, down: Boolean) {
        val v = if (down) 1.0 else 0.0
        when (code) {
            KeyEvent.KEYCODE_W -> kbAxes[1] = if (down) -1.0 else 0.0
            KeyEvent.KEYCODE_S -> kbAxes[1] = if (down) 1.0 else 0.0
            KeyEvent.KEYCODE_A -> kbAxes[0] = if (down) -1.0 else 0.0
            KeyEvent.KEYCODE_D -> kbAxes[0] = if (down) 1.0 else 0.0
            KeyEvent.KEYCODE_SPACE -> kbBtn[0] = v
            KeyEvent.KEYCODE_C, KeyEvent.KEYCODE_CTRL_LEFT -> kbBtn[1] = v
            KeyEvent.KEYCODE_R -> kbBtn[2] = v
            KeyEvent.KEYCODE_E -> kbBtn[3] = v
            KeyEvent.KEYCODE_Q -> kbBtn[4] = v
            KeyEvent.KEYCODE_F -> kbBtn[5] = v
            KeyEvent.KEYCODE_TAB -> kbBtn[8] = v
            KeyEvent.KEYCODE_ESCAPE, KeyEvent.KEYCODE_ENTER -> kbBtn[9] = v
            KeyEvent.KEYCODE_SHIFT_LEFT -> kbBtn[10] = v
            KeyEvent.KEYCODE_V -> kbBtn[11] = v
            KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_1 -> kbBtn[12] = v
            KeyEvent.KEYCODE_DPAD_DOWN, KeyEvent.KEYCODE_2 -> kbBtn[13] = v
            KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.KEYCODE_3 -> kbBtn[14] = v
            KeyEvent.KEYCODE_DPAD_RIGHT, KeyEvent.KEYCODE_4 -> kbBtn[15] = v
            else -> return
        }
        padFlush()
    }

    /** Junta controle físico, teclado e mouse (21 valores: 17 botões + 4 eixos) e manda ao motor. */
    private fun padFlush() {
        val out = DoubleArray(21)
        for (i in 0 until 17) out[i] = maxOf(maxOf(padKeys[i], padHat[i]), kbBtn[i])
        out[6] = maxOf(out[6], mouseBtn[1])
        out[7] = maxOf(out[7], mouseBtn[0])
        for (i in 0 until 4) {
            val m = if (i == 2) mouseLook[0] else if (i == 3) mouseLook[1] else 0.0
            out[17 + i] = when {
                m != 0.0 -> m
                kbAxes[i] != 0.0 -> kbAxes[i]
                else -> padAxes[i]
            }
        }
        try { RyzenNativeView.pad(out) } catch (_: Throwable) {}
    }

    private fun padReset() {
        padKeys.fill(0.0); padHat.fill(0.0); padAxes.fill(0.0)
        kbBtn.fill(0.0); kbAxes.fill(0.0); mouseBtn.fill(0.0); mouseLook.fill(0.0)
        ui.removeCallbacks(lookReset)
        padFlush()
    }

    private fun findFlutterView(v: View?): FlutterView? {
        if (v == null) return null
        if (v is FlutterView) return v
        if (v is ViewGroup) {
            for (i in 0 until v.childCount) {
                val r = findFlutterView(v.getChildAt(i))
                if (r != null) return r
            }
        }
        return null
    }

    /** Liga/desliga a captura do mouse da sessão do motor (some o ponteiro, chega só o deslocamento). */
    private fun engineCapture(on: Boolean) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        ui.post {
            val t = findFlutterView(window.decorView) ?: return@post
            if (on && engineMode && keysGate) {
                engineView = t
                t.setOnCapturedPointerListener { _, ev -> engineMouse(ev); true }
                t.requestFocus()
                t.requestPointerCapture()
            } else {
                t.setOnCapturedPointerListener(null)
                if (t.hasPointerCapture()) t.releasePointerCapture()
            }
        }
    }

    private fun engineStop() {
        releaseKeys()
        flushMkb()
        if (mkbButtons != 0) { mkbButtons = 0; sendMouse(0, 0, 0, 0, 0) }
        padReset()
        engineCapture(false)
        engineMode = false
    }

    // O protocolo do xCloud usa os códigos de tecla do Windows (virtual-key), não os do Android.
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
        KeyEvent.KEYCODE_NUM_LOCK -> 144
        KeyEvent.KEYCODE_SCROLL_LOCK -> 145
        KeyEvent.KEYCODE_SYSRQ -> 44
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
        KeyEvent.KEYCODE_NUMPAD_ADD -> 107
        KeyEvent.KEYCODE_NUMPAD_SUBTRACT -> 109
        KeyEvent.KEYCODE_NUMPAD_MULTIPLY -> 106
        KeyEvent.KEYCODE_NUMPAD_DIVIDE -> 111
        KeyEvent.KEYCODE_NUMPAD_DOT -> 110
        else -> null
    }
}
