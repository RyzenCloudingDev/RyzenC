import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../gfn/gfn.dart';
import '../models.dart';
import '../state.dart';
import '../widgets/common.dart';
import '../widgets/loading_overlay.dart';
import '../widgets/fortnite_pad.dart';
import '../widgets/virtual_pad.dart';

const _kViewType = 'ryzen/gfn_view';

/// Jogo rodando pelo GeForce NOW: sessão e WebRTC no motor Kotlin; o vídeo é uma view nativa
/// (com nitidez adaptativa). Teclado, mouse e controle físicos vão direto ao servidor.
class GfnPlayer extends StatefulWidget {
  final CloudItem item;
  final AppState state;
  const GfnPlayer({super.key, required this.item, required this.state});
  @override
  State<GfnPlayer> createState() => _GfnPlayerState();
}

class _GfnPlayerState extends State<GfnPlayer> {
  final DateTime _t0 = DateTime.now();
  StreamSubscription<GfnEvent>? _sub;
  StreamSubscription<void>? _menuSub;
  StreamSubscription<bool>? _pipSub;
  MethodChannel? _viewCh;

  String _status = 'Verificando sua conta…';
  String? _queue;
  String? _error;
  bool _connected = false;
  bool _menu = false;
  bool _showStats = false;
  bool _pip = false; // jogo na janela flutuante: só o vídeo, sem controles
  int _sel = 0;
  Map<String, dynamic> _stats = const {};

  AppState get _s => widget.state;

  /// Só no Fortnite: layout de toque próprio (teclado + mouse virtuais).
  bool get _fortnite => widget.item.title.toLowerCase().contains('fortnite');

  @override
  void initState() {
    super.initState();
    _s.markPlayed(widget.item);
    SystemChrome.setPreferredOrientations(_s.gameOrientations);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    WakelockPlus.enable();
    Gfn.init();
    _sub = Gfn.events.listen(_onEvent);
    _menuSub = Gfn.menu.listen((_) => mounted ? _setMenu(!_menu) : null);
    _pipSub = Gfn.pip.listen((v) {
      if (mounted) setState(() => _pip = v);
    });
    Gfn.start(_s.sessionArgs(widget.item)).catchError((e) => _fail(e));
  }

  @override
  void dispose() {
    _sub?.cancel();
    _menuSub?.cancel();
    _pipSub?.cancel();
    Gfn.stop().catchError((_) {});
    WakelockPlus.disable();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations(
        [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    super.dispose();
  }

  void _fail(Object e) {
    if (!mounted) return;
    final m = e.toString().replaceFirst('PlatformException', '').trim();
    setState(() => _error = m);
  }

  void _onEvent(GfnEvent ev) {
    if (!mounted) return;
    final d = ev.data;
    switch (ev.name) {
      case 'stage':
        const names = {
          'auth': 'Verificando sua conta…',
          'region': 'Procurando o melhor servidor…',
          'session': 'Reservando um servidor…',
          'queue': 'Na fila…',
          'signaling': 'Conectando ao servidor…',
          'webrtc': 'Negociando a conexão…',
          'ice': 'Abrindo o vídeo…',
          'connected': 'Conectado',
        };
        setState(() => _status = names[d['stage']] ?? _status);
        break;
      case 'region':
        final ping = (d['ping'] as num?)?.toInt() ?? -1;
        final q = (d['queue'] as num?)?.toInt() ?? -1;
        setState(() => _status = 'Servidor ${d['name']}'
            '${ping >= 0 ? ' · $ping ms' : ''}${q > 0 ? ' · fila $q' : ''}');
        break;
      case 'queue':
        final pos = (d['position'] as num?)?.toInt() ?? 0;
        setState(() => _queue = pos > 0 ? 'Na fila · posição $pos' : 'Alocando o servidor…');
        break;
      case 'state':
        final st = (d['state'] ?? '').toString();
        if (st == 'connected') {
          setState(() {
            _connected = true;
            _queue = null;
          });
        } else if (st == 'closed') {
          setState(() => _error = _connected
              ? 'A conexão com o jogo foi encerrada.'
              : 'O servidor encerrou a conexão (${d['message'] ?? ''}).');
        }
        break;
      case 'error':
        setState(() => _error = (d['message'] ?? 'Erro ao iniciar o jogo').toString());
        break;
      case 'stats':
        if (_showStats) setState(() => _stats = d);
        break;
    }
  }

  // ---------- menu (Home do controle, Select+Start, botão ☰ ou Voltar) ----------

  void _setMenu(bool v) {
    setState(() {
      _menu = v;
      _sel = 0;
    });
    Gfn.keysGate(!v).catchError((_) {});
  }

  List<(IconData, String, VoidCallback)> _items() {
    const sharpNames = ['desligada', 'leve', 'média', 'forte'];
    return [
      (Icons.play_arrow_rounded, 'Continuar', () => _setMenu(false)),
      (Icons.gamepad, 'Controle na tela: ${_s.vpad ? 'Ligado' : 'Desligado'}', () => _s.setVpad(!_s.vpad)),
      (Icons.touch_app, 'Toque como mouse: ${_s.touchMouse ? 'Ligado' : 'Desligado'}',
          () => _s.setTouchMouse(!_s.touchMouse)),
      (Icons.fit_screen, 'Esticar tela: ${_s.fill ? 'Ligado' : 'Desligado'}', () {
        _s.setFill(!_s.fill);
        _viewCh?.invokeMethod('fill', _s.fill).catchError((_) => null);
      }),
      (Icons.auto_awesome, 'Nitidez: ${sharpNames[_s.sharp]}', () {
        _s.cycleSharp();
        _viewCh?.invokeMethod('sharp', _s.sharp).catchError((_) => null);
      }),
      (Icons.mouse, 'Sensibilidade do mouse: ${_s.mouseSens.toStringAsFixed(0)}x', () {
        _s.cycleSens();
        Gfn.setSens(_s.mouseSens / 6.0).catchError((_) {});
      }),
      (Icons.speed, 'Estatísticas: ${_showStats ? 'Ligado' : 'Desligado'}',
          () => setState(() => _showStats = !_showStats)),
      (Icons.exit_to_app, 'Sair e voltar', () => Navigator.of(context).pop()),
    ];
  }

  KeyEventResult _menuKey(FocusNode n, KeyEvent e) {
    if (!_menu || e is! KeyDownEvent) return KeyEventResult.ignored;
    final items = _items();
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowDown) {
      setState(() => _sel = (_sel + 1) % items.length);
    } else if (k == LogicalKeyboardKey.arrowUp) {
      setState(() => _sel = (_sel + items.length - 1) % items.length);
    } else if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.gameButtonA) {
      items[_sel].$3();
    } else if (k == LogicalKeyboardKey.gameButtonB || k == LogicalKeyboardKey.escape) {
      _setMenu(false);
    } else {
      return KeyEventResult.ignored;
    }
    setState(() {});
    return KeyEventResult.handled;
  }

