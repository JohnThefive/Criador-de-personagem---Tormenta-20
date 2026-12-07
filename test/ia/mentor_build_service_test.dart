import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/features/ia/domain/entities/contexto_mentor.dart';
import 'package:t20_creator/features/ia/domain/entities/erro_agente.dart';
import 'package:t20_creator/features/ia/domain/entities/proposta_agente.dart';
import 'package:t20_creator/features/ia/domain/ports/agent_gateway.dart';
import 'package:t20_creator/features/ia/domain/services/mentor_build_service.dart';

class _FakeGateway implements AgentGateway {
  final Map<String, dynamic> resposta;
  String? ultimoPrompt;
  List<FerramentaAgente> ultimasFerramentas = const [];
  int chamadas = 0;

  _FakeGateway(this.resposta);

  @override
  Future<Map<String, dynamic>> gerarJson({
    required String instrucaoSistema,
    required String promptUsuario,
    List<FerramentaAgente> ferramentas = const [],
    Duration timeout = const Duration(seconds: 45),
  }) async {
    chamadas++;
    ultimoPrompt = promptUsuario;
    ultimasFerramentas = ferramentas;
    return resposta;
  }
}

const _candidatos = [
  CandidatoPoderLegal(
    key: 'ARCANO_DE_BATALHA',
    nome: 'Arcano de Batalha',
    categoria: 'Arcanista',
    resumoCurto: 'Soma atributo-chave no dano de magias.',
  ),
  CandidatoPoderLegal(
    key: 'FOCO_EM_MAGIA',
    nome: 'Foco em Magia',
    categoria: 'Magia',
    resumoCurto: 'Reduz custo em -1 PM de uma magia escolhida.',
  ),
  CandidatoPoderLegal(
    key: 'PODER_MAGICO',
    nome: 'Poder Mágico',
    categoria: 'Arcanista',
    resumoCurto: '+1 PM por nível de arcanista.',
  ),
];

ContextoMentorLevelUp _ctx({
  List<CandidatoPoderLegal> candidatos = _candidatos,
  List<String> possuidos = const [],
  String objetivo = 'Maximizar dano de Bola de Fogo',
}) => ContextoMentorLevelUp(
  personagemId: 'p1',
  classeId: 'ARCANISTA',
  classeNome: 'Arcanista',
  nivelClasse: 2,
  nivelTotal: 2,
  racaNome: 'Qareen',
  caminhoNome: 'Feiticeiro',
  atributos: const {'FOR': -1, 'DES': 1, 'CON': 2, 'INT': 1, 'SAB': 0, 'CAR': 4},
  poderesPossuidos: possuidos,
  magiasPossuidas: const ['Seta Infalível de Talude'],
  poderesPendentes: 1,
  objetivo: objetivo,
  candidatosLegais: candidatos,
);

