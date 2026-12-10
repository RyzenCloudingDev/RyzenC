import 'package:flutter/material.dart';
import '../state.dart';
import '../widgets/common.dart';
import 'details.dart';

class LibraryTab extends StatelessWidget {
  final AppState state;
  const LibraryTab({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final a = accentOf(context);
    final list = state.library;
    return Column(children: [
      SizedBox(
        height: 46,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: kChips.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) {
            final on = state.chip == i;
            return GestureDetector(
              onTap: () => state.setChip(i),
              child: Container(
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                decoration: BoxDecoration(
                  gradient: on
                      ? accentGradient(a)
                      : const LinearGradient(colors: [Color(0xcc20283a), Color(0x99202738)]),
                  borderRadius: BorderRadius.circular(23),
                  border: Border.all(color: on ? kGold.withAlpha(210) : const Color(0xff7185ae).withAlpha(75)),
                  boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 10, offset: Offset(0, 4))],
                ),
                child: Text(kChips[i],
                    style: TextStyle(
                        color: on ? kOnGold : kInk,
                        fontWeight: FontWeight.w800)),
              ),
            );
          },
        ),
      ),
      // total de jogos do catálogo do GeForce NOW (arraste a grade para baixo para atualizar)
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
        child: Row(children: [
          Text('${list.length} jogos',
              style: const TextStyle(color: kInkSoft, fontSize: 12.5, fontWeight: FontWeight.w600)),
          const Spacer(),
          if (state.catalogLoading) ...[
            SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: a)),
            const SizedBox(width: 8),
            const Text('Atualizando catálogo…', style: TextStyle(color: kInkSoft, fontSize: 12.5)),
          ],
        ]),
      ),
      const SizedBox(height: 4),
      Expanded(
        child: list.isEmpty
            ? Center(
                child: Text(
                  state.chip == 1 ? 'Nenhum favorito ainda.' : 'Nada encontrado.',
                  style: const TextStyle(color: kInkSoft, fontSize: 15),
                ),
              )
            : RefreshIndicator(
                color: a,
                onRefresh: () => state.refreshCatalog(force: true),
                child: GridView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 2 / 3,
                ),
                itemCount: list.length,
                itemBuilder: (_, i) => GameCard(
                  item: list[i],
                  fav: state.isFav(list[i]),
                  onTap: () => showDetails(context, state, list[i]),
                  onLongPress: () => state.toggleFav(list[i]),
                ),
              ),
              ),
      ),
    ]);
  }
}
