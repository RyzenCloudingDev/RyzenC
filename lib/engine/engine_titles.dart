import 'engine.dart';

/// Jogos do xCloud no motor: o link da lista (play.xbox.com/stream/<productId>/...) vira o titleId
/// que o motor usa para abrir a sessão.
class EngineTitles {
  static final _re = RegExp(r'play\.xbox\.com/stream/([A-Za-z0-9]+)', caseSensitive: false);

  /// productId (ex.: BT5P2X999VH2) do link, ou null se o link não for de um jogo do xCloud.
  static String? productId(String link) => _re.firstMatch(link)?.group(1)?.toUpperCase();

  // cache: productId -> {titleId, playable, supportsMkb}
  static Map<String, Map<String, dynamic>>? _titles;

  static Future<Map<String, Map<String, dynamic>>> all({bool refresh = false}) async {
    if (_titles != null && !refresh) return _titles!;
    final t = await Engine.titles();
    final res = (t is Map ? t['results'] : null) as List? ?? [];
    final out = <String, Map<String, dynamic>>{};
    for (final e in res) {
      if (e is! Map) continue;
      final d = e['details'] is Map ? e['details'] as Map : const {};
      final pid = (d['productId'] ?? '').toString().toUpperCase();
      final id = (e['titleId'] ?? e['XCloudTitleId'] ?? '').toString();
      if (pid.isEmpty || id.isEmpty) continue;
      final inputs = d['supportedInputTypes'];
      out[pid] = {
        'titleId': id,
        'playable': d['hasEntitlement'] == true || d['isFreeInStore'] == true,
        'supportsMkb': inputs is List && inputs.contains('MKB'),
      };
    }
    return _titles = out;
  }

  /// Item do jogo, procurando de novo na lista do servidor se não achar no cache.
  static Future<Map<String, dynamic>?> find(String pid) async {
    var item = (await all())[pid];
    item ??= (await all(refresh: true))[pid];
    return item;
  }

  static void clear() => _titles = null;
}
