import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/efeito_ativo_combate.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/combate/tipo_acao.dart';
import 'package:t20_creator/domain/entities/equipamento/arma.dart';
import 'package:t20_creator/domain/entities/habilidades/modelos_habilidade_duracao.dart';
import 'package:t20_creator/domain/services/combate_services/arena_stats_collector.dart';
import 'package:t20_creator/domain/services/combate_services/calcular_stats_combatente.dart';
import 'package:t20_creator/domain/services/combate_services/dice_roll_service.dart';
import 'package:t20_creator/helpers/debug_mock_character.dart';
import 'package:t20_creator/presentation/controllers/combate_controller/combate_cubit.dart';
import 'package:t20_creator/presentation/screens/arena/widgets/arena_ataque_sheet.dart';

class _SeqRandom implements Random {
  final List<int> _ints;
  int _idx = 0;

  _SeqRandom(this._ints);

  @override
  int nextInt(int max) {
    final v = _ints[_idx < _ints.length ? _idx++ : _ints.length - 1];
    return v.clamp(0, max - 1);
  }

  @override
  bool nextBool() => false;

  @override
  double nextDouble() => 0.5;
}

Combatente _heroi({
  String id = 'h1',
  int modLuta = 5,
  int modForca = 4,
  int defesa = 16,
  double deslocamento = 9.0,
  List<CondicaoCombatente> condicoes = const [],
}) =>
    Combatente(
      id: id,
      nome: 'Guerreiro',
      time: TimeCombatente.heroi,
      pvMax: 40,
      pvAtual: 40,
      pmMax: 10,
      pmAtual: 10,
      defesa: defesa,
      deslocamentoMetros: deslocamento,
      modIniciativa: 3,
      modLuta: modLuta,
      modPontaria: 2,
      modPercepcao: 1,
      modForca: modForca,
      modDestreza: 1,
      modConstituicao: 2,
      condicoesAtivas: condicoes,
    );

Combatente _inimigo({
  String id = 'i1',
  String nome = 'Goblin',
  int defesa = 14,
  int pvMax = 40,
  int modDestreza = 1,
  bool imuneACritico = false,
  List<CondicaoCombatente> condicoes = const [],
}) =>
    Combatente(
      id: id,
      nome: nome,
      time: TimeCombatente.inimigo,
      pvMax: pvMax,
      pvAtual: pvMax,
      pmMax: 0,
      pmAtual: 0,
      defesa: defesa,
      deslocamentoMetros: 9.0,
      modIniciativa: 1,
      modLuta: 3,
      modPontaria: 2,
      modPercepcao: 0,
      modForca: 2,
      modDestreza: modDestreza,
      modConstituicao: 1,
      imuneACritico: imuneACritico,
      condicoesAtivas: condicoes,
    );

const _espada = Arma(
  key: 'espada_longa',
  nome: 'Espada Longa',
  descricao: 'Lâmina',
  proficiencia: ProficienciaArma.marcial,
  proposito: PropositoArma.corpoACorpo,
  empunhadura: EmpunhaduraArma.umaMao,
  dano: '1d8',
  margemAmeaca: 19,
  multiplicadorCritico: 2,
  tipoDano: TipoDanoArma.corte,
);

const _arcoLongo = Arma(
  key: 'arco_longo',
  nome: 'Arco Longo',
  descricao: 'Arco',
  proficiencia: ProficienciaArma.marcial,
  proposito: PropositoArma.disparo,
  empunhadura: EmpunhaduraArma.duasMaos,
  dano: '1d8',
  margemAmeaca: 20,
  multiplicadorCritico: 3,
  alcance: 'Médio',
  tipoDano: TipoDanoArma.perfuracao,
);

