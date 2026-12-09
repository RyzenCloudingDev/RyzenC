import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'data/catalog.dart';
import 'data/games.dart';
import 'engine/engine.dart';
import 'engine/engine_titles.dart';
import 'models.dart';

const kChips = ['Todos', 'Favoritos'];

int _cl(int v, int max) => v < 0 ? 0 : (v > max ? max : v);

class AppState extends ChangeNotifier {
  late SharedPreferences _p;

  int landscapeMode = 0; // 0 automático, 1 esquerda, 2 direita
  // Modo do site (cada um com login e dados próprios): 0 PC (mouse e teclado), 1 Celular (toque),
  // 2 Controle (PC com controle, do jeito que o xCloud suporta oficialmente: Edge no Windows + Gamepad API)
  int gameMode = 0;
  bool get desktopUa => gameMode != 1; // PC e Controle se apresentam como Edge no Windows
  bool get padMode => gameMode == 2;
  double mouseSens = 6.0; // sensibilidade do mouse no modo PC (multiplicador, 1 a 30)
  bool nativeMouse = true; // captura nativa do mouse (sem limite de borda)
  bool keySim = false; // teclado: false = tecla real (Android -> WebView); true = tecla simulada (JavaScript)
  bool kbPad = false; // modo PC: teclado e mouse viram um controle virtual (o site não envia o teclado ao servidor)
  bool pcMouse = true; // modo PC: site trata o aparelho como PC com mouse (sem tela de toque)
  // Qualidade de imagem (igual ao app de PC)
  bool fsr = true;
  int sharp = 2; // 0 desligada, 1 leve, 2 média, 3 forte
  bool stretch = false;
  bool get hideRyzen => true; // menu e avisos do Ryzen sempre ocultos

  // Login da conta Microsoft (cada modo, PC e Celular, tem o seu)
  bool loggedIn = false;
  bool loginSkipped = false; // tocou em "Entrar depois" (vale só até fechar o app)
  String get _loginKey => const ['loggedIn_pc_motor', 'loggedIn_cel', 'loggedIn_controle'][gameMode]; // PC: login do motor

  int tab = 0; // 0 Início, 1 Biblioteca, 2 Perfil
  int chip = 0;
  String query = '';

  Set<String> favs = {};
  Map<String, int> played = {};
  /// Biblioteca: jogos fixos + catálogo do xCloud (baixado ao abrir; ver refreshCatalog).
  List<CloudItem> all = [...kGames];
  bool catalogLoading = false;

  /// Jogo mostrado em "Destaque da Semana" (Fortnite; se sumir da lista, o primeiro).
  CloudItem get highlight =>
      all.firstWhere((g) => g.title == 'Fortnite', orElse: () => all.first);

