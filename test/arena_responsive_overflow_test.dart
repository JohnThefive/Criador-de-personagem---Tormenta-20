import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/combate/monstro.dart';
import 'package:t20_creator/domain/entities/magia/magia.dart';
import 'package:t20_creator/domain/services/combate_services/arena_stats_collector.dart';
import 'package:t20_creator/presentation/controllers/combate_controller/combate_cubit.dart';
import 'package:t20_creator/presentation/screens/arena/widgets/arena_magia_sheet.dart';
import 'package:t20_creator/presentation/screens/arena/widgets/arena_painel_acoes.dart';

void main() {
  Combatente criarHeroi() => const Combatente(
        id: 'h1',
        nome: 'Allan, o mago',
        time: TimeCombatente.heroi,
        pvMax: 12,
        pvAtual: 12,
        pmMax: 19,
        pmAtual: 19,
        defesa: 13,
        deslocamentoMetros: 9.0,
        modIniciativa: 3,
        modLuta: 1,
        modPontaria: 2,
        modPercepcao: 2,
        modForca: 0,
        modDestreza: 2,
        modConstituicao: 1,
      );

  CombatenteMonstro criarAranhaGigante() {
    const aranha = Monstro(
      id: 'aranha_gigante',
      nome: 'Aranha Gigante',
      nd: '2',
      papel: PapelMonstro.solo,
      tipoCriatura: 'monstro',
      tamanho: 'grande',
      pvMax: 77,
      defesa: 19,
      deslocamentoMetros: 12.0,
      iniciativa: 8,
      percepcao: 6,
      fortitude: 9,
      reflexos: 10,
      vontade: 4,
      modForca: 4,
      modDestreza: 5,
      modConstituicao: 3,
      habilidades: [
        HabilidadeMonstro(
          nome: 'Teia',
          acao: 'padrao',
          descricao: 'Lança teia em alcance curto (Reflexos CD 16 evita).',
        ),
      ],
    );
    return CombatenteMonstro.doMonstro(aranha);
  }

  Magia criarAdagaMental() => const Magia(
        id: 'adaga_mental',
        nome: 'Adaga Mental',
        tipo: 'arcana',
        circulo: 1,
        escola: 'encantamento',
        execucao: ExecucaoMagia(tipo: 'padrao'),
        alcance: AlcanceMagia(tipo: 'curto'),
        efeito: EfeitoMagia(tipo: 'alvo'),
        duracao: DuracaoMagia(tipo: 'instantanea'),
        descricao: 'Causa 2d6+3 pontos de dano psíquico.',
        formulaBase: '2d6+3',
        tipoDanoBase: 'psiquico',
        aprimoramentos: [],
      );

  group('Regressão de overflow mobile na Arena (360dp / 320dp)', () {
    for (final width in [360.0, 320.0]) {
      for (final scale in [1.0, 1.2]) {
        testWidgets(
          'ArenaPainelAcoes (turno de ameaça com habilidades) sem overflow em ${width.toInt()}dp (escala ${scale}x)',
          (tester) async {
            tester.view.physicalSize = Size(width, 780);
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.reset);

            final heroi = criarHeroi();
            final aranha = criarAranhaGigante();
            final cubit = CombateCubit()
              ..iniciarCombate(
                [heroi, aranha],
                posicoesIniciais: {
                  heroi.id: const Posicao2D(1, 2),
                  aranha.id: const Posicao2D(5, 2),
                },
                iniciativas: {heroi.id: 10, aranha.id: 20},
              );
            addTearDown(cubit.close);

            await tester.pumpWidget(
              MaterialApp(
                home: MediaQuery(
                  data: MediaQueryData(
                    size: Size(width, 780),
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: Scaffold(
                    body: Align(
                      alignment: Alignment.bottomCenter,
                      child: ArenaPainelAcoes(
                        state: cubit.state,
                        cubit: cubit,
                        stats: ArenaStatsCollector(),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(find.text('Vez de Aranha Gigante (IA)'), findsOneWidget);
            expect(find.text('Habilidades (1)'), findsOneWidget);
            expect(find.text('Executar Ação da IA'), findsOneWidget);
            expect(tester.takeException(), isNull);
          },
        );

        testWidgets(
          'ArenaMagiaSheet (Dano/Cura com steppers) sem overflow em ${width.toInt()}dp (escala ${scale}x)',
          (tester) async {
            tester.view.physicalSize = Size(width, 780);
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.reset);

            final heroi = criarHeroi();
            final aranha = criarAranhaGigante();
            final adagaMental = criarAdagaMental();
            final cubit = CombateCubit()
              ..iniciarCombate(
                [heroi, aranha],
                posicoesIniciais: {
                  heroi.id: const Posicao2D(1, 2),
                  aranha.id: const Posicao2D(5, 2),
                },
                iniciativas: {heroi.id: 20, aranha.id: 10},
              );
            addTearDown(cubit.close);

            await tester.pumpWidget(
              MaterialApp(
                theme: ThemeData.dark(),
                home: MediaQuery(
                  data: MediaQueryData(
                    size: Size(width, 780),
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: Scaffold(
                    body: ArenaMagiaSheet(
                      heroi: heroi,
                      todos: cubit.state.filaIniciativa,
                      magiasConhecidasOverride: [adagaMental],
                      magiaInicial: adagaMental,
                      cubit: cubit,
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            await tester.scrollUntilVisible(
              find.text('Modificador'),
              150,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.pumpAndSettle();

            expect(find.text('Dados'), findsOneWidget);
            expect(find.text('Modificador'), findsOneWidget);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });
}
