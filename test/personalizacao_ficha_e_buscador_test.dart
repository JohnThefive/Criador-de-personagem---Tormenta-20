import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/equipamento/protecao.dart';
import 'package:t20_creator/domain/entities/magia/magia.dart';
import 'package:t20_creator/domain/entities/personagem/atributos.dart';
import 'package:t20_creator/domain/entities/personagem/classe.dart';
import 'package:t20_creator/domain/entities/personagem/classe_do_personagem.dart';
import 'package:t20_creator/domain/entities/personagem/personagem.dart';
import 'package:t20_creator/domain/entities/personagem/poder.dart';
import 'package:t20_creator/domain/entities/personagem/raca.dart';
import 'package:t20_creator/domain/repositories/i_personagem_repository.dart';
import 'package:t20_creator/domain/services/data_services/call_classes.dart';
import 'package:t20_creator/domain/services/data_services/call_divindades.dart';
import 'package:t20_creator/domain/services/data_services/call_magias.dart';
import 'package:t20_creator/domain/services/data_services/call_poderes.dart';
import 'package:t20_creator/domain/services/data_services/call_racas.dart';
import 'package:t20_creator/domain/services/ficha_services/buscador_regras_service.dart';
import 'package:t20_creator/domain/services/ficha_services/personagem_storage_service.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/evolucao_cubit.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/ficha_cubit.dart';

class _FakePersonagemRepo implements IPersonagemRepository {
  Personagem? ultimoSalvo;

  @override
  Future<void> excluir(String id) async {}

  @override
  Future<Personagem?> obterPorId(String id) async => ultimoSalvo;

  @override
  Future<List<Personagem>> obterTodos() async =>
      ultimoSalvo == null ? [] : [ultimoSalvo!];

  @override
  Future<void> salvar(Personagem personagem) async {
    ultimoSalvo = personagem;
  }
}

