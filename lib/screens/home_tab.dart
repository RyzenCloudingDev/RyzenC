import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models.dart';
import '../state.dart';
import '../widgets/common.dart';
import 'details.dart';

/// Tela inicial na horizontal. Todas as medidas vêm da imagem de referência (1672 x 941 px)
/// e são escaladas pela altura real da tela (k = altura / 941). Ocupa a tela toda: a barra do
/// topo (Shell) é desenhada por cima.
class HomeTab extends StatefulWidget {
  final AppState state;
  const HomeTab({super.key, required this.state});
  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  final _node = FocusNode();
  final _scroll = ScrollController();
  int? _focus;

  AppState get _s => widget.state;

  @override
  void dispose() {
    _node.dispose();
    _scroll.dispose();
    super.dispose();
  }

  int _focusIndex(List<CloudItem> row) {
    if (row.isEmpty) return 0;
    var i = _focus;
    if (i == null) {
      final h = _s.highlight.id;
      i = row.indexWhere((g) => g.id == h);
      if (i < 0) i = 0;
    }
    return i.clamp(0, row.length - 1);
  }

  void _move(int delta, List<CloudItem> row, double step) {
    if (row.isEmpty) return;
    final i = (_focusIndex(row) + delta).clamp(0, row.length - 1);
    setState(() => _focus = i);
    if (_scroll.hasClients) {
      final target = (i * step - 40).clamp(0.0, _scroll.position.maxScrollExtent);
      _scroll.animateTo(target, duration: const Duration(milliseconds: 180), curve: Curves.easeOut);
    }
  }

