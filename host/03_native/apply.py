#!/usr/bin/env python3
"""Etapa 3 (lado do XStreaming): render native (WebRTC) no motor.
Rode na raiz do XStreaming, DEPOIS das etapas 1 e 2 (01_engine e 02_host).
O MainActivity deste app já registra a view nativa e repassa o controle; o passo 3 abaixo só age
se esses trechos faltarem."""
import pathlib, shutil

HERE = pathlib.Path(__file__).resolve().parent
ROOT = pathlib.Path.cwd()
JAVA = ROOT / "android/app/src/main/java/com/xstreaming"
MAIN_KT = ROOT / "android/app/src/main/kotlin/com/ryzen/ryzengx/MainActivity.kt"
ENGINE_TS = ROOT / "src/ryzen/RyzenEngine.ts"
assert JAVA.is_dir(), "rode na raiz do XStreaming"
assert ENGINE_TS.exists(), "rode a etapa 1 antes (RyzenEngine.ts não existe)"
assert MAIN_KT.exists(), "rode a etapa 2 antes (MainActivity.kt do Ryzen não existe)"

# 0) a cópia TypeScript do XStreaming nesta revisão ainda não expõe os relatórios
# Mouse/Keyboard que já existem no protocolo e no player web embutido. Complete
# a fila e a serialização dos relatórios binários do canal input.
INPUT_TS = ROOT / "src/webrtc/Channel/Input.ts"
PACKET_TS = ROOT / "src/webrtc/Packet/index.ts"

def replace_once(text, old, new, label):
    if new in text:
        return text
    if old not in text:
        raise SystemExit(f"ponto de encaixe não encontrado em {label}: {old[:80]!r}")
    return text.replace(old, new, 1)

inp = INPUT_TS.read_text()
inp = replace_once(inp,
    "  _pointerFrames: Array<PointerFrame> = [];",
    "  _pointerFrames: Array<PointerFrame> = [];\n  _mouseFrames: Array<MouseFrame> = [];\n  _keyboardFrames: Array<KeyboardFrame> = [];", "Input.ts")
inp = replace_once(inp,
    "      const pointerQueue = this.getPointerQueue();\n\n      if (\n        metadataQueue.length !== 0 ||\n        gamepadQueue.length !== 0 ||\n        pointerQueue.length !== 0\n      ) {",
    "      const pointerQueue = this.getPointerQueue();\n      const mouseQueue = this.getMouseQueue();\n      const keyboardQueue = this.getKeyboardQueue();\n\n      if (\n        metadataQueue.length !== 0 ||\n        gamepadQueue.length !== 0 ||\n        pointerQueue.length !== 0 ||\n        mouseQueue.length !== 0 ||\n        keyboardQueue.length !== 0\n      ) {", "Input.ts")
inp = replace_once(inp,
    "          pointerQueue,\n          this._serverWidth,",
    "          pointerQueue,\n          mouseQueue,\n          keyboardQueue,\n          this._serverWidth,", "Input.ts")
inp = replace_once(inp,
    "  queuePointerInput(events: Array<PointerWireData>) {\n    if (!Array.isArray(events) || events.length === 0) {\n      return;\n    }\n\n    this._pointerFrames.push({events});\n  }",
    "  queuePointerInput(events: Array<PointerWireData>) {\n    if (!Array.isArray(events) || events.length === 0) return;\n    if (this._pointerFrames.length >= 30) this._pointerFrames.splice(0, this._pointerFrames.length - 10);\n    this._pointerFrames.push({events});\n  }\n\n  queueMouseInput(frame: MouseFrame) {\n    if (!frame) return;\n    const last = this._mouseFrames[this._mouseFrames.length - 1];\n    if (last && last.Relative === 0 && frame.Relative === 0 && last.Buttons === frame.Buttons) {\n      // movimento relativo: soma em vez de descartar (senão a mira perde deslocamento)\n      last.X += frame.X;\n      last.Y += frame.Y;\n      last.WheelX += frame.WheelX;\n      last.WheelY += frame.WheelY;\n      return;\n    }\n    if (this._mouseFrames.length >= 60) this._mouseFrames.splice(0, this._mouseFrames.length - 20);\n    this._mouseFrames.push(frame);\n  }\n\n  queueKeyboardInput(frame: KeyboardFrame) {\n    if (!frame) return;\n    if (this._keyboardFrames.length >= 60) this._keyboardFrames.splice(0, this._keyboardFrames.length - 20);\n    this._keyboardFrames.push(frame);\n  }\n\n  getMouseQueue(size = 30) {\n    return this._mouseFrames.splice(0, size - 1);\n  }\n\n  getKeyboardQueue(size = 30) {\n    return this._keyboardFrames.splice(0, size - 1);\n  }", "Input.ts")
