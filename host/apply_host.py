#!/usr/bin/env python3
"""Aplica o lado XStreaming do Ryzen (motor, app Ryzen via AAR e render native) na raiz do XStreaming.
Veio do projeto RyzenMobile e foi adaptado para este app (pacote com.ryzen.ryzengx).

Uso (da raiz do XStreaming):
  RYZEN_APP=/caminho/deste/repositorio \
  RYZEN_REPO=/caminho/deste/repositorio/build/host/outputs/repo \
  python3 /caminho/host/apply_host.py

Ordem fixa: 01_engine -> 02_host -> 03_native -> 04_gecko. Cada passo pode rodar mais de uma vez."""
import os, pathlib, runpy, sys

HERE = pathlib.Path(__file__).resolve().parent
for var in ("RYZEN_APP", "RYZEN_REPO"):
    if not os.environ.get(var):
        sys.exit(f"defina {var} (veja o topo deste arquivo)")
if not (pathlib.Path.cwd() / "android/app/src/main/java/com/xstreaming").is_dir():
    sys.exit("rode na raiz do XStreaming")

for step in ("01_engine", "02_host", "03_native", "04_gecko"):
    print(f"== {step}")
    runpy.run_path(str(HERE / step / "apply.py"), run_name="__main__")
print("host: ok")
