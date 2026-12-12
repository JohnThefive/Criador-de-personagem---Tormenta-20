import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/features/ia/domain/entities/contexto_co_mestre.dart';
import 'package:t20_creator/features/ia/domain/entities/erro_agente.dart';
import 'package:t20_creator/features/ia/domain/entities/proposta_agente.dart';
import 'package:t20_creator/features/ia/domain/ports/agent_gateway.dart';
import 'package:t20_creator/features/ia/domain/services/co_mestre_service.dart';

class _FakeGateway implements AgentGateway {
  final Map<String, dynamic> resposta;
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
    ultimasFerramentas = ferramentas;
    return resposta;
  }
}

const _candidatos = [
  CandidatoAmeacaBestiario(
    id: 'goblin_salteador',
    nome: 'Goblin Salteador',
    ndTexto: '1',
    ndNumerico: 1.0,
    regiao: 'masmorras',
    papel: 'lacaio',
    tipoCriatura: 'Humanoide',
  ),
  CandidatoAmeacaBestiario(
    id: 'orc_chefe',
    nome: 'Orc Chefe',
    ndTexto: '4',
    ndNumerico: 4.0,
    regiao: 'masmorras',
    papel: 'solo',
    tipoCriatura: 'Humanoide',
  ),
  CandidatoAmeacaBestiario(
    id: 'lobo_atroz',
    nome: 'Lobo Atroz',
    ndTexto: '2',
    ndNumerico: 2.0,
    regiao: 'ermos',
    papel: 'solo',
    tipoCriatura: 'Animal',
  ),
];

ContextoEncontroCoMestre _ctxEncontro({
  double nivelMedio = 4.0,
  DificuldadeEncontro dificuldade = DificuldadeEncontro.medio,
  String tema = 'Emboscada na masmorra',
}) => ContextoEncontroCoMestre(
  sessaoId: 'ses_1',
  qtdJogadores: 4,
  nivelMedioGrupo: nivelMedio,
  pvMedioGrupo: 35,
  defesaMediaGrupo: 18,
  dificuldade: dificuldade,
  regiaoFiltro: 'masmorras',
  tema: tema,
  candidatosBestiario: _candidatos,
);

