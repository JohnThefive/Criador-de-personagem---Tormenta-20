import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/combate/monstro.dart';
import 'package:t20_creator/domain/entities/mestre/modelos_mestre.dart';
import 'package:t20_creator/domain/services/data_services/call_ameacas.dart';
import 'package:t20_creator/domain/services/mestre_services/bestiario_filtro_service.dart';
import 'package:t20_creator/domain/services/mestre_services/historico_editor_mapa.dart';
import 'package:t20_creator/presentation/controllers/mestre_controller/mestre_cubit.dart';
import 'package:t20_creator/presentation/screens/mestre/widgets/tela_bestiario_mestre.dart';
import 'package:t20_creator/presentation/screens/mestre/widgets/tela_editor_mapa.dart';

SnapshotEditorMapa _snap({
  int largura = 16,
  Map<Posicao2D, TipoTerreno> terrenos = const {},
}) {
  return SnapshotEditorMapa(
    largura: largura,
    altura: 12,
    opacidadeGrid: 0.4,
    presetFundo: PresetFundoMapa.masmorraPedra,
    imagemCaminhoLocal: null,
    ajusteOffsetX: 0,
    ajusteOffsetY: 0,
    ajusteEscala: 1,
    ajusteRotacaoGraus: 0,
    corFundoHex: '#1E1E24',
    comecarComTudoOculto: false,
    terrenos: terrenos,
    perigosCelulas: const {},
    coresCelulas: const {},
  );
}

