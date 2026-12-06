import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/combate/monstro.dart';
import 'package:t20_creator/domain/entities/equipamento/arma.dart';
import 'package:t20_creator/domain/entities/mestre/modelos_mestre.dart';
import 'package:t20_creator/domain/services/combate_services/arena_stats_collector.dart';
import 'package:t20_creator/presentation/controllers/combate_controller/combate_cubit.dart';
import 'package:t20_creator/presentation/controllers/mestre_controller/mestre_cubit.dart';
import 'package:t20_creator/presentation/controllers/mestre_controller/mestre_state.dart';
import 'package:t20_creator/presentation/screens/arena/widgets/arena_ataque_sheet.dart';

Arma _adagaArremessoCurto() => const Arma(
      key: 'adaga',
      nome: 'Adaga',
      descricao: 'Arremesso curto',
      proficiencia: ProficienciaArma.simples,
      proposito: PropositoArma.arremesso,
      empunhadura: EmpunhaduraArma.leve,
      dano: '1d4',
      tipoDano: TipoDanoArma.perfuracao,
      alcance: 'curto',
    );

Arma _espadaLonga() => const Arma(
      key: 'espada_longa',
      nome: 'Espada Longa',
      descricao: 'Corpo a corpo',
      proficiencia: ProficienciaArma.marcial,
      proposito: PropositoArma.corpoACorpo,
      empunhadura: EmpunhaduraArma.umaMao,
      dano: '1d8',
      tipoDano: TipoDanoArma.corte,
    );

Combatente _combatente(String id, TimeCombatente time, {int inic = 10}) =>
    Combatente(
      id: id,
      nome: id,
      time: time,
      pvMax: 30,
      pvAtual: 30,
      pmMax: 5,
      pmAtual: 5,
      defesa: 14,
      deslocamentoMetros: 9.0,
      modIniciativa: inic,
      modLuta: 5,
      modPontaria: 5,
      modPercepcao: 1,
      modForca: 3,
      modDestreza: 2,
      modConstituicao: 2,
    );

