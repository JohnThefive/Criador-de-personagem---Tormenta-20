import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/personagem/atributos.dart';
import 'package:t20_creator/domain/entities/personagem/classe.dart';
import 'package:t20_creator/domain/entities/personagem/classe_do_personagem.dart';
import 'package:t20_creator/domain/entities/personagem/personagem.dart';
import 'package:t20_creator/domain/entities/personagem/poder.dart';
import 'package:t20_creator/domain/repositories/i_personagem_repository.dart';
import 'package:t20_creator/domain/services/data_services/call_poderes.dart';
import 'package:t20_creator/features/ia/application/cubits/agente_cubit.dart';
import 'package:t20_creator/features/ia/data/builders/contexto_mentor_builder.dart';
import 'package:t20_creator/features/ia/data/preferencias_ia_repository.dart';
import 'package:t20_creator/features/ia/domain/entities/contexto_mentor.dart';
import 'package:t20_creator/features/ia/domain/ports/agent_gateway.dart';
import 'package:t20_creator/features/ia/domain/services/mentor_build_service.dart';
import 'package:t20_creator/presentation/screens/wizard_personagem/selecao_poderes_screen.dart';

class _RepoMemoria implements IPersonagemRepository {
  Personagem? salvo;
  @override
  Future<void> salvar(Personagem p) async => salvo = p;
  @override
  Future<List<Personagem>> obterTodos() async => salvo == null ? [] : [salvo!];
  @override
  Future<Personagem?> obterPorId(String id) async => salvo;
  @override
  Future<void> excluir(String id) async => salvo = null;
}

class _PrefsMemoria extends PreferenciasIaRepository {
  @override
  Future<PreferenciasIa> carregar() async => PreferenciasIa(
    iaAtivada: true,
    dataConsentimento: DateTime(2026, 12, 1),
    diaCota: '2026-12-01',
    chamadasHoje: 0,
  );
}

class _FakeMentorGateway implements AgentGateway {
  @override
  Future<Map<String, dynamic>> gerarJson({
    required String instrucaoSistema,
    required String promptUsuario,
    List<FerramentaAgente> ferramentas = const [],
    Duration timeout = const Duration(seconds: 25),
  }) async {
    return {
      'escolhas': [
        {
          'id': 'ARCANO_DE_BATALHA',
          'motivo': 'Soma seu atributo-chave ao dano das magias.',
          'sinergia': 'Aproveita Inteligência +4.',
        },
      ],
    };
  }
}

const _poderArcano = Poder(
  key: 'ARCANO_DE_BATALHA',
  nome: 'Arcano de Batalha',
  descricao: 'Soma seu atributo-chave na rolagem de dano de magias.',
  nivelMinimo: 2,
);

const _poderMagico = Poder(
  key: 'PODER_MAGICO',
  nome: 'Poder Mágico',
  descricao: '+1 PM por nível de arcanista.',
  nivelMinimo: 1,
);

Personagem _personagemArcanistaNv2({List<Poder> escolhidos = const []}) {
  return Personagem(
    id: 'heroi_mentor_1',
    nome: 'Ezren',
    atributos: const {
      'FOR': Atributo(nome: 'Força', valor: 0),
      'DES': Atributo(nome: 'Destreza', valor: 1),
      'CON': Atributo(nome: 'Constituição', valor: 1),
      'INT': Atributo(nome: 'Inteligência', valor: 4),
      'SAB': Atributo(nome: 'Sabedoria', valor: 1),
      'CAR': Atributo(nome: 'Carisma', valor: 0),
    },
    classes: [
      ClasseDoPersonagem(
        classeDefinicao: const Classe(
          idClasse: 'ARCANISTA',
          nome: 'Arcanista',
          descricaoclasse: 'Conjurador arcano',
          pvInicial: 8,
          pvPorNivel: 2,
          pmInicial: 6,
          pmPorNivel: 6,
          qtdPericiasEscolha: 2,
          periciasFixas: ['Misticismo', 'Vontade'],
          periciasOpcoes: [],
          proficiencias: [],
        ),
        nivel: 2,
        poderesEscolhidos: escolhidos,
      ),
    ],
  );
}

