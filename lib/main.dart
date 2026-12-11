import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'gfn/gfn.dart';
import 'screens/home_tab.dart';
import 'screens/library_tab.dart';
import 'screens/login_gate.dart';
import 'screens/settings_tab.dart';
import 'state.dart';
import 'widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // O app é na horizontal, em tela cheia (a barra do topo tem relógio, bateria e rede próprios).
  await SystemChrome.setPreferredOrientations(
      [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  final state = AppState();
  await state.load();
  state.refreshCatalog(); // baixa o catálogo do GeForce NOW em segundo plano
  runApp(RyzenApp(state: state));
}

class RyzenApp extends StatelessWidget {
  final AppState state;
  const RyzenApp({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) => MaterialApp(
        title: 'Ryzen',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: kBgMid,
          colorScheme: const ColorScheme.dark(primary: kGold, secondary: kGold),
          snackBarTheme: const SnackBarThemeData(
            backgroundColor: Color(0xff1a1f2e),
            behavior: SnackBarBehavior.floating,
            contentTextStyle: TextStyle(color: kInk),
          ),
        ),
        // Pede o login da NVIDIA ao abrir o app, para os jogos não pedirem depois.
        home: state.loggedIn ? Shell(state: state) : LoginGate(state: state),
      ),
    );
  }
}

/// Casca do app: papel de parede, a aba aberta e a barra do topo por cima.
class Shell extends StatelessWidget {
  final AppState state;
  const Shell({super.key, required this.state});

  KeyEventResult _key(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.gameButtonLeft1) {
      state.setTab(state.tab > 0 ? state.tab - 1 : 0);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.gameButtonRight1) {
      state.setTab(state.tab < 3 ? state.tab + 1 : 3);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final k = mq.size.height / 941.0;
    final Widget body;
    switch (state.tab) {
      case 1:
        body = LibraryTab(state: state);
        break;
      case 2:
        body = LibraryTab(state: state, store: true);
        break;
      case 3:
        body = SettingsTab(state: state);
        break;
      default:
        body = HomeTab(state: state);
    }
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Focus(
        autofocus: true,
        onKeyEvent: _key,
        child: Stack(children: [
          const Positioned.fill(child: GlassBackground()),
          Positioned.fill(
            child: state.tab == 0
                ? body
                : Padding(padding: EdgeInsets.only(top: mq.padding.top + 108 * k), child: body),
          ),
          Positioned(left: 0, right: 0, top: 0, child: TopNav(state: state)),
        ]),
      ),
    );
  }
}

/// Barra do topo: logo, abas em pílula, bluetooth / rede / bateria, hora e avatar.
class TopNav extends StatefulWidget {
  final AppState state;
  const TopNav({super.key, required this.state});
  @override
  State<TopNav> createState() => _TopNavState();
}

class _TopNavState extends State<TopNav> {
  Timer? _timer;
  DateTime _now = DateTime.now();
  Map<String, dynamic> _st = const {'bt': true, 'net': 'wifi', 'battery': 100, 'charging': false};

  @override
  void initState() {
    super.initState();
    Gfn.init();
    _poll();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    if (mounted) setState(() => _now = DateTime.now());
    try {
      final st = await Gfn.deviceStatus();
      if (mounted && st.isNotEmpty) setState(() => _st = {..._st, ...st});
    } catch (_) {}
  }

  IconData _batteryIcon() {
    if (_st['charging'] == true) return Icons.battery_charging_full;
    final l = (_st['battery'] as num?)?.toInt() ?? 100;
    if (l < 0) return Icons.battery_full;
    if (l >= 90) return Icons.battery_full;
    if (l >= 75) return Icons.battery_6_bar;
    if (l >= 60) return Icons.battery_5_bar;
    if (l >= 45) return Icons.battery_4_bar;
    if (l >= 30) return Icons.battery_3_bar;
    if (l >= 15) return Icons.battery_2_bar;
    return Icons.battery_alert;
  }

