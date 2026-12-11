import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import '../models.dart';
import '../data/catalog.dart';

/// Nome da marca mostrado no topo da tela inicial.
const String kBrand = 'RYZEN';

// Paleta "Ryzen Cloud": preto azulado, texto branco e destaque azul (tirada da imagem de referência)
const Color kInk = Color(0xfff4f6fa); // texto principal
const Color kInkSoft = Color(0xff9fa4b1); // texto secundário
const Color kIconBlue = Color(0xff4db5f5); // ícones (nome antigo mantido)
const Color kGold = Color(0xff4db5f5); // cor de destaque (azul; nome antigo mantido)
const Color kGoldLight = Color(0xff9ad8ff);
const Color kGoldDark = Color(0xff1d6fb8);
const Color kBronze = Color(0xff1a2030);
const Color kOnGold = Color(0xff06121e); // texto/ícone sobre o azul
const Color kPanel = Color(0xff0f1117); // painéis e cartões
const Color kBgTop = Color(0xff0b0d12);
const Color kBgMid = Color(0xff0a0b10);
const Color kBgBot = Color(0xff08090d);
const Color kStar = Color(0xfffeb806); // estrela dos Favoritos
const Color kLine = Color(0xff22242f); // bordas finas

Color accentOf(BuildContext c) => Theme.of(c).colorScheme.primary;

/// Segunda cor do degradê dos botões (puxa o dourado para o bronze).
Color accent2Of(Color a) => Color.lerp(a, kGoldDark, 0.85)!;

LinearGradient accentGradient(Color a) => LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [Color.lerp(a, kGoldLight, 0.45)!, accent2Of(a)],
    );

/// Nota fixa (4.5 a 4.9) calculada a partir do título, só para o visual.
double fakeRating(CloudItem g) {
  var h = 0;
  for (final c in g.title.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return 4.5 + (h % 5) / 10.0;
}

/// Painel escuro e fosco: desfoque do fundo + degradê sépia + borda dourada fina.
class Glass extends StatelessWidget {
  final Widget? child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final double blur;
  final double opacity;
  final Color? tint;
  const Glass({
    super.key,
    this.child,
    this.radius = 24,
    this.padding,
    this.blur = 14,
    this.opacity = 1.0,
    this.tint,
  });

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    final base = tint ?? const Color(0xff12151f);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: const [
          BoxShadow(color: Color(0x66000000), blurRadius: 22, offset: Offset(0, 8)),
        ],
      ),
      child: ClipRRect(
        borderRadius: r,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: r,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  base.withAlpha((225 * opacity).round()),
                  base.withAlpha((170 * opacity).round()),
                ],
              ),
              border: Border.all(color: const Color(0x2effffff), width: 1.0),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Painel de vidro (nome antigo mantido para as outras telas).
class Panel extends StatelessWidget {
  final Widget? child;
  final double radius;
  final double glow;
  final EdgeInsetsGeometry? padding;
  const Panel({super.key, this.child, this.radius = 24, this.glow = 0.6, this.padding});

  @override
  Widget build(BuildContext context) {
    return Glass(radius: radius, padding: padding, child: child);
  }
}

/// Fundo: papel de parede escuro do Ryzen Cloud (imagem), com degradê de reserva.
class GlassBackground extends StatelessWidget {
  const GlassBackground({super.key});
  @override
  Widget build(BuildContext context) {
    return Stack(fit: StackFit.expand, children: [
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [kBgTop, kBgMid, kBgBot],
          ),
        ),
      ),
      Image.asset(
        'assets/img/wallpaper.jpg',
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const SizedBox(),
      ),
    ]);
  }
}

/// Marca: um "X" formado por duas barras cruzadas (ouro e bronze claro).
/// Logo do app: o "R" dourado (o mesmo do ícone).
class RyzenLogo extends StatelessWidget {
  final double size;
  const RyzenLogo({super.key, this.size = 52});
  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/img/logo_white.png',
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
      );
}

/// Capa do jogo: arte oficial da GeForce NOW (com a da Steam como reserva);
/// sem nenhuma imagem (ou se todas falharem) mostra um cartão com o título.
class Cover extends StatelessWidget {
  final CloudItem item;
  final double radius;
  final BoxFit fit;
  final Alignment alignment;
  final bool wide; // pede a imagem horizontal (banner) primeiro
  const Cover(this.item,
      {super.key, this.radius = 16, this.fit = BoxFit.cover, this.alignment = Alignment.center, this.wide = false});