void main() {
  group('HistoricoEditorMapa (Undo/Redo)', () {
    test('empilha undo, desfaz/refaz, limpa redo em nova ação e respeita limite', () {
      final hist = HistoricoEditorMapa(limiteMaximo: 3);
      expect(hist.podeDesfazer, isFalse);
      expect(hist.podeRefazer, isFalse);

      hist.registrar(_snap(largura: 10));
      hist.registrar(_snap(largura: 11));
      hist.registrar(_snap(largura: 12));
      hist.registrar(_snap(largura: 13)); // descarta largura 10

      expect(hist.tamanhoUndo, 3);
      expect(hist.podeDesfazer, isTrue);

      final u1 = hist.desfazer(_snap(largura: 14));
      expect(u1?.largura, 13);
      expect(hist.podeRefazer, isTrue);

      final r1 = hist.refazer(_snap(largura: 13));
      expect(r1?.largura, 14);
      expect(hist.podeRefazer, isFalse);

      // Desfaz uma vez e executa nova ação: redo deve ser limpo.
      hist.desfazer(_snap(largura: 14));
      expect(hist.podeRefazer, isTrue);
      hist.registrar(_snap(largura: 13));
      expect(hist.podeRefazer, isFalse);
    });
  });

  group('BestiarioFiltroService (ordenação e filtro por ND T20)', () {
    final amostra = const [
      AmeacaResumo(id: 'a', nome: 'Zumbi', nd: '1/2', regiao: 'geral'),
      AmeacaResumo(id: 'b', nome: 'Goblin', nd: '1/4', regiao: 'geral'),
      AmeacaResumo(id: 'c', nome: 'Dragão Rei', nd: 'S+', regiao: 'geral'),
      AmeacaResumo(id: 'd', nome: 'Lorde da Tormenta', nd: 'S', regiao: 'geral'),
      AmeacaResumo(id: 'e', nome: 'Dragão Ancião', nd: '20', regiao: 'geral'),
      AmeacaResumo(id: 'f', nome: 'Ogro', nd: '5', regiao: 'geral'),
    ];

    test('ordena corretamente por nome (A-Z / Z-A) e ND (crescente / decrescente)', () {
      final az = BestiarioFiltroService.aplicar(
        itens: amostra,
        ordenacao: OrdenacaoBestiario.nomeAZ,
      );
      expect(az.first.nome, 'Dragão Ancião');
      expect(az.last.nome, 'Zumbi');

      final za = BestiarioFiltroService.aplicar(
        itens: amostra,
        ordenacao: OrdenacaoBestiario.nomeZA,
      );
      expect(za.first.nome, 'Zumbi');

      final ndAsc = BestiarioFiltroService.aplicar(
        itens: amostra,
        ordenacao: OrdenacaoBestiario.ndCrescente,
      );
      expect(
        ndAsc.map((r) => r.nd).toList(),
        ['1/4', '1/2', '5', '20', 'S', 'S+'],
      );

      final ndDesc = BestiarioFiltroService.aplicar(
        itens: amostra,
        ordenacao: OrdenacaoBestiario.ndDecrescente,
      );
      expect(
        ndDesc.map((r) => r.nd).toList(),
        ['S+', 'S', '20', '5', '1/2', '1/4'],
      );
    });

    test('filtra por ND fixo e por faixa incluindo fracionários e especiais', () {
      final fixo = BestiarioFiltroService.aplicar(
        itens: amostra,
        filtroNd: const FiltroNdBestiario(
          modo: ModoFiltroNd.fixo,
          valorFixo: '1/4',
        ),
      );
      expect(fixo.map((r) => r.nome).toList(), ['Goblin']);

      final faixaFracao = BestiarioFiltroService.aplicar(
        itens: amostra,
        filtroNd: const FiltroNdBestiario(
          modo: ModoFiltroNd.faixa,
          faixaMin: '1/4',
          faixaMax: '5',
        ),
        ordenacao: OrdenacaoBestiario.ndCrescente,
      );
      expect(faixaFracao.map((r) => r.nd).toList(), ['1/4', '1/2', '5']);

      final faixaEspecial = BestiarioFiltroService.aplicar(
        itens: amostra,
        filtroNd: const FiltroNdBestiario(
          modo: ModoFiltroNd.faixa,
          faixaMin: '20',
          faixaMax: 'S+',
        ),
        ordenacao: OrdenacaoBestiario.ndCrescente,
      );
      expect(faixaEspecial.map((r) => r.nd).toList(), ['20', 'S', 'S+']);
    });
  });

  group('Integração UI: TelaEditorMapa e TelaBestiarioMestre', () {
    testWidgets('TelaEditorMapa desfaz/refaz pintura de tile e salva corretamente', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final cubit = MestreCubit();
      addTearDown(cubit.close);

      await tester.pumpWidget(
        MaterialApp(
          home: TelaEditorMapa(cubit: cubit, onSalvo: () {}),
        ),
      );
      await tester.pumpAndSettle();

      IconButton btnUndo() =>
          tester.widget<IconButton>(find.byKey(const Key('btn_editor_undo')));
      IconButton btnRedo() =>
          tester.widget<IconButton>(find.byKey(const Key('btn_editor_redo')));

      expect(btnUndo().onPressed, isNull);
      expect(btnRedo().onPressed, isNull);
      expect(find.text('Tokens'), findsNothing);

      final canvas = find.byKey(const Key('canvas_editor_mapa'));
      final topLeft = tester.getTopLeft(canvas);
      final size = tester.getSize(canvas);
      final cellCenter = topLeft + Offset(size.width / 32, size.height / 24);

      await tester.tapAt(cellCenter);
      await tester.pump();
      expect(btnUndo().onPressed, isNotNull);

      await tester.tap(find.byKey(const Key('btn_editor_undo')));
      await tester.pump();
      expect(btnUndo().onPressed, isNull);
      expect(btnRedo().onPressed, isNotNull);

      await tester.tap(find.byKey(const Key('btn_editor_redo')));
      await tester.pump();
      expect(btnRedo().onPressed, isNull);

      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(
        cubit.state.aventuraAtual!.mapas.last.terrenos[const Posicao2D(0, 0)],
        TipoTerreno.obstaculo,
      );
    });

    testWidgets('TelaBestiarioMestre aplica ordenação e filtro por ND com chip ativo', (tester) async {
      BancoDeAmeacas.carregarParaTestes(
        resumos: const [
          AmeacaResumo(id: 'g1', nome: 'Goblin', nd: '1/4', regiao: 'geral'),
          AmeacaResumo(id: 'o1', nome: 'Ogro', nd: '5', regiao: 'geral'),
          AmeacaResumo(id: 'd1', nome: 'Dragão', nd: 'S+', regiao: 'geral'),
        ],
      );
      addTearDown(BancoDeAmeacas.resetar);

      final cubit = MestreCubit();
      addTearDown(cubit.close);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TelaBestiarioMestre(cubit: cubit, autoCarregar: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('3 ameaças'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_filtro_nd_bestiario')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dropdown_nd_fixo')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ND 5').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn_aplicar_filtro_nd')));
      await tester.pumpAndSettle();

      expect(find.textContaining('1 ameaça'), findsOneWidget);
      expect(find.byKey(const Key('chip_ativo_filtro_nd')), findsOneWidget);
      expect(find.text('Ogro'), findsOneWidget);
      expect(find.text('Goblin'), findsNothing);
    });
  });
}
