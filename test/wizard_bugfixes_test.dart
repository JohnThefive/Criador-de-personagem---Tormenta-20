import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/habilidades_complexas/linhagem_arcanista.dart';
import 'package:t20_creator/domain/entities/personagem/classe_do_personagem.dart';
import 'package:t20_creator/domain/entities/personagem/personagem.dart';
import 'package:t20_creator/domain/repositories/i_personagem_repository.dart';
import 'package:t20_creator/domain/services/data_services/call_classes.dart';
import 'package:t20_creator/domain/services/data_services/call_divindades.dart';
import 'package:t20_creator/domain/services/data_services/call_pericias.dart';
import 'package:t20_creator/domain/services/data_services/call_poderes.dart';
import 'package:t20_creator/domain/services/data_services/call_racas.dart';
import 'package:t20_creator/domain/services/data_services/catalogo_service.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/ficha_cubit.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/personagem_cubit.dart';
import 'package:t20_creator/presentation/screens/ficha/widgets/aba_magias_view.dart';
import 'package:t20_creator/presentation/screens/wizard_personagem/widgets/pagina_atributos.dart';
import 'package:t20_creator/presentation/screens/wizard_personagem/widgets/pagina_divindades.dart';
import 'package:t20_creator/presentation/screens/wizard_personagem/widgets/pagina_pericias.dart';
import 'package:t20_creator/presentation/screens/wizard_personagem/widgets/pagina_racas.dart';
import 'package:t20_creator/presentation/screens/wizard_personagem/widgets/pagina_selecao_classe.dart';
import 'package:t20_creator/presentation/screens/wizard_personagem/widgets/pagina_selecao_magias.dart';

class _MemRepo implements IPersonagemRepository {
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

