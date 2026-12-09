class CloudItem {
  final String title;
  final String cover;
  final String url;
  final bool isApp;
  const CloudItem(this.title, this.cover, this.url, {this.isApp = false});

  String get id => '$url|$title';
  String get kind => isApp ? 'App' : 'Nuvem';
  String get platform => isApp ? 'Navegador' : 'Ryzen Cloud';
  String get summary => isApp
      ? 'Abre o serviço dentro do app, na horizontal.'
      : 'Jogue na nuvem pelo Ryzen Cloud Gaming, direto aqui no app e na horizontal.';
}
