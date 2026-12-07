import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/combate/monstro.dart';
import 'package:t20_creator/domain/entities/entidade_sessao_lan/sessao_lan_modelos.dart';
import 'package:t20_creator/domain/entities/equipamento/arma.dart';
import 'package:t20_creator/domain/entities/mestre/modelos_mestre.dart';
import 'package:t20_creator/domain/entities/personagem/classe.dart';
import 'package:t20_creator/domain/entities/personagem/classe_do_personagem.dart';
import 'package:t20_creator/domain/entities/personagem/personagem.dart';
import 'package:t20_creator/domain/repositories/i_personagem_repository.dart';
import 'package:t20_creator/domain/services/sessao_lan/sessao_cliente_lan_service.dart';
import 'package:t20_creator/presentation/controllers/combate_controller/combate_cubit.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/ficha_cubit.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/sessao_jogador_cubit.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/sessao_jogador_state.dart';
import 'package:t20_creator/presentation/screens/arena/arena_screen.dart';
import 'package:t20_creator/presentation/screens/ficha/widgets/mapa_jogador_screen.dart';

Classe _classeGuerreiro() => const Classe(
      idClasse: 'guerreiro',
      nome: 'Guerreiro',
      pvInicial: 20,
      pvPorNivel: 5,
      pmInicial: 3,
      pmPorNivel: 3,
      proficiencias: [],
      periciasFixas: ['Luta'],
      periciasOpcoes: [],
      qtdPericiasEscolha: 0,
      descricaoclasse: 'Guerreiro',
    );

const _espada = Arma(
  key: 'espada',
  nome: 'Espada Longa',
  proficiencia: ProficienciaArma.marcial,
  empunhadura: EmpunhaduraArma.umaMao,
  proposito: PropositoArma.corpoACorpo,
  dano: '1d8',
  tipoDano: TipoDanoArma.corte,
  alcance: '1,5m',
  descricao: 'Espada longa',
);

class _RepoMem implements IPersonagemRepository {
  @override
  Future<void> excluir(String id) async {}
  @override
  Future<Personagem?> obterPorId(String id) async => null;
  @override
  Future<List<Personagem>> obterTodos() async => const [];
  @override
  Future<void> salvar(Personagem p) async {}
}

/// Cliente LAN fake para capturar payloads enviados pela MapaJogadorScreen sem rede real.
class _FakeSessaoClienteLanService extends SessaoClienteLanService {
  final List<Map<String, dynamic>> acoesEnviadas = [];

  @override
  Future<void> enviarAcaoMapa(Map<String, dynamic> acao) async {
    acoesEnviadas.add(Map<String, dynamic>.from(acao));
  }
}

SnapshotMesa _snapshotForaDoTurno({required String heroiId}) => SnapshotMesa(
      mapaId: 'm1',
      nomeMapa: 'Masmorra LAN',
      largura: 10,
      altura: 8,
      tokensVisiveis: [
        TokenNoMapa(
          id: heroiId,
          nome: 'Herói',
          ehHeroi: true,
          posicao: const Posicao2D(2, 2),
          pvAtual: 20,
          pvMax: 35,
          pmAtual: 10,
          pmMax: 10,
          defesa: 16,
          deslocamentoMetros: 9.0,
        ),
        const TokenNoMapa(
          id: 'orc_1',
          nome: 'Orc',
          ehHeroi: false,
          posicao: Posicao2D(3, 2),
          pvAtual: 20,
          pvMax: 20,
          pmAtual: 0,
          pmMax: 0,
          defesa: 14,
          deslocamentoMetros: 9.0,
        ),
      ],
      celulasReveladas: {
        for (int x = 0; x < 10; x++)
          for (int y = 0; y < 8; y++) Posicao2D(x, y),
      },
      // Turno do ORC (fora do turno do jogador!)
      tokenTurnoAtualId: 'orc_1',
      acoesPadraoRestantes: 1,
      acoesMovimentoRestantes: 1,
    );

