#!/usr/bin/env python3
"""Etapa 2: põe o app Ryzen (Flutter, via AAR) dentro do projeto XStreaming.
Adaptado do RyzenMobile (02_ryzen) para este app: pacote com.ryzen.ryzengx, app em pé, sem a view nano.
Rode na raiz do XStreaming. Env: RYZEN_APP (raiz deste repositório), RYZEN_REPO (repo maven do AAR)."""
import os, re, pathlib, shutil
HERE = pathlib.Path(__file__).resolve().parent

ROOT = pathlib.Path.cwd()
APP = pathlib.Path(os.environ["RYZEN_APP"])
REPO = os.environ["RYZEN_REPO"]
A = ROOT / "android"
M = A / "app/src/main"

def edit(path, fn):
    s = path.read_text()
    n = fn(s)
    if n == s:
        print("AVISO: nada mudou em", path)
    path.write_text(n)

# 1) MainActivity do Ryzen (Kotlin): já traz a ponte do motor, a view nativa e o controle
dst = M / "kotlin/com/ryzen/ryzengx"
dst.mkdir(parents=True, exist_ok=True)
src = (APP / "android_host/MainActivity.kt").read_text()
assert "RyzenEngine.start" in src and "ryzen/native_view" in src, "MainActivity.kt sem a ponte do motor"
(dst / "MainActivity.kt").write_text(src)

# 2) estilos usados pelo manifest do Ryzen
(M / "res/values/ryzen_styles.xml").write_text('''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <style name="RyzenLaunchTheme" parent="@android:style/Theme.Black.NoTitleBar">
        <item name="android:windowBackground">@android:color/black</item>
    </style>
    <style name="RyzenNormalTheme" parent="@android:style/Theme.Black.NoTitleBar">
        <item name="android:windowBackground">@android:color/black</item>
    </style>
</resources>
''')

# 3) AndroidManifest
def manifest(s):
    if "com.ryzen.ryzengx.MainActivity" in s:
        return s
    perms = {
      "android.permission.INTERNET": "",
      "android.permission.ACCESS_NETWORK_STATE": "",
      "android.permission.RECORD_AUDIO": "",
      "android.permission.MODIFY_AUDIO_SETTINGS": "",
      "android.permission.WAKE_LOCK": "",
      "android.permission.VIBRATE": "",
    }
    extra = ""
    for p, attr in perms.items():
        if p not in s:
            extra += f'    <uses-permission android:name="{p}"{attr}/>\n'
    s = s.replace("    <application", extra + "\n    <application", 1)
    # XStreaming deixa de ser o ícone da tela inicial
    s = re.sub(r"\s*<intent-filter>(?:(?!</intent-filter>).)*LEANBACK_LAUNCHER(?:(?!</intent-filter>).)*</intent-filter>",
               "", s, count=1, flags=re.S)
    act = '''
      <meta-data android:name="flutterEmbedding" android:value="2" />
      <activity
        android:name="com.ryzen.ryzengx.MainActivity"
        android:exported="true"
        android:launchMode="singleTask"
        android:theme="@style/RyzenLaunchTheme"
        android:configChanges="orientation|keyboardHidden|keyboard|screenSize|smallestScreenSize|locale|layoutDirection|fontScale|screenLayout|density|uiMode"
        android:hardwareAccelerated="true"
        android:windowSoftInputMode="adjustResize"
        android:screenOrientation="portrait">
        <meta-data android:name="io.flutter.embedding.android.NormalTheme" android:resource="@style/RyzenNormalTheme" />
        <intent-filter>
          <action android:name="android.intent.action.MAIN" />
          <category android:name="android.intent.category.LAUNCHER" />
        </intent-filter>
      </activity>
'''
    s = s.replace("</application>", act + "    </application>", 1)
    return s
edit(M / "AndroidManifest.xml", manifest)

