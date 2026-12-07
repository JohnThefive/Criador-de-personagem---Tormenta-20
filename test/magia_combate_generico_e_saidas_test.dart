import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/efeito_ativo_combate.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/combate/monstro.dart';
import 'package:t20_creator/domain/entities/habilidades/modelos_habilidade_duracao.dart';
import 'package:t20_creator/domain/entities/magia/magia.dart';
import 'package:t20_creator/domain/entities/mestre/modelos_mestre.dart';
import 'package:t20_creator/domain/entities/personagem/classe.dart';
import 'package:t20_creator/domain/entities/personagem/classe_do_personagem.dart';
import 'package:t20_creator/domain/entities/personagem/personagem.dart';
import 'package:t20_creator/domain/repositories/i_personagem_repository.dart';
import 'package:t20_creator/domain/services/combate_services/calcular_stats_combatente.dart';
import 'package:t20_creator/domain/services/combate_services/classificador_magia_combate.dart';
import 'package:t20_creator/domain/services/combate_services/dice_roll_service.dart';
import 'package:t20_creator/domain/services/sessao_lan/sessao_loopback_transport.dart';
import 'package:t20_creator/presentation/controllers/combate_controller/combate_cubit.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/ficha_cubit.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/sessao_jogador_cubit.dart';
import 'package:t20_creator/presentation/controllers/mestre_controller/mestre_cubit.dart';
import 'package:t20_creator/presentation/screens/arena/arena_screen.dart';
import 'package:t20_creator/presentation/screens/arena/widgets/arena_magia_sheet.dart';
import 'package:t20_creator/presentation/screens/mestre/mestre_painel_screen.dart';

class _RepoMemoriaTeste implements IPersonagemRepository {
  @override
  Future<void> excluir(String id) async {}
  @override
  Future<Personagem?> obterPorId(String id) async => null;
  @override
  Future<List<Personagem>> obterTodos() async => const [];
  @override
  Future<void> salvar(Personagem p) async {}
}