INPUT_TS.write_text(inp)

pkt = PACKET_TS.read_text()
pkt = replace_once(pkt,
    "import type {InputFrame, PointerFrame, PointerWireData} from '../Channel/Input';",
    "import type {InputFrame, PointerFrame, PointerWireData, MouseFrame, KeyboardFrame} from '../Channel/Input';", "Packet/index.ts")
pkt = replace_once(pkt,
    "  _pointerFrames: Array<PointerFrame> = [];",
    "  _pointerFrames: Array<PointerFrame> = [];\n  _mouseFrames: Array<MouseFrame> = [];\n  _keyboardFrames: Array<KeyboardFrame> = [];", "Packet/index.ts")
pkt = replace_once(pkt,
    "    pointerQueue: Array<PointerFrame> = [],\n    serverWidth = 1920,",
    "    pointerQueue: Array<PointerFrame> = [],\n    mouseQueue: Array<MouseFrame> = [],\n    keyboardQueue: Array<KeyboardFrame> = [],\n    serverWidth = 1920,", "Packet/index.ts")
pkt = replace_once(pkt,
    "    if (pointerQueue.length > 0) {\n      this._reportType |= ReportTypes.Pointer;\n      size = size + this._calculatePointerSize(pointerQueue);\n      this._pointerFrames = pointerQueue;\n    }\n\n    this._serverWidth",
    "    if (pointerQueue.length > 0) {\n      this._reportType |= ReportTypes.Pointer;\n      size = size + this._calculatePointerSize(pointerQueue);\n      this._pointerFrames = pointerQueue;\n    }\n    if (mouseQueue.length > 0) {\n      this._reportType |= ReportTypes.Mouse;\n      size += 1 + 18 * mouseQueue.length;\n      this._mouseFrames = mouseQueue;\n    }\n    if (keyboardQueue.length > 0) {\n      this._reportType |= ReportTypes.Keyboard;\n      size += 1 + 3 * keyboardQueue.length;\n      this._keyboardFrames = keyboardQueue;\n    }\n\n    this._serverWidth", "Packet/index.ts")
pkt = replace_once(pkt,
    "    if (this._pointerFrames.length > 0) {\n      offset = this._writePointerData(packet, offset, this._pointerFrames);\n    }\n\n    if (this._reportType === ReportTypes.ClientMetadata) {",
    "    if (this._pointerFrames.length > 0) {\n      offset = this._writePointerData(packet, offset, this._pointerFrames);\n    }\n    if (this._mouseFrames.length > 0) {\n      offset = this._writeMouseData(packet, offset, this._mouseFrames);\n    }\n    if (this._keyboardFrames.length > 0) {\n      offset = this._writeKeyboardData(packet, offset, this._keyboardFrames);\n    }\n\n    if (this._reportType === ReportTypes.ClientMetadata) {", "Packet/index.ts")