# 4) build.gradle da raiz: Kotlin + repositórios do Flutter/AAR
def root_gradle(s):
    # Repositórios oficiais antes dos espelhos; garantir por bloco, pois um
    # google() em allprojects não corrige o repositories do buildscript.
    lines = s.splitlines(keepends=True)
    i = 0
    while i < len(lines):
        match = re.match(r"^(\s*)repositories\s*\{", lines[i])
        if not match:
            i += 1
            continue
        indent = match.group(1) + "    "
        depth = 0
        end = i
        while end < len(lines):
            depth += lines[end].count("{") - lines[end].count("}")
            if depth == 0:
                break
            end += 1
        block = "".join(lines[i:end + 1])
        additions = []
        if not re.search(r"(?m)^\s*google\(\)\s*$", block):
            additions.append(indent + "google()\n")
        if not re.search(r"(?m)^\s*mavenCentral\(\)\s*$", block):
            additions.append(indent + "mavenCentral()\n")
        if additions:
            lines[i + 1:i + 1] = additions
            end += len(additions)
        i = end + 1
    s = "".join(lines)
    # Flutter 3.50.x resolve plugins compilados com Kotlin 2.4; o toolchain antigo
    # do XStreaming (AGP 7.4/Kotlin 1.7) não consegue ler essa metadata.
    s = re.sub(r'classpath\(["\']com\.android\.tools\.build:gradle(?::[^"\']+)?["\']\)',
               'classpath("com.android.tools.build:gradle:8.5.2")', s)
    if "com.android.tools.build:gradle" not in s:
        s = s.replace("dependencies {", 'dependencies {\n        classpath("com.android.tools.build:gradle:8.5.2")', 1)
    if "com.android.tools:r8:" not in s:
        s = s.replace("dependencies {", 'dependencies {\n        classpath("com.android.tools:r8:8.9.35")', 1)
    s = re.sub(r'classpath\(["\']org\.jetbrains\.kotlin:kotlin-gradle-plugin(?::[^"\']+)?["\']\)',
               'classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:2.4.20")', s)
    if "kotlin-gradle-plugin" not in s:
        s = s.replace('classpath("com.facebook.react:react-native-gradle-plugin")',
                      'classpath("com.facebook.react:react-native-gradle-plugin")\n'
                      '        classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:2.4.20")', 1)
    s = re.sub(r"kotlinVersion\s*=\s*['\"][^'\"]+['\"]", "kotlinVersion = '2.4.20'", s)
    if f'maven {{ url "file://{REPO}" }}' not in s:
        s += f'''
allprojects {{
    repositories {{
        maven {{ url "file://{REPO}" }}
        maven {{ url "https://storage.googleapis.com/download.flutter.io" }}
    }}
}}
'''
    return s
edit(A / "build.gradle", root_gradle)

# Gradle 8.14.4 atende ao aviso emitido pelo Kotlin Gradle Plugin.
wrapper = A / "gradle/wrapper/gradle-wrapper.properties"
wrapper_text = wrapper.read_text()
wrapper_text = re.sub(r"gradle-[0-9.]+-all\.zip", "gradle-8.14.4-all.zip", wrapper_text)
wrapper.write_text(wrapper_text)

# 5) build.gradle do app
def app_gradle(s):
    if "kotlin-android" in s:
        return s
    s = s.replace('apply plugin: "com.facebook.react"', 'apply plugin: "com.facebook.react"\napply plugin: "kotlin-android"', 1)
    s = s.replace('namespace "com.xstreaming"', '''namespace "com.xstreaming"
    buildFeatures {
        buildConfig true
    }
    kotlinOptions {
        jvmTarget = "11"
    }
    packagingOptions {
        pickFirst "**/libc++_shared.so"
    }''', 1)
    s = s.replace('implementation("com.facebook.react:react-android")',
                  'implementation("com.facebook.react:react-android")\n    releaseImplementation "com.ryzen.ryzengx:flutter_release:1.0"', 1)
    s += '''
// AAR Flutter usa metadados/API mais novos que o compileSdk do XStreaming upstream.
tasks.configureEach { t ->
    if (t.name.startsWith("check") && t.name.endsWith("AarMetadata")) { t.enabled = false }
}
'''
    return s
edit(A / "app/build.gradle", app_gradle)

