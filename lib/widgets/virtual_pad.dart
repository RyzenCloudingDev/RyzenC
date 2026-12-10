import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../gfn/gfn.dart';

// Botões no padrão XInput (o mesmo que o servidor espera).
const bA = 0x1000, bB = 0x2000, bX = 0x4000, bY = 0x8000;
const bLb = 0x0100, bRb = 0x0200, bStart = 0x0010, bBack = 0x0020, bGuide = 0x0400;
const bL3 = 0x0040, bR3 = 0x0080;
const bDu = 0x0001, bDd = 0x0002, bDl = 0x0004, bDr = 0x0008;

// Tamanho de referência do layout (tela 1568x705); tudo é escalado a partir daqui.
const _refW = 1568.0, _refH = 705.0;

// Cores do estilo "controle de console".
const _fill = Color(0xCC1E4656);
const _fillOn = Color(0xFF3B7189);
const _ring = Color(0x26FFFFFF);
const _edge = Color(0x66FFFFFF);
const _cY = Color(0xFFF2D24A), _cX = Color(0xFF4DA3FF), _cB = Color(0xFFE0605A), _cA = Color(0xFF5FD068);

/// Controle virtual: LT/LB e RT/RB nos cantos, analógicos grandes com L3/R3 embutidos
/// (toque rápido no centro = clique; segurar no centro = L3/R3 apertado), direcional em cruz,
/// ABXY em losango e Home/View/Menu embaixo.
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

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth, h = c.maxHeight;
        final k = math.min(h / _refH, w / 1100);

        // Posiciona pelo centro (cx, cy) nas coordenadas de referência. Esquerda/direita/centro
        // ancoram na borda certa; o grupo do topo ancora em cima, o resto embaixo.
        Widget at(double cx, double cy, double sw, double sh, Widget child, {bool top = false}) {
          final left = cx < 700
              ? cx * k - sw * k / 2
              : cx > 868
                  ? w - (_refW - cx) * k - sw * k / 2
                  : w / 2 + (cx - 784) * k - sw * k / 2;
          final t = top ? cy * k - sh * k / 2 : h - (_refH - cy) * k - sh * k / 2;
          return Positioned(left: left, top: t, width: sw * k, height: sh * k, child: child);
        }

        Widget shoulder(String t, double cx, double cy, ValueChanged<bool> f) => at(
            cx,
            cy,
            135,
            70,
            _Hold(radius: BorderRadius.circular(16 * k), onChange: f, child: _lbl(t, 22 * k)),
            top: true);

        Widget face(String t, Color col, double cx, double cy, int mask) =>
            at(cx, cy, 88, 88, _Hold(onChange: (d) => _btn(mask, d), child: _lbl(t, 30 * k, color: col)));

        Widget small(IconData i, double cx, double cy, int mask) => at(
            cx, cy, 70, 70, _Hold(onChange: (d) => _btn(mask, d), child: Icon(i, color: Colors.white, size: 30 * k)));

        return Stack(children: [
          // topo: gatilhos e bumpers
          shoulder('LT', 107.5, 153, (d) {
            _lt = d ? 255 : 0;
            _send();
          }),
          shoulder('LB', 107.5, 238, (d) => _btn(bLb, d)),
          shoulder('RT', 1460, 153, (d) {
            _rt = d ? 255 : 0;
            _send();
          }),
          shoulder('RB', 1460, 238, (d) => _btn(bRb, d)),
          // esquerda: analógico (L3 embutido) e direcional
          at(
              212,
              423,
              195,
              195,
              _Stick(
                size: 195 * k,
                label: 'L3',
                onMove: (x, y) {
                  _lx = (x * 32767).round();
                  _ly = (-y * 32767).round();
                  _send();
                },
                onClick: (d) => _btn(bL3, d),
              )),
          at(441, 571, 182, 182, _Dpad(size: 182 * k, onChange: _btn)),
          // direita: ABXY e analógico (R3 embutido)
          face('Y', _cY, 1355, 322, bY),
          face('X', _cX, 1270, 407, bX),
          face('B', _cB, 1440, 407, bB),
          face('A', _cA, 1355, 492, bA),
          at(
              1127,
              570,
              180,
              180,
              _Stick(
                size: 180 * k,
                label: 'R3',
                onMove: (x, y) {
                  _rx = (x * 32767).round();
                  _ry = (-y * 32767).round();
                  _send();
                },
                onClick: (d) => _btn(bR3, d),
              )),
          // centro: Home, View (Back) e Menu (Start)
          small(Icons.home_outlined, 784, 568, bGuide),
          small(Icons.filter_none, 744, 652, bBack),
          small(Icons.menu, 824, 652, bStart),
        ]);
      }),
    );
  }
}

