#!/bin/sh
# Rode na raiz do repositório Ryzen.
set -e
rm -rf host android_host lib/engine assets/js
rm -f lib/config.dart lib/data/games.dart lib/screens/cloud_player.dart \
      lib/screens/engine_player.dart lib/screens/engine_login_gate.dart
echo "Remoção do xCloud concluída."