  /// Botão do meio da barra: o último jogo aberto; sem histórico, o destaque.
  CloudItem get quickPlay {
    CloudItem? best;
    var t = 0;
    for (final g in all) {
      final v = played[g.title] ?? 0;
      if (v > t) {
        t = v;
        best = g;
      }
    }
    return best ?? highlight;
  }

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    landscapeMode = _cl(_p.getInt('landscapeMode') ?? 0, 2);
    // 'gameMode' é novo; quem já usava o app continua no modo que tinha (desktopUa)
    gameMode = _cl(_p.getInt('gameMode') ?? ((_p.getBool('desktopUa') ?? true) ? 0 : 1), 2);
    pcMouse = _p.getBool('pcMouse') ?? true;
    loggedIn = _p.getBool(_loginKey) ?? false;
    nativeMouse = _p.getBool('nativeMouse') ?? true;
    keySim = _p.getBool('keySim') ?? false;
    kbPad = _p.getBool('kbPad') ?? false;
    final ms = _p.getDouble('mouseSens2') ?? 6.0;
    mouseSens = ms < 1.0 ? 1.0 : (ms > 30.0 ? 30.0 : ms);
    fsr = _p.getBool('fsr') ?? true;
    sharp = _cl(_p.getInt('sharp') ?? 2, 3);
    stretch = _p.getBool('stretch') ?? false;
    // favoritos antigos guardavam "link|título": passam a usar o productId do jogo
    favs = {
      for (final f in _p.getStringList('favs') ?? <String>[])
        CloudItem('', '', f.split('|').first).productId ?? f
    };
    _setCatalog(Catalog.decode(_p.getString('catalog_v1')));
    final raw = _p.getString('played');
    if (raw != null) {
      try {
        played = (jsonDecode(raw) as Map)
            .map((k, v) => MapEntry(k as String, (v as num).toInt()));
      } catch (_) {
        played = {};
      }
    }
  }

  Future<void> setLoggedIn(bool v) async {
    loggedIn = v;
    if (!v) loginSkipped = false;
    await _p.setBool(_loginKey, v);
    notifyListeners();
  }

  void skipLogin() {
    loginSkipped = true;
    notifyListeners();
  }

  bool isFav(CloudItem g) => favs.contains(g.id);

  List<CloudItem> get favorites => all.where(isFav).toList();

  List<CloudItem> get library {
    Iterable<CloudItem> l = all;
    if (chip == 1) l = l.where(isFav);
    final q = query.trim().toLowerCase();
    if (q.isNotEmpty) l = l.where((g) => g.title.toLowerCase().contains(q));
    return l.toList();
  }

  // Junta os jogos fixos com o catálogo (sem repetir; a capa fixa vence) e ordena por nome.
  void _setCatalog(List<CloudItem> cat) {
    final byPid = <String, CloudItem>{};
    for (final g in cat) {
      final p = g.productId;
      if (p != null) byPid[p] = g;
    }
    for (final g in kGames) {
      final p = g.productId;
      if (p == null) continue;
      final c = byPid[p];
      byPid[p] = c == null ? g : CloudItem(c.title, g.cover.isNotEmpty ? g.cover : c.cover, c.url);
    }
    final list = [
      ...byPid.values,
      ...kGames.where((g) => g.productId == null),
    ]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    all = list;
  }

  /// Baixa o catálogo de jogos do xCloud (no máximo a cada 12 h, ou sempre com force).
  Future<void> refreshCatalog({bool force = false}) async {
    if (catalogLoading) return;
    final last = _p.getInt('catalog_ts') ?? 0;
    final fresh = DateTime.now().millisecondsSinceEpoch - last < const Duration(hours: 12).inMilliseconds;
    if (!force && fresh && all.length > kGames.length) return;
    catalogLoading = true;
    notifyListeners();
    try {
      final ids = <String>{};
      try {
        ids.addAll(await Catalog.ids());
      } catch (_) {}
      // modo PC com login: soma os jogos que a conta enxerga no xCloud
      if (gameMode == 0 && loggedIn) {
        try {
          if (await Engine.initSession().timeout(const Duration(seconds: 30))) {
            ids.addAll((await EngineTitles.all()).keys);
          }
        } catch (_) {}
      }
      for (final g in kGames) {
        final p = g.productId;
        if (p != null) ids.add(p);
      }
      final cat = await Catalog.products(ids);
      if (cat.isNotEmpty) {
        _setCatalog(cat);
        await _p.setString('catalog_v1', Catalog.encode(cat));
        await _p.setInt('catalog_ts', DateTime.now().millisecondsSinceEpoch);
      }
    } catch (_) {
      // sem internet ou catálogo fora do ar: fica a lista que já havia
    } finally {
      catalogLoading = false;
      notifyListeners();
    }
  }

  void toggleFav(CloudItem g) {
    if (!favs.remove(g.id)) favs.add(g.id);
    _p.setStringList('favs', favs.toList());
    notifyListeners();
  }

  void markPlayed(CloudItem g) {
    played[g.title] = DateTime.now().millisecondsSinceEpoch;
    _p.setString('played', jsonEncode(played));
  }

  void setTab(int t) {
    tab = t;
    notifyListeners();
  }

  void setChip(int c) {
    chip = c;
    notifyListeners();
  }

  void setQuery(String q) {
    query = q;
    if (tab != 1 && q.isNotEmpty) tab = 1;
    notifyListeners();
  }

  void showAllFavorites() {
    query = '';
    chip = 1;
    tab = 1;
    notifyListeners();
  }

  void setLandscapeMode(int m) {
    landscapeMode = m;
    _p.setInt('landscapeMode', m);
    notifyListeners();
  }

  /// Troca o modo do site. O nativo (MainActivity) lê 'gameMode' ao abrir para escolher a pasta de dados.
  Future<void> setGameMode(int m) async {
    gameMode = _cl(m, 2);
    await _p.setInt('gameMode', gameMode);
    await _p.setBool('desktopUa', gameMode != 1);
    notifyListeners();
  }

  void setMouseSens(double v) {
    mouseSens = v < 1.0 ? 1.0 : (v > 30.0 ? 30.0 : v);
    _p.setDouble('mouseSens2', mouseSens);
    notifyListeners();
  }

  /// Atalho do menu do jogo: 2x → 4x → 6x → 8x → 12x → 16x → 20x → 30x → 2x.
  void cycleSens() {
    const steps = [2.0, 4.0, 6.0, 8.0, 12.0, 16.0, 20.0, 30.0];
    var next = steps.first;
    for (final v in steps) {
      if (v > mouseSens + 0.01) {
        next = v;
        break;
      }
    }
    setMouseSens(next);
  }

  void setNativeMouse(bool v) {
    nativeMouse = v;
    _p.setBool('nativeMouse', v);
    notifyListeners();
  }

  void toggleKbPad() {
    kbPad = !kbPad;
    _p.setBool('kbPad', kbPad);
    notifyListeners();
  }

  void toggleKeyMode() {
    keySim = !keySim;
    _p.setBool('keySim', keySim);
    notifyListeners();
  }

  void setPcMouse(bool v) {
    pcMouse = v;
    _p.setBool('pcMouse', v);
    notifyListeners();
  }

  void setFsr(bool v) {
    fsr = v;
    _p.setBool('fsr', v);
    notifyListeners();
  }

  void setSharp(int v) {
    sharp = _cl(v, 3);
    _p.setInt('sharp', sharp);
    notifyListeners();
  }

  /// Atalho do menu do jogo: FSR desligado → leve → média → forte → desligado.
  void cycleQuality() {
    if (!fsr) {
      fsr = true;
      sharp = 1;
    } else if (sharp < 3) {
      sharp++;
    } else {
      fsr = false;
    }
    _p.setBool('fsr', fsr);
    _p.setInt('sharp', sharp);
    notifyListeners();
  }

  void setStretch(bool v) {
    stretch = v;
    _p.setBool('stretch', v);
    notifyListeners();
  }

  /// Configuração enviada ao script do stream (ryzen_stream.js).
  Map<String, dynamic> get streamCfg => {
        'fsr': fsr,
        'sharp': sharp,
        'sharpOnly': true,
        'dither': true,
        'stretch': stretch,
        'hide': hideRyzen,
        'mouse': pcMouse && !padMode, // modo Controle: sem mouse e teclado
        'sens': mouseSens,
        'kbpad': kbPad && gameMode == 0, // só no modo PC
        'touch': gameMode == 1, // site em modo Celular = controles de toque do jogo
        'pad': padMode, // modo Controle: PC sem tela de toque, jogo só pelo controle
      };

  /// Orientações permitidas enquanto um jogo/app da nuvem está aberto.
  List<DeviceOrientation> get gameOrientations {
    switch (landscapeMode) {
      case 1:
        return [DeviceOrientation.landscapeLeft];
      case 2:
        return [DeviceOrientation.landscapeRight];
      default:
        return [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight];
    }
  }
}
