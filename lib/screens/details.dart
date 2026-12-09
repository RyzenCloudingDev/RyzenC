import 'package:flutter/material.dart';
import '../models.dart';
import '../state.dart';
import '../widgets/common.dart';
import '../engine/engine_titles.dart';
import 'cloud_player.dart';
import 'engine_player.dart';

void openCloud(BuildContext context, AppState s, CloudItem g) {
  // Modo PC: jogos do xCloud abrem pelo motor do XStreaming (teclado e mouse nativos).
  // Apps e links sem productId continuam no navegador, como nos outros modos.
  final pid = g.isApp ? null : EngineTitles.productId(g.url);
  if (s.gameMode == 0 && pid != null) {
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => EnginePlayer(item: g, state: s, productId: pid)));
    return;
  }
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => CloudPlayer(item: g, state: s)));
}

void showDetails(BuildContext context, AppState s, CloudItem g) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => ListenableBuilder(
      listenable: s,
      builder: (ctx, _) {
        final a = accentOf(ctx);
        final fav = s.isFav(g);
        return Container(
          margin: const EdgeInsets.all(12),
          child: Panel(
            radius: 30,
            padding: const EdgeInsets.all(18),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 118, height: 177, child: Cover(g, radius: 18)),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(g.title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: kInk, fontSize: 21, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    Wrap(spacing: 8, runSpacing: 6, children: [
                      _chip(g.kind, a, true),
                      _chip(g.platform, a, false),
                    ]),
                    const SizedBox(height: 12),
                    Text(g.summary, style: const TextStyle(color: kInkSoft, fontSize: 14, height: 1.3)),
                  ]),
                ),
              ]),
              const SizedBox(height: 18),
              Row(children: [
                Expanded(
                  flex: 3,
                  child: NeonButton(
                    label: g.isApp ? 'Abrir' : 'Jogar',
                    icon: Icons.play_arrow_rounded,
                    primary: true,
                    onTap: () {
                      Navigator.of(ctx).pop();
                      openCloud(context, s, g);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 3,
                  child: NeonButton(
                    label: fav ? 'Remover' : 'Favoritar',
                    icon: fav ? Icons.favorite : Icons.favorite_border,
                    onTap: () => s.toggleFav(g),
                  ),
                ),
              ]),
            ]),
          ),
        );
      },
    ),
  );
}

Widget _chip(String t, Color a, bool filled) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: filled ? a : Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: a, width: 1.2),
      ),
      child: Text(t,
          style: TextStyle(
              color: filled ? kOnGold : kInk,
              fontWeight: FontWeight.w700,
              fontSize: 12)),
    );