pkt = replace_once(pkt,
    "  _mapPointerType(type: string) {",
    "  _writeMouseData(packet: DataView, offset: number, frames: Array<MouseFrame>) {\n    packet.setUint8(offset++, frames.length);\n    for (const frame of frames) {\n      packet.setUint32(offset, frame.X >>> 0, true);\n      packet.setUint32(offset + 4, frame.Y >>> 0, true);\n      packet.setUint32(offset + 8, frame.WheelX >>> 0, true);\n      packet.setUint32(offset + 12, frame.WheelY >>> 0, true);\n      packet.setUint8(offset + 16, frame.Buttons & 0xff);\n      packet.setUint8(offset + 17, frame.Relative & 0xff);\n      offset += 18;\n    }\n    return offset;\n  }\n\n  _writeKeyboardData(packet: DataView, offset: number, frames: Array<KeyboardFrame>) {\n    packet.setUint8(offset++, frames.length);\n    for (const frame of frames) {\n      packet.setUint8(offset, 2); // keyboard event type used by the XStreaming web player\n      packet.setUint8(offset + 1, frame.pressed ? 1 : 0);\n      packet.setUint8(offset + 2, frame.keyCode & 0xff);\n      offset += 3;\n    }\n    return offset;\n  }\n\n  _mapPointerType(type: string) {", "Packet/index.ts")
PACKET_TS.write_text(pkt)

# 1) motor JS: sessão native
shutil.copy(HERE / "src/ryzen/RyzenNative.ts", ROOT / "src/ryzen/RyzenNative.ts")

t = ENGINE_TS.read_text()
if "installNative" not in t:
    imp = "import {getSettings} from '../store/settingStore';"
    assert imp in t, "import do settingStore não achado no RyzenEngine.ts"
    t = t.replace(imp, imp + "\nimport {installNative} from './RyzenNative';", 1)
    hook = "DeviceEventEmitter.addListener('ryzenCmd'"
    assert hook in t, "listener ryzenCmd não achado no RyzenEngine.ts"
    t = t.replace(hook, "installNative({commands, ensureAuth, cloudToken, emit});\n\n" + hook, 1)
    ENGINE_TS.write_text(t)

# 2) view nativa (Java)
for f in (HERE / "java").glob("*.java"):
    shutil.copy(f, JAVA / f.name)

# 3) MainActivity.kt do Ryzen: registra a view e encaminha o controle também ao render native
k = MAIN_KT.read_text()
if "RyzenNativeViewFactory" not in k:
    key = 'com.xstreaming.RyzenStreamViewFactory(flutterEngine.dartExecutor.binaryMessenger))'
    assert key in k, "registro da view nano não achado no MainActivity.kt (rode a etapa 2 antes)"
    k = k.replace(key, key + '''
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "ryzen/native_view",
            com.xstreaming.RyzenNativeViewFactory(flutterEngine.dartExecutor.binaryMessenger))''', 1)
if "RyzenNativeView.pad" not in k:
    key = "try { com.xstreaming.RyzenStreamView.pad(out) } catch (_: Throwable) {}"
    assert key in k, "ponte do controle não achada no MainActivity.kt (rode a etapa 2 antes)"
    k = k.replace(key, key + "\n        try { com.xstreaming.RyzenNativeView.pad(out) } catch (_: Throwable) {}", 1)
MAIN_KT.write_text(k)

# 4) Motor RN sem tela: nunca recebia "onHostResume", então os timers do JS (setTimeout/setInterval)
#    ficavam parados e o polling da sessão xCloud morria em "Provisioning". Liga o ciclo de vida à Activity.
ENG_JAVA = JAVA / "RyzenEngine.java"
e = ENG_JAVA.read_text()
if "onHostResume" not in e:
    key = "mgr = ((ReactApplication) app).getReactNativeHost().getReactInstanceManager();"
    assert key in e, "criação do ReactInstanceManager não achada no RyzenEngine.java"
    e = e.replace(key, key + """
        app.registerActivityLifecycleCallbacks(new Application.ActivityLifecycleCallbacks() {
            @Override public void onActivityCreated(android.app.Activity a, android.os.Bundle b) {}
            @Override public void onActivityStarted(android.app.Activity a) {}
            @Override public void onActivityResumed(final android.app.Activity a) {
                try { mgr.onHostResume(a); } catch (Throwable t) {}
            }
            @Override public void onActivityPaused(android.app.Activity a) {}
            @Override public void onActivityStopped(android.app.Activity a) {}
            @Override public void onActivitySaveInstanceState(android.app.Activity a, android.os.Bundle b) {}
            @Override public void onActivityDestroyed(android.app.Activity a) {}
        });""", 1)
    ENG_JAVA.write_text(e)
print("ok")