void main() {
  group('P0.1 - aplicarDanoManual e ArenaAtaqueSheet', () {
    test('aplicarDanoManual bloqueia segundo ataque quando acoesPadraoRestantes == 0', () {
      final cubit = CombateCubit();
      addTearDown(cubit.close);
      final h = _heroi();
      final i = _inimigo();
      cubit.iniciarCombate(
        [h, i],
        posicoesIniciais: {h.id: const Posicao2D(1, 3), i.id: const Posicao2D(2, 3)},
        iniciativas: {h.id: 20, i.id: 10},
      );

      cubit.aplicarDanoManual(alvo: i, dano: 10, descricaoAcao: 'Ataque 1');
      expect(cubit.state.acoesPadraoRestantes, 0);
      expect(cubit.state.filaIniciativa.firstWhere((c) => c.id == i.id).pvAtual, 30);

      // Segunda chamada com consomeAcaoPadrao=true deve ser bloqueada
      cubit.aplicarDanoManual(alvo: i, dano: 10, descricaoAcao: 'Ataque 2 indevido');
      expect(cubit.state.filaIniciativa.firstWhere((c) => c.id == i.id).pvAtual, 30);
      expect(cubit.state.logCombate.last, contains('não possui Ação Padrão'));
    });

    testWidgets('ArenaAtaqueSheet bloqueia ataque quando acoesPadraoRestantes == 0', (tester) async {
      final cubit = CombateCubit();
      addTearDown(cubit.close);
      final h = _heroi();
      final i = _inimigo();
      cubit.iniciarCombate(
        [h, i],
        posicoesIniciais: {h.id: const Posicao2D(1, 3), i.id: const Posicao2D(2, 3)},
        iniciativas: {h.id: 20, i.id: 10},
      );
      cubit.gastarAcao(TipoAcao.padrao);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ArenaAtaqueSheet(
              heroi: h,
              arma: _espada,
              inimigos: [i],
              efeitosAtivos: const [],
              cubit: cubit,
              stats: ArenaStatsCollector(),
            ),
          ),
        ),
      );

      expect(find.byKey(const Key('aviso_sem_acao_padrao_ataque')), findsOneWidget);
      final btn = tester.widget<ElevatedButton>(
        find.ancestor(
          of: find.byIcon(Icons.casino),
          matching: find.byWidgetPredicate((w) => w is ElevatedButton),
        ),
      );
      expect(btn.onPressed, isNull);
    });

    testWidgets('ArenaAtaqueSheet aplica modForca, melhorias, Defesa com Armadura Arcana/condicoes e imunidade a critico', (tester) async {
      final cubit = CombateCubit();
      addTearDown(cubit.close);
      final h = _heroi(modLuta: 5, modForca: 4);
      final golem = _inimigo(
        id: 'golem',
        nome: 'Golem de Ferro',
        defesa: 14,
        imuneACritico: true,
        condicoes: const [CondicaoCombatente.desprevenido], // -5 DEF
      );
      final armaduraArcana = EfeitoAtivoCombate(
        id: 'ef_armadura',
        nome: 'Armadura Arcana',
        descricaoEfeito: '+5 na Defesa',
        combatenteId: golem.id,
        duracaoTipo: TipoDuracao.cena,
        modificadores: const [
          ModificadorStatEfeito(alvo: AlvoStatEfeito.defesa, valor: 5),
        ],
      );
      final espadaMelhorada = _espada.copyWith(
        melhorias: const ['CERTEIRA', 'CRUEL'], // +1 Atq, +1 Dano
      );

      cubit.iniciarCombate(
        [h, golem],
        posicoesIniciais: {h.id: const Posicao2D(1, 3), golem.id: const Posicao2D(2, 3)},
        iniciativas: {h.id: 20, golem.id: 10},
      );

      // nextInt(20)=19 -> d20=20 (nat 20!); nextInt(8)=3 -> d8=4
      final dice = DiceRollService(random: _SeqRandom([19, 3]));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => MediaQuery(
                data: MediaQuery.of(ctx).copyWith(disableAnimations: true),
                child: ArenaAtaqueSheet(
                  heroi: h,
                  arma: espadaMelhorada,
                  inimigos: [golem],
                  efeitosAtivos: [armaduraArcana],
                  cubit: cubit,
                  stats: ArenaStatsCollector(),
                  diceService: dice,
                ),
              ),
            ),
          ),
        ),
      );

      // Defesa efetiva: 14 + 5 (Armadura Arcana) - 5 (Desprevenido) = 14
      // Ataque base: modLuta 5 + certeira 1 = +6
      expect(find.textContaining('1d20+6'), findsWidgets);
      expect(find.textContaining('Imune a crítico'), findsOneWidget);

      final btnRolar = find.byIcon(Icons.casino);
      await tester.ensureVisible(btnRolar);
      await tester.pumpAndSettle();
      await tester.tap(btnRolar);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.pumpAndSettle();

      // Acertou, mas Golem é imune a crítico -> botão normal "Rolar Dano" (NÃO crítico!)
      expect(find.text('Rolar Dano'), findsOneWidget);
      expect(find.text('⚡ Rolar Dano Crítico!'), findsNothing);
      expect(find.textContaining('vs Defesa: 14'), findsOneWidget);

      // Rola dano: 1d8(4) + Força(4) + Cruel(1) = 9 (sem multiplicar dados!)
      final btnDano = find.text('Rolar Dano');
      await tester.ensureVisible(btnDano);
      await tester.pumpAndSettle();
      await tester.tap(btnDano);
      await tester.pumpAndSettle();

      expect(find.text('Total de Dano: 9'), findsOneWidget);
    });

    testWidgets('ArenaAtaqueSheet aplica chance de falha de cegueira/camuflagem', (tester) async {
      final cubit = CombateCubit();
      addTearDown(cubit.close);
      final hCego = _heroi(condicoes: const [CondicaoCombatente.cego]); // 50% falha
      final i = _inimigo();
      cubit.iniciarCombate(
        [hCego, i],
        posicoesIniciais: {hCego.id: const Posicao2D(1, 3), i.id: const Posicao2D(2, 3)},
        iniciativas: {hCego.id: 20, i.id: 10},
      );

      // d20=20 (nextInt=19), d100=10 (nextInt=9 <= 50% -> erra!)
      final dice = DiceRollService(random: _SeqRandom([19, 9]));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => MediaQuery(
                data: MediaQuery.of(ctx).copyWith(disableAnimations: true),
                child: ArenaAtaqueSheet(
                  heroi: hCego,
                  arma: _espada,
                  inimigos: [i],
                  efeitosAtivos: const [],
                  cubit: cubit,
                  stats: ArenaStatsCollector(),
                  diceService: dice,
                ),
              ),
            ),
          ),
        ),
      );

      final btnRolar = find.byIcon(Icons.casino);
      await tester.ensureVisible(btnRolar);
      await tester.pumpAndSettle();
      await tester.tap(btnRolar);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.pumpAndSettle();

      expect(find.text('Aceitar Resultado (Errou o Ataque)'), findsOneWidget);
      expect(find.textContaining('Camuflagem/Cegueira (50%'), findsOneWidget);
    });
  });

  group('P0.2 - Conversao Padrao->Movimento e validacao de moverCombatente', () {
    test('alternarModoMovimento recarrega deslocamento ao converter Acao Padrao em Movimento', () {
      final cubit = CombateCubit();
      addTearDown(cubit.close);
      final h = _heroi(deslocamento: 9.0);
      final i = _inimigo();
      cubit.iniciarCombate(
        [h, i],
        mapa: const GridMapa(largura: 14, altura: 8),
        posicoesIniciais: {h.id: const Posicao2D(0, 3), i.id: const Posicao2D(13, 3)},
        iniciativas: {h.id: 20, i.id: 10},
      );

      // 1a acao de movimento: anda 9m (6 quadrados) -> deslocamentoRestante = 0
      cubit.alternarModoMovimento();
      cubit.moverCombatente(h.id, const Posicao2D(6, 3));
      expect(cubit.state.acoesMovimentoRestantes, 0);
      expect(cubit.state.acoesPadraoRestantes, 1);
      expect(cubit.state.deslocamentoRestanteMetros, 0.0);

      // 2a movimentacao: converte Padrao em Movimento e recarrega 9m
      cubit.alternarModoMovimento();
      expect(cubit.state.celulasAlcancaveis, contains(const Posicao2D(10, 3)));

      cubit.moverCombatente(h.id, const Posicao2D(10, 3));
      expect(cubit.state.posicoesCombatentes[h.id], const Posicao2D(10, 3));
      expect(cubit.state.acoesPadraoRestantes, 0);
      expect(cubit.state.deslocamentoRestanteMetros, closeTo(3.0, 0.01));
    });

    test('moverCombatente com custo explicito bloqueia parede e celula ocupada', () {
      final cubit = CombateCubit();
      addTearDown(cubit.close);
      final h = _heroi(deslocamento: 3.0);
      final i = _inimigo();
      final mapaComParede = GridMapa(
        largura: 6,
        altura: 3,
        terrenos: {
          const Posicao2D(1, 0): TipoTerreno.obstaculo,
          const Posicao2D(1, 1): TipoTerreno.obstaculo,
          const Posicao2D(1, 2): TipoTerreno.obstaculo,
        },
      );
      cubit.iniciarCombate(
        [h, i],
        mapa: mapaComParede,
        posicoesIniciais: {h.id: const Posicao2D(0, 1), i.id: const Posicao2D(0, 2)},
        iniciativas: {h.id: 20, i.id: 10},
      );

      // Tenta atravessar parede passando custo != null
      cubit.moverCombatente(h.id, const Posicao2D(2, 1), custo: 1.5);
      expect(cubit.state.posicoesCombatentes[h.id], const Posicao2D(0, 1));

      // Tenta pisar na celula do inimigo passando custo != null
      cubit.moverCombatente(h.id, const Posicao2D(0, 2), custo: 1.5);
      expect(cubit.state.posicoesCombatentes[h.id], const Posicao2D(0, 1));
    });
  });

  group('P0.3 - Manobras: Investida, Fintar, Atropelar e Quebrar', () {
    test('Investida rejeita arma a distancia, bloqueia obstaculo/terreno dificil e aplica -2 Defesa ate proximo turno', () {
      final cubit = CombateCubit();
      addTearDown(cubit.close);
      final h = _heroi(defesa: 16);
      final i = _inimigo();

      // 1) Arma a distancia bloqueada
      cubit.iniciarCombate(
        [h, i],
        posicoesIniciais: {h.id: const Posicao2D(1, 3), i.id: const Posicao2D(5, 3)},
        iniciativas: {h.id: 20, i.id: 10},
      );
      cubit.executarInvestida(defensor: i, arma: _arcoLongo, d20Teste: 15);
      expect(cubit.state.acoesPadraoRestantes, 1);
      expect(cubit.state.posicoesCombatentes[h.id], const Posicao2D(1, 3));

      // 2) Terreno dificil no trajeto bloqueia sem gastar acoes
      final mapaDificil = GridMapa(
        largura: 10,
        altura: 8,
        terrenos: {
          for (int y = 0; y < 8; y++) Posicao2D(3, y): TipoTerreno.dificil,
        },
      );
      cubit.iniciarCombate(
        [h, i],
        mapa: mapaDificil,
        posicoesIniciais: {h.id: const Posicao2D(1, 3), i.id: const Posicao2D(5, 3)},
        iniciativas: {h.id: 20, i.id: 10},
      );
      cubit.executarInvestida(defensor: i, arma: _espada, d20Teste: 15);
      expect(cubit.state.acoesPadraoRestantes, 1);
      expect(cubit.state.posicoesCombatentes[h.id], const Posicao2D(1, 3));

      // 3) Caminho livre: move adjacente, aplica -2 Defesa, expira no proximo turno do atacante
      cubit.iniciarCombate(
        [h, i],
        mapa: const GridMapa(largura: 10, altura: 8),
        posicoesIniciais: {h.id: const Posicao2D(1, 3), i.id: const Posicao2D(5, 3)},
        iniciativas: {h.id: 20, i.id: 10},
      );
      cubit.executarInvestida(defensor: i, arma: _espada, d20Teste: 15);
      expect(cubit.state.acoesPadraoRestantes, 0);
      expect(cubit.state.acoesMovimentoRestantes, 0);
      expect(cubit.state.posicoesCombatentes[h.id], const Posicao2D(4, 3));
      expect(
        CalcularStatsCombatente.calcular(h, cubit.state.efeitosAtivos).defesa,
        14,
      );

      // Turno do inimigo: penalidade de -2 ainda ativa
      cubit.proximoTurno();
      expect(
        CalcularStatsCombatente.calcular(h, cubit.state.efeitosAtivos).defesa,
        14,
      );

      // Volta turno do guerreiro: penalidade expira
      cubit.proximoTurno();
      expect(
        CalcularStatsCombatente.calcular(h, cubit.state.efeitosAtivos).defesa,
        16,
      );
    });

    test('Fintar valida alcance curto (9m), usa pericias reais e limpa desprevenido apos proximo ataque', () {
      final cubit = CombateCubit();
      addTearDown(cubit.close);
      final fichaLadino = DebugMockCharacter.criarPersonagemTeste(id: 'ladino')
          .copyWith(periciasTreinadas: const ['ENGANACAO', 'LUTA'], pvAtual: 22);
      final ladino = Combatente.doPersonagem(fichaLadino);
      final alvoAgil = _inimigo(id: 'agil', defesa: 14, modDestreza: 10);

      // Fora de alcance curto (12m > 9m)
      cubit.iniciarCombate(
        [ladino, alvoAgil],
        mapa: const GridMapa(largura: 12, altura: 8),
        posicoesIniciais: {
          ladino.id: const Posicao2D(0, 3),
          alvoAgil.id: const Posicao2D(8, 3),
        },
        iniciativas: {ladino.id: 20, alvoAgil.id: 10},
      );
      cubit.executarFintar(defensor: alvoAgil, d20Enganacao: 20, d20Reflexos: 1);
      expect(cubit.state.acoesPadraoRestantes, 1);

      // Dentro do alcance (1.5m): Reflexos real (+10) vence d20 alto do atacante quando total < totalDef
      cubit.iniciarCombate(
        [ladino, alvoAgil],
        posicoesIniciais: {
          ladino.id: const Posicao2D(1, 3),
          alvoAgil.id: const Posicao2D(2, 3),
        },
        iniciativas: {ladino.id: 20, alvoAgil.id: 10},
      );
      cubit.executarFintar(defensor: alvoAgil, d20Enganacao: 10, d20Reflexos: 10);
      expect(
        cubit.state.filaIniciativa.firstWhere((c) => c.id == alvoAgil.id).estaDesprevenido,
        isFalse,
      );

      // Novo turno: fintar com sucesso aplica desprevenido e proximo ataque consome a condicao
      cubit.proximoTurno();
      cubit.proximoTurno();
      cubit.executarFintar(defensor: alvoAgil, d20Enganacao: 20, d20Reflexos: 1);
      final aposFinta =
          cubit.state.filaIniciativa.firstWhere((c) => c.id == alvoAgil.id);
      expect(aposFinta.estaDesprevenido, isTrue);

      cubit.proximoTurno();
      cubit.proximoTurno();
      cubit.executarAtaque(defensor: aposFinta, arma: _espada);
      final aposAtaque =
          cubit.state.filaIniciativa.firstWhere((c) => c.id == alvoAgil.id);
      expect(aposAtaque.estaDesprevenido, isFalse);
    });

    test('Atropelar e Quebrar bloqueiam alvos fora de alcance sem gastar acoes', () {
      final cubit = CombateCubit();
      addTearDown(cubit.close);
      final h = _heroi(deslocamento: 6.0);
      final i = _inimigo();
      cubit.iniciarCombate(
        [h, i],
        mapa: const GridMapa(largura: 12, altura: 8),
        posicoesIniciais: {
          h.id: const Posicao2D(0, 3),
          i.id: const Posicao2D(8, 3), // 12m > 6m e > 1.5m
        },
        iniciativas: {h.id: 20, i.id: 10},
      );

      cubit.executarAtropelar(defensor: i, d20Atacante: 20, d20Defensor: 1);
      expect(cubit.state.acoesMovimentoRestantes, 1);
      expect(
        cubit.state.filaIniciativa.firstWhere((c) => c.id == i.id).estaCaido,
        isFalse,
      );

      cubit.executarManobraQuebrar(
        defensor: i,
        armaAtacante: _espada,
        nomeItem: 'Escudo',
        defesaItem: 12,
        pvItem: 10,
        rdItem: 2,
        d20Teste: 20,
      );
      expect(cubit.state.acoesPadraoRestantes, 1);
    });
  });
}