  Widget _card(BuildContext c) {
    final a = accentOf(c);
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [a.withAlpha(200), kBronze],
        ),
      ),
      padding: const EdgeInsets.all(8),
      alignment: Alignment.center,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(item.isApp ? Icons.public : Icons.sports_esports, color: Colors.white70, size: 30),
        const SizedBox(height: 6),
        Text(item.title,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
      ]),
    );
  }

  /// Último recurso: arte guardada no app (Fortnite) ou o cartão com o título.
  Widget _last(BuildContext c) {
    if (item.title.toLowerCase().contains('fortnite')) {
      return Image.asset(
        'assets/img/fortnite.jpg',
        fit: fit,
        alignment: alignment,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, __, ___) => _card(c),
      );
    }
    return _card(c);
  }

  @override
  Widget build(BuildContext context) {
    final urls = item.coverUrls(wide: wide);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: _NetCover(item: item, urls: urls, fit: fit, alignment: alignment, fallback: _last),
    );
  }
}

/// Imagem da rede que tenta cada endereço da lista, na ordem, até um carregar.
/// Se todos falharem, busca a capa oficial na Steam (uma vez) e tenta com ela.
class _NetCover extends StatefulWidget {
  final CloudItem item;
  final List<String> urls;
  final BoxFit fit;
  final Alignment alignment;
  final Widget Function(BuildContext) fallback;
  const _NetCover(
      {required this.item, required this.urls, required this.fit, required this.alignment, required this.fallback});
  @override
  State<_NetCover> createState() => _NetCoverState();
}

class _NetCoverState extends State<_NetCover> {
  int _i = 0;
  String? _extra; // capa achada na Steam
  bool _asked = false;

  @override
  void didUpdateWidget(covariant _NetCover old) {
    super.didUpdateWidget(old);
    if (old.urls.join('|') != widget.urls.join('|') || old.item.appId != widget.item.appId) {
      _i = 0;
      _extra = null;
      _asked = false;
    }
  }

  void _askSteam() {
    if (_asked) return;
    _asked = true;
    Catalog.steamHeader(widget.item).then((u) {
      if (u != null && mounted && !widget.urls.contains(u)) setState(() => _extra = u);
    });
  }

  @override
  Widget build(BuildContext context) {
    final urls = [...widget.urls, if (_extra != null) _extra!];
    if (_i >= urls.length) {
      _askSteam();
      return widget.fallback(context);
    }
    final url = urls[_i];
    return Image.network(
      url,
      key: ValueKey(url),
      fit: widget.fit,
      alignment: widget.alignment,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (c, __, ___) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _i++);
        });
        return widget.fallback(c);
      },
      loadingBuilder: (c, child, p) => p == null ? child : widget.fallback(c),
    );
  }
}

/// Cartão de capa com título e coração de favorito (Biblioteca).
class GameCard extends StatelessWidget {
  final CloudItem item;
  final bool fav;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  const GameCard({super.key, required this.item, required this.fav, required this.onTap, this.onLongPress});

  @override
  Widget build(BuildContext context) {
    final a = accentOf(context);
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0x38ffffff), width: 1.2),
          boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 14, offset: Offset(0, 6))],
        ),
        child: Stack(fit: StackFit.expand, children: [
          Cover(item, radius: 18.5),
          Positioned(
            left: 0, right: 0, bottom: 0,
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18.5)),
              child: Container(
                padding: const EdgeInsets.fromLTRB(8, 22, 8, 8),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x0010121a), Color(0xE610121a)],
                  ),
                ),
                child: Text(item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
          if (fav)
            Positioned(
              top: 6, right: 6,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(color: Color(0x88000000), shape: BoxShape.circle),
                child: Icon(Icons.favorite, color: a, size: 15),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Botão: principal = degradê dourado; secundário = painel escuro com borda dourada.
class NeonButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool primary;
  final bool selected;
  final VoidCallback onTap;
  const NeonButton({super.key, required this.label, required this.icon, required this.onTap, this.primary = false, this.selected = false});

  @override
  Widget build(BuildContext context) {
    final a = accentOf(context);
    final fg = primary ? kOnGold : kInk;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          gradient: primary
              ? accentGradient(a)
              : const LinearGradient(colors: [Color(0xcc171b27), Color(0x99121620)]),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
              color: selected ? kGoldLight : kGold.withAlpha(primary ? 230 : 120),
              width: selected ? 2.4 : 1.3),
          boxShadow: primary
              ? [BoxShadow(color: a.withAlpha(90), blurRadius: 16, offset: const Offset(0, 5))]
              : const [BoxShadow(color: Color(0x44000000), blurRadius: 10, offset: Offset(0, 4))],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, color: fg, size: 22),
          const SizedBox(width: 8),
          Flexible(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 15)),
          ),
        ]),
      ),
    );
  }
}