Widget _lbl(String t, double size, {Color color = Colors.white}) => Text(t,
    textAlign: TextAlign.center,
    style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: size.clamp(11, 40).toDouble()));

/// Botão que fica apertado enquanto o dedo estiver em cima. Círculo, ou retângulo com [radius].
class _Hold extends StatefulWidget {
  final BorderRadius? radius;
  final Widget child;
  final ValueChanged<bool> onChange;
  const _Hold({required this.child, required this.onChange, this.radius});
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
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: widget.radius == null ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: widget.radius,
          color: _down ? _fillOn : _fill,
          border: Border.all(color: _edge, width: 1.2),
        ),
        child: widget.child,
      ),
    );
  }
}

/// Analógico grande com L3/R3 embutido no miolo:
/// - toque rápido no centro (sem arrastar) = clique do analógico;
/// - segurar parado no centro (~0,35 s) = analógico apertado até soltar o dedo;
/// - arrastar = mover o analógico.
class _Stick extends StatefulWidget {
  final double size;
  final String label;
  final void Function(double x, double y) onMove; // -1..1, y para baixo positivo
  final ValueChanged<bool> onClick;
  const _Stick({required this.size, required this.label, required this.onMove, required this.onClick});
  @override
  State<_Stick> createState() => _StickState();
}

class _StickState extends State<_Stick> {
  static const _holdMs = 350;
  Offset _k = Offset.zero;
  int? _ptr;
  bool _moved = false, _held = false, _lit = false;
  Timer? _t;
  DateTime _t0 = DateTime.now();

  double get _r => widget.size / 2;
  double get _lim => _r * 0.62;

  void _upd(Offset local) {
    var d = local - Offset(_r, _r);
    final dist = d.distance;
    if (!_moved && dist > _r * 0.2) {
      _moved = true;
      _t?.cancel();
    }
    if (!_moved) {
      // ainda no miolo: pode ser um clique, não mexe o analógico
      widget.onMove(0, 0);
      return;
    }
    if (dist > _lim) d = d * (_lim / dist);
    setState(() => _k = d);
    widget.onMove(d.dx / _lim, d.dy / _lim);
  }

  void _pulse() {
    widget.onClick(true);
    setState(() => _lit = true);
    Future.delayed(const Duration(milliseconds: 90), () {
      widget.onClick(false);
      if (mounted) setState(() => _lit = false);
    });
  }

  void _end() {
    final quick = DateTime.now().difference(_t0).inMilliseconds < _holdMs;
    _t?.cancel();
    _ptr = null;
    if (_held) {
      _held = false;
      widget.onClick(false);
      setState(() => _lit = false);
    } else if (!_moved && quick) {
      _pulse();
    }
    _moved = false;
    setState(() => _k = Offset.zero);
    widget.onMove(0, 0);
  }

  @override
  void dispose() {
    _t?.cancel();
    if (_held) widget.onClick(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return Listener(
      onPointerDown: (e) {
        if (_ptr != null) return;
        _ptr = e.pointer;
        _moved = false;
        _held = false;
        _t0 = DateTime.now();
        _t?.cancel();
        _t = Timer(const Duration(milliseconds: _holdMs), () {
          if (!_moved && _ptr != null && mounted) {
            _held = true;
            setState(() => _lit = true);
            widget.onClick(true);
          }
        });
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
          color: _ring,
          border: Border.all(color: _edge, width: 1.4),
        ),
        child: Center(
          child: Transform.translate(
            offset: _k,
            child: Container(
              width: s * 0.5,
              height: s * 0.5,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _lit ? _fillOn : const Color(0xD9183846),
                border: Border.all(color: _lit ? Colors.white70 : const Color(0x55FFFFFF), width: 1.4),
              ),
              child: _lbl(widget.label, s * 0.09, color: _lit ? Colors.white : Colors.white70),
            ),
          ),
        ),
      ),
    );
  }
}

/// Direcional em cruz, com diagonais (dois botões ao mesmo tempo).
class _Dpad extends StatefulWidget {
  final double size;
  final void Function(int mask, bool down) onChange;
  const _Dpad({required this.size, required this.onChange});
  @override
  State<_Dpad> createState() => _DpadState();
}

