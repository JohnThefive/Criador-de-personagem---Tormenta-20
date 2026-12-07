import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/combate/monstro.dart';
import 'package:t20_creator/domain/entities/equipamento/arma.dart';
import 'package:t20_creator/domain/entities/equipamento/protecao.dart';
import 'package:t20_creator/domain/entities/personagem/atributos.dart';
import 'package:t20_creator/domain/entities/personagem/classe.dart';
import 'package:t20_creator/domain/entities/personagem/classe_do_personagem.dart';
import 'package:t20_creator/domain/entities/personagem/personagem.dart';
import 'package:t20_creator/domain/entities/personagem/poder.dart';
import 'package:t20_creator/domain/entities/personagem/raca.dart';
import 'package:t20_creator/domain/services/combate_services/calculadora_tatica_t20.dart';
import 'package:t20_creator/domain/services/combate_services/dice_roll_service.dart';
import 'package:t20_creator/domain/services/combate_services/motor_ataque_generico_service.dart';
import 'package:t20_creator/domain/services/ficha_services/calculo_ficha_service.dart';
import 'package:t20_creator/presentation/controllers/combate_controller/combate_cubit.dart';

Classe _classe(String id, String nome) => Classe(
      idClasse: id,
      nome: nome,
      pvInicial: 20,
      pvPorNivel: 5,
      pmInicial: 3,
      pmPorNivel: 3,
      proficiencias: const [],
      periciasFixas: const ['Luta'],
      periciasOpcoes: const [],
      qtdPericiasEscolha: 0,
      descricaoclasse: nome,
    );

const _espadaLonga = Arma(
  key: 'espada_longa',
  nome: 'Espada Longa',
  proficiencia: ProficienciaArma.marcial,
  empunhadura: EmpunhaduraArma.umaMao,
  proposito: PropositoArma.corpoACorpo,
  dano: '1d8',
  margemAmeaca: 19,
  multiplicadorCritico: 2,
  alcance: '1,5m',
  tipoDano: TipoDanoArma.corte,
  espacos: 1,
  precoTibar: 15,
  descricao: 'Espada padrão.',
);

const _adaga = Arma(
  key: 'adaga',
  nome: 'Adaga',
  proficiencia: ProficienciaArma.simples,
  empunhadura: EmpunhaduraArma.leve,
  proposito: PropositoArma.corpoACorpo,
  dano: '1d4',
  margemAmeaca: 19,
  multiplicadorCritico: 2,
  alcance: '1,5m',
  tipoDano: TipoDanoArma.perfuracao,
  espacos: 1,
  precoTibar: 2,
  descricao: 'Arma leve.',
);

