/// Jogo do catálogo do GeForce NOW. [appId] é o identificador de lançamento da sessão (numérico).
class CloudItem {
  final String title;
  final String cover;
  final String appId;
  final String genre; // gênero em português (etiqueta do cartão); vazio se não houver
  const CloudItem(this.title, this.cover, this.appId, [this.genre = '']);

  /// Identificador estável (favoritos).
  String get id => appId;
  bool get isApp => false;
  String get kind => 'Nuvem';
  String get platform => 'GeForce NOW';
  String get summary => 'Jogue na nuvem pelo GeForce NOW, direto aqui no app e na horizontal.';
}
