import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'data/catalog.dart';
import 'models.dart';

const kChips = ['Todos', 'Favoritos'];

int _cl(int v, int max) => v < 0 ? 0 : (v > max ? max : v);

const kResolutions = ['720p', '1080p'];
const kFpsOptions = [30, 60];
const kBitrates = [10, 20, 30, 50]; // Mbps
const kCodecs = ['H264', 'H265', 'AV1'];

class AppState extends ChangeNotifier {
  late SharedPreferences _p;

  int landscapeMode = 0; // 0 automático, 1 esquerda, 2 direita
  double mouseSens = 6.0; // multiplicador do mouse (1 a 30); 6 = 100%
  // Imagem
  int sharp = 2; // 0 desligada, 1 leve, 2 média, 3 forte (nitidez adaptativa, estilo FSR/CAS)
  bool fill = false; // preencher a tela (corta as bordas)
  // Qualidade do stream
  int resolution = 1; // índice de kResolutions
  int fps = 60;
  int bitrate = 30; // Mbps
  String codec = 'H264';
  // Controles
  bool vpad = true; // controle virtual na tela
  bool touchMouse = true; // toque como mouse

  // Conta NVIDIA
  bool loggedIn = false;
  String userName = '';

  int tab = 0; // 0 Início, 1 Biblioteca, 2 Loja, 3 Configurações
  int chip = 0;
  String query = '';

  Set<String> favs = {};
  Map<String, int> played = {};
  List<CloudItem> all = [];
  bool catalogLoading = false;

  static const _placeholder = CloudItem('Ryzen', '', '0');

