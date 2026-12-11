import 'package:flutter/material.dart';
import '../gfn/gfn.dart';
import '../state.dart';
import '../widgets/common.dart';
import 'accounts_screen.dart';

class SettingsTab extends StatefulWidget {
  final AppState state;
  const SettingsTab({super.key, required this.state});
  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  AppState get state => widget.state;
  int _page = 0;

  static const _pages = [
    ('Geral', Icons.settings_rounded, 'Personalize sua experiência no Ryzen Cloud'),
    ('Controle', Icons.sports_esports_rounded, 'Controles na tela, toque e mouse'),
    ('Vídeo', Icons.desktop_windows_outlined, 'Qualidade e aparência da imagem'),
    ('Rede', Icons.wifi_rounded, 'Taxa de dados e servidor'),
    ('Sobre', Icons.info_outline_rounded, 'Informações do app'),
  ];

  Widget _row(String title, Widget trailing, {String? sub, IconData? icon}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          if (icon != null) ...[
            SizedBox(width: 40, child: Icon(icon, color: kInk, size: 26)),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(color: kInk, fontSize: 16, fontWeight: FontWeight.w700)),
              if (sub != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(sub, style: const TextStyle(color: kInkSoft, fontSize: 12)),
                ),
            ]),
          ),
          trailing,
        ]),
      );

  Widget _choice(BuildContext c, String t, bool on, VoidCallback f) {
    final a = accentOf(c);
    return GestureDetector(
      onTap: f,
      child: Container(
        margin: const EdgeInsets.only(left: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: on ? a : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: a, width: 1.2),
        ),
        child: Text(t,
            style: TextStyle(
                color: on ? kOnGold : kInk,
                fontSize: 12.5,
                fontWeight: FontWeight.w800)),
      ),
    );
  }

  Widget _sw(BuildContext c, bool v, ValueChanged<bool> f) {
    final a = accentOf(c);
    return Switch(
      value: v,
      onChanged: f,
      thumbColor: WidgetStateProperty.resolveWith(
          (st) => st.contains(WidgetState.selected) ? a : kInkSoft),
      trackColor: WidgetStateProperty.resolveWith((st) =>
          st.contains(WidgetState.selected) ? a.withAlpha(110) : const Color(0x449fa4b1)),
    );
  }

  /// Lista as zonas com ping e fila e deixa escolher uma (ou voltar ao automático).
  Future<void> _pickRegion(BuildContext context) async {
    final a = accentOf(context);
    await showDialog<void>(
      context: context,
      builder: (dc) => Dialog(
        backgroundColor: kPanel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460, maxHeight: 520),
          child: FutureBuilder<Map<String, dynamic>>(
            future: Gfn.regions(),
            builder: (fc, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.all(28),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 14),
                    Text('Medindo ping e fila…', style: TextStyle(color: kInkSoft)),
                  ]),
                );
              }
              if (snap.hasError) {
                return Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Não consegui listar as regiões.\n${snap.error}',
                      style: const TextStyle(color: kInk)),
                );
              }
              final zones = (snap.data?['zones'] as List? ?? []).cast<Map>();
              final best = (snap.data?['best'] ?? '').toString();
              return ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 10),
                children: [
                  ListTile(
                    title: const Text('Automático', style: TextStyle(color: kInk, fontWeight: FontWeight.w800)),
                    subtitle: Text(best.isEmpty ? 'Menor ping e menor fila' : 'Agora: $best (menor ping e menor fila)',
                        style: const TextStyle(color: kInkSoft, fontSize: 12)),
                    trailing: state.region == 'auto' ? Icon(Icons.check_rounded, color: a) : null,
                    onTap: () {
                      state.setRegion('auto');
                      Navigator.pop(dc);
                    },
                  ),
                  for (final z in zones)
                    ListTile(
                      title: Text('${z['id']}', style: const TextStyle(color: kInk, fontWeight: FontWeight.w700)),
                      subtitle: Text(
                        '${(z['ping'] as num) >= 0 ? '${z['ping']} ms' : 'sem resposta'}'
                        '${(z['queue'] as num) > 0 ? ' · fila ${z['queue']}' : ''}',
                        style: const TextStyle(color: kInkSoft, fontSize: 12),
                      ),
                      trailing: state.region == z['id'] ? Icon(Icons.check_rounded, color: a) : null,
                      onTap: () {
                        state.setRegion('${z['id']}');
                        Navigator.pop(dc);
                      },
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _sideItem(int i) {
    final on = _page == i;
    final a = accentOf(context);
    return GestureDetector(
      onTap: () => setState(() => _page = i),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: on ? a.withAlpha(60) : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: on ? a.withAlpha(150) : Colors.transparent),
        ),
        child: Row(children: [
          Icon(_pages[i].$2, color: on ? kInk : kInkSoft, size: 24),
          const SizedBox(width: 14),
          Expanded(
            child: Text(_pages[i].$1,
                style: TextStyle(color: on ? kInk : kInkSoft, fontSize: 16, fontWeight: FontWeight.w700)),
          ),
        ]),
      ),
    );
  }

  List<Widget> _content(BuildContext context) {
    final a = accentOf(context);
    switch (_page) {
      case 1:
        return [
          _row('Controle na tela', _sw(context, state.vpad, state.setVpad),
              icon: Icons.sports_esports_rounded,
              sub: 'Ative os botões virtuais na tela para jogar sem um controle físico.'),
          _row('Toque como mouse', _sw(context, state.touchMouse, state.setTouchMouse),
              icon: Icons.near_me_rounded,
              sub: 'Arraste para mover, toque para clicar, segure para o botão direito.'),
          _row(
            'Sensibilidade do mouse',
            SizedBox(
              width: 220,
              child: Row(children: [
                Expanded(
                  child: Slider(
                    value: state.mouseSens,
                    min: 1.0,
                    max: 30.0,
                    divisions: 29,
                    activeColor: a,
                    onChanged: state.setMouseSens,
                  ),
                ),
                Text('${state.mouseSens.toStringAsFixed(0)}x',
                    style: const TextStyle(color: kInk, fontWeight: FontWeight.w800)),
              ]),
            ),
            icon: Icons.my_location_rounded,
            sub: 'Mouse físico. Vale na próxima vez que abrir um jogo.',
          ),
        ];
      case 2:
        return [
          _row('Resolução', Row(children: [
            for (var i = 0; i < kResolutions.length; i++)
              _choice(context, kResolutions[i], state.resolution == i, () => state.setResolution(i)),
          ]), icon: Icons.aspect_ratio_rounded, sub: 'Vale na próxima vez que abrir um jogo.'),
          _row('Quadros por segundo', Row(children: [
            for (final f in kFpsOptions) _choice(context, '$f', state.fps == f, () => state.setFps(f)),
          ]), icon: Icons.grid_view_rounded, sub: 'Defina o limite de FPS do streaming.'),
          _row('Codec de vídeo', Row(children: [
            for (final c in kCodecs) _choice(context, c, state.codec == c, () => state.setCodec(c)),
          ]), icon: Icons.code_rounded, sub: 'H264 funciona em todos os aparelhos. H265 e AV1 só com decodificação por hardware.'),
          _row('Nitidez', Row(children: [
            _choice(context, 'Desl.', state.sharp == 0, () => state.setSharp(0)),
            _choice(context, 'Leve', state.sharp == 1, () => state.setSharp(1)),
            _choice(context, 'Média', state.sharp == 2, () => state.setSharp(2)),
            _choice(context, 'Forte', state.sharp == 3, () => state.setSharp(3)),
          ]), icon: Icons.auto_fix_high_rounded, sub: 'Afiamento adaptativo (CAS). Se pesar ou travar, use Leve ou desligue.'),
          _row('Esticar tela', _sw(context, state.fill, state.setFill),
              icon: Icons.fit_screen_rounded,
              sub: 'Ligado: preenche a tela toda, sem barras pretas (deforma um pouco).'),
        ];
      case 3:
        return [
          _row('Taxa de dados', Row(children: [
            for (final b in kBitrates) _choice(context, '$b', state.bitrate == b, () => state.setBitrate(b)),
          ]), icon: Icons.bar_chart_rounded, sub: 'Mbps máximos. Use menos se a rede oscilar.'),
          _row('Região do servidor', Row(children: [
            _choice(context, 'Auto', state.region == 'auto', () => state.setRegion('auto')),
            _choice(context, state.region == 'auto' ? 'Escolher' : state.region, state.region != 'auto',
                () => _pickRegion(context)),
          ]), icon: Icons.public_rounded, sub: 'Auto testa o ping e a fila de cada zona e usa a melhor.'),
        ];
      case 4:
        return [
          _row('Ryzen Cloud', const SizedBox.shrink(), icon: Icons.cloud_outlined, sub: 'Versão 1.0.0'),
          _row('GeForce NOW', const SizedBox.shrink(), icon: Icons.info_outline_rounded,
              sub: 'Serviço da NVIDIA. Este app não é afiliado nem aprovado pela NVIDIA.'),
        ];
      default:
        return [
          _row('Giro do jogo', Row(children: [
            _choice(context, 'Auto', state.landscapeMode == 0, () => state.setLandscapeMode(0)),
            _choice(context, 'Esq.', state.landscapeMode == 1, () => state.setLandscapeMode(1)),
            _choice(context, 'Dir.', state.landscapeMode == 2, () => state.setLandscapeMode(2)),
          ]), icon: Icons.screen_rotation_rounded, sub: 'Lado da horizontal ao abrir jogos.'),
          _row('Contas de jogos', _choice(context, 'Abrir', false, () {
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AccountsScreen()));
          }), icon: Icons.sports_esports_outlined, sub: 'Conecte Steam e Epic Games para jogos que exigem login.'),
          _row(
            state.userName.isEmpty ? 'Conta NVIDIA' : 'Conta NVIDIA - ${state.userName}',
            _choice(context, 'Sair', false, () async {
              try {
                await Gfn.logout();
              } catch (_) {}
              await state.setLoggedIn(false);
            }),
            icon: Icons.account_circle_outlined,
            sub: 'Apaga o login salvo neste aparelho.',
          ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final div = Divider(height: 1, color: kInkSoft.withAlpha(50));
    final mq = MediaQuery.of(context);
    final items = _content(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(mq.padding.left + 20, 4, mq.padding.right + 20, 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 210,
          child: Panel(
            radius: 24,
            padding: const EdgeInsets.all(10),
            child: SingleChildScrollView(
              child: Column(children: [for (var i = 0; i < _pages.length; i++) _sideItem(i)]),
            ),
          ),
        ),
        const SizedBox(width: 22),
        Expanded(
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_pages[_page].$1,
                  style: const TextStyle(color: kInk, fontSize: 30, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(_pages[_page].$3, style: const TextStyle(color: kInkSoft, fontSize: 15)),
              const SizedBox(height: 14),
              Panel(
                radius: 24,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
                child: Column(children: [
                  for (var i = 0; i < items.length; i++) ...[if (i > 0) div, items[i]],
                ]),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
