# Ryzen

App Android em Flutter que abre jogos e apps da nuvem, sempre em pé, com os jogos em tela cheia na horizontal.

## Modos

- **PC**: os jogos abrem pelo **motor do XStreaming** (vídeo nativo WebRTC com FSR). Teclado e mouse
  físicos vão direto ao servidor do xCloud pelos relatórios de mouse e teclado do protocolo (nos jogos
  que aceitam); nos outros, viram controle. Login próprio da conta Microsoft (XAL).
- **Celular**: site do Xbox no WebView, com os controles de toque.
- **Controle**: site do Xbox no WebView, como o Edge no Windows com um controle.

Cada modo tem login e dados separados. Apps (não jogos) abrem no WebView em todos os modos.

## Como o app é montado

O app Flutter é um **módulo** (`pubspec.yaml` › `module`): vira uma biblioteca (AAR) que roda dentro do
app [XStreaming](https://github.com/Geocld/XStreaming), que traz o motor de streaming.

- `host/`: scripts que aplicam o motor, o app Ryzen e a view nativa no XStreaming (vieram do RyzenMobile).
- `android_host/MainActivity.kt`: a Activity do Ryzen (captura do mouse, teclado e controle; ponte do motor).
- `.github/workflows/build.yml`: compila o AAR, baixa o XStreaming, aplica `host/` e gera o APK.

## Gerar o APK

1. Aba **Actions → Build APK → Run workflow**. O build demora (compila Flutter, React Native e Rust).
2. Baixe o APK na **Release** criada pelo build.

## Licença

O XStreaming é licenciado pela **GNU AGPL-3.0**. Como o APK inclui o XStreaming, quem distribuir o app
precisa manter o código-fonte disponível sob a mesma licença.
