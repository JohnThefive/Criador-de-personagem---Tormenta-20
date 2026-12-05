import 'dart:math';
import 'package:t20_creator/domain/services/data_services/call_ameacas.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/combate/monstro.dart';
import 'package:t20_creator/domain/entities/entidade_sessao_lan/sessao_lan_modelos.dart';
import 'package:t20_creator/domain/entities/mestre/modelos_mestre.dart';
import 'package:t20_creator/domain/entities/personagem/atributos.dart';
import 'package:t20_creator/domain/entities/personagem/classe.dart';
import 'package:t20_creator/domain/entities/personagem/classe_do_personagem.dart';
import 'package:t20_creator/domain/entities/personagem/efeito_temporario.dart';
import 'package:t20_creator/domain/entities/personagem/personagem.dart';
import 'package:t20_creator/domain/entities/personagem/raca.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/ficha_state.dart';
import 'package:t20_creator/presentation/controllers/mestre_controller/mestre_cubit.dart';
import 'package:t20_creator/presentation/controllers/mestre_controller/mestre_state.dart';

class _FixedRandom implements Random {
  final int nextIntValue;
  _FixedRandom(this.nextIntValue);
  @override
  bool nextBool() => true;
  @override
  double nextDouble() => 0.5;
  @override
  int nextInt(int max) => nextIntValue % max;
}

Personagem _criarHeroi({
  int nivel = 4,
  int pvAtual = 10,
  int pmAtual = 2,
  List<EfeitoTemporario> efeitos = const [],
  bool punicaoDivina = false,
}) {
  const raca = Raca(
    id: 'humano',
    nome: 'Humano',
    descricaoRaca: 'Versátil',
    icone: 'person',
    modificadores: {},
  );
  const classe = Classe(
    idClasse: 'guerreiro',
    nome: 'Guerreiro',
    pvInicial: 20,
    pvPorNivel: 5,
    pmInicial: 3,
    pmPorNivel: 3,
    proficiencias: [],
    periciasFixas: ['Luta'],
    periciasOpcoes: ['Atletismo'],
    qtdPericiasEscolha: 1,
    descricaoclasse: 'Combatente',
  );
  return Personagem(
    id: 'heroi_1',
    nome: 'Valeros',
    raca: raca,
    classes: [ClasseDoPersonagem(classeDefinicao: classe, nivel: nivel)],
    atributos: const {
      'FOR': Atributo(nome: 'FOR', valor: 3),
      'DES': Atributo(nome: 'DES', valor: 1),
      'CON': Atributo(nome: 'CON', valor: 2),
      'INT': Atributo(nome: 'INT', valor: 0),
      'SAB': Atributo(nome: 'SAB', valor: 0),
      'CAR': Atributo(nome: 'CAR', valor: 0),
    },
    pvAtual: pvAtual,
    pmAtual: pmAtual,
    efeitosTemporarios: efeitos,
    punicaoDivinaAtiva: punicaoDivina,
  );
}

MestreCubit _criarMestreComHeroiEInimigo({
  List<String> condicoesHeroi = const [],
  List<String> condicoesInimigo = const [],
  int pvHeroi = 10,
  int pvMaxHeroi = 40,
  int pmHeroi = 2,
  int pmMaxHeroi = 15,
  int defesaHeroi = 16,
  String? monstroAlvoId,
  Posicao2D posHeroi = const Posicao2D(2, 2),
  Posicao2D posInimigo = const Posicao2D(3, 2),
}) {
  final mapa = MapaBatalhaMestre(
    id: 'mapa_1',
    nome: 'Arena Teste',
    largura: 10,
    altura: 10,
    tokens: [
      TokenNoMapa(
        id: 'heroi_1',
        nome: 'Valeros',
        ehHeroi: true,
        posicao: posHeroi,
        pvAtual: pvHeroi,
        pvMax: pvMaxHeroi,
        pmAtual: pmHeroi,
        pmMax: pmMaxHeroi,
        defesa: defesaHeroi,
        deslocamentoMetros: 9.0,
        condicoes: condicoesHeroi,
      ),
      TokenNoMapa(
        id: 'goblin_1',
        nome: 'Goblin',
        monstroId: monstroAlvoId,
        ehHeroi: false,
        posicao: posInimigo,
        pvAtual: 8,
        pvMax: 12,
        pmAtual: 0,
        pmMax: 0,
        defesa: 14,
        deslocamentoMetros: 9.0,
        condicoes: condicoesInimigo,
      ),
    ],
  );
  final sessao = SessaoJogo(
    id: 'ses_1',
    numero: 1,
    titulo: 'Sessão 1',
    elenco: [
      ElencoSessaoEntry(
        characterId: 'heroi_1',
        nomePersonagem: 'Valeros',
        nomeJogador: 'João',
        classeResumo: 'Guerreiro 4',
        pvAtual: pvHeroi,
        pvMax: pvMaxHeroi,
        pmAtual: pmHeroi,
        pmMax: pmMaxHeroi,
        defesa: defesaHeroi,
        deslocamentoMetros: 9.0,
      ),
    ],
  );
  final aventura = AventuraMestre(
    id: 'av_1',
    nome: 'Aventura 1',
    sessoes: [sessao],
    mapas: [mapa],
  );
  final campanha = CampanhaMestre(
    id: 'camp_1',
    nome: 'Campanha Teste',
    aventuras: [aventura],
  );
  final cubit = MestreCubit();
  cubit.emit(
    MestreState(
      campanhas: [campanha],
      campanhaSelecionadaId: campanha.id,
      aventuraSelecionadaId: aventura.id,
      sessaoSelecionadaId: sessao.id,
      mapaSelecionadoId: mapa.id,
    ),
  );
  return cubit;
}

