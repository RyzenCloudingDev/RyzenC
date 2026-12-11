import 'dart:convert';
import 'dart:io';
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
