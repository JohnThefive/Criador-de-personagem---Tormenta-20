import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/combate/inimigos_treino.dart';
import 'package:t20_creator/domain/entities/equipamento/arma.dart';
import 'package:t20_creator/domain/services/combate_services/arena_stats_collector.dart';
import 'package:t20_creator/features/ia/application/cubits/agente_cubit.dart';
import 'package:t20_creator/features/ia/domain/entities/contexto_tatico.dart';
import 'package:t20_creator/features/ia/domain/entities/proposta_agente.dart';
import 'package:t20_creator/features/ia/presentation/widgets/botao_agente.dart';
import 'package:t20_creator/presentation/controllers/combate_controller/combate_cubit.dart';
import 'package:t20_creator/presentation/controllers/combate_controller/combate_state.dart';
import 'package:t20_creator/presentation/screens/arena/widgets/arena_painel_acoes.dart';

void main() {
  group('Arena Solo — BotaoAgente & PropostaTaticaSheet (Tarefa 1.4)', () {
    testWidgets(
      'abrir Dica Tática no turno do jogador não altera estado; Fechar mantém intacto; Aplicar executa via CombateCubit',
      (tester) async {
        final combate = CombateCubit();
        final agente = AgenteCubit<PlanoTaticoTurno>();
        const espada = Arma(
          key: 'ESPADA_LONGA',
          nome: 'Espada Longa',
          descricao: 'Espada versátil',
          proficiencia: ProficienciaArma.marcial,
          proposito: PropositoArma.corpoACorpo,
          empunhadura: EmpunhaduraArma.umaMao,
          dano: '1d8',
          margemAmeaca: 19,
          multiplicadorCritico: 2,
          tipoDano: TipoDanoArma.corte,
          alcance: 'Corpo a corpo',
        );
        const heroi = Combatente(
          id: 'heroi_arena',
          nome: 'Valeros',
          time: TimeCombatente.heroi,
          pvMax: 28,
          pvAtual: 28,
          pmMax: 6,
          pmAtual: 6,
          defesa: 17,
          deslocamentoMetros: 9.0,
          modIniciativa: 2,
          modLuta: 6,
          modPontaria: 2,
          modPercepcao: 1,
          modForca: 3,
          modDestreza: 1,
          modConstituicao: 2,
          armas: [espada],
        );
        final orc = InimigosTreino.orcGuerreiro;

        combate.iniciarCombate(
          [heroi, orc],
          posicoesIniciais: {
            heroi.id: const Posicao2D(1, 3),
            orc.id: const Posicao2D(3, 3),
          },
          iniciativas: {heroi.id: 20, orc.id: 5},
        );

        await tester.pumpWidget(
          MaterialApp(
            home: MultiBlocProvider(
              providers: [
                BlocProvider.value(value: combate),
                BlocProvider.value(value: agente),
              ],
              child: Scaffold(
                body: BlocBuilder<CombateCubit, CombateState>(
                  builder: (context, state) => ArenaPainelAcoes(
                    cubit: combate,
                    state: state,
                    stats: ArenaStatsCollector(),
                  ),
                ),
              ),
            ),
          ),
        );

        // 1. Botão Dica Tática aparece no turno do jogador
        final btnDica = find.byKey(const Key('btn_dica_tatica_arena'));
        expect(btnDica, findsOneWidget);

        // 2. Abrir sugestões NÃO muta o estado do combate
        final estadoAntes = combate.state;
        await tester.tap(btnDica);
        await tester.pumpAndSettle();

        expect(find.text('Sugestões Táticas'), findsOneWidget);
        expect(find.byKey(const Key('card_opcao_tatica_0')), findsOneWidget);
        expect(combate.state.posicoesCombatentes, estadoAntes.posicoesCombatentes);
        expect(combate.state.acoesPadraoRestantes, estadoAntes.acoesPadraoRestantes);

        // 3. Fechar e jogar manualmente mantém estado intacto
        await tester.tap(find.byKey(const Key('btn_fechar_proposta_tatica')));
        await tester.pumpAndSettle();
        expect(combate.state.posicoesCombatentes, estadoAntes.posicoesCombatentes);
        expect(agente.state, isA<AgenteOcioso<PlanoTaticoTurno>>());

        // 4. Reabrir e tocar em Aplicar na opção #1 -> executa via CombateCubit
        await tester.tap(btnDica);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn_aplicar_opcao_tatica_0')));
        await tester.pumpAndSettle();

        // Herói moveu para ficar adjacente ou gastou ação de ataque
        expect(
          combate.state.posicoesCombatentes[heroi.id] != const Posicao2D(1, 3) ||
              combate.state.acoesPadraoRestantes < 1,
          isTrue,
        );

        await agente.close();
        await combate.close();
      },
    );

    testWidgets(
      'BotaoAgente desabilitado exibe Tooltip com motivoDesabilitado e respeita alvo >= 44px',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Center(
                child: BotaoAgente(
                  agente: TipoAgente.mentor,
                  onPressed: null,
                  motivoDesabilitado: 'Ative o consentimento de IA nas configurações.',
                ),
              ),
            ),
          ),
        );

        final size = tester.getSize(find.byType(BotaoAgente));
        expect(size.height, greaterThanOrEqualTo(44.0));
        expect(
          find.byTooltip('Ative o consentimento de IA nas configurações.'),
          findsOneWidget,
        );
      },
    );
  });
}
