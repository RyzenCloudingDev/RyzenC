#!/usr/bin/env python3
"""Depois de `flutter create`, aplica a parte Android do Ryzen (motor GeForce NOW em Kotlin).
Rode na raiz do projeto: python3 tool/apply_android.py"""
import pathlib, re, shutil, sys

ROOT = pathlib.Path.cwd()
OV = ROOT / "android_overlay"
A = ROOT / "android"
M = A / "app/src/main"
assert A.exists(), "rode `flutter create --org com.ryzen --project-name ryzengx --platforms android .` antes"

# 1) Kotlin do app (MainActivity + motor gfn/) e Java antigo fora
for old in M.glob("java/**/MainActivity.*"):
    old.unlink()
dst = M / "kotlin"
for f in (OV / "kotlin").rglob("*.kt"):
    out = dst / f.relative_to(OV / "kotlin")
    out.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy(f, out)
for stale in dst.rglob("MainActivity.kt"):
    if stale.parent.as_posix().endswith("com/ryzen/ryzengx"):
        continue
    stale.unlink()  # MainActivity gerada em outro pacote

# 2) manifest, estilos e ícones
shutil.copy(OV / "AndroidManifest.xml", M / "AndroidManifest.xml")
RES = M / "res"
for d in RES.glob("mipmap*"):
    for f in d.glob("ic_launcher*"):
        f.unlink()
for f in (OV / "res").rglob("*"):
    if f.is_file():
        o = RES / f.relative_to(OV / "res")
        o.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(f, o)
# arquivos de recurso sem extensão (perdida ao copiar para o repositório): o Gradle recusa o build
for f in RES.rglob("*"):
    if f.is_file() and f.suffix == "":
        head = f.read_bytes()[:1]
        if head == b"<":
            f.rename(f.with_suffix(".xml"))
        elif head == b"\x89":
            f.rename(f.with_suffix(".png"))
        else:
            f.unlink()
for sx in RES.glob("values*/strings.xml"):
    t = sx.read_text()
    sx.write_text(re.sub(r'(<string name="app_name"[^>]*>)[^<]*(</string>)', r"\g<1>Ryzen\g<2>", t))

# 3) build.gradle(.kts) do app
kts = (A / "app/build.gradle.kts").exists()
g = A / ("app/build.gradle.kts" if kts else "app/build.gradle")
s = g.read_text()

def dep(line):
    return f'    implementation("{line}")\n' if kts else f"    implementation '{line}'\n"

DEPS = ["io.getstream:stream-webrtc-android:1.3.8", "com.squareup.okhttp3:okhttp:4.12.0"]
block = "".join(dep(d) for d in DEPS)
if "stream-webrtc-android" not in s:
    if re.search(r"(?m)^dependencies\s*\{", s):
        s = re.sub(r"(?m)^dependencies\s*\{\n", lambda m: m.group(0) + block, s, count=1)
    else:
        s += "\ndependencies {\n" + block + "}\n"

# minSdk 24 (WebRTC + captura de mouse)
if kts:
    s = re.sub(r"minSdk\s*=\s*[^\n]+", "minSdk = 24", s, count=1)
    mini = "            isMinifyEnabled = false\n            isShrinkResources = false\n"
else:
    s = re.sub(r"minSdkVersion\s+[^\n]+", "minSdkVersion 24", s, count=1)
    mini = "            minifyEnabled false\n            shrinkResources false\n"
if "isMinifyEnabled = false" not in s and "minifyEnabled false" not in s:
    s = re.sub(r"(?m)^(\s*)release\s*\{\n", lambda m: m.group(0) + mini, s, count=1)
g.write_text(s)

# 4) regras para o WebRTC (caso o shrink seja ligado depois)
(A / "app/proguard-rules.pro").write_text("-keep class org.webrtc.** { *; }\n-dontwarn org.webrtc.**\n")
print("ok: android aplicado")
