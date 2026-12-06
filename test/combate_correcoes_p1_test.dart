import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/estado_vida_combatente.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/combate/monstro.dart';
import 'package:t20_creator/domain/entities/entidade_sessao_lan/sessao_lan_modelos.dart';
import 'package:t20_creator/domain/entities/equipamento/arma.dart';
import 'package:t20_creator/domain/entities/mestre/modelos_mestre.dart';
import 'package:t20_creator/domain/services/combate_services/dice_roll_service.dart';
import 'package:t20_creator/domain/services/data_services/call_ameacas.dart';
import 'package:t20_creator/domain/services/sessao_lan/sessao_cliente_lan_service.dart';
import 'package:t20_creator/helpers/debug_mock_character.dart';
import 'package:t20_creator/presentation/controllers/combate_controller/combate_cubit.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/ficha_cubit.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/sessao_jogador_cubit.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/sessao_jogador_state.dart';
import 'package:t20_creator/presentation/controllers/mestre_controller/mestre_cubit.dart';
import 'package:t20_creator/presentation/controllers/mestre_controller/mestre_state.dart';
import 'package:t20_creator/presentation/screens/ficha/widgets/mapa_jogador_screen.dart';

class _SeqRandom implements Random {
  final List<int> _vals;
  int _idx = 0;

  _SeqRandom(this._vals);

  @override
  int nextInt(int max) {
    final v = _vals[_idx < _vals.length ? _idx++ : _vals.length - 1];
    return v.clamp(0, max - 1);
  }

  @override
  bool nextBool() => false;

  @override
  double nextDouble() => 0.5;
}

Combatente _c(
  String id,
  String nome, {
  TimeCombatente time = TimeCombatente.heroi,
  EstadoVidaCombatente estadoVida = EstadoVidaCombatente.ativo,
  int pvAtual = 20,
  List<CondicaoCombatente> condicoes = const [],
}) =>
    Combatente(
      id: id,
      nome: nome,
      time: time,
      estadoVida: estadoVida,
      pvMax: 20,
      pvAtual: pvAtual,
      pmMax: 5,
      pmAtual: 5,
      defesa: 14,
      deslocamentoMetros: 9.0,
      modIniciativa: 2,
      modLuta: 4,
      modPontaria: 2,
      modPercepcao: 1,
      modForca: 2,
      modDestreza: 2,
      modConstituicao: 1,
      condicoesAtivas: condicoes,
    );

MestreCubit _criarMestreLanComTokens(
  List<TokenNoMapa> tokens, {
  String racaHeroi = 'humano',
  String classeResumoHeroi = 'Guerreiro 3',
  String? tokenTurnoAtualId = 'h1',
}) {
  final mapa = MapaBatalhaMestre(
    id: 'm1',
    nome: 'Sala',
    largura: 14,
    altura: 10,
    tokens: tokens,
    tokenTurnoAtualId: tokenTurnoAtualId,
    acoesPadraoRestantes: 1,
    acoesMovimentoRestantes: 1,
    celulasReveladas: {
      for (int x = 0; x < 14; x++)
        for (int y = 0; y < 10; y++) Posicao2D(x, y),
    },
  );
  final sessao = SessaoJogo(
    id: 's1',
    numero: 1,
    titulo: 'Mesa LAN',
    elenco: [
      ElencoSessaoEntry(
        characterId: 'h1',
        nomePersonagem: 'Valeros',
        nomeJogador: 'Joao',
        classeResumo: classeResumoHeroi,
        pvAtual: 40,
        pvMax: 40,
        pmAtual: 10,
        pmMax: 10,
        defesa: 16,
        deslocamentoMetros: 9.0,
        statusRevisao: StatusRevisaoFicha.aprovada,
        iconeRaca: racaHeroi,
      ),
    ],
  );
  final aventura = AventuraMestre(
    id: 'a1',
    nome: 'Av',
    mapas: [mapa],
    sessoes: [sessao],
  );
  final campanha = CampanhaMestre(
    id: 'c1',
    nome: 'Camp',
    aventuras: [aventura],
  );
  final mestre = MestreCubit(autoPersistir: false);
  mestre.emit(
    MestreState(
      campanhas: [campanha],
      campanhaSelecionadaId: 'c1',
      aventuraSelecionadaId: 'a1',
      mapaSelecionadoId: 'm1',
      sessaoSelecionadaId: 's1',
    ),
  );
  return mestre;
}