  group('Correções de Criação de Personagem e Grimório do Mago', () {
    testWidgets(
      'Raça flexível (Humano e Lefou): fechar modal com voltar não crasha e permite reabrir seletor de atributos',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 820));
        final cubit = PersonagemCubit();

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<PersonagemCubit>.value(
              value: cubit,
              child: Scaffold(
                body: BlocBuilder<PersonagemCubit, PersonagemState>(
                  builder: (_, s) => PaginaSelecaoRaca(state: s),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Toca em Humano -> abre modal de atributos
        await tester.scrollUntilVisible(
          find.text('Humano'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Humano'));
        await tester.pumpAndSettle();
        expect(find.text('Bônus de Humano'), findsOneWidget);

        // Simula botão voltar do Android fechando o bottom sheet
        Navigator.of(tester.element(find.text('Bônus de Humano'))).pop();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Reabre seletor de atributos pela tela de detalhe e seleciona 3 atributos
        final btnAttr = find.byKey(const Key('btn_escolher_atributos_raca'));
        await tester.scrollUntilVisible(
          btnAttr,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(btnAttr);
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(FilterChip, 'FOR'));
        await tester.tap(find.widgetWithText(FilterChip, 'DES'));
        await tester.tap(find.widgetWithText(FilterChip, 'CON'));
        await tester.pumpAndSettle();
        expect(cubit.state.atributosVariaveisRaca, ['FOR', 'DES', 'CON']);
        await tester.tap(find.text('CONFIRMAR BÔNUS'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Lefou também possui modificador fixo (CAR -1) E atributos flexíveis
        cubit.selecionarRaca(BancoDeRacas.getById('lefou')!);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('btn_escolher_atributos_raca')),
          findsOneWidget,
        );

        await cubit.close();
      },
    );

    testWidgets(
      'Classe (Arcanista Feiticeiro): seletor detalhado na Linhagem Feérica, Enganação treinada e limpeza ao trocar de Rubra',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(400, 860));
        final cubit = PersonagemCubit();
        final arcanista = BancoDeClasses.getById('arcanista')!;
        cubit.selecionarClasse(arcanista);
        final feiticeiro = arcanista.caminhosNivel1.firstWhere(
          (c) => c.nome == 'Feiticeiro',
        );
        cubit.selecionarCaminhoDaClasse(feiticeiro);

        // Escolhe Rubra + poder, depois troca para Feérica: poder da Rubra deve ser limpo
        cubit.selecionarLinhagem(LinhagemRubra());
        cubit.atualizarEscolhaHook(
          'linhagem_rubra_poder',
          BancoDePoderesGerais.poderesTormenta.first.key,
        );
        cubit.selecionarLinhagem(
          LinhagemFeerica(magiaBonusEncantamentoOuIlusao: 'A Escolher'),
        );
        expect(
          cubit.state.personagem.escolhasHooks['linhagem_rubra_poder'],
          isNull,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<PersonagemCubit>.value(
              value: cubit,
              child: Scaffold(
                body: BlocBuilder<PersonagemCubit, PersonagemState>(
                  builder: (_, s) => PaginaSelecaoClasse(state: s),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final btnMagia = find.byKey(const Key('btn_escolher_magia_feerica'));
        await tester.scrollUntilVisible(
          btnMagia,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(btnMagia);
        await tester.pumpAndSettle();
        await tester.tap(btnMagia);
        await tester.pumpAndSettle();

        expect(find.text('Linhagem Feérica — Magia Bônus'), findsOneWidget);
        expect(find.byIcon(Icons.info_outline_rounded), findsWidgets);

        await tester.enterText(find.byType(TextField).last, 'Enfeitiçar');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Enfeitiçar').last);
        await tester.pumpAndSettle();

        cubit.consolidarClasse();
        expect(cubit.state.personagem.periciasTreinadas, contains('ENGANACAO'));
        expect(
          cubit.state.personagem.magiasConhecidas,
          contains('enfeiticar'),
        );
        expect(cubit.state.personagem.poderesGerais, isEmpty);

        await cubit.close();
      },
    );

    testWidgets(
      'Grimório do Mago na Ficha: memoriza até metade das magias e filtra corretamente',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(400, 820));
        final arcanista = BancoDeClasses.getById('arcanista')!;
        final mago = arcanista.caminhosNivel1.firstWhere(
          (c) => c.nome == 'Mago',
        );
        final pMago = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(
              classeDefinicao: arcanista,
              nivel: 1,
              caminhoEscolhido: mago,
            ),
          ],
          magiasConhecidas: const [
            'armadura_arcana',
            'area_escorregadia',
            'seta_infalivel_de_talude',
            'adaga_mental',
          ],
        );

        final cubit = FichaCubit(
          personagemInicial: pMago,
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubit,
              child: const Scaffold(body: AbaMagiasView()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('painel_grimorio_mago')), findsOneWidget);
        expect(find.text('Memorizadas: 0/2'), findsOneWidget);

        await cubit.alternarMagiaMemorizadaMago('armadura_arcana');
        await cubit.alternarMagiaMemorizadaMago('adaga_mental');
        final terceira = await cubit.alternarMagiaMemorizadaMago(
          'area_escorregadia',
        );
        expect(terceira, isFalse);
        expect(cubit.personagem.magiasMemorizadasMago.length, 2);

        await tester.pumpAndSettle();
        expect(find.text('Memorizadas: 2/2'), findsOneWidget);

        await cubit.close();
      },
    );

    testWidgets(
      'Atributos: rolagem tem botão Trocar método antes de rolar e cards não dão overflow em tela estreita',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 800));
        final cubit = PersonagemCubit();
        cubit.selecionarRaca(BancoDeRacas.getById('elfo')!);
        cubit.escolherMetodoAtributos(MetodoAtributos.rolagem);

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<PersonagemCubit>.value(
              value: cubit,
              child: Scaffold(
                body: BlocBuilder<PersonagemCubit, PersonagemState>(
                  builder: (_, s) => PaginaAtributos(state: s),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Botão de voltar/trocar método visível antes de rolar
        final btnVoltar = find.byKey(
          const Key('btn_trocar_metodo_rolagem_vazia'),
        );
        expect(btnVoltar, findsOneWidget);
        await tester.tap(btnVoltar);
        await tester.pumpAndSettle();
        expect(cubit.state.metodoAtributos, MetodoAtributos.nenhum);

        // Volta para rolagem e rola os dados: sem overflow nos cards (CON/INT + bônus racial)
        cubit.escolherMetodoAtributos(MetodoAtributos.rolagem);
        cubit.rolarDados();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await cubit.close();
      },
    );

    testWidgets(
      'Divindades: Energia Positiva (Sol) e Negativa (Lua) possuem exatamente a mesma altura',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(380, 820));
        final cubit = PersonagemCubit();
        cubit.selecionarDivindade(BancoDeDivindades.getById('wynna')!);

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<PersonagemCubit>.value(
              value: cubit,
              child: Scaffold(
                body: BlocBuilder<PersonagemCubit, PersonagemState>(
                  builder: (_, s) => PaginaSelecaoDivindade(state: s),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final posFinder = find.byKey(const Key('card_energia_positiva'));
        final negFinder = find.byKey(const Key('card_energia_negativa'));
        await tester.scrollUntilVisible(
          posFinder,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.wb_sunny_rounded), findsOneWidget);
        expect(find.byIcon(Icons.nightlight_round), findsOneWidget);

        final hPos = tester.getSize(posFinder).height;
        final hNeg = tester.getSize(negFinder).height;
        expect(hPos, equals(hNeg));

        await cubit.close();
      },
    );

    test('Ofícios especiais possuem descrições específicas e distintas', () {
      const chaves = [
        'OFICIO_ALQUIMISTA',
        'OFICIO_ARMEIRO',
        'OFICIO_ARTESANATO',
        'OFICIO_COZINHEIRO',
        'OFICIO_ENGENHOQUEIRO',
        'OFICIO_ESCRIBA',
      ];
      final generica = BancoDePericias.getByKey('OFICIO').descricao;
      final descricoes = <String>{};
      for (final k in chaves) {
        final p = BancoDePericias.getByKey(k);
        expect(p.key, k);
        expect(p.descricao, isNot(equals(generica)));
        descricoes.add(p.descricao);
      }
      expect(descricoes.length, chaves.length);
    });

    testWidgets(
      'Magias: ao atingir o limite não exibe SnackBar vermelho',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(400, 820));
        final cubit = PersonagemCubit();
        cubit.selecionarClasse(BancoDeClasses.getById('clerigo')!);
        cubit.definirMagias(const [
          'curar_ferimentos',
          'comando',
          'escudo_da_fe',
        ]);

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<PersonagemCubit>.value(
              value: cubit,
              child: Scaffold(
                body: BlocBuilder<PersonagemCubit, PersonagemState>(
                  builder: (_, s) => PaginaSelecaoMagias(state: s),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Toca numa magia extra não selecionada (ex.: Proteção Divina)
        final extra = find.text('Proteção Divina');
        if (extra.evaluate().isNotEmpty) {
          await tester.tap(extra.first);
          await tester.pumpAndSettle();
        }
        expect(find.byType(SnackBar), findsNothing);

        await cubit.close();
      },
    );

    testWidgets(
      'Perícias: agrupadas por atributo, detalhes sob demanda via ícone ⓘ e exibição de já treinadas',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(400, 820));
        final cubit = PersonagemCubit();
        cubit.selecionarClasse(BancoDeClasses.getById('arcanista')!);
        cubit.selecionarLinhagem(
          LinhagemFeerica(magiaBonusEncantamentoOuIlusao: 'Enfeitiçar'),
        );
        cubit.atualizarEscolhaHook('linhagem_feerica_magia', 'enfeiticar');
        cubit.consolidarClasse();

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<PersonagemCubit>.value(
              value: cubit,
              child: Scaffold(
                body: BlocBuilder<PersonagemCubit, PersonagemState>(
                  builder: (_, s) => PaginaSelecaoPericias(state: s),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Enganação da Linhagem Feérica aparece como já treinada
        expect(find.textContaining('Enganação'), findsWidgets);

        // Descrição da perícia NÃO polui o card antes de tocar no ⓘ
        final misticismo = BancoDePericias.getByKey('MISTICISMO');
        expect(find.text(misticismo.descricao), findsNothing);

        await tester.tap(find.byKey(const Key('btn_info_pericia_MISTICISMO')));
        await tester.pumpAndSettle();
        expect(find.text(misticismo.descricao), findsOneWidget);

        await cubit.close();
      },
    );
  });
}
