import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/details.dart';
import 'screens/home_tab.dart';
import 'screens/library_tab.dart';
import 'screens/login_gate.dart';
import 'screens/settings_tab.dart';
import 'state.dart';
import 'widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // O app é SEMPRE vertical. Só a tela do jogo/app da nuvem vira horizontal.
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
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
          colorScheme: const ColorScheme.dark(primary: kGold, secondary: kGoldLight, surface: kPanel, onSurface: kInk),
          appBarTheme: const AppBarTheme(backgroundColor: Colors.transparent, foregroundColor: kInk, elevation: 0),
          progressIndicatorTheme: const ProgressIndicatorThemeData(color: kGold),
          sliderTheme: const SliderThemeData(thumbColor: kGold, activeTrackColor: kGold),
          snackBarTheme: const SnackBarThemeData(
            backgroundColor: Color(0xff20283a),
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

class Shell extends StatelessWidget {
  final AppState state;
  const Shell({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final Widget body;
    switch (state.tab) {
      case 1:
        body = LibraryTab(state: state);
        break;
      case 2:
        body = SettingsTab(state: state);
        break;
      default:
        body = HomeTab(state: state);
    }
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(children: [
        const Positioned.fill(child: GlassBackground()),
        Column(children: [
          Expanded(
            child: state.tab == 0
                ? body
                : SafeArea(
                    bottom: false,
                    child: Column(children: [
                      if (state.tab != 2)
                        TopBar(state: state)
                      else
                        const Padding(
                          padding: EdgeInsets.fromLTRB(22, 20, 22, 14),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text('Perfil',
                                style: TextStyle(
                                    color: kInk, fontSize: 26, fontWeight: FontWeight.w900)),
                          ),
                        ),
                      Expanded(child: body),
                    ]),
                  ),
          ),
          NavBar(state: state),
        ]),
      ]),
    );
  }
}

class TopBar extends StatefulWidget {
  final AppState state;
  const TopBar({super.key, required this.state});
  @override
  State<TopBar> createState() => _TopBarState();
}

class _TopBarState extends State<TopBar> {
  late final TextEditingController _ctl = TextEditingController(text: widget.state.query);

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final a = accentOf(context);
    if (_ctl.text != s.query) {
      _ctl.value = TextEditingValue(
          text: s.query, selection: TextSelection.collapsed(offset: s.query.length));
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(children: [
        Expanded(
          child: Panel(
            radius: 28,
            child: SizedBox(
              height: 52,
              child: Row(children: [
                const SizedBox(width: 16),
                const Icon(Icons.search, color: kGold),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _ctl,
                    onChanged: s.setQuery,
                    cursorColor: a,
                    style: const TextStyle(color: kInk, fontSize: 15),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      hintText: 'Pesquisar jogos...',
                      hintStyle: TextStyle(color: kInkSoft),
                      isCollapsed: true,
                    ),
                  ),
                ),
                if (s.query.isNotEmpty)
                  IconButton(
                    onPressed: () => s.setQuery(''),
                    icon: const Icon(Icons.close, color: kInk, size: 20),
                  )
                else
                  const SizedBox(width: 12),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

class NavBar extends StatelessWidget {
  final AppState state;
  const NavBar({super.key, required this.state});

  Widget _item(double k, IconData icon, String label, bool on, VoidCallback onTap) {
    double d(double px) => px * k;
    final col = on ? kGold : const Color(0xff8792a8);
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          FocusManager.instance.primaryFocus?.unfocus();
          onTap();
        },
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: d(48), color: col),
          SizedBox(height: d(6)),
          Text(label,
              maxLines: 1,
              style: TextStyle(
                  fontSize: d(23),
                  color: col,
                  fontWeight: on ? FontWeight.w700 : FontWeight.w400)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final k = mq.size.width / 841.0;
    double d(double px) => px * k;
    final bottom = mq.padding.bottom > d(30) ? mq.padding.bottom : d(30);
    final favOn = state.tab == 1 && state.chip == 1;
    return Padding(
      padding: EdgeInsets.fromLTRB(d(22), 0, d(21), bottom),
      child: SizedBox(
        height: d(114) + d(28),
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(
            left: 0, right: 0, bottom: 0, height: d(114),
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xf0131824),
                borderRadius: BorderRadius.circular(d(57)),
                border: Border.all(color: kGold.withAlpha(70), width: 1.2),
                boxShadow: const [
                  BoxShadow(color: Color(0x88000000), blurRadius: 24, offset: Offset(0, 8)),
                ],
              ),
              child: Row(children: [
                _item(k, state.tab == 0 ? Icons.home_rounded : Icons.home_outlined, 'Início',
                    state.tab == 0, () => state.setTab(0)),
                _item(k, Icons.grid_view_rounded, 'Biblioteca', state.tab == 1 && !favOn, () {
                  state.chip = 0;
                  state.setTab(1);
                }),
                SizedBox(width: d(150)),
                _item(k, favOn ? Icons.favorite : Icons.favorite_border, 'Favoritos', favOn,
                    state.showAllFavorites),
                _item(k, state.tab == 2 ? Icons.person : Icons.person_outline, 'Perfil',
                    state.tab == 2, () => state.setTab(2)),
              ]),
            ),
          ),
          Positioned(
            left: 0, right: 0, top: 0,
            child: Center(
              child: GestureDetector(
                onTap: () => openCloud(context, state, state.quickPlay),
                child: Container(
                  width: d(114), height: d(114),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [kGoldLight, kGoldDark],
                    ),
                    border: Border.all(color: kGoldLight.withAlpha(150), width: 1.4),
                    boxShadow: [
                      BoxShadow(color: kGold.withAlpha(110), blurRadius: 24, offset: const Offset(0, 8)),
                    ],
                  ),
                  child: Icon(Icons.sports_esports, size: d(60), color: kOnGold),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