  // ---------- tela ----------

  Widget _video() {
    final params = <String, dynamic>{'sharp': _s.sharp, 'fill': _s.fill};
    return PlatformViewLink(
      viewType: _kViewType,
      surfaceFactory: (context, controller) => AndroidViewSurface(
        controller: controller as AndroidViewController,
        gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{},
        hitTestBehavior: PlatformViewHitTestBehavior.transparent,
      ),
      onCreatePlatformView: (p) {
        return PlatformViewsService.initExpensiveAndroidView(
          id: p.id,
          viewType: _kViewType,
          layoutDirection: TextDirection.ltr,
          creationParams: params,
          creationParamsCodec: const StandardMessageCodec(),
          onFocus: () => p.onFocusChanged(true),
        )
          ..addOnPlatformViewCreatedListener((id) {
            p.onPlatformViewCreated(id);
            _viewCh = MethodChannel('ryzen/gfn_view_$id');
          })
          ..create();
      },
    );
  }

  Widget _touchMouse() {
    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onPanUpdate: (d) => Gfn.mouseMove((d.delta.dx * 1.6).round(), (d.delta.dy * 1.6).round()).catchError((_) {}),
        onTap: () async {
          await Gfn.mouseButton(1, true);
          await Gfn.mouseButton(1, false);
        },
        onLongPress: () async {
          await Gfn.mouseButton(3, true);
          await Gfn.mouseButton(3, false);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = _connected;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _setMenu(!_menu);
      },
      child: Focus(
        autofocus: true,
        onKeyEvent: _menuKey,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(children: [
            Positioned.fill(child: _video()),
            if (ready && !_pip && !_menu && _s.touchMouse && !(_fortnite && _s.vpad)) _touchMouse(),
            if (ready && !_pip && !_menu && _s.vpad)
              Positioned.fill(child: _fortnite ? const FortnitePad() : const VirtualPad()),
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 450),
                child: ready && _error == null
                    ? const SizedBox.shrink()
                    : LoadingOverlay(
                        key: const ValueKey('loading'),
                        item: widget.item,
                        status: _error != null
                            ? 'Não foi possível abrir o jogo'
                            : _queue != null
                                ? 'Na fila…'
                                : _status,
                        progress: null,
                        startedAt: _t0,
                        queueText: _error == null ? _queue : null,
                        errorText: _error,
                      ),
              ),
            ),
            if (_showStats && ready && !_pip) _statsBox(),
            if (!_pip)
              Positioned(
              top: 6,
              left: 6,
              child: SafeArea(
                child: GestureDetector(
                  onTap: () => _setMenu(!_menu),
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: const BoxDecoration(color: Color(0x66000000), shape: BoxShape.circle),
                    child: const Icon(Icons.menu, color: Colors.white70, size: 20),
                  ),
                ),
              ),
            ),
            if (_menu && !_pip) _menuOverlay(),
          ]),
        ),
      ),
    );
  }

  Widget _statsBox() {
    final s = _stats;
    final lines = <String>[
      if (s['w'] != null) '${s['w']}x${s['h']} @ ${s['fps'] ?? '-'} fps',
      if (s['kbps'] != null) '${((s['kbps'] as num) / 1000).toStringAsFixed(1)} Mbps',
      if (s['rttMs'] != null) 'ping ${s['rttMs']} ms',
      if (s['lost'] != null) 'perdidos ${s['lost']}',
    ];
    return Positioned(
      top: 8,
      right: 12,
      child: SafeArea(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: const Color(0x99000000), borderRadius: BorderRadius.circular(10)),
          child: Text(lines.join('\n'),
              textAlign: TextAlign.right, style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
        ),
      ),
    );
  }

  Widget _menuOverlay() {
    final a = accentOf(context);
    final items = _items();
    return Positioned.fill(
      child: GestureDetector(
        onTap: () => _setMenu(false),
        child: Container(
          color: const Color(0xaa000000),
          alignment: Alignment.center,
          child: GestureDetector(
            onTap: () {},
            child: SizedBox(
              width: 360,
              child: Panel(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
                child: SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (var i = 0; i < items.length; i++)
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          items[i].$3();
                          setState(() {});
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            color: i == _sel ? a.withAlpha(60) : Colors.transparent,
                          ),
                          child: Row(children: [
                            Icon(items[i].$1, color: kGold, size: 20),
                            const SizedBox(width: 12),
                            Expanded(child: Text(items[i].$2, style: const TextStyle(color: kInk, fontSize: 14.5))),
                          ]),
                        ),
                      ),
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
