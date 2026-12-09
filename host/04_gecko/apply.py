#!/usr/bin/env python3
"""Etapa 4 (lado do XStreaming): GeckoView (motor do Firefox) para sites que exigem memória isolada.
Rode na raiz do XStreaming, depois das etapas 1 a 3.

O GeckoView traz as próprias classes org.webrtc, e o motor de streaming (react-native-webrtc -> org.jitsi:webrtc)
também: o Gradle recusa as classes duplicadas. Aqui baixamos o AAR do GeckoView, tiramos só o pacote org.webrtc
de dentro dele (o do motor de streaming fica intacto) e usamos essa cópia por um repositório local.

Para desligar sem mexer em mais nada: RYZEN_GECKO=0 (o app então abre esses sites no Chrome).
Se o download ou o ajuste falhar, o passo se desliga sozinho e o APK sai sem GeckoView.
Env opcional: RYZEN_GECKO_DEP = group:artifact:versão (troca a versão do GeckoView)."""
import io, os, re, pathlib, shutil, urllib.request, zipfile

if os.environ.get("RYZEN_GECKO", "1") == "0":
    print("gecko: desligado (RYZEN_GECKO=0)")
    raise SystemExit(0)

HERE = pathlib.Path(__file__).resolve().parent
ROOT = pathlib.Path.cwd()
A = ROOT / "android"
M = A / "app/src/main"
JAVA = M / "java/com/xstreaming"
assert JAVA.is_dir(), "rode na raiz do XStreaming"

# versão fixada (arm64 apenas: o jogo não roda em 32 bits). Lista: maven.mozilla.org/maven2/org/mozilla/geckoview/
DEP = os.environ.get("RYZEN_GECKO_DEP") or "org.mozilla.geckoview:geckoview-beta-arm64-v8a:161.0.20261118090429"
GROUP, ART, VER = DEP.split(":")
LOCAL_VER = VER + "-ryzen"
MAVEN = "https://maven.mozilla.org/maven2/" + GROUP.replace(".", "/") + f"/{ART}/{VER}/{ART}-{VER}"
STRIP = ("org/webrtc/",)


def strip_jar(data):
    zin = zipfile.ZipFile(io.BytesIO(data))
    out = io.BytesIO()
    removed = 0
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as zout:
        for it in zin.infolist():
            if it.filename.startswith(STRIP):
                removed += 1
                continue
            zout.writestr(it, zin.read(it.filename))
    return out.getvalue(), removed


def build_local_repo():
    def fetch(u):
        with urllib.request.urlopen(u, timeout=300) as r:
            return r.read()

    aar = fetch(MAVEN + ".aar")
    pom = fetch(MAVEN + ".pom").decode("utf-8")
    zin = zipfile.ZipFile(io.BytesIO(aar))
    out = io.BytesIO()
    total = 0
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as zout:
        for it in zin.infolist():
            data = zin.read(it.filename)
            if it.filename.endswith(".jar"):
                data, n = strip_jar(data)
                total += n
                print(f"gecko: {it.filename}: {n} entradas org.webrtc removidas")
            zout.writestr(it, data)
    if total == 0:
        raise RuntimeError("nenhuma classe org.webrtc encontrada no AAR (a estrutura mudou?)")
    pom = pom.replace(f"<version>{VER}</version>", f"<version>{LOCAL_VER}</version>", 1)
    repo = A / "ryzen-gecko-repo"
    d = repo / GROUP.replace(".", "/") / ART / LOCAL_VER
    d.mkdir(parents=True, exist_ok=True)
    (d / f"{ART}-{LOCAL_VER}.aar").write_bytes(out.getvalue())
    (d / f"{ART}-{LOCAL_VER}.pom").write_text(pom, encoding="utf-8")
    return repo


def edit(path, fn):
    s = path.read_text()
    n = fn(s)
    if n == s:
        print("gecko: nada mudou em", path)
    path.write_text(n)


# 0) AAR ajustado (antes de mexer em qualquer arquivo: se falhar, o build segue sem GeckoView)
try:
    repo = build_local_repo()
except Exception as e:
    print(f"AVISO gecko: não foi possível preparar o GeckoView ({e}). Seguindo sem ele; o jogo abre no Chrome.")
    raise SystemExit(0)

# 1) Activity
shutil.copy(HERE / "java/RyzenGeckoActivity.java", JAVA / "RyzenGeckoActivity.java")

# 2) Manifest
def manifest(s):
    if "RyzenGeckoActivity" in s:
        return s
    act = '''
      <activity
        android:name="com.xstreaming.RyzenGeckoActivity"
        android:exported="false"
        android:launchMode="singleTask"
        android:theme="@android:style/Theme.Black.NoTitleBar.Fullscreen"
        android:configChanges="orientation|keyboardHidden|keyboard|screenSize|smallestScreenSize|screenLayout|density|uiMode|layoutDirection|locale|fontScale"
        android:screenOrientation="sensorLandscape"
        android:hardwareAccelerated="true" />
'''
    return s.replace("</application>", act + "    </application>", 1)
edit(M / "AndroidManifest.xml", manifest)

# 3) repositórios: o local (AAR sem org.webrtc) e o do Mozilla (dependências do GeckoView)
def root_gradle(s):
    if "ryzen-gecko-repo" in s:
        return s
    return s + f'''
allprojects {{
    repositories {{
        maven {{ url "file://{repo}" }}
        maven {{ url "https://maven.mozilla.org/maven2/" }}
    }}
}}
'''
edit(A / "build.gradle", root_gradle)

# 4) dependência + Java 17 (o GeckoView usa APIs do Java 17)
def app_gradle(s):
    if "org.mozilla.geckoview" not in s:
        key = 'releaseImplementation "com.ryzen.ryzengx:flutter_release:1.0"'
        assert key in s, "ponto de encaixe do AAR do Ryzen não achado no app/build.gradle (rode a etapa 2 antes)"
        s = s.replace(key, key + f'\n    implementation "{GROUP}:{ART}:{LOCAL_VER}"', 1)
    s = re.sub(r"(compileOptions\s*\{[^}]*?)VERSION_1_8([^}]*?)VERSION_1_8",
               r"\1VERSION_17\2VERSION_17", s, count=1, flags=re.S)
    s = s.replace('jvmTarget = "11"', 'jvmTarget = "17"', 1)
    return s
edit(A / "app/build.gradle", app_gradle)
print("gecko: ok ->", f"{GROUP}:{ART}:{LOCAL_VER}")
