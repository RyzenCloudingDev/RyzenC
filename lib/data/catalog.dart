import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import '../models.dart';

/// Catálogo público do GeForce NOW (lista de jogos suportados), baixado ao abrir o app.
class Catalog {
  static const _url =
      'https://static.nvidiagrid.net/supported-public-game-list/locales/gfnpc-en-US.json';

  static final _steam = RegExp(r'/app/(\d+)');

  static const _pt = {
    'action': 'Ação',
    'adventure': 'Aventura',
    'rpg': 'RPG',
    'role playing': 'RPG',
    'role-playing': 'RPG',
    'first-person shooter': 'FPS',
    'fps': 'FPS',
    'shooter': 'Tiro',
    'third-person shooter': 'Tiro',
    'battle royale': 'Battle Royale',
    'sports': 'Esportes',
    'racing': 'Corrida',
    'simulation': 'Simulação',
    'strategy': 'Estratégia',
    'puzzle': 'Quebra-cabeça',
    'fighting': 'Luta',
    'platformer': 'Plataforma',
    'survival': 'Sobrevivência',
    'horror': 'Terror',
    'casual': 'Casual',
    'indie': 'Indie',
    'massively multiplayer': 'MMO',
    'mmo': 'MMO',
    'open world': 'Mundo aberto',
    'family': 'Família',
    'free to play': 'Gratuito',
  };

  /// Escolhe a etiqueta de gênero: o primeiro gênero que sabemos traduzir; senão, o primeiro.
  static String _genre(dynamic raw) {
    if (raw is! List || raw.isEmpty) return '';
    for (final g in raw) {
      final t = _pt[g.toString().trim().toLowerCase()];
      if (t != null) return t;
    }
    return raw.first.toString().trim();
  }

  static Future<List<CloudItem>> fetch() async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await c.getUrl(Uri.parse(_url));
      req.headers.set('Accept', 'application/json');
      final res = await req.close().timeout(const Duration(seconds: 40));
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}', uri: Uri.parse(_url));
      final data = jsonDecode(await res.transform(utf8.decoder).join());
      final out = <String, CloudItem>{};
      for (final e in (data as List)) {
        if (e is! Map || e['status'] != 'AVAILABLE') continue;
        final title = (e['title'] ?? '').toString().trim();
        if (title.isEmpty) continue;
        final steamId = _steam.firstMatch((e['steamUrl'] ?? '').toString())?.group(1);
        final id = steamId ?? (e['id'] ?? '').toString();
        if (!RegExp(r'^\d+$').hasMatch(id)) continue; // só o que dá para lançar
        final cover = steamId == null
            ? ''
            : 'https://cdn.cloudflare.steamstatic.com/steam/apps/$steamId/library_600x900_2x.jpg';
        out[id] = CloudItem(title, cover, id, _genre(e['genres']), (e['id'] ?? '').toString());
      }
      final list = out.values.toList()
        ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      return list;
    } finally {
      c.close(force: true);
    }
  }

  // ---------- capa de reserva pela Steam ----------
  // Quando todas as imagens conhecidas falham, acha o jogo na Steam (pelo ID ou, se não tiver, pelo título exato)
  // e pega a imagem oficial que a própria Steam informa. O resultado fica guardado no aparelho.

  static const _hdrKey = 'cover_hdr_v1';
  static final Map<String, String> _hdr = {}; // appId -> url ('' = não achou)
  static bool _hdrLoaded = false;
  static bool _busy = false;
  static final List<Completer<void>> _waiters = [];

  static Future<void> _loadHdr() async {
    if (_hdrLoaded) return;
    _hdrLoaded = true;
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_hdrKey);
      if (raw != null) (jsonDecode(raw) as Map).forEach((k, v) => _hdr[k.toString()] = v.toString());
    } catch (_) {}
  }

  static Future<void> _saveHdr() async {
    try {
      (await SharedPreferences.getInstance()).setString(_hdrKey, jsonEncode(_hdr));
    } catch (_) {}
  }

  // um pedido por vez, com pausa: a Steam limita o ritmo de consultas
  static Future<void> _acquire() async {
    if (!_busy) {
      _busy = true;
      return;
    }
    final c = Completer<void>();
    _waiters.add(c);
    await c.future;
  }

  static void _release() {
    if (_waiters.isNotEmpty) {
      _waiters.removeAt(0).complete();
    } else {
      _busy = false;
    }
  }

  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[™®©]'), '').replaceAll(RegExp(r'[^a-z0-9]+'), '');

  static Future<dynamic> _getJson(String url) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await c.getUrl(Uri.parse(url));
      req.headers.set('Accept', 'application/json');
      final res = await req.close().timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
      return jsonDecode(await res.transform(utf8.decoder).join());
    } finally {
      c.close(force: true);
    }
  }

  static Future<String?> _searchSteam(String title) async {
    final d = await _getJson(
        'https://store.steampowered.com/api/storesearch/?term=${Uri.encodeQueryComponent(title)}&l=english&cc=us');
    final want = _norm(title);
    for (final e in (d is Map ? (d['items'] as List? ?? const []) : const [])) {
      if (e is Map && _norm((e['name'] ?? '').toString()) == want && e['id'] != null) return e['id'].toString();
    }
    return null;
  }

  static Future<String?> _appHeader(String steamId) async {
    final d = await _getJson('https://store.steampowered.com/api/appdetails?appids=$steamId&filters=basic&cc=us&l=en');
    final e = d is Map ? d[steamId] : null;
    final data = e is Map ? e['data'] : null;
    final u = data is Map ? (data['header_image'] ?? '').toString() : '';
    return u.startsWith('https://') ? u : null;
  }

  /// Capa de reserva (imagem horizontal oficial da Steam) para jogos cujas imagens todas falharam.
  static Future<String?> steamHeader(CloudItem item) async {
    await _loadHdr();
    final key = item.appId;
    if (_hdr.containsKey(key)) return _hdr[key]!.isEmpty ? null : _hdr[key];
    await _acquire();
    try {
      if (_hdr.containsKey(key)) return _hdr[key]!.isEmpty ? null : _hdr[key];
      String? url;
      try {
        final sid = item.steamId ?? await _searchSteam(item.title);
        if (sid != null) url = await _appHeader(sid);
        _hdr[key] = url ?? '';
        await _saveHdr();
      } catch (_) {
        // sem rede ou limite da Steam: não guarda, tenta de novo outra hora
      }
      await Future.delayed(const Duration(milliseconds: 1500));
      return url;
    } finally {
      _release();
    }
  }

  static String encode(List<CloudItem> l) =>
      jsonEncode([for (final g in l) {'t': g.title, 'c': g.cover, 'i': g.appId, 'g': g.genre, 'n': g.gfnId}]);

  static List<CloudItem> decode(String? s) {
    if (s == null || s.isEmpty) return const [];
    try {
      return [
        for (final e in jsonDecode(s) as List)
          if (e is Map && e['i'] != null) CloudItem(e['t'].toString(), e['c'].toString(), e['i'].toString(), (e['g'] ?? '').toString(), (e['n'] ?? '').toString())
      ];
    } catch (_) {
      return const [];
    }
  }
}
