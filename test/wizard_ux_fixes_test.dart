import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/personagem/personagem.dart';
import 'package:t20_creator/domain/entities/personagem/raca.dart';
import 'package:t20_creator/domain/repositories/i_personagem_repository.dart';
import 'package:t20_creator/domain/services/data_services/call_classes.dart';
import 'package:t20_creator/domain/services/data_services/call_divindades.dart';
import 'package:t20_creator/domain/services/data_services/call_poderes.dart';
import 'package:t20_creator/domain/services/data_services/catalogo_service.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/ficha_cubit.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/personagem_cubit.dart';
import 'package:t20_creator/presentation/screens/ficha/widgets/aba_mais_view.dart';
import 'package:t20_creator/presentation/screens/wizard_personagem/char_creation_screen.dart';
import 'package:t20_creator/presentation/screens/wizard_personagem/widgets/pagina_atributos.dart';
import 'package:t20_creator/presentation/screens/wizard_personagem/widgets/pagina_finalizacao.dart';
import 'package:t20_creator/presentation/screens/wizard_personagem/widgets/pagina_selecao_equipamento.dart';
import 'package:t20_creator/presentation/screens/wizard_personagem/widgets/pagina_selecao_magias.dart';

class _FakeWizardRepo implements IPersonagemRepository {
  Personagem? salvo;
  @override
  Future<void> salvar(Personagem p) async => salvo = p;
  @override
  Future<List<Personagem>> obterTodos() async => salvo != null ? [salvo!] : [];
  @override
  Future<Personagem?> obterPorId(String id) async =>
      salvo?.id == id ? salvo : null;
  @override
  Future<void> excluir(String id) async {
    if (salvo?.id == id) salvo = null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await CatalogoService.carregarTodos();
  });

  group('Wizard de Criação — Correções UX e Finalização', () {
    testWidgets(
      'Stepper sequencial, HUD de atributos, botão Próximo embaixo e sem avisos redundantes',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(400, 820));
        final cubit = PersonagemCubit();

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<PersonagemCubit>.value(
              value: cubit,
              child: const CharacterCreatorScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('wizard_stepper_sequencial')), findsOneWidget);
        expect(find.byKey(const Key('wizard_hud_atributos')), findsOneWidget);
        expect(find.byKey(const Key('btn_wizard_proximo')), findsOneWidget);
        expect(find.byKey(const Key('btn_wizard_fechar')), findsOneWidget);
        // Sem barra vermelha redundante "Escolha Uma Raça"
        expect(find.text('Escolha Uma Raça'), findsNothing);
        // Subraças Suraggel normalizadas
        expect(Raca.normalizarNome('aggelus', 'Aggelus'), 'Suraggel (Aggelus)');
        expect(Raca.normalizarNome('sulfure', 'Sulfure'), 'Suraggel (Sulfure)');

        await cubit.close();
      },
    );

    testWidgets(
      'Atributos oculta guia rápido em acordeão e Magias exibe seção de sugeridas',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(400, 820));
        final cubit = PersonagemCubit();
        cubit.selecionarClasse(BancoDeClasses.getById('clerigo')!);

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<PersonagemCubit>.value(
              value: cubit,
              child: Scaffold(body: PaginaAtributos(state: cubit.state)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('accordion_guia_atributos')), findsOneWidget);

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<PersonagemCubit>.value(
              value: cubit,
              child: Scaffold(body: PaginaSelecaoMagias(state: cubit.state)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('secao_magias_sugeridas')), findsOneWidget);

        await cubit.close();
      },
    );

    testWidgets(
      'Punição Divina pode ser ativada/desativada pelo jogador na ficha',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(400, 820));
        final pDevoto = Personagem.inicial().copyWith(
          divindade: BancoDeDivindades.todas.first,
          pmAtual: 6,
        );
        final cubit = FichaCubit(
          personagemInicial: pDevoto,
          repository: _FakeWizardRepo(),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubit,
              child: const Scaffold(body: AbaMaisView()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final sw = find.byKey(const Key('switch_punicao_divina'));
        await tester.drag(find.byType(ListView), const Offset(0, -350));
        await tester.pumpAndSettle();
        expect(sw, findsOneWidget);
        await tester.tap(sw);
        await tester.pump();
        expect(cubit.personagem.punicaoDivinaAtiva, isTrue);
        expect(cubit.personagem.pmAtual, 0);

        await cubit.close();
      },
    );

    testWidgets(
      'Equipamento oculta slots sem proficiência com acordeão e limita dinheiro inicial a 3 rolagens',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(400, 900));
        final cubit = PersonagemCubit();
        cubit.selecionarClasse(BancoDeClasses.getById('bucaneiro')!);

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<PersonagemCubit>.value(
              value: cubit,
              child: Scaffold(
                body: BlocBuilder<PersonagemCubit, PersonagemState>(
                  builder: (_, s) => PaginaSelecaoEquipamento(state: s),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Bucaneiro não tem proficiência com Escudo: não mostra "Slot Bloqueado", mostra acordeão
        expect(find.textContaining('Slot Bloqueado'), findsNothing);
        expect(find.byKey(const Key('accordion_slots_ocultos')), findsOneWidget);

        // Limite de 3 rolagens de dinheiro inicial (4d6 T$)
        final btnRolar = find.byKey(const Key('btn_rolar_dinheiro_inicial'));
        await tester.ensureVisible(btnRolar);
        for (var i = 0; i < 3; i++) {
          await tester.tap(btnRolar);
          await tester.pump();
        }
        expect(find.textContaining('(3/3)'), findsWidgets);

        await cubit.close();
      },
    );

    testWidgets(
      'Finalização renderiza sem erro de tipo quando o personagem possui poderes gerais',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(420, 900));
        final cubit = PersonagemCubit();
        cubit.selecionarClasse(BancoDeClasses.getById('guerreiro')!);
        final poderTeste = BancoDePoderes.poderesDaClasse('guerreiro').first;
        cubit.emit(
          cubit.state.copyWith(
            personagem: cubit.state.personagem.copyWith(
              poderesGerais: [poderTeste],
            ),
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<PersonagemCubit>.value(
              value: cubit,
              child: const Scaffold(body: PaginaFinalizacao()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final resumoFinder = find.text('Resumo da Ficha (Conferência Final)');
        await tester.scrollUntilVisible(
          resumoFinder,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(resumoFinder, findsOneWidget);
        expect(find.text(poderTeste.nome), findsOneWidget);

        await cubit.close();
      },
    );
  });
}
