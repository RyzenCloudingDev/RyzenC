import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../gfn/gfn.dart';
import '../widgets/common.dart';

/// Conecta contas de lojas (Steam, Epic Games) ao GeForce NOW, para não precisar entrar nelas
/// dentro de cada jogo. A loja abre no navegador e volta sozinha para o app.
class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key});
  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> with WidgetsBindingObserver {
  List<Map<String, dynamic>> _accounts = [];
  bool _loading = true;
  String? _error;
  String? _note;
  String? _busy; // loja em andamento
  Timer? _timer;
  int _ticks = 0;
  bool _polling = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Gfn.init();
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // voltou do navegador: confere na hora
    if (state == AppLifecycleState.resumed && _busy != null && _timer != null) _poll();
  }

  String _msg(Object e) {
    final m = e is PlatformException ? (e.message ?? e.code) : e.toString();
    return m.length > 220 ? '${m.substring(0, 220)}…' : m;
  }

  Future<void> _load() async {
    try {
      final r = await Gfn.accountsList();
      final l = (r['accounts'] as List?) ?? const [];
      if (!mounted) return;
      setState(() {
        _accounts = [for (final e in l) Map<String, dynamic>.from(e as Map)];
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = _msg(e);
          _loading = false;
        });
      }
    }
  }

  Future<void> _link(String p) async {
    _timer?.cancel();
    setState(() {
      _busy = p;
      _note = 'Abrindo a página de login…';
      _error = null;
    });
    try {
      final r = await Gfn.accountLinkStart(p);
      final url = (r['loginUrl'] ?? '').toString();
      if (url.isEmpty || !await Gfn.openUrl(url)) throw 'Não foi possível abrir o navegador.';
      if (!mounted) return;
      setState(() => _note = 'Entre na conta no navegador e depois volte para o app.');
      _ticks = 0;
      _timer = Timer.periodic(const Duration(seconds: 2), (_) => _poll());
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = null;
          _note = null;
          _error = _msg(e);
        });
      }
    }
  }

  Future<void> _poll() async {
    if (_polling || !mounted) return;
    _polling = true;
    try {
      if (++_ticks > 160) {
        _timer?.cancel();
        _timer = null;
        if (mounted) {
          setState(() {
            _busy = null;
            _note = null;
            _error = 'Tempo esgotado. Tente conectar de novo.';
          });
        }
        return;
      }
      final r = await Gfn.accountLinkPoll();
      final st = (r['status'] ?? '').toString();
      if (st == 'complete') {
        _timer?.cancel();
        _timer = null;
        await _load();
        if (mounted) {
          setState(() {
            _busy = null;
            _note = 'Conta conectada.';
          });
        }
      } else if (st == 'error' || st == 'none') {
        _timer?.cancel();
        _timer = null;
        if (mounted) {
          setState(() {
            _busy = null;
            _note = null;
            _error = (r['message'] ?? 'A conexão não foi concluída.').toString();
          });
        }
      }
    } catch (_) {
      // rede oscilando: tenta de novo no próximo ciclo
    } finally {
      _polling = false;
    }
  }

  Future<void> _sync(String p) async {
    setState(() {
      _busy = p;
      _note = 'Pedindo a sincronização…';
      _error = null;
    });
    try {
      await Gfn.accountSync(p);
      await Future.delayed(const Duration(seconds: 2));
      await _load();
      if (mounted) {
        setState(() {
          _busy = null;
          _note = 'Sincronização pedida. A biblioteca pode levar alguns instantes para atualizar.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = null;
          _note = null;
          _error = _msg(e);
        });
      }
    }
  }

  Future<void> _unlink(String p) async {
    setState(() {
      _busy = p;
      _note = 'Desconectando…';
      _error = null;
    });
    try {
      await Gfn.accountUnlink(p);
      await _load();
      if (mounted) {
        setState(() {
          _busy = null;
          _note = 'Conta desconectada.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = null;
          _note = null;
          _error = _msg(e);
        });
      }
    }
  }

  Widget _card(Map<String, dynamic> acc) {
    final p = (acc['provider'] ?? '').toString();
    final label = (acc['label'] ?? p).toString();
    final connected = acc['connected'] == true;
    final expired = acc['expired'] == true;
    final name = (acc['displayName'] ?? '').toString();
    final games = (acc['syncedGames'] as num?)?.toInt() ?? 0;
    final idle = _busy == null;
    final status = !connected
        ? 'Não conectada'
        : expired
            ? 'Expirada. Conecte de novo.'
            : 'Conectada${name.isNotEmpty ? ' · $name' : ''}${games > 0 ? ' · $games jogos sincronizados' : ''}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Panel(
        radius: 24,
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: kInk, fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(status, style: const TextStyle(color: kInkSoft, fontSize: 13)),
          if (p == 'STEAM')
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'A NVIDIA pode não permitir conectar a Steam por aqui. Se ela já estiver conectada pelo site do GeForce NOW, use Sincronizar.',
                style: TextStyle(color: kInkSoft, fontSize: 12),
              ),
            ),
          const SizedBox(height: 12),
          Wrap(spacing: 10, runSpacing: 10, children: [
            NeonButton(
              label: connected && !expired ? 'Reconectar' : 'Conectar',
              icon: Icons.link,
              primary: !connected || expired,
              onTap: idle ? () => _link(p) : () {},
            ),
            if (p == 'STEAM' && connected)
              NeonButton(label: 'Sincronizar', icon: Icons.sync, onTap: idle ? () => _sync(p) : () {}),
            if (connected)
              NeonButton(label: 'Desconectar', icon: Icons.link_off, onTap: idle ? () => _unlink(p) : () {}),
          ]),
        ]),
      ),
    );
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
              padding: const EdgeInsets.fromLTRB(8, 8, 22, 4),
              child: Row(children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back, color: kInk),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: 4),
                const Expanded(
                  child: Text('Contas de jogos',
                      style: TextStyle(color: kInk, fontSize: 22, fontWeight: FontWeight.w900)),
                ),
              ]),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12, left: 4),
                    child: Text(
                      'Conecte suas lojas ao GeForce NOW para que os jogos já abram com a sua conta, sem pedir login dentro do jogo.',
                      style: TextStyle(color: kInkSoft, fontSize: 13),
                    ),
                  ),
                  if (_loading)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator(color: a)),
                    )
                  else
                    for (final acc in _accounts) _card(acc),
                  if (_note != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, left: 4),
                      child: Row(children: [
                        if (_busy != null)
                          Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2, color: a)),
                          ),
                        Expanded(child: Text(_note!, style: TextStyle(color: a, fontSize: 13))),
                      ]),
                    ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8, left: 4),
                      child: Text(_error!, style: const TextStyle(color: kGold, fontSize: 13)),
                    ),
                  if (!_loading && _accounts.isEmpty && _error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: NeonButton(
                          label: 'Tentar de novo',
                          icon: Icons.refresh,
                          primary: true,
                          onTap: () {
                            setState(() {
                              _loading = true;
                              _error = null;
                            });
                            _load();
                          }),
                    ),
                ]),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}
