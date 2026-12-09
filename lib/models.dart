class CloudItem {
  final String title;
  final String cover;
  final String url;
  final bool isApp;
  const CloudItem(this.title, this.cover, this.url, {this.isApp = false});

  static final _pidRe = RegExp(r'play\.xbox\.com/stream/([A-Za-z0-9]+)', caseSensitive: false);

  /// productId do xCloud (ex.: BT5P2X999VH2), ou null se o link não for de um jogo da nuvem.
  String? get productId => _pidRe.firstMatch(url)?.group(1)?.toUpperCase();

  /// Identificador estável (favoritos): o productId do jogo, se houver.
  String get id => productId ?? '$url|$title';
  String get kind => isApp ? 'App' : 'Nuvem';
  String get platform => isApp ? 'Navegador' : 'Ryzen Cloud';
  String get summary => isApp
      ? 'Abre o serviço dentro do app, na horizontal.'
      : 'Jogue na nuvem pelo Ryzen Cloud Gaming, direto aqui no app e na horizontal.';
}
