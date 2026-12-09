import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../engine/engine.dart';
import '../engine/engine_native.dart';
import '../engine/engine_titles.dart';
import '../engine/stream_errors.dart';
import '../models.dart';
import '../state.dart';
import '../widgets/common.dart';
import '../widgets/loading_overlay.dart';

const _kViewType = 'ryzen/native_view';

/// Modo PC: o jogo roda pelo motor do XStreaming (sem o site do Xbox). O vídeo é uma view nativa
/// (WebRTC com FSR) e teclado, mouse e controle vão direto ao servidor pelo MainActivity.
class EnginePlayer extends StatefulWidget {
  final CloudItem item;
  final AppState state;
  final String productId;
  const EnginePlayer({super.key, required this.item, required this.state, required this.productId});
  @override
  State<EnginePlayer> createState() => _EnginePlayerState();
}

class _EnginePlayerState extends State<EnginePlayer> {
  static const _ptr = MethodChannel('ryzengx/pointer');

  final DateTime _t0 = DateTime.now();
  StreamSubscription<MapEntry<String, Map<String, dynamic>>>? _sub;
  Timer? _poll;
  Timer? _watchdog;
  bool _polling = false;
  DateTime _last = DateTime.now();

  String _status = 'Conectando ao Xbox…';
  String? _queue;
  String? _error;
  String _stage = '';
  bool _supportsMkb = false;
  Map<String, dynamic>? _view; // como desenhar (vem do motor)
  String? _url; // stream do WebRTC (existe depois de conectar)
  bool _connected = false;
  int _auto = 0;
  MethodChannel? _viewCh;

  bool _menu = false;
  int _sel = 0;

  AppState get _s => widget.state;
  double get _sens => _s.mouseSens / 6.0; // 6x (padrão do app) = 100% no motor

