import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/magia/magia.dart';
import 'package:t20_creator/domain/services/combate_services/resolver_magia_service.dart';
import 'package:t20_creator/presentation/controllers/combate_controller/combate_cubit.dart';
import 'package:t20_creator/presentation/screens/arena/widgets/arena_magia_sheet.dart';

Combatente _combatente({
  required String id,
  required String nome,
  required TimeCombatente time,
  int pm = 15,
  int modInic = 5,
}) =>
    Combatente(
      id: id,
      nome: nome,
      time: time,
      pvMax: 30,
      pvAtual: 30,
      pmMax: pm,
      pmAtual: pm,
      defesa: 14,
      deslocamentoMetros: 9.0,
      modIniciativa: modInic,
      modLuta: 2,
      modPontaria: 2,
      modPercepcao: 2,
      modForca: 0,
      modDestreza: 2,
      modConstituicao: 1,
    );

Magia _conjurarMonstro() => const Magia(
      id: 'conjurar_monstro',
      nome: 'Conjurar Monstro',
      tipo: 'arcana',
      circulo: 1,
      escola: 'convocacao',
      execucao: ExecucaoMagia(tipo: 'completa'),
      alcance: AlcanceMagia(tipo: 'curto'),
      efeito: EfeitoMagia(tipo: 'efeito'),
      duracao: DuracaoMagia(tipo: 'cena'),
      descricao: 'Invoca criatura em ponto vazio (CONFIRMAR NO LIVRO).',
      modoAlvoPadrao: ModoAlvoMagia.ponto,
      invocacaoBase: InvocacaoSpec(
        nome: 'Monstro Conjurado',
        pvMax: 20,
        defesa: 15,
        bonusAtaque: 6,
        dano: '1d8+2',
      ),
      aprimoramentos: [
        AprimoramentoMagia(
          id: 'cm_forte',
          descricao: 'Criatura aprimorada (+20 PV, +2 DEF, 2d6+4)',
          custoAdicionalPM: 2,
          operacoes: [
            OperacaoAprimoramento(
              tipo: TipoOperacaoAprimoramento.alterarInvocacao,
              deltaPvInvocacao: 20,
              deltaDefesaInvocacao: 2,
              deltaAtaqueInvocacao: 2,
              novaFormulaDanoInvocacao: '2d6+4',
              novoNomeInvocacao: 'Monstro Grande Conjurado',
            ),
          ],
        ),
      ],
    );

Magia _bolaDeFogo() => const Magia(
      id: 'bola_de_fogo',
      nome: 'Bola de Fogo',
      tipo: 'arcana',
      circulo: 2,
      escola: 'evocacao',
      execucao: ExecucaoMagia(tipo: 'padrao'),
      alcance: AlcanceMagia(tipo: 'medio'),
      efeito: EfeitoMagia(tipo: 'area', formaArea: 'esfera', tamanhoMetros: 6.0),
      duracao: DuracaoMagia(tipo: 'instantanea'),
      descricao: 'Explosão de chamas 6d6.',
      modoAlvoPadrao: ModoAlvoMagia.area,
      formulaBase: '6d6',
      tipoDanoBase: 'fogo',
      aprimoramentos: [
        AprimoramentoMagia(
          id: 'bf_mais_dano',
          descricao: '+2d6 de dano',
          custoAdicionalPM: 2,
          maxAplicacoes: null,
          operacoes: [
            OperacaoAprimoramento(
              tipo: TipoOperacaoAprimoramento.somarDados,
              valorTexto: '2d6',
            ),
          ],
        ),
      ],
    );

