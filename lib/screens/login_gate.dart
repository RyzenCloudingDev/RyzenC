import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import '../config.dart';
import '../state.dart';
import '../widgets/common.dart';

/// Entrada da conta Microsoft pelo site do Xbox. Se a pessoa já estiver logada, o site volta
/// direto para o returnUrl e a tela fecha sozinha; se não, a página de login aparece.
const String _kLoginUrl = 'https://www.xbox.com/pt-BR/auth/msa?action=logIn'
    '&returnUrl=https%3A%2F%2Fwww.xbox.com%2Fpt-BR%2Fplay';

/// Tela mostrada ao abrir o app até a pessoa entrar na conta Microsoft. O login fica salvo no
/// mesmo armazenamento do WebView usado pelos jogos (do modo atual, PC ou Celular), então os
/// jogos não pedem login de novo.
class LoginGate extends StatefulWidget {
  final AppState state;
  const LoginGate({super.key, required this.state});
  @override
  State<LoginGate> createState() => _LoginGateState();
}

class _LoginGateState extends State<LoginGate> {
  InAppWebViewController? _web;
  bool _showPage = false; // página de login da Microsoft visível
  bool _done = false;
  bool _error = false;

  bool _isLoginHost(String h) =>
      h.contains('login.') || h.contains('microsoftonline') || h.contains('live.com');

  bool _isXboxBack(WebUri u) {
    final h = u.host.toLowerCase();
    final xbox = h == 'xbox.com' || h.endsWith('.xbox.com');
    return xbox && !u.path.toLowerCase().contains('/auth/');
  }

  void _onUrl(WebUri? u) {
    if (u == null || _done || !mounted) return;
    if (_isXboxBack(u)) {
      _finish();
      return;
    }
    final login = _isLoginHost(u.host.toLowerCase());
    if (login != _showPage) setState(() => _showPage = login);
  }

  Future<void> _finish() async {
    _done = true;
    await widget.state.setLoggedIn(true); // troca esta tela pelo app
  }

  void _retry() {
    setState(() {
      _error = false;
      _showPage = false;
    });
    _web?.loadUrl(urlRequest: URLRequest(url: WebUri(_kLoginUrl)));
  }

  @override
  Widget build(BuildContext context) {
    final a = accentOf(context);
    return Scaffold(
      resizeToAvoidBottomInset: true,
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
                    Text('Use a conta Microsoft do Xbox. Você só faz isso uma vez.',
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
                  child: Stack(children: [
                    // O WebView fica sempre montado; só aparece quando está na página de login.
                    Positioned.fill(
                      child: IgnorePointer(
                        ignoring: !_showPage,
                        child: Opacity(opacity: _showPage ? 1 : 0, child: _webView()),
                      ),
                    ),
                    if (!_showPage)
                      Positioned.fill(
                        child: Panel(
                          child: Center(
                            child: _error
                                ? Column(mainAxisSize: MainAxisSize.min, children: [
                                    const Icon(Icons.wifi_off, color: kGold, size: 40),
                                    const SizedBox(height: 12),
                                    const Text('Não foi possível abrir o login.',
                                        style: TextStyle(color: kInk, fontSize: 15)),
                                    const SizedBox(height: 16),
                                    NeonButton(
                                        label: 'Tentar de novo',
                                        icon: Icons.refresh,
                                        primary: true,
                                        onTap: _retry),
                                  ])
                                : Column(mainAxisSize: MainAxisSize.min, children: [
                                    CircularProgressIndicator(color: a),
                                    const SizedBox(height: 16),
                                    const Text('Verificando sua conta…',
                                        style: TextStyle(color: kInkSoft, fontSize: 14)),
                                  ]),
                          ),
                        ),
                      ),
                  ]),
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

  Widget _webView() {
    return InAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(_kLoginUrl)),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        domStorageEnabled: true,
        databaseEnabled: true,
        thirdPartyCookiesEnabled: true,
        useShouldOverrideUrlLoading: true,
        supportMultipleWindows: false,
        supportZoom: false,
        // Mesmo navegador dos jogos, para o site do Xbox aceitar a sessão.
        userAgent: kUaDesktop,
      ),
      onWebViewCreated: (c) => _web = c,
      onLoadStart: (c, u) => _onUrl(u),
      onLoadStop: (c, u) => _onUrl(u),
      onUpdateVisitedHistory: (c, u, _) => _onUrl(u),
      onReceivedError: (c, req, err) {
        if (req.isForMainFrame == true && !_done && mounted) {
          setState(() {
            _error = true;
            _showPage = false;
          });
        }
      },
      // Ignora links de outros apps (ms-xbl://, intent://...) que dariam erro.
      shouldOverrideUrlLoading: (c, action) async {
        final s = action.request.url?.scheme ?? '';
        const ok = ['http', 'https', 'about', 'data', 'blob'];
        return ok.contains(s) ? NavigationActionPolicy.ALLOW : NavigationActionPolicy.CANCEL;
      },
    );
  }
}
