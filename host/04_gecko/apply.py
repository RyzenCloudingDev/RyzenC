#!/usr/bin/env python3
"""Etapa 4 (lado do XStreaming): GeckoView (motor do Firefox) para sites que exigem memória isolada.
Rode na raiz do XStreaming, depois das etapas 1 a 3. Para desligar sem mexer em mais nada:
RYZEN_GECKO=0 (o app então abre esses sites no Chrome, como reserva).
Env opcional: RYZEN_GECKO_DEP = coordenada Maven completa (troca a versão do GeckoView)."""
import os, re, pathlib, shutil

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

def edit(path, fn):
    s = path.read_text()
    n = fn(s)
    if n == s:
        print("gecko: nada mudou em", path)
    path.write_text(n)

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

# 3) repositório do Mozilla
def root_gradle(s):
    if "maven.mozilla.org" in s:
        return s
    return s + '''
allprojects {
    repositories {
        maven { url "https://maven.mozilla.org/maven2/" }
    }
}
'''
edit(A / "build.gradle", root_gradle)

# 4) dependência + Java 17 (o GeckoView usa APIs do Java 17)
def app_gradle(s):
    if "org.mozilla.geckoview" not in s:
        key = 'releaseImplementation "com.ryzen.ryzengx:flutter_release:1.0"'
        assert key in s, "ponto de encaixe do AAR do Ryzen não achado no app/build.gradle (rode a etapa 2 antes)"
        s = s.replace(key, key + f'\n    implementation "{DEP}"', 1)
    s = re.sub(r"(compileOptions\s*\{[^}]*?)VERSION_1_8([^}]*?)VERSION_1_8",
               r"\1VERSION_17\2VERSION_17", s, count=1, flags=re.S)
    s = s.replace('jvmTarget = "11"', 'jvmTarget = "17"', 1)
    return s
edit(A / "app/build.gradle", app_gradle)
print("gecko: ok ->", DEP)
