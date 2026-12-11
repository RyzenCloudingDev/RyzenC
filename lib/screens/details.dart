import 'package:flutter/material.dart';
import '../models.dart';
import '../state.dart';
import '../widgets/common.dart';
import 'gfn_player.dart';

void openCloud(BuildContext context, AppState s, CloudItem g) {
  if (g.appId == '0') {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('O catálogo ainda está carregando. Tente em instantes.')));
    return;
  }
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => GfnPlayer(item: g, state: s)));
}

void showDetails(BuildContext context, AppState s, CloudItem g) {
  showDialog(
    context: context,
    barrierColor: const Color(0xaa000000),
    builder: (ctx) => ListenableBuilder(
      listenable: s,
      builder: (ctx, _) {
        final a = accentOf(ctx);
        final fav = s.isFav(g);
        return Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: SingleChildScrollView(
              child: Panel(
            radius: 30,
            padding: const EdgeInsets.all(18),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 100, height: 150, child: Cover(g, radius: 16)),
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
            ),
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
