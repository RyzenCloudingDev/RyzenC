import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models.dart';
import 'common.dart';

/// Tela de carregamento que cobre o site do Ryzen Cloud até a sessão iniciar.
class LoadingOverlay extends StatefulWidget {
  final CloudItem item;
  final String status;
  final double? progress; // 0..1 ou null (indeterminado)
  final DateTime startedAt; // para o temporizador de espera/fila
  final String? queueText; // linha da fila lida do site (posição / tempo estimado)
  final String? errorText; // aviso de erro lido do site
  const LoadingOverlay({
    super.key,
    required this.item,
    required this.status,
    required this.progress,
    required this.startedAt,
    this.queueText,
    this.errorText,
  });

  @override
  State<LoadingOverlay> createState() => _LoadingOverlayState();
}

class _LoadingOverlayState extends State<LoadingOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))
        ..repeat(reverse: true);
  // atualiza o temporizador a cada segundo
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  String _elapsed() {
    final d = DateTime.now().difference(widget.startedAt);
    String two(int n) => n.toString().padLeft(2, '0');
    final m = two(d.inMinutes % 60), sec = two(d.inSeconds % 60);
    return d.inHours > 0 ? '${d.inHours}:$m:$sec' : '$m:$sec';
  }

  @override
  void dispose() {
    _tick?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = accentOf(context);
    final size = MediaQuery.of(context).size;
    final coverH = math.min(size.shortestSide * 0.62, 260.0);
    final coverW = coverH * 2 / 3;
    return Stack(fit: StackFit.expand, children: [
      const GlassBackground(),
      const ColoredBox(color: Color(0x66000000)),
      SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              AnimatedBuilder(
                animation: _c,
                builder: (_, child) => Container(
                  width: coverW,
                  height: coverH,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: kGold.withAlpha(170), width: 1.6),
                    boxShadow: [
                      BoxShadow(
                        color: a.withAlpha((90 + 90 * _c.value).round()),
                        blurRadius: 22 + 20 * _c.value,
                      ),
                    ],
                  ),
                  child: child,
                ),
                child: Cover(widget.item, radius: 22),
              ),
              const SizedBox(width: 32),
              SizedBox(
                width: math.min(340.0, size.width * 0.45),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: kInk, fontSize: 24, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 14),
                    Text(widget.status,
                        style: const TextStyle(
                            color: kInk, fontSize: 15, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: widget.progress,
                        minHeight: 6,
                        color: a,
                        backgroundColor: kGold.withAlpha(45),
                      ),
                    ),
                    if (widget.queueText != null) ...[
                      const SizedBox(height: 12),
                      Text(widget.queueText!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: kGold, fontSize: 14, fontWeight: FontWeight.w700)),
                    ],
                    if (!widget.item.isApp) ...[
                      const SizedBox(height: 12),
                      Row(children: [
                        const Icon(Icons.timer_outlined, color: kInkSoft, size: 16),
                        const SizedBox(width: 6),
                        Text('Esperando há ${_elapsed()}',
                            style: const TextStyle(
                                color: kInk,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                fontFeatures: [FontFeature.tabularFigures()])),
                      ]),
                    ],
                    const SizedBox(height: 12),
                    if (widget.errorText != null) ...[
                      Text(widget.errorText!,
                          maxLines: 7,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: kGold, fontSize: 13)),
                      const SizedBox(height: 6),
                      const Text('Toque em ☰ para sair e tentar de novo.',
                          style: TextStyle(color: kInkSoft, fontSize: 12.5)),
                    ] else
                      const Text('Isso pode levar alguns instantes.',
                          style: TextStyle(color: kInkSoft, fontSize: 12.5)),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
    ]);
  }
}