void main() {
  const armaduraArcana = Magia(
    id: 'armadura_arcana',
    nome: 'Armadura Arcana',
    tipo: 'arcana',
    circulo: 1,
    escola: 'abjuracao',
    execucao: ExecucaoMagia(tipo: 'padrao'),
    alcance: AlcanceMagia(tipo: 'pessoal'),
    efeito: EfeitoMagia(tipo: 'alvo', descricao: 'você'),
    duracao: DuracaoMagia(tipo: 'cena'),
    descricao:
        'Esta magia cria uma película protetora invisível, mas tangível, fornecendo +4 na Defesa.',
    aprimoramentos: [],
  );

  const curarFerimentos = Magia(
    id: 'curar_ferimentos',
    nome: 'Curar Ferimentos',
    tipo: 'divina',
    circulo: 1,
    escola: 'evocacao',
    execucao: ExecucaoMagia(tipo: 'padrao'),
    alcance: AlcanceMagia(tipo: 'toque'),
    efeito: EfeitoMagia(tipo: 'alvo', descricao: '1 criatura'),
    duracao: DuracaoMagia(tipo: 'instantanea'),
    descricao: 'Você canaliza energia positiva que cura 2d8+2 pontos de vida.',
    aprimoramentos: [],
  );

  const conjurarMonstro = Magia(
    id: 'conjurar_monstro',
    nome: 'Conjurar Monstro',
    tipo: 'arcana',
    circulo: 1,
    escola: 'convocacao',
    execucao: ExecucaoMagia(tipo: 'completa'),
    alcance: AlcanceMagia(tipo: 'curto'),
    efeito: EfeitoMagia(tipo: 'efeito', descricao: '1 criatura conjurada'),
    duracao: DuracaoMagia(tipo: 'sustentada'),
    descricao: 'Você conjura um monstro que ataca seus inimigos.',
    aprimoramentos: [],
  );

  const teletransporte = Magia(
    id: 'teletransporte',
    nome: 'Teletransporte',
    tipo: 'arcana',
    circulo: 3,
    escola: 'convocacao',
    execucao: ExecucaoMagia(tipo: 'padrao'),
    alcance: AlcanceMagia(tipo: 'toque'),
    efeito: EfeitoMagia(tipo: 'alvo', descricao: 'até 5 criaturas'),
    duracao: DuracaoMagia(tipo: 'instantanea'),
    descricao: 'Você transporta os alvos para um local conhecido.',
    aprimoramentos: [],
  );

  group('ClassificadorMagiaCombate', () {
    test('classifica Armadura Arcana como buff pessoal +4 Defesa (sem bug de arma)', () {
      final sug = ClassificadorMagiaCombate.analisar(armaduraArcana);
      expect(sug.modoInicial, equals(ModoAplicacaoMagia.efeitoStat));
      expect(sug.ehPessoalSemArea, isTrue);
      expect(sug.duracaoTipo, equals(TipoDuracao.cena));
      expect(
        sug.modificadoresSugeridos,
        contains(const ModificadorStatEfeito(alvo: AlvoStatEfeito.defesa, valor: 4)),
      );
      expect(
        sug.modificadoresSugeridos.any((m) => m.alvo == AlvoStatEfeito.ataque),
        isFalse,
      );
    });

    test('classifica Curar Ferimentos, Conjurar Monstro, Teletransporte e buffs de atributos', () {
      final cura = ClassificadorMagiaCombate.analisar(curarFerimentos);
      expect(cura.modoInicial, equals(ModoAplicacaoMagia.danoOuCura));
      expect(cura.ehCura, isTrue);

      final inv = ClassificadorMagiaCombate.analisar(conjurarMonstro);
      expect(inv.modoInicial, equals(ModoAplicacaoMagia.invocacaoOuArea));

      final util = ClassificadorMagiaCombate.analisar(teletransporte);
      expect(util.modoInicial, equals(ModoAplicacaoMagia.utilidadeLog));

      final mods = ClassificadorMagiaCombate.extrairModificadoresDaDescricao(
        'O alvo recebe +2 em Carisma e +3 em Fortitude pela cena.',
      );
      expect(
        mods,
        containsAll([
          const ModificadorStatEfeito(alvo: AlvoStatEfeito.carisma, valor: 2),
          const ModificadorStatEfeito(alvo: AlvoStatEfeito.fortitude, valor: 3),
        ]),
      );
    });
  });

  group('ArenaMagiaSheet — fluxo genérico de magias', () {
    testWidgets('Armadura Arcana aplica +4 Defesa em si mesmo sem exigir grid ou ataque', (tester) async {
      final ficha = Personagem.inicial().copyWith(
        id: 'p_arcanista',
        nome: 'Talude',
        pvAtual: 20,
        pmAtual: 13,
      );
      final heroi = Combatente.doPersonagem(ficha);
      final orc = CombatenteMonstro.doMonstro(
        const Monstro(
          id: 'orc_1',
          nome: 'Orc',
          nd: '1',
          pvMax: 30,
          defesa: 14,
          iniciativa: 5,
        ),
        time: TimeCombatente.inimigo,
      );

      final cubit = CombateCubit();
      addTearDown(cubit.close);
      cubit.iniciarCombate(
        [heroi, orc],
        posicoesIniciais: {
          heroi.id: const Posicao2D(1, 3),
          orc.id: const Posicao2D(8, 3),
        },
        iniciativas: {heroi.id: 20, orc.id: 5},
      );

      final defesaAntes = CalcularStatsCombatente.calcular(
        heroi,
        cubit.state.efeitosAtivos,
      ).defesa;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ArenaMagiaSheet(
              heroi: heroi,
              todos: [heroi, orc],
              cubit: cubit,
              magiasConhecidasOverride: const [armaduraArcana],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Armadura Arcana'));
      await tester.pumpAndSettle();

      // Mostra alvo pessoal limpo e NÃO exibe erro de linha de efeito
      expect(find.text('Alvo: Talude (Pessoal)'), findsOneWidget);
      expect(find.text('+4'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_ativar_efeito_magia')));
      await tester.pumpAndSettle();

      final heroiPos = cubit.state.filaIniciativa.firstWhere((c) => c.id == heroi.id);
      expect(heroiPos.pmAtual, equals(12));
      expect(cubit.state.efeitosAtivos, hasLength(1));

      final defesaDepois = CalcularStatsCombatente.calcular(
        heroiPos,
        cubit.state.efeitosAtivos,
      ).defesa;
      expect(defesaDepois, equals(defesaAntes + 4));
    });

    test('buff aplicado em aliado desconta PM do conjurador e não do aliado', () {
      final fichaMago = Personagem.inicial().copyWith(
        id: 'mago',
        nome: 'Mago',
        pmAtual: 10,
      );
      final fichaGuerreiro = Personagem.inicial().copyWith(
        id: 'guerreiro',
        nome: 'Guerreiro',
        pmAtual: 4,
      );
      final mago = Combatente.doPersonagem(fichaMago);
      final guerreiro = Combatente.doPersonagem(fichaGuerreiro);

      final cubit = CombateCubit();
      addTearDown(cubit.close);
      cubit.iniciarCombate(
        [mago, guerreiro],
        iniciativas: {mago.id: 20, guerreiro.id: 10},
      );

      cubit.adicionarEfeitoAtivo(
        const EfeitoAtivoCombate(
          id: 'ef_carisma',
          nome: 'Esplendor da Águia',
          descricaoEfeito: '+2 CAR',
          combatenteId: 'guerreiro',
          conjuradorId: 'mago',
          modificadores: [
            ModificadorStatEfeito(alvo: AlvoStatEfeito.carisma, valor: 2),
          ],
        ),
        custoPm: 3,
      );

      final magoPos = cubit.state.filaIniciativa.firstWhere((c) => c.id == 'mago');
      final guerPos = cubit.state.filaIniciativa.firstWhere((c) => c.id == 'guerreiro');
      expect(magoPos.pmAtual, equals(7));
      expect(guerPos.pmAtual, equals(4));
      expect(cubit.state.efeitosAtivos.single.combatenteId, equals('guerreiro'));
    });

    testWidgets('Curar Ferimentos recupera PV de aliado selecionado', (tester) async {
      final fichaClerigo = Personagem.inicial().copyWith(
        id: 'clerigo',
        nome: 'Clérigo',
        pvAtual: 20,
        pmAtual: 10,
      );
      final clerigo = Combatente.doPersonagem(fichaClerigo);
      final aliado = CombatenteMonstro.doMonstro(
        const Monstro(
          id: 'aliado',
          nome: 'Paladino',
          nd: '1',
          pvMax: 30,
          defesa: 16,
          iniciativa: 10,
        ),
        time: TimeCombatente.heroi,
      ).copyWith(pvAtual: 5);

      final cubit = CombateCubit();
      addTearDown(cubit.close);
      cubit.iniciarCombate(
        [clerigo, aliado],
        posicoesIniciais: {
          clerigo.id: const Posicao2D(2, 2),
          aliado.id: const Posicao2D(3, 2),
        },
        iniciativas: {clerigo.id: 20, aliado.id: 10},
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ArenaMagiaSheet(
              heroi: clerigo,
              todos: [clerigo, aliado],
              cubit: cubit,
              diceRollService: DiceRollService(random: Random(7)),
              magiasConhecidasOverride: const [curarFerimentos],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Curar Ferimentos'));
      await tester.pumpAndSettle();

      // Seleciona o aliado e desmarca a si mesmo
      await tester.tap(find.byKey(const Key('chip_alvo_magia_aliado')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chip_alvo_magia_clerigo')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn_rolar_magia_total')));
      await tester.pumpAndSettle();

      final aliadoPos = cubit.state.filaIniciativa.firstWhere((c) => c.id == 'aliado');
      expect(aliadoPos.pvAtual, greaterThan(5));
    });
  });

  group('MestreCubit — paridade LAN (efeito, invocação, utilidade)', () {
    test('aplica buff (Armadura Arcana), invocação (Conjurar Monstro) e utilidade na LAN', () async {
      final transport = SessaoLoopbackTransport();
      addTearDown(transport.dispose);

      final cubit = MestreCubit(
        autoPersistir: false,
        sessaoHostService: transport.host,
      );
      addTearDown(cubit.close);
      cubit.alternarServidorLan();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      const charId = 'heroi_lan';
      const classeArc = Classe(
        idClasse: 'arcanista',
        nome: 'Arcanista',
        pvInicial: 8,
        pvPorNivel: 2,
        pmInicial: 6,
        pmPorNivel: 6,
        proficiencias: [],
        periciasFixas: ['Misticismo', 'Vontade'],
        periciasOpcoes: ['Iniciativa', 'Percepção'],
        qtdPericiasEscolha: 2,
        descricaoclasse: 'Conjurador',
      );
      final ficha = Personagem(
        id: charId,
        nome: 'Talude',
        atributos: Personagem.inicial().atributos,
        classes: [ClasseDoPersonagem(classeDefinicao: classeArc, nivel: 3)],
        pvAtual: 14,
        pmAtual: 13,
      );
      final fichaCubit = FichaCubit(
        personagemInicial: ficha,
        repository: _RepoMemoriaTeste(),
        debounceDuration: Duration.zero,
      );
      addTearDown(fichaCubit.close);

      final sessaoJogador = SessaoJogadorCubit(
        clienteService: transport.cliente,
        lerFichaState: () => fichaCubit.state,
        autoCarregarPreferencias: false,
        autoPersistirPreferencias: false,
      );
      addTearDown(sessaoJogador.close);

      sessaoJogador.definirNomeJogador('João');
      sessaoJogador.definirCodigoSala(cubit.state.sessaoAtual!.codigoSalaLan);
      await sessaoJogador.conectar();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      cubit.atualizarStatusRevisaoFicha(charId, StatusRevisaoFicha.aprovada);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final tokenAntes = cubit.state.mapaAtual!.tokens.firstWhere(
        (t) => t.id == charId,
      );
      final pmAntes = tokenAntes.pmAtual;

      // 1. Buff na LAN (end-to-end via SessaoJogadorCubit -> Host)
      await sessaoJogador.enviarLancamentoMagiaLan(
        magiaNome: 'Armadura Arcana',
        custoPm: 1,
        expressaoDados: '0',
        valorRolado: 0,
        ehCura: false,
        alvosIds: const [charId],
        modoAplicacao: 'efeito',
        resumoEfeito: '+4 Def',
        ehBuff: true,
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));

      var mapa = cubit.state.mapaAtual!;
      var heroi = mapa.tokens.firstWhere((t) => t.id == charId);
      expect(heroi.pmAtual, equals((pmAntes - 1).clamp(0, heroi.pmMax * 2)));
      expect(heroi.efeitos.any((e) => e.nome.contains('Armadura Arcana')), isTrue);
      expect(cubit.state.magiasLanPendentes, isEmpty);

      // 2. Invocação na LAN
      await sessaoJogador.enviarLancamentoMagiaLan(
        magiaNome: 'Conjurar Monstro',
        custoPm: 1,
        expressaoDados: '0',
        valorRolado: 0,
        ehCura: false,
        alvosIds: const [],
        modoAplicacao: 'invocacao',
        nomeInvocacao: 'Lobo Arcano',
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));

      mapa = cubit.state.mapaAtual!;
      expect(mapa.tokens.any((t) => t.nome == 'Lobo Arcano'), isTrue);

      // 3. Utilidade / Só PM na LAN
      await sessaoJogador.enviarLancamentoMagiaLan(
        magiaNome: 'Teletransporte',
        custoPm: 3,
        expressaoDados: '0',
        valorRolado: 0,
        ehCura: false,
        alvosIds: const [],
        modoAplicacao: 'utilidade',
        resumoEfeito: 'Grupo movido para a taverna',
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));

      mapa = cubit.state.mapaAtual!;
      expect(
        mapa.logCombateRecente.any((l) => l.contains('Teletransporte')),
        isTrue,
      );
    });
  });

  group('Alertas de confirmação de saída (Arena e Mestre)', () {
    testWidgets('ArenaScreen exibe AlertDialog de confirmação ao tentar sair', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () => Navigator.of(ctx).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ArenaScreen(
                      personagemOriginal: Personagem.inicial(),
                    ),
                  ),
                ),
                child: const Text('Abrir Arena'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir Arena'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Sair da Arena'));
      await tester.pumpAndSettle();

      expect(find.text('Sair do Modo Arena?'), findsOneWidget);

      // Cancelar mantém na Arena
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      expect(find.text('Arena Tática T20'), findsOneWidget);

      // Confirmar sai da Arena
      await tester.tap(find.byTooltip('Sair da Arena'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sair da Arena'));
      await tester.pumpAndSettle();
      expect(find.text('Abrir Arena'), findsOneWidget);
    });

    testWidgets('MestrePainelScreen exibe AlertDialog de confirmação ao tentar sair', (tester) async {
      final cubit = MestreCubit(autoPersistir: false);
      addTearDown(cubit.close);

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () => Navigator.of(ctx).push(
                  MaterialPageRoute<void>(
                    builder: (_) => MestrePainelScreen(cubit: cubit),
                  ),
                ),
                child: const Text('Abrir Mestre'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir Mestre'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Voltar para Heróis'));
      await tester.pumpAndSettle();

      expect(find.text('Sair do Modo Mestre?'), findsOneWidget);

      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Voltar para Heróis'), findsOneWidget);
    });
  });

  group('Teste de Resistência vs CD, Invocações, Aprimoramentos Cumulativos e Alcance', () {
    test('inimigo que passa no teste contra CD anula magia (evita) ou reduz dano à metade, mas conjurador gasta PM', () {
      final mago = Combatente.doPersonagem(
        Personagem.inicial().copyWith(
          id: 'mago',
          nome: 'Mago',
          pvAtual: 20,
          pmAtual: 10,
        ),
      );
      // Monstro com +20 em Vontade e Reflexos -> sempre passa contra CD 15!
      final bossForte = CombatenteMonstro.doMonstro(
        const Monstro(
          id: 'boss',
          nome: 'Dragão',
          nd: '5',
          pvMax: 100,
          defesa: 20,
          iniciativa: 5,
          vontade: 20,
          reflexos: 20,
        ),
        time: TimeCombatente.inimigo,
      );

      final cubit = CombateCubit();
      addTearDown(cubit.close);
      cubit.iniciarCombate(
        [mago, bossForte],
        posicoesIniciais: {
          mago.id: const Posicao2D(1, 1),
          bossForte.id: const Posicao2D(3, 1),
        },
        iniciativas: {mago.id: 20, bossForte.id: 5},
      );

      const magiaAnula = Magia(
        id: 'comandar',
        nome: 'Comando',
        tipo: 'divina',
        circulo: 1,
        escola: 'encantamento',
        execucao: ExecucaoMagia(tipo: 'padrao'),
        alcance: AlcanceMagia(tipo: 'curto'),
        efeito: EfeitoMagia(tipo: 'alvo', descricao: '1 criatura'),
        duracao: DuracaoMagia(tipo: 'instantanea'),
        resistencia: ResistenciaMagia(
          tipoTeste: 'Vontade',
          resultadoSucesso: 'evita',
        ),
        descricao: 'Causa 20 de dano psíquico (Vontade evita).',
        aprimoramentos: [],
      );

      cubit.lancarMagia(
        magia: magiaAnula,
        alvo: bossForte,
        valorDanoOuCura: 20,
        cdMagiaOverride: 15,
        rngResistencia: Random(1),
      );

      final magoPos = cubit.state.filaIniciativa.firstWhere((c) => c.id == 'mago');
      final bossPos = cubit.state.filaIniciativa.firstWhere((c) => c.id == 'boss');
      // Conjurador gastou PM, mas Dragão passou no teste (≥ CD 15) e anulou!
      expect(magoPos.pmAtual, equals(9));
      expect(bossPos.pvAtual, equals(100));
      expect(
        cubit.state.logCombate.any((l) => l.contains('anulou Comando')),
        isTrue,
      );

      // Teste de Reflexos reduz à metade
      const magiaMetade = Magia(
        id: 'bola_fogo',
        nome: 'Bola de Fogo',
        tipo: 'arcana',
        circulo: 2,
        escola: 'evocacao',
        execucao: ExecucaoMagia(tipo: 'padrao'),
        alcance: AlcanceMagia(tipo: 'medio'),
        efeito: EfeitoMagia(tipo: 'area', descricao: 'esfera 6m'),
        duracao: DuracaoMagia(tipo: 'instantanea'),
        resistencia: ResistenciaMagia(
          tipoTeste: 'Reflexos',
          resultadoSucesso: 'reduz_metade',
        ),
        descricao: 'Causa 6d6 de dano de fogo (Reflexos reduz à metade).',
        aprimoramentos: [],
      );

      // Novo turno para ter ação padrão
      cubit.proximoTurno();
      cubit.proximoTurno();

      cubit.lancarMagia(
        magia: magiaMetade,
        alvo: bossPos,
        valorDanoOuCura: 24,
        cdMagiaOverride: 15,
        rngResistencia: Random(1),
      );

      final bossPosMetade = cubit.state.filaIniciativa.firstWhere((c) => c.id == 'boss');
      expect(bossPosMetade.pvAtual, equals(100 - 12)); // metade de 24 = 12
    });

    test('catálogo de invocações cobre todas as 10 magias de invocação e Conjurar Monstro cria token no mapa', () {
      for (final id in [
        'conjurar_monstro',
        'conjurar_mortos_vivos',
        'conjurar_elemental',
        'enxames_de_peste',
        'enxame_rubro_de_ichabod',
        'guardiao_divino',
        'mao_poderosa_de_talude',
        'servo_morto_vivo',
        'servo_divino',
        'servos_invisiveis',
      ]) {
        expect(
          ClassificadorMagiaCombate.invocacaoPadraoParaMagia(id, id),
          isNotNull,
          reason: 'Invocação ausente para $id',
        );
      }

      final specMonstro = ClassificadorMagiaCombate.invocacaoPadraoParaMagia(
        'conjurar_monstro',
        'Conjurar Monstro',
      )!;
      expect(specMonstro.pvMax, equals(20));
      expect(specMonstro.defesa, equals(0));
      expect(specMonstro.dano, equals('2d4+2'));
    });

    testWidgets('Conjurar Monstro cria token CombatenteInvocacao visível no mapa tático', (tester) async {
      final mago = Combatente.doPersonagem(
        Personagem.inicial().copyWith(id: 'mago', nome: 'Talude', pmAtual: 10),
      );
      final orc = CombatenteMonstro.doMonstro(
        const Monstro(
          id: 'orc_1',
          nome: 'Orc',
          nd: '1',
          pvMax: 30,
          defesa: 14,
          iniciativa: 5,
        ),
        time: TimeCombatente.inimigo,
      );
      final cubit = CombateCubit();
      addTearDown(cubit.close);
      cubit.iniciarCombate(
        [mago, orc],
        posicoesIniciais: {
          mago.id: const Posicao2D(1, 3),
          orc.id: const Posicao2D(7, 3),
        },
        iniciativas: {mago.id: 20, orc.id: 5},
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ArenaMagiaSheet(
              heroi: mago,
              todos: [mago, orc],
              cubit: cubit,
              magiasConhecidasOverride: const [conjurarMonstro],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Conjurar Monstro'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn_conjurar_invocacao_magia')));
      await tester.pumpAndSettle();

      final invocacoes = cubit.state.filaIniciativa
          .whereType<CombatenteInvocacao>()
          .toList();
      expect(invocacoes, hasLength(1));
      expect(invocacoes.first.pvMax, equals(20));
      expect(invocacoes.first.defesa, equals(0));
      expect(cubit.state.posicoesCombatentes[invocacoes.first.id], isNotNull);
    });

    test('aprimoramentos parseiam repetição (aumenta vs muda), pré-requisito de círculo e operações cumulativas', () {
      final aumentaDano = ClassificadorMagiaCombate.analisarAprimoramento(
        descricao: 'aumenta o dano em +2d6.',
        custoPm: 2,
        tipo: 'aumenta',
      );
      expect(aumentaDano.maxAplicacoes, isNull); // repetível!
      expect(aumentaDano.operacoes, isNotEmpty);

      final mudaAlcance = ClassificadorMagiaCombate.analisarAprimoramento(
        descricao: 'muda o alcance para curto. Requer 2º círculo.',
        custoPm: 2,
        tipo: 'muda',
      );
      expect(mudaAlcance.maxAplicacoes, equals(1)); // não repetível!
      expect(mudaAlcance.circuloMinimo, equals(2));
      expect(
        mudaAlcance.operacoes.any(
          (o) => o.tipo == TipoOperacaoAprimoramento.substituirAlcance,
        ),
        isTrue,
      );
    });

    test('Magia Acelerada (ação livre) não consome Ação Padrão e TokenNoMapa usa Fort/Ref/Von reais', () {
      final mago = Combatente.doPersonagem(
        Personagem.inicial().copyWith(
          id: 'mago',
          nome: 'Talude',
          pvAtual: 20,
          pmAtual: 15,
        ),
      );
      final orc = CombatenteMonstro.doMonstro(
        const Monstro(
          id: 'orc',
          nome: 'Orc',
          nd: '1',
          pvMax: 30,
          defesa: 14,
          iniciativa: 2,
          fortitude: 8,
          reflexos: 3,
          vontade: 1,
        ),
        time: TimeCombatente.inimigo,
      );
      final cubit = CombateCubit();
      addTearDown(cubit.close);
      cubit.iniciarCombate(
        [mago, orc],
        iniciativas: {mago.id: 20, orc.id: 5},
      );

      final acoesAntes = cubit.state.acoesPadraoRestantes;
      cubit.lancarMagia(
        magia: teletransporte,
        custoPmOverride: 5,
        execucaoOverride: 'livre',
      );
      expect(cubit.state.acoesPadraoRestantes, equals(acoesAntes));

      final tokenComRes = TokenNoMapa(
        id: 't1',
        nome: 'Orc',
        ehHeroi: false,
        posicao: const Posicao2D(2, 2),
        iniciativa: 2,
        fortitude: 8,
        reflexos: 3,
        vontade: 1,
      );
      expect(tokenComRes.bonusResistenciaPara('Fortitude'), equals(8));
      expect(tokenComRes.bonusResistenciaPara('Reflexos'), equals(3));
      expect(tokenComRes.bonusResistenciaPara('Vontade'), equals(1));
    });
  });
}
