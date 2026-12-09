import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import '../engine/engine.dart';
import '../engine/engine_titles.dart';
import '../state.dart';
import '../widgets/common.dart';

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

  // PC e Celular têm pastas de dados separadas (login, cookies, preferências do site). A pasta do
  // WebView só pode ser escolhida na abertura do app, então trocar de modo fecha o app.
  static const _modeNames = ['PC', 'Celular', 'Controle'];

  Future<void> _switchMode(BuildContext context, int mode) async {
    if (state.gameMode == mode) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xff1d1511),
        title: const Text('Trocar de modo?'),
        content: Text(
            'O modo ${_modeNames[mode]} usa dados separados dos outros (login, jogo e preferências do site), '
            'para nada se misturar. Para trocar, o app vai fechar. Abra de novo em seguida.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Trocar e fechar')),
        ],
      ),
    );
    if (ok != true) return;
    await state.setGameMode(mode);
    await Future.delayed(const Duration(milliseconds: 300));
    exit(0);
  }

  Widget _sw(BuildContext c, bool v, ValueChanged<bool> f) {
    final a = accentOf(c);
    return Switch(
      value: v,
      onChanged: f,
      thumbColor: WidgetStateProperty.resolveWith(
          (st) => st.contains(WidgetState.selected) ? a : kInkSoft),
      trackColor: WidgetStateProperty.resolveWith((st) =>
          st.contains(WidgetState.selected) ? a.withAlpha(110) : const Color(0x44b9a37a)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = accentOf(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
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
            sub: 'Lado da horizontal ao abrir jogos e apps',
          ),
          Divider(color: kInkSoft.withAlpha(50)),
          _row(
            'Site no modo',
            Row(children: [
              for (var i = 0; i < _modeNames.length; i++)
                _choice(context, _modeNames[i], state.gameMode == i, () => _switchMode(context, i)),
            ]),
            sub: 'PC: motor nativo, teclado e mouse direto no jogo. Celular: só toque. Controle: controle Bluetooth/USB, como no xCloud oficial. '
                'Cada modo tem login e dados separados; trocar fecha o app',
          ),
          Divider(color: kInkSoft.withAlpha(50)),
          if (!state.padMode) ...[
          _row(
            'Mouse no modo PC',
            _sw(context, state.pcMouse, state.setPcMouse),
            sub: 'Faz o jogo usar o mouse dele. Desliga o toque do site no modo PC (use o modo Celular para tocar). Vale ao abrir o jogo.',
          ),
          Divider(color: kInkSoft.withAlpha(50)),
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
            sub: 'Modo PC. Vale na hora, até com o jogo aberto',
          ),
          Divider(color: kInkSoft.withAlpha(50)),
          _row(
            'Captura nativa do mouse',
            _sw(context, state.nativeMouse, state.setNativeMouse),
            sub: 'O mouse não trava mais na borda da tela. Se o mouse parar de responder no jogo, desligue.',
          ),
          Divider(color: kInkSoft.withAlpha(50)),
          ],
          _row(
            'Qualidade FSR',
            _sw(context, state.fsr, state.setFsr),
            sub: 'AMD FSR 1.0: amplia e deixa a imagem do stream mais nítida',
          ),
          Divider(color: kInkSoft.withAlpha(50)),
          _row(
            'Nitidez',
            Row(children: [
              _choice(context, 'Desl.', state.sharp == 0, () => state.setSharp(0)),
              _choice(context, 'Leve', state.sharp == 1, () => state.setSharp(1)),
              _choice(context, 'Média', state.sharp == 2, () => state.setSharp(2)),
              _choice(context, 'Forte', state.sharp == 3, () => state.setSharp(3)),
            ]),
            sub: 'Se a imagem ficar pesada ou travar, use Leve ou desligue',
          ),
          Divider(color: kInkSoft.withAlpha(50)),
          _row(
            'Esticar tela',
            _sw(context, state.stretch, state.setStretch),
            sub: 'O vídeo preenche a tela toda, sem barras pretas',
          ),
          Divider(color: kInkSoft.withAlpha(50)),
          _row(
            'Contas e login',
            _choice(context, 'Sair de tudo', false, () async {
              // modo PC: apaga também o login salvo no motor
              if (state.gameMode == 0) {
                try {
                  await Engine.logout();
                } catch (_) {}
                EngineTitles.clear();
              }
              await CookieManager.instance().deleteAllCookies();
              // o site do Xbox também guarda a sessão no armazenamento local
              await WebStorageManager.instance().deleteAllData();
              await state.setLoggedIn(false); // volta para a tela de login
            }),
            sub: 'Apaga o login do modo atual (PC e Celular têm logins separados)',
          ),
        ]),
      ),
    );
  }
}
