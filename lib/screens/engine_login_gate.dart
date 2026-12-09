import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import '../engine/engine.dart';
import '../engine/engine_titles.dart';
import '../state.dart';
import '../widgets/common.dart';

/// Login do modo PC: a mesma entrada Microsoft (XAL) que o motor do XStreaming usa para abrir as
/// sessões. O login fica salvo no motor; nas próximas aberturas ele renova sozinho, em silêncio.
class EngineLoginGate extends StatefulWidget {
  final AppState state;
  const EngineLoginGate({super.key, required this.state});
  @override
  State<EngineLoginGate> createState() => _EngineLoginGateState();
}

class _EngineLoginGateState extends State<EngineLoginGate> {
  String? _authUrl; // página da Microsoft aberta
  String _scheme = '';
  String _status = 'Verificando sua conta…';
  String? _error;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    Engine.init();
    _start();
  }

  // Erro curto para a tela: o texto bruto pode trazer pilha de código e tokens da conta.
  String _friendly(Object e) {
    final raw = e.toString();
    debugPrint('[login motor] $raw');
    if (RegExp(r'401|refreshTokens|startSilentFlow|Login failed|invalid_grant|unauthorized',
            caseSensitive: false)
        .hasMatch(raw)) {
      return 'A Microsoft recusou o login. Toque em “Tentar de novo” e entre outra vez.';
    }
    if (RegExp(r'timeout|TimeoutException', caseSensitive: false).hasMatch(raw)) {
      return 'A Microsoft demorou para responder. Confira a internet e tente de novo.';
    }
    var m = raw.replaceFirst('PlatformException', '').trim();
    m = m.replaceAll(RegExp(r'eyJ[\w\-\.]+'), '[token]');
    return m.length > 160 ? '${m.substring(0, 160)}…' : m;
  }

  void _fail(Object e) {
    if (mounted) setState(() => _error = _friendly(e));
  }

  Future<void> _start() async {
    setState(() {
      _error = null;
      _authUrl = null;
      _finishing = false;
      _status = 'Verificando sua conta…';
    });
    try {
      if (await Engine.initSession().timeout(const Duration(seconds: 40))) {
        await _done();
        return;
      }
      final r = await Engine.loginStart().timeout(const Duration(seconds: 30));
      if (!mounted) return;
      setState(() {
        _scheme = r['scheme'] as String;
        _authUrl = r['authUrl'] as String;
      });
    } catch (e) {
      _fail(e);
    }
  }

  Future<void> _finish(String url) async {
    if (_finishing) return;
    _finishing = true;
    setState(() {
      _authUrl = null;
      _status = 'Concluindo o login…';
    });
    try {
      await Engine.loginFinish(url).timeout(const Duration(seconds: 50));
      await _done();
    } catch (e) {
      _fail(e);
    }
  }

  Future<void> _done() async {
    EngineTitles.all().catchError((_) => <String, Map<String, dynamic>>{}); // adianta a lista de jogos
    await widget.state.setLoggedIn(true);
  }

  @override
  Widget build(BuildContext context) {
    final a = accentOf(context);
    return Scaffold(
      body: Stack(children: [
        const Positioned.fill(child: GlassBackground()),
        SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 14),
              child: Row(children: [
                const RyzenLogo(size: 40),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
                    Text('Entre na sua conta',
                        style: TextStyle(color: kInk, fontSize: 22, fontWeight: FontWeight.w900)),
                    SizedBox(height: 2),
                    Text('Modo PC: conta Microsoft do Xbox. Você só faz isso uma vez.',
                        style: TextStyle(color: kInkSoft, fontSize: 13)),
                  ]),
                ),
              ]),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: _authUrl != null
                      ? InAppWebView(
                          key: ValueKey(_authUrl),
                          initialUrlRequest: URLRequest(url: WebUri(_authUrl!)),
                          initialSettings: InAppWebViewSettings(
                            javaScriptEnabled: true,
                            domStorageEnabled: true,
                            useShouldOverrideUrlLoading: true,
                            supportMultipleWindows: false,
                            supportZoom: false,
                            userAgent:
                                'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/142.0.0.0 Mobile Safari/537.36',
                          ),
                          // a Microsoft devolve o código pelo endereço ms-xal-…: esse é o fim do login
                          shouldOverrideUrlLoading: (c, action) async {
                            final u = action.request.url?.toString() ?? '';
                            if (_scheme.isNotEmpty && u.startsWith(_scheme)) {
                              _finish(u);
                              return NavigationActionPolicy.CANCEL;
                            }
                            final sc = action.request.url?.scheme ?? '';
                            return (sc == 'http' || sc == 'https' || sc == 'about')
                                ? NavigationActionPolicy.ALLOW
                                : NavigationActionPolicy.CANCEL;
                          },
                        )
                      : Panel(
                          child: Center(
                            child: _error != null
                                ? Padding(
                                    padding: const EdgeInsets.all(24),
                                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                                      const Icon(Icons.error_outline, color: kGold, size: 40),
                                      const SizedBox(height: 12),
                                      Text(_error!,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(color: kInk, fontSize: 14)),
                                      const SizedBox(height: 16),
                                      NeonButton(
                                          label: 'Tentar de novo',
                                          icon: Icons.refresh,
                                          primary: true,
                                          onTap: _start),
                                    ]),
                                  )
                                : Column(mainAxisSize: MainAxisSize.min, children: [
                                    CircularProgressIndicator(color: a),
                                    const SizedBox(height: 16),
                                    Text(_status,
                                        style: const TextStyle(color: kInkSoft, fontSize: 14)),
                                  ]),
                          ),
                        ),
                ),
              ),
            ),
            TextButton(
              onPressed: widget.state.skipLogin,
              child: const Text('Entrar depois', style: TextStyle(color: kInkSoft)),
            ),
          ]),
        ),
      ]),
    );
  }
}