void main() {
  group('Pedir ao Sábio na SelecaoPoderesScreen (Tarefa 2.3)', () {
    setUp(() {
      BancoDePoderes.carregarParaTestes({
        'ARCANISTA': const [_poderArcano, _poderMagico],
      });
      BancoDePoderesGerais.carregarParaTestes(
        combate: const [],
        destino: const [],
        magia: const [],
        tormenta: const [],
      );
    });

    testWidgets(
      'abre Pedir ao Sábio, exibe selo Gerado por IA e aplica poder via fluxo manual',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 1920);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          MaterialApp(
            home: SelecaoPoderesScreen(
              personagem: _personagemArcanistaNv2(),
              agentGateway: _FakeMentorGateway(),
              preferenciasIa: _PrefsMemoria(),
              personagemRepository: _RepoMemoria(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Pedir ao Sábio'), findsOneWidget);
        await tester.tap(find.byKey(const Key('btn_pedir_ao_sabio')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('btn_consultar_sabio')));
        await tester.pumpAndSettle();

        expect(find.text('Gerado por IA'), findsOneWidget);
        expect(find.text('Reportar'), findsOneWidget);

        await tester.tap(find.byKey(const Key('btn_aplicar_sabio_ARCANO_DE_BATALHA')));
        await tester.pumpAndSettle();

        // Abre o diálogo manual oficial de confirmação da tela.
        expect(find.text('Aprender Arcano de Batalha?'), findsOneWidget);
        await tester.tap(find.text('Confirmar Escolha'));
        await tester.pumpAndSettle();

        // Vagas livres zeradas após aprender pelo EvolucaoCubit.
        expect(find.text('1 de 1'), findsOneWidget);
      },
    );

    testWidgets(
      'não gera overflow em tablet paisagem com teclado aberto ao digitar no Pedir ao Sábio',
      (tester) async {
        tester.view.physicalSize = const Size(1333, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetViewInsets);

        await tester.pumpWidget(
          MaterialApp(
            home: SelecaoPoderesScreen(
              personagem: _personagemArcanistaNv2(),
              agentGateway: _FakeMentorGateway(),
              preferenciasIa: _PrefsMemoria(),
              personagemRepository: _RepoMemoria(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('btn_pedir_ao_sabio')));
        await tester.pumpAndSettle();

        // Simula teclado aberto ocupando ~400px na parte inferior (como no tablet em paisagem).
        tester.view.viewInsets = const FakeViewPadding(bottom: 398);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('campo_objetivo_sabio')),
          'Maximizar Bola de Fogo',
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );

    test('proposta vira obsoleta e bloqueia aplicação se o personagem mudou', () async {
      final agente = AgenteCubit<SugestaoBuildLevelUp>();
      addTearDown(agente.close);

      final pAntes = _personagemArcanistaNv2();
      final ctxAntes = ContextoMentorBuilder.dePersonagem(
        personagem: pAntes,
        indiceClasse: 0,
        objetivo: 'Dano arcano',
      );
      await agente.gerar(
        () => MentorBuildService(_FakeMentorGateway()).sugerirPoderes(ctxAntes),
      );
      expect(agente.state, isA<AgenteComProposta<SugestaoBuildLevelUp>>());

      // Personagem mudou antes de clicar em Aplicar.
      final pDepois = _personagemArcanistaNv2(escolhidos: const [_poderMagico]);
      final hashDepois = ContextoMentorBuilder.dePersonagem(
        personagem: pDepois,
        indiceClasse: 0,
        objetivo: 'Dano arcano',
      ).calcularStateHash();

      expect(agente.validarParaAplicar(hashDepois), isNull);
      expect(agente.state, isA<AgenteObsoleta<SugestaoBuildLevelUp>>());
    });
  });
}
