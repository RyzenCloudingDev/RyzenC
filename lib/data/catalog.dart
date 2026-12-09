import 'dart:convert';
import 'dart:io';
import '../models.dart';

/// Catálogo de jogos do Xbox Cloud Gaming, baixado ao abrir o app (do mesmo jeito que o XStreaming faz):
/// 1) lista de productIds dos jogos da nuvem (titles.json do XStreaming, atualizada pelo projeto);
/// 2) nome e capa de cada um no catálogo oficial da Microsoft (catalog.gamepass.com), em português.
/// No modo PC, os jogos que a conta enxerga no xCloud (lista do motor) entram também.
class Catalog {
  static const _idsUrl = 'https://cdn.jsdelivr.net/gh/Geocld/XStreaming@main/titles.json';
  static const _productsUrl =
      'https://catalog.gamepass.com/v3/products?market=BR&language=pt-BR&hydration=RemoteLowJade0';

  static Future<dynamic> _json(String url, {Object? body}) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = body == null ? await c.getUrl(Uri.parse(url)) : await c.postUrl(Uri.parse(url));
      req.headers.set('Accept', 'application/json');
      if (body != null) {
        req.headers.set('Content-Type', 'application/json');
        req.headers.set('ms-cv', '0');
        req.headers.set('calling-app-name', 'Xbox Cloud Gaming Web');
        req.headers.set('calling-app-version', '24.17.63');
        req.add(utf8.encode(jsonEncode(body)));
      }
      final res = await req.close().timeout(const Duration(seconds: 30));
      final txt = await res.transform(utf8.decoder).join();
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}', uri: Uri.parse(url));
      return jsonDecode(txt);
    } finally {
      c.close(force: true);
    }
  }

  /// productIds dos jogos da nuvem.
  static Future<Set<String>> ids() async {
    final d = await _json(_idsUrl);
    final list = (d is Map ? d['Products'] : d) as List? ?? const [];
    return {for (final e in list) e.toString().toUpperCase()};
  }

  static String _img(dynamic m) {
    if (m is! Map) return '';
    var u = (m['URL'] ?? m['Url'] ?? '').toString();
    if (u.isEmpty) return '';
    if (u.startsWith('//')) u = 'https:$u';
    // capa menor (as originais são enormes)
    if (u.contains('store-images.s-microsoft.com') && !u.contains('?')) u = '$u?q=90&w=320&h=480';
    return u;
  }

  static String _slug(String t) =>
      t.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');

  /// Nome e capa dos productIds, em lotes. Devolve só o que o catálogo da Microsoft conhece.
  static Future<List<CloudItem>> products(Iterable<String> pids) async {
    final all = pids.toList();
    final out = <CloudItem>[];
    for (var i = 0; i < all.length; i += 100) {
      final chunk = all.sublist(i, i + 100 > all.length ? all.length : i + 100);
      final d = await _json(_productsUrl, body: {'Products': chunk});
      final prods = d is Map ? d['Products'] : null;
      if (prods is! Map) continue;
      prods.forEach((k, v) {
        if (v is! Map) return;
        final pid = k.toString().toUpperCase();
        final title = (v['ProductTitle'] ?? '').toString().trim();
        if (title.isEmpty) return;
        final cover = _img(v['Image_Poster']).isNotEmpty
            ? _img(v['Image_Poster'])
            : (_img(v['Image_BoxArt']).isNotEmpty ? _img(v['Image_BoxArt']) : _img(v['Image_Tile']));
        out.add(CloudItem(title, cover, 'https://play.xbox.com/stream/$pid/${_slug(title)}'));
      });
    }
    return out;
  }

  // ---- cache (para a biblioteca aparecer na hora nas próximas aberturas) ----

  static String encode(List<CloudItem> l) =>
      jsonEncode([for (final g in l) {'t': g.title, 'c': g.cover, 'u': g.url}]);

  static List<CloudItem> decode(String? s) {
    if (s == null || s.isEmpty) return const [];
    try {
      return [
        for (final e in jsonDecode(s) as List)
          if (e is Map) CloudItem(e['t'].toString(), e['c'].toString(), e['u'].toString())
      ];
    } catch (_) {
      return const [];
    }
  }
}