void main() {
  group('UI Widget Tests — Reações Defensivas (Arena + LAN)', () {
    testWidgets('ArenaScreen exibe AlertDialog de Reação Defensiva e aplica Durão ao tocar no botão', (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final guerreiro = Personagem(
        id: 'h_valeros',
        nome: 'Valeros',
        atributos: Personagem.inicial().atributos,
        classes: [
          ClasseDoPersonagem(classeDefinicao: _classeGuerreiro(), nivel: 3),
        ],
        pvAtual: 30,
        pmAtual: 9,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ArenaScreen(personagemOriginal: guerreiro),
        ),
      );
      await tester.pumpAndSettle();

      // Obtém o CombateCubit criado dentro da ArenaScreen via árvore de contexto
      final ctxInterno = tester.element(find.byType(Scaffold).last);
      final cubit = ctxInterno.read<CombateCubit>();

      final heroiComb = Combatente.doPersonagem(guerreiro);
      final orcComb = CombatenteMonstro.doMonstro(
        const Monstro(
          id: 'o1',
          nome: 'Orc',
          nd: '1',
          pvMax: 25,
          defesa: 14,
          iniciativa: 20,
        ),
        time: TimeCombatente.inimigo,
      );

      cubit.iniciarCombate(
        [orcComb, heroiComb],
        posicoesIniciais: const {
          'o1': Posicao2D(2, 2),
          'h_valeros': Posicao2D(3, 2),
        },
        iniciativas: const {'o1': 20, 'h_valeros': 5},
      );
      await tester.pump();

      final pvAntes = cubit.state.filaIniciativa
          .firstWhere((c) => c.id == 'h_valeros')
          .pvAtual;
      final pmAntes = cubit.state.filaIniciativa
          .firstWhere((c) => c.id == 'h_valeros')
          .pmAtual;

      // Orc ataca com acerto e dano garantidos disparando a janela de reação
      // (tenta até acertar caso role 1 natural no d20)
      for (int i = 0; i < 5 && cubit.state.reacaoPendente == null; i++) {
        cubit.executarAtaque(
          defensor: heroiComb,
          arma: _espada,
          bonusAtaqueExtra: 40,
          bonusDanoExtra: 10,
          ehAtaqueAdicional: i > 0,
          permitirJanelaReacao: true,
        );
      }
      await tester.pumpAndSettle();

      // AlertDialog de Reação Defensiva deve estar visível na tela!
      expect(find.text('Reação Defensiva!'), findsOneWidget);
      expect(find.byKey(const Key('btn_reacao_arena_reacao_durao')), findsOneWidget);
      expect(find.byKey(const Key('btn_reacao_arena_aceitar_dano')), findsOneWidget);

      final danoBruto = cubit.state.reacaoPendente!.danoBruto;

      // Toca no botão de Durão (3 PM)
      await tester.tap(find.byKey(const Key('btn_reacao_arena_reacao_durao')));
      await tester.pumpAndSettle();

      // Diálogo fechou, 3 PM foram descontados e o dano foi reduzido à metade!
      expect(find.text('Reação Defensiva!'), findsNothing);
      final valerosPos = cubit.state.filaIniciativa
          .firstWhere((c) => c.id == 'h_valeros');
      expect(valerosPos.pmAtual, pmAntes - 3);
      expect(valerosPos.pvAtual, pvAntes - (danoBruto ~/ 2));
    });

    testWidgets('MapaJogadorScreen oculta botão Reagir quando personagem não tem reações defensivas', (tester) async {
      final comum = Personagem.inicial().copyWith(
        id: 'h_comum',
        nome: 'Plebeu',
        pvAtual: 20,
        pmAtual: 10,
      );
      final fichaCubit = FichaCubit(
        personagemInicial: comum,
        repository: _RepoMem(),
        debounceDuration: Duration.zero,
      );
      final fakeLan = _FakeSessaoClienteLanService();
      final sessaoCubit = SessaoJogadorCubit(
        clienteService: fakeLan,
        lerFichaState: () => fichaCubit.state,
        autoCarregarPreferencias: false,
        autoPersistirPreferencias: false,
      );
      addTearDown(() async {
        await fichaCubit.close();
        await sessaoCubit.close();
      });

      sessaoCubit.emit(
        SessaoJogadorState(
          estadoConexao: EstadoConexaoJogador.conectado,
          ultimoSnapshot: _snapshotForaDoTurno(heroiId: 'h_comum'),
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

      expect(find.byKey(const Key('btn_vtt_reagir_jogador')), findsNothing);
    });

    testWidgets('MapaJogadorScreen exibe botão Reagir fora do turno, abre modal, reembolsa PV (inclusive Armadura Arcana) e envia pacote LAN', (tester) async {
      final arcanista = Personagem(
        id: 'h_arc',
        nome: 'Talude',
        atributos: Personagem.inicial().atributos,
        classes: [
          ClasseDoPersonagem(classeDefinicao: _classeGuerreiro(), nivel: 3),
        ],
        magiasConhecidas: const ['armadura_arcana', 'campo_de_forca'],
        pvAtual: 5,
        pmAtual: 10,
      );
      final fichaCubit = FichaCubit(
        personagemInicial: arcanista,
        repository: _RepoMem(),
        debounceDuration: Duration.zero,
      );
      final fakeLan = _FakeSessaoClienteLanService();
      final sessaoCubit = SessaoJogadorCubit(
        clienteService: fakeLan,
        lerFichaState: () => fichaCubit.state,
        autoCarregarPreferencias: false,
        autoPersistirPreferencias: false,
      );
      addTearDown(() async {
        await fichaCubit.close();
        await sessaoCubit.close();
      });

      sessaoCubit.emit(
        SessaoJogadorState(
          estadoConexao: EstadoConexaoJogador.conectado,
          ultimoSnapshot: _snapshotForaDoTurno(heroiId: 'h_arc'),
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

      // Botão Reagir visível mesmo no turno do Orc!
      expect(find.byKey(const Key('btn_vtt_reagir_jogador')), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_vtt_reagir_jogador')));
      await tester.pumpAndSettle();

      // Modal aberto com Armadura Arcana, Campo de Força e Durão
      expect(find.text('Reação Defensiva (Fora do Turno)'), findsOneWidget);
      expect(
        find.byKey(const Key('btn_reacao_lan_reacao_armadura_arcana')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('btn_reacao_lan_reacao_campo_de_forca')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('btn_reacao_lan_reacao_durao')),
        findsOneWidget,
      );

      // Informa 10 de dano recebido (+5 duas vezes) e ativa Armadura Arcana (+6 Def, 2 PM)
      await tester.tap(find.byKey(const Key('btn_reacao_lan_dano_mais5')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('btn_reacao_lan_dano_mais5')));
      await tester.pump();
      expect(find.text('10'), findsOneWidget);

      await tester.tap(
        find.byKey(const Key('btn_reacao_lan_reacao_armadura_arcana')),
      );
      await tester.pumpAndSettle();

      // Ficha descontou 2 PM (10 -> 8) e reembolsou +10 PV (5 -> 15)!
      expect(fichaCubit.personagem.pmAtual, 8);
      expect(fichaCubit.personagem.pvAtual, 15);

      // Pacote LAN 'reacao_defensiva' enviado com pvReembolsado: 10 e custoPm: 2
      final acaoReacao = fakeLan.acoesEnviadas
          .where((a) => a['tipo'] == 'reacao_defensiva')
          .firstOrNull;
      expect(acaoReacao, isNotNull);
      expect(acaoReacao!['custoPm'], 2);
      expect(acaoReacao['pvReembolsado'], 10);
      expect(acaoReacao['nomeReacao'], contains('Armadura Arcana'));
    });
  });
}
