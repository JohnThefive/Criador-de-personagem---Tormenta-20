import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/combate/monstro.dart';
import 'package:t20_creator/domain/entities/combate/tipo_acao.dart';
import 'package:t20_creator/domain/entities/entidade_sessao_lan/sessao_lan_modelos.dart';
import 'package:t20_creator/domain/entities/equipamento/arma.dart';
import 'package:t20_creator/domain/entities/equipamento/municao.dart';
import 'package:t20_creator/domain/entities/mestre/modelos_mestre.dart';
import 'package:t20_creator/domain/entities/personagem/classe.dart';
import 'package:t20_creator/domain/entities/personagem/classe_do_personagem.dart';
import 'package:t20_creator/domain/entities/personagem/personagem.dart';
import 'package:t20_creator/domain/entities/personagem/proficiencias.dart';
import 'package:t20_creator/domain/repositories/i_personagem_repository.dart';
import 'package:t20_creator/domain/services/ficha_services/calculo_ficha_service.dart';
import 'package:t20_creator/domain/services/ficha_services/personagem_storage_service.dart';
import 'package:t20_creator/domain/services/sessao_lan/sessao_cliente_lan_service.dart';
import 'package:t20_creator/presentation/controllers/combate_controller/combate_cubit.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/ficha_cubit.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/sessao_jogador_cubit.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/sessao_jogador_state.dart';
import 'package:t20_creator/presentation/screens/ficha/widgets/aba_geral_view.dart';
import 'package:t20_creator/presentation/screens/ficha/widgets/mapa_jogador_screen.dart';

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

Classe _cacador() => const Classe(
      idClasse: 'cacador',
      nome: 'Caçador',
      pvInicial: 16,
      pvPorNivel: 4,
      pmInicial: 4,
      pmPorNivel: 4,
      proficiencias: [TipoProficiencia.armasMarciais],
      periciasFixas: ['Pontaria'],
      periciasOpcoes: [],
      qtdPericiasEscolha: 0,
      descricaoclasse: 'Caçador',
    );

const _arcoLongo = Arma(
  key: 'arco_longo',
  nome: 'Arco Longo',
  proficiencia: ProficienciaArma.marcial,
  empunhadura: EmpunhaduraArma.duasMaos,
  proposito: PropositoArma.disparo,
  dano: '1d8',
  multiplicadorCritico: 3,
  tipoDano: TipoDanoArma.perfuracao,
  alcance: 'Médio',
  espacos: 2,
  descricao: 'Arco longo',
);

const _bestaLeve = Arma(
  key: 'besta_leve',
  nome: 'Besta Leve',
  proficiencia: ProficienciaArma.simples,
  empunhadura: EmpunhaduraArma.umaMao,
  proposito: PropositoArma.disparo,
  dano: '1d8',
  margemAmeaca: 19,
  tipoDano: TipoDanoArma.perfuracao,
  alcance: 'Médio',
  propriedades: ['recarregar:acao_movimento'],
  descricao: 'Besta leve',
);

const _pistola = Arma(
  key: 'pistola',
  nome: 'Pistola',
  proficiencia: ProficienciaArma.fogo,
  empunhadura: EmpunhaduraArma.leve,
  proposito: PropositoArma.disparo,
  dano: '2d6',
  margemAmeaca: 19,
  multiplicadorCritico: 3,
  tipoDano: TipoDanoArma.perfuracao,
  alcance: 'Curto',
  propriedades: ['recarregar:acao_padrao'],
  descricao: 'Pistola',
);

