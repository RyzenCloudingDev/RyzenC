# Ryzen

App Android em Flutter que abre jogos da nuvem pelo **GeForce NOW**, sempre em pé, com os jogos em tela
cheia na horizontal.

## Como funciona

- **Streaming nativo em Kotlin** (`android_overlay/kotlin/.../gfn/`), sem XStreaming, React Native ou Rust:
  - `GfnAuth`: login NVIDIA por código de dispositivo (abre a página da NVIDIA, você entra e confirma) e renovação dos tokens;
  - `GfnCloudMatch`: cria, consulta e encerra a sessão no CloudMatch;
  - `GfnSignaling` + `SdpUtil`: sinalização WSS e ajustes de SDP (modo WebRTC do OpenNOW);
  - `GfnEngine`: WebRTC (`stream-webrtc-android`), decodificação por hardware, canais de entrada;
  - `GfnInput`: pacotes de teclado, mouse e controle (formato do OpenNOW);
  - `SharpenDrawer` / `GfnVideoView`: vídeo nativo com nitidez adaptativa (CAS).
- O catálogo vem da lista pública de jogos suportados do GeForce NOW.
- Teclado, mouse e controle físicos vão direto ao servidor; há também controle virtual e toque como mouse.

## Gerar o APK

1. Aba **Actions → Build APK → Run workflow**.
2. Baixe o APK na **Release** criada pelo build.

O workflow roda `flutter create` (gera a pasta `android/`) e `tool/apply_android.py` (aplica o Kotlin, o manifest, os
ícones e as dependências).

## Aviso

O GeForce NOW é um serviço da NVIDIA. Este app usa endpoints não documentados, como o OpenNOW, e não é afiliado nem
aprovado pela NVIDIA. Os protocolos vêm do [OpenNOW](https://github.com/OpenCloudGaming/OpenNOW) (licença do projeto original).
