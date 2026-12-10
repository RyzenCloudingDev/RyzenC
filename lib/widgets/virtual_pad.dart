import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../gfn/gfn.dart';

// Botões no padrão XInput (o mesmo que o servidor espera).
const bA = 0x1000, bB = 0x2000, bX = 0x4000, bY = 0x8000;
const bLb = 0x0100, bRb = 0x0200, bStart = 0x0010, bBack = 0x0020;
const bDu = 0x0001, bDd = 0x0002, bDl = 0x0004, bDr = 0x0008;

/// Controle virtual simples (dois analógicos, ABXY, direcional, gatilhos e botões de topo).
class VirtualPad extends StatefulWidget {
  const VirtualPad({super.key});
  @override
  State<VirtualPad> createState() => _VirtualPadState();
}

class _VirtualPadState extends State<VirtualPad> {
  int _buttons = 0, _lt = 0, _rt = 0, _lx = 0, _ly = 0, _rx = 0, _ry = 0;
  String _last = '';

  void _send() {
    final k = '$_buttons/$_lt/$_rt/$_lx/$_ly/$_rx/$_ry';
    if (k == _last) return;
    _last = k;
    Gfn.vpad(_buttons, _lt, _rt, _lx, _ly, _rx, _ry).catchError((_) {});
  }

  void _btn(int mask, bool down) {
    _buttons = down ? (_buttons | mask) : (_buttons & ~mask);
    _send();
  }

  @override
  void dispose() {
    Gfn.vpad(0, 0, 0, 0, 0, 0, 0).catchError((_) {});
    super.dispose();
  }

  Widget _mk(String t, int mask, {double size = 54, Color? color}) =>
      _PadButton(label: t, size: size, color: color, onChange: (d) => _btn(mask, d));

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Stack(children: [
        // topo
        Positioned(left: 24, top: 8, child: Row(children: [
          _PadButton(label: 'LT', size: 46, onChange: (d) {
            _lt = d ? 255 : 0;
            _send();
          }),
          const SizedBox(width: 8),
          _mk('LB', bLb, size: 46),
        ])),
        Positioned(right: 24, top: 8, child: Row(children: [
          _mk('RB', bRb, size: 46),
          const SizedBox(width: 8),
          _PadButton(label: 'RT', size: 46, onChange: (d) {
            _rt = d ? 255 : 0;
            _send();
          }),
        ])),
        Positioned(left: 0, right: 0, top: 12, child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _mk('◀▬', bBack, size: 38),
          const SizedBox(width: 14),
          _mk('▬▶', bStart, size: 38),
        ])),
        // esquerda: analógico + direcional
        Positioned(left: 28, bottom: 18, child: _Stick(onChange: (x, y) {
          _lx = (x * 32767).round();
          _ly = (-y * 32767).round();
          _send();
        })),
        Positioned(left: 190, bottom: 130, child: _Dpad(onChange: (m, d) => _btn(m, d))),
        // direita: ABXY + analógico direito
        Positioned(right: 24, bottom: 18, child: SizedBox(
          width: 170,
          height: 170,
          child: Stack(children: [
            Positioned(top: 0, left: 58, child: _mk('Y', bY, color: const Color(0xccd9b13a))),
            Positioned(bottom: 0, left: 58, child: _mk('A', bA, color: const Color(0xcc4caf50))),
            Positioned(left: 0, top: 58, child: _mk('X', bX, color: const Color(0xcc3d7fd6))),
            Positioned(right: 0, top: 58, child: _mk('B', bB, color: const Color(0xccd64545))),
          ]),
        )),
        Positioned(right: 210, bottom: 18, child: _Stick(size: 130, onChange: (x, y) {
          _rx = (x * 32767).round();
          _ry = (-y * 32767).round();
          _send();
        })),
      ]),
    );
  }

}

class _PadButton extends StatefulWidget {
  final String label;
  final double size;
  final Color? color;
  final ValueChanged<bool> onChange;
  const _PadButton({required this.label, required this.size, required this.onChange, this.color});
  @override
  State<_PadButton> createState() => _PadButtonState();
}

class _PadButtonState extends State<_PadButton> {
  bool _down = false;
  void _set(bool v) {
    if (v == _down) return;
    setState(() => _down = v);
    widget.onChange(v);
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
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: widget.size > 44 ? 16 : 12)),
      ),
    );
  }
}

class _Stick extends StatefulWidget {
  final double size;
  final void Function(double x, double y) onChange; // -1..1, y para baixo positivo
  const _Stick({required this.onChange, this.size = 150});
  @override
  State<_Stick> createState() => _StickState();
}

class _StickState extends State<_Stick> {
  Offset _k = Offset.zero;
  int? _ptr;

  void _upd(Offset local) {
    final r = widget.size / 2;
    var d = local - Offset(r, r);
    final m = d.distance;
    if (m > r * 0.8) d = d * (r * 0.8 / m);
    setState(() => _k = d);
    widget.onChange(d.dx / (r * 0.8), d.dy / (r * 0.8));
  }

  void _end() {
    _ptr = null;
    setState(() => _k = Offset.zero);
    widget.onChange(0, 0);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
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
        width: s,
        height: s,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0x553a2e22),
          border: Border.all(color: const Color(0x88e2c27a), width: 1.4),
        ),
        child: Center(
          child: Transform.translate(
            offset: _k,
            child: Container(
              width: s * 0.38,
              height: s * 0.38,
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

class _Dpad extends StatefulWidget {
  final void Function(int mask, bool down) onChange;
  const _Dpad({required this.onChange});
  @override
  State<_Dpad> createState() => _DpadState();
}

class _DpadState extends State<_Dpad> {
  int _cur = 0;
  static const double s = 110;

  void _upd(Offset p, bool end) {
    var m = 0;
    if (!end) {
      final d = p - const Offset(s / 2, s / 2);
      if (d.distance > 12) {
        if (d.dx.abs() > d.dy.abs()) {
          m = d.dx > 0 ? bDr : bDl;
        } else {
          m = d.dy > 0 ? bDd : bDu;
        }
      }
    }
    if (m == _cur) return;
    if (_cur != 0) widget.onChange(_cur, false);
    if (m != 0) widget.onChange(m, true);
    _cur = m;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (e) => _upd(e.localPosition, false),
      onPointerMove: (e) => _upd(e.localPosition, false),
      onPointerUp: (e) => _upd(e.localPosition, true),
      onPointerCancel: (e) => _upd(e.localPosition, true),
      child: Container(
        width: s,
        height: s,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0x443a2e22),
          border: Border.all(color: const Color(0x66e2c27a)),
        ),
        child: CustomPaint(painter: _DpadPainter()),
      ),
    );
  }
}

class _DpadPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = const Color(0x99f0d595)
      ..style = PaintingStyle.fill;
    final cx = s.width / 2, cy = s.height / 2, r = s.width * 0.3;
    for (final a in [0.0, math.pi / 2, math.pi, 3 * math.pi / 2]) {
      final path = Path()
        ..moveTo(cx + math.cos(a) * r, cy + math.sin(a) * r)
        ..lineTo(cx + math.cos(a + 0.5) * r * 0.5, cy + math.sin(a + 0.5) * r * 0.5)
        ..lineTo(cx + math.cos(a - 0.5) * r * 0.5, cy + math.sin(a - 0.5) * r * 0.5)
        ..close();
      c.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => false;
}