  /// Jogo em "Destaque da Semana" (Fortnite se existir; senão o primeiro).
  CloudItem get highlight {
    if (all.isEmpty) return _placeholder;
    return all.firstWhere((g) => g.title.toLowerCase() == 'fortnite', orElse: () => all.first);
  }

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
    loggedIn = _p.getBool('gfn_loggedIn') ?? false;
    userName = _p.getString('gfn_user') ?? '';
    final ms = _p.getDouble('mouseSens2') ?? 6.0;
    mouseSens = ms < 1.0 ? 1.0 : (ms > 30.0 ? 30.0 : ms);
    sharp = _cl(_p.getInt('sharp') ?? 2, 3);
    fill = _p.getBool('fill') ?? false;
    resolution = _cl(_p.getInt('gfn_res') ?? 1, kResolutions.length - 1);
    fps = kFpsOptions.contains(_p.getInt('gfn_fps')) ? _p.getInt('gfn_fps')! : 60;
    bitrate = kBitrates.contains(_p.getInt('gfn_br')) ? _p.getInt('gfn_br')! : 30;
    codec = kCodecs.contains(_p.getString('gfn_codec')) ? _p.getString('gfn_codec')! : 'H264';
    vpad = _p.getBool('vpad') ?? true;
    touchMouse = _p.getBool('touchMouse') ?? true;
    favs = {...(_p.getStringList('favs_gfn') ?? <String>[])};
    all = Catalog.decode(_p.getString('catalog_gfn_v2') ?? _p.getString('catalog_gfn_v1'));
    final raw = _p.getString('played_gfn');
    if (raw != null) {
      try {
        played = (jsonDecode(raw) as Map).map((k, v) => MapEntry(k as String, (v as num).toInt()));
      } catch (_) {
        played = {};
      }
    }
  }

  Future<void> setLoggedIn(bool v, {String name = ''}) async {
    loggedIn = v;
    userName = v ? name : '';
    await _p.setBool('gfn_loggedIn', v);
    await _p.setString('gfn_user', userName);
    notifyListeners();
  }

  bool isFav(CloudItem g) => favs.contains(g.id);
  List<CloudItem> get favorites => all.where(isFav).toList();

  /// Biblioteca: favoritos + jogos já abertos (os abertos há pouco primeiro).
  List<CloudItem> get myGames {
    final l = all.where((g) => isFav(g) || (played[g.title] ?? 0) > 0).toList();
    l.sort((a, b) {
      final c = (played[b.title] ?? 0).compareTo(played[a.title] ?? 0);
      return c != 0 ? c : a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });
    return l;
  }

  int get libraryCount => myGames.length;

  /// Lista da aba Biblioteca (com o filtro Todos / Favoritos).
  List<CloudItem> get library {
    final l = myGames;
    return chip == 1 ? l.where(isFav).toList() : l;
  }

  /// Lista da aba Loja: o catálogo todo, com a pesquisa.
  List<CloudItem> get store {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return all;
    return all.where((g) => g.title.toLowerCase().contains(q)).toList();
  }

  static const _popularKeys = [
    'genshin impact',
    'minecraft',
    'valorant',
    'fortnite',
    'call of duty',
    'grand theft auto v',
    'ea sports fc',
    'apex legends',
    'counter-strike',
    'rocket league',
    'cyberpunk 2077',
    'elden ring',
  ];

  /// Linha da tela inicial: seus favoritos; sem favoritos, alguns jogos populares do catálogo.
  List<CloudItem> get homeRow {
    final favs = myGames.where(isFav).toList();
    if (favs.isNotEmpty) return favs.take(16).toList();
    final out = <CloudItem>[];
    for (final k in _popularKeys) {
      for (final g in all) {
        if (g.title.toLowerCase().contains(k) && !out.contains(g)) {
          out.add(g);
          break;
        }
      }
    }
    if (out.length < 8) {
      for (final g in all) {
        if (g.cover.isNotEmpty && !out.contains(g)) out.add(g);
        if (out.length >= 10) break;
      }
    }
    return out;
  }

  String get homeRowTitle => favorites.isNotEmpty ? 'Favoritos' : 'Populares';

  /// Baixa o catálogo do GeForce NOW (no máximo a cada 12 h, ou sempre com force).
  Future<void> refreshCatalog({bool force = false}) async {
    if (catalogLoading) return;
    final last = _p.getInt('catalog_gfn_ts2') ?? 0;
    final fresh = DateTime.now().millisecondsSinceEpoch - last < const Duration(hours: 12).inMilliseconds;
    if (!force && fresh && all.isNotEmpty) return;
    catalogLoading = true;
    notifyListeners();
    try {
      final cat = await Catalog.fetch();
      if (cat.isNotEmpty) {
        all = cat;
        await _p.setString('catalog_gfn_v2', Catalog.encode(cat));
        await _p.setInt('catalog_gfn_ts2', DateTime.now().millisecondsSinceEpoch);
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
    _p.setStringList('favs_gfn', favs.toList());
    notifyListeners();
  }

  void markPlayed(CloudItem g) {
    played[g.title] = DateTime.now().millisecondsSinceEpoch;
    _p.setString('played_gfn', jsonEncode(played));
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
    if (tab != 2 && q.isNotEmpty) tab = 2;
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

  void setSharp(int v) {
    sharp = _cl(v, 3);
    _p.setInt('sharp', sharp);
    notifyListeners();
  }

  /// Atalho do menu do jogo: desligada → leve → média → forte → desligada.
  void cycleSharp() => setSharp(sharp >= 3 ? 0 : sharp + 1);

  void setFill(bool v) {
    fill = v;
    _p.setBool('fill', v);
    notifyListeners();
  }

  void setResolution(int i) {
    resolution = _cl(i, kResolutions.length - 1);
    _p.setInt('gfn_res', resolution);
    notifyListeners();
  }

  void setFps(int v) {
    fps = v;
    _p.setInt('gfn_fps', v);
    notifyListeners();
  }

  void setBitrate(int v) {
    bitrate = v;
    _p.setInt('gfn_br', v);
    notifyListeners();
  }

  void setCodec(String c) {
    codec = c;
    _p.setString('gfn_codec', c);
    notifyListeners();
  }

  void setVpad(bool v) {
    vpad = v;
    _p.setBool('vpad', v);
    notifyListeners();
  }

  void setTouchMouse(bool v) {
    touchMouse = v;
    _p.setBool('touchMouse', v);
    notifyListeners();
  }

  /// Num celular comprido (20:9, 19,5:9...), pede o modo 21:9 que a NVIDIA oferece
  /// (2560x1080 no 1080p, 1680x720 no 720p) em vez de 16:9. Vale com ou sem "preencher a tela":
  /// sem preencher, a imagem aparece inteira (sem corte) com barras finas; preenchendo, corta pouco.
  /// A NVIDIA só aceita resoluções da lista dela, então não dá para pedir a medida exata da tela.
  int _streamWidth(int height) {
    final base = height == 720 ? 1280 : 1920;
    try {
      final views = WidgetsBinding.instance.platformDispatcher.views;
      if (views.isEmpty) return base;
      final s = views.first.physicalSize;
      final long = s.width > s.height ? s.width : s.height;
      final short = s.width > s.height ? s.height : s.width;
      if (short <= 0 || long / short < 1.95) return base;
      return height == 720 ? 1680 : 2560;
    } catch (_) {
      return base;
    }
  }

  /// Parâmetros da sessão enviados ao motor.
  Map<String, dynamic> sessionArgs(CloudItem g) => {
        'appId': g.appId,
        'title': g.title,
        'width': _streamWidth(resolution == 0 ? 720 : 1080),
        'height': resolution == 0 ? 720 : 1080,
        'fps': fps,
        'maxKbps': bitrate * 1000,
        'codec': codec,
        'sens': mouseSens / 6.0, // 6x (padrão) = 100%
      };

  /// Orientações permitidas enquanto um jogo está aberto.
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