void main() {
  group('Armas naturais raciais e Briga (Lutador)', () {
    test('Minotauro recebe Chifres e Trog recebe Mordida em armasEfetivas', () {
      final minotauro = Personagem(
        id: 'p_mino',
        nome: 'Tauron',
        raca: const Raca(
          id: 'minotauro',
          nome: 'Minotauro',
          descricaoRaca: 'Forte',
          icone: 'person',
          modificadores: {},
        ),
        atributos: Personagem.inicial().atributos,
        armas: const [_espadaLonga],
      );
      expect(
        minotauro.armasEfetivas.any((a) => a.key == 'natural_chifres'),
        isTrue,
      );
      final chifres = minotauro.armasEfetivas.firstWhere(
        (a) => a.key == 'natural_chifres',
      );
      expect(chifres.dano, equals('1d6'));

      final opChifres = MotorAtaqueGenericoService.opcoesPara(minotauro, chifres);
      expect(opChifres.any((o) => o.ataqueAdicional && o.custoPm == 1), isTrue);

      final trog = Personagem(
        id: 'p_trog',
        nome: 'Krag',
        raca: const Raca(
          id: 'trog',
          nome: 'Trog',
          descricaoRaca: 'Reptiliano',
          icone: 'person',
          modificadores: {},
        ),
        atributos: Personagem.inicial().atributos,
      );
      expect(
        trog.armasEfetivas.any((a) => a.key == 'natural_mordida'),
        isTrue,
      );
    });

    test('Lutador recebe Ataque Desarmado (Briga) escalonado por nível (1d6 -> 1d8 -> 1d10 -> 2d6)', () {
      for (final caso in [(1, '1d6'), (5, '1d8'), (9, '1d10'), (13, '2d6')]) {
        final lutador = Personagem(
          id: 'lut_${caso.$1}',
          nome: 'Lutador',
          atributos: Personagem.inicial().atributos,
          classes: [
            ClasseDoPersonagem(
              classeDefinicao: _classe('lutador', 'Lutador'),
              nivel: caso.$1,
            ),
          ],
        );
        final desarmado = lutador.armasEfetivas.firstWhere(
          (a) => a.key == 'natural_ataque_desarmado',
        );
        expect(desarmado.dano, equals(caso.$2));
      }
    });
  });

  group('MotorAtaqueGenericoService — poderes de classes e substituição de atributo', () {
    test('Guerreiro nv 6 expõe Ataque Especial (+8 / 2 PM) e Ataque Extra (2 PM)', () {
      final guerreiro = Personagem(
        id: 'g6',
        nome: 'Valeros',
        atributos: Personagem.inicial().atributos,
        classes: [
          ClasseDoPersonagem(
            classeDefinicao: _classe('guerreiro', 'Guerreiro'),
            nivel: 6,
          ),
        ],
        armas: const [_espadaLonga],
      );

      final opcoes = MotorAtaqueGenericoService.opcoesPara(
        guerreiro,
        _espadaLonga,
      );
      expect(
        opcoes.any(
          (o) =>
              o.id == 'guerreiro_ataque_especial_atq' &&
              o.bonusAtaque == 8 &&
              o.custoPm == 2,
        ),
        isTrue,
      );
      expect(
        opcoes.any(
          (o) =>
              o.id == 'guerreiro_ataque_extra' &&
              o.ataqueAdicional &&
              o.custoPm == 2,
        ),
        isTrue,
      );
    });

    test('Paladino (Golpe Divino), Ladino (Ataque Furtivo) e Acuidade com Arma funcionam corretamente', () {
      final paladino = Personagem(
        id: 'pal5',
        nome: 'Khalmyr',
        atributos: {
          ...Personagem.inicial().atributos,
          'CAR': const Atributo(nome: 'CAR', valor: 4),
        },
        classes: [
          ClasseDoPersonagem(
            classeDefinicao: _classe('paladino', 'Paladino'),
            nivel: 5,
          ),
        ],
      );
      final opPal = MotorAtaqueGenericoService.opcoesPara(paladino, _espadaLonga);
      expect(
        opPal.any(
          (o) =>
              o.id == 'paladino_golpe_divino' &&
              o.bonusAtaque == 4 &&
              o.dadoExtra == '2d8',
        ),
        isTrue,
      );

      final ladino = Personagem(
        id: 'lad5',
        nome: 'Nimb',
        atributos: {
          ...Personagem.inicial().atributos,
          'FOR': const Atributo(nome: 'FOR', valor: 0),
          'DES': const Atributo(nome: 'DES', valor: 4),
        },
        classes: [
          ClasseDoPersonagem(
            classeDefinicao: _classe('ladino', 'Ladino'),
            nivel: 5,
          ),
        ],
        poderesGerais: const [
          Poder(
            key: 'acuidade_com_arma',
            nome: 'Acuidade com Arma',
            descricao: 'Usa DES em armas leves.',
          ),
        ],
      );
      final subst = MotorAtaqueGenericoService.calcularSubstituicaoAtributo(
        ladino,
        _adaga,
      );
      expect(subst.deltaAtaque, equals(4));
      expect(subst.deltaDano, equals(4));

      final opLad = MotorAtaqueGenericoService.opcoesPara(ladino, _adaga);
      expect(
        opLad.any(
          (o) => o.id == 'ladino_ataque_furtivo' && o.dadoExtra == '3d6',
        ),
        isTrue,
      );
    });

    test('CombateCubit permite 2º ataque no mesmo turno com ehAtaqueAdicional e desconta PM', () {
      final guerreiro = Combatente.doPersonagem(
        Personagem(
          id: 'g6',
          nome: 'Valeros',
          atributos: Personagem.inicial().atributos,
          classes: [
            ClasseDoPersonagem(
              classeDefinicao: _classe('guerreiro', 'Guerreiro'),
              nivel: 6,
            ),
          ],
          armas: const [_espadaLonga],
          pvAtual: 45,
          pmAtual: 10,
        ),
      );
      final orc = CombatenteMonstro.doMonstro(
        const Monstro(
          id: 'orc',
          nome: 'Orc',
          nd: '1',
          pvMax: 50,
          defesa: 10,
          iniciativa: 5,
        ),
        time: TimeCombatente.inimigo,
      );
      final cubit = CombateCubit();
      addTearDown(cubit.close);
      cubit.iniciarCombate(
        [guerreiro, orc],
        posicoesIniciais: {
          guerreiro.id: const Posicao2D(2, 2),
          orc.id: const Posicao2D(3, 2),
        },
        iniciativas: {guerreiro.id: 20, orc.id: 5},
      );

      // 1º ataque consome Ação Padrão
      cubit.executarAtaque(defensor: orc, arma: _espadaLonga);
      expect(cubit.state.acoesPadraoRestantes, equals(0));

      // 2º ataque com Ataque Extra (2 PM, ehAtaqueAdicional: true) NÃO é bloqueado!
      cubit.executarAtaque(
        defensor: orc,
        arma: _espadaLonga,
        ehAtaqueAdicional: true,
        custoPm: 2,
      );
      final gPos = cubit.state.filaIniciativa.firstWhere((c) => c.id == 'g6');
      expect(gPos.pmAtual, equals(8));
      expect(
        cubit.state.logCombate.any((l) => l.contains('não possui Ação Padrão')),
        isFalse,
      );
    });

    test('DiceRollService rola e soma múltiplos dados extras acumulados (ex: 2d6 + 1d8 + 1d4)', () {
      final roller = DiceRollService(random: Random(123));
      final res = roller.rolarDano(
        expressaoDano: '1d8',
        dadoExtra: '2d6 + 1d8 + 1d4',
      );
      // 1 (arma) + 2 (2d6) + 1 (1d8) + 1 (1d4) = 5 dados rolados no total!
      expect(res.dadosRolados, hasLength(5));
      expect(
        res.total,
        equals(res.dadosRolados.fold<int>(0, (a, b) => a + b)),
      );
    });

    test('Crítico Efetivo soma melhorias da arma + poderes do personagem (Crítico Brutal, Ataque Preciso, Bravata Imprudente, Mira Apurada)', () {
      // 1. Bárbaro nv 6 (Crítico Brutal +1x) com Espada Longa Maciça (+1x) e Precisa (+1 margem):
      // Base 19/x2 -> Precisa (18) + Maciça (x3) + Crítico Brutal (x4) = 18/x4!
      final espadaMelhorada = _espadaLonga.copyWith(
        melhorias: const ['PRECISA', 'MACICA'],
      );
      final barbaro6 = Personagem(
        id: 'b6',
        nome: 'Krag',
        atributos: Personagem.inicial().atributos,
        classes: [
          ClasseDoPersonagem(
            classeDefinicao: _classe('barbaro', 'Bárbaro'),
            nivel: 6,
          ),
        ],
        armas: [espadaMelhorada],
      );
      final critBarbaro = MotorAtaqueGenericoService.calcularCriticoEfetivo(
        barbaro6,
        espadaMelhorada,
      );
      expect(critBarbaro.margemAmeaca, equals(18));
      expect(critBarbaro.multiplicadorCritico, equals(4));
      expect(critBarbaro.formatado, equals('18/x4'));

      // Preview da Ficha/LAN reflete exatamente o mesmo crítico efetivo!
      final prevBarbaro = CalculoFichaService.prepararPreviewAtaqueArma(
        barbaro6,
        espadaMelhorada,
      );
      expect(prevBarbaro.margemAmeaca, equals(18));
      expect(prevBarbaro.multiplicadorCritico, equals(4));
      expect(prevBarbaro.criticoFormatado, equals('18/x4'));

      // 2. Ataque Preciso (+2 margem, +1x) funciona sem escudo e NÃO aplica com escudo equipado
      final espadachimSemEscudo = Personagem(
        id: 'e1',
        nome: 'Duelista',
        atributos: Personagem.inicial().atributos,
        poderesGerais: const [
          Poder(
            key: 'ataque_preciso',
            nome: 'Ataque Preciso',
            tipo: 'Combate',
            descricao: '+2 margem e +1x com uma mão livre',
          ),
        ],
      );
      final critSemEscudo = MotorAtaqueGenericoService.calcularCriticoEfetivo(
        espadachimSemEscudo,
        _espadaLonga,
      );
      expect(critSemEscudo.margemAmeaca, equals(17)); // 19 - 2
      expect(critSemEscudo.multiplicadorCritico, equals(3)); // x2 + 1

      final espadachimComEscudo = espadachimSemEscudo.copyWith(
        escudoEquipado: const Protecao(
          key: 'escudo_leve',
          nome: 'Escudo Leve',
          tipo: TipoProtecao.escudoLeve,
          bonusDefesa: 1,
          penalidadeArmadura: -1,
          espacos: 1,
          precoEmTibares: 5,
          descricao: 'Escudo leve',
        ),
      );
      final critComEscudo = MotorAtaqueGenericoService.calcularCriticoEfetivo(
        espadachimComEscudo,
        _espadaLonga,
      );
      expect(critComEscudo.margemAmeaca, equals(19));
      expect(critComEscudo.multiplicadorCritico, equals(2));

      // 3. CalculadoraTaticaT20 usa margemAmeacaEfetiva e multiplicadorCriticoEfetivo por padrão
      final eval = CalculadoraTaticaT20.calcularAvaliacaoAtaque(
        modAtaqueTotal: 10,
        modDanoTotal: 4,
        defesaAlvo: 15,
        arma: espadaMelhorada,
      );
      expect(eval.margemAmeaca, equals(18));
      expect(eval.multiplicadorCritico, equals(3));
    });

    test('Todo personagem recebe Ataque Desarmado 1d3 não letal; armas naturais/desarmadas ignoram poderes de arma empunhada', () {
      final comum = Personagem(
        id: 'p_comum',
        nome: 'Arcanista',
        atributos: Personagem.inicial().atributos,
        poderesGerais: const [
          Poder(
            key: 'ataque_preciso',
            nome: 'Ataque Preciso',
            tipo: 'Combate',
            descricao: 'Arma empunhada',
          ),
          Poder(
            key: 'estilo_duas_armas',
            nome: 'Estilo de Duas Armas',
            tipo: 'Combate',
            descricao: 'Armas empunhadas',
          ),
        ],
      );
      final desarmados = comum.armasEfetivas
          .where((a) => a.key == 'natural_ataque_desarmado')
          .toList();
      expect(desarmados, hasLength(1));
      final soco = desarmados.first;
      expect(soco.dano, equals('1d3'));
      expect(soco.tipoDano, equals(TipoDanoArma.impacto));
      expect(soco.ehDanoNaoLetalPadrao, isTrue);
      expect(soco.ehNaturalOuDesarmada, isTrue);
      expect(soco.espacos, equals(0));

      // Não recebe Ataque Preciso (+2 margem, +1x) nem Estilo de Duas Armas
      final critSoco = MotorAtaqueGenericoService.calcularCriticoEfetivo(
        comum,
        soco,
      );
      expect(critSoco.margemAmeaca, equals(20));
      expect(critSoco.multiplicadorCritico, equals(2));
      final opSoco = MotorAtaqueGenericoService.opcoesPara(comum, soco);
      expect(opSoco.any((o) => o.id == 'geral_duas_armas'), isFalse);
    });
  });
}
