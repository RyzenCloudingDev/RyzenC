import 'package:flutter/material.dart';
import '../gfn/gfn.dart';

// Teclas padrão do Fortnite no PC (códigos de tecla do Windows). Se você mudou os atalhos
// no jogo, é só ajustar aqui.
const _vkW = 0x57, _vkA = 0x41, _vkS = 0x53, _vkD = 0x44;
const _vkSpace = 0x20, _vkShift = 0x10, _vkCtrl = 0x11;
const _vkR = 0x52, _vkE = 0x45;
const _vkQ = 0x51; // alternar construção
const _vkWall = 0x5A, _vkFloor = 0x58, _vkStairs = 0x43, _vkRoof = 0x56; // Z X C V
const _vkEdit = 0x47; // G
const _vkPickaxe = 0x46; // F
const _vkSlots = [0x31, 0x32, 0x33, 0x34, 0x35]; // 1 a 5

/// Sensibilidade da mira ao arrastar o dedo (aumente para girar mais rápido).
const double kFortniteLookSens = 1.8;

void _key(int vk, bool down) => Gfn.key(vk, down).catchError((_) {});
void _mouse(int b, bool down) => Gfn.mouseButton(b, down).catchError((_) {});

/// Toque para o Fortnite: analógico = WASD, arrastar na direita = mirar (mouse), botões = teclas.
class FortnitePad extends StatelessWidget {
  const FortnitePad({super.key});

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    return SafeArea(
      child: Stack(children: [
        // área de mira (atrás dos botões)
        Positioned(top: 0, bottom: 0, right: 0, width: w * 0.55, child: const _LookArea()),
        // esquerda: movimento
        const Positioned(left: 28, bottom: 18, child: _MoveStick()),
        Positioned(left: 196, bottom: 40, child: _Hold(label: 'Shift', size: 46, onChange: (d) => _key(_vkShift, d))),
        // topo: picareta e armas
        Positioned(
          top: 8,
          left: 0,
          right: 0,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _Hold(label: '⛏', size: 40, onChange: (d) => _key(_vkPickaxe, d)),
            for (var i = 0; i < _vkSlots.length; i++) ...[
              const SizedBox(width: 6),
              _Hold(label: '${i + 1}', size: 40, onChange: (d) => _key(_vkSlots[i], d)),
            ],
          ]),
        ),
        // construção
        Positioned(
          top: 56,
          right: 16,
          child: Row(children: [
            _Hold(label: 'Q', size: 40, color: const Color(0xcc3d7fd6), onChange: (d) => _key(_vkQ, d)),
            const SizedBox(width: 6),
            _Hold(label: 'Pa', size: 40, onChange: (d) => _key(_vkWall, d)),
            const SizedBox(width: 6),
            _Hold(label: 'Pi', size: 40, onChange: (d) => _key(_vkFloor, d)),
            const SizedBox(width: 6),
            _Hold(label: 'Es', size: 40, onChange: (d) => _key(_vkStairs, d)),
            const SizedBox(width: 6),
            _Hold(label: 'Te', size: 40, onChange: (d) => _key(_vkRoof, d)),
            const SizedBox(width: 6),
            _Hold(label: 'Ed', size: 40, onChange: (d) => _key(_vkEdit, d)),
          ]),
        ),
        // direita: combate e ações
        Positioned(right: 28, bottom: 28, child: _Hold(label: 'ATIRAR', size: 84, color: const Color(0xccd64545), onChange: (d) => _mouse(1, d))),
        Positioned(right: 28, bottom: 124, child: _Hold(label: 'MIRAR', size: 56, onChange: (d) => _mouse(3, d))),
        Positioned(right: 124, bottom: 28, child: _Hold(label: 'PULAR', size: 64, color: const Color(0xcc4caf50), onChange: (d) => _key(_vkSpace, d))),
        Positioned(right: 202, bottom: 28, child: _Hold(label: 'Agach', size: 50, onChange: (d) => _key(_vkCtrl, d))),
        Positioned(right: 130, bottom: 102, child: _Hold(label: 'R', size: 46, onChange: (d) => _key(_vkR, d))),
        Positioned(right: 186, bottom: 98, child: _Hold(label: 'E', size: 46, onChange: (d) => _key(_vkE, d))),
      ]),
    );
  }
}

