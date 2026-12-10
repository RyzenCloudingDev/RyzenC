import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../gfn/gfn.dart';
import '../state.dart';
import '../widgets/common.dart';

/// Entrada da conta NVIDIA (GeForce NOW) por código: a pessoa abre a página da NVIDIA, entra e
/// confirma o código. O login fica salvo no aparelho e renova sozinho.
class LoginGate extends StatefulWidget {
  final AppState state;
  const LoginGate({super.key, required this.state});
  @override
  State<LoginGate> createState() => _LoginGateState();
}

class _LoginGateState extends State<LoginGate> {
  String _status = 'Verificando sua conta…';
  String? _error;
  String? _code;
  String? _link;
  Timer? _timer;
  bool _stopped = false;

  @override
  void initState() {
    super.initState();
    Gfn.init();
    _start();
  }

  @override
  void dispose() {
    _stopped = true;
    _timer?.cancel();
    super.dispose();
  }

  String _friendly(Object e) {
    final m = e.toString().replaceFirst('PlatformException', '').trim();
    return m.length > 180 ? '${m.substring(0, 180)}…' : m;
  }

  Future<void> _start() async {
    _timer?.cancel();
    setState(() {
      _error = null;
      _code = null;
      _link = null;
      _status = 'Verificando sua conta…';
    });
    try {
      final a = await Gfn.authState();
      if (a['loggedIn'] == true) {
        await widget.state.setLoggedIn(true, name: (a['name'] ?? '').toString());
        return;
      }
      setState(() => _status = 'Pedindo o código à NVIDIA…');
      final c = await Gfn.loginStart().timeout(const Duration(seconds: 30));
      if (!mounted) return;
      setState(() {
        _code = c['userCode'].toString();
        _link = c['verificationUriComplete'].toString();
      });
      _schedule((c['interval'] as num?)?.toInt() ?? 5);
    } catch (e) {
      if (mounted) setState(() => _error = _friendly(e));
    }
  }

  void _schedule(int sec) {
    _timer?.cancel();
    _timer = Timer(Duration(seconds: sec), _poll);
  }

  Future<void> _poll() async {
    if (_stopped || !mounted) return;
    try {
      final r = await Gfn.loginPoll();
      final st = (r['status'] ?? '').toString();
      final iv = (r['interval'] as num?)?.toInt() ?? 5;
      if (st == 'authorized') {
        final a = await Gfn.authState();
        await widget.state.setLoggedIn(true, name: (a['name'] ?? '').toString());
      } else if (st == 'pending' || st == 'slow_down') {
        _schedule(iv);
      } else {
        if (mounted) {
          setState(() => _error = st == 'denied'
              ? 'O login foi recusado na página da NVIDIA.'
              : 'O código expirou. Toque em “Tentar de novo”.');
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = _friendly(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = accentOf(context);
    return Scaffold(
      body: Stack(children: [
        const Positioned.fill(child: GlassBackground()),
        SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 14),
              child: Row(children: [
                const RyzenLogo(size: 40),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
                    Text('Entre na sua conta',
                        style: TextStyle(color: kInk, fontSize: 22, fontWeight: FontWeight.w900)),
                    SizedBox(height: 2),
                    Text('Conta NVIDIA do GeForce NOW. Você só faz isso uma vez.',
                        style: TextStyle(color: kInkSoft, fontSize: 13)),
                  ]),
                ),
              ]),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Panel(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: _error != null
                          ? Column(mainAxisSize: MainAxisSize.min, children: [
                              const Icon(Icons.error_outline, color: kGold, size: 40),
                              const SizedBox(height: 12),
                              Text(_error!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: kInk, fontSize: 14)),
                              const SizedBox(height: 16),
                              NeonButton(label: 'Tentar de novo', icon: Icons.refresh, primary: true, onTap: _start),
                            ])
                          : _code != null
                              ? Column(mainAxisSize: MainAxisSize.min, children: [
                                  const Text('1. Abra a página da NVIDIA e entre na sua conta',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: kInk, fontSize: 15)),
                                  const SizedBox(height: 12),
                                  NeonButton(
                                      label: 'Abrir página de login',
                                      icon: Icons.open_in_new,
                                      primary: true,
                                      onTap: () => Gfn.openUrl(_link!)),
                                  const SizedBox(height: 22),
                                  const Text('2. Confirme que o código é este',
                                      style: TextStyle(color: kInk, fontSize: 15)),
                                  const SizedBox(height: 10),
                                  GestureDetector(
                                    onTap: () {
                                      Clipboard.setData(ClipboardData(text: _code!));
                                      ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text('Código copiado')));
                                    },
                                    child: Text(_code!,
                                        style: TextStyle(
                                            color: a,
                                            fontSize: 34,
                                            letterSpacing: 4,
                                            fontWeight: FontWeight.w900)),
                                  ),
                                  const SizedBox(height: 18),
                                  Row(mainAxisSize: MainAxisSize.min, children: [
                                    SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: a)),
                                    const SizedBox(width: 10),
                                    const Text('Esperando você entrar…',
                                        style: TextStyle(color: kInkSoft, fontSize: 13)),
                                  ]),
                                ])
                              : Column(mainAxisSize: MainAxisSize.min, children: [
                                  CircularProgressIndicator(color: a),
                                  const SizedBox(height: 16),
                                  Text(_status, style: const TextStyle(color: kInk, fontSize: 14)),
                                ]),
                    ),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}