void main() {
  group('MentorBuildService (Tarefa 2.1)', () {
    setUp(MentorBuildService.limparCache);

    test('retorna Top 3 válidos com origem IA e exigeRotuloIa = true', () async {
      final gw = _FakeGateway({
        'escolhas': [
          {
            'id': 'ARCANO_DE_BATALHA',
            'motivo': 'Aumenta direto o dano de suas magias.',
            'sinergia': 'Combina com Carisma +4.',
          },
          {
            'id': 'foco_em_magia', // case-insensitive normalizado
            'motivo': 'Economiza PM em magias repetidas.',
          },
          {
            'id': 'PODER_MAGICO',
            'motivo': 'Mais PM para aprimorar Bola de Fogo.',
          },
        ],
      });

      final service = MentorBuildService(gw);
      final prop = await service.sugerirPoderes(_ctx());

      expect(prop.agente, TipoAgente.mentor);
      expect(prop.origem, OrigemProposta.ia);
      expect(prop.exigeRotuloIa, isTrue);
      expect(prop.avisos, isEmpty);
      expect(
        prop.conteudo.escolhas.map((e) => e.poderKey),
        ['ARCANO_DE_BATALHA', 'FOCO_EM_MAGIA', 'PODER_MAGICO'],
      );
      expect(gw.ultimoPrompt, contains('<objetivo_jogador>'));
    });

    test('descarta IDs inventados fora da lista legal e anexa aviso', () async {
      final gw = _FakeGateway({
        'escolhas': [
          {'id': 'PODER_INVENTADO_5E', 'motivo': 'Alucinação'},
          {'id': 'ARCANO_DE_BATALHA', 'motivo': 'Válido'},
        ],
      });

      final prop = await MentorBuildService(gw).sugerirPoderes(_ctx());
      expect(prop.conteudo.escolhas.length, 1);
      expect(prop.conteudo.escolhas.first.poderKey, 'ARCANO_DE_BATALHA');
      expect(prop.avisos.map((a) => a.codigo), contains('ID_FORA_DO_CATALOGO'));
    });

    test('lança ErroAgente(respostaInvalida) se nenhum ID retornado for legal', () async {
      final gw = _FakeGateway({
        'escolhas': [
          {'id': 'INEXISTENTE', 'motivo': 'Não existe'},
        ],
      });

      await expectLater(
        () => MentorBuildService(gw).sugerirPoderes(_ctx()),
        throwsA(
          isA<ErroAgente>().having(
            (e) => e.tipo,
            'tipo',
            TipoErroAgente.respostaInvalida,
          ),
        ),
      );
    });

    test('lança ErroAgente(estadoInvalido) quando não há candidatos legais', () async {
      final gw = _FakeGateway({'escolhas': []});
      await expectLater(
        () => MentorBuildService(gw).sugerirPoderes(_ctx(candidatos: const [])),
        throwsA(
          isA<ErroAgente>().having(
            (e) => e.tipo,
            'tipo',
            TipoErroAgente.estadoInvalido,
          ),
        ),
      );
    });

    test('calcularStateHash muda quando poderes possuídos mudam', () {
      final h1 = _ctx(possuidos: const []).calcularStateHash();
      final h2 = _ctx(possuidos: const ['PODER_MAGICO']).calcularStateHash();
      expect(h1, isNot(h2));
    });

    test('cache de 5 min evita chamadas repetidas e expira após TTL ou novo objetivo', () async {
      var agora = DateTime(2026, 12, 1, 3, 0);
      final gw = _FakeGateway({
        'escolhas': [
          {'id': 'ARCANO_DE_BATALHA', 'motivo': 'Dano extra.'},
        ],
      });
      final service = MentorBuildService(gw, relogio: () => agora);

      await service.sugerirPoderes(_ctx());
      await service.sugerirPoderes(_ctx()); // hit
      expect(gw.chamadas, 1);

      await service.sugerirPoderes(_ctx(objetivo: 'Tanque')); // objetivo novo -> miss
      expect(gw.chamadas, 2);

      agora = agora.add(const Duration(minutes: 6)); // TTL expirado -> miss
      await service.sugerirPoderes(_ctx());
      expect(gw.chamadas, 3);
    });

    test('expõe ferramentas obter_estado_personagem, buscar_poderes_elegiveis e detalhar_poder', () async {
      const escriba = CandidatoPoderLegal(
        key: 'ESCRIBA_ARCANO',
        nome: 'Escriba Arcano',
        categoria: 'Arcanista',
        resumoCurto: 'Você pode aprender magias copiando pergaminhos.',
        descricaoCompleta:
            'Você pode aprender magias copiando os textos de pergaminhos e grimórios de outros magos. Aprender uma magia dessa forma exige um dia de trabalho e T\$ 250 por PM que a magia custa.',
        preRequisitoTexto: 'Mago, treinado em Ofício (escriba)',
      );
      final ctx = ContextoMentorLevelUp(
        personagemId: 'p_mago',
        classeId: 'ARCANISTA',
        classeNome: 'Arcanista',
        nivelClasse: 2,
        nivelTotal: 2,
        racaNome: 'Elfo',
        caminhoNome: 'Mago',
        atributos: const {'FOR': 0, 'DES': 2, 'CON': 1, 'INT': 5, 'SAB': 1, 'CAR': 0},
        periciasTreinadas: const ['Misticismo', 'Ofício (Escriba)', 'Vontade'],
        poderesPossuidos: const [],
        magiasPossuidas: const ['Seta Infalível de Talude'],
        poderesPendentes: 1,
        objetivo: 'Aprender mais magias',
        candidatosLegais: const [..._candidatos, escriba],
      );

      final gw = _FakeGateway({
        'escolhas': [
          {'id': 'ESCRIBA_ARCANO', 'motivo': 'Aproveita Ofício (Escriba) para expandir grimório.'},
        ],
      });
      final prop = await MentorBuildService(gw).sugerirPoderes(ctx);

      expect(prop.conteudo.escolhas.first.poderKey, 'ESCRIBA_ARCANO');
      final porNome = {for (final f in gw.ultimasFerramentas) f.nome: f};
      expect(
        porNome.keys,
        containsAll(['obter_estado_personagem', 'buscar_poderes_elegiveis', 'detalhar_poder']),
      );

      final estado = await porNome['obter_estado_personagem']!.executar(const {});
      expect(estado['periciasTreinadas'], contains('Ofício (Escriba)'));
      expect(estado['caminho'], 'Mago');

      final busca = await porNome['buscar_poderes_elegiveis']!.executar({
        'categoria': 'Arcanista',
        'termo': 'escriba',
      });
      expect(busca['totalEncontrados'], 1);
      expect((busca['poderes'] as List).first['id'], 'ESCRIBA_ARCANO');

      final detalhe = await porNome['detalhar_poder']!.executar({'key': 'escriba_arcano'});
      expect(detalhe['descricaoCompleta'], contains('T\$ 250 por PM'));
      expect(detalhe['preRequisito'], contains('Ofício (escriba)'));

      final invalido = await porNome['detalhar_poder']!.executar({'key': 'NAO_ELEGIVEL'});
      expect(invalido['erro'], isNotNull);
    });
  });
}
