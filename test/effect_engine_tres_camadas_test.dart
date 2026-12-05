import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/presentation/screens/ficha/widgets/aba_geral_view.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/ficha_cubit.dart';
import 'package:t20_creator/domain/services/data_services/call_armas.dart';
import 'ficha_cubit_test.dart' show FakePersonagemRepository;
import 'package:t20_creator/domain/entities/equipamento/protecao.dart';
import 'package:t20_creator/domain/entities/personagem/classe_do_personagem.dart';
import 'package:t20_creator/domain/entities/personagem/personagem.dart';
import 'package:t20_creator/domain/entities/personagem/poder.dart';
import 'package:t20_creator/domain/services/data_services/call_armaduras.dart';
import 'package:t20_creator/domain/services/data_services/call_classes.dart';
import 'package:t20_creator/domain/services/data_services/call_poderes.dart';
import 'package:t20_creator/domain/services/data_services/catalogo_service.dart';
import 'package:t20_creator/domain/services/ficha_services/motor_modificadores_service.dart';
import 'package:t20_creator/domain/services/powers_service/effect_engine.dart';

void main() {
  group('EffectEngine — Arquitetura em 3 Camadas de Hooks', () {
    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      CatalogoService.resetar();
      await CatalogoService.carregarTodos();
    });

    test(
      'PM e hooks acompanham o ataque elegível e cada uso da reação',
      () async {
        final p = Personagem.inicial().copyWith(
          poderesGerais: [
            for (final id in ['ataque_poderoso', 'furia', 'durao'])
              BancoDePoderes.getByKey(id)!,
          ],
          classe_do_personagem: [
            ClasseDoPersonagem(
              classeDefinicao: BancoDeClasses.getById('guerreiro')!,
              nivel: 4,
            ),
          ],
          pmAtual: 5,
          pvAtual: 18,
        );
        final ficha = FichaCubit(
          personagemInicial: p,
          repository: FakePersonagemRepository(),
          debounceDuration: Duration.zero,
        );
        addTearDown(ficha.close);
        await ficha.ativarHook('furia');
        expect(ficha.personagem.pmAtual, 3);
        await ficha.ativarHook('ataque_poderoso');
        final arco = BancoDeArmas.todas.firstWhere((a) => !a.ehCorpoACorpo);
        final espada = BancoDeArmas.todas.firstWhere((a) => a.ehCorpoACorpo);
        expect(ficha.iniciarRolagemComArma(arco), (ataque: 0, dano: 0));
        expect(ficha.iniciarRolagemComArma(espada), (ataque: 0, dano: 7));
        expect(ficha.iniciarRolagemComArma(espada), (ataque: 2, dano: 2));
        await ficha.ativarHook('durao', danoRecebido: 9);
        expect(ficha.personagem.pvAtual, 14);
        expect(ficha.personagem.pmAtual, 0);
        await ficha.ativarHook('durao', danoRecebido: 9);
        expect(ficha.personagem.pvAtual, 14);
        expect(ficha.state.mensagemErro, contains('PM insuficiente'));
      },
    );

    testWidgets('Ações rápidas debitam PM e aplicam bônus no diálogo de dano', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(900, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final arma = BancoDeArmas.todas.firstWhere(
        (a) => a.ehCorpoACorpo && a.dano == '1d6',
      );
      final p = Personagem.inicial().copyWith(
        classe_do_personagem: [
          ClasseDoPersonagem(
            classeDefinicao: BancoDeClasses.getById('barbaro')!,
            nivel: 4,
          ),
        ],
        armas: [arma],
        pmAtual: 5,
        poderesGerais: [
          for (final id in ['furia', 'ataque_poderoso'])
            BancoDePoderes.getByKey(id)!,
        ],
      );
      final ficha = FichaCubit(
        personagemInicial: p,
        repository: FakePersonagemRepository(),
        debounceDuration: Duration.zero,
      );
      addTearDown(ficha.close);
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(
            value: ficha,
            child: const Scaffold(body: AbaGeralView()),
          ),
        ),
      );
      for (final nome in ['Fúria', 'Ataque Poderoso']) {
        final chip = find
            .ancestor(
              of: find.textContaining('$nome ('),
              matching: find.byType(FilterChip),
            )
            .first;
        await tester.ensureVisible(chip);
        await tester.tap(chip);
        await tester.pump();
      }
      expect(ficha.personagem.pmAtual, 3);
      final atacar = find.text('Atacar').first;
      await tester.ensureVisible(atacar);
      await tester.tap(atacar);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn_rolar_ataque')));
      await tester.pump();
      expect(ficha.personagem.togglesCombateAtivos, {'furia'});
      await tester.tap(find.byKey(const Key('btn_ir_para_dano')));
      await tester.pump();
      expect(
        find.text('Bônus base (+${p.getValorFinal('FOR') + 7}) + Extra'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('btn_rolar_dano')));
      await tester.pump();
      expect(find.byKey(const Key('dano_resultado_final')), findsOneWidget);
    });

    test(
      'Camada 1 (declarative): Esquiva, Vitalidade, Vontade de Ferro, Costas Largas e Ataque Poderoso',
      () {
        final guerreiro = BancoDeClasses.getById('guerreiro')!;
        final esquiva = BancoDePoderes.getByKey('esquiva')!;
        final vitalidade = BancoDePoderes.getByKey('vitalidade')!;
        final vontade = BancoDePoderes.getByKey('vontade_de_ferro')!;
        final costas = BancoDePoderes.getByKey('costas_largas')!;
        final ataquePod = BancoDePoderes.getByKey('ataque_poderoso')!;

        final p = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(classeDefinicao: guerreiro, nivel: 4),
          ],
          poderesGerais: [esquiva, vitalidade, vontade, costas, ataquePod],
        );

        final res = EffectEngine.avaliar(p);
        expect(
          MotorModificadoresService.calcularBonusDeclarativoDefesa(p),
          equals(2),
        );
        expect(
          MotorModificadoresService.calcularBonusDeclarativoPericia(
            p,
            'REFLEXOS',
          ),
          equals(2),
        );
        expect(
          MotorModificadoresService.calcularBonusDeclarativoPV(p),
          equals(4),
        );
        expect(
          MotorModificadoresService.calcularBonusDeclarativoPM(p),
          equals(2),
        );
        expect(
          MotorModificadoresService.calcularBonusDeclarativoLimiteCarga(p),
          equals(5),
        );
        expect(
          res.togglesCombate.any(
            (t) => t.id == 'ataque_poderoso' && t.damageBonus == 5,
          ),
          isTrue,
        );
      },
    );

    test(
      'Camada 2 (custom_handler): Linha Encouraçado e Poderes da Tormenta escaláveis',
      () {
        final encouracado = BancoDePoderes.getByKey('encouracado')!;
        final inexpugnavel = BancoDePoderes.getByKey('inexpugnavel')!;
        final carapaca = BancoDePoderes.getByKey('carapaca')!;
        final antenas = BancoDePoderes.getByKey('antenas')!;
        final olhos = BancoDePoderes.getByKey('olhos_vermelhos')!;
        final armaduraPesada = BancoDeArmaduras.armadurasPesadas().first;

        final p = Personagem.inicial().copyWith(
          armaduraEquipada: armaduraPesada,
          poderesGerais: [encouracado, inexpugnavel, carapaca, antenas, olhos],
        );

        // Encouraçado (+2) + Inexpugnável (+2) + Carapaça (+1 base +1 por 2 outros Tormenta = +2) => +6
        expect(
          MotorModificadoresService.calcularBonusDeclarativoDefesa(p),
          equals(6),
        );
        // Antenas com 3 poderes da Tormenta => +2 em Percepção
        expect(
          MotorModificadoresService.calcularBonusDeclarativoPericia(
            p,
            'PERCEPCAO',
          ),
          equals(2),
        );
      },
    );

    test(
      'Camada 3 (manual_only / pm_action_manual): transparência sem inventar bônus falsos',
      () {
        final altaArcana = BancoDePoderes.getByKey('alta_arcana')!;
        final p = Personagem.inicial().copyWith(poderesGerais: [altaArcana]);

        final res = EffectEngine.avaliar(p);
        final avaliado = res.poderesAvaliados.firstWhere(
          (a) => a.poder.key == 'alta_arcana',
        );
        expect(avaliado.tier, equals(HookTier.manualOnly));
        expect(avaliado.ehAutomatico, isFalse);
        expect(res.somaStat('defesa'), equals(0));
        expect(res.somaStat('pv'), equals(0));
      },
    );

    test('Escudo equipado ativa Estilo de Arma e Escudo (+2 Defesa)', () {
      final estilo = BancoDePoderes.getByKey('estilo_de_arma_e_escudo')!;
      final escudo = BancoDeArmaduras.escudos().firstWhere(
        (e) => e.tipo == TipoProtecao.escudoLeve,
      );

      final semEscudo = Personagem.inicial().copyWith(poderesGerais: [estilo]);
      expect(
        MotorModificadoresService.calcularBonusDeclarativoDefesa(semEscudo),
        equals(0),
      );

      final comEscudo = semEscudo.copyWith(escudoEquipado: escudo);
      expect(
        MotorModificadoresService.calcularBonusDeclarativoDefesa(comEscudo),
        equals(2),
      );
    });
  });
}
