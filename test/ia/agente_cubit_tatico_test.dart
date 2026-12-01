import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/combate/inimigos_treino.dart';
import 'package:t20_creator/domain/entities/combate/monstro.dart';
import 'package:t20_creator/domain/entities/entidade_sessao_lan/sessao_lan_modelos.dart';
import 'package:t20_creator/domain/entities/mestre/modelos_mestre.dart';
import 'package:t20_creator/features/ia/application/cubits/agente_cubit.dart';
import 'package:t20_creator/features/ia/data/builders/contexto_tatico_builder.dart';
import 'package:t20_creator/features/ia/domain/entities/contexto_tatico.dart';
import 'package:t20_creator/features/ia/domain/entities/erro_agente.dart';
import 'package:t20_creator/features/ia/domain/services/tatico_planner.dart';
import 'package:t20_creator/helpers/debug_mock_character.dart';
import 'package:t20_creator/presentation/controllers/combate_controller/combate_cubit.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/ficha_state.dart';
import 'package:t20_creator/presentation/controllers/mestre_controller/mestre_cubit.dart';

void main() {
  group('AgenteCubit<PlanoTaticoTurno> & ContextoTaticoBuilder (Tarefa 1.3)', () {
    const planner = TaticoPlanner();

    test('ciclo ocioso -> proposta -> obsoleta quando o tabuleiro muda na Arena', () async {
      final combate = CombateCubit();
      final heroi = Combatente.doPersonagem(
        DebugMockCharacter.criarPersonagemTeste(id: 'h1'),
      );
      final orc = InimigosTreino.orcGuerreiro;

      combate.iniciarCombate(
        [orc, heroi],
        posicoesIniciais: {
          orc.id: const Posicao2D(1, 3),
          heroi.id: const Posicao2D(3, 3),
        },
        iniciativas: {orc.id: 20, heroi.id: 10},
      );

      final agente = AgenteCubit<PlanoTaticoTurno>();
      expect(agente.state, isA<AgenteOcioso<PlanoTaticoTurno>>());

      final ctxAntes = ContextoTaticoBuilder.deArena(combate.state);
      await agente.gerar(() => planner.sugerirPlanoTurno(ctxAntes));

      expect(agente.state, isA<AgenteComProposta<PlanoTaticoTurno>>());
      final hashAntes = ctxAntes.calcularStateHash();
      expect(agente.validarParaAplicar(hashAntes), isNotNull);

      // Estado do tabuleiro muda antes de clicar em "Aplicar"
      combate.alternarModoMovimento();
      combate.moverCombatente(orc.id, const Posicao2D(2, 3), custo: 1.5);
      final hashDepois =
          ContextoTaticoBuilder.deArena(combate.state).calcularStateHash();

      expect(agente.validarParaAplicar(hashDepois), isNull);
      expect(agente.state, isA<AgenteObsoleta<PlanoTaticoTurno>>());

      agente.descartar();
      expect(agente.state, isA<AgenteOcioso<PlanoTaticoTurno>>());

      await agente.close();
      await combate.close();
    });

    test('ContextoTaticoBuilder.deMestre bloqueia fora de VisaoMestre e funciona em VisaoMestre', () async {
      final mestre = MestreCubit(autoPersistir: false);
      const monstro = Monstro(
        id: 'goblin_1',
        nome: 'Goblin Chefe',
        nd: '1',
        pvMax: 18,
        pmMax: 4,
        defesa: 16,
        iniciativa: 5,
        ataques: [
          AtaqueMonstro(nome: 'Clava', bonusAtaque: 6, dano: '1d6+3'),
        ],
      );
      final mapa = mestre.state.mapaAtual!;
      mestre.salvarConfiguracoesMapaCompleto(
        mapa.copyWith(
          tokens: const [
            TokenNoMapa(
              id: 'tok_goblin',
              nome: 'Goblin Chefe',
              posicao: Posicao2D(2, 2),
              ehHeroi: false,
              pvAtual: 18,
              pvMax: 18,
              defesa: 16,
              monstroId: 'goblin_1',
              monstro: monstro,
            ),
            TokenNoMapa(
              id: 'tok_heroi',
              nome: 'Valeros',
              posicao: Posicao2D(3, 2),
              ehHeroi: true,
              pvAtual: 22,
              pvMax: 22,
              defesa: 17,
            ),
          ],
          tokenTurnoAtualId: 'tok_goblin',
        ),
      );

      // Em VisaoMestre -> sucesso
      final ctxMestre = ContextoTaticoBuilder.deMestre(mestre.state);
      final prop = planner.sugerirPlanoTurno(ctxMestre);
      expect(prop.conteudo.opcoes, isNotEmpty);

      // Em preview de jogador (VisaoMestreComoJogador) -> bloqueado com acessoNegadoPapel
      mestre.alternarVisaoMestreJogador();
      final agente = AgenteCubit<PlanoTaticoTurno>();
      await agente.gerar(
        () => planner.sugerirPlanoTurno(
          ContextoTaticoBuilder.deMestre(mestre.state),
        ),
      );
      expect(agente.state, isA<AgenteErro<PlanoTaticoTurno>>());
      expect(
        (agente.state as AgenteErro<PlanoTaticoTurno>).erro.tipo,
        TipoErroAgente.acessoNegadoPapel,
      );

      await agente.close();
      await mestre.close();
    });

    test('ContextoTaticoBuilder.deSessaoJogadorLan funciona para jogador na LAN sem vazar stats reais do Boss', () {
      final heroi = DebugMockCharacter.criarPersonagemTeste(id: 'heroi_lan');
      final mapaHost = MapaBatalhaMestre(
        id: 'm_lan',
        nome: 'Masmorra',
        largura: 10,
        altura: 8,
        celulasReveladas: {
          const Posicao2D(2, 2),
          const Posicao2D(3, 2),
        },
        tokens: [
          TokenNoMapa(
            id: heroi.id,
            nome: heroi.nome,
            posicao: const Posicao2D(2, 2),
            ehHeroi: true,
            pvAtual: heroi.pvAtual,
            pvMax: heroi.pvTotal,
            defesa: heroi.defesaFinal,
          ),
          const TokenNoMapa(
            id: 'boss_secreto',
            nome: 'Dragão Secreto',
            posicao: Posicao2D(3, 2),
            ehHeroi: false,
            pvAtual: 140,
            pvMax: 200, // ferido
            defesa: 32, // NÃO deve aparecer no contexto do jogador
          ),
        ],
      );

      final snapshotSanitizado = SnapshotMesa.fromJson(
        SnapshotMesa.sanitizadoDeMapa(mapaHost).toJson(),
      );
      final ctxJogador = ContextoTaticoBuilder.deSessaoJogadorLan(
        ficha: FichaState(personagem: heroi),
        snapshot: snapshotSanitizado,
      );

      final bossNoContexto = ctxJogador.combatentes.firstWhere(
        (c) => c.id == 'boss_secreto',
      );
      // Nunca usa a Defesa (32) nem PV real (140/200) do Boss!
      expect(bossNoContexto.defesa, isNot(32));
      expect(bossNoContexto.pvAtual, isNot(140));
      expect(bossNoContexto.pvMax, isNot(200));

      final prop = planner.sugerirPlanoTurno(ctxJogador);
      expect(prop.conteudo.opcoes, isNotEmpty);
    });
  });
}
