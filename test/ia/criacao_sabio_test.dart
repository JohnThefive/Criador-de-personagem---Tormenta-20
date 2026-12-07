import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/personagem/classe.dart';
import 'package:t20_creator/domain/entities/personagem/divindade.dart';
import 'package:t20_creator/domain/entities/personagem/origem.dart';
import 'package:t20_creator/domain/entities/personagem/poder.dart';
import 'package:t20_creator/domain/entities/personagem/raca.dart';
import 'package:t20_creator/domain/services/data_services/call_classes.dart';
import 'package:t20_creator/domain/services/data_services/call_divindades.dart';
import 'package:t20_creator/domain/services/data_services/call_origens.dart';
import 'package:t20_creator/domain/services/data_services/call_racas.dart';
import 'package:t20_creator/features/ia/data/preferencias_ia_repository.dart';
import 'package:t20_creator/features/ia/domain/entities/contexto_criacao.dart';
import 'package:t20_creator/features/ia/domain/entities/erro_agente.dart';
import 'package:t20_creator/features/ia/domain/entities/proposta_agente.dart';
import 'package:t20_creator/features/ia/domain/ports/agent_gateway.dart';
import 'package:t20_creator/features/ia/domain/services/criacao_build_service.dart';
import 'package:t20_creator/features/ia/presentation/widgets/botao_agente.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/personagem_cubit.dart';
import 'package:t20_creator/presentation/screens/wizard_personagem/char_creation_screen.dart';

class _FakeCriacaoGateway implements AgentGateway {
  final Map<String, dynamic> resposta;
  List<FerramentaAgente> ultimasFerramentas = const [];
  int chamadas = 0;

  _FakeCriacaoGateway(this.resposta);

  @override
  Future<Map<String, dynamic>> gerarJson({
    required String instrucaoSistema,
    required String promptUsuario,
    List<FerramentaAgente> ferramentas = const [],
    Duration timeout = const Duration(seconds: 45),
  }) async {
    chamadas++;
    ultimasFerramentas = ferramentas;
    return resposta;
  }
}

class _PrefsConsentidas extends PreferenciasIaRepository {
  @override
  Future<PreferenciasIa> carregar() async => PreferenciasIa(
    iaAtivada: true,
    dataConsentimento: DateTime(2026, 12, 7),
    diaCota: '2026-12-07',
    chamadasHoje: 0,
  );
}

ContextoCriacaoHeroi _ctxCriacao({String conceito = 'Anão tanque devoto'}) {
  return ContextoCriacaoHeroi(
    arquetipo: 'Combatente Corpo a Corpo',
    conceitoLivre: conceito,
    racas: const [
      CandidatoRacaCriacao(
        id: 'anao',
        nome: 'Anão',
        modificadores: {'CON': 2, 'SAB': 1, 'DES': -1},
        habilidades: {
          'Conhecimento das Rochas': 'Visão no escuro e bônus em subterrâneo.',
          'Duro como Pedra': '+3 PV no 1º nível e +1 PV por nível.',
        },
      ),
      CandidatoRacaCriacao(
        id: 'elfo',
        nome: 'Elfo',
        modificadores: {'INT': 2, 'DES': 1, 'CON': -1},
        habilidades: {'Sangue Mágico': '+1 PM por nível.'},
      ),
    ],
    classes: const [
      CandidatoClasseCriacao(
        id: 'paladino',
        nome: 'Paladino',
        pvInicial: 20,
        pmInicial: 3,
        caminhos: ['Égide Sagrada (CAR)', 'Montaria Sagrada (CAR)'],
        periciasFixas: ['Luta', 'Vontade'],
        descricao: 'Campeão sagrado focado em defesa e cura.',
      ),
      CandidatoClasseCriacao(
        id: 'arcanista',
        nome: 'Arcanista',
        pvInicial: 8,
        pmInicial: 6,
        caminhos: ['Mago (INT)', 'Feiticeiro (CAR)', 'Bruxo (INT)'],
        periciasFixas: ['Misticismo', 'Vontade'],
        descricao: 'Conjurador arcano versátil.',
      ),
    ],
    origens: const [
      CandidatoOrigemCriacao(
        id: 'soldado',
        nome: 'Soldado',
        pericias: ['Fortitude', 'Guerra', 'Luta'],
        poderUnicoNome: 'Influência Militar',
        poderUnicoDescricao: 'Acesso a quartéis e informações militares.',
        poderesGeraisNomes: ['Estilo de Arma e Escudo'],
      ),
    ],
    divindades: const [
      CandidatoDivindadeCriacao(
        id: 'khalmyr',
        nome: 'Khalmyr',
        titulo: 'O Deus da Justiça',
        classesPermitidas: ['paladino', 'cavaleiro', 'clerigo'],
        poderesConcedidos: [
          (nome: 'Coragem Total', descricao: 'Imune a medo.'),
        ],
        obrigacoesResumo: 'Não pode recusar pedido de ajuda de inocentes.',
      ),
      CandidatoDivindadeCriacao(
        id: 'wynna',
        nome: 'Wynna',
        titulo: 'A Deusa da Magia',
        classesPermitidas: ['arcanista', 'bardo', 'clerigo'],
        poderesConcedidos: [
          (nome: 'Centelha Mágica', descricao: 'Aprende uma magia de 1º círculo.'),
        ],
        obrigacoesResumo: 'Nunca matar seres mágicos.',
      ),
    ],
  );
}