  KeyEventResult _key(FocusNode n, KeyEvent e, List<CloudItem> row, double step) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowRight) {
      _move(1, row, step);
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      _move(-1, row, step);
    } else if (k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.select ||
        k == LogicalKeyboardKey.gameButtonA) {
      if (row.isNotEmpty) openCloud(context, _s, row[_focusIndex(row)]);
    } else if (k == LogicalKeyboardKey.gameButtonX) {
      _s.setTab(2);
    } else if (k == LogicalKeyboardKey.gameButtonY) {
      if (row.isNotEmpty) _s.toggleFav(row[_focusIndex(row)]);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final mq = MediaQuery.of(context);
    final k = mq.size.height / 941.0;
    double d(double px) => px * k;
    final padL = mq.padding.left;
    final padR = mq.padding.right;
    final width = mq.size.width;

    final row = s.homeRow;
    final fi = _focusIndex(row);
    final item = s.highlight;
    final free = item.title.toLowerCase().contains('fortnite');
    final desc = free ? 'Jogue de graça e viva grandes batalhas.' : item.summary;

    final cardW = d(652);
    final cardLeft = width - padR - d(42) - cardW;
    final heroRight = padL + d(470);
    final ctrlW = d(554);
    final ctrlCenter = (heroRight + cardLeft) / 2;
    final step = d(203 + 22);

    return Focus(
      focusNode: _node,
      autofocus: true,
      onKeyEvent: (n, e) => _key(n, e, row, step),
      child: Stack(clipBehavior: Clip.none, children: [
        // controle (fundo)
        Positioned(
          left: ctrlCenter - ctrlW / 2,
          top: d(94),
          width: ctrlW,
          height: d(400),
          child: IgnorePointer(
            child: Image.asset(
              'assets/img/controller.png',
              fit: BoxFit.fill,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => const SizedBox(),
            ),
          ),
        ),
        // título "RYZEN CLOUD"
        Positioned(
          left: padL + d(56),
          top: d(180),
          width: d(316),
          height: d(140),
          child: IgnorePointer(
            child: Image.asset(
              'assets/img/title.png',
              fit: BoxFit.fill,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => Text('RYZEN CLOUD',
                  style: TextStyle(
                      color: kInk, fontSize: d(70), fontWeight: FontWeight.w900, fontStyle: FontStyle.italic)),
            ),
          ),
        ),
        // subtítulo
        Positioned(
          left: padL + d(61),
          top: d(333),
          child: Text('Seus jogos favoritos, onde você estiver.',
              style: TextStyle(color: const Color(0xffa9adb9), fontSize: ft(23, k))),
        ),
        // Jogar agora
        Positioned(
          left: padL + d(56),
          top: d(386),
          width: d(339),
          height: d(64),
          child: GestureDetector(
            onTap: () => openCloud(context, s, s.quickPlay),
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: d(30)),
              decoration: BoxDecoration(
                color: const Color(0xcc11131a),
                borderRadius: BorderRadius.circular(d(32)),
                border: Border.all(color: const Color(0xff262a37), width: 1),
                boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 16, offset: Offset(0, 6))],
              ),
              child: Row(children: [
                Icon(Icons.play_arrow_rounded, color: Colors.white, size: ic(38, k)),
                SizedBox(width: d(16)),
                Expanded(
                  child: Text('Jogar agora · Nuvem',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.white, fontSize: ft(22, k), fontWeight: FontWeight.w500)),
                ),
                Icon(Icons.chevron_right_rounded, color: const Color(0xffb4b8c4), size: ic(30, k)),
              ]),
            ),
          ),
        ),
        // Destaque da Semana
        Positioned(
          right: padR + d(42),
          top: d(168),
          width: cardW,
          height: d(294),
          child: _featureCard(context, k, item, desc, free),
        ),
        // título da linha
        Positioned(
          left: padL + d(58),
          right: padR + d(52),
          top: d(497),
          height: d(46),
          child: Row(children: [
            Icon(Icons.star_rounded, color: kStar, size: ic(34, k)),
            SizedBox(width: d(14)),
            Text(s.homeRowTitle,
                style: TextStyle(color: kInk, fontSize: ft(27, k), fontWeight: FontWeight.w800)),
            const Spacer(),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => s.favorites.isNotEmpty ? s.showAllFavorites() : s.setTab(2),
              child: Row(children: [
                Text('Ver mais', style: TextStyle(color: const Color(0xff9e9ba3), fontSize: ft(19, k))),
                SizedBox(width: d(10)),
                Icon(Icons.chevron_right_rounded, color: const Color(0xff9e9ba3), size: ic(26, k)),
              ]),
            ),
          ]),
        ),
        // linha de jogos
        Positioned(
          left: 0,
          right: 0,
          top: d(543),
          height: d(246),
          child: row.isEmpty
              ? Padding(
                  padding: EdgeInsets.only(left: padL + d(58)),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      s.catalogLoading && s.all.isEmpty
                          ? 'Carregando jogos…'
                          : 'Nenhum favorito ainda. Na Loja, segure um jogo para favoritar.',
                      style: TextStyle(color: kInkSoft, fontSize: ft(20, k)),
                    ),
                  ),
                )
              : ListView.builder(
                  controller: _scroll,
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  padding: EdgeInsets.only(left: padL + d(55), right: d(40)),
                  itemCount: row.length,
                  itemBuilder: (_, i) {
                    final on = i == fi;
                    return Padding(
                      padding: EdgeInsets.only(right: d(22)),
                      child: SizedBox(
                        width: d(203) + (on ? d(12) : 0),
                        child: Center(
                          child: SizedBox(
                            height: d(235) + (on ? d(8) : 0),
                            child: PosterCard(
                              item: row[i],
                              k: k,
                              focused: on,
                              showPlay: i == 0,
                              onTap: () {
                                setState(() => _focus = i);
                                showDetails(context, s, row[i]);
                              },
                              onLongPress: () => s.toggleFav(row[i]),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
        // dicas do controle
        Positioned(
          left: padL + d(52),
          top: d(835),
          child: Row(children: [
            HintPill(
                glyph: 'A',
                label: 'JOGAR',
                k: k,
                onTap: () {
                  if (row.isNotEmpty) openCloud(context, s, row[fi]);
                }),
            SizedBox(width: d(24)),
            HintPill(glyph: 'X', label: 'BUSCAR', k: k, onTap: () => s.setTab(2)),
            SizedBox(width: d(21)),
            HintPill(glyph: 'B', label: 'VOLTAR', k: k, onTap: () => setState(() => _focus = null)),
            SizedBox(width: d(20)),
            HintPill(
                glyph: 'Y',
                label: 'OPÇÕES',
                k: k,
                onTap: () {
                  if (row.isNotEmpty) s.toggleFav(row[fi]);
                }),
          ]),
        ),
      ]),
    );
  }

  Widget _featureCard(BuildContext context, double k, CloudItem item, String desc, bool free) {
    double d(double px) => px * k;
    final s = _s;
    return GestureDetector(
      onTap: () => showDetails(context, s, item),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xe60f1014),
          borderRadius: BorderRadius.circular(d(28)),
          border: Border.all(color: const Color(0xff202130), width: 1),
          boxShadow: [
            const BoxShadow(color: Color(0x88000000), blurRadius: 24, offset: Offset(0, 10)),
            BoxShadow(color: kGold.withAlpha(34), blurRadius: d(26), offset: Offset(0, d(6))),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(d(28)),
          child: Stack(children: [
            // cabeçalho
            Positioned(
              left: d(27),
              top: d(15),
              child: Row(children: [
                Container(
                  width: d(6) < 2.5 ? 2.5 : d(6),
                  height: d(28),
                  decoration: BoxDecoration(color: const Color(0xff56bbf0), borderRadius: BorderRadius.circular(3)),
                ),
                SizedBox(width: d(18)),
                Text('Destaque da Semana',
                    style: TextStyle(color: Colors.white, fontSize: ft(24, k), fontWeight: FontWeight.w800)),
              ]),
            ),
            // arte
            Positioned(
              left: d(20),
              top: d(58),
              width: d(364),
              height: d(218),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(d(14)),
                child: Cover(item, radius: 0, wide: true, alignment: const Alignment(0, -0.2)),
              ),
            ),
            // coluna da direita
            Positioned(
              left: d(408),
              top: d(62),
              child: Container(
                height: d(37),
                padding: EdgeInsets.symmetric(horizontal: d(16)),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: const Color(0xff1e274c), borderRadius: BorderRadius.circular(d(14))),
                child: Text(free ? 'Gratuito' : 'GeForce NOW',
                    style: TextStyle(color: const Color(0xff5fb6f5), fontSize: ft(19, k), fontWeight: FontWeight.w600)),
              ),
            ),
            Positioned(
              left: d(408),
              top: d(108),
              right: d(14),
              child: Text(item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white, fontSize: ft(32, k), fontWeight: FontWeight.w800)),
            ),
            Positioned(
              left: d(408),
              top: d(160),
              width: d(144),
              height: d(48),
              child: GestureDetector(
                onTap: () => openCloud(context, s, item),
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xff1a1c25),
                    borderRadius: BorderRadius.circular(d(24)),
                    border: Border.all(color: const Color(0xff2b2e3b), width: 1),
                  ),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.play_arrow_rounded, color: Colors.white, size: ic(28, k)),
                    SizedBox(width: d(10)),
                    Text('Jogar', style: TextStyle(color: Colors.white, fontSize: ft(21, k), fontWeight: FontWeight.w500)),
                  ]),
                ),
              ),
            ),
            Positioned(
              left: d(408),
              top: d(232),
              right: d(14),
              child: Text(desc,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: const Color(0xffa3a6b0), fontSize: ft(20, k), height: 1.25)),
            ),
            // linha azul na borda de baixo
            Positioned(
              left: d(60),
              right: d(60),
              bottom: 0,
              height: 1.5,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [Color(0x0056bbf0), Color(0xcc56bbf0), Color(0x0056bbf0)]),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