void main() {
  setUp(CoMestreService.limparCache);

  group('CalculadoraNdT20 (Tarefa 3.1)', () {
    test('combina NDs conforme regra oficial T20 (dobrar quantidade = +2 ND)', () {
      const lobo2 = ItemEncontroSugerido(
        ameacaId: 'lobo_atroz',
        nome: 'Lobo Atroz',
        ndTexto: '2',
        ndNumerico: 2.0,
        quantidade: 2,
      );
      expect(CalculadoraNdT20.calcularNdEfetivo([lobo2]), closeTo(4.0, 0.001));
      expect(
        CalculadoraNdT20.calcularNdEfetivo([lobo2.copyWith(quantidade: 4)]),
        closeTo(6.0, 0.001),
      );

      // 1x ND 4 + 2x ND 2 = ND 6
      const orc4 = ItemEncontroSugerido(
        ameacaId: 'orc_chefe',
        nome: 'Orc Chefe',
        ndTexto: '4',
        ndNumerico: 4.0,
        quantidade: 1,
      );
      expect(
        CalculadoraNdT20.calcularNdEfetivo([orc4, lobo2]),
        closeTo(6.0, 0.001),
      );
    });

    test('aplica regra linear para criaturas com ND < 1 (T20 JdA)', () {
      const goblin = ItemEncontroSugerido(
        ameacaId: 'goblin',
        nome: 'Goblin',
        ndTexto: '1/4',
        ndNumerico: 0.25,
        quantidade: 4,
      );
      const bandido = ItemEncontroSugerido(
        ameacaId: 'bandido',
        nome: 'Bandido',
        ndTexto: '1/2',
        ndNumerico: 0.5,
        quantidade: 2,
      );
      const orc1 = ItemEncontroSugerido(
        ameacaId: 'orc',
        nome: 'Orc',
        ndTexto: '1',
        ndNumerico: 1.0,
        quantidade: 1,
      );

      // 2x ND 1/4 = ND 0,5; 4x ND 1/4 = ND 1,0; 2x ND 1/2 = ND 1,0
      expect(
        CalculadoraNdT20.calcularNdEfetivo([goblin.copyWith(quantidade: 2)]),
        closeTo(0.5, 0.001),
      );
      expect(CalculadoraNdT20.calcularNdEfetivo([goblin]), closeTo(1.0, 0.001));
      expect(CalculadoraNdT20.calcularNdEfetivo([bandido]), closeTo(1.0, 0.001));
      // 8x ND 1/4 = dobro de ND 1 = ND 3; 1x ND 1 + 2x ND 1/2 = ND 3
      expect(
        CalculadoraNdT20.calcularNdEfetivo([goblin.copyWith(quantidade: 8)]),
        closeTo(3.0, 0.001),
      );
      expect(
        CalculadoraNdT20.calcularNdEfetivo([orc1, bandido]),
        closeTo(3.0, 0.001),
      );
    });

    test('ajusta ND alvo por tamanho do grupo e dificuldade', () {
      expect(
        CalculadoraNdT20.calcularNdAlvo(
          qtdJogadores: 4,
          nivelMedioGrupo: 5,
          dificuldade: DificuldadeEncontro.medio,
        ),
        5.0,
      );
      expect(
        CalculadoraNdT20.calcularNdAlvo(
          qtdJogadores: 6,
          nivelMedioGrupo: 5,
          dificuldade: DificuldadeEncontro.chefe,
        ),
        8.0,
      );
    });
  });

  group('CoMestreService — RF-IA3 e RF-IA4 (Tarefa 3.1)', () {
    test('descarta ID inventado e repara automaticamente ND acima do orçamento', () async {
      final gw = _FakeGateway({
        'ameacas': [
          {'id': 'DRAGAO_INVENTADO', 'quantidade': 1, 'papel': 'chefe'},
          {'id': 'orc_chefe', 'quantidade': 4, 'papel': 'linha de frente'}, // 4x ND 4 = ND 8 >> alvo 4
        ],
        'ambientacao': 'Tochas tremeluzem no salão úmido.',
        'dicaConducao': 'Use cobertura nas pilastras.',
      });

      final prop = await CoMestreService(gw).gerarEncontro(_ctxEncontro());

      expect(prop.agente, TipoAgente.coMestre);
      expect(prop.origem, OrigemProposta.ia);
      expect(prop.exigeRotuloIa, isTrue);
      expect(prop.conteudo.itens.map((i) => i.ameacaId), ['orc_chefe']);
      // Reparado para caber na tolerância (ND alvo 4.0 + 1.5 = 5.5 -> 1x ND 4 = 4.0)
      expect(
        prop.conteudo.ndEfetivoCalculado,
        lessThanOrEqualTo(prop.conteudo.ndAlvo + CalculadoraNdT20.toleranciaPadrao),
      );
      final codigos = prop.avisos.map((a) => a.codigo).toList();
      expect(codigos, containsAll(['ID_FORA_DO_BESTIARIO', 'ND_REPARADO']));
    });

    test('lança respostaInvalida quando nenhum ID sugerido está no bestiário', () async {
      final gw = _FakeGateway({
        'ameacas': [
          {'id': 'BEHOLDER_5E', 'quantidade': 1},
        ],
      });
      await expectLater(
        () => CoMestreService(gw).gerarEncontro(_ctxEncontro()),
        throwsA(
          isA<ErroAgente>().having(
            (e) => e.tipo,
            'tipo',
            TipoErroAgente.respostaInvalida,
          ),
        ),
      );
    });

    test('RF-IA4 nasce sempre somenteMestre == true e respeita cache de 5 min', () async {
      final gw = _FakeGateway({
        'titulo': 'Carta com Selo de Rubi',
        'conteudo': 'O remetente avisa que o culto agirá no eclipse.',
        'itensChecklist': ['Revelar selo se passarem em Investigação CD 15'],
      });
      const ctx = ContextoNotaCoMestre(
        sessaoId: 'ses_1',
        aventuraNome: 'Sombras de Valkaria',
        resumoGrupo: '4 heróis Nv.4',
        tipo: TipoRascunhoNarrativo.handout,
        tema: 'Carta misteriosa do vilão',
      );

      final service = CoMestreService(gw);
      final prop1 = await service.gerarRascunhoNarrativo(ctx);
      final prop2 = await service.gerarRascunhoNarrativo(ctx);

      expect(prop1.agente, TipoAgente.coMestre);
      expect(prop1.origem, OrigemProposta.ia);
      expect(prop1.conteudo.somenteMestre, isTrue);
      expect(prop1.conteudo.itensChecklist.length, 1);
      expect(prop2, equals(prop1));
      expect(gw.chamadas, 1);
    });

    test('RF-IA3 expõe ferramentas buscar_ameacas, detalhar_ameaca e calcular_nd_encontro', () async {
      final gw = _FakeGateway({
        'ameacas': [
          {'id': 'goblin_salteador', 'quantidade': 2, 'papel': 'flanqueadores'},
        ],
        'ambientacao': 'Emboscada na ponte.',
      });

      final service = CoMestreService(
        gw,
        detalharAmeaca: (id) async => {
          'id': id,
          'nome': 'Goblin Salteador',
          'pv': 20,
          'defesa': 15,
          'ataques': [
            {'nome': 'Adaga', 'bonusAtaque': 7, 'dano': '1d4+2'},
          ],
        },
      );

      await service.gerarEncontro(_ctxEncontro());

      final porNome = {for (final f in gw.ultimasFerramentas) f.nome: f};
      expect(
        porNome.keys,
        containsAll(['buscar_ameacas', 'detalhar_ameaca', 'calcular_nd_encontro']),
      );

      final busca = await porNome['buscar_ameacas']!.executar({
        'ndMin': 0.5,
        'ndMax': 2.0,
        'papel': 'lacaio',
        'tipo': 'Humanoide',
      });
      expect(busca['totalEncontradas'], 1);
      expect((busca['ameacas'] as List).first['id'], 'goblin_salteador');

      final detalhe = await porNome['detalhar_ameaca']!.executar({
        'id': 'goblin_salteador',
      });
      expect(detalhe['pv'], 20);
      expect(detalhe['defesa'], 15);

      final erroDetalhe = await porNome['detalhar_ameaca']!.executar({
        'id': 'dragao_inexistente',
      });
      expect(erroDetalhe['erro'], isNotNull);

      final calcOk = await porNome['calcular_nd_encontro']!.executar({
        'itens': [
          {'id': 'goblin_salteador', 'quantidade': 2},
        ],
      });
      expect(calcOk['ndEfetivo'], 3.0);
      expect(calcOk['dentroDoOrcamento'], isTrue);

      final calcAlto = await porNome['calcular_nd_encontro']!.executar({
        'itens': [
          {'id': 'goblin_salteador', 'quantidade': 8},
        ],
      });
      expect(calcAlto['dentroDoOrcamento'], isFalse);
    });
  });
}
