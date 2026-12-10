import 'package:flutter/material.dart';
import '../models.dart';
import '../state.dart';
import '../widgets/common.dart';
import 'details.dart';

/// Tela inicial. Todas as medidas foram tiradas da imagem de referência
/// (841 px de largura) e escaladas pela largura real da tela (k = largura / 841).
class HomeTab extends StatefulWidget {
  final AppState state;
  const HomeTab({super.key, required this.state});
  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  final _page = PageController();
  int _idx = 0;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final mq = MediaQuery.of(context);
    final k = mq.size.width / 841.0;
    double d(double px) => px * k;
    final top0 = mq.padding.top + d(24); // topo do logo (abaixo da barra de status)
    final heroH = top0 + d(700);
    final CloudItem item = s.highlight;
    final desc = item.title == 'Fortnite'
        ? 'Jogue de graça e viva grandes batalhas.'
        : item.summary;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.only(bottom: d(24)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          height: heroH,
          child: Stack(clipBehavior: Clip.none, children: [
            // personagem
            Positioned(
              right: 0, top: 0, width: d(620), height: heroH + d(60),
              child: const _HeroArt(),
            ),
            // logo + nome
            Positioned(left: d(52), top: top0, child: RyzenLogo(size: d(54))),
            Positioned(
              left: d(137), top: top0 + d(5),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final t in const [kBrand])
                  Text(t,
                      style: TextStyle(
                          color: kInk,
                          fontSize: d(26),
                          height: 1.08,
                          letterSpacing: d(5),
                          fontWeight: FontWeight.w300)),
              ]),
            ),
            // busca
            Positioned(
              right: d(43), top: top0 - d(15),
              child: _RoundBtn(size: d(80), icon: Icons.search, onTap: () => s.setTab(1)),
            ),
            // textos + botão (2 páginas)
            Positioned(
              left: 0, right: 0, top: top0 + d(183), height: d(470),
              child: PageView(
                controller: _page,
                onPageChanged: (i) => setState(() => _idx = i),
                children: [
                  _HeroPage(
                    k: k,
                    caption: 'JOGOS · NUVEM · DIVERSÃO',
                    sub: 'Sua próxima aventura começa aqui.',
                    cta: 'Explorar Jogos',
                    ctaIcon: Icons.arrow_forward,
                    onCta: () => s.setTab(1),
                  ),
                  _HeroPage(
                    k: k,
                    caption: 'JOGUE · EXPLORE · EVOLUA',
                    line2: 'CLOUD',
                    sub: 'Seus jogos favoritos, onde você estiver.',
                    cta: 'Jogar agora',
                    ctaIcon: Icons.play_arrow_rounded,
                    onCta: () => openCloud(context, s, s.quickPlay),
                  ),
                ],
              ),
            ),
            // pontos
            Positioned(
              left: 0, right: 0, top: top0 + d(676),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var i = 0; i < 2; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: EdgeInsets.symmetric(horizontal: d(6)),
                    width: i == _idx ? d(24) : d(12),
                    height: d(12),
                    decoration: BoxDecoration(
                      color: i == _idx ? kGold : kGold.withAlpha(70),
                      borderRadius: BorderRadius.circular(d(6)),
                    ),
                  ),
              ]),
            ),
          ]),
        ),
        SizedBox(height: d(48)),
        // ---------- destaque da semana ----------
        Padding(
          padding: EdgeInsets.only(left: d(47), right: d(43)),
          child: SizedBox(
            height: d(40),
            child: Row(children: [
              Icon(Icons.star_rounded, color: kGold, size: d(40)),
              SizedBox(width: d(18)),
              Expanded(
                child: Text('Destaque da Semana',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: kInk, fontSize: d(32), fontWeight: FontWeight.w600)),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => s.setTab(1),
                child: Row(children: [
                  Text('Ver mais',
                      style: TextStyle(color: kInkSoft, fontSize: d(22))),
                  SizedBox(width: d(10)),
                  Icon(Icons.arrow_forward, color: kInkSoft, size: d(26)),
                ]),
              ),
            ]),
          ),
        ),
        SizedBox(height: d(30)),
        Padding(
          padding: EdgeInsets.only(left: d(45), right: d(44)),
          child: GestureDetector(
            onTap: () => showDetails(context, s, item),
            child: Container(
              height: d(301),
              decoration: BoxDecoration(
                color: kPanel,
                borderRadius: BorderRadius.circular(d(44)),
                border: Border.all(color: const Color(0xff7185ae).withAlpha(85), width: 1.2),
                boxShadow: const [
                  BoxShadow(color: Color(0x66000000), blurRadius: 22, offset: Offset(0, 9)),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(d(43)),
                child: Row(children: [
                  SizedBox(width: d(350), height: d(301), child: const _FortniteArt()),
                  Expanded(
                    child: Container(
                      height: d(301),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xff20283a), Color(0xff111722)],
                        ),
                      ),
                      padding: EdgeInsets.fromLTRB(d(32), d(36), d(28), d(30)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: kInk, fontSize: d(38), fontWeight: FontWeight.w600)),
                        SizedBox(height: d(10)),
                        Text(desc,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: kInkSoft, fontSize: d(25), height: 1.3)),
                        const Spacer(),
                        Align(
                          alignment: Alignment.centerRight,
                          child: GestureDetector(
                            onTap: () => openCloud(context, s, item),
                            child: Container(
                              width: d(186),
                              height: d(70),
                              decoration: BoxDecoration(
                                color: kGold.withAlpha(28),
                                borderRadius: BorderRadius.circular(d(35)),
                                border: Border.all(color: kGold, width: 2),
                              ),
                              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                Icon(Icons.play_arrow_rounded, color: kGold, size: d(36)),
                                SizedBox(width: d(8)),
                                Text(item.isApp ? 'Abrir' : 'Jogar',
                                    style: TextStyle(
                                        color: kInk, fontSize: d(25), fontWeight: FontWeight.w600)),
                              ]),
                            ),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

// ======================================================================
// Personagem (substitui a menina da referência), com as bordas esmaecidas
// ======================================================================
class _HeroArt extends StatelessWidget {
  const _HeroArt();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (r) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00ffffff), Colors.white, Colors.white, Color(0x00ffffff)],
          stops: [0.0, 0.10, 0.60, 0.95],
        ).createShader(r),
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) => const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [Color(0x00ffffff), Colors.white],
            stops: [0.02, 0.48],
          ).createShader(r),
          child: Image.asset(
            'assets/img/hero.png',
            fit: BoxFit.cover,
            alignment: const Alignment(-0.35, -1.0),
            errorBuilder: (_, __, ___) => const SizedBox(),
          ),
        ),
      ),
    );
  }
}

