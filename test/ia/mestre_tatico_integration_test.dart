import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/combate/monstro.dart';
import 'package:t20_creator/domain/entities/entidade_sessao_lan/sessao_lan_modelos.dart';
import 'package:t20_creator/domain/entities/mestre/modelos_mestre.dart';
import 'package:t20_creator/features/ia/application/aplicadores/aplicador_tatico_mestre.dart';
import 'package:t20_creator/features/ia/application/cubits/agente_cubit.dart';
import 'package:t20_creator/features/ia/data/builders/contexto_tatico_builder.dart';
import 'package:t20_creator/features/ia/domain/entities/contexto_tatico.dart';
import 'package:t20_creator/features/ia/domain/services/tatico_planner.dart';
import 'package:t20_creator/presentation/controllers/mestre_controller/mestre_cubit.dart';
import 'package:t20_creator/presentation/screens/mestre/widgets/tela_mesa_jogo.dart';

const _goblin = Monstro(
  id: 'goblin_1',
  nome: 'Goblin Chefe',
  nd: '1',
  pvMax: 18,
  pmMax: 4,
  defesa: 16,
  iniciativa: 5,
  ataques: [AtaqueMonstro(nome: 'Clava', bonusAtaque: 6, dano: '1d6+3')],
);

MestreCubit _mesaComGoblin({required Posicao2D heroiEm}) {
  final mestre = MestreCubit(autoPersistir: false);
  mestre.salvarConfiguracoesMapaCompleto(
    mestre.state.mapaAtual!.copyWith(
      tokens: [
        const TokenNoMapa(
          id: 'tok_goblin',
          nome: 'Goblin Chefe',
          posicao: Posicao2D(1, 1),
          ehHeroi: false,
          pvAtual: 18,
          pvMax: 18,
          defesa: 16,
          iniciativa: 20,
          monstroId: 'goblin_1',
          monstro: _goblin,
        ),
        TokenNoMapa(
          id: 'tok_heroi',
          nome: 'Valeros',
          posicao: heroiEm,
          ehHeroi: true,
          pvAtual: 22,
          pvMax: 22,
          defesa: 17,
          iniciativa: 10,
        ),
      ],
      tokenTurnoAtualId: 'tok_goblin',
    ),
  );
  return mestre;
}

void main() {
  const planner = TaticoPlanner();

  group('Agente Tático na Mesa do Mestre (Tarefa 1.5 / RF-IA6)', () {
    test('Aplicar move o token via aoClicarCelulaMapa e proposta fica obsoleta depois', () async {
      final mestre = _mesaComGoblin(heroiEm: const Posicao2D(7, 1));
      addTearDown(mestre.close);
      final agente = AgenteCubit<PlanoTaticoTurno>();
      addTearDown(agente.close);

      final ctx = ContextoTaticoBuilder.deMestre(mestre.state);
      await agente.gerar(() => planner.sugerirPlanoTurno(ctx));
      final proposta = agente.validarParaAplicar(ctx.calcularStateHash());
      expect(proposta, isNotNull);

      final opcao = proposta!.conteudo.opcoes.firstWhere(
        (o) => o.passos.any((p) => p.tipo == TipoPassoTatico.mover),
      );
      final destino = opcao.passos
          .firstWhere((p) => p.tipo == TipoPassoTatico.mover)
          .destinoMovimento!;

      aplicarOpcaoTaticaNoMestre(mestre, 'tok_goblin', opcao);

      final goblin = mestre.state.mapaAtual!.tokens.firstWhere(
        (t) => t.id == 'tok_goblin',
      );
      expect(goblin.posicao, destino);

      // Tabuleiro mudou → mesma proposta não pode mais ser aplicada.
      final hashDepois = ContextoTaticoBuilder.deMestre(
        mestre.state,
        atorIdForcado: 'tok_goblin',
      ).calcularStateHash();
      expect(agente.validarParaAplicar(hashDepois), isNull);
      expect(agente.state, isA<AgenteObsoleta<PlanoTaticoTurno>>());
    });

    testWidgets('botão aparece só em VisaoMestre e some no preview de jogador', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final mestre = _mesaComGoblin(heroiEm: const Posicao2D(2, 1));
      addTearDown(mestre.close);

      await tester.pumpWidget(
        MaterialApp(
          home: TelaMesaJogo(cubit: mestre, onVoltarBiblioteca: () {}),
        ),
      );
      await tester.pumpAndSettle();

      final botao = find.byKey(const Key('btn_dica_tatica_mestre'));
      expect(botao, findsOneWidget);

      await tester.tap(botao);
      await tester.pumpAndSettle();
      expect(find.text('Aplicar'), findsWidgets);
      Navigator.of(tester.element(find.byType(TelaMesaJogo))).pop();
      await tester.pumpAndSettle();

      mestre.alternarVisaoMestreJogador();
      await tester.pumpAndSettle();
      expect(botao, findsNothing);
    });

    test('snapshot LAN não carrega proposta nem stats ocultos do monstro', () {
      final mestre = _mesaComGoblin(heroiEm: const Posicao2D(2, 1));
      addTearDown(mestre.close);
      final json = SnapshotMesa.sanitizadoDeMapa(
        mestre.state.mapaAtual!,
      ).toJson().toString();

      expect(json, isNot(contains('Clava')));
      expect(json, isNot(contains('opcoes')));
      expect(json, isNot(contains('baseStateHash')));
    });
  });
}