void main() {
  group('Alcance de armas e spawn aleatório sem colisão', () {
    test('Arma.alcanceMetros converte corpo a corpo, alongada, curto, medio, longo e metros', () {
      expect(_espadaLonga().alcanceMetros, 1.5);
      expect(
        Arma.calcularAlcanceMetros('', ehCorpoACorpo: true, propriedades: const ['Alongada']),
        3.0,
      );
      expect(_adagaArremessoCurto().alcanceMetros, 9.0);
      expect(Arma.calcularAlcanceMetros('medio', ehCorpoACorpo: false), 30.0);
      expect(Arma.calcularAlcanceMetros('longo', ehCorpoACorpo: false), 90.0);
      expect(Arma.calcularAlcanceMetros('18m', ehCorpoACorpo: false), 18.0);
    });

    test('CombateCubit.executarAtaque bloqueia ataque à distância fora do alcance da arma (curto = 9m)', () {
      final heroi = _combatente('heroi', TimeCombatente.heroi);
      final goblin = _combatente('goblin', TimeCombatente.inimigo);
      final cubit = CombateCubit();
      cubit.iniciarCombate(
        [heroi, goblin],
        iniciativas: const {'heroi': 20, 'goblin': 5},
        mapa: const GridMapa(largura: 14, altura: 8),
        posicoesIniciais: const {
          'heroi': Posicao2D(0, 0),
          'goblin': Posicao2D(10, 0), // 15m > 9m (curto)
        },
      );

      cubit.executarAtaque(defensor: goblin, arma: _adagaArremessoCurto());
      expect(cubit.state.acoesPadraoRestantes, 1); // não consumiu ação
      expect(
        cubit.state.logCombate.last,
        contains('fora de alcance (15.0m > 9.0m)'),
      );

      // Inimigo dentro de 9m (6 quadrados = 9.0m) -> ataque permitido
      cubit.iniciarCombate(
        [heroi, goblin],
        iniciativas: const {'heroi': 20, 'goblin': 5},
        mapa: const GridMapa(largura: 14, altura: 8),
        posicoesIniciais: const {
          'heroi': Posicao2D(0, 0),
          'goblin': Posicao2D(6, 0),
        },
      );
      cubit.executarAtaque(
        defensor: cubit.state.filaIniciativa.firstWhere((c) => c.id == 'goblin'),
        arma: _adagaArremessoCurto(),
      );
      expect(cubit.state.acoesPadraoRestantes, 0);
      cubit.close();
    });

    test('CombateCubit.iniciarCombate posiciona múltiplos inimigos em células aleatórias distintas sem obstáculos', () {
      final heroi = _combatente('heroi', TimeCombatente.heroi);
      final inimigos = [
        for (int i = 0; i < 6; i++)
          _combatente('goblin_$i', TimeCombatente.inimigo),
      ];
      final cubit = CombateCubit();
      cubit.iniciarCombate(
        [heroi, ...inimigos],
        random: Random(42),
      );

      final posInimigos = inimigos
          .map((e) => cubit.state.posicoesCombatentes[e.id]!)
          .toList();
      // Nenhum inimigo na mesma célula
      expect(posInimigos.toSet().length, 6);
      // Nenhum em obstáculo
      for (final pos in posInimigos) {
        expect(
          cubit.state.mapaGrid.obterTerreno(pos),
          isNot(TipoTerreno.obstaculo),
        );
      }
      cubit.close();
    });

    testWidgets('ArenaAtaqueSheet bloqueia botão de ataque quando alvo está fora do alcance', (tester) async {
      final heroi = _combatente('heroi', TimeCombatente.heroi);
      final goblin = _combatente('goblin', TimeCombatente.inimigo);
      final cubit = CombateCubit();
      addTearDown(cubit.close);
      cubit.iniciarCombate(
        [heroi, goblin],
        iniciativas: const {'heroi': 20, 'goblin': 5},
        posicoesIniciais: const {
          'heroi': Posicao2D(0, 0),
          'goblin': Posicao2D(5, 0), // 7,5m > 1,5m da Espada Longa
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ArenaAtaqueSheet(
              heroi: heroi,
              inimigos: [goblin],
              arma: _espadaLonga(),
              efeitosAtivos: const [],
              cubit: cubit,
              stats: ArenaStatsCollector(),
            ),
          ),
        ),
      );

      expect(
        find.byKey(const Key('aviso_alvo_fora_alcance_ataque')),
        findsOneWidget,
      );
      final btn = tester.widget<ElevatedButton>(
        find.ancestor(
          of: find.byIcon(Icons.casino),
          matching: find.byWidgetPredicate((w) => w is ElevatedButton),
        ),
      );
      expect(btn.onPressed, isNull);
    });

    test('MestreCubit valida alcance de ataque à distância e evita sobreposição no spawn de ameaças', () {
      final mapa = MapaBatalhaMestre(
        id: 'm1',
        nome: 'Campo',
        largura: 14,
        altura: 10,
        tokens: const [
          TokenNoMapa(
            id: 'h1',
            nome: 'Valeros',
            ehHeroi: true,
            posicao: Posicao2D(0, 0),
            pvAtual: 30,
            pvMax: 30,
            pmAtual: 5,
            pmMax: 5,
            defesa: 16,
            deslocamentoMetros: 9.0,
          ),
          TokenNoMapa(
            id: 'g1',
            nome: 'Goblin Arqueiro',
            ehHeroi: false,
            posicao: Posicao2D(10, 0), // 15m do herói
            pvAtual: 12,
            pvMax: 12,
            pmAtual: 0,
            pmMax: 0,
            defesa: 14,
            deslocamentoMetros: 9.0,
          ),
        ],
      );
      final aventura = AventuraMestre(id: 'a1', nome: 'Av', mapas: [mapa]);
      final campanha = CampanhaMestre(id: 'c1', nome: 'Camp', aventuras: [aventura]);
      final mestre = MestreCubit();
      mestre.emit(
        MestreState(
          campanhas: [campanha],
          campanhaSelecionadaId: 'c1',
          aventuraSelecionadaId: 'a1',
          mapaSelecionadoId: 'm1',
        ),
      );

      final msg = mestre.executarAtaqueMonstroNoMapa(
        atacanteId: 'g1',
        alvoId: 'h1',
        ataque: const AtaqueMonstro(
          nome: 'Arco Curto',
          bonusAtaque: 4,
          dano: '1d6',
          alcance: 'curto', // 9m
        ),
      );
      expect(msg, contains('fora de alcance'));

      const goblinProto = Monstro(
        id: 'goblin',
        nome: 'Goblin',
        nd: '1/2',
        pvMax: 10,
        defesa: 13,
        iniciativa: 2,
        fortitude: 1,
        reflexos: 3,
        vontade: 0,
        modForca: 0,
        modDestreza: 2,
        modConstituicao: 1,
      );
      mestre.adicionarAmeacaNoMapa(goblinProto, quantidade: 5);
      final posTokens = mestre.state.mapaAtual!.tokens
          .map((t) => t.posicao)
          .toList();
      expect(posTokens.toSet().length, posTokens.length);
      mestre.close();
    });
  });
}