class _RoundBtn extends StatelessWidget {
  final double size;
  final IconData icon;
  final VoidCallback onTap;
  const _RoundBtn({required this.size, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: kGold.withAlpha(30),
          border: Border.all(color: kGold.withAlpha(90), width: 1.2),
        ),
        child: Icon(icon, color: kInk, size: size * 0.48),
      ),
    );
  }
}

// ======================================================================
// Uma página do carrossel do topo (legenda, título, subtítulo e botão)
// ======================================================================
class _HeroPage extends StatelessWidget {
  final double k;
  final String caption;
  final String? line2;
  final String sub;
  final String cta;
  final IconData ctaIcon;
  final VoidCallback onCta;
  const _HeroPage({
    required this.k,
    required this.caption,
    this.line2,
    required this.sub,
    required this.cta,
    required this.ctaIcon,
    required this.onCta,
  });

  @override
  Widget build(BuildContext context) {
    double d(double px) => px * k;
    final title = TextStyle(
      fontSize: d(78),
      height: 1.0,
      letterSpacing: d(-1),
      fontWeight: FontWeight.w900,
    );
    return Padding(
      padding: EdgeInsets.only(left: d(52)),
      child: Align(
        alignment: Alignment.topLeft,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(caption,
              style: TextStyle(
                  color: const Color(0xff83cfff),
                  fontSize: d(18),
                  letterSpacing: d(4.2),
                  fontWeight: FontWeight.w500)),
          SizedBox(height: d(16)),
          Text(kBrand, style: title.copyWith(color: kInk)),
          if (line2 != null)
          ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (r) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [kGoldLight, kGold, kGoldDark],
            ).createShader(r),
            child: Text(line2!, style: title.copyWith(color: Colors.white)),
          ),
          SizedBox(height: d(22)),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: d(380)),
            child: Text(sub,
                style: TextStyle(
                    color: const Color(0xffc0c9da), fontSize: d(29), height: 1.3)),
          ),
          SizedBox(height: d(38)),
          GestureDetector(
            onTap: onCta,
            child: Container(
              width: d(342),
              height: d(100),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(d(50)),
                gradient: const LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [kGoldLight, kGold, kGoldDark],
                ),
                border: Border.all(color: kGoldLight.withAlpha(150), width: 1.2),
                boxShadow: [
                  BoxShadow(color: kGold.withAlpha(90), blurRadius: 22, offset: const Offset(0, 8)),
                ],
              ),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(cta,
                    style: TextStyle(
                        color: kOnGold, fontSize: d(27), fontWeight: FontWeight.w700)),
                SizedBox(width: d(14)),
                Icon(ctaIcon, color: kOnGold, size: d(36)),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