  @override
  void initState() {
    super.initState();
    _s.markPlayed(widget.item);
    SystemChrome.setPreferredOrientations(_s.gameOrientations);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    WakelockPlus.enable();
    _ptr.setMethodCallHandler(_onNative);
    Engine.init();
    NativeEngine.hook();
    _sub = NativeEngine.events.listen(_onEvent);
    _poll = Timer.periodic(const Duration(milliseconds: 150), (_) => _pollEvents());
    // sem sinal do motor por 2 min (fora da fila): mostra em que etapa travou
    _watchdog = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || _connected || _error != null || _queue != null) return;
      if (_view != null && DateTime.now().difference(_last).inSeconds > 120) {
        _fail('Travou na etapa “${_stage.isEmpty ? 'início' : _stage}” (sem resposta há 2 min).');
      }
    });
    _run();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _watchdog?.cancel();
    _sub?.cancel();
    _ptr.setMethodCallHandler(null);
    _ptr.invokeMethod('engine', {'on': false}).catchError((_) => null);
    NativeEngine.stop().catchError((_) {});
    WakelockPlus.disable();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    super.dispose();
  }

  // ---------- sessão ----------

  void _say(String s) {
    if (mounted) setState(() => _status = s);
  }

  void _fail(Object e) {
    if (!mounted) return;
    final raw = e.toString().replaceFirst('PlatformException', '').trim();
    if (_retry(raw)) return;
    setState(() => _error = friendlyStreamError(raw));
  }

  // erro passageiro do servidor: tenta de novo sozinho, até 2 vezes
  bool _retry(String msg) {
    if (_connected || _auto >= 2 || !isTransientStreamError(msg)) return false;
    _auto++;
    setState(() => _queue = 'A Microsoft não respondeu. Tentando de novo ($_auto/2)…');
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted && _error == null && !_connected) _startStream();
    });
    return true;
  }

  Future<void> _run() async {
    try {
      _say('Conectando ao Xbox…');
      if (!await Engine.initSession().timeout(const Duration(seconds: 40))) {
        _fail('Sua conta do modo PC não está conectada. Saia, vá em Configurações › Sair de tudo e entre de novo.');
        return;
      }
      _say('Procurando o jogo na sua conta…');
      final item = await EngineTitles.find(widget.productId);
      if (item == null) {
        _fail('Este jogo não está disponível no xCloud para a sua conta.');
        return;
      }
      if (item['playable'] != true) {
        _fail('Sua conta não tem direito de jogar este título (precisa do Game Pass ou ter o jogo).');
        return;
      }
      _supportsMkb = item['supportsMkb'] == true;
      _titleId = item['titleId'].toString();
      _say('Liberando sessões antigas…');
      try {
        await Engine.cleanup().timeout(const Duration(seconds: 15));
      } catch (_) {}
      await _startStream();
    } catch (e) {
      _fail(e);
    }
  }

  String? _titleId;

  Future<void> _startStream() async {
    if (_titleId == null) return;
    setState(() {
      _error = null;
      _connected = false;
      _url = null;
      _view = null;
      _stage = '';
      _status = 'Iniciando a sessão…';
      _last = DateTime.now();
    });
    try {
      final settings = <String, dynamic>{
        'resolution': 1080, // o servidor trata o cliente como PC
        'fsr': _s.fsr,
        'fsr_display_options': {'sharpness': _s.sharp},
        'smart_frame_generation': false,
        'native_touch': false,
        // teclado e mouse de verdade nos jogos que aceitam (relatórios MKB do xCloud)
        'native_mkb_enabled': _supportsMkb,
      };
      final r = await NativeEngine.start(_titleId!, settings)
          .timeout(const Duration(seconds: 25), onTimeout: () => throw 'o motor não respondeu em 25 s');
      if (!mounted) return;
      setState(() => _view = Map<String, dynamic>.from((r['view'] as Map?) ?? const {}));
      // a partir daqui o MainActivity manda teclado, mouse e controle direto ao motor
      _ptr.invokeMethod('engine', {'on': true, 'mkb': _supportsMkb, 'sens': _sens}).catchError((_) => null);
    } catch (e) {
      _fail(e);
    }
  }

  Future<void> _pollEvents() async {
    if (_polling || !mounted) return;
    _polling = true;
    try {
      for (final ev in await NativeEngine.poll()) {
        if (!mounted) break;
        _onEvent(ev);
      }
    } catch (_) {
    } finally {
      _polling = false;
    }
  }

  void _onEvent(MapEntry<String, Map<String, dynamic>> ev) {
    if (!mounted) return;
    _last = DateTime.now();
    final d = ev.value;
    switch (ev.key) {
      case 'nativeStage':
        setState(() => _stage = (d['stage'] ?? '').toString());
        break;
      case 'nativeQueue':
        _onQueue(d);
        break;
      case 'nativeStream':
        setState(() => _url = d['url']?.toString());
        _viewCh?.invokeMethod('streamUrl', _url).catchError((_) => null);
        break;
      case 'nativeState':
        final st = (d['state'] ?? '').toString();
        if (st == 'connected') {
          setState(() {
            _connected = true;
            _queue = null;
          });
        } else if (st == 'closed' || st == 'failed') {
          setState(() => _error = _connected
              ? 'A conexão com o jogo foi encerrada.'
              : 'Falha de rede ao conectar ao servidor.');
        }
        break;
      case 'nativeError':
        _fail((d['message'] ?? 'Erro ao iniciar o jogo').toString());
        break;
    }
  }

  void _onQueue(Map<String, dynamic> d) {
    final st = (d['state'] ?? '').toString();
    final wait = (d['estimatedWaitInSeconds'] as num?)?.toInt() ?? 0;
    final pos = (d['position'] as num?)?.toInt() ?? 0;
    String? t;
    if (st == 'WaitingForResources') {
      t = wait > 60
          ? 'Na fila: ~${(wait / 60).ceil()} min'
          : (wait > 0 ? 'Na fila: menos de 1 min' : 'Na fila, aguardando o servidor…');
      if (pos > 0) t += ' · posição $pos';
    } else if (st == 'Provisioning') {
      t = 'Alocando o servidor…';
    } else if (st == 'ReadyToConnect') {
      t = 'Conectando…';
    }
    if (t != null) setState(() => _queue = t);
  }

  // ---------- menu (Home do controle, Select+Start, botão ☰ ou Voltar) ----------

  Future<dynamic> _onNative(MethodCall c) async {
    if (c.method == 'menu' && mounted) _setMenu(!_menu);
    return null;
  }

  void _setMenu(bool v) {
    setState(() {
      _menu = v;
      _sel = 0;
    });
    // com o menu aberto nada vai para o jogo e o ponteiro do mouse volta
    _ptr.invokeMethod('keysGate', !v).catchError((_) => null);
  }

  List<(IconData, String, VoidCallback)> _items() {
    const sharpNames = ['sem nitidez', 'leve', 'média', 'forte'];
    return [
      (Icons.play_arrow_rounded, 'Continuar', () => _setMenu(false)),
      (Icons.fit_screen, 'Esticar tela: ${_s.stretch ? 'Ligado' : 'Desligado'}', () {
        _s.setStretch(!_s.stretch);
        _viewCh?.invokeMethod('objectFit', _s.stretch ? 'fill' : 'contain').catchError((_) => null);
      }),
      (Icons.auto_awesome, _s.fsr ? 'FSR: ${sharpNames[_s.sharp]}' : 'FSR: desligado', () {
        _s.cycleQuality();
        _viewCh?.invokeMethod('fsr', _s.fsr).catchError((_) => null);
        _viewCh?.invokeMethod('sharpness', _s.sharp.toDouble()).catchError((_) => null);
      }),
      (Icons.mouse, 'Sensibilidade do mouse: ${_s.mouseSens.toStringAsFixed(0)}x', () {
        _s.cycleSens();
        _ptr.invokeMethod('engineSens', _sens).catchError((_) => null);
      }),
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
    final params = <String, dynamic>{
      ..._view!,
      'url': _url,
      if (_s.stretch) 'objectFit': 'fill',
    };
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
            _viewCh = MethodChannel('ryzen/native_view_$id');
          })
          ..create();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = _connected && _url != null;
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
            if (_view != null) Positioned.fill(child: _video()),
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
            if (_menu) _menuOverlay(),
          ]),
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
              width: 340,
              child: Panel(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (var i = 0; i < items.length; i++)
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        items[i].$3();
                        setState(() {});
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          color: i == _sel ? a.withAlpha(60) : Colors.transparent,
                        ),
                        child: Row(children: [
                          Icon(items[i].$1, color: kGold, size: 20),
                          const SizedBox(width: 12),
                          Expanded(
                              child: Text(items[i].$2,
                                  style: const TextStyle(color: kInk, fontSize: 14.5))),
                        ]),
                      ),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