  IconData _netIcon() {
    switch (_st['net']) {
      case 'mobile':
        return Icons.signal_cellular_alt;
      case 'none':
        return Icons.wifi_off;
      default:
        return Icons.wifi;
    }
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final k = mq.size.height / 941.0;
    double d(double px) => px * k;
    final s = widget.state;
    final time =
        '${_now.hour.toString().padLeft(2, '0')}:${_now.minute.toString().padLeft(2, '0')}';
    final tabs = <(IconData, String)>[
      (Icons.home_rounded, 'INÍCIO'),
      (Icons.menu_book_outlined, 'BIBLIOTECA (${s.libraryCount})'),
      (Icons.shopping_bag_outlined, 'LOJA'),
      (Icons.settings, 'CONFIGURAÇÕES'),
    ];

    Widget tab(int i) {
      final on = s.tab == i;
      final col = on ? kInk : const Color(0xffb9bcc7);
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          FocusManager.instance.primaryFocus?.unfocus();
          if (i == 1) s.chip = 0;
          s.setTab(i);
        },
        child: Container(
          height: d(67),
          padding: EdgeInsets.symmetric(horizontal: d(34)),
          decoration: BoxDecoration(
            color: on ? const Color(0xff1a1f2e) : Colors.transparent,
            borderRadius: BorderRadius.circular(d(34)),
          ),
          child: Stack(alignment: Alignment.center, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(tabs[i].$1, color: col, size: ic(30, k)),
              SizedBox(width: d(14) < 5 ? 5 : d(14)),
              Text(tabs[i].$2,
                  style: TextStyle(
                      color: col,
                      fontSize: ft(19, k),
                      fontWeight: on ? FontWeight.w700 : FontWeight.w600,
                      letterSpacing: 0.3)),
            ]),
            if (on)
              Positioned(
                left: 0,
                right: 0,
                bottom: d(3),
                child: Container(
                  height: d(4) < 2 ? 2 : d(4),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xff56bbf0), Color(0xffc7f9fe)]),
                    borderRadius: BorderRadius.circular(3),
                    boxShadow: const [BoxShadow(color: Color(0xaa56bbf0), blurRadius: 8)],
                  ),
                ),
              ),
          ]),
        ),
      );
    }

    Widget sep(int i) {
      final hide = s.tab == i || s.tab == i + 1;
      return Container(
        width: 1,
        height: d(30),
        color: hide ? Colors.transparent : const Color(0xff2a2e3a),
      );
    }

    const iconCol = Color(0xffe9ebf1);
    return Padding(
      padding: EdgeInsets.fromLTRB(
          mq.padding.left + d(46), mq.padding.top + d(25), mq.padding.right + d(47), 0),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        SizedBox(
          width: d(162),
          height: d(58),
          child: Image.asset('assets/img/logo_wordmark.png',
              fit: BoxFit.fill,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => const RyzenLogo(size: 36)),
        ),
        Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: d(36)),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: const Alignment(-0.2, 0),
              child: Container(
          height: d(67),
          decoration: BoxDecoration(
            color: const Color(0xf2121622),
            borderRadius: BorderRadius.circular(d(34)),
            border: Border.all(color: const Color(0xff1b1f2c), width: 1),
            boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 18, offset: Offset(0, 6))],
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < tabs.length; i++) ...[
              tab(i),
              if (i < tabs.length - 1) sep(i),
            ],
          ]),
        ),
            ),
          ),
        ),
        if (_st['bt'] != false) ...[
          Icon(Icons.bluetooth, color: iconCol, size: ic(30, k)),
          SizedBox(width: d(22)),
        ],
        Icon(_netIcon(), color: iconCol, size: ic(32, k)),
        SizedBox(width: d(20)),
        Icon(_batteryIcon(), color: iconCol, size: ic(36, k)),
        SizedBox(width: d(22)),
        Container(width: 1, height: d(38), color: const Color(0xff2a2e3a)),
        SizedBox(width: d(22)),
        Text(time, style: TextStyle(color: kInk, fontSize: ft(25, k), fontWeight: FontWeight.w600)),
        SizedBox(width: d(26)),
        GestureDetector(
          onTap: () => s.setTab(3),
          child: Container(
            width: d(60) < 30 ? 30 : d(60),
            height: d(60) < 30 ? 30 : d(60),
            padding: const EdgeInsets.all(1.5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xff2f3a5c), width: 1.5),
              boxShadow: const [BoxShadow(color: Color(0x5556bbf0), blurRadius: 10)],
            ),
            child: ClipOval(
              child: Image.asset('assets/img/avatar.png',
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      const ColoredBox(color: Color(0xff1a1f2e), child: Icon(Icons.person, color: kInk, size: 18))),
            ),
          ),
        ),
      ]),
    );
  }
}
