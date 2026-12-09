import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../config.dart';
import '../models.dart';
import '../state.dart';
import '../widgets/common.dart';
import '../widgets/loading_overlay.dart';

class _MenuItem {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;
  const _MenuItem(this.icon, this.label, this.onTap, {this.primary = false});
}

/// Abre o jogo/app da nuvem DENTRO do app, em tela cheia e na horizontal.
/// Ao sair, o app volta sozinho para a vertical.
/// Injeta o script do stream (FSR/nitidez, HUD, esticar tela, ocultar menu e avisos do Ryzen).
class CloudPlayer extends StatefulWidget {
  final CloudItem item;
  final AppState state;
  const CloudPlayer({super.key, required this.item, required this.state});

  @override
  State<CloudPlayer> createState() => _CloudPlayerState();
}

class _CloudPlayerState extends State<CloudPlayer> {
  InAppWebViewController? _web;
  String? _script;
  int _progress = 0;
  bool _menu = false;
  bool _hud = false;
  int _sel = 0;

  // Tela de carregamento: só some quando o vídeo do stream (WebRTC) está rodando de verdade.
  bool _ready = false; // sessão iniciada
  bool _login = false; // página de login (precisa aparecer para o usuário entrar)
  int _ticks = 0;
  int _okTicks = 0; // leituras seguidas com o stream rodando
  String? _queue; // texto da fila lido do site
  String? _error; // aviso de erro lido do site
  final DateTime _t0 = DateTime.now();
  Timer? _poll;

  static const _ptr = MethodChannel('ryzengx/pointer');

  AppState get _s => widget.state;

  final List<String> _nlog = []; // erros do WebView (rede, HTTP, console) de sites comuns

  void _nadd(String t) {
    if (_nlog.length < 120) _nlog.add(t.length > 300 ? t.substring(0, 300) : t);
  }