// ======================================================================
// Medidas da interface horizontal. Tudo foi tirado da imagem de referência (1672 x 941 px)
// e escalado pela altura real da tela: k = altura / 941.
// ======================================================================

/// Tamanho de texto proporcional à tela, com um mínimo para continuar legível no celular.
double ft(double px, double k) => math.max(9.0, px * k * 1.2);

/// Tamanho de ícone proporcional à tela, com um mínimo.
double ic(double px, double k) => math.max(14.0, px * k * 1.15);

/// Cartão de capa da interface nova: etiqueta de gênero, borda branca quando está em foco e,
/// opcionalmente, a faixa "Jogar" embaixo.
class PosterCard extends StatelessWidget {
  final CloudItem item;
  final double k;
  final bool focused;
  final bool showPlay;
  final bool fav;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  const PosterCard({
    super.key,
    required this.item,
    required this.k,
    required this.onTap,
    this.onLongPress,
    this.focused = false,
    this.showPlay = false,
    this.fav = false,
  });

  @override
  Widget build(BuildContext context) {
    final r = 18.0 * k;
    final bw = focused ? math.max(1.6, 3.0 * k) : 1.0;
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(r),
          boxShadow: [
            if (focused) BoxShadow(color: const Color(0x38ffffff), blurRadius: 16 * k + 4),
            const BoxShadow(color: Color(0x88000000), blurRadius: 14, offset: Offset(0, 6)),
          ],
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(r),
          border: Border.all(color: focused ? const Color(0xfff1f3f6) : const Color(0x33ffffff), width: bw),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(r),
          child: Stack(fit: StackFit.expand, children: [
            Cover(item, radius: 0, alignment: const Alignment(0, -0.25)),
            if (showPlay && !focused)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: EdgeInsets.fromLTRB(22 * k, 30 * k, 12 * k, 16 * k),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x0008090d), Color(0xdd08090d)],
                    ),
                  ),
                  child: Row(children: [
                    Icon(Icons.play_arrow_rounded, color: Colors.white, size: ic(26, k)),
                    SizedBox(width: 8 * k),
                    Text('Jogar',
                        style: TextStyle(color: Colors.white, fontSize: ft(18, k), fontWeight: FontWeight.w600)),
                  ]),
                ),
              ),
            if (item.genre.isNotEmpty && !focused)
              Positioned(
                left: 14 * k,
                top: 14 * k,
                right: 14 * k,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: 11 * k + 2, vertical: 4 * k + 1),
                    decoration: BoxDecoration(
                      color: const Color(0xc01a1f30),
                      borderRadius: BorderRadius.circular(12 * k + 3),
                    ),
                    child: Text(item.genre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.white, fontSize: ft(15, k), fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
            if (fav)
              Positioned(
                top: 10 * k,
                right: 10 * k,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(color: Color(0x99000000), shape: BoxShape.circle),
                  child: const Icon(Icons.favorite, color: kStar, size: 14),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Dica de botão do controle: círculo branco com a letra e o rótulo ("A JOGAR").
class HintPill extends StatelessWidget {
  final String glyph;
  final String label;
  final double k;
  final VoidCallback? onTap;
  const HintPill({super.key, required this.glyph, required this.label, required this.k, this.onTap});

  @override
  Widget build(BuildContext context) {
    final h = math.max(28.0, 49 * k);
    final d = math.max(19.0, 30 * k);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: h,
        padding: EdgeInsets.fromLTRB(math.max(5.0, 14 * k), 0, math.max(10.0, 26 * k), 0),
        decoration: BoxDecoration(
          color: const Color(0xff12141b),
          borderRadius: BorderRadius.circular(h / 2),
          border: Border.all(color: const Color(0xff202330), width: 1),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: d,
            height: d,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: Color(0xfff2f3f6), shape: BoxShape.circle),
            child: Text(glyph,
                style: TextStyle(
                    color: const Color(0xff12141b), fontSize: math.max(10.0, d * 0.56), fontWeight: FontWeight.w800)),
          ),
          SizedBox(width: math.max(6.0, 14 * k)),
          Text(label,
              style: TextStyle(
                  color: const Color(0xffe9ebf1), fontSize: ft(17, k), fontWeight: FontWeight.w600, letterSpacing: 0.4)),
        ]),
      ),
    );
  }
}
