import 'package:flutter/material.dart';
import '../gfn/gfn.dart';
import '../state.dart';
import '../widgets/common.dart';
import 'accounts_screen.dart';

class SettingsTab extends StatelessWidget {
  final AppState state;
  const SettingsTab({super.key, required this.state});

  Widget _row(String title, Widget trailing, {String? sub}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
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

  @override
  Widget build(BuildContext context) {
    final a = accentOf(context);
    final div = Divider(color: kInkSoft.withAlpha(50));
    final mq = MediaQuery.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(mq.padding.left + 24, 4, mq.padding.right + 24, 18),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Panel(
        radius: 28,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        child: Column(children: [
          _row(
            'Giro do jogo',
            Row(children: [
              _choice(context, 'Auto', state.landscapeMode == 0, () => state.setLandscapeMode(0)),
              _choice(context, 'Esq.', state.landscapeMode == 1, () => state.setLandscapeMode(1)),
              _choice(context, 'Dir.', state.landscapeMode == 2, () => state.setLandscapeMode(2)),
            ]),
            sub: 'Lado da horizontal ao abrir jogos',
          ),
          div,
          _row(
            'Resolução',
            Row(children: [
              for (var i = 0; i < kResolutions.length; i++)
                _choice(context, kResolutions[i], state.resolution == i, () => state.setResolution(i)),
            ]),
            sub: 'Vale na próxima vez que abrir um jogo',
          ),
          div,
          _row(
            'Quadros por segundo',
            Row(children: [
              for (final f in kFpsOptions) _choice(context, '$f', state.fps == f, () => state.setFps(f)),
            ]),
          ),
          div,
          _row(
            'Taxa de dados',
            Row(children: [
              for (final b in kBitrates) _choice(context, '$b', state.bitrate == b, () => state.setBitrate(b)),
            ]),
            sub: 'Mbps máximos. Use menos se a rede oscilar',
          ),
          div,
          _row(
            'Codec de vídeo',
            Row(children: [
              for (final c in kCodecs) _choice(context, c, state.codec == c, () => state.setCodec(c)),
            ]),
            sub: 'H264 funciona em todos os aparelhos. H265 e AV1 só se o seu celular decodificar por hardware',
          ),
          div,
          _row(
            'Nitidez',
            Row(children: [
              _choice(context, 'Desl.', state.sharp == 0, () => state.setSharp(0)),
              _choice(context, 'Leve', state.sharp == 1, () => state.setSharp(1)),
              _choice(context, 'Média', state.sharp == 2, () => state.setSharp(2)),
              _choice(context, 'Forte', state.sharp == 3, () => state.setSharp(3)),
            ]),
            sub: 'Afiamento adaptativo (CAS) da imagem. Se pesar ou travar, use Leve ou desligue',
          ),
          div,
          _row(
            'Esticar tela',
            _sw(context, state.fill, state.setFill),
            sub: 'Ligado: estica a imagem para preencher a tela toda, sem barras pretas e sem cortar nada (deforma um pouco). Desligado: mostra a imagem na proporção certa, com barras pretas finas',
          ),
          div,
          _row(
            'Controle na tela',
            _sw(context, state.vpad, state.setVpad),
            sub: 'Analógicos, ABXY e gatilhos virtuais. Também dá para ligar e desligar no menu do jogo',
          ),
          div,
          _row(
            'Toque como mouse',
            _sw(context, state.touchMouse, state.setTouchMouse),
            sub: 'Arraste para mover, toque para clicar, segure para o botão direito',
          ),
          div,
          _row(
            'Sensibilidade do mouse',
            SizedBox(
              width: 190,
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
            sub: 'Mouse físico. Vale na próxima vez que abrir um jogo',
          ),
          div,
          _row(
            'Contas de jogos',
            _choice(context, 'Abrir', false, () {
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AccountsScreen()));
            }),
            sub: 'Conecte Steam e Epic Games para não precisar entrar dentro do jogo',
          ),
          div,
          _row(
            state.userName.isEmpty ? 'Conta NVIDIA' : 'Conta NVIDIA · ${state.userName}',
            _choice(context, 'Sair', false, () async {
              try {
                await Gfn.logout();
              } catch (_) {}
              await state.setLoggedIn(false); // volta para a tela de login
            }),
            sub: 'Apaga o login salvo neste aparelho',
          ),
        ]),
      ),
        ),
      ),
    );
  }
}
