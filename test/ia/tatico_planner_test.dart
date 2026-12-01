import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/combate/tipo_acao.dart';
import 'package:t20_creator/domain/entities/habilidades/modelos_habilidade_duracao.dart';
import 'package:t20_creator/features/ia/domain/entities/contexto_tatico.dart';
import 'package:t20_creator/features/ia/domain/entities/proposta_agente.dart';
import 'package:t20_creator/features/ia/domain/services/tatico_planner.dart';

void main() {
  group('TaticoPlanner determinístico (Tarefa 1.2)', () {
    const planner = TaticoPlanner();

    test('1. Alvo fora de alcance corpo a corpo: sugere mover + atacar quando alcançável e apenas aproximar quando fora de alcance', () {
      // Caso A: herói a 4.5m (x=4 vs x=1) -> orc desloca 9m, consegue mover+atacar
      final ctxAlcancavel = ContextoTaticoTurno(
        escopo: EscopoTatico.arenaSolo,
        atorId: 'orc',
        mapa: const GridMapa(largura: 12, altura: 8),
        combatentes: const [
          CombatenteTaticoSnapshot(
            id: 'orc',
            nome: 'Orc Guerreiro',
            ehAliadoDoAtor: true,
            posicao: Posicao2D(1, 3),
            pvAtual: 24,
            pvMax: 24,
            defesa: 15,
            deslocamentoMetros: 9.0,
            ataques: [
              AtaqueTaticoCandidato(
                id: 'machado',
                nome: 'Machado',
                bonusAtaque: 7,
                expressaoDano: '1d8+4',
              ),
            ],
          ),
          CombatenteTaticoSnapshot(
            id: 'heroi',
            nome: 'Valeros',
            ehAliadoDoAtor: false,
            posicao: Posicao2D(4, 3),
            pvAtual: 30,
            pvMax: 30,
            defesa: 17,
          ),
        ],
      );

      final propA = planner.sugerirPlanoTurno(ctxAlcancavel);
      expect(propA.origem, OrigemProposta.heuristica);
      expect(propA.baseStateHash, ctxAlcancavel.calcularStateHash());
      expect(propA.conteudo.opcoes, isNotEmpty);
      final melhorA = propA.conteudo.melhorOpcao!;
      expect(melhorA.passos.length, 2);
      expect(melhorA.passos[0].tipo, TipoPassoTatico.mover);
      expect(melhorA.passos[1].tipo, TipoPassoTatico.atacar);
      expect(
        melhorA.passos[0].destinoMovimento!.ehAdjacente(const Posicao2D(4, 3)),
        isTrue,
      );

      // Caso B: herói muito longe (x=11, 15m > 9m) -> NÃO pode sugerir atacar; deve sugerir aproximar
      final ctxLonge = ContextoTaticoTurno(
        escopo: EscopoTatico.arenaSolo,
        atorId: 'orc',
        mapa: const GridMapa(largura: 14, altura: 8),
        combatentes: const [
          CombatenteTaticoSnapshot(
            id: 'orc',
            nome: 'Orc Guerreiro',
            ehAliadoDoAtor: true,
            posicao: Posicao2D(1, 3),
            pvAtual: 24,
            pvMax: 24,
            defesa: 15,
            deslocamentoMetros: 6.0,
            ataques: [
              AtaqueTaticoCandidato(
                id: 'machado',
                nome: 'Machado',
                bonusAtaque: 7,
                expressaoDano: '1d8+4',
              ),
            ],
          ),
          CombatenteTaticoSnapshot(
            id: 'heroi',
            nome: 'Valeros',
            ehAliadoDoAtor: false,
            posicao: Posicao2D(12, 3),
            pvAtual: 30,
            pvMax: 30,
            defesa: 17,
          ),
        ],
      );

      final propB = planner.sugerirPlanoTurno(ctxLonge);
      expect(
        propB.conteudo.opcoes.any(
          (o) => o.passos.any((p) => p.tipo == TipoPassoTatico.atacar),
        ),
        isFalse,
        reason: 'Nunca deve sugerir ataque corpo a corpo fora de alcance.',
      );
      expect(propB.conteudo.melhorOpcao!.passos.first.tipo, TipoPassoTatico.mover);
      expect(
        propB.conteudo.melhorOpcao!.passos.first.destinoMovimento!.x,
        greaterThan(1),
      );
    });

    test('2. PM insuficiente (PMService) e habilidade em recarga nunca são sugeridas para uso', () {
      final ctx = ContextoTaticoTurno(
        escopo: EscopoTatico.mesaMestre,
        atorId: 'mago_inimigo',
        mapa: const GridMapa(largura: 10, altura: 8),
        combatentes: const [
          CombatenteTaticoSnapshot(
            id: 'mago_inimigo',
            nome: 'Cultista',
            ehAliadoDoAtor: true,
            posicao: Posicao2D(2, 2),
            pvAtual: 20,
            pvMax: 20,
            pmAtual: 1, // só 1 PM disponível
            pmMax: 10,
            defesa: 14,
            ataques: [
              AtaqueTaticoCandidato(
                id: 'adaga',
                nome: 'Adaga',
                bonusAtaque: 3,
                expressaoDano: '1d4+1',
              ),
            ],
            habilidades: [
              HabilidadeTaticaCandidata(
                id: 'bola_cara',
                nome: 'Chama Profana',
                custoPm: 5, // excede PM atual (1)
                alcanceMetros: 18.0,
                expressaoDanoOuCura: '6d6',
              ),
              HabilidadeTaticaCandidata(
                id: 'sopro_recarga',
                nome: 'Sopro Ácido',
                custoPm: 0,
                emRecarga: true,
                acaoRecarga: TipoAcao.movimento,
                expressaoDanoOuCura: '4d6',
              ),
            ],
          ),
          CombatenteTaticoSnapshot(
            id: 'heroi',
            nome: 'Klunc',
            ehAliadoDoAtor: false,
            posicao: Posicao2D(3, 2),
            pvAtual: 30,
            pvMax: 30,
            defesa: 16,
          ),
        ],
      );

      final prop = planner.sugerirPlanoTurno(ctx);
      final todosPassos = prop.conteudo.opcoes.expand((o) => o.passos).toList();

      expect(
        todosPassos.any((p) => p.habilidadeId == 'bola_cara'),
        isFalse,
        reason: 'PMService deve barrar habilidade que custa 5 PM quando há 1 PM.',
      );
      expect(
        todosPassos.any(
          (p) =>
              p.tipo == TipoPassoTatico.usarHabilidade &&
              p.habilidadeId == 'sopro_recarga',
        ),
        isFalse,
        reason: 'Habilidade em recarga não pode ser usada diretamente.',
      );
      expect(
        todosPassos.any(
          (p) =>
              p.tipo == TipoPassoTatico.recarregarHabilidade &&
              p.habilidadeId == 'sopro_recarga',
        ),
        isTrue,
        reason: 'Deve sugerir recarregar habilidade em recarga quando há ação de movimento.',
      );
    });

    test('3. Área persistente hostil é penalizada e obstáculo bloqueia linha de efeito (GeometriaGrid)', () {
      // Obstáculo bloqueando tiro direto entre (1,2) e (5,2)
      final mapaComParede = GridMapa(
        largura: 10,
        altura: 8,
        terrenos: {
          const Posicao2D(3, 2): TipoTerreno.obstaculo,
          const Posicao2D(3, 1): TipoTerreno.obstaculo,
          const Posicao2D(3, 3): TipoTerreno.obstaculo,
        },
      );

      final ctxParede = ContextoTaticoTurno(
        escopo: EscopoTatico.mesaMestre,
        atorId: 'arqueiro',
        acoesMovimentoRestantes: 0, // sem movimento para contornar a parede
        deslocamentoRestanteMetros: 0,
        mapa: mapaComParede,
        combatentes: const [
          CombatenteTaticoSnapshot(
            id: 'arqueiro',
            nome: 'Goblin Arqueiro',
            ehAliadoDoAtor: true,
            posicao: Posicao2D(1, 2),
            pvAtual: 12,
            pvMax: 12,
            defesa: 14,
            ataques: [
              AtaqueTaticoCandidato(
                id: 'arco',
                nome: 'Arco Curto',
                bonusAtaque: 6,
                expressaoDano: '1d6+2',
                alcanceMetros: 18.0,
                ehCorpoACorpo: false,
              ),
            ],
          ),
          CombatenteTaticoSnapshot(
            id: 'heroi',
            nome: 'Ezren',
            ehAliadoDoAtor: false,
            posicao: Posicao2D(5, 2),
            pvAtual: 20,
            pvMax: 20,
            defesa: 13,
          ),
        ],
      );

      final propParede = planner.sugerirPlanoTurno(ctxParede);
      expect(
        propParede.conteudo.opcoes.any(
          (o) => o.passos.any((p) => p.tipo == TipoPassoTatico.atacar),
        ),
        isFalse,
        reason: 'GeometriaGrid deve bloquear ataque à distância sem linha de efeito.',
      );

      // Área persistente hostil: ator dentro de zona hostil deve escolher célula fora dela
      final ctxAreaHostil = ContextoTaticoTurno(
        escopo: EscopoTatico.arenaSolo,
        atorId: 'orc',
        mapa: const GridMapa(largura: 10, altura: 8),
        celulasZonaHostil: {
          const Posicao2D(3, 3),
          const Posicao2D(4, 3),
        },
        combatentes: const [
          CombatenteTaticoSnapshot(
            id: 'orc',
            nome: 'Orc',
            ehAliadoDoAtor: true,
            posicao: Posicao2D(3, 3), // está dentro da área hostil
            pvAtual: 20,
            pvMax: 20,
            defesa: 15,
            deslocamentoMetros: 9.0,
            ataques: [
              AtaqueTaticoCandidato(
                id: 'machado',
                nome: 'Machado',
                bonusAtaque: 6,
                expressaoDano: '1d8+3',
              ),
            ],
          ),
          CombatenteTaticoSnapshot(
            id: 'heroi',
            nome: 'Valeros',
            ehAliadoDoAtor: false,
            posicao: Posicao2D(4, 4), // adjacente tanto a (3,3) quanto a (3,4) fora da zona!
            pvAtual: 25,
            pvMax: 25,
            defesa: 16,
          ),
        ],
      );

      final propArea = planner.sugerirPlanoTurno(ctxAreaHostil);
      expect(
        propArea.avisos.any((a) => a.codigo == 'EM_AREA_HOSTIL'),
        isTrue,
      );
      final melhorArea = propArea.conteudo.melhorOpcao!;
      final passoMov = melhorArea.passos
          .where((p) => p.tipo == TipoPassoTatico.mover)
          .firstOrNull;
      expect(
        passoMov,
        isNotNull,
        reason: 'Deve preferir sair da área hostil antes de atacar.',
      );
      expect(
        ctxAreaHostil.celulasZonaHostil.contains(passoMov!.destinoMovimento),
        isFalse,
      );
    });

    test('4. Prioriza flanco, alvo ferido e habilidade em área atingindo múltiplos alvos', () {
      final ctx = ContextoTaticoTurno(
        escopo: EscopoTatico.mesaMestre,
        atorId: 'dragao',
        mapa: const GridMapa(largura: 12, altura: 10),
        combatentes: const [
          CombatenteTaticoSnapshot(
            id: 'dragao',
            nome: 'Dragão Jovem',
            ehAliadoDoAtor: true,
            posicao: Posicao2D(2, 4),
            pvAtual: 90,
            pvMax: 90,
            pmAtual: 15,
            pmMax: 15,
            defesa: 22,
            ataques: [
              AtaqueTaticoCandidato(
                id: 'mordida',
                nome: 'Mordida',
                bonusAtaque: 12,
                expressaoDano: '2d6+6',
              ),
            ],
            habilidades: [
              HabilidadeTaticaCandidata(
                id: 'sopro',
                nome: 'Sopro de Fogo',
                custoPm: 3,
                alcanceMetros: 9.0,
                tipoArea: TipoArea.cone,
                tamanhoAreaMetros: 6.0,
                expressaoDanoOuCura: '6d6',
                cdResistencia: 20,
              ),
            ],
          ),
          CombatenteTaticoSnapshot(
            id: 'h1',
            nome: 'Guerreiro',
            ehAliadoDoAtor: false,
            posicao: Posicao2D(3, 4),
            pvAtual: 35,
            pvMax: 40,
            defesa: 20,
          ),
          CombatenteTaticoSnapshot(
            id: 'h2',
            nome: 'Mago',
            ehAliadoDoAtor: false,
            posicao: Posicao2D(4, 4),
            pvAtual: 10,
            pvMax: 22,
            defesa: 14,
          ),
          CombatenteTaticoSnapshot(
            id: 'h3',
            nome: 'Clérigo',
            ehAliadoDoAtor: false,
            posicao: Posicao2D(5, 4),
            pvAtual: 28,
            pvMax: 30,
            defesa: 18,
          ),
        ],
      );

      final prop = planner.sugerirPlanoTurno(ctx);
      expect(prop.conteudo.opcoes.length, lessThanOrEqualTo(3));
      final melhor = prop.conteudo.melhorOpcao!;
      expect(melhor.passos.first.tipo, TipoPassoTatico.usarHabilidade);
      expect(melhor.passos.first.habilidadeId, 'sopro');
      expect(melhor.passos.first.alvosAfetadosIds.length, greaterThanOrEqualTo(2));
    });

    test('5. Meta de performance < 100 ms em grid 30x30 com múltiplos combatentes', () {
      final terrenos = <Posicao2D, TipoTerreno>{
        for (int y = 5; y < 20; y += 2) Posicao2D(15, y): TipoTerreno.obstaculo,
        for (int x = 8; x < 14; x++) Posicao2D(x, 10): TipoTerreno.dificil,
      };
      final ctxGrande = ContextoTaticoTurno(
        escopo: EscopoTatico.mesaMestre,
        atorId: 'boss',
        mapa: GridMapa(largura: 30, altura: 30, terrenos: terrenos),
        combatentes: [
          const CombatenteTaticoSnapshot(
            id: 'boss',
            nome: 'Lorde Minotauro',
            ehAliadoDoAtor: true,
            posicao: Posicao2D(12, 12),
            pvAtual: 120,
            pvMax: 120,
            pmAtual: 12,
            pmMax: 12,
            defesa: 24,
            deslocamentoMetros: 12.0,
            ataques: [
              AtaqueTaticoCandidato(
                id: 'machado',
                nome: 'Machado Táurico',
                bonusAtaque: 14,
                expressaoDano: '2d8+8',
              ),
              AtaqueTaticoCandidato(
                id: 'chifres',
                nome: 'Chifres',
                bonusAtaque: 12,
                expressaoDano: '1d8+6',
              ),
            ],
          ),
          for (int i = 0; i < 6; i++)
            CombatenteTaticoSnapshot(
              id: 'heroi_$i',
              nome: 'Herói $i',
              ehAliadoDoAtor: false,
              posicao: Posicao2D(14 + (i % 3), 10 + i),
              pvAtual: 30 - (i * 3),
              pvMax: 35,
              defesa: 17 + (i % 4),
            ),
        ],
      );

      final prop = planner.sugerirPlanoTurno(ctxGrande);
      expect(prop.conteudo.opcoes, isNotEmpty);
      expect(prop.conteudo.opcoes.length, lessThanOrEqualTo(3));
      expect(
        prop.conteudo.tempoCalculoMs,
        lessThan(100),
        reason: 'Meta do ADR-005: cálculo determinístico < 100 ms.',
      );
      // Invariante: nenhuma opção excede PM do ator
      for (final op in prop.conteudo.opcoes) {
        expect(op.custoPmTotal, lessThanOrEqualTo(12));
      }
    });
  });
}
