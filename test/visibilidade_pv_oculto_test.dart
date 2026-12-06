import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/entidade_sessao_lan/sessao_lan_modelos.dart';
import 'package:t20_creator/domain/entities/mestre/modelos_mestre.dart';
import 'package:t20_creator/presentation/controllers/combate_controller/combate_cubit.dart';

void main() {
  group('Etapa 3.7 — Visibilidade de informação (PV oculto de inimigos)', () {
    test('SnapshotMesa.sanitizadoDeMapa oculta PV/DEF exatos de inimigos em tokens, logs e eventos LAN', () {
      final mapa = MapaBatalhaMestre(
        id: 'm1',
        nome: 'Taverna',
        largura: 10,
        altura: 10,
        celulasReveladas: {const Posicao2D(1, 1), const Posicao2D(2, 1)},
        tokens: const [
          TokenNoMapa(
            id: 'heroi_1',
            nome: 'Valeros',
            ehHeroi: true,
            posicao: Posicao2D(1, 1),
            pvAtual: 18,
            pvMax: 30,
            pmAtual: 4,
            pmMax: 6,
            defesa: 17,
            deslocamentoMetros: 9.0,
          ),
          TokenNoMapa(
            id: 'goblin_1',
            nome: 'Goblin Chefe',
            ehHeroi: false,
            posicao: Posicao2D(2, 1),
            pvAtual: 11,
            pvMax: 24,
            pmAtual: 0,
            pmMax: 0,
            defesa: 15,
            deslocamentoMetros: 9.0,
          ),
        ],
        logCombateRecente: const [
          '⚔️ Valeros acertou Goblin Chefe (Atq 19 vs DEF 15) • Dano 13 (PV 11/24).',
          '💚 Valeros foi curado (PV 18/30).',
        ],
      );

      final eventos = [
        const EventoCombateEstruturadoLan(
          seq: 1,
          tipo: 'ATAQUE',
          atorId: 'heroi_1',
          atorNome: 'Valeros',
          alvosIds: ['goblin_1'],
          resumo: 'Valeros acertou Goblin Chefe (Atq 19 vs DEF 15) • (PV 11/24)',
          dados: {'dano': 13, 'pvAtual': 11, 'pvMax': 24, 'defesaAlvo': 15},
        ),
        const EventoCombateEstruturadoLan(
          seq: 2,
          tipo: 'SEGREDO_MESTRE',
          resumo: 'Reforços chegam com 40 PV',
          visibilidade: 'somenteMestre',
        ),
      ];

      final snap = SnapshotMesa.sanitizadoDeMapa(
        mapa,
        eventosEstruturados: eventos,
      );

      final goblinPublico = snap.tokensVisiveis.firstWhere(
        (t) => t.id == 'goblin_1',
      );
      expect(goblinPublico.statsOcultos, isTrue);
      expect(goblinPublico.pvAtual, 0);
      expect(goblinPublico.pvMax, 0);
      expect(goblinPublico.defesa, 0);

      // Log sanitizado não vaza 11/24 nem DEF 15 do inimigo, mas mantém PV do herói
      expect(snap.logCombateRecente[0], isNot(contains('11/24')));
      expect(snap.logCombateRecente[0], isNot(contains('DEF 15')));
      expect(snap.logCombateRecente[0], contains('PV oculto'));
      expect(snap.logCombateRecente[1], contains('18/30'));

      // Eventos somenteMestre filtrados e dados numéricos do inimigo removidos
      expect(snap.eventosEstruturadosRecentes, hasLength(1));
      final ev = snap.eventosEstruturadosRecentes.single;
      expect(ev.resumo, isNot(contains('11/24')));
      expect(ev.dados.containsKey('pvAtual'), isFalse);
      expect(ev.dados.containsKey('pvMax'), isFalse);
      expect(ev.dados.containsKey('defesaAlvo'), isFalse);
      expect(ev.dados['dano'], 13);
    });

    test('CombateCubit.logPublicoJogadores oculta PV exato de inimigos no log da Arena', () {
      const heroi = Combatente(
        id: 'h1',
        nome: 'Valeros',
        time: TimeCombatente.heroi,
        pvMax: 30,
        pvAtual: 30,
        pmMax: 5,
        pmAtual: 5,
        defesa: 16,
        deslocamentoMetros: 9.0,
        modIniciativa: 3,
        modLuta: 5,
        modPontaria: 2,
        modPercepcao: 1,
        modForca: 3,
        modDestreza: 1,
        modConstituicao: 2,
      );
      const goblin = Combatente(
        id: 'g1',
        nome: 'Goblin Batedor',
        time: TimeCombatente.inimigo,
        pvMax: 20,
        pvAtual: 12,
        pmMax: 0,
        pmAtual: 0,
        defesa: 14,
        deslocamentoMetros: 9.0,
        modIniciativa: 2,
        modLuta: 2,
        modPontaria: 2,
        modPercepcao: 0,
        modForca: 0,
        modDestreza: 2,
        modConstituicao: 0,
      );

      final cubit = CombateCubit();
      cubit.iniciarCombate([heroi, goblin]);
      cubit.registrarLog('🩸 Goblin Batedor sofreu sangramento (PV: 9/20).');
      cubit.registrarLog('💚 Valeros recuperou PV (PV: 30/30).');

      final logPublico = cubit.logPublicoJogadores;
      expect(
        logPublico.any((l) => l.contains('9/20')),
        isFalse,
      );
      expect(
        logPublico.any((l) => l.contains('Goblin Batedor') && l.contains('PV oculto')),
        isTrue,
      );
      expect(
        logPublico.any((l) => l.contains('Valeros') && l.contains('30/30')),
        isTrue,
      );
      cubit.close();
    });
  });
}