# 6) id do app: o mesmo do Ryzen (com.ryzen.ryzengx), no lugar do XStreaming de testes
def app_id(s):
    return s.replace('applicationId "com.dev.xstreaming"', 'applicationId "com.ryzen.ryzengx"', 1)
edit(A / "app/build.gradle", app_id)

# 7) RyzenEngine: expor o ReactContext
JAVA = M / "java/com/xstreaming"
p = JAVA / "RyzenEngine.java"
t = p.read_text()
if "reactContext()" not in t:
    t = t.replace("    static void onReply", "    public static ReactContext reactContext() { return ctx; }\n\n    static void onReply", 1)
    assert "reactContext()" in t
    p.write_text(t)

# 9) gradle.properties: Java 11 x Kotlin 17
gp = A / "gradle.properties"
g = gp.read_text()
if "kotlin.jvm.target.validation.mode" not in g:
    gp.write_text(g.rstrip("\n") + "\nkotlin.jvm.target.validation.mode=warning\n")
# 10) comando "cleanup": encerra sessões antigas abertas no servidor (evita ProvisionedLaunchDeferred)
CLEANUP = """  // Encerra sessões antigas que ficaram abertas no servidor xCloud.
  async cleanup() {
    const t = cloudToken();
    const host = t.getDefaultRegion().baseUri;
    const probe: any = new XcloudApi(host, t.data.gsToken, 'cloud');
    const res: any = await probe.getActiveSessions();
    const list: any[] = Array.isArray(res) ? res : res?.results ?? [];
    let stopped = 0;
    for (const s of list) {
      if (!s?.sessionId) continue;
      const api: any = new XcloudApi(host, t.data.gsToken, 'cloud');
      api.sessionId = s.sessionId;
      try {
        await api.stopStream();
        stopped++;
      } catch (e) {}
    }
    return {found: list.length, stopped};
  },

"""
p = ROOT / "src/ryzen/RyzenEngine.ts"
t = p.read_text()
if "async cleanup()" not in t:
    marker = "  // Monta o streamInfo"
    assert marker in t, "marcador não achado no RyzenEngine.ts"
    p.write_text(t.replace(marker, CLEANUP + marker, 1))
# 13) nome e ícone do app: "Ryzen" (no lugar do XStreaming)
APP_NAME = "Ryzen"
RES = M / "res"
for d in RES.glob("mipmap*"):
    for f in d.glob("ic_launcher*"):   # tira o ícone antigo (png/webp/xml) para não duplicar recurso
        f.unlink()
for f in (HERE / "res").rglob("*"):
    if f.is_file():
        o = RES / f.relative_to(HERE / "res")
        o.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(f, o)

def set_attrs(tag, name, vals):
    for a, v in vals.items():
        if re.search(rf'android:{a}="[^"]*"', tag):
            tag = re.sub(rf'android:{a}="[^"]*"', f'android:{a}="{v}"', tag)
        else:
            tag = tag.replace(name, f'{name}\n        android:{a}="{v}"', 1)
    return tag

def branding(s):
    attrs = {"label": APP_NAME, "icon": "@mipmap/ic_launcher", "roundIcon": "@mipmap/ic_launcher_round"}
    m = re.search(r"<application\b[^>]*>", s, flags=re.S)
    assert m, "<application> não achado no manifest"
    s = s.replace(m.group(0), set_attrs(m.group(0), "<application", attrs), 1)
    m = re.search(r'<activity\b[^>]*com\.ryzen\.ryzengx\.MainActivity[^>]*>', s, flags=re.S)
    assert m, "activity do Ryzen não achada no manifest"
    s = s.replace(m.group(0), set_attrs(m.group(0), "<activity", attrs), 1)
    return s
edit(M / "AndroidManifest.xml", branding)

# app_name em res/values*/strings.xml (caso algo use @string/app_name)
for sx in RES.glob("values*/strings.xml"):
    x = sx.read_text()
    y = re.sub(r'(<string name="app_name"[^>]*>)[^<]*(</string>)', r"\g<1>" + APP_NAME + r"\g<2>", x)
    if y != x:
        sx.write_text(y)

print("ok")