void main() {
  test('Mordida do compêndio aplica RD apenas à parcela de fogo no mapa', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await BancoDeAmeacas.carregar();
    final cao = (await BancoDeAmeacas.getByIdAsync('cao_do_inferno'))!;
    final alvo = (await BancoDeAmeacas.getByIdAsync('centopeia_dragao'))!;
    expect(alvo.rd['fogo'], 10);
    final mordida = AtaqueMonstro.fromJson(cao.ataques.firstWhere((a) => a.nome == 'Mordida').toJson());
    expect(mordida.parcelasExtras.single, (dano: '2d6', tipo: 'fogo'));
    final mestre = _criarMestreComHeroiEInimigo(monstroAlvoId: alvo.id);
    addTearDown(mestre.close);
    mestre.executarAtaqueMonstroNoMapa(atacanteId: 'heroi_1', alvoId: 'goblin_1',
        ataque: mordida, random: _FixedRandom(17));
    // d20 = 18. Cada d6 = 6. Perfuração 18 + fogo (12 - 10).
    expect(mestre.state.mapaAtual!.tokens.last.pvAtual, 8 - 20);
  });

  group('Sincronização Ficha ↔ LAN (condições e deslocamento)', () {
    test('fromFichaState inclui condições ativas e deslocamento efetivo', () {
      final heroi = _criarHeroi(
        efeitos: const [
          EfeitoTemporario(id: 'c1', nome: 'Caído', ativo: true),
          EfeitoTemporario(id: 'c2', nome: 'Abalado', ativo: false),
          EfeitoTemporario(id: 'c3', nome: 'Cego', ativo: true),
        ],
      );
      final dto = AtualizacaoPersonagemSessao.fromFichaState(
        FichaState(personagem: heroi),
      );
      expect(dto.condicoes, equals(['Caído', 'Cego']));
      expect(dto.deslocamentoMetros, equals(heroi.deslocamentoEfetivoMetros));

      final cubit = _criarMestreComHeroiEInimigo();
      cubit.aplicarAtualizacaoPersonagemLan(dto);
      final token = cubit.state.mapaAtual!.tokens
          .firstWhere((t) => t.id == 'heroi_1');
      expect(token.condicoes, equals(['Caído', 'Cego']));
      cubit.close();
    });
  });

  group('Modo Mestre — Descanso do Grupo (T20 JdA)', () {
    test('Ruim, Normal, Confortável, Luxuoso e 100% recuperam apenas heróis', () {
      final cubit = _criarMestreComHeroiEInimigo(
        pvHeroi: 10,
        pvMaxHeroi: 40,
        pmHeroi: 2,
        pmMaxHeroi: 15,
      );

      // Nível 4 -> Ruim (0.5x) = +2 PV/PM
      final qtdRuim = cubit.aplicarDescansoGrupo(
        multiplicador: 0.5,
        rotulo: 'Descanso Ruim',
      );
      expect(qtdRuim, 1);
      var heroi = cubit.state.mapaAtual!.tokens.firstWhere((t) => t.ehHeroi);
      var goblin = cubit.state.mapaAtual!.tokens.firstWhere((t) => !t.ehHeroi);
      expect(heroi.pvAtual, 12);
      expect(heroi.pmAtual, 4);
      expect(goblin.pvAtual, 8); // inimigo não descansa

      // Normal (1x) = +4 PV/PM -> 16 PV, 8 PM
      cubit.aplicarDescansoGrupo(multiplicador: 1.0, rotulo: 'Descanso Normal');
      heroi = cubit.state.mapaAtual!.tokens.firstWhere((t) => t.ehHeroi);
      expect(heroi.pvAtual, 16);
      expect(heroi.pmAtual, 8);

      // Luxuoso (3x) = +12 PV/PM -> 28 PV, 15 PM (teto)
      cubit.aplicarDescansoGrupo(multiplicador: 3.0, rotulo: 'Descanso Luxuoso');
      heroi = cubit.state.mapaAtual!.tokens.firstWhere((t) => t.ehHeroi);
      expect(heroi.pvAtual, 28);
      expect(heroi.pmAtual, 15);

      // 100% -> 40 PV, 15 PM e sincronizado no elenco
      cubit.aplicarDescansoGrupo(
        multiplicador: 1.0,
        rotulo: 'Recuperação Total',
        recuperacaoTotal: true,
      );
      heroi = cubit.state.mapaAtual!.tokens.firstWhere((t) => t.ehHeroi);
      final elenco = cubit.state.sessaoAtual!.elenco.first;
      expect(heroi.pvAtual, 40);
      expect(heroi.pmAtual, 15);
      expect(elenco.pvAtual, 40);
      expect(elenco.pmAtual, 15);

      cubit.close();
    });
  });

  group('Combate LAN e Arena — Regras de Condições e Punição Divina', () {
    test('Token Caído no mapa LAN tem deslocamento reduzido para 1,5m', () {
      final cubit = _criarMestreComHeroiEInimigo(
        condicoesHeroi: const ['Caído'],
        posHeroi: const Posicao2D(4, 4),
        posInimigo: const Posicao2D(9, 9),
      );
      final token = cubit.state.mapaAtual!.tokens.first;
      cubit.aoClicarTokenNoMapa(token);
      // 1,5m = 1 quadrado de distância máxima
      expect(cubit.state.celulasAlcancaveisToken.isNotEmpty, isTrue);
      for (final pos in cubit.state.celulasAlcancaveisToken) {
        final dx = (pos.x - 4).abs();
        final dy = (pos.y - 4).abs();
        expect(max(dx, dy), lessThanOrEqualTo(1));
      }
      cubit.close();
    });

    test('Alvo Caído recebe -5 Defesa contra CaC e +5 contra Distância no mapa LAN', () {
      // d20 = 10 (nextInt(20) = 9 -> 9 + 1 = 10) + bonus 2 = 12
      // Defesa base = 16; Caído CaC => 11 (acerta com 12); Caído Dist => 21 (erra com 12)
      final cubitCac = _criarMestreComHeroiEInimigo(
        condicoesHeroi: const ['Caído'],
        defesaHeroi: 16,
      );
      final msgCac = cubitCac.executarAtaqueMonstroNoMapa(
        atacanteId: 'goblin_1',
        alvoId: 'heroi_1',
        ataque: const AtaqueMonstro(
          nome: 'Adaga',
          bonusAtaque: 2,
          dano: '1d4',
          alcance: 'Corpo a corpo',
        ),
        random: _FixedRandom(9),
      );
      expect(msgCac, contains('acertou'));
      cubitCac.close();

      final cubitDist = _criarMestreComHeroiEInimigo(
        condicoesHeroi: const ['Caído'],
        defesaHeroi: 16,
      );
      final msgDist = cubitDist.executarAtaqueMonstroNoMapa(
        atacanteId: 'goblin_1',
        alvoId: 'heroi_1',
        ataque: const AtaqueMonstro(
          nome: 'Arco Curto',
          bonusAtaque: 2,
          dano: '1d6',
          alcance: 'Curto',
        ),
        random: _FixedRandom(9),
      );
      expect(msgDist, contains('errou'));
      cubitDist.close();
    });

    test('CombatenteJogador.doPersonagem herda condições ativas, Caído (1,5m) e Punição Divina', () {
      final heroi = _criarHeroi(
        pmAtual: 10,
        punicaoDivina: true,
        efeitos: const [
          EfeitoTemporario(id: 'e1', nome: 'Caído', ativo: true),
          EfeitoTemporario(id: 'e2', nome: 'Cego', ativo: true),
        ],
      );
      final combatente = CombatenteJogador.doPersonagem(heroi);
      expect(combatente.pmAtual, 0);
      expect(combatente.estaCaido, isTrue);
      expect(combatente.estaCego, isTrue);
      expect(combatente.deslocamentoEfetivoTurnoMetros, 1.5);
    });
  });
}
