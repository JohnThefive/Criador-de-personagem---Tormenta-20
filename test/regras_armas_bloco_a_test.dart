import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/combate/monstro.dart';
import 'package:t20_creator/domain/entities/equipamento/arma.dart';
import 'package:t20_creator/domain/entities/personagem/classe.dart';
import 'package:t20_creator/domain/entities/personagem/classe_do_personagem.dart';
import 'package:t20_creator/domain/entities/personagem/personagem.dart';
import 'package:t20_creator/domain/entities/personagem/poder.dart';
import 'package:t20_creator/domain/entities/personagem/proficiencias.dart';
import 'package:t20_creator/domain/services/combate_services/arena_stats_collector.dart';
import 'package:t20_creator/domain/services/combate_services/motor_ataque_generico_service.dart';
import 'package:t20_creator/domain/services/combate_services/passos_dano_service.dart';
import 'package:t20_creator/domain/services/ficha_services/calculo_ficha_service.dart';
import 'package:t20_creator/presentation/controllers/combate_controller/combate_cubit.dart';
import 'package:t20_creator/presentation/screens/arena/widgets/arena_ataque_sheet.dart';

Classe _classe(String id, String nome, List<TipoProficiencia> profs) => Classe(
      idClasse: id,
      nome: nome,
      pvInicial: 20,
      pvPorNivel: 5,
      pmInicial: 3,
      pmPorNivel: 3,
      proficiencias: profs,
      periciasFixas: const ['Luta'],
      periciasOpcoes: const [],
      qtdPericiasEscolha: 0,
      descricaoclasse: nome,
    );

