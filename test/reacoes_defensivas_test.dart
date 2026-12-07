import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/combate/monstro.dart';
import 'package:t20_creator/domain/entities/equipamento/arma.dart';
import 'package:t20_creator/domain/entities/mestre/modelos_mestre.dart';
import 'package:t20_creator/domain/entities/personagem/classe.dart';
import 'package:t20_creator/domain/entities/personagem/classe_do_personagem.dart';
import 'package:t20_creator/domain/entities/personagem/personagem.dart';
import 'package:t20_creator/domain/entities/personagem/poder.dart';
import 'package:t20_creator/domain/services/combate_services/motor_reacao_service.dart';
import 'package:t20_creator/presentation/controllers/combate_controller/combate_cubit.dart';
import 'package:t20_creator/presentation/controllers/mestre_controller/mestre_cubit.dart';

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

Poder _poder(String id, String nome) => Poder(
      key: id,
      nome: nome,
      tipo: 'Classe',
      descricao: nome,
    );

const _espada = Arma(
  key: 'espada',
  nome: 'Espada Longa',
  proficiencia: ProficienciaArma.marcial,
  empunhadura: EmpunhaduraArma.umaMao,
  proposito: PropositoArma.corpoACorpo,
  dano: '1d8',
  tipoDano: TipoDanoArma.corte,
  alcance: '1,5m',
  descricao: 'Espada longa',
);

