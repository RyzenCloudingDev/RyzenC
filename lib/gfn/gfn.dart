import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';

class GfnEvent {
  final String name;
  final Map<String, dynamic> data;
  GfnEvent(this.name, this.data);
}

/// Ponte do Flutter para o motor GeForce NOW em Kotlin (login NVIDIA, sessão, WebRTC e entrada).
class Gfn {
  static const _ch = MethodChannel('ryzen/gfn');
  static final _events = StreamController<GfnEvent>.broadcast();
  static final _menu = StreamController<void>.broadcast();
  static final _pip = StreamController<bool>.broadcast();
  static bool _ready = false;

  static Stream<GfnEvent> get events => _events.stream;

  /// Gamepad Home / Select+Start durante o jogo.
  static Stream<void> get menu => _menu.stream;

  /// true quando o jogo está na janela flutuante (PiP), false ao voltar para a tela cheia.
  static Stream<bool> get pip => _pip.stream;

  static void init() {
    if (_ready) return;
    _ready = true;
    _ch.setMethodCallHandler((c) async {
      if (c.method == 'event') {
        final a = Map<String, dynamic>.from(c.arguments as Map);
        final d = jsonDecode((a['json'] as String?) ?? '{}');
        _events.add(GfnEvent(a['name'] as String, Map<String, dynamic>.from(d as Map)));
      } else if (c.method == 'menu') {
        _menu.add(null);
      } else if (c.method == 'pip') {
        _pip.add(c.arguments == true);
      }
      return null;
    });
  }

  static Future<Map<String, dynamic>> _json(String m, [Map<String, dynamic>? a]) async {
    final s = await _ch.invokeMethod<String>(m, a);
    return s == null ? {} : Map<String, dynamic>.from(jsonDecode(s) as Map);
  }

  static Future<Map<String, dynamic>> authState() => _json('authState');
  static Future<Map<String, dynamic>> loginStart() => _json('loginStart');
  static Future<Map<String, dynamic>> loginPoll() => _json('loginPoll');
  static Future<bool> openUrl(String url) async =>
      (await _ch.invokeMethod<bool>('openUrl', {'url': url})) == true;
  static Future<void> logout() => _ch.invokeMethod('logout');

  /// Zonas de servidor da conta com ping (ms) e fila; -1 = sem dado. `best` é a escolha automática.
  static Future<Map<String, dynamic>> regions() => _json('regions');

  /// Bateria, rede e bluetooth do aparelho (barra do topo).
  static Future<Map<String, dynamic>> deviceStatus() => _json('status');

  // Contas de lojas ligadas ao GeForce NOW (Steam, Epic Games).
  static Future<Map<String, dynamic>> accountsList() => _json('accountsList');
  static Future<Map<String, dynamic>> accountLinkStart(String provider) =>
      _json('accountLinkStart', {'provider': provider});
  static Future<Map<String, dynamic>> accountLinkPoll() => _json('accountLinkPoll');
  static Future<Map<String, dynamic>> accountSync(String provider) =>
      _json('accountSync', {'provider': provider});
  static Future<Map<String, dynamic>> accountUnlink(String provider) =>
      _json('accountUnlink', {'provider': provider});

  static Future<void> start(Map<String, dynamic> args) => _ch.invokeMethod('start', args);
  static Future<void> stop() => _ch.invokeMethod('stop');
  static Future<void> setSens(double v) => _ch.invokeMethod('sens', {'value': v});

  /// false com o menu aberto: nada vai ao jogo e o ponteiro do mouse volta.
  static Future<void> keysGate(bool on) => _ch.invokeMethod('keysGate', {'on': on});

  static Future<void> mouseMove(int dx, int dy) => _ch.invokeMethod('mouseMove', {'dx': dx, 'dy': dy});
  static Future<void> mouseButton(int button, bool down) =>
      _ch.invokeMethod('mouseButton', {'button': button, 'down': down});

  /// Tecla do teclado virtual (código de tecla do Windows, ex.: 0x57 = W).
  static Future<void> key(int vk, bool down) => _ch.invokeMethod('key', {'vk': vk, 'down': down});

  /// Controle virtual: buttons no padrão XInput, gatilhos 0-255, analógicos -32767..32767 (cima positivo).
  static Future<void> vpad(int buttons, int lt, int rt, int lx, int ly, int rx, int ry) =>
      _ch.invokeMethod('vpad', {'buttons': buttons, 'lt': lt, 'rt': rt, 'lx': lx, 'ly': ly, 'rx': rx, 'ry': ry});
}