void main() {
  group('Etapa 3.5 — Entidades criadas por magia e UI de resolução', () {
    test('Conjurar Monstro em ponto vazio cria entidade na iniciativa que age no próprio turno e aparece no log', () {
      final mago = _combatente(
        id: 'mago',
        nome: 'Talude',
        time: TimeCombatente.heroi,
      );
      final goblin = _combatente(
        id: 'goblin',
        nome: 'Goblin',
        time: TimeCombatente.inimigo,
        pm: 0,
        modInic: 0,
      );

      final cubit = CombateCubit();
      cubit.iniciarCombate(
        [mago, goblin],
        iniciativas: const {'mago': 20, 'goblin': 2},
        posicoesIniciais: const {
          'mago': Posicao2D(1, 1),
          'goblin': Posicao2D(3, 1),
        },
      );

      final resBase = ResolverMagiaService.resolver(
        magia: _conjurarMonstro(),
        aprimoramentosSelecionados: const {},
        conjurador: const ContextoConjurador(
          conjuradorId: 'mago',
          conjuradorNome: 'Talude',
          pmAtual: 15,
          nivelPersonagem: 5,
        ),
      );

      // Ponto ocupado é bloqueado
      expect(
        cubit.conjurarEntidade(
          conjuracao: resBase.conjuracao,
          ponto: const Posicao2D(3, 1),
        ),
        isFalse,
      );

      // Ponto vazio adjacente ao goblin (2,1) dentro do alcance funciona
      expect(
        cubit.conjurarEntidade(
          conjuracao: resBase.conjuracao,
          ponto: const Posicao2D(2, 1),
        ),
        isTrue,
      );

      final invocacao = cubit.state.filaIniciativa
          .whereType<CombatenteInvocacao>()
          .first;
      expect(invocacao.nome, 'Monstro Conjurado');
      expect(invocacao.pvMax, 20);
      expect(cubit.state.posicoesCombatentes[invocacao.id], const Posicao2D(2, 1));
      expect(
        cubit.state.logCombate.any((l) => l.contains('Monstro Conjurado')),
        isTrue,
      );

      // Avança turno para a invocação agir no próprio turno
      cubit.proximoTurno();
      expect(cubit.state.combatenteAtual?.id, invocacao.id);
      cubit.executarAtaque(defensor: goblin, arma: invocacao.armas.first);
      expect(
        cubit.state.logCombate.any((l) => l.contains('Monstro Conjurado') && l.contains('Goblin')),
        isTrue,
      );

      // Fim de cena dispensa a invocação
      cubit.encerrarCena();
      expect(cubit.state.filaIniciativa.whereType<CombatenteInvocacao>(), isEmpty);
      cubit.close();
    });

    test('Conjurar Monstro aprimorado guarda snapshot e mantém valores resolvidos mesmo após PM mudar', () {
      final mago = _combatente(id: 'mago', nome: 'Talude', time: TimeCombatente.heroi, pm: 15);
      final goblin = _combatente(id: 'goblin', nome: 'Goblin', time: TimeCombatente.inimigo, pm: 0);
      final cubit = CombateCubit();
      cubit.iniciarCombate(
        [mago, goblin],
        posicoesIniciais: const {
          'mago': Posicao2D(1, 1),
          'goblin': Posicao2D(5, 5),
        },
      );

      final resAprim = ResolverMagiaService.resolver(
        magia: _conjurarMonstro(),
        aprimoramentosSelecionados: const {'cm_forte': 1},
        conjurador: const ContextoConjurador(
          conjuradorId: 'mago',
          pmAtual: 15,
          nivelPersonagem: 5,
        ),
      );
      expect(resAprim.conjuracao.custoPmTotal, 3);

      expect(
        cubit.conjurarEntidade(
          conjuracao: resAprim.conjuracao,
          ponto: const Posicao2D(2, 1),
        ),
        isTrue,
      );

      final invocacao = cubit.state.filaIniciativa
          .whereType<CombatenteInvocacao>()
          .first;
      expect(invocacao.nome, 'Monstro Grande Conjurado');
      expect(invocacao.pvMax, 40);
      expect(invocacao.defesa, 17);
      expect(invocacao.armas.first.dano, '2d6+4');
      expect(invocacao.conjuracaoSnapshot.custoPmTotal, 3);

      cubit.dispensarEntidade(invocacao.id);
      expect(cubit.state.filaIniciativa.whereType<CombatenteInvocacao>(), isEmpty);
      cubit.close();
    });

    testWidgets('ArenaMagiaSheet atualiza custo PM e exibe prévia ▲ ao marcar aprimoramento repetível', (tester) async {
      final mago = _combatente(id: 'mago', nome: 'Talude', time: TimeCombatente.heroi, pm: 15);
      final goblin = _combatente(id: 'goblin', nome: 'Goblin', time: TimeCombatente.inimigo, pm: 0);
      final cubit = CombateCubit();
      addTearDown(cubit.close);
      cubit.iniciarCombate(
        [mago, goblin],
        posicoesIniciais: const {
          'mago': Posicao2D(1, 1),
          'goblin': Posicao2D(4, 1),
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ArenaMagiaSheet(
              heroi: mago,
              todos: [mago, goblin],
              cubit: cubit,
              magiasConhecidasOverride: [_bolaDeFogo()],
            ),
          ),
        ),
      );

      await tester.tap(find.text('Bola de Fogo'));
      await tester.pumpAndSettle();

      // Marca +2d6 duas vezes
      await tester.tap(find.byKey(const Key('apr_add_bf_mais_dano')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('apr_add_bf_mais_dano')));
      await tester.pumpAndSettle();

      expect(find.text('7 PM'), findsOneWidget);
      expect(find.byKey(const Key('card_previa_conjuracao_magia')), findsOneWidget);
      expect(find.text('▲ Dano: 6d6 → 10d6'), findsOneWidget);
    });
  });
}
