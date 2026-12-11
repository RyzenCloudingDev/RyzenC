import 'package:flutter/material.dart';
import '../state.dart';
import '../widgets/common.dart';
import 'details.dart';

/// Biblioteca (seus jogos: favoritos e os que você já abriu) e Loja (catálogo todo, com pesquisa).
class LibraryTab extends StatefulWidget {
  final AppState state;
  final bool store;
  const LibraryTab({super.key, required this.state, this.store = false});
  @override
  State<LibraryTab> createState() => _LibraryTabState();
}

class _LibraryTabState extends State<LibraryTab> {
  late final TextEditingController _ctl = TextEditingController(text: widget.state.query);

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Widget _chip(String t, bool on, VoidCallback f, double k) {
    final a = accentOf(context);
    return GestureDetector(
      onTap: f,
      child: Container(
        alignment: Alignment.center,
        padding: EdgeInsets.symmetric(horizontal: 22 * k + 8),
        height: 52 * k + 14,
        decoration: BoxDecoration(
          gradient: on ? accentGradient(a) : const LinearGradient(colors: [Color(0xcc171b27), Color(0x99121620)]),
          borderRadius: BorderRadius.circular(40),
          border: Border.all(color: on ? kGoldLight.withAlpha(160) : const Color(0xff262a37)),
        ),
        child: Text(t,
            style: TextStyle(color: on ? kOnGold : kInk, fontWeight: FontWeight.w800, fontSize: ft(19, k))),
      ),
    );
  }

  Widget _search(AppState s, double k) {
    final a = accentOf(context);
    if (_ctl.text != s.query) {
      _ctl.value = TextEditingValue(text: s.query, selection: TextSelection.collapsed(offset: s.query.length));
    }
    return Container(
      height: 52 * k + 14,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: const Color(0xcc12151f),
        borderRadius: BorderRadius.circular(40),
        border: Border.all(color: const Color(0xff262a37)),
      ),
      child: Row(children: [
        const Icon(Icons.search, color: kInkSoft, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            controller: _ctl,
            onChanged: s.setQuery,
            cursorColor: a,
            style: TextStyle(color: kInk, fontSize: ft(20, k)),
            decoration: InputDecoration(
              border: InputBorder.none,
              hintText: 'Pesquisar jogos...',
              hintStyle: TextStyle(color: kInkSoft, fontSize: ft(20, k)),
              isCollapsed: true,
            ),
          ),
        ),
        if (s.query.isNotEmpty)
          GestureDetector(
            onTap: () => s.setQuery(''),
            child: const Icon(Icons.close, color: kInk, size: 18),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final a = accentOf(context);
    final mq = MediaQuery.of(context);
    final k = mq.size.height / 941.0;
    double d(double px) => px * k;
    final list = widget.store ? s.store : s.library;
    final hPad = d(55);

    final header = Padding(
      padding: EdgeInsets.fromLTRB(mq.padding.left + hPad, d(6), mq.padding.right + hPad, d(6)),
      child: Row(children: [
        if (widget.store)
          Expanded(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: d(700)), child: _search(s, k)))
        else ...[
          for (var i = 0; i < kChips.length; i++) ...[
            _chip(kChips[i], s.chip == i, () => s.setChip(i), k),
            const SizedBox(width: 10),
          ],
          const Spacer(),
        ],
        if (widget.store) const SizedBox(width: 16),
        Text('${list.length} jogos',
            style: TextStyle(color: kInkSoft, fontSize: ft(18, k), fontWeight: FontWeight.w600)),
        if (s.catalogLoading) ...[
          const SizedBox(width: 12),
          SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: a)),
        ],
      ]),
    );

    final Widget body;
    if (list.isEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Text(
            widget.store
                ? (s.catalogLoading ? 'Carregando o catálogo…' : 'Nada encontrado.')
                : (s.chip == 1
                    ? 'Nenhum favorito ainda. Segure um cartão na Loja para favoritar.'
                    : 'Sua biblioteca está vazia. Os jogos que você abrir e os favoritos aparecem aqui.'),
            textAlign: TextAlign.center,
            style: TextStyle(color: kInkSoft, fontSize: ft(22, k)),
          ),
        ),
      );
    } else {
      final grid = GridView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(mq.padding.left + hPad, d(10), mq.padding.right + hPad, d(40)),
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: d(300),
          mainAxisSpacing: d(24),
          crossAxisSpacing: d(24),
          childAspectRatio: 203 / 235,
        ),
        itemCount: list.length,
        itemBuilder: (_, i) => PosterCard(
          item: list[i],
          k: k,
          fav: s.isFav(list[i]),
          onTap: () => showDetails(context, s, list[i]),
          onLongPress: () => s.toggleFav(list[i]),
        ),
      );
      body = widget.store
          ? RefreshIndicator(color: a, onRefresh: () => s.refreshCatalog(force: true), child: grid)
          : grid;
    }

    return Column(children: [header, Expanded(child: body)]);
  }
}
