/// Jogo do catálogo do GeForce NOW. [appId] é o identificador de lançamento da sessão (numérico).
class CloudItem {
  final String title;
  final String cover;
  final String appId;
  final String genre; // gênero em português (etiqueta do cartão); vazio se não houver
  final String gfnId; // id do jogo no catálogo da NVIDIA (usado nas capas oficiais da GFN)
  const CloudItem(this.title, this.cover, this.appId, [this.genre = '', this.gfnId = '']);

  /// Endereços de capa, do melhor para o reserva: arte oficial da GeForce NOW e, por último, a da Steam.
  /// [wide] pede primeiro a imagem horizontal (banner), para o cartão de destaque.
  List<String> coverUrls({bool wide = false}) {
    final base = gfnId.isEmpty ? null : 'https://img.nvidiagrid.net/apps/$gfnId/ZZ';
    return [
      if (base != null && wide) '$base/TV_BANNER_01.jpg',
      if (base != null) '$base/GAME_BOX_ART_01.jpg',
      if (cover.isNotEmpty) cover,
    ];
  }

  /// Identificador estável (favoritos).
  String get id => appId;
  bool get isApp => false;
  String get kind => 'Nuvem';
  String get platform => 'GeForce NOW';
  String get summary => 'Jogue na nuvem pelo GeForce NOW, direto aqui no app e na horizontal.';
}
