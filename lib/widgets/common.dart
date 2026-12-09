import 'dart:ui';
import 'package:flutter/material.dart';
import '../models.dart';

/// Nome da marca mostrado no topo da tela inicial.
const String kBrand = 'RYZEN';

// Paleta "Alice": sépia, ouro e preto tinta (tirada da ilustração de referência)
const Color kInk = Color(0xfff3e6c8); // texto principal (creme)
const Color kInkSoft = Color(0xffb9a37a); // texto secundário
const Color kIconBlue = Color(0xffc79c4d); // ícones (nome antigo mantido)
const Color kGold = Color(0xffc79c4d); // cor de destaque
const Color kGoldLight = Color(0xffe6c98c);
const Color kGoldDark = Color(0xff8f6a31);
const Color kBronze = Color(0xff463525);
const Color kOnGold = Color(0xff1a1108); // texto/ícone sobre o dourado
const Color kPanel = Color(0xff1d1511); // painéis e cartões
const Color kBgTop = Color(0xff1d1511);
const Color kBgMid = Color(0xff100c09);
const Color kBgBot = Color(0xff0a0807);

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
    final base = tint ?? const Color(0xff2b2118);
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
              border: Border.all(color: kGold.withAlpha(70), width: 1.2),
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

/// Fundo: preto tinta com brilho sépia (sem imagem).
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
            stops: [0.0, 0.45, 1.0],
          ),
        ),
      ),
      DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0.9, -0.75),
            radius: 0.9,
            colors: [kGoldDark.withAlpha(70), kGoldDark.withAlpha(0)],
          ),
        ),
      ),
    ]);
  }
}

/// Marca: um "X" formado por duas barras cruzadas (ouro e bronze claro).
class RyzenLogo extends StatelessWidget {
  final double size;
  const RyzenLogo({super.key, this.size = 52});
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(size, size), painter: _LogoPainter());
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    final h = s.height;
    final rect = Rect.fromLTWH(0, 0, w, h);
    final gold = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [kGoldLight, kGoldDark],
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.25
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(w * 0.15, h * 0.12), Offset(w * 0.85, h * 0.88), gold);
    final edge = Paint()
      ..color = kBgMid
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.33
      ..strokeCap = StrokeCap.round;
    final cream = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [Color(0xfff3e6c8), kGold],
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.22
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(w * 0.85, h * 0.12), Offset(w * 0.15, h * 0.88), edge);
    canvas.drawLine(Offset(w * 0.85, h * 0.12), Offset(w * 0.15, h * 0.88), cream);
  }

  @override
  bool shouldRepaint(_LogoPainter old) => false;
}

/// Capa do jogo; sem imagem (ou se falhar) mostra um cartão com o título.
class Cover extends StatelessWidget {
  final CloudItem item;
  final double radius;
  final BoxFit fit;
  final Alignment alignment;
  const Cover(this.item,
      {super.key, this.radius = 16, this.fit = BoxFit.cover, this.alignment = Alignment.center});

  Widget _fallback(BuildContext c) {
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

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: item.cover.isEmpty
          ? _fallback(context)
          : Image.network(
              item.cover,
              fit: fit,
              alignment: alignment,
              width: double.infinity,
              height: double.infinity,
              errorBuilder: (_, __, ___) => _fallback(context),
              loadingBuilder: (c, child, p) => p == null ? child : _fallback(c),
            ),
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
          border: Border.all(color: kGold.withAlpha(110), width: 1.4),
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
                    colors: [Color(0x00100c09), Color(0xE6100c09)],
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
              : const LinearGradient(colors: [Color(0xcc2b2118), Color(0x99211911)]),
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
