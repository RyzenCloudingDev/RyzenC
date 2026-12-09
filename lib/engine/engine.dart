import 'dart:convert';
import 'package:flutter/services.dart';

/// Ponte do Flutter para o motor do XStreaming (React Native sem tela). Usado só no modo PC.
/// Veio do projeto RyzenMobile; o motor roda no app hospedeiro (pasta host/).
class Engine {
  static const _ch = MethodChannel('ryzen/engine');
  static void Function(String name, Map<String, dynamic> data)? onEvent;

  static void init() {
    _ch.setMethodCallHandler((c) async {
      if (c.method == 'event') {
        final a = Map<String, dynamic>.from(c.arguments as Map);
        onEvent?.call(a['name'] as String, jsonDecode((a['json'] as String?) ?? '{}'));
      }
    });
  }

  static Future<dynamic> call(String cmd, [Map<String, dynamic>? args]) async {
    final s = await _ch.invokeMethod<String>('call', {'cmd': cmd, 'args': jsonEncode(args ?? {})});
    return s == null ? null : jsonDecode(s);
  }

  // Login salvo recusado pela Microsoft (401 / renovação falhou): tratado como "deslogado".
  static bool _authRejected(Object e) => RegExp(
          r'401|refreshTokens|startSilentFlow|Login failed|invalid_grant|unauthorized',
          caseSensitive: false)
      .hasMatch(e.toString());

  // Vale para todas as telas (login, "Jogar", teste): se a renovação silenciosa falhar,
  // devolve false e a tela abre o login da Microsoft em vez de mostrar o erro.
  static Future<bool> initSession() async {
    try {
      return (await call('init'))['loggedIn'] == true;
    } catch (e) {
      if (_authRejected(e)) return false;
      rethrow;
    }
  }
  static Future<Map> loginStart() async => Map.from(await call('loginStart'));
  static Future<bool> loginFinish(String url) async => (await call('loginFinish', {'url': url}))['loggedIn'] == true;
  static Future<dynamic> titles() => call('titles');
  static Future<dynamic> cleanup() => call('cleanup');
  /// Apaga o login salvo no motor (Configurações › Sair de tudo, no modo PC).
  static Future<dynamic> logout() => call('logout');
  static Future<Map> prepareStream(String titleId, [Map<String, dynamic>? settings]) async =>
      Map.from(await call('prepareStream', {'titleId': titleId, if (settings != null) 'settings': settings}));
}
