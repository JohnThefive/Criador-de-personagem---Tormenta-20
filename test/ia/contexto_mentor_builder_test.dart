import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/personagem/atributos.dart';
import 'package:t20_creator/domain/entities/personagem/classe.dart';
import 'package:t20_creator/domain/entities/personagem/classe_do_personagem.dart';
import 'package:t20_creator/domain/entities/personagem/personagem.dart';
import 'package:t20_creator/domain/entities/personagem/poder.dart';
import 'package:t20_creator/domain/services/data_services/call_poderes.dart';
import 'package:t20_creator/domain/services/powers_service/poder_validador_service.dart';
import 'package:t20_creator/features/ia/data/builders/contexto_mentor_builder.dart';
import 'package:t20_creator/features/ia/domain/ports/agent_gateway.dart';
import 'package:t20_creator/features/ia/domain/services/mentor_build_service.dart';

class _CapturandoGateway implements AgentGateway {
  String? promptEnviado;
  String? instrucaoEnviada;

  @override
  Future<Map<String, dynamic>> gerarJson({
    required String instrucaoSistema,
    required String promptUsuario,
    List<FerramentaAgente> ferramentas = const [],
    Duration timeout = const Duration(seconds: 25),
  }) async {
    instrucaoEnviada = instrucaoSistema;
    promptEnviado = promptUsuario;
    return {
      'escolhas': [
        {'id': 'ARCANO_DE_BATALHA', 'motivo': 'Aumenta dano de magias.'},
      ],
    };
  }
}

Classe _classeArcanista() => const Classe(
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
);

void main() {
  group('ContextoMentorBuilder (Tarefa 2.2)', () {
    final poderJaPossuido = const Poder(
      key: 'PODER_MAGICO',
      nome: 'Poder Mágico',
      descricao: 'Você recebe +1 PM por nível de arcanista.',
      nivelMinimo: 1,
    );
    final poderElegivelClasse = const Poder(
      key: 'ARCANO_DE_BATALHA',
      nome: 'Arcano de Batalha',
      descricao:
          'Quando lança uma magia, você soma seu atributo-chave na rolagem de dano. Descrição propositalmente longa para testar compactação acima de cento e vinte caracteres.',
      nivelMinimo: 2,
    );
    final poderBloqueadoNivel = const Poder(
      key: 'ALTA_ARCANA',
      nome: 'Alta Arcana',
      descricao: 'Custo das magias reduzido pela metade.',
      nivelMinimo: 20,
    );
    final poderGeralMagia = const Poder(
      key: 'FOCO_EM_MAGIA',
      nome: 'Foco em Magia',
      descricao: 'Escolha uma magia como Bola de Fogo. Seu custo diminui em -1 PM.',
      tipo: 'poder_geral',
      categoria: 'poder_magia',
      nivelMinimo: 1,
    );

    setUp(() {
      BancoDePoderes.carregarParaTestes({
        'ARCANISTA': [poderJaPossuido, poderElegivelClasse, poderBloqueadoNivel],
      });
      BancoDePoderesGerais.carregarParaTestes(
        combate: const [],
        destino: const [],
        magia: [poderGeralMagia],
        tormenta: const [],
      );
    });

    Personagem criarPersonagem({String anotacoes = ''}) {
      return Personagem(
        id: 'heroi_1',
        nome: 'Ezren',
        atributos: const {
          'FOR': Atributo(nome: 'Força', valor: 0),
          'DES': Atributo(nome: 'Destreza', valor: 1),
          'CON': Atributo(nome: 'Constituição', valor: 1),
          'INT': Atributo(nome: 'Inteligência', valor: 4),
          'SAB': Atributo(nome: 'Sabedoria', valor: 1),
          'CAR': Atributo(nome: 'Carisma', valor: 0),
        },
        anotacoes: anotacoes,
        classes: [
          ClasseDoPersonagem(
            classeDefinicao: _classeArcanista(),
            nivel: 2,
            poderesEscolhidos: [poderJaPossuido],
          ),
        ],
      );
    }

    test('inclui apenas poderes elegíveis e exclui já possuídos ou sem pré-requisito', () {
      final p = criarPersonagem();
      final ctx = ContextoMentorBuilder.dePersonagem(
        personagem: p,
        indiceClasse: 0,
        objetivo: 'Dano de Bola de Fogo',
      );

      final keys = ctx.candidatosLegais.map((c) => c.key).toList();
      expect(keys, containsAll(['ARCANO_DE_BATALHA', 'FOCO_EM_MAGIA']));
      expect(keys, isNot(contains('PODER_MAGICO')));
      expect(keys, isNot(contains('ALTA_ARCANA')));

      // Todos os candidatos passam no PoderValidadorService.
      for (final c in ctx.candidatosLegais) {
        final poder = ContextoMentorBuilder.resolverPoderPorKey(c.key, 'ARCANISTA')!;
        final res = PoderValidadorService.validar(
          personagem: p,
          classeDoPersonagem: p.classes.first,
          poder: poder,
        );
        expect(res.ehElegivel, isTrue, reason: '${c.key} deveria ser elegível');
        expect(c.resumoCurto.length, lessThanOrEqualTo(120));
      }
    });

    test('respeita limite máximo priorizando termos do objetivo e inclui regra de acúmulo no prompt', () async {
      final p = criarPersonagem();
      final ctx = ContextoMentorBuilder.dePersonagem(
        personagem: p,
        indiceClasse: 0,
        objetivo: 'Bola de Fogo',
        maxCandidatos: 1,
      );

      expect(ctx.candidatosLegais.length, 1);
      expect(ctx.candidatosLegais.first.key, 'FOCO_EM_MAGIA');

      // Teste-canário de privacidade: anotações livres do personagem nunca vazam.
      const canario = 'SEGREDO_SOMENTE_MESTRE_CANARIO_991';
      final pComSegredo = criarPersonagem(anotacoes: canario);
      final ctxPriv = ContextoMentorBuilder.dePersonagem(
        personagem: pComSegredo,
        indiceClasse: 0,
        objetivo: 'Dano mágico',
      );
      final gw = _CapturandoGateway();
      await MentorBuildService(gw).sugerirPoderes(ctxPriv);

      expect(gw.promptEnviado, isNot(contains(canario)));
      expect(gw.instrucaoEnviada, contains('mesma fonte'));
    });
  });
}
