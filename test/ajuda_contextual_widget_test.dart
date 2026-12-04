import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/presentation/widgets/ajuda_contextual_widget.dart';

void main() {
  setUp(() {
    DicasVistasStore.resetarParaTeste();
  });

  testWidgets(
    'MiniBannerDicaWidget aparece na 1ª visita e desaparece ao tocar em Entendi',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MiniBannerDicaWidget(chave: ChaveDicaTela.ficha),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('mini_banner_dica_ficha')), findsOneWidget);
      expect(find.text('Entendi'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_entendi_ficha')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('mini_banner_dica_ficha')), findsNothing);
      expect(await DicasVistasStore.jaFoiVista(ChaveDicaTela.ficha), isTrue);
    },
  );

  testWidgets(
    'MiniBannerDicaWidget não reaparece se a dica já foi vista antes',
    (tester) async {
      DicasVistasStore.resetarParaTeste(inicial: {ChaveDicaTela.mestre.key});

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MiniBannerDicaWidget(chave: ChaveDicaTela.mestre),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('mini_banner_dica_mestre')), findsNothing);
    },
  );

  testWidgets(
    'BotaoAjudaTela possui Tooltip e abre o guia rápido da tela',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(
              actions: const [BotaoAjudaTela(chave: ChaveDicaTela.arena)],
            ),
            body: const SizedBox.shrink(),
          ),
        ),
      );

      final iconBtn = tester.widget<IconButton>(
        find.byKey(const Key('botao_ajuda_arena')),
      );
      expect(iconBtn.tooltip, 'Guia rápido desta tela');

      await tester.tap(find.byKey(const Key('botao_ajuda_arena')));
      await tester.pumpAndSettle();

      expect(find.text('Guia Rápido — Arena Tática'), findsOneWidget);
      expect(find.text('Turno e Iniciativa'), findsOneWidget);
      expect(find.text('Log de Combate'), findsOneWidget);
    },
  );
}