class _Hold extends StatefulWidget {
  final String label;
  final double size;
  final Color? color;
  final ValueChanged<bool> onChange;
  const _Hold({required this.label, required this.size, required this.onChange, this.color});
  @override
  State<_Hold> createState() => _HoldState();
}

class _HoldState extends State<_Hold> {
  bool _down = false;

  void _set(bool v) {
    if (v == _down) return;
    setState(() => _down = v);
    widget.onChange(v);
  }

  @override
  void dispose() {
    if (_down) widget.onChange(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.color ?? const Color(0xcc3a2e22);
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: Container(
        width: widget.size,
        height: widget.size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _down ? c.withAlpha(255) : c.withAlpha(150),
          border: Border.all(color: const Color(0x99e2c27a), width: 1.4),
        ),
        child: Text(widget.label,
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: widget.size > 60 ? 14 : 12)),
      ),
    );
  }
}

/// Analógico que aperta W/A/S/D.
class _MoveStick extends StatefulWidget {
  const _MoveStick();
  @override
  State<_MoveStick> createState() => _MoveStickState();
}

class _MoveStickState extends State<_MoveStick> {
  static const double _s = 150;
  Offset _k = Offset.zero;
  int? _ptr;
  Set<int> _on = {};

  void _apply(Set<int> want) {
    for (final vk in _on.difference(want)) {
      _key(vk, false);
    }
    for (final vk in want.difference(_on)) {
      _key(vk, true);
    }
    _on = want;
  }

  void _upd(Offset local) {
    const r = _s / 2;
    var d = local - const Offset(r, r);
    final m = d.distance;
    if (m > r * 0.8) d = d * (r * 0.8 / m);
    setState(() => _k = d);
    final nx = d.dx / (r * 0.8), ny = d.dy / (r * 0.8);
    final want = <int>{};
    if (nx > 0.35) want.add(_vkD);
    if (nx < -0.35) want.add(_vkA);
    if (ny > 0.35) want.add(_vkS);
    if (ny < -0.35) want.add(_vkW);
    _apply(want);
  }

  void _end() {
    _ptr = null;
    setState(() => _k = Offset.zero);
    _apply({});
  }

  @override
  void dispose() {
    _apply({});
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (e) {
        if (_ptr != null) return;
        _ptr = e.pointer;
        _upd(e.localPosition);
      },
      onPointerMove: (e) {
        if (e.pointer == _ptr) _upd(e.localPosition);
      },
      onPointerUp: (e) {
        if (e.pointer == _ptr) _end();
      },
      onPointerCancel: (e) {
        if (e.pointer == _ptr) _end();
      },
      child: Container(
        width: _s,
        height: _s,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0x553a2e22),
          border: Border.all(color: const Color(0x88e2c27a), width: 1.4),
        ),
        child: Center(
          child: Transform.translate(
            offset: _k,
            child: Container(
              width: _s * 0.38,
              height: _s * 0.38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xcc5a4630),
                border: Border.all(color: const Color(0xccf0d595), width: 1.4),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Arrastar o dedo gira a câmera (movimento do mouse).
class _LookArea extends StatefulWidget {
  const _LookArea();
  @override
  State<_LookArea> createState() => _LookAreaState();
}

class _LookAreaState extends State<_LookArea> {
  int? _ptr;
  double _ax = 0, _ay = 0;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) => _ptr ??= e.pointer,
      onPointerMove: (e) {
        if (e.pointer != _ptr) return;
        _ax += e.delta.dx * kFortniteLookSens;
        _ay += e.delta.dy * kFortniteLookSens;
        final ix = _ax.truncate(), iy = _ay.truncate();
        if (ix != 0 || iy != 0) {
          _ax -= ix;
          _ay -= iy;
          Gfn.mouseMove(ix, iy).catchError((_) {});
        }
      },
      onPointerUp: (e) {
        if (e.pointer == _ptr) _ptr = null;
      },
      onPointerCancel: (e) {
        if (e.pointer == _ptr) _ptr = null;
      },
      child: const SizedBox.expand(),
    );
  }
}