void main() {
  group('CriacaoBuildService — Sábio da Criação com Function Calling', () {
    setUp(CriacaoBuildService.limparCache);

    test('expõe 5 ferramentas de catálogo e valida plano oficial completo', () async {
      final gw = _FakeCriacaoGateway({
        'resumoConceito': 'Bastião anão devoto de Khalmyr.',
        'racaId': 'anao',
        'motivoRaca': 'CON +2 e Duro como Pedra maximizam PV.',
        'classeId': 'paladino',
        'caminhoSugerido': 'Égide Sagrada',
        'motivoClasse': 'Combina defesa alta com cura.',
        'origemId': 'soldado',
        'motivoOrigem': 'Garante Fortitude e Estilo de Arma e Escudo.',
        'divindadeId': 'khalmyr',
        'poderConcedidoSugerido': 'Coragem Total',
        'motivoDivindade': 'Imunidade a medo para a linha de frente.',
        'atributosPrioritarios': ['CON', 'FOR', 'CAR'],
        'periciasSugeridas': ['Luta', 'Fortitude', 'Vontade'],
        'dicaInicial': 'Comece com escudo pesado e machado de guerra.',
      });

      final prop = await CriacaoBuildService(gw).recomendarPlano(_ctxCriacao());
      expect(prop.agente, TipoAgente.mentor);
      expect(prop.origem, OrigemProposta.ia);
      expect(prop.avisos, isEmpty);
      expect(prop.conteudo.racaNome, 'Anão');
      expect(prop.conteudo.classeNome, 'Paladino');
      expect(prop.conteudo.origemNome, 'Soldado');
      expect(prop.conteudo.divindadeNome, 'Khalmyr');

      final porNome = {for (final f in gw.ultimasFerramentas) f.nome: f};
      expect(
        porNome.keys,
        containsAll([
          'listar_racas',
          'listar_classes',
          'buscar_origens',
          'buscar_divindades',
          'detalhar_elemento',
        ]),
      );

      final racasCon = await porNome['listar_racas']!.executar({'atributoFoco': 'CON'});
      expect(racasCon['total'], 1);
      expect((racasCon['racas'] as List).first['id'], 'anao');

      final divsPaladino = await porNome['buscar_divindades']!.executar({
        'classeId': 'paladino',
      });
      expect(divsPaladino['total'], 1);
      expect((divsPaladino['divindades'] as List).first['id'], 'khalmyr');

      final detalhe = await porNome['detalhar_elemento']!.executar({
        'tipo': 'raca',
        'id': 'anao',
      });
      expect((detalhe['habilidades'] as Map).keys, contains('Duro como Pedra'));
    });

    test('omite divindade incompatível com a classe e anexa aviso', () async {
      final gw = _FakeCriacaoGateway({
        'racaId': 'anao',
        'classeId': 'paladino',
        'divindadeId': 'wynna', // incompatível com Paladino no fixture
      });

      final prop = await CriacaoBuildService(gw).recomendarPlano(_ctxCriacao());
      expect(prop.conteudo.divindadeId, isNull);
      expect(
        prop.avisos.map((a) => a.codigo),
        contains('DIVINDADE_INCOMPATIVEL_CLASSE'),
      );
    });

    test('rejeita resposta com raça ou classe inventada', () async {
      final gw = _FakeCriacaoGateway({
        'racaId': 'draconato_5e',
        'classeId': 'paladino',
      });
      await expectLater(
        () => CriacaoBuildService(gw).recomendarPlano(_ctxCriacao()),
        throwsA(
          isA<ErroAgente>().having(
            (e) => e.tipo,
            'tipo',
            TipoErroAgente.respostaInvalida,
          ),
        ),
      );
    });
  });

  group('Fluxo Wizard — Sábio na primeira tela e bloqueado nas etapas', () {
    setUp(() {
      CriacaoBuildService.limparCache();
      BancoDeRacas.carregarParaTestes(const [
        Raca(
          id: 'anao',
          nome: 'Anão',
          descricaoRaca: 'Povo das montanhas.',
          icone: 'racas/anao',
          modificadores: {'CON': 2, 'SAB': 1, 'DES': -1},
        ),
      ]);
      BancoDeClasses.carregarParaTestes(const [
        Classe(
          idClasse: 'paladino',
          nome: 'Paladino',
          pvInicial: 20,
          pvPorNivel: 5,
          pmInicial: 3,
          pmPorNivel: 3,
          descricaoclasse: 'Campeão sagrado.',
          qtdPericiasEscolha: 2,
          periciasFixas: ['Luta', 'Vontade'],
          periciasOpcoes: [],
          proficiencias: [],
        ),
      ]);
      BancoDeOrigens.carregarParaTestes(const [
        Origem(
          id: 'soldado',
          nome: 'Soldado',
          descricao: 'Veterano de guerra.',
          itensIniciais: [],
          periciasOpcoes: ['Fortitude', 'Luta'],
          poderesGeraisOpcoes: [],
          poderUnico: Poder(
            key: 'influencia_militar',
            nome: 'Influência Militar',
            descricao: 'Acesso a quartéis.',
          ),
        ),
      ]);
      BancoDeDivindades.carregarParaTestes(const [
        Divindade(
          id: 'khalmyr',
          nome: 'Khalmyr',
          titulo: 'O Deus da Justiça',
          crencasObjetivos: 'Justiça.',
          simboloSagrado: 'Balança',
          canalizacaoPermitida: CanalizacaoOpcao.apenasPositiva,
          armaPreferidaId: 'espada_longa',
          classesPermitidas: ['paladino'],
        ),
      ]);
    });

    testWidgets(
      'abre na tela do Sábio, permite consultar ou pular e bloqueia o Sábio ao entrar nas etapas',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(400, 820));
        final cubit = PersonagemCubit();
        final gw = _FakeCriacaoGateway({
          'resumoConceito': 'Bastião anão de Khalmyr.',
          'racaId': 'anao',
          'motivoRaca': 'CON +2.',
          'classeId': 'paladino',
          'motivoClasse': 'Defesa alta.',
          'origemId': 'soldado',
          'motivoOrigem': 'Perícias de combate.',
          'divindadeId': 'khalmyr',
          'atributosPrioritarios': ['CON', 'FOR', 'CAR'],
          'dicaInicial': 'Use escudo pesado.',
        });

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<PersonagemCubit>.value(
              value: cubit,
              child: CharacterCreatorScreen(
                iniciarComSabio: true,
                agentGateway: gw,
                preferenciasIa: _PrefsConsentidas(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Primeira tela é o Sábio da Criação com botão Pular
        expect(find.text('Sábio da Criação'), findsOneWidget);
        expect(find.byKey(const Key('btn_sabio_criacao_pular')), findsOneWidget);

        // Consulta o Sábio
        final btnConsultar = find.byKey(
          const Key('btn_consultar_sabio_criacao'),
        );
        await tester.ensureVisible(btnConsultar);
        await tester.pumpAndSettle();
        await tester.tap(btnConsultar);
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Gerado por IA'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Gerado por IA'), findsOneWidget);
        expect(find.text('Anão'), findsOneWidget);
        expect(find.text('Paladino'), findsOneWidget);

        // Avança para as etapas do Wizard
        await tester.tap(find.byKey(const Key('btn_iniciar_criacao_pos_sabio')));
        await tester.pumpAndSettle();

        // Agora está na Etapa 1 (Escolher Raça) e o botão do Sábio está BLOQUEADO
        expect(find.text('Escolher Raça'), findsOneWidget);
        final btnSabio = tester.widget<BotaoAgente>(
          find.byKey(const Key('btn_sabio_criacao')),
        );
        expect(btnSabio.onPressed, isNull);
        expect(btnSabio.motivoDesabilitado, isNotNull);

        await cubit.close();
      },
    );
  });
}