// ======================================================================
// Arte do cartão do Fortnite (desenhada no app, nas cores da paleta)
// ======================================================================
class _FortniteArt extends StatelessWidget {
  const _FortniteArt();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _FortnitePainter(), child: const SizedBox.expand());
  }
}

class _FortnitePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    final h = s.height;
    final rect = Offset.zero & s;
    // céu
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [kGoldLight, kGold, kGoldDark],
        ).createShader(rect),
    );
    // brilho suave
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.5),
          radius: 0.9,
          colors: [Colors.white.withAlpha(70), Colors.white.withAlpha(0)],
        ).createShader(rect),
    );
    // torres ao longe (ficam atrás das colinas)
    final tower = Paint()..color = const Color(0xff172139);
    void castle(double cx, double tw, double top) {
      canvas.drawRect(Rect.fromLTWH(cx - tw / 2, h * top, tw, h * 0.2), tower);
      final roof = Path()
        ..moveTo(cx - tw * 0.7, h * top)
        ..lineTo(cx, h * top - h * 0.06)
        ..lineTo(cx + tw * 0.7, h * top)
        ..close();
      canvas.drawPath(roof, tower);
    }

    castle(w * 0.78, w * 0.03, 0.69);
    castle(w * 0.84, w * 0.022, 0.72);
    castle(w * 0.90, w * 0.026, 0.73);
    // colinas
    final hills = Path()
      ..moveTo(0, h * 0.86)
      ..quadraticBezierTo(w * 0.12, h * 0.74, w * 0.28, h * 0.82)
      ..quadraticBezierTo(w * 0.45, h * 0.90, w * 0.62, h * 0.80)
      ..quadraticBezierTo(w * 0.80, h * 0.70, w, h * 0.82)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(hills, Paint()..color = const Color(0xff101827));
    // letra F
    final fx = w * 0.405;
    final fy = h * 0.29;
    final fw = w * 0.19;
    final fh = h * 0.5;
    final stem = fw * 0.42;
    final bar = fh * 0.26;
    final mid = fh * 0.44;
    final f = Path()
      ..moveTo(fx, fy)
      ..lineTo(fx + fw, fy)
      ..lineTo(fx + fw, fy + bar)
      ..lineTo(fx + stem, fy + bar)
      ..lineTo(fx + stem, fy + mid)
      ..lineTo(fx + fw * 0.82, fy + mid)
      ..lineTo(fx + fw * 0.82, fy + mid + bar * 0.85)
      ..lineTo(fx + stem, fy + mid + bar * 0.85)
      ..lineTo(fx + stem, fy + fh)
      ..lineTo(fx, fy + fh)
      ..close();
    canvas.drawPath(f.shift(const Offset(3, 4)), Paint()..color = const Color(0x55000000));
    canvas.drawPath(f, Paint()..color = const Color(0xfffff6e0));
  }

  @override
  bool shouldRepaint(_FortnitePainter old) => false;
}