void main() {
  group('P1.1 - Multiplos surpreendidos e mortos/inconscientes no turno', () {
    test('pula 2 surpreendidos consecutivos na 1a rodada e remove surpresa na 2a', () {
      final cubit = CombateCubit();
      addTearDown(cubit.close);
      final h = _c('h1', 'Heroi');
      final g1 = _c(
        'g1',
        'Goblin 1',
        time: TimeCombatente.inimigo,
        condicoes: const [CondicaoCombatente.surpreendido],
      );
      final g2 = _c(
        'g2',
        'Goblin 2',
        time: TimeCombatente.inimigo,
        condicoes: const [CondicaoCombatente.surpreendido],
      );

      cubit.iniciarCombate(
        [h, g1, g2],
        iniciativas: const {'h1': 20, 'g1': 15, 'g2': 10},
      );
      expect(cubit.state.combatenteAtual?.id, 'h1');
      expect(cubit.state.rodadaAtual, 1);

      // Ambos os goblins surpreendidos devem ser pulados -> vai direto pra Rodada 2, Heroi!
      cubit.proximoTurno();
      expect(cubit.state.rodadaAtual, 2);
      expect(cubit.state.combatenteAtual?.id, 'h1');
      expect(
        cubit.state.filaIniciativa.any((c) => c.ehSurpreendido),
        isFalse,
      );
    });

    test('iniciarCombate pula surpreendido no topo da iniciativa da 1a rodada', () {
      final cubit = CombateCubit();
      addTearDown(cubit.close);
      final gSurp = _c(
        'g1',
        'Goblin Surpreso',
        time: TimeCombatente.inimigo,
        condicoes: const [CondicaoCombatente.surpreendido],
      );
      final h = _c('h1', 'Heroi');

      cubit.iniciarCombate(
        [gSurp, h],
        iniciativas: const {'g1': 25, 'h1': 10},
      );
      expect(cubit.state.rodadaAtual, 1);
      expect(cubit.state.combatenteAtual?.id, 'h1');
    });

    test('mortos e inconscientes estabilizados sao pulados automaticamente em proximoTurno', () {
      final cubit = CombateCubit();
      addTearDown(cubit.close);
      final h1 = _c('h1', 'Heroi 1');
      final gMorto = _c(
        'g1',
        'Goblin Morto',
        time: TimeCombatente.inimigo,
        estadoVida: EstadoVidaCombatente.morto,
        pvAtual: -15,
      );
      final gInconsc = _c(
        'g2',
        'Goblin Estabilizado',
        time: TimeCombatente.inimigo,
        estadoVida: EstadoVidaCombatente.estabilizado,
        pvAtual: 0,
      );
      final gVivo = _c('g3', 'Goblin Vivo', time: TimeCombatente.inimigo);

      cubit.iniciarCombate(
        [h1, gMorto, gInconsc, gVivo],
        iniciativas: const {'h1': 20, 'g1': 15, 'g2': 12, 'g3': 8},
      );
      expect(cubit.state.combatenteAtual?.id, 'h1');

      cubit.proximoTurno();
      expect(cubit.state.combatenteAtual?.id, 'g3');
      expect(cubit.state.acoesPadraoRestantes, 1);
    });
  });

  group('P1.2 - atrasarIniciativa preserva ponteiro do turno', () {
    test('atrasar iniciativa passa turno para proximo da fila sem pular nem duplicar', () {
      final cubit = CombateCubit();
      addTearDown(cubit.close);
      final a = _c('a', 'A');
      final b = _c('b', 'B');
      final c = _c('c', 'C', time: TimeCombatente.inimigo);

      cubit.iniciarCombate(
        [a, b, c],
        iniciativas: const {'a': 20, 'b': 15, 'c': 10},
      );
      expect(cubit.state.combatenteAtual?.id, 'a');

      // A atrasa de 20 para 12 -> fila vira [B(15), A(12), C(10)], vez imediata de B
      cubit.atrasarIniciativa(12);
      expect(cubit.state.filaIniciativa.map((x) => x.id).toList(), ['b', 'a', 'c']);
      expect(cubit.state.combatenteAtual?.id, 'b');
      expect(cubit.state.acoesPadraoRestantes, 1);

      // Próximo turno -> A(12) age agora!
      cubit.proximoTurno();
      expect(cubit.state.combatenteAtual?.id, 'a');

      // Próximo turno -> C(10) age!
      cubit.proximoTurno();
      expect(cubit.state.combatenteAtual?.id, 'c');

      // Subir iniciativa de C para 25 mantém ponteiro em C (índice 0)
      cubit.atrasarIniciativa(25);
      expect(cubit.state.filaIniciativa.map((x) => x.id).toList(), ['c', 'b', 'a']);
      expect(cubit.state.indiceTurnoAtual, 0);
      expect(cubit.state.combatenteAtual?.id, 'c');
    });
  });

  group('P1.3 - LAN bloqueia alcance de arma e magia automaticamente antes de gastar PM', () {
    test('MestreCubit rejeita lancar_magia fora de alcance sem gastar PM ou acao', () {
      final mestre = _criarMestreLanComTokens(const [
        TokenNoMapa(
          id: 'h1',
          nome: 'Valeros',
          ehHeroi: true,
          posicao: Posicao2D(0, 0),
          pvAtual: 40,
          pvMax: 40,
          pmAtual: 10,
          pmMax: 10,
          defesa: 16,
          deslocamentoMetros: 9.0,
        ),
        TokenNoMapa(
          id: 'g1',
          nome: 'Goblin',
          ehHeroi: false,
          posicao: Posicao2D(10, 0), // 15m > 9m (alcance curto)
          pvAtual: 20,
          pvMax: 20,
          pmAtual: 0,
          pmMax: 0,
          defesa: 14,
          deslocamentoMetros: 9.0,
        ),
      ]);
      addTearDown(mestre.close);

      mestre.aplicarAcaoMapaJogadorLan({
        'tipo': 'lancar_magia',
        'characterId': 'h1',
        'commandId': 'cmd_magia_1',
        'magiaNome': 'Seta Infalível de Talude',
        'custoPm': 3,
        'expressaoDados': '2d4+2',
        'valorRolado': 8,
        'ehCura': false,
        'alvosIds': ['g1'],
        'aplicarAutomatico': true,
        'alcanceMetros': 9.0,
        'pontoAlvoX': 10,
        'pontoAlvoY': 0,
      });

      final mapa = mestre.state.mapaAtual!;
      expect(mapa.acoesPadraoRestantes, 1);
      expect(mapa.tokens.firstWhere((t) => t.id == 'h1').pmAtual, 10);
      expect(mapa.tokens.firstWhere((t) => t.id == 'g1').pvAtual, 20);
      expect(mapa.logCombateRecente.last, contains('fora de alcance'));
    });

    testWidgets('MapaJogadorScreen desabilita ataque de arma fora de alcance sem gastar PM de hooks', (tester) async {
      const espada = Arma(
        key: 'espada_longa',
        nome: 'Espada Longa',
        descricao: 'Lâmina',
        proficiencia: ProficienciaArma.marcial,
        proposito: PropositoArma.corpoACorpo,
        empunhadura: EmpunhaduraArma.umaMao,
        dano: '1d8',
        tipoDano: TipoDanoArma.corte,
      );
      final personagem = DebugMockCharacter.criarPersonagemTeste(id: 'h1')
          .copyWith(
            armas: const [espada],
            pvAtual: 30,
            pmAtual: 10,
            togglesCombateAtivos: const {'ataque_especial'},
          );
      final fichaCubit = FichaCubit(
        personagemInicial: personagem,
        debounceDuration: Duration.zero,
      );
      final sessaoCubit = SessaoJogadorCubit(
        clienteService: SessaoClienteLanService(),
        lerFichaState: () => fichaCubit.state,
        autoCarregarPreferencias: false,
        autoPersistirPreferencias: false,
      );
      addTearDown(() async {
        await fichaCubit.close();
        await sessaoCubit.close();
      });

      final snap = SnapshotMesa(
        mapaId: 'm1',
        nomeMapa: 'Arena LAN',
        largura: 12,
        altura: 8,
        tokensVisiveis: const [
          TokenNoMapa(
            id: 'h1',
            nome: 'Valeros',
            ehHeroi: true,
            posicao: Posicao2D(0, 0),
            pvAtual: 30,
            pvMax: 30,
            pmAtual: 10,
            pmMax: 10,
            defesa: 16,
            deslocamentoMetros: 9.0,
          ),
          TokenNoMapa(
            id: 'g1',
            nome: 'Goblin Longe',
            ehHeroi: false,
            posicao: Posicao2D(6, 0), // 9m > 1.5m
            pvAtual: 15,
            pvMax: 15,
            pmAtual: 0,
            pmMax: 0,
            defesa: 13,
            deslocamentoMetros: 9.0,
          ),
        ],
        celulasReveladas: {
          for (int x = 0; x < 12; x++)
            for (int y = 0; y < 8; y++) Posicao2D(x, y),
        },
        tokenTurnoAtualId: 'h1',
        acoesPadraoRestantes: 1,
        acoesMovimentoRestantes: 1,
      );
      sessaoCubit.emit(
        SessaoJogadorState(
          estadoConexao: EstadoConexaoJogador.conectado,
          ultimoSnapshot: snap,
        ),
      );

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<FichaCubit>.value(value: fichaCubit),
            BlocProvider<SessaoJogadorCubit>.value(value: sessaoCubit),
          ],
          child: const MaterialApp(home: MapaJogadorScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Abre painel de ataques e seleciona o alvo distante
      await tester.tap(find.byKey(const Key('btn_vtt_ataques_jogador')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chip_vtt_alvo_g1')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('aviso_vtt_fora_alcance_espada_longa_0')),
        findsOneWidget,
      );
      final btnAtacar = tester.widget<FilledButton>(
        find.byKey(const Key('btn_vtt_atacar_espada_longa_0')),
      );
      expect(btnAtacar.onPressed, isNull);
      // PM e toggles intactos!
      expect(fichaCubit.personagem.pmAtual, 10);
      expect(fichaCubit.personagem.togglesCombateAtivos, contains('ataque_especial'));
    });
  });

  group('P1.4 - Imunidade a critico na LAN e no Modo Mestre', () {
    test('DiceRollService.rolarDano calcula totalSemCritico corretamente', () {
      // 1d8 x3 + 4: rola dados [6, 5, 7] -> total = 6+5+7+4 = 22, semCritico = 6+4 = 10
      final dice = DiceRollService(random: _SeqRandom([5, 4, 6]));
      final res = dice.rolarDano(
        expressaoDano: '1d8',
        bonusExtra: 4,
        ehCritico: true,
        multiplicadorCritico: 3,
      );
      expect(res.total, 22);
      expect(res.totalSemCritico, 10);
    });

    test('MestreCubit ignora dano critico da LAN em monstro imune a critico', () {
      const golem = Monstro(
        id: 'golem_ferro_teste',
        nome: 'Golem de Ferro',
        imunidadesEfeitos: ['acerto critico'],
        nd: '5',
        pvMax: 100,
        defesa: 12,
        iniciativa: 1,
        fortitude: 8,
        reflexos: 2,
        vontade: 4,
        modForca: 6,
        modDestreza: 0,
        modConstituicao: 5,
      );
      BancoDeAmeacas.carregarParaTestes(monstros: const [golem]);
      addTearDown(BancoDeAmeacas.resetar);

      final mestre = _criarMestreLanComTokens([
        const TokenNoMapa(
          id: 'h1',
          nome: 'Valeros',
          ehHeroi: true,
          posicao: Posicao2D(1, 1),
          pvAtual: 40,
          pvMax: 40,
          pmAtual: 10,
          pmMax: 10,
          defesa: 16,
          deslocamentoMetros: 9.0,
        ),
        TokenNoMapa(
          id: 'm_imune',
          nome: golem.nome,
          ehHeroi: false,
          monstroId: golem.id,
          posicao: Posicao2D(2, 1), // 1.5m (adjacente)
          pvAtual: 100,
          pvMax: 100,
          pmAtual: 0,
          pmMax: 0,
          defesa: 12,
          deslocamentoMetros: 9.0,
        ),
      ]);
      addTearDown(mestre.close);

      mestre.aplicarAcaoMapaJogadorLan({
        'tipo': 'ataque_arma',
        'characterId': 'h1',
        'commandId': 'cmd_crit_1',
        'armaNome': 'Espada Longa',
        'd20': 20,
        'totalAtaque': 28,
        'critico': true,
        'expressaoDano': '1d8+4',
        'valorDano': 30, // dano crítico enviado pelo cliente
        'valorDanoNormal': 12, // dano normal sem multiplicador
        'alvosIds': ['m_imune'],
        'ehCorpoACorpo': true,
        'alcanceMetros': 1.5,
      });

      final alvoPos = mestre.state.mapaAtual!.tokens.firstWhere(
        (t) => t.id == 'm_imune',
      );
      expect(alvoPos.pvAtual, 88); // 100 - 12 (não 100 - 30)
      expect(
        mestre.state.mapaAtual!.logCombateRecente.last,
        contains('Imune a Crítico'),
      );
    });

    test('executarAtaqueMonstroNoMapa ignora critico contra heroi Golem', () {
      final mestre = _criarMestreLanComTokens(
        const [
          TokenNoMapa(
            id: 'm1',
            nome: 'Orc',
            ehHeroi: false,
            posicao: Posicao2D(1, 1),
            pvAtual: 30,
            pvMax: 30,
            pmAtual: 0,
            pmMax: 0,
            defesa: 14,
            deslocamentoMetros: 9.0,
          ),
          TokenNoMapa(
            id: 'h1',
            nome: 'Golem Tank',
            ehHeroi: true,
            posicao: Posicao2D(2, 1),
            pvAtual: 50,
            pvMax: 50,
            pmAtual: 10,
            pmMax: 10,
            defesa: 15,
            deslocamentoMetros: 9.0,
          ),
        ],
        racaHeroi: 'golem',
        classeResumoHeroi: 'Golem Guerreiro 3',
        tokenTurnoAtualId: 'm1',
      );
      addTearDown(mestre.close);

      // nextInt(20)=19 -> d20=20 (nat 20!); nextInt(8)=4 -> d8=5 + 3 = 8 (sem multiplicar x3!)
      final msg = mestre.executarAtaqueMonstroNoMapa(
        atacanteId: 'm1',
        alvoId: 'h1',
        ataque: const AtaqueMonstro(
          nome: 'Machado',
          bonusAtaque: 8,
          dano: '1d8+3',
          margemAmeaca: 20,
          multiplicadorCritico: 3,
        ),
        random: _SeqRandom([19, 4]),
      );

      final golemPos = mestre.state.mapaAtual!.tokens.firstWhere(
        (t) => t.id == 'h1',
      );
      expect(golemPos.pvAtual, 42); // 50 - 8 (não 50 - 18)
      expect(msg, isNot(contains('CRÍTICO')));
    });
  });
}