class _DpadState extends State<_Dpad> {
  static const _all = [bDu, bDd, bDl, bDr];
  int _cur = 0;
  int? _ptr;

  void _upd(Offset p, bool end) {
    var m = 0;
    if (!end) {
      final s = widget.size;
      final d = p - Offset(s / 2, s / 2);
      if (d.distance > s * 0.1) {
        final ax = d.dx.abs(), ay = d.dy.abs();
        if (ax >= ay * 0.5) m |= d.dx > 0 ? bDr : bDl;
        if (ay >= ax * 0.5) m |= d.dy > 0 ? bDd : bDu;
      }
    }
    if (m == _cur) return;
    final off = _cur & ~m, on = m & ~_cur;
    for (final b in _all) {
      if (off & b != 0) widget.onChange(b, false);
    }
    for (final b in _all) {
      if (on & b != 0) widget.onChange(b, true);
    }
    setState(() => _cur = m);
  }

  @override
  void dispose() {
    for (final b in _all) {
      if (_cur & b != 0) widget.onChange(b, false);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (e) {
        if (_ptr != null) return;
        _ptr = e.pointer;
        _upd(e.localPosition, false);
      },
      onPointerMove: (e) {
        if (e.pointer == _ptr) _upd(e.localPosition, false);
      },
      onPointerUp: (e) {
        if (e.pointer == _ptr) {
          _ptr = null;
          _upd(e.localPosition, true);
        }
      },
      onPointerCancel: (e) {
        if (e.pointer == _ptr) {
          _ptr = null;
          _upd(e.localPosition, true);
        }
      },
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: CustomPaint(painter: _DpadPainter(_cur)),
      ),
    );
  }
}

class _DpadPainter extends CustomPainter {
  final int mask;
  _DpadPainter(this.mask);

  @override
  void paint(Canvas c, Size sz) {
    final s = sz.width;
    final ctr = Offset(s / 2, s / 2);
    final arm = s * 0.34;
    final rad = Radius.circular(s * 0.08);
    final v = RRect.fromRectAndRadius(Rect.fromCenter(center: ctr, width: arm, height: s), rad);
    final h = RRect.fromRectAndRadius(Rect.fromCenter(center: ctr, width: s, height: arm), rad);
    final path = Path.combine(PathOperation.union, Path()..addRRect(v), Path()..addRRect(h));
    c.drawPath(path, Paint()..color = _fill);

    // braço apertado fica mais claro
    final on = Paint()..color = _fillOn;
    c.save();
    c.clipPath(path);
    if (mask & bDu != 0) c.drawRect(Rect.fromLTRB(ctr.dx - arm / 2, 0, ctr.dx + arm / 2, ctr.dy), on);
    if (mask & bDd != 0) c.drawRect(Rect.fromLTRB(ctr.dx - arm / 2, ctr.dy, ctr.dx + arm / 2, s), on);
    if (mask & bDl != 0) c.drawRect(Rect.fromLTRB(0, ctr.dy - arm / 2, ctr.dx, ctr.dy + arm / 2), on);
    if (mask & bDr != 0) c.drawRect(Rect.fromLTRB(ctr.dx, ctr.dy - arm / 2, s, ctr.dy + arm / 2), on);
    c.restore();

    c.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = _edge);

    // setas
    void tri(Offset at, double angle, bool active) {
      final t = s * 0.06;
      c.save();
      c.translate(at.dx, at.dy);
      c.rotate(angle);
      final p = Path()
        ..moveTo(0, -t)
        ..lineTo(t * 0.95, t * 0.6)
        ..lineTo(-t * 0.95, t * 0.6)
        ..close();
      c.drawPath(p, Paint()..color = active ? Colors.white : const Color(0xAAFFFFFF));
      c.restore();
    }

    final d = s * 0.3;
    tri(Offset(ctr.dx, ctr.dy - d), 0, mask & bDu != 0);
    tri(Offset(ctr.dx + d, ctr.dy), math.pi / 2, mask & bDr != 0);
    tri(Offset(ctr.dx, ctr.dy + d), math.pi, mask & bDd != 0);
    tri(Offset(ctr.dx - d, ctr.dy), -math.pi / 2, mask & bDl != 0);
  }

  @override
  bool shouldRepaint(covariant _DpadPainter o) => o.mask != mask;
}