void main() {
  group('MotorReacaoService — detecção pela ficha e resolução T20', () {
    test('Personagem sem magias/poderes de reação retorna lista vazia (nunca interrompe)', () {
      final comum = Personagem.inicial().copyWith(id: 'h1', nome: 'Aldeão', pmAtual: 10);
      final opcoes = MotorReacaoService.opcoesParaHeroi(comum, pmAtual: 10);
      expect(opcoes, isEmpty);
    });

    test('Detecta apenas reações presentes na ficha, acessíveis por PM e compatíveis com corpo a corpo', () {
      final p = Personagem(
        id: 'h1',
        nome: 'Arcanista-Bucaneiro',
        atributos: Personagem.inicial().atributos,
        magiasConhecidas: const ['campo_de_forca', 'armadura_arcana'],
        poderesGerais: [
          _poder('aparar', 'Aparar'),
          _poder('rolamento_defensivo', 'Rolamento Defensivo'),
        ],
        classes: [
          ClasseDoPersonagem(
            classeDefinicao: _classe('guerreiro', 'Guerreiro'),
            nivel: 3,
          ),
        ],
        pmAtual: 3,
      );

      // Com 3 PM: Armadura Arcana (2 PM), Durão (Guerreiro nv3, 3 PM), Rolamento (2 PM) e Aparar (1 PM) entram;
      // Campo de Força (4 PM) fica fora por falta de PM!
      final corpoACorpo = MotorReacaoService.opcoesParaHeroi(
        p,
        pmAtual: 3,
        ehCorpoACorpo: true,
      );
      final idsMele = corpoACorpo.map((o) => o.id).toSet();
      expect(idsMele, contains('reacao_armadura_arcana'));
      expect(idsMele, contains('reacao_durao'));
      expect(idsMele, contains('reacao_rolamento_defensivo'));
      expect(idsMele, contains('reacao_aparar'));
      expect(idsMele, isNot(contains('reacao_campo_de_forca')));

      // Em ataque à distância, Aparar não aparece!
      final distancia = MotorReacaoService.opcoesParaHeroi(
        p,
        pmAtual: 3,
        ehCorpoACorpo: false,
      );
      expect(distancia.any((o) => o.id == 'reacao_aparar'), isFalse);

      // Com 4 PM, Campo de Força (4 PM → RD 30) fica disponível!
      final com4Pm = MotorReacaoService.opcoesParaHeroi(p, pmAtual: 4);
      expect(com4Pm.any((o) => o.id == 'reacao_campo_de_forca'), isTrue);
    });

    test('Resolve Armadura Arcana (+6 Def), Campo de Força (RD 30), Durão (metade), Rolamento Defensivo (metade + Caído) e Aparar', () {
      const armadura = OpcaoReacaoDefensiva(
        id: 'reacao_armadura_arcana',
        nome: 'Armadura Arcana (+6 Def)',
        resumo: '',
        custoPm: 2,
        tipo: TipoEfeitoReacao.bonusDefesa,
        valor: 6,
      );
      // Ataque 19 vs Def 16 (+6 = 22) -> erro!
      final rArmadura = MotorReacaoService.aplicarReacao(
        opcao: armadura,
        defensorNome: 'Talude',
        totalAtaqueInimigo: 19,
        defesaOriginal: 16,
        danoOriginal: 14,
      );
      expect(rArmadura.evitouAcerto, isTrue);
      expect(rArmadura.danoFinal, 0);

      const campo = OpcaoReacaoDefensiva(
        id: 'reacao_campo_de_forca',
        nome: 'Campo de Força (RD 30)',
        resumo: '',
        custoPm: 4,
        tipo: TipoEfeitoReacao.reducaoDanoFixa,
        valor: 30,
      );
      final rCampo = MotorReacaoService.aplicarReacao(
        opcao: campo,
        defensorNome: 'Talude',
        totalAtaqueInimigo: 25,
        defesaOriginal: 16,
        danoOriginal: 38,
      );
      expect(rCampo.evitouAcerto, isFalse);
      expect(rCampo.danoFinal, 8);

      const durao = OpcaoReacaoDefensiva(
        id: 'reacao_durao',
        nome: 'Durão (Metade do Dano)',
        resumo: '',
        custoPm: 3,
        tipo: TipoEfeitoReacao.metadeDano,
      );
      final rDurao = MotorReacaoService.aplicarReacao(
        opcao: durao,
        defensorNome: 'Valeros',
        totalAtaqueInimigo: 22,
        defesaOriginal: 16,
        danoOriginal: 15,
      );
      expect(rDurao.danoFinal, 7);
      expect(rDurao.ficouCaido, isFalse);

      const rolamento = OpcaoReacaoDefensiva(
        id: 'reacao_rolamento_defensivo',
        nome: 'Rolamento Defensivo',
        resumo: '',
        custoPm: 2,
        tipo: TipoEfeitoReacao.metadeDano,
        aplicaCaido: true,
      );
      final rRol = MotorReacaoService.aplicarReacao(
        opcao: rolamento,
        defensorNome: 'Ladrão',
        totalAtaqueInimigo: 22,
        defesaOriginal: 16,
        danoOriginal: 14,
      );
      expect(rRol.danoFinal, 7);
      expect(rRol.ficouCaido, isTrue);

      const aparar = OpcaoReacaoDefensiva(
        id: 'reacao_aparar',
        nome: 'Aparar',
        resumo: '',
        custoPm: 1,
        tipo: TipoEfeitoReacao.apararOposto,
      );
      final rAparar = MotorReacaoService.aplicarReacao(
        opcao: aparar,
        defensorNome: 'Bucaneiro',
        totalAtaqueInimigo: 15,
        defesaOriginal: 14,
        danoOriginal: 12,
        bonusAtaqueDefensor: 20, // garante superar 15
        rng: Random(1),
      );
      expect(rAparar.evitouAcerto, isTrue);
      expect(rAparar.danoFinal, 0);
    });
  });

  group('Arena (CombateCubit) — pausa apenas quando herói tem reação e PM', () {
    test('Inimigo acertando herói COM Durão pausa com reacaoPendente; resolver desconta 3 PM e reduz dano à metade', () {
      final guerreiro = Combatente.doPersonagem(
        Personagem(
          id: 'h1',
          nome: 'Valeros',
          atributos: Personagem.inicial().atributos,
          classes: [
            ClasseDoPersonagem(
              classeDefinicao: _classe('guerreiro', 'Guerreiro'),
              nivel: 3,
            ),
          ],
          pvAtual: 30,
          pmAtual: 9,
        ),
      );

      final orc = CombatenteMonstro.doMonstro(
        const Monstro(
          id: 'o1',
          nome: 'Orc',
          nd: '1',
          pvMax: 25,
          defesa: 14,
          iniciativa: 20,
        ),
        time: TimeCombatente.inimigo,
      );

      final cubit = CombateCubit();
      addTearDown(cubit.close);
      cubit.iniciarCombate(
        [orc, guerreiro],
        posicoesIniciais: const {'o1': Posicao2D(2, 2), 'h1': Posicao2D(3, 2)},
        iniciativas: const {'o1': 20, 'h1': 5},
      );

      final pvAntes = cubit.state.filaIniciativa.firstWhere((c) => c.id == 'h1').pvAtual;
      final pmAntes = cubit.state.filaIniciativa.firstWhere((c) => c.id == 'h1').pmAtual;

      // Orc ataca Valeros com acerto garantido (+40) e dano garantido (+10)
      // (tenta novamente caso role 1 natural no d20)
      for (int i = 0; i < 5 && cubit.state.reacaoPendente == null; i++) {
        cubit.executarAtaque(
          defensor: guerreiro,
          arma: _espada,
          bonusAtaqueExtra: 40,
          bonusDanoExtra: 10,
          ehAtaqueAdicional: i > 0,
          permitirJanelaReacao: true,
        );
      }

      // Pausou antes de descontar PV!
      final pendente = cubit.state.reacaoPendente;
      expect(pendente, isNotNull);
      expect(
        pendente!.opcoes.any((o) => o.id == 'reacao_durao'),
        isTrue,
      );
      expect(
        cubit.state.filaIniciativa.firstWhere((c) => c.id == 'h1').pvAtual,
        pvAntes,
      );

      final danoOriginal = pendente.resultadoAtaque.danoTotal;
      // Jogador ativa Durão (3 PM → metade do dano)
      cubit.resolverReacaoDefensiva(opcaoId: 'reacao_durao');
      final valeros = cubit.state.filaIniciativa.firstWhere((c) => c.id == 'h1');
      expect(cubit.state.reacaoPendente, isNull);
      expect(valeros.pmAtual, pmAntes - 3);
      expect(valeros.pvAtual, pvAntes - (danoOriginal ~/ 2));
    });

    test('Inimigo acertando herói SEM reações defensivas resolve instantaneamente sem pop-up', () {
      final comum = Combatente.doPersonagem(
        Personagem.inicial().copyWith(id: 'h2', nome: 'Plebeu', pvAtual: 20, pmAtual: 5),
      );

      final orc = CombatenteMonstro.doMonstro(
        const Monstro(
          id: 'o1',
          nome: 'Orc',
          nd: '1',
          pvMax: 25,
          defesa: 14,
          iniciativa: 20,
        ),
        time: TimeCombatente.inimigo,
      );

      final cubit = CombateCubit();
      addTearDown(cubit.close);
      cubit.iniciarCombate(
        [orc, comum],
        posicoesIniciais: const {'o1': Posicao2D(2, 2), 'h2': Posicao2D(3, 2)},
        iniciativas: const {'o1': 20, 'h2': 5},
      );

      final pvAntes = cubit.state.filaIniciativa.firstWhere((c) => c.id == 'h2').pvAtual;

      cubit.executarAtaque(
        defensor: comum,
        arma: _espada,
        bonusAtaqueExtra: 40,
        bonusDanoExtra: 10,
        permitirJanelaReacao: true,
      );

      expect(cubit.state.reacaoPendente, isNull);
      expect(
        cubit.state.filaIniciativa.firstWhere((c) => c.id == 'h2').pvAtual,
        lessThan(pvAntes),
      );
    });
  });

  group('LAN (MestreCubit) — Reação Defensiva fora do turno', () {
    test('reacao_defensiva funciona fora do turno, não consome ação, desconta PM, reembolsa PV e aplica Caído', () {
      final mestre = MestreCubit(autoPersistir: false);
      addTearDown(mestre.close);

      final mapa = mestre.state.mapaAtual!;
      final ses = mestre.state.sessaoAtual!;
      const heroiTok = TokenNoMapa(
        id: 'h_lan',
        nome: 'Ladrão',
        ehHeroi: true,
        posicao: Posicao2D(2, 2),
        pvAtual: 16,
        pvMax: 30,
        pmAtual: 10,
        pmMax: 10,
      );
      const orcTok = TokenNoMapa(
        id: 'orc_1',
        nome: 'Orc',
        ehHeroi: false,
        posicao: Posicao2D(3, 2),
        pvAtual: 20,
        pvMax: 20,
      );

      // Coloca o turno no ORC (fora do turno do jogador!) e aprova ficha no elenco
      final campAtual = mestre.state.campanhaAtual!;
      final avAtual = mestre.state.aventuraAtual!;
      final mapaComCombate = mapa.copyWith(
        tokens: const [heroiTok, orcTok],
        tokenTurnoAtualId: 'orc_1',
        acoesPadraoRestantes: 1,
      );
      final sessaoAtualizada = ses.copyWith(
        elenco: const [
          ElencoSessaoEntry(
            characterId: 'h_lan',
            nomePersonagem: 'Ladrão',
            nomeJogador: 'João',
            classeResumo: 'Ladino 3',
            pvAtual: 16,
            pvMax: 30,
            pmAtual: 10,
            pmMax: 10,
            statusRevisao: StatusRevisaoFicha.aprovada,
          ),
        ],
      );
      final novasAventuras = campAtual.aventuras.map((av) {
        if (av.id != avAtual.id) return av;
        return av.copyWith(
          mapas: av.mapas.map((m) => m.id == mapa.id ? mapaComCombate : m).toList(),
          sessoes: av.sessoes.map((s) => s.id == ses.id ? sessaoAtualizada : s).toList(),
        );
      }).toList();
      mestre.emit(
        mestre.state.copyWith(
          campanhas: [campAtual.copyWith(aventuras: novasAventuras)],
        ),
      );

      // Jogador dispara Rolamento Defensivo FORA do turno!
      mestre.aplicarAcaoMapaJogadorLan({
        'tipo': 'reacao_defensiva',
        'characterId': 'h_lan',
        'nomeReacao': 'Rolamento Defensivo',
        'custoPm': 2,
        'pvReembolsado': 7,
        'aplicarCaido': true,
        'resumo': 'Metade do dano + Caído',
      });

      final mapaPos = mestre.state.mapaAtual!;
      final tokPos = mapaPos.tokens.firstWhere((t) => t.id == 'h_lan');
      expect(tokPos.pmAtual, 8);
      expect(tokPos.pvAtual, 23);
      expect(tokPos.condicoes, contains('Caído'));
      // Turno continua sendo do Orc e ações padrão intactas!
      expect(mapaPos.tokenTurnoAtualId, 'orc_1');
      expect(mapaPos.acoesPadraoRestantes, 1);
      expect(
        mapaPos.logCombateRecente.any((l) => l.contains('Rolamento Defensivo')),
        isTrue,
      );
    });
  });
}