void main() {
  final racaGolem = Raca(
    id: 'golem',
    nome: 'Golem',
    descricaoRaca: 'Construto',
    icone: 'golem',
    modificadores: const {'FOR': 2, 'CON': 1, 'CAR': -1},
    habilidadesRaca: const {},
  );
  final racaHumano = Raca(
    id: 'humano',
    nome: 'Humano',
    descricaoRaca: 'Versátil',
    icone: 'humano',
    modificadores: const {},
    habilidadesRaca: const {},
  );
  final classeCacador = Classe(
    idClasse: 'cacador',
    nome: 'Caçador',
    pvInicial: 16,
    pvPorNivel: 4,
    pmInicial: 4,
    pmPorNivel: 4,
    periciasFixas: const ['LUTA'],
    periciasOpcoes: const [],
    qtdPericiasEscolha: 4,
    descricaoclasse: 'Rastreador',
    proficiencias: const [],
    tabelaDeProgressao: const {},
  );

  Personagem criarHeroi({
    Raca? raca,
    int nivel = 2,
    Protecao? armadura,
    double? deslocamentoCustom,
    Map<String, int> outrosAtrib = const {},
    int outrosPV = 0,
    int outrosPM = 0,
  }) {
    return Personagem(
      id: 'hero_1',
      nome: 'Krag',
      raca: raca ?? racaGolem,
      atributos: const {
        'FOR': Atributo(nome: 'Força', valor: 2),
        'DES': Atributo(nome: 'Destreza', valor: 1),
        'CON': Atributo(nome: 'Constituição', valor: 2),
        'INT': Atributo(nome: 'Inteligência', valor: 0),
        'SAB': Atributo(nome: 'Sabedoria', valor: 1),
        'CAR': Atributo(nome: 'Carisma', valor: 0),
      },
      classes: [
        ClasseDoPersonagem(classeDefinicao: classeCacador, nivel: nivel),
      ],
      armaduraEquipada: armadura,
      deslocamentoCustomMetros: deslocamentoCustom,
      outrosBonusAtributos: outrosAtrib,
      outrosBonusPV: outrosPV,
      outrosBonusPM: outrosPM,
    );
  }

  group('Pilar 1: Deslocamento personalizável + Motor de Combate', () {
    test(
      'Golem mantém 6m como sugestão racial, aceita customização e propaga para CombatenteJogador',
      () async {
        final repo = _FakePersonagemRepo();
        final golem = criarHeroi(raca: racaGolem);

        expect(golem.deslocamentoRacialSugeridoMetros, 6.0);
        expect(golem.deslocamentoEfetivoMetros, 6.0);
        expect(CombatenteJogador.doPersonagem(golem).deslocamentoMetros, 6.0);

        final cubit = FichaCubit(
          personagemInicial: golem,
          repository: repo,
          debounceDuration: Duration.zero,
        );

        await cubit.definirDeslocamentoCustom(10.5);
        expect(cubit.personagem.usaDeslocamentoCustomizado, isTrue);
        expect(cubit.personagem.deslocamentoEfetivoMetros, 10.5);
        expect(cubit.personagem.deslocamentoEfetivoFormatado, '10,5m');
        expect(
          CombatenteJogador.doPersonagem(cubit.personagem).deslocamentoMetros,
          10.5,
        );

        await cubit.definirDeslocamentoCustom(null);
        expect(cubit.personagem.usaDeslocamentoCustomizado, isFalse);
        expect(cubit.personagem.deslocamentoEfetivoMetros, 6.0);
        await cubit.close();
      },
    );

    test(
      'Armadura pesada continua reduzindo -3m sobre deslocamento customizado de raça não imune',
      () {
        final armaduraPesada = Protecao(
          key: 'ARMADURA_COMPLETA',
          nome: 'Armadura Completa',
          descricao: 'Armadura pesada de placas.',
          tipo: TipoProtecao.armaduraPesada,
          bonusDefesa: 10,
          penalidadeArmadura: -5,
          precoEmTibares: 3000,
          espacos: 5,
        );
        final humano = criarHeroi(
          raca: racaHumano,
          armadura: armaduraPesada,
          deslocamentoCustom: 12.0,
        );

        expect(humano.sofreReducaoDeslocamentoArmaduraOuCarga, isTrue);
        expect(humano.deslocamentoBaseMetros, 12.0);
        expect(humano.deslocamentoEfetivoMetros, 9.0);
        expect(CombatenteJogador.doPersonagem(humano).deslocamentoMetros, 9.0);
      },
    );
  });

  group('Pilar 2: BuscadorRegrasService', () {
    setUp(() {
      BancoDePoderesGerais.carregarParaTestes(
        combate: const [
          Poder(
            key: 'ESTILO_UMA_ARMA',
            nome: 'Estilo de Uma Arma',
            descricao:
                'Você recebe +2 na margem de ameaça e +1 no multiplicador de crítico.',
            categoria: 'poder_combate',
          ),
        ],
      );
      BancoDePoderes.carregarParaTestes({
        'CACADOR': const [
          Poder(
            key: 'CAMINHO_DOS_ERMOS',
            nome: 'Caminho dos Ermos',
            descricao: 'Aumenta seu deslocamento em +3m em terreno natural.',
            nivelMinimo: 2,
          ),
        ],
        'GUERREIRO': const [
          Poder(
            key: 'GOLPE_ESPECIAL',
            nome: 'Golpe Especial',
            descricao: 'Aumenta o multiplicador de crítico do ataque em +1.',
            nivelMinimo: 5,
          ),
        ],
      });
      BancoDeDivindades.carregarParaTestes(const []);
      BancoDeMagias.carregarParaTestes(const [
        Magia(
          id: 'velocidade',
          nome: 'Velocidade',
          tipo: 'arcana',
          circulo: 2,
          escola: 'transmutacao',
          execucao: ExecucaoMagia(tipo: 'padrao'),
          alcance: AlcanceMagia(tipo: 'curto'),
          efeito: EfeitoMagia(tipo: 'alvo'),
          duracao: DuracaoMagia(tipo: 'sustentada'),
          descricao: 'Concede uma ação extra e aumenta o deslocamento.',
          aprimoramentos: [],
        ),
      ]);
    });

    test(
      'Filtro de multiplicador de crítico retorna poderes, melhorias e diferencia elegibilidade',
      () {
        final heroi = criarHeroi(nivel: 2);
        final res = BuscadorRegrasService.buscar(
          efeito: FiltroEfeitoRegra.multiplicadorCritico,
          personagem: heroi,
        );

        final titulos = res.map((r) => r.titulo).toList();
        expect(titulos, contains('Estilo de Uma Arma'));
        expect(titulos, contains('Maciça'));
        expect(titulos, contains('Golpe Especial'));

        final estilo = res.firstWhere((r) => r.titulo == 'Estilo de Uma Arma');
        final golpe = res.firstWhere((r) => r.titulo == 'Golpe Especial');
        expect(estilo.statusRegra, StatusRegraItem.elegivel);
        expect(golpe.statusRegra, StatusRegraItem.restrito);
      },
    );

    test('Busca textual sem acentos encontra poderes e magias', () {
      final res = BuscadorRegrasService.buscar(query: 'critico multiplicador');
      expect(res.any((r) => r.titulo == 'Estilo de Uma Arma'), isTrue);
      expect(res.any((r) => r.titulo == 'Maciça'), isTrue);

      final resDesl = BuscadorRegrasService.buscar(query: 'deslocamento');
      expect(resDesl.any((r) => r.titulo == 'Caminho dos Ermos'), isTrue);
      expect(resDesl.any((r) => r.titulo == 'Velocidade'), isTrue);
    });
  });

  group('Pilar 3: Personalização pós-criação e persistência', () {
    test(
      'Outros em Atributos, PV/PM Máx, Deslocamento e Poder Customizado persistem em JSON',
      () async {
        BancoDeRacas.carregarParaTestes([racaGolem]);
        BancoDeClasses.carregarParaTestes([classeCacador]);
        BancoDePoderesGerais.carregarParaTestes();
        BancoDePoderes.carregarParaTestes({});

        final repo = _FakePersonagemRepo();
        final cubit = FichaCubit(
          personagemInicial: criarHeroi(),
          repository: repo,
          debounceDuration: Duration.zero,
        );

        final forAntes = cubit.personagem.getValorFinal('FOR');
        final pvAntes = cubit.personagem.pvTotal;
        final pmAntes = cubit.personagem.pmTotal;

        await cubit.definirOutrosBonusAtributo('FOR', 2);
        await cubit.definirOutrosBonusPV(7);
        await cubit.definirOutrosBonusPM(3);
        await cubit.definirDeslocamentoCustom(9.0);
        await cubit.adicionarPoderExtra(
          const Poder(
            key: 'CUSTOM_PASSO_LEVE',
            nome: 'Passo Leve',
            descricao: 'Habilidade de distinção da campanha.',
            categoria: 'customizado',
          ),
        );

        expect(cubit.personagem.getValorFinal('FOR'), forAntes + 2);
        expect(cubit.personagem.pvTotal, pvAntes + 7);
        expect(cubit.personagem.pmTotal, pmAntes + 3);
        expect(cubit.personagem.deslocamentoEfetivoMetros, 9.0);

        final jsonStr = PersonagemStorageService.personagemToJson(
          cubit.personagem,
        );
        final restaurado = PersonagemStorageService.personagemFromJson(jsonStr);

        expect(restaurado.getValorFinal('FOR'), forAntes + 2);
        expect(restaurado.outrosBonusPV, 7);
        expect(restaurado.outrosBonusPM, 3);
        expect(restaurado.deslocamentoCustomMetros, 9.0);
        expect(
          restaurado.poderesGerais.any((p) => p.key == 'CUSTOM_PASSO_LEVE'),
          isTrue,
        );
        await cubit.close();
      },
    );

    test(
      'EvolucaoCubit em modoLivre permite aprender poder fora de slot/pré-requisito',
      () async {
        const poderAlto = Poder(
          key: 'PODER_NV10',
          nome: 'Poder Avançado',
          descricao: 'Exige nível 10.',
          nivelMinimo: 10,
        );
        BancoDePoderes.carregarParaTestes({
          'CACADOR': const [poderAlto],
        });
        final repo = _FakePersonagemRepo();
        final cubit = EvolucaoCubit(
          personagem: criarHeroi(nivel: 1),
          repository: repo,
        );

        // Modo estrito bloqueia
        await cubit.aprenderPoder(poderAlto);
        expect(cubit.state.personagem.classes.first.poderesEscolhidos, isEmpty);

        // Modo livre permite e preserva a informação de elegibilidade nos itens
        cubit.alternarModoLivre(true);
        await cubit.aprenderPoder(poderAlto);
        expect(
          cubit.state.personagem.classes.first.poderesEscolhidos
              .any((p) => p.key == 'PODER_NV10'),
          isTrue,
        );

        await cubit.adicionarPoderCustomizado(
          nome: 'Bênção do Mestre',
          descricao: '+1 em testes de Sobrevivência.',
        );
        expect(
          cubit.state.personagem.poderesGerais
              .any((p) => p.nome == 'Bênção do Mestre'),
          isTrue,
        );
        await cubit.close();
      },
    );
  });
}
