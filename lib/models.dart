/// Jogo do catálogo do GeForce NOW. [appId] é o identificador de lançamento da sessão (numérico).
class CloudItem {
  final String title;
  final String cover;
  final String appId;
  final String genre; // gênero em português (etiqueta do cartão); vazio se não houver
  final String gfnId; // id do jogo no catálogo da NVIDIA (usado nas capas oficiais da GFN)
  const CloudItem(this.title, this.cover, this.appId, [this.genre = '', this.gfnId = '']);

  /// ID do jogo na Steam, quando a capa vem de lá (jogos de outras lojas não têm).
  String? get steamId => RegExp(r'/apps/(\d+)/').firstMatch(cover)?.group(1);

  /// Endereços de capa, do melhor para o reserva: arte oficial da GeForce NOW e depois a da Steam
  /// (em mais de um endereço, porque a Steam mudou os caminhos). Jogos novos da Steam usam caminhos com hash:
  /// para esses, e para jogos de outras lojas, o app ainda busca a capa por título (veja Catalog.steamHeader).
  /// [wide] pede primeiro a imagem horizontal (banner), para o cartão de destaque.
  List<String> coverUrls({bool wide = false}) {
    final base = gfnId.isEmpty ? null : 'https://img.nvidiagrid.net/apps/$gfnId/ZZ';
    final sid = steamId;
    const sh = 'https://shared.steamstatic.com/store_item_assets/steam/apps';
    final out = <String>[
      if (base != null && wide) '$base/TV_BANNER_01.jpg',
      if (base != null) '$base/GAME_BOX_ART_01.jpg',
      if (sid != null && wide) '$sh/$sid/library_hero.jpg',
      if (sid != null) '$sh/$sid/library_600x900_2x.jpg',
      if (sid != null) '$sh/$sid/library_600x900.jpg',
      if (cover.isNotEmpty) cover,
      if (sid != null) '$sh/$sid/header.jpg',
    ];
    final seen = <String>{};
    return [for (final u in out) if (seen.add(u)) u];
  }

  /// Identificador estável (favoritos).
  String get id => appId;
  bool get isApp => false;
  String get kind => 'Nuvem';
  String get platform => 'GeForce NOW';
  String get summary => 'Jogue na nuvem pelo GeForce NOW, direto aqui no app e na horizontal.';
}