void main() {
  group('Seção 7 — Tabela Oficial de Passos de Dano (PassosDanoService)', () {
    test('Consulta fiel de -2 a +3 passos, piso 1, teto 4d12 e preservação de sufixo elemental', () {
      // 1d3
      expect(PassosDanoService.aplicarPassos('1d3', -2), '1');
      expect(PassosDanoService.aplicarPassos('1d3', -1), '1d2');
      expect(PassosDanoService.aplicarPassos('1d3', 1), '1d4');
      expect(PassosDanoService.aplicarPassos('1d3', 3), '1d8');

      // 1d8 e 2d4 (mesma linha oficial)
      expect(PassosDanoService.aplicarPassos('1d8', -2), '1d4');
      expect(PassosDanoService.aplicarPassos('2d4', 1), '1d10');
      expect(PassosDanoService.aplicarPassos('1d8', 3), '3d6');

      // 1d12, 2d6, 3d4 (mesma linha oficial)
      expect(PassosDanoService.aplicarPassos('2d6', 1), '3d6');
      expect(PassosDanoService.aplicarPassos('3d4', 2), '4d6');
      expect(PassosDanoService.aplicarPassos('1d12', 3), '4d8');

      // 2d8 e 2d10 até teto 4d12
      expect(PassosDanoService.aplicarPassos('2d8', 1), '3d8');
      expect(PassosDanoService.aplicarPassos('2d10', 3), '4d12');
      expect(PassosDanoService.aplicarPassos('2d10', 5), '4d12');

      // Preserva sufixo elemental
      expect(
        PassosDanoService.aplicarPassos('1d8 + 1d6 fogo', 1),
        '1d10 + 1d6 fogo',
      );
    });
  });

  group('Seção 2 & 6 — Proficiência (-5) e Habilidades das Armas', () {
    test('Ausência de proficiência aplica -5 e arma Desbalanceada aplica -2 no ataque', () {
      final arcanista = Personagem(
        id: 'arc1',
        nome: 'Arcanista',
        atributos: Personagem.inicial().atributos,
        classes: [
          ClasseDoPersonagem(
            classeDefinicao: _classe('arcanista', 'Arcanista', const []),
            nivel: 1,
          ),
        ],
      );
      const marretaDesbalanceada = Arma(
        key: 'marreta',
        nome: 'Marreta',
        proficiencia: ProficienciaArma.marcial,
        empunhadura: EmpunhaduraArma.duasMaos,
        proposito: PropositoArma.corpoACorpo,
        dano: '1d12',
        tipoDano: TipoDanoArma.impacto,
        propriedades: ['desbalanceada'],
        descricao: 'Pesada',
      );

      final prevSemProf = CalculoFichaService.prepararPreviewAtaqueArma(
        arcanista,
        marretaDesbalanceada,
      );
      expect(prevSemProf.temProficienciaNaArma, isFalse);
      expect(prevSemProf.penalidadeNaoProficiencia, equals(-5));
      // -5 (sem proficiência) + -2 (desbalanceada) = -7 relativo à perícia base
      expect(
        prevSemProf.bonusAtaqueFinal,
        equals(prevSemProf.composicaoPericiaAtaque.total - 7),
      );
    });

    test('Arma Alongada bloqueia alvo adjacente (1,5m) e permite ataque a 3,0m', () {
      const alabarda = Arma(
        key: 'alabarda',
        nome: 'Alabarda',
        proficiencia: ProficienciaArma.marcial,
        empunhadura: EmpunhaduraArma.duasMaos,
        proposito: PropositoArma.corpoACorpo,
        dano: '1d10',
        tipoDano: TipoDanoArma.corte,
        alcance: 'Corpo a corpo (3m)',
        propriedades: ['alongada', 'versatil'],
        descricao: 'Arma longa',
      );
      final heroi = Combatente.doPersonagem(
        Personagem(
          id: 'h1',
          nome: 'Guarda',
          atributos: Personagem.inicial().atributos,
          classes: [
            ClasseDoPersonagem(
              classeDefinicao: _classe(
                'guerreiro',
                'Guerreiro',
                const [TipoProficiencia.armasMarciais],
              ),
              nivel: 1,
            ),
          ],
          armas: const [alabarda],
        ),
      );
      final orc = CombatenteMonstro.doMonstro(
        const Monstro(
          id: 'o1',
          nome: 'Orc',
          nd: '1',
          pvMax: 25,
          defesa: 10,
          iniciativa: 5,
        ),
        time: TimeCombatente.inimigo,
      );

      final cubit = CombateCubit();
      addTearDown(cubit.close);
      // Adjacente (1,5m) -> BLOQUEADO!
      cubit.iniciarCombate(
        [heroi, orc],
        posicoesIniciais: const {'h1': Posicao2D(2, 2), 'o1': Posicao2D(3, 2)},
        iniciativas: const {'h1': 20, 'o1': 5},
      );
      cubit.executarAtaque(defensor: orc, arma: alabarda);
      expect(cubit.state.acoesPadraoRestantes, equals(1));
      expect(
        cubit.state.logCombate.last,
        contains('Alongada'),
      );

      // A 3,0m (2 quadrados) -> PERMITIDO!
      cubit.iniciarCombate(
        [heroi, orc],
        posicoesIniciais: const {'h1': Posicao2D(2, 2), 'o1': Posicao2D(4, 2)},
        iniciativas: const {'h1': 20, 'o1': 5},
      );
      cubit.executarAtaque(defensor: orc, arma: alabarda);
      expect(cubit.state.acoesPadraoRestantes, equals(0));
    });

    test('Arma Dupla habilita Estilo de Duas Armas e Arma Versátil soma +2 em manobras', () {
      const bordao = Arma(
        key: 'bordao',
        nome: 'Bordão',
        proficiencia: ProficienciaArma.simples,
        empunhadura: EmpunhaduraArma.duasMaos,
        proposito: PropositoArma.corpoACorpo,
        dano: '1d6',
        tipoDano: TipoDanoArma.impacto,
        propriedades: ['dupla'],
        descricao: 'Arma dupla',
      );
      final pDupla = Personagem(
        id: 'p_dupla',
        nome: 'Monge',
        atributos: Personagem.inicial().atributos,
        poderesGerais: const [
          Poder(
            key: 'estilo_duas_armas',
            nome: 'Estilo de Duas Armas',
            tipo: 'Combate',
            descricao: 'Ataque extra',
          ),
        ],
      );
      final opcoes = MotorAtaqueGenericoService.opcoesPara(pDupla, bordao);
      expect(
        opcoes.any((o) => o.id == 'geral_duas_armas' && o.nome.contains('Arma Dupla')),
        isTrue,
      );

      // Arma Versátil (+2 em Derrubar): d20 10 + 0 + 2 (versátil) = 12 vs d20 11 + 0 = 11 -> vence!
      const chicote = Arma(
        key: 'chicote',
        nome: 'Chicote',
        proficiencia: ProficienciaArma.exotica,
        empunhadura: EmpunhaduraArma.umaMao,
        proposito: PropositoArma.corpoACorpo,
        dano: '1d3',
        tipoDano: TipoDanoArma.corte,
        propriedades: ['versatil'],
        descricao: 'Versátil',
      );
      final heroiVersatil = Combatente.doPersonagem(
        Personagem(
          id: 'hv',
          nome: 'Caçador',
          atributos: Personagem.inicial().atributos,
          classes: [
            ClasseDoPersonagem(
              classeDefinicao: _classe('cacador', 'Caçador', const []),
              nivel: 1,
            ),
          ],
          pvAtual: 20,
          armas: const [chicote],
        ),
      );
      final orc = CombatenteMonstro.doMonstro(
        const Monstro(
          id: 'o1',
          nome: 'Orc',
          nd: '1',
          pvMax: 20,
          defesa: 14,
          iniciativa: 5,
        ),
        time: TimeCombatente.inimigo,
      );
      final cubit = CombateCubit();
      addTearDown(cubit.close);
      cubit.iniciarCombate(
        [heroiVersatil, orc],
        posicoesIniciais: {
          heroiVersatil.id: const Posicao2D(2, 2),
          orc.id: const Posicao2D(3, 2),
        },
        iniciativas: {heroiVersatil.id: 20, orc.id: 5},
      );
      // Arma Versátil (+2 em Derrubar): sem Versátil perderia por -1; com +2 vence por +1!
      cubit.executarManobraOposta(
        defensor: orc,
        tipo: 'derrubar',
        d20Atacante: 10 + orc.modLuta,
        d20Defensor: 11 + heroiVersatil.modLuta,
      );
      expect(cubit.state.logCombate.last, contains('DERRUBOU'));
      expect(
        cubit.state.filaIniciativa.firstWhere((c) => c.id == orc.id).estaCaido,
        isTrue,
      );
    });

    testWidgets('ArenaAtaqueSheet exibe chip Adaptável (2 Mãos) que sobe dano em +1 passo (1d8 -> 1d10)', (tester) async {
      const espadaBastarda = Arma(
        key: 'espada_bastarda',
        nome: 'Espada Bastarda',
        proficiencia: ProficienciaArma.marcial,
        empunhadura: EmpunhaduraArma.umaMao,
        proposito: PropositoArma.corpoACorpo,
        dano: '1d8',
        tipoDano: TipoDanoArma.corte,
        propriedades: ['adaptavel'],
        descricao: 'Adaptável',
      );
      final heroi = Combatente.doPersonagem(
        Personagem(
          id: 'h1',
          nome: 'Valeros',
          atributos: Personagem.inicial().atributos,
          classes: [
            ClasseDoPersonagem(
              classeDefinicao: _classe(
                'guerreiro',
                'Guerreiro',
                const [TipoProficiencia.armasMarciais],
              ),
              nivel: 1,
            ),
          ],
          armas: const [espadaBastarda],
        ),
      );
      final orc = CombatenteMonstro.doMonstro(
        const Monstro(
          id: 'o1',
          nome: 'Orc',
          nd: '1',
          pvMax: 20,
          defesa: 14,
          iniciativa: 5,
        ),
        time: TimeCombatente.inimigo,
      );
      final cubit = CombateCubit();
      addTearDown(cubit.close);
      cubit.iniciarCombate(
        [heroi, orc],
        posicoesIniciais: const {'h1': Posicao2D(2, 2), 'o1': Posicao2D(3, 2)},
        iniciativas: const {'h1': 20, 'o1': 5},
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ArenaAtaqueSheet(
              heroi: heroi,
              arma: espadaBastarda,
              inimigos: [orc],
              efeitosAtivos: const [],
              cubit: cubit,
              stats: ArenaStatsCollector(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chip_adaptavel_duas_maos')), findsOneWidget);
      expect(find.textContaining('Dano: 1d8'), findsOneWidget);

      await tester.tap(find.byKey(const Key('chip_adaptavel_duas_maos')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Dano: 1d10'), findsOneWidget);
    });
  });
}