void main() {
  group('Seção 8 — Munições: preços, espaços, melhorias sem acumular e persistência', () {
    test('Tabela oficial de munições, espaços por pacote de 20 e preço de melhoria = metade', () {
      expect(TipoMunicao.balas.precoPacoteTibares, 20.0);
      expect(TipoMunicao.flechas.precoPacoteTibares, 1.0);
      expect(TipoMunicao.pedras.precoPacoteTibares, 0.5);
      expect(TipoMunicao.virotes.precoPacoteTibares, 2.0);
      expect(Municao.precoMelhoriaMunicao(300.0), 150.0);

      const m20 = Municao(id: 'f1', tipo: TipoMunicao.flechas, quantidade: 20);
      const m21 = Municao(id: 'f2', tipo: TipoMunicao.flechas, quantidade: 21);
      const m0 = Municao(id: 'f3', tipo: TipoMunicao.flechas, quantidade: 0);
      expect(m20.espacosOcupados, 1);
      expect(m21.espacosOcupados, 2);
      expect(m0.espacosOcupados, 0);
    });

    test('Melhorias da munição não acumulam com melhorias equivalentes da arma e persistem no JSON', () {
      final arcoCerteiro = _arcoLongo.copyWith(melhorias: const ['CERTEIRA']);
      const flechaCerteiraCruel = Municao(
        id: 'mun_fc',
        tipo: TipoMunicao.flechas,
        quantidade: 20,
        melhorias: ['CERTEIRA', 'CRUEL'],
      );
      const flechaPungente = Municao(
        id: 'mun_fp',
        tipo: TipoMunicao.flechas,
        quantidade: 20,
        melhorias: ['PUNGENTE'],
      );

      // Certeira + Certeira = não acumula (+0 extra de ataque); Cruel soma (+1 extra de dano)
      final ef1 = Municao.combinarEfeitosComArma(arcoCerteiro, flechaCerteiraCruel);
      expect(ef1.bonusAtaqueExtraDaMunicao, 0);
      expect(ef1.bonusDanoExtraDaMunicao, 1);

      // Certeira (+1) na arma + Pungente (+2) na flecha = prevalece o maior (+1 extra -> total +2)
      final ef2 = Municao.combinarEfeitosComArma(arcoCerteiro, flechaPungente);
      expect(ef2.bonusAtaqueExtraDaMunicao, 1);

      // Carga e persistência JSON
      final p = Personagem(
        id: 'p_arq',
        nome: 'Arqueiro',
        atributos: Personagem.inicial().atributos,
        classes: [ClasseDoPersonagem(classeDefinicao: _cacador(), nivel: 1)],
        armas: [arcoCerteiro], // 2 esp
        municoes: const [flechaCerteiraCruel], // 1 esp
        municaoEquipadaPorArma: {'arco_longo': 'mun_fc'},
      );
      expect(p.cargaAtual, 3);
      final prev = CalculoFichaService.prepararPreviewAtaqueArma(p, arcoCerteiro);
      expect(prev.bonusDanoAtributo, 1); // +1 de Cruel da flecha

      final jsonStr = PersonagemStorageService.personagemToJson(p);
      final restaurado = PersonagemStorageService.personagemFromJson(jsonStr);
      expect(restaurado.municoes, hasLength(1));
      expect(restaurado.municoes.first.melhorias, contains('CRUEL'));
      expect(restaurado.municaoEquipadaPorArma['arco_longo'], 'mun_fc');
    });
  });

  group('Arena (CombateCubit) — Consumo automático de munição e Recarga por ação', () {
    test('Arco Longo consome 1 flecha (recarga livre); Besta Leve exige Ação de Movimento; Pistola exige Ação Padrão', () {
      expect(_arcoLongo.tipoMunicaoAssociada, TipoMunicao.flechas);
      expect(_arcoLongo.acaoRecarga, TipoAcao.livre);
      expect(_bestaLeve.tipoMunicaoAssociada, TipoMunicao.virotes);
      expect(_bestaLeve.acaoRecarga, TipoAcao.movimento);
      expect(_pistola.tipoMunicaoAssociada, TipoMunicao.balas);
      expect(_pistola.acaoRecarga, TipoAcao.padrao);

      final atirador = Combatente.doPersonagem(
        Personagem(
          id: 'h_atir',
          nome: 'Atirador',
          atributos: Personagem.inicial().atributos,
          classes: [ClasseDoPersonagem(classeDefinicao: _cacador(), nivel: 1)],
          pvAtual: 20,
          armas: const [_arcoLongo, _bestaLeve, _pistola],
          municoes: const [
            Municao(id: 'f1', tipo: TipoMunicao.flechas, quantidade: 20),
            Municao(id: 'v1', tipo: TipoMunicao.virotes, quantidade: 20),
            Municao(id: 'b1', tipo: TipoMunicao.balas, quantidade: 20),
          ],
        ),
      );
      final orc = CombatenteMonstro.doMonstro(
        const Monstro(
          id: 'o1',
          nome: 'Orc',
          nd: '1',
          pvMax: 50,
          defesa: 12,
          iniciativa: 5,
        ),
        time: TimeCombatente.inimigo,
      );

      final cubit = CombateCubit();
      addTearDown(cubit.close);
      cubit.iniciarCombate(
        [atirador, orc],
        mapa: const GridMapa(largura: 12, altura: 8),
        posicoesIniciais: {
          atirador.id: const Posicao2D(1, 2),
          orc.id: const Posicao2D(5, 2), // 6m (dentro de curto/médio)
        },
        iniciativas: {atirador.id: 20, orc.id: 5},
      );

      // 1. Disparo com Besta Leve consome 1 virote (20 -> 19) e marca descarregada!
      cubit.executarAtaque(defensor: orc, arma: _bestaLeve);
      final aposBesta = cubit.state.filaIniciativa
          .firstWhere((c) => c.id == atirador.id) as CombatenteJogador;
      expect(
        aposBesta.ficha.municoes
            .firstWhere((m) => m.tipo == TipoMunicao.virotes)
            .quantidade,
        19,
      );
      expect(
        cubit.state.armasDescarregadas,
        contains('${atirador.id}:${_bestaLeve.key}'),
      );

      // 2. Recarregar Besta Leve consome Ação de Movimento (1 -> 0) e libera a arma!
      expect(cubit.recarregarArma(_bestaLeve), isTrue);
      expect(cubit.state.acoesMovimentoRestantes, 0);
      expect(
        cubit.state.armasDescarregadas,
        isNot(contains('${atirador.id}:${_bestaLeve.key}')),
      );
    });
  });

  group('Ficha (AbaGeralView) — Equipar flecha e consumir no ataque rápido', () {
    testWidgets('Tocar em Atacar no ataque rápido do Arco Longo consome 1 flecha automaticamente', (tester) async {
      final p = Personagem(
        id: 'p_ficha',
        nome: 'Legolas',
        atributos: Personagem.inicial().atributos,
        classes: [ClasseDoPersonagem(classeDefinicao: _cacador(), nivel: 1)],
        pvAtual: 20,
        armas: const [_arcoLongo],
        municoes: const [
          Municao(
            id: 'flechas_comuns',
            tipo: TipoMunicao.flechas,
            quantidade: 20,
          ),
          Municao(
            id: 'flechas_certeiras',
            tipo: TipoMunicao.flechas,
            quantidade: 10,
            melhorias: ['CERTEIRA'],
          ),
        ],
        municaoEquipadaPorArma: const {'arco_longo': 'flechas_certeiras'},
      );
      final fichaCubit = FichaCubit(
        personagemInicial: p,
        repository: _RepoMem(),
        debounceDuration: Duration.zero,
      );
      addTearDown(fichaCubit.close);

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<FichaCubit>.value(
            value: fichaCubit,
            child: const Scaffold(body: AbaGeralView()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final btnAtacar = find.byKey(const Key('btn_ataque_rapido_arco_longo'));
      await tester.scrollUntilVisible(
        btnAtacar,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(btnAtacar, findsOneWidget);

      await tester.tap(btnAtacar);
      await tester.pumpAndSettle();

      // Consumiu 1 Flecha Certeira (10 -> 9) e manteve 20 comuns intactas!
      expect(
        fichaCubit.personagem.municoes
            .firstWhere((m) => m.id == 'flechas_certeiras')
            .quantidade,
        9,
      );
      expect(
        fichaCubit.personagem.municoes
            .firstWhere((m) => m.id == 'flechas_comuns')
            .quantidade,
        20,
      );
    });

    test('Compra de pacote de munição desconta Tibares (incluindo metade do preço de melhoria) e bloqueia sem saldo', () async {
      final p = Personagem(
        id: 'p_loja',
        nome: 'Atirador',
        atributos: Personagem.inicial().atributos,
        classes: [ClasseDoPersonagem(classeDefinicao: _cacador(), nivel: 1)],
        tibares: 160, // T$ 160
      );
      final cubit = FichaCubit(
        personagemInicial: p,
        repository: _RepoMem(),
        debounceDuration: Duration.zero,
      );
      addTearDown(cubit.close);

      // Flechas (T$ 1) + 1 melhoria Certeira (metade de T$ 300 = T$ 150) = T$ 151!
      expect(
        FichaCubit.calcularPrecoPacoteMunicao(
          TipoMunicao.flechas,
          melhorias: const ['CERTEIRA'],
        ),
        151.0,
      );
      final comprou = await cubit.adicionarPacoteMunicao(
        TipoMunicao.flechas,
        melhorias: const ['CERTEIRA'],
        descontarTibares: true,
      );
      expect(comprou, isTrue);
      // 160 - 151 = 9 T$
      expect(
        cubit.personagem.tibares + (cubit.personagem.tibaresOuro * 10),
        9,
      );

      // Tentar comprar Balas (T$ 20) com apenas T$ 9 deve bloquear!
      final semSaldo = await cubit.adicionarPacoteMunicao(
        TipoMunicao.balas,
        descontarTibares: true,
      );
      expect(semSaldo, isFalse);
      expect(cubit.state.mensagemErro, contains('Tibares insuficientes'));
    });

    testWidgets('MapaJogadorScreen (LAN) consome virote da Besta Leve e exige Recarregar antes do próximo disparo', (tester) async {
      final p = Personagem(
        id: 'h_lan_besta',
        nome: 'Besteiro',
        atributos: Personagem.inicial().atributos,
        classes: [ClasseDoPersonagem(classeDefinicao: _cacador(), nivel: 1)],
        pvAtual: 20,
        armas: const [_bestaLeve],
        municoes: const [
          Municao(id: 'v1', tipo: TipoMunicao.virotes, quantidade: 20),
        ],
      );
      final fichaCubit = FichaCubit(
        personagemInicial: p,
        repository: _RepoMem(),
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

      sessaoCubit.emit(
        SessaoJogadorState(
          estadoConexao: EstadoConexaoJogador.conectado,
          ultimoSnapshot: SnapshotMesa(
            mapaId: 'm1',
            nomeMapa: 'Arena LAN',
            largura: 10,
            altura: 8,
            tokensVisiveis: const [
              TokenNoMapa(
                id: 'h_lan_besta',
                nome: 'Besteiro',
                ehHeroi: true,
                posicao: Posicao2D(1, 2),
                pvAtual: 20,
                pvMax: 20,
              ),
              TokenNoMapa(
                id: 'orc_1',
                nome: 'Orc',
                ehHeroi: false,
                posicao: Posicao2D(4, 2),
                pvAtual: 20,
                pvMax: 20,
              ),
            ],
            celulasReveladas: {
              for (int x = 0; x < 10; x++)
                for (int y = 0; y < 8; y++) Posicao2D(x, y),
            },
            tokenTurnoAtualId: 'h_lan_besta',
            acoesPadraoRestantes: 1,
            acoesMovimentoRestantes: 1,
          ),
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

      await tester.tap(find.byKey(const Key('btn_vtt_ataques_jogador')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chip_vtt_alvo_orc_1')));
      await tester.pumpAndSettle();

      // Dispara com Besta Leve -> consome 1 virote (20 -> 19) e troca botão para Recarregar!
      await tester.tap(find.byKey(const Key('btn_vtt_atacar_besta_leve_0')));
      await tester.pumpAndSettle();

      expect(
        fichaCubit.personagem.municoes
            .firstWhere((m) => m.id == 'v1')
            .quantidade,
        19,
      );
      expect(
        find.byKey(const Key('btn_vtt_recarregar_besta_leve')),
        findsOneWidget,
      );

      // Recarrega -> volta a liberar o botão Atacar!
      await tester.tap(find.byKey(const Key('btn_vtt_recarregar_besta_leve')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('btn_vtt_atacar_besta_leve_0')),
        findsOneWidget,
      );
    });
  });
}