  Future<void> _copyDiag() async {
    final r = await _web?.evaluateJavascript(
        source: 'window.__ryzenDiag ? window.__ryzenDiag() : "sem diagnóstico (a página ainda não carregou o script)"');
    final txt = '${r ?? ''}\n--- nativo (WebView) ---\n${_nlog.join('\n')}';
    await Clipboard.setData(ClipboardData(text: txt));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Diagnóstico copiado. Cole na conversa.'), duration: Duration(seconds: 3)),
    );
  }

  // Site comum (fora do xbox.com), como o FivePlay: abre com navegador de PC (UA do Windows + ryzen_pcweb.js).
  bool get _isWeb {
    if (!widget.item.isApp) return false;
    final h = (WebUri(widget.item.url).host).toLowerCase();
    return !(h == 'xbox.com' || h.endsWith('.xbox.com'));
  }

  @override
  void initState() {
    super.initState();
    _s.markPlayed(widget.item);
    _s.addListener(_pushCfg);
    SystemChrome.setPreferredOrientations(_s.gameOrientations);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    WakelockPlus.enable();
    _loadScript();
    _poll = Timer.periodic(const Duration(milliseconds: 700), (_) => _check());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _s.removeListener(_pushCfg);
    _ptr.invokeMethod('release').catchError((_) {});
    WakelockPlus.disable();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    super.dispose();
  }

  // Lê o estado da página: stream rodando, linha da fila e avisos de erro.
  static const String _probeJs = r"""(function(){
var ok=false,vs=document.querySelectorAll('video');
for(var i=0;i<vs.length;i++){var v=vs[i];
 if(v.srcObject&&v.videoWidth>=640&&v.readyState>=2&&!v.paused&&v.currentTime>1)ok=true;}
var q='',e='';
try{var ls=((document.body&&document.body.innerText)||'').split('\n');
 for(var j=0;j<ls.length;j++){var l=ls[j].trim();if(l.length<4||l.length>110)continue;
  if(!q&&/\d/.test(l)&&/(fila|queue|espera|wait|posi[cç][aã]o|position|minuto|minute)/i.test(l))q=l;
}
 var ds=document.querySelectorAll('[role=alert],[role=alertdialog],[role=dialog]');
 for(var k=0;k<ds.length&&!e;k++){var r=ds[k].getBoundingClientRect();if(!r.width||!r.height)continue;
  var dl=(ds[k].innerText||'').split('\n');
  for(var n=0;n<dl.length;n++){var x2=dl[n].trim();
   if(x2.length>3&&x2.length<=110&&/(erro|error|n[aã]o foi poss[ií]vel|couldn.t|went wrong|deu errado|tente novamente|try again|indispon[ií]vel|unavailable)/i.test(x2)){e=x2;break;}}}
}catch(x){}
return JSON.stringify({ok:ok,q:q,e:e,h:location.hostname});})()""";

  Future<void> _check() async {
    if (_ready || _web == null || !mounted) return;
    try {
      final r = await _web!.evaluateJavascript(source: _probeJs);
      if (r == null || !mounted) return;
      var t = r.toString();
      if (t.startsWith('"')) t = jsonDecode(t) as String;
      final m = jsonDecode(t) as Map;
      final h = (m['h'] ?? '').toString();
      final login = h.contains('login.') || h.contains('microsoftonline') || h.contains('live.com');
      bool ok;
      if (widget.item.isApp) {
        ok = _progress >= 100 && ++_ticks >= 3;
      } else {
        // precisa de 2 leituras seguidas (~1,4 s) com o stream rodando
        _okTicks = m['ok'] == true ? _okTicks + 1 : 0;
        ok = _okTicks >= 2;
      }
      if (ok) {
        setState(() => _ready = true);
        // libera o som (ficou mudo durante a entrada para não tocar o som do Xbox)
        _web?.evaluateJavascript(source: 'window.__ryzenUnmute&&window.__ryzenUnmute()');
        // stream da nuvem rodando = conta Microsoft logada (caso tenha tocado em "Entrar depois")
        if (!widget.item.isApp && !_s.loggedIn) _s.setLoggedIn(true);
        return;
      }
      String? clean(Object? x) {
        final v = (x ?? '').toString().trim();
        return v.isEmpty ? null : v;
      }
      final q = clean(m['q']), e = clean(m['e']);
      if (login != _login || q != _queue || e != _error) {
        setState(() {
          _login = login;
          _queue = q;
          _error = e;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadScript() async {
    if (_isWeb) {
      final w = await rootBundle.loadString('assets/js/ryzen_pcweb.js');
      if (!mounted) return;
      setState(() => _script = w);
      return;
    }
    final js = await rootBundle.loadString('assets/js/ryzen_stream.js');
    if (!mounted) return;
    setState(() => _script = 'window.__RYZEN_CFG=${jsonEncode(_s.streamCfg)};\n$js');
  }

  // Muda FSR/nitidez/esticar/ocultar com o jogo já rodando.
  void _pushCfg() {
    _web?.evaluateJavascript(
        source: 'window.__ryzenApply&&window.__ryzenApply(${jsonEncode(_s.streamCfg)})');
    // Teclado Real/Simulado passa a valer na hora (antes só era enviado quando a captura reiniciava —
    // trocar no menu com o jogo aberto deixava o nativo no modo antigo e o teclado "parava").
    _ptr.invokeMethod('keyMode', _s.keySim).catchError((_) {});
    if (mounted) setState(() {});
  }

  void _setMenu(bool v) {
    setState(() {
      _menu = v;
      _sel = 0;
    });
    // com o menu aberto o jogo não recebe nenhum comando do controle
    _web?.evaluateJavascript(
        source: v
            ? "document.documentElement.setAttribute('data-ryzen-menu','1');try{document.exitPointerLock&&document.exitPointerLock()}catch(e){};window.__ryzenKeysRelease&&window.__ryzenKeysRelease()"
            : "document.documentElement.removeAttribute('data-ryzen-menu');setTimeout(function(){window.__ryzenRelock&&window.__ryzenRelock()},150)");
    // O nativo para de sequestrar as teclas enquanto o menu está aberto — sem isso elas continuavam
    // indo para o jogo mesmo com a interface na frente (e uma tecla podia ficar "presa" no jogo).
    _ptr.invokeMethod('keysGate', !v).catchError((_) {});
  }

  void _toggleHud() {
    _hud = !_hud;
    _web?.evaluateJavascript(source: 'window.__ryzenHudToggle&&window.__ryzenHudToggle()');
    setState(() {});
  }

  // Copia uma lista dos elementos do site nos cantos da tela (para eu ajustar o que é escondido).
  Future<void> _copyReport() async {
    final r = await _web?.evaluateJavascript(
        source: 'window.__ryzenReport ? window.__ryzenReport() : "sem relatório (abra um jogo do Ryzen)"');
    await Clipboard.setData(ClipboardData(text: r?.toString() ?? ''));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Diagnóstico copiado. Cole na conversa.'), duration: Duration(seconds: 3)),
    );
  }

  List<_MenuItem> _items() {
    final s = _s;
    const sharpNames = ['sem nitidez', 'leve', 'média', 'forte'];
    if (_isWeb) {
      // site comum: sem opções do stream (FSR, mouse do xCloud, etc.)
      return [
        _MenuItem(Icons.play_arrow_rounded, 'Continuar', () => _setMenu(false), primary: true),
        _MenuItem(Icons.bug_report_outlined, 'Copiar diagnóstico', () {
          _setMenu(false);
          _copyDiag();
        }),
        _MenuItem(Icons.refresh, 'Recarregar a página', () {
          _setMenu(false);
          _web?.reload();
        }),
        _MenuItem(Icons.exit_to_app, 'Sair e voltar', () => Navigator.of(context).pop()),
      ];
    }
    return [
      _MenuItem(Icons.play_arrow_rounded, 'Continuar', () => _setMenu(false), primary: true),
      _MenuItem(Icons.fit_screen, 'Esticar tela: ${s.stretch ? 'Ligado' : 'Desligado'}',
          () => s.setStretch(!s.stretch)),
      _MenuItem(Icons.auto_awesome,
          s.fsr ? 'FSR: ${sharpNames[s.sharp]}' : 'FSR: desligado', s.cycleQuality),
      if (!s.padMode) ...[
        _MenuItem(Icons.mouse, 'Sensibilidade do mouse: ${s.mouseSens.toStringAsFixed(0)}x', s.cycleSens),
        _MenuItem(Icons.keyboard, 'Teclado: ${s.keySim ? 'Simulado' : 'Real'}', s.toggleKeyMode),
      ],
      if (s.gameMode == 0)
        _MenuItem(Icons.sports_esports, 'Teclado como controle: ${s.kbPad ? 'Ligado' : 'Desligado'}',
            s.toggleKbPad),
      _MenuItem(Icons.speed, 'Estatísticas: ${_hud ? 'Ligadas' : 'Desligadas'}', _toggleHud),
      _MenuItem(Icons.bug_report_outlined, 'Copiar diagnóstico', _copyReport),
      _MenuItem(Icons.exit_to_app, 'Sair e voltar', () => Navigator.of(context).pop()),
    ];
  }

  // Controle (Home ou Select+Start abrem; direcional + A/B navegam)
  dynamic _onPad(List<dynamic> args) {
    final k = args.isNotEmpty ? args[0].toString() : '';
    if (k == 'toggle') {
      _setMenu(!_menu);
    } else if (_menu) {
      final items = _items();
      if (k == 'down') {
        setState(() => _sel = (_sel + 1) % items.length);
      } else if (k == 'up') {
        setState(() => _sel = (_sel + items.length - 1) % items.length);
      } else if (k == 'a') {
        items[_sel].onTap();
      } else if (k == 'b') {
        _setMenu(false);
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final a = accentOf(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _setMenu(!_menu);
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(children: [
          if (_script == null)
            const Positioned.fill(child: ColoredBox(color: Colors.black))
          else
            Positioned.fill(child: _webView()),
          if (_progress < 100 || _script == null)
            Positioned(
              top: 0, left: 0, right: 0,
              child: LinearProgressIndicator(
                value: _script == null ? null : _progress / 100,
                minHeight: 3,
                color: a,
                backgroundColor: Colors.transparent,
              ),
            ),
          // Tela de carregamento por cima do site até a sessão iniciar.
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 450),
              child: (_ready || _login)
                  ? const SizedBox.shrink()
                  : LoadingOverlay(
                      key: const ValueKey('loading'),
                      item: widget.item,
                      status: widget.item.isApp
                          ? (_progress < 100 ? 'Abrindo…' : 'Carregando…')
                          : _error != null
                              ? 'O Xbox informou um problema'
                              : _queue != null
                                  ? 'Na fila…'
                                  : (_progress < 100 ? 'Abrindo o Ryzen Cloud…' : 'Iniciando a sessão…'),
                      progress: _progress < 100 && _script != null ? _progress / 100 : null,
                      startedAt: _t0,
                      queueText: _queue,
                      errorText: _error,
                    ),
            ),
          ),
          // Botão discreto para abrir o menu (o botão Voltar do celular também abre).
          Positioned(
            top: 6, left: 6,
            child: SafeArea(
              child: GestureDetector(
                onTap: () => _setMenu(!_menu),
                child: Container(
                  width: 38, height: 38,
                  decoration: const BoxDecoration(color: Color(0x66000000), shape: BoxShape.circle),
                  child: const Icon(Icons.menu, color: Colors.white70, size: 20),
                ),
              ),
            ),
          ),
          if (_menu) _menuOverlay(),
        ]),
      ),
    );
  }

  // Página inicial/lista de jogos do Ryzen Cloud: bloqueada durante o jogo (login da Microsoft não é afetado).
  bool _isRyzenHome(WebUri? u) {
    if (u == null || widget.item.isApp) return false;
    final host = u.host.toLowerCase();
    if (host != 'play.xbox.com' && host != 'www.xbox.com' && host != 'xbox.com') return false;
    String norm(String x) {
      var p = x.toLowerCase();
      p = p.replaceFirst(RegExp(r'^/[a-z]{2}-[a-z]{2}(?=/|$)'), ''); // prefixo de idioma, ex.: /pt-BR
      while (p.endsWith('/')) {
        p = p.substring(0, p.length - 1);
      }
      return p;
    }
    final target = norm(u.path);
    // se o próprio jogo abre nessa página (ex.: xbox.com/play), deixa passar
    final own = WebUri(widget.item.url);
    if (own.host.toLowerCase() == host && norm(own.path) == target) return false;
    return target.isEmpty ||
        target == '/play' ||
        target == '/play/games' ||
        target == '/play/library' ||
        target == '/play/launch';
  }

  Widget _webView() {
    return InAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(widget.item.url)),
      initialUserScripts: UnmodifiableListView<UserScript>([
        if (!widget.item.isApp)
          UserScript(source: _kIntroMuteJs, injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START),
        UserScript(
          source: _script!,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        ),
      ]),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        javaScriptCanOpenWindowsAutomatically: true,
        supportMultipleWindows: false,
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        domStorageEnabled: true,
        databaseEnabled: true,
        thirdPartyCookiesEnabled: true,
        hardwareAcceleration: true,
        useWideViewPort: true,
        loadWithOverviewMode: true,
        supportZoom: false,
        builtInZoomControls: false,
        displayZoomControls: false,
        useShouldOverrideUrlLoading: true,
        // PC e Celular usam o MESMO navegador (Edge de PC): é com ele que o site entrega os controles de toque.
        // A diferença entre os modos está nos dados separados e no que o script do stream liga/desliga.
        userAgent: kUaDesktop,
        mixedContentMode: MixedContentMode.MIXED_CONTENT_ALWAYS_ALLOW,
        isInspectable: true, // depuração pelo chrome://inspect (USB)
      ),
      onWebViewCreated: (c) {
        _web = c;
        c.addJavaScriptHandler(handlerName: 'ryzenPad', callback: _onPad);
        // O jogo "travou" ou "soltou" o mouse: liga/desliga a captura nativa (sem limite de borda)
        c.addJavaScriptHandler(
          handlerName: 'ryzenLock',
          callback: (args) {
            final on = args.isNotEmpty && args[0] == true;
            if (on && _s.nativeMouse && !_s.padMode) {
              _ptr.invokeMethod('keyMode', _s.keySim).catchError((_) {});
              _ptr.invokeMethod('capture').catchError((_) {});
            } else {
              _ptr.invokeMethod('release').catchError((_) {});
            }
            return null;
          },
        );
      },
      onConsoleMessage: (c, m) {
        if (_isWeb && (m.messageLevel == ConsoleMessageLevel.ERROR || m.messageLevel == ConsoleMessageLevel.WARNING)) {
          _nadd('console: ${m.message}');
        }
      },
      onReceivedError: (c, req, err) {
        if (_isWeb) _nadd('rede: ${req.url} — ${err.description}');
      },
      onReceivedHttpError: (c, req, res) {
        if (_isWeb) _nadd('http ${res.statusCode}: ${req.url}');
      },
      onProgressChanged: (c, p) {
        if (mounted) setState(() => _progress = p);
      },
      // Microfone (chat de voz) e câmera quando o site pedir.
      onPermissionRequest: (c, req) async => PermissionResponse(
        resources: req.resources,
        action: PermissionResponseAction.GRANT,
      ),
      // Ignora links de outros apps (ms-xbl://, intent://...) que dariam erro.
      shouldOverrideUrlLoading: (c, action) async {
        final u = action.request.url;
        final s = u?.scheme ?? '';
        const ok = ['http', 'https', 'about', 'data', 'blob', 'file'];
        if (!ok.contains(s)) return NavigationActionPolicy.CANCEL;
        if (action.isForMainFrame && _isRyzenHome(u)) return NavigationActionPolicy.CANCEL;
        return NavigationActionPolicy.ALLOW;
      },
    );
  }

  Widget _menuOverlay() {
    final items = _items();
    return Positioned.fill(
      child: GestureDetector(
        onTap: () => _setMenu(false),
        child: Container(
          color: const Color(0xCC000000),
          alignment: Alignment.center,
          child: GestureDetector(
            onTap: () {},
            child: Panel(
              radius: 28,
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
              child: SingleChildScrollView(
                child: SizedBox(
                  width: 500,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(widget.item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: kInk, fontSize: 18, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 12),
                    Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
                      for (var i = 0; i < items.length; i++)
                        SizedBox(
                          width: 236,
                          child: NeonButton(
                            label: items[i].label,
                            icon: items[i].icon,
                            primary: items[i].primary,
                            selected: i == _sel,
                            onTap: items[i].onTap,
                          ),
                        ),
                    ]),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Deixa a página muda enquanto a sessão está entrando (sem o som do Xbox). O app chama
/// window.__ryzenUnmute() quando o stream começa, e só o áudio do jogo volta.
const String _kIntroMuteJs = r"""(function(){
if(window.__ryzenIntroMute!==undefined)return;
window.__ryzenIntroMute=true;
var ctxs=[];
function hush(m){if(window.__ryzenIntroMute&&!m.muted){m.muted=true;m.__ryzenMuted=true;}}
var P=HTMLMediaElement.prototype,op=P.play;
P.play=function(){hush(this);return op.apply(this,arguments);};
function wrap(name){var A=window[name];if(!A)return;
 var W=function(a,b){var c=arguments.length?new A(a,b):new A();ctxs.push(c);
  if(window.__ryzenIntroMute){try{c.suspend()}catch(x){}}return c;};
 W.prototype=A.prototype;try{Object.setPrototypeOf(W,A)}catch(x){}window[name]=W;}
wrap('AudioContext');wrap('webkitAudioContext');
var t=setInterval(function(){if(!window.__ryzenIntroMute){clearInterval(t);return;}
 document.querySelectorAll('video,audio').forEach(hush);
 ctxs.forEach(function(c){if(c.state==='running'){try{c.suspend()}catch(x){}}});},200);
window.__ryzenUnmute=function(){window.__ryzenIntroMute=false;
 document.querySelectorAll('video,audio').forEach(function(m){
  if(m.__ryzenMuted&&(m.srcObject||!m.paused))m.muted=false;m.__ryzenMuted=false;});
 ctxs.forEach(function(c){try{c.resume()}catch(x){}});};
})();""";
