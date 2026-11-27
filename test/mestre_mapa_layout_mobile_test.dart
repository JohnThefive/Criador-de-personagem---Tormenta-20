import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/entidade_sessao_lan/sessao_lan_modelos.dart';
import 'package:t20_creator/domain/entities/mestre/modelos_mestre.dart';
import 'package:t20_creator/presentation/controllers/mestre_controller/mestre_cubit.dart';
import 'package:t20_creator/presentation/screens/mestre/mestre_painel_screen.dart';
import 'package:t20_creator/presentation/screens/mestre/widgets/mestre_battlemap_widget.dart';
import 'package:t20_creator/presentation/screens/mestre/widgets/tela_biblioteca_mapas.dart';
import 'package:t20_creator/presentation/screens/mestre/widgets/tela_editor_mapa.dart';
import 'package:t20_creator/presentation/screens/mestre/widgets/tela_mesa_jogo.dart';

void main() {
  group('Layout mobile do Mapa do Mestre (TelaMesaJogo)', () {
    testWidgets(
      'topo não sobrepõe barra superior com banner de modo nem gera overflow em 360x780',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final cubit = MestreCubit();
        addTearDown(cubit.close);

        await tester.pumpWidget(
          MaterialApp(
            home: TelaMesaJogo(cubit: cubit, onVoltarBiblioteca: () {}),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);

        final barraSuperiorFinder = find.byKey(
          const Key('barra_superior_mesa_jogo'),
        );
        final bannerModoFinder = find.byKey(const Key('banner_modo_mesa_jogo'));

        expect(barraSuperiorFinder, findsOneWidget);
        expect(bannerModoFinder, findsOneWidget);

        final rectTopo = tester.getRect(barraSuperiorFinder);
        final rectBanner = tester.getRect(bannerModoFinder);

        expect(rectTopo.left, greaterThanOrEqualTo(0));
        expect(rectTopo.right, lessThanOrEqualTo(360));
        expect(rectBanner.left, greaterThanOrEqualTo(0));
        expect(rectBanner.right, lessThanOrEqualTo(360));
        expect(rectBanner.top, greaterThanOrEqualTo(rectTopo.bottom));
      },
    );

    testWidgets(
      'controles de zoom e painel de utilidades ficam independentes, sem overflow e com mini pop-ups explicativos',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final cubit = MestreCubit();
        addTearDown(cubit.close);

        await tester.pumpWidget(
          MaterialApp(
            home: TelaMesaJogo(cubit: cubit, onVoltarBiblioteca: () {}),
          ),
        );
        await tester.pumpAndSettle();

        final zoomFinder = find.byKey(const Key('controles_zoom_mapa'));
        final btnFerramentasFinder = find.byKey(
          const Key('btn_utilidades_mestre_mobile'),
        );

        expect(zoomFinder, findsOneWidget);
        expect(btnFerramentasFinder, findsOneWidget);

        final rectZoom = tester.getRect(zoomFinder);
        final rectBtnFerramentas = tester.getRect(btnFerramentasFinder);

        // Zoom e botão de utilidades não se sobrepõem e cabem na tela
        expect(rectZoom.overlaps(rectBtnFerramentas), isFalse);
        expect(rectZoom.left, greaterThanOrEqualTo(0));
        expect(rectBtnFerramentas.right, lessThanOrEqualTo(360));

        // Abre o painel de utilidades do mestre
        await tester.tap(btnFerramentasFinder);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final painelFinder = find.byKey(
          const Key('painel_utilidades_mestre_mobile'),
        );
        expect(painelFinder, findsOneWidget);

        final rectPainel = tester.getRect(painelFinder);
        expect(rectPainel.left, greaterThanOrEqualTo(0));
        expect(rectPainel.right, lessThanOrEqualTo(360));
        expect(rectPainel.overlaps(rectZoom), isFalse);
        expect(rectPainel.overlaps(rectBtnFerramentas), isFalse);

        // Todos os 8 botões exibem rótulo curto legível
        for (final ferramenta in FerramentaMesa.values) {
          expect(find.text(ferramenta.rotuloCurto), findsOneWidget);
        }

        // Abre mini pop-up geral ("O que faz?")
        await tester.tap(find.byKey(const Key('btn_ajuda_utilidades_mestre')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('popup_ajuda_ferramentas_mestre')),
          findsOneWidget,
        );
        expect(
          find.text(FerramentaMesa.selecionarMover.descricao),
          findsOneWidget,
        );

        // Rola a lista do mini pop-up até Fog of War e seleciona direto por ele
        final listaAjuda = find.descendant(
          of: find.byKey(const Key('popup_ajuda_ferramentas_mestre')),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.text(FerramentaMesa.fogOfWar.descricao),
          120,
          scrollable: listaAjuda,
        );
        expect(find.text(FerramentaMesa.fogOfWar.descricao), findsOneWidget);

        await tester.tap(find.text(FerramentaMesa.fogOfWar.rotulo));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Revelar tudo'), findsOneWidget);

        // Reabre painel e faz toque longo em Medir Distância para mini pop-up individual
        await tester.tap(btnFerramentasFinder);
        await tester.pumpAndSettle();

        await tester.longPress(
          find.byKey(const Key('btn_ferramenta_mestre_medirDistancia')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('popup_detalhe_ferramenta_medirDistancia')),
          findsOneWidget,
        );
        expect(
          find.text(FerramentaMesa.medirDistancia.descricao),
          findsOneWidget,
        );

        await tester.tap(find.text('Usar agora'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Modo: Medir Distância'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'MestreBattlemapWidget standalone não gera overflow no banner de status em largura estreita',
      (tester) async {
        final cubit = MestreCubit();
        addTearDown(cubit.close);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 320,
                height: 480,
                child: MestreBattlemapWidget(cubit: cubit),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'TelaEditorMapa remove Exibir Linhas do Grid, pinta obstáculo/difícil e cor individual/grupo e salva no mapa',
      (tester) async {
        tester.view.physicalSize = const Size(420, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final cubit = MestreCubit();
        addTearDown(cubit.close);
        final qtdInicial = cubit.state.aventuraAtual!.mapas.length;

        await tester.pumpWidget(
          MaterialApp(
            home: TelaEditorMapa(cubit: cubit, onSalvo: () {}),
          ),
        );
        await tester.pumpAndSettle();

        // Verifica que "Exibir Linhas do Grid" foi destruída na aba Grid
        await tester.tap(find.text('Grid'));
        await tester.pumpAndSettle();
        expect(find.text('Exibir Linhas do Grid'), findsNothing);

        // Volta para Blocos e pinta: Obstáculo em (0,0), Difícil em (1,0), Cor Água em grupo (0,1)..(1,2)
        await tester.tap(find.text('Blocos'));
        await tester.pumpAndSettle();

        final canvasFinder = find.byKey(const Key('canvas_editor_mapa'));
        final topLeft = tester.getTopLeft(canvasFinder);
        final canvasSize = tester.getSize(canvasFinder);
        final cellW = canvasSize.width / 16;
        final cellH = canvasSize.height / 12;

        Offset centro(int x, int y) =>
            topLeft + Offset((x + 0.5) * cellW, (y + 0.5) * cellH);

        // Obstáculo (padrão) em (0, 0) e no canto oposto (15, 11) — prova precisão exata
        await tester.tapAt(centro(0, 0));
        await tester.pump();
        await tester.tapAt(centro(15, 11));
        await tester.pump();

        // Terreno difícil arrastando com 1 dedo de (1, 0) até (3, 0)
        await tester.tap(find.byKey(const Key('chip_editor_terreno_dificil')));
        await tester.pump();
        await tester.timedDragFrom(
          centro(1, 0),
          Offset(cellW * 2, 0),
          const Duration(milliseconds: 200),
        );
        await tester.pump();

        // Cor em modo Grupo (2x2: (0,1) até (1,2) = 4 blocos)
        await tester.tap(find.byKey(const Key('chip_editor_modo_grupo')));
        await tester.pump();
        await tester.ensureVisible(find.byKey(const Key('cor_bloco_Água')));
        await tester.tap(find.byKey(const Key('cor_bloco_Água')));
        await tester.pump();

        await tester.tapAt(centro(0, 1));
        await tester.pump();
        await tester.tapAt(centro(1, 2));
        await tester.pump();

        await tester.tap(find.text('Salvar'));
        await tester.pumpAndSettle();

        final mapas = cubit.state.aventuraAtual!.mapas;
        expect(mapas.length, qtdInicial + 1);
        final novo = mapas.last;
        expect(novo.gridVisivel, isTrue);
        expect(novo.terrenos[const Posicao2D(0, 0)], TipoTerreno.obstaculo);
        expect(novo.terrenos[const Posicao2D(15, 11)], TipoTerreno.obstaculo);
        expect(novo.terrenos[const Posicao2D(1, 0)], TipoTerreno.dificil);
        expect(novo.terrenos[const Posicao2D(2, 0)], TipoTerreno.dificil);
        expect(novo.terrenos[const Posicao2D(3, 0)], TipoTerreno.dificil);
        expect(novo.coresCelulas.length, 4);
        expect(novo.coresCelulas[const Posicao2D(0, 1)], 0xFF0EA5E9);
        expect(novo.coresCelulas[const Posicao2D(1, 2)], 0xFF0EA5E9);

        // Round-trip JSON e SnapshotMesa
        final restaurado = MapaBatalhaMestre.fromJson(novo.toJson());
        expect(restaurado.coresCelulas, equals(novo.coresCelulas));

        final snap = SnapshotMesa.fromJson(
          SnapshotMesa.sanitizadoDeMapa(novo).toJson(),
        );
        expect(snap.coresCelulas, equals(novo.coresCelulas));
      },
    );

    testWidgets(
      'Tocar em um mapa na Biblioteca abre visualização em detalhes sem conexão com jogadores',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final cubit = MestreCubit();
        addTearDown(cubit.close);

        await tester.pumpWidget(
          MaterialApp(home: MestrePainelScreen(cubit: cubit)),
        );
        await tester.pumpAndSettle();

        // Vai para a aba Mapas
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Mapas'),
          ),
        );
        await tester.pumpAndSettle();

        // Toca no primeiro mapa da biblioteca
        final nomeMapa = cubit.state.aventuraAtual!.mapas.first.nome;
        await tester.tap(find.text(nomeMapa).first);
        await tester.pumpAndSettle();

        expect(find.byType(TelaDetalheMapaMestre), findsOneWidget);
        expect(find.byKey(const Key('btn_editar_detalhe_mapa')), findsOneWidget);
        expect(find.byType(TelaMesaJogo), findsNothing);
        expect(find.textContaining('Enviar aos jogadores'), findsNothing);
        expect(find.byKey(const Key('badge_lan_mesa_jogo')), findsNothing);
      },
    );
  });
}
