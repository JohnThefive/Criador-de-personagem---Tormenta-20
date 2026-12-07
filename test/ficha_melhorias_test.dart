import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/habilidades_complexas/engenhoca.dart';
import 'package:t20_creator/domain/entities/habilidades_complexas/golpe_pessoal.dart';
import 'package:t20_creator/domain/entities/habilidades_complexas/linhagem_arcanista.dart';
import 'package:t20_creator/domain/entities/personagem/atributos.dart';
import 'package:t20_creator/domain/entities/personagem/classe_do_personagem.dart';
import 'package:t20_creator/domain/entities/personagem/divindade.dart';
import 'package:t20_creator/domain/entities/personagem/personagem.dart';
import 'package:t20_creator/domain/entities/personagem/poder.dart';
import 'package:t20_creator/domain/validators/validador_divindade.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/personagem_cubit.dart';
import 'package:t20_creator/domain/repositories/i_personagem_repository.dart';
import 'package:t20_creator/domain/services/data_services/call_armaduras.dart';
import 'package:t20_creator/domain/services/data_services/call_armas.dart';
import 'package:t20_creator/domain/services/data_services/call_classes.dart';
import 'package:t20_creator/domain/services/data_services/call_divindades.dart';
import 'package:t20_creator/domain/services/data_services/call_itens.dart';
import 'package:t20_creator/domain/services/data_services/call_origens.dart';
import 'package:t20_creator/domain/services/data_services/call_poderes.dart';
import 'package:t20_creator/domain/services/data_services/call_racas.dart';
import 'package:t20_creator/domain/services/data_services/catalogo_service.dart';
import 'package:t20_creator/domain/entities/personagem/resumo_level_up.dart';
import 'package:t20_creator/domain/services/ficha_services/calculo_ficha_service.dart';
import 'package:t20_creator/domain/services/ficha_services/regras_carga_service.dart';
import 'package:t20_creator/domain/services/powers_service/aprendizado_magia_service.dart';
import 'package:t20_creator/domain/services/powers_service/effect_engine.dart';
import 'package:t20_creator/domain/services/powers_service/poder_validador_service.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/evolucao_cubit.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/ficha_cubit.dart';
import 'package:t20_creator/presentation/screens/ficha/ficha_screen.dart';
import 'package:t20_creator/presentation/screens/ficha/widgets/aba_geral_view.dart';
import 'package:t20_creator/presentation/screens/ficha/widgets/aba_habilidades_view.dart';
import 'package:t20_creator/presentation/screens/ficha/widgets/aba_inventario_view.dart';
import 'package:t20_creator/presentation/screens/ficha/widgets/aba_magias_view.dart';
import 'package:t20_creator/presentation/screens/ficha/widgets/aba_pericias_view.dart';
import 'package:t20_creator/presentation/screens/ficha/widgets/dialog_level_up_wizard.dart';
import 'package:t20_creator/presentation/screens/ficha/widgets/dialogo_rolagem_dado.dart';
import 'package:t20_creator/presentation/screens/ficha/widgets/modal_catalogo_magias.dart';
import 'package:t20_creator/presentation/screens/ficha/widgets/modal_loja_inventario.dart';
import 'package:t20_creator/presentation/screens/ficha/widgets/modal_progressao_multiclasse.dart';
import 'package:t20_creator/domain/services/data_services/call_magias.dart';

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

  group('Melhorias da Ficha do Personagem', () {
    testWidgets(
      'RD específica: Feiticeiro Dracônico mostra lembrete visual no card e permite adicionar RD por tipo',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 820));
        final arcanista = BancoDeClasses.getById('arcanista')!;
        final feiticeiro = arcanista.caminhosNivel1.firstWhere(
          (c) => c.nome == 'Feiticeiro',
        );
        final p = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(
              classeDefinicao: arcanista,
              nivel: 1,
              caminhoEscolhido: feiticeiro,
              linhagemEscolhida: LinhagemDraconica(
                tipoDanoEscolhido: TipoDanoDraconico.fogo,
              ),
            ),
          ],
        );
        final cubit = FichaCubit(
          personagemInicial: p,
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubit,
              child: const Scaffold(body: AbaGeralView()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('card_rd_topo')), findsOneWidget);
        expect(find.textContaining('Fogo 5'), findsOneWidget);

        await cubit.adicionarRdEspecifica(
          tipo: 'Frio',
          valor: 10,
          origem: 'Anel do Inverno',
        );
        await tester.pumpAndSettle();
        expect(cubit.personagem.rdsEspecificasCustom.length, 1);
        expect(cubit.personagem.rdsEspecificasCustom.first.tipo, 'Frio');
        expect(find.textContaining('(+1)'), findsOneWidget);

        await cubit.close();
      },
    );

    testWidgets(
      'FichaScreen: ícone X pede confirmação ao sair e alerta inicial aparece na 1ª abertura',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 820));
        final p = Personagem.inicial();
        await tester.pumpWidget(
          MaterialApp(
            home: FichaScreen(
              personagemInicial: p,
              repository: _MemRepo(),
              forcarAvisoInicial: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Alerta de primeira abertura
        expect(find.text('Bem-vindo à sua Ficha!'), findsOneWidget);
        await tester.tap(find.text('Entendi!'));
        await tester.pumpAndSettle();
        expect(find.text('Bem-vindo à sua Ficha!'), findsNothing);

        // Botão X no topo esquerdo abre confirmação de saída
        expect(find.byKey(const Key('btn_ficha_sair')), findsOneWidget);
        expect(find.byIcon(Icons.close_rounded), findsOneWidget);
        await tester.tap(find.byKey(const Key('btn_ficha_sair')));
        await tester.pumpAndSettle();
        expect(find.text('Voltar para a Home?'), findsOneWidget);
        await tester.tap(find.text('Ficar na Ficha'));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'Perícias: Outros aceita motivo, botões +/- e bloqueia valores ilógicos',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 820));
        final cubit = FichaCubit(
          personagemInicial: Personagem.inicial(),
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );

        await cubit.definirOutrosBonusPericia(
          'CONHECIMENTO',
          999,
          motivo: 'Item - Coleção de Livros',
        );
        expect(cubit.personagem.obterOutrosBonusPericia('CONHECIMENTO'), 30);
        expect(
          cubit.personagem.obterMotivoOutrosPericia('CONHECIMENTO'),
          'Item - Coleção de Livros',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubit,
              child: const Scaffold(body: AbaPericiasView()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await cubit.close();
      },
    );

    testWidgets(
      'Poderes: sem Caminho do Arcanista/Necromante, sem lápis p/ Arcanista, passivo sem PM, Vontade de Ferro e acordeões Inatas',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 800));
        final poderesArcanista = BancoDePoderes.poderesDaClasse('arcanista');
        expect(
          poderesArcanista.any(
            (p) =>
                p.key.toLowerCase() == 'caminho_do_arcanista' ||
                p.key.toLowerCase() == 'caminho_do_necromante',
          ),
          isFalse,
        );

        final arcanista = BancoDeClasses.getById('arcanista')!;
        final mago = arcanista.caminhosNivel1.firstWhere(
          (c) => c.nome == 'Mago',
        );
        final escriba = poderesArcanista.firstWhere(
          (p) => p.key.toLowerCase() == 'escriba_arcano',
        );
        final vontadeFerro = BancoDePoderesGerais.getByKey('vontade_de_ferro')!;

        final p = Personagem.inicial().copyWith(
          raca: BancoDeRacas.getById('elfo'),
          origem: BancoDeOrigens.getById('acolito'),
          divindade: BancoDeDivindades.getById('tanna_toh'),
          classe_do_personagem: [
            ClasseDoPersonagem(
              classeDefinicao: arcanista,
              nivel: 2,
              caminhoEscolhido: mago,
              poderesEscolhidos: [escriba],
            ),
          ],
          poderesGerais: [vontadeFerro],
        );

        // Vontade de Ferro: +1 PM a cada 2 níveis (+1 no nv 2) e +2 Vontade
        expect(p.bonusDeclarativoPericia('VONTADE'), greaterThanOrEqualTo(2));

        final cubit = FichaCubit(
          personagemInicial: p,
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubit,
              child: const Scaffold(body: AbaHabilidadesView()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Sub-aba Poderes mostra Escriba Arcano como Passiva (sem botão ⚡ PM)
        expect(find.text('Escriba Arcano'), findsOneWidget);
        expect(find.text('Passiva'), findsWidgets);

        // Alterna para sub-aba Inatas -> acordeões de Raça, Origem, Devoção e Classe (sem lápis no Caminho do Arcanista)
        await tester.tap(find.byKey(const Key('subaba_poderes_inatas')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('acordeao_inatas_raca')), findsOneWidget);
        expect(find.byKey(const Key('acordeao_inatas_origem')), findsOneWidget);
        expect(find.byKey(const Key('acordeao_inatas_devocao')), findsOneWidget);
        expect(
          find.byKey(const Key('acordeao_inatas_classe_0')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('acordeao_inatas_classe_0')));
        await tester.pumpAndSettle();
        expect(find.text('Caminho: Mago'), findsOneWidget);
        expect(find.byIcon(Icons.edit), findsNothing);

        await cubit.close();
      },
    );

    testWidgets(
      'Inventário & Loja T20: carrega catálogo SQLite, filtra e compra descontando Tibares',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 820));
        expect(BancoDeItens.todos.length, greaterThan(50));

        final cubit = FichaCubit(
          personagemInicial: Personagem.inicial().copyWith(tibares: 50),
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );

        final okCompra = await cubit.comprarItemLoja(
          nome: 'Corda',
          precoTibar: 1,
          espacos: 1,
        );
        expect(okCompra, isTrue);
        expect(cubit.personagem.tibares, 49);
        expect(cubit.personagem.itensInventario, contains('Corda (1 esp)'));

        final semSaldo = await cubit.comprarItemLoja(
          nome: 'Item Caro',
          precoTibar: 500,
          espacos: 1,
        );
        expect(semSaldo, isFalse);

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubit,
              child: const Scaffold(body: AbaInventarioView()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('btn_abrir_loja_inventario')));
        await tester.pumpAndSettle();
        expect(find.text('Loja de Arton (T20 JdA)'), findsOneWidget);
        expect(find.byKey(const Key('filtro_loja_armas')), findsOneWidget);
        expect(find.byKey(const Key('btn_ordenar_loja')), findsOneWidget);

        await cubit.close();
      },
    );

    testWidgets(
      'Detalhes de Perícia (Outros) em tela estreita 320dp não sofre overflow',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 740));
        final cubit = FichaCubit(
          personagemInicial: Personagem.inicial(),
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );
        await cubit.definirOutrosBonusPericia(
          'ACROBACIA',
          4,
          motivo: 'Item mágico muito longo - Botas Élficas de Acrobacia Suprema',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubit,
              child: const Scaffold(body: AbaPericiasView()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Abre detalhes da primeira perícia visível (botão ⓘ)
        await tester.enterText(find.byType(TextField).first, 'Acrobacia');
        await tester.pumpAndSettle();
        final infoIcons = find.byIcon(Icons.info_outline_rounded);
        await tester.tap(infoIcons.first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Abre o editor de Buff/Debuff em tela de 320dp
        await tester.tap(find.byKey(const Key('btn_editar_outros_pericia')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('btn_pericia_debuff_5')), findsOneWidget);
        expect(find.byKey(const Key('btn_pericia_buff_5')), findsOneWidget);

        await tester.tap(find.text('Cancelar'));
        await tester.pumpAndSettle();
        await cubit.close();
      },
    );

    testWidgets(
      'Inatas exibe símbolos de Raça/Divindade/Classe e Resumo não repete RD',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 820));
        final arcanista = BancoDeClasses.getById('arcanista')!;
        final p = Personagem.inicial().copyWith(
          raca: BancoDeRacas.getById('elfo'),
          divindade: BancoDeDivindades.getById('wynna'),
          classe_do_personagem: [
            ClasseDoPersonagem(classeDefinicao: arcanista, nivel: 1),
          ],
        );
        final cubit = FichaCubit(
          personagemInicial: p,
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubit,
              child: const Scaffold(body: AbaHabilidadesView()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('subaba_poderes_inatas')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('icone_inata_raca')), findsOneWidget);
        expect(find.byKey(const Key('icone_inata_divindade')), findsOneWidget);
        expect(find.byKey(const Key('icone_inata_classe_0')), findsOneWidget);

        await tester.tap(find.byKey(const Key('subaba_poderes_resumo')));
        await tester.pumpAndSettle();
        expect(find.text('Reduções de Dano Diversas (RDs)'), findsNothing);

        await cubit.close();
      },
    );

    testWidgets(
      'Subir de nível logo após Carga pede confirmação e Retroceder Nível restaura PV, PM, poderes e perícias',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 820));
        final arcanista = BancoDeClasses.getById('arcanista')!;
        final mago = arcanista.caminhosNivel1.firstWhere(
          (c) => c.nome == 'Mago',
        );
        final pInicial = Personagem.inicial().copyWith(
          nome: 'Merlin',
          classe_do_personagem: [
            ClasseDoPersonagem(
              classeDefinicao: arcanista,
              nivel: 1,
              caminhoEscolhido: mago,
            ),
          ],
          pvAtual: 8,
          pmAtual: 6,
          tibares: 20,
        );

        final cubit = FichaCubit(
          personagemInicial: pInicial,
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubit,
              child: const Scaffold(body: AbaGeralView()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Rola até o final da AbaGeralView para ver o card SUBIR DE NÍVEL após Carga
        await tester.scrollUntilVisible(
          find.byKey(const Key('btn_subir_nivel_inicio')),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.byKey(const Key('card_subir_nivel_inicio')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('btn_subir_nivel_inicio')));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Progressão & Multiclasse'),
          findsOneWidget,
        );
        await tester.tap(find.byIcon(Icons.close).first);
        await tester.pumpAndSettle();
        expect(cubit.personagem.nivelPersonagem, 1);

        // Sobe para o nível 2 e faz alterações de nível 2 (poder, magia, perícia/outros, gasto de ouro)
        final pvNv1 = cubit.personagem.pvTotal;
        final pmNv1 = cubit.personagem.pmTotal;
        final resumo = await cubit.subirNivelComResumo(0);
        expect(resumo, isNotNull);
        expect(cubit.personagem.nivelPersonagem, 2);
        expect(cubit.personagem.pvTotal, greaterThan(pvNv1));
        expect(cubit.personagem.pmTotal, greaterThan(pmNv1));

        final poderExtra = BancoDePoderesGerais.getByKey('vontade_de_ferro')!;
        await cubit.adicionarPoderExtra(poderExtra);
        await cubit.definirOutrosBonusPericia(
          'MISTICISMO',
          5,
          motivo: 'Buff escolhido no nível 2',
        );
        await cubit.definirTibares(prata: 77);

        // Retrocede o nível 2 -> restaura estado exato do nível 1 preservando os Tibares atuais
        final retrocedeu = await cubit.retrocederUltimoNivel();
        expect(retrocedeu, isTrue);
        expect(cubit.personagem.nivelPersonagem, 1);
        expect(cubit.personagem.pvTotal, pvNv1);
        expect(cubit.personagem.pmTotal, pmNv1);
        expect(cubit.personagem.poderesGerais, isEmpty);
        expect(cubit.personagem.obterOutrosBonusPericia('MISTICISMO'), 0);
        expect(cubit.personagem.obterMotivoOutrosPericia('MISTICISMO'), isNull);
        expect(cubit.personagem.tibares, 77);

        await cubit.close();
      },
    );

    testWidgets(
      'Seletores unificados de Armas e Mochila exibem filtros, preços e atributos formatados',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 820));
        final cubit = FichaCubit(
          personagemInicial: Personagem.inicial(),
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubit,
              child: const Scaffold(body: AbaInventarioView()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('+ Arma'));
        await tester.pumpAndSettle();
        expect(find.text('Arsenal de Armas'), findsOneWidget);
        expect(find.byKey(const Key('filtro_loja_marcial')), findsOneWidget);
        expect(find.textContaining('Alcance:'), findsWidgets);
        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('+ Item'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('+ Item'));
        await tester.pumpAndSettle();
        expect(find.text('Mochila & Equipamentos'), findsOneWidget);
        expect(find.byKey(const Key('filtro_loja_alquimico')), findsOneWidget);
        expect(
          find.byKey(const Key('btn_catalogo_item_personalizado')),
          findsOneWidget,
        );
        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();

        await cubit.close();
      },
    );

    testWidgets(
      'Magias: CD customizável por escola, tradição ou magia específica atualiza card e badge da magia',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 820));
        final arcanista = BancoDeClasses.getById('arcanista')!;
        final magiaEncantamento = BancoDeMagias.todas.firstWhere(
          (m) => m.circulo == 1 && m.escola.toLowerCase().contains('encant'),
        );
        final magiaEvocacao = BancoDeMagias.todas.firstWhere(
          (m) => m.circulo == 1 && m.escola.toLowerCase().contains('evoc'),
        );

        final p = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(classeDefinicao: arcanista, nivel: 1),
          ],
          magiasConhecidas: [magiaEncantamento.id, magiaEvocacao.id],
        );
        final cubit = FichaCubit(
          personagemInicial: p,
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );

        await cubit.adicionarCdEspecificaMagia(
          categoria: 'escola',
          alvo: 'Encantamento',
          bonus: 2,
          origem: 'Linhagem Feérica',
        );
        await cubit.adicionarCdEspecificaMagia(
          categoria: 'magia',
          alvo: magiaEvocacao.nome,
          bonus: 3,
          origem: 'Foco em Magia',
        );

        expect(
          cubit.personagem.bonusCdEspecificoParaMagia(
            magiaId: magiaEncantamento.id,
            magiaNome: magiaEncantamento.nome,
            escola: magiaEncantamento.escola,
            tipo: magiaEncantamento.tipo,
          ),
          2,
        );
        expect(
          cubit.personagem.bonusCdEspecificoParaMagia(
            magiaId: magiaEvocacao.id,
            magiaNome: magiaEvocacao.nome,
            escola: magiaEvocacao.escola,
            tipo: magiaEvocacao.tipo,
          ),
          3,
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
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('card_cd_magia_topo')), findsOneWidget);
        expect(find.textContaining('Encantamento +2'), findsOneWidget);
        expect(
          find.byKey(Key('badge_cd_magia_${magiaEncantamento.id}')),
          findsOneWidget,
        );

        // Abre e fecha o sheet de CD após adicionar modificador (sem erro de lifecycle/_dependents)
        await tester.tap(find.byKey(const Key('card_cd_magia_topo')));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const Key('btn_salvar_cd_especifica')),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.enterText(
          find.byKey(const Key('input_cd_especifica_origem')),
          'Foco',
        );
        await tester.tap(find.byKey(const Key('btn_salvar_cd_especifica')));
        await tester.pumpAndSettle();
        Navigator.of(
          tester.element(find.byKey(const Key('btn_salvar_cd_especifica'))),
        ).pop();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await cubit.close();
      },
    );

    testWidgets(
      'Catálogo de magias no Level Up (modoEstritoLevelUp) bloqueia magias não liberadas pela classe',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 820));
        final arcanista = BancoDeClasses.getById('arcanista')!;
        final p = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(classeDefinicao: arcanista, nivel: 3),
          ],
        );
        final cubit = FichaCubit(
          personagemInicial: p,
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ModalCatalogoMagias(
                personagem: p,
                todasMagias: BancoDeMagias.todas,
                conhecidasIds: const [],
                circuloMaximoDesbloqueado: 1,
                modoEstritoLevelUp: true,
                onAdicionar: (_, _) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Sem switch de magia extra e sem círculos bloqueados
        expect(find.byKey(const Key('switch_magia_extra_poder')), findsNothing);
        expect(find.text('2º 🔒'), findsNothing);
        expect(find.byIcon(Icons.lock_outline), findsNothing);

        await cubit.close();
      },
    );

    test(
      'Poderes repetíveis (escolher várias vezes) permanecem elegíveis e removem 1 cópia por vez',
      () async {
        final arcanista = BancoDeClasses.getById('arcanista')!;
        final poderesArc = BancoDePoderes.poderesDaClasse('arcanista');
        final conhecimentoMagico = poderesArc.firstWhere(
          (p) => PoderValidadorService.permiteMultiplasEscolhas(p),
        );

        final p = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(classeDefinicao: arcanista, nivel: 4),
          ],
        );
        final evolucao = EvolucaoCubit(
          personagem: p,
          repository: _MemRepo(),
        );

        await evolucao.aprenderPoder(conhecimentoMagico);
        await evolucao.aprenderPoder(conhecimentoMagico);
        expect(
          evolucao.state.classeAtual.poderesEscolhidos
              .where((x) => x.key == conhecimentoMagico.key)
              .length,
          2,
        );

        final item = evolucao.state.todosItens.firstWhere(
          (i) => i.poder.key == conhecimentoMagico.key,
        );
        expect(item.permiteMultiplas, isTrue);
        expect(item.quantidadeAdquirida, 2);
        expect(item.podeAprender, isTrue);

        await evolucao.removerPoder(conhecimentoMagico.key);
        expect(
          evolucao.state.classeAtual.poderesEscolhidos
              .where((x) => x.key == conhecimentoMagico.key)
              .length,
          1,
        );

        await evolucao.close();
      },
    );

    test(
      'Outros em PV e PM salva e exibe motivo corretamente',
      () async {
        final cubit = FichaCubit(
          personagemInicial: Personagem.inicial(),
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );
        await cubit.definirOutrosBonusPV(6, motivo: 'Vitalidade');
        await cubit.definirOutrosBonusPM(4, motivo: 'Bênção do Mana');

        expect(cubit.personagem.outrosBonusPV, 6);
        expect(cubit.personagem.motivoOutrosBonusPV, 'Vitalidade');
        expect(cubit.personagem.outrosBonusPM, 4);
        expect(cubit.personagem.motivoOutrosBonusPM, 'Bênção do Mana');

        await cubit.definirOutrosBonusPV(0);
        expect(cubit.personagem.motivoOutrosBonusPV, isNull);

        await cubit.close();
      },
    );

    testWidgets(
      'Modo Tabletop bloqueia Subir de Nível e Multiclasse; Level Up bloqueia Catálogo quando Grimório está em dia',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 820));
        final arcanista = BancoDeClasses.getById('arcanista')!;
        final feiticeiro = arcanista.caminhosNivel1.firstWhere(
          (c) => c.nome == 'Feiticeiro',
        );
        final magias3 = BancoDeMagias.todas
            .where((m) => m.circulo == 1 && m.tipo.toLowerCase() == 'arcana')
            .take(3)
            .map((m) => m.id)
            .toList();

        final p = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(
              classeDefinicao: arcanista,
              nivel: 1,
              caminhoEscolhido: feiticeiro,
            ),
          ],
          magiasConhecidas: magias3,
          experienciaAtual: 0,
        ).alternarModoTabletop(true);
        final cubit = FichaCubit(
          personagemInicial: p,
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubit,
              child: const Scaffold(body: AbaGeralView()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const Key('btn_subir_nivel_inicio')),
          250,
          scrollable: find.byType(Scrollable).first,
        );

        final btnSubir = tester.widget<FilledButton>(
          find.byKey(const Key('btn_subir_nivel_inicio')),
        );
        expect(btnSubir.onPressed, isNull);
        expect(find.byKey(const Key('btn_multiclasse_evolucao')), findsNothing);

        // DialogLevelUpWizard bloqueia o botão de magia quando magiasPendentes == 0
        final resumo = ResumoLevelUp.calcular(
          anterior: p,
          atualizado: p,
          indiceClasse: 0,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DialogLevelUpWizard(resumoInicial: resumo, cubit: cubit),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final btnMagia = tester.widget<FilledButton>(
          find.byKey(const Key('btn_acao_magia_level_up')),
        );
        expect(btnMagia.onPressed, isNull);
        expect(find.text('Em dia'), findsOneWidget);

        await cubit.close();
      },
    );

    testWidgets(
      'Multiclasse: Arcanista não vê Arcanista; Guerreiro escolhendo Arcanista precisa escolher Caminho antes',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 820));
        final guerreiro = BancoDeClasses.getById('guerreiro')!;
        final pGuerreiro = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(classeDefinicao: guerreiro, nivel: 1),
          ],
        );
        final cubit = FichaCubit(
          personagemInicial: pGuerreiro,
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () =>
                        mostrarModalProgressaoEMulticlasse(ctx, cubit),
                    child: const Text('Abrir'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();

        // Guerreiro não vê Guerreiro na lista de multiclasse
        expect(
          find.byKey(const Key('card_multiclasse_guerreiro')),
          findsNothing,
        );
        // Guerreiro vê Arcanista com detalhes e ao expandir exige escolha de Caminho
        await tester.enterText(
          find.byKey(const Key('input_busca_multiclasse')),
          'Arcanista',
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('card_multiclasse_arcanista')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('card_multiclasse_arcanista')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('btn_escolher_multiclasse_arcanista')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('btn_escolher_multiclasse_arcanista')),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('opcao_caminho_bruxo')), findsOneWidget);
        expect(find.byKey(const Key('opcao_caminho_mago')), findsOneWidget);
        expect(
          find.byKey(const Key('opcao_caminho_feiticeiro')),
          findsOneWidget,
        );

        await cubit.close();
      },
    );

    testWidgets(
      'Multiclasse Bardo/Druida exige 3 escolas de magia e catálogo restringe às escolas escolhidas',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 820));
        final guerreiro = BancoDeClasses.getById('guerreiro')!;
        final bardo = BancoDeClasses.getById('bardo')!;

        final cubit = FichaCubit(
          personagemInicial: Personagem.inicial().copyWith(
            classe_do_personagem: [
              ClasseDoPersonagem(classeDefinicao: guerreiro, nivel: 1),
            ],
          ),
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );

        // Adiciona Bardo multiclasse com 3 escolas específicas
        await cubit.adicionarMulticlasseComResumo(
          bardo,
          escolhasHooksExtras: {
            'escolas_magia_bardo': ['evocacao', 'abjuracao', 'ilusao'],
          },
        );
        expect(
          cubit.personagem.escolasMagiaDaClasse('bardo'),
          containsAll(['evocacao', 'abjuracao', 'ilusao']),
        );

        final magiaEvocArcana = BancoDeMagias.todas.firstWhere(
          (m) =>
              m.circulo == 1 &&
              m.tipo.toLowerCase() == 'arcana' &&
              m.escola.toLowerCase().contains('evoc'),
        );
        final magiaNecroArcana = BancoDeMagias.todas.firstWhere(
          (m) =>
              m.circulo == 1 &&
              m.tipo.toLowerCase() == 'arcana' &&
              m.escola.toLowerCase().contains('necro'),
        );

        expect(
          AprendizadoMagiaService.podeAprenderMagiaNoPersonagem(
            cubit.personagem,
            magiaEvocArcana,
          ),
          isTrue,
        );
        expect(
          AprendizadoMagiaService.podeAprenderMagiaNoPersonagem(
            cubit.personagem,
            magiaNecroArcana,
          ),
          isFalse,
        );

        // Na UI de multiclasse, escolher Druida abre diálogo exigindo 3 escolas + devoção
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () =>
                        mostrarModalProgressaoEMulticlasse(ctx, cubit),
                    child: const Text('Abrir'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const Key('input_busca_multiclasse')),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.enterText(
          find.byKey(const Key('input_busca_multiclasse')),
          'Druida',
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('card_multiclasse_druida')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('card_multiclasse_druida')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('btn_escolher_multiclasse_druida')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('btn_escolher_multiclasse_druida')),
        );
        await tester.pumpAndSettle();

        // Botão Continuar desabilitado antes de escolher 3 escolas + divindade
        var btnCont = tester.widget<FilledButton>(
          find.byKey(const Key('btn_confirmar_escolas_multiclasse')),
        );
        expect(btnCont.onPressed, isNull);

        await tester.tap(
          find.byKey(const Key('btn_escolas_sugeridas_multiclasse')),
        );
        await tester.pumpAndSettle();
        // Ainda falta escolher a divindade de Druida (Allihanna/Megalokk/Oceano)
        btnCont = tester.widget<FilledButton>(
          find.byKey(const Key('btn_confirmar_escolas_multiclasse')),
        );
        expect(btnCont.onPressed, isNull);

        await tester.ensureVisible(
          find.byKey(const Key('chip_divindade_druida_allihanna')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('chip_divindade_druida_allihanna')),
        );
        await tester.pumpAndSettle();

        btnCont = tester.widget<FilledButton>(
          find.byKey(const Key('btn_confirmar_escolas_multiclasse')),
        );
        expect(btnCont.onPressed, isNotNull);

        await cubit.close();
      },
    );

    testWidgets(
      'Etapa 1 - Bárbaro: card Fúria gasta 2 PM ao ativar e alterna estado na ficha',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 820));
        final barbaro = BancoDeClasses.getById('barbaro')!;
        final p = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(classeDefinicao: barbaro, nivel: 6),
          ],
          pmAtual: 10,
        );
        final cubit = FichaCubit(
          personagemInicial: p,
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubit,
              child: const Scaffold(body: AbaGeralView()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const Key('toggle_barbaro_furia')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.byKey(const Key('toggle_barbaro_furia')));
        await tester.pumpAndSettle();

        expect(cubit.personagem.togglesCombateAtivos, contains('furia'));
        expect(cubit.personagem.pmAtual, 8);

        await cubit.close();
      },
    );

    testWidgets(
      'Etapa 1 - Guerreiro: Ataque Especial divisível gasta PM e Golpe Pessoal persiste na ficha',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 820));
        final guerreiro = BancoDeClasses.getById('guerreiro')!;
        final p = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(classeDefinicao: guerreiro, nivel: 9),
          ],
          pmAtual: 15,
        );
        final cubit = FichaCubit(
          personagemInicial: p,
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );

        await cubit.adicionarGolpePessoal(
          const GolpePessoal(
            id: 'gp_teste_1',
            nome: 'Corte Relâmpago',
            efeitosKeys: ['preciso'],
            custoPmTotal: 2,
          ),
        );
        expect(cubit.personagem.golpesPessoais.length, 1);
        expect(cubit.personagem.golpesPessoais.first.nome, 'Corte Relâmpago');

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubit,
              child: const Scaffold(body: AbaGeralView()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const Key('btn_usar_ataque_especial')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.byKey(const Key('card_guerreiro_ataque_especial')),
          findsOneWidget,
        );
        expect(find.text('Corte Relâmpago'), findsOneWidget);

        await tester.tap(find.byKey(const Key('chip_atk_esp_modo_dividido')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn_usar_ataque_especial')));
        await tester.pumpAndSettle();

        // Nível 9 permite gastar 1..3 PM; padrão inicia em 1 PM
        expect(cubit.personagem.pmAtual, 14);

        await cubit.removerGolpePessoal('gp_teste_1');
        expect(cubit.personagem.golpesPessoais, isEmpty);

        await cubit.close();
      },
    );

    testWidgets(
      'Etapa 1 - Lutador: Casca Grossa soma CON+nível na Defesa, Briga escala dano e Golpe Relâmpago gasta 1 PM',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 820));
        final lutador = BancoDeClasses.getById('lutador')!;
        final pBase = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(classeDefinicao: lutador, nivel: 7),
          ],
          atributos: const {
            'FOR': Atributo(nome: 'FOR', valor: 3),
            'DES': Atributo(nome: 'DES', valor: 2),
            'CON': Atributo(nome: 'CON', valor: 3),
            'INT': Atributo(nome: 'INT', valor: 0),
            'SAB': Atributo(nome: 'SAB', valor: 1),
            'CAR': Atributo(nome: 'CAR', valor: 0),
          },
          pmAtual: 10,
        );

        // Casca Grossa Nv. 7 com CON +3 sem armadura pesada: +3 (CON) + 1 (Nv.7) = +4 Defesa
        final hooks = EffectEngine.avaliar(pBase);
        expect(hooks.somaStat('defesa'), greaterThanOrEqualTo(4));
        expect(
          CalculoFichaService.detalharDefesaERd(pBase).defesaFinal,
          10 + 2 + 4,
        );

        final cubit = FichaCubit(
          personagemInicial: pBase,
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubit,
              child: const Scaffold(body: AbaGeralView()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const Key('btn_lutador_golpe_relampago')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.byKey(const Key('card_lutador_briga')), findsOneWidget);
        expect(find.textContaining('1d8'), findsWidgets);

        await tester.tap(find.byKey(const Key('btn_lutador_golpe_relampago')));
        await tester.pumpAndSettle();
        expect(cubit.personagem.pmAtual, 9);

        await cubit.close();
      },
    );

    testWidgets(
      'Etapa 1 - Caçador, Cavaleiro e Ladino: Marca da Presa, Baluarte (+Defesa/Resistências), Bastião (RD 5) e Ataque Furtivo',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 820));
        final cacador = BancoDeClasses.getById('cacador')!;
        final cavaleiro = BancoDeClasses.getById('cavaleiro')!;
        final ladino = BancoDeClasses.getById('ladino')!;

        // 1) Cavaleiro: Baluarte soma na Defesa e Resistências; Bastião dá RD 5 de armadura pesada
        final armaduraPesada = BancoDeArmaduras.armadurasPesadas().first;
        final pCav = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(classeDefinicao: cavaleiro, nivel: 5),
          ],
          armaduraEquipada: armaduraPesada,
          escolhasHooks: {'cavaleiro_caminho': 'bastiao'},
          pmAtual: 10,
        );
        final defAntes = CalculoFichaService.detalharDefesaERd(pCav).defesaFinal;
        expect(
          EffectEngine.avaliar(pCav).somaStat('rd'),
          greaterThanOrEqualTo(5),
        );

        final cubitCav = FichaCubit(
          personagemInicial: pCav,
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubitCav,
              child: const Scaffold(body: AbaGeralView()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const Key('toggle_cavaleiro_baluarte')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.byKey(const Key('toggle_cavaleiro_baluarte')));
        await tester.pumpAndSettle();
        expect(cubitCav.personagem.pmAtual, 9);
        // Baluarte Nv. 5 concede +4 em Defesa e Resistências
        expect(
          CalculoFichaService.detalharDefesaERd(cubitCav.personagem).defesaFinal,
          defAntes + 4,
        );
        expect(
          EffectEngine.avaliar(cubitCav.personagem).somaPericia('FORTITUDE'),
          greaterThanOrEqualTo(4),
        );
        await cubitCav.close();

        // 2) Caçador + Ladino: Marca da Presa (-1 PM) e Ataque Furtivo (0 PM, +3d6 no Nv.5)
        final pCacLad = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(classeDefinicao: cacador, nivel: 5),
            ClasseDoPersonagem(classeDefinicao: ladino, nivel: 5),
          ],
          pmAtual: 12,
        );
        final cubitCL = FichaCubit(
          personagemInicial: pCacLad,
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubitCL,
              child: const Scaffold(
                key: Key('scaffold_cacador_ladino'),
                body: AbaGeralView(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const Key('toggle_cacador_marca_presa')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('toggle_cacador_marca_presa')));
        await tester.pumpAndSettle();
        expect(
          cubitCL.personagem.togglesCombateAtivos,
          contains('marca_da_presa'),
        );
        expect(cubitCL.personagem.pmAtual, 11);

        await tester.scrollUntilVisible(
          find.byKey(const Key('toggle_ladino_furtivo')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(
          find.byKey(const Key('toggle_ladino_furtivo')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('card_ladino_destaque')), findsOneWidget);
        expect(find.textContaining('+3d6'), findsWidgets);
        await tester.tap(find.byKey(const Key('toggle_ladino_furtivo')));
        await tester.pumpAndSettle();
        expect(
          cubitCL.personagem.togglesCombateAtivos,
          contains('ataque_furtivo'),
        );
        expect(cubitCL.personagem.pmAtual, 11);

        await cubitCL.close();
      },
    );

    testWidgets(
      'Etapa 2 - Bucaneiro (Insolência, Audácia, Panache, Evasão) e Inventor (Engenhosidade) nos modais de rolagem',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 820));
        final bucaneiro = BancoDeClasses.getById('bucaneiro')!;
        final inventor = BancoDeClasses.getById('inventor')!;
        final arma = BancoDeArmas.todas.first;

        final p = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(classeDefinicao: bucaneiro, nivel: 5),
            ClasseDoPersonagem(classeDefinicao: inventor, nivel: 1),
          ],
          atributos: const {
            'FOR': Atributo(nome: 'FOR', valor: 1),
            'DES': Atributo(nome: 'DES', valor: 2),
            'CON': Atributo(nome: 'CON', valor: 1),
            'INT': Atributo(nome: 'INT', valor: 4),
            'SAB': Atributo(nome: 'SAB', valor: 0),
            'CAR': Atributo(nome: 'CAR', valor: 3),
          },
          pmAtual: 10,
        );

        // Insolência soma +3 (CAR) na Defesa sem armadura pesada
        expect(EffectEngine.avaliar(p).somaStat('defesa'), greaterThanOrEqualTo(3));
        expect(CalculoFichaService.detalharDefesaERd(p).defesaFinal, 10 + 2 + 3);

        final cubit = FichaCubit(
          personagemInicial: p,
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubit,
              child: Builder(
                builder: (ctx) => Scaffold(
                  body: Column(
                    children: [
                      ElevatedButton(
                        onPressed: () => mostrarDialogoRolagemPericia(
                          ctx,
                          personagem: cubit.personagem,
                          periciaKey: 'REFLEXOS',
                        ),
                        child: const Text('Rolar Reflexos'),
                      ),
                      ElevatedButton(
                        onPressed: () => mostrarDialogoAtaqueArma(
                          ctx,
                          personagem: cubit.personagem,
                          arma: arma,
                        ),
                        child: const Text('Atacar'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        // 1) Modal de Reflexos: exibe Evasão, Audácia (+3, -2 PM) e Engenhosidade (+4, -2 PM)
        await tester.tap(find.text('Rolar Reflexos'));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('badge_lembrete_evasao')), findsOneWidget);
        final totalAntes = int.parse(
          tester.widget<Text>(find.byKey(const Key('rolagem_resultado_final'))).data!,
        );

        await tester.tap(find.byKey(const Key('btn_gatilho_audacia')));
        await tester.pumpAndSettle();
        expect(cubit.personagem.pmAtual, 8);
        final totalPosAudacia = int.parse(
          tester.widget<Text>(find.byKey(const Key('rolagem_resultado_final'))).data!,
        );
        expect(totalPosAudacia, totalAntes + 3);

        await tester.tap(find.byKey(const Key('btn_gatilho_engenhosidade')));
        await tester.pumpAndSettle();
        expect(cubit.personagem.pmAtual, 6);
        final totalPosEng = int.parse(
          tester.widget<Text>(find.byKey(const Key('rolagem_resultado_final'))).data!,
        );
        expect(totalPosEng, totalPosAudacia + 4);

        await tester.ensureVisible(find.text('Concluir'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Concluir'));
        await tester.pumpAndSettle();

        // 2) Modal de Ataque: Panache recupera +1 PM
        await tester.tap(find.text('Atacar'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const Key('btn_gatilho_panache')),
          150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.byKey(const Key('btn_gatilho_panache')));
        await tester.pumpAndSettle();
        expect(cubit.personagem.pmAtual, 7);

        await cubit.close();
      },
    );

    testWidgets(
      'Etapa 2 - Nobre (Autoconfiança, Orgulho, Gritar Ordens, Palavras Afiadas), Bardo (Inspiração) e Sorte de Nimb',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 820));
        final nobre = BancoDeClasses.getById('nobre')!;
        final bardo = BancoDeClasses.getById('bardo')!;
        final armaduraPesada = BancoDeArmaduras.armadurasPesadas().first;
        const sorteDeNimb = Poder(
          key: 'sorte_de_nimb',
          nome: 'Sorte de Nimb',
          descricao: 'Você pode gastar 2 PM para rolar novamente um teste recém realizado.',
        );

        final p = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(classeDefinicao: nobre, nivel: 3),
            ClasseDoPersonagem(classeDefinicao: bardo, nivel: 5),
          ],
          atributos: const {
            'FOR': Atributo(nome: 'FOR', valor: 0),
            'DES': Atributo(nome: 'DES', valor: 1),
            'CON': Atributo(nome: 'CON', valor: 1),
            'INT': Atributo(nome: 'INT', valor: 1),
            'SAB': Atributo(nome: 'SAB', valor: 0),
            'CAR': Atributo(nome: 'CAR', valor: 4),
          },
          armaduraEquipada: armaduraPesada,
          poderesGerais: const [sorteDeNimb],
          pmAtual: 15,
        );

        // Autoconfiança: mesmo com armadura pesada, soma CAR (+4) na Defesa!
        expect(
          EffectEngine.avaliar(p).somaStat('defesa'),
          greaterThanOrEqualTo(4),
        );

        final cubit = FichaCubit(
          personagemInicial: p,
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );

        // 1) Aba Inicial: Inspiração (+2 em perícias no Nv.5), Palavras Afiadas e Gritar Ordens
        final dipAntes = CalculoFichaService.detalharPericia(cubit.personagem, 'DIPLOMACIA').total;
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubit,
              child: const Scaffold(body: AbaGeralView()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const Key('toggle_bardo_inspiracao')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.byKey(const Key('toggle_bardo_inspiracao')));
        await tester.pumpAndSettle();
        expect(cubit.personagem.pmAtual, 13);
        expect(
          CalculoFichaService.detalharPericia(cubit.personagem, 'DIPLOMACIA').total,
          dipAntes + 2,
        );

        await tester.ensureVisible(
          find.byKey(const Key('btn_nobre_palavras_afiadas')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn_nobre_palavras_afiadas')));
        await tester.pumpAndSettle();
        expect(cubit.personagem.pmAtual, 12);
        expect(find.byKey(const Key('texto_nobre_ultima_acao')), findsOneWidget);

        await tester.tap(find.byKey(const Key('btn_nobre_gritar_ordens')));
        await tester.pumpAndSettle();
        expect(cubit.personagem.pmAtual, 11);

        // 2) Modal de Perícia: Orgulho (+4 com 2 PM) + Sorte de Nimb (rerrolar -2 PM) + badge Inspiração ativa
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubit,
              child: Builder(
                builder: (ctx) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () => mostrarDialogoRolagemPericia(
                      ctx,
                      personagem: cubit.personagem,
                      periciaKey: 'DIPLOMACIA',
                    ),
                    child: const Text('Rolar Diplomacia'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Rolar Diplomacia'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('badge_gatilho_inspiracao_ativa')),
          findsOneWidget,
        );
        final totalAntesOrg = int.parse(
          tester.widget<Text>(find.byKey(const Key('rolagem_resultado_final'))).data!,
        );
        await tester.tap(find.byKey(const Key('btn_orgulho_pm_mais')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn_gatilho_orgulho')));
        await tester.pumpAndSettle();
        expect(cubit.personagem.pmAtual, 9);
        final totalPosOrg = int.parse(
          tester.widget<Text>(find.byKey(const Key('rolagem_resultado_final'))).data!,
        );
        expect(totalPosOrg, totalAntesOrg + 4);

        await tester.tap(find.byKey(const Key('btn_gatilho_sorte_de_nimb')));
        await tester.pumpAndSettle();
        expect(cubit.personagem.pmAtual, 7);

        await cubit.close();
      },
    );

    test(
      'Etapa 3 - Criação: Paladino "Seguir o Bem" e Clérigo "Cultuar o Panteão" validam regras oficiais sem Poder Concedido',
      () async {
        final paladino = BancoDeClasses.getById('paladino')!;
        final clerigo = BancoDeClasses.getById('clerigo')!;
        final guerreiro = BancoDeClasses.getById('guerreiro')!;

        expect(BancoDeDivindades.getById('o_bem')?.id, 'o_bem');
        expect(BancoDeDivindades.getById('panteao')?.id, 'panteao');

        final pPal = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(classeDefinicao: paladino, nivel: 1),
          ],
        );
        final pCle = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(classeDefinicao: clerigo, nivel: 1),
          ],
        );
        final pGue = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(classeDefinicao: guerreiro, nivel: 1),
          ],
        );

        expect(
          ValidadorDivindade.validarElegibilidade(
            personagem: pPal,
            divindade: Divindade.seguirOBem,
          ).ehElegivel,
          isTrue,
        );
        expect(
          ValidadorDivindade.validarElegibilidade(
            personagem: pGue,
            divindade: Divindade.seguirOBem,
          ).ehElegivel,
          isFalse,
        );
        expect(
          ValidadorDivindade.validarElegibilidade(
            personagem: pCle,
            divindade: Divindade.panteao,
          ).ehElegivel,
          isTrue,
        );
        expect(
          ValidadorDivindade.validarElegibilidade(
            personagem: pPal,
            divindade: Divindade.panteao,
          ).ehElegivel,
          isFalse,
        );

        // Wizard cubit: Paladino Seguir o Bem conclui com 0 poderes concedidos
        final wizPal = PersonagemCubit();
        wizPal.selecionarClasse(paladino);
        wizPal.selecionarDivindade(Divindade.seguirOBem);
        expect(wizPal.state.cotaPoderesConcedidos, 0);
        expect(wizPal.state.etapaDivindadeConcluida, isTrue);
        await wizPal.close();

        // Wizard cubit: Clérigo Panteão exige escolha de energia (Positiva/Negativa) e 0 poderes concedidos
        final wizCle = PersonagemCubit();
        wizCle.selecionarClasse(clerigo);
        wizCle.selecionarDivindade(Divindade.panteao);
        expect(wizCle.state.cotaPoderesConcedidos, 0);
        expect(wizCle.state.etapaDivindadeConcluida, isFalse);
        wizCle.selecionarCanalizacao(TipoEnergia.positiva);
        expect(wizCle.state.etapaDivindadeConcluida, isTrue);
        await wizCle.close();
      },
    );

    testWidgets(
      'Etapa 3 - Ficha: Paladino (Aura Sagrada, Golpe Divino, Cura pelas Mãos, Julgamentos), Clérigo (Panteão/Missas) e Druida',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 820));
        final paladino = BancoDeClasses.getById('paladino')!;
        final clerigo = BancoDeClasses.getById('clerigo')!;
        final druida = BancoDeClasses.getById('druida')!;

        const julgamentoIluminacao = Poder(
          key: 'julgamento_divino_iluminacao',
          nome: 'Julgamento Divino: Iluminação',
          descricao: 'Ação de movimento. Marca um inimigo e recupera PM.',
        );
        const missaBencao = Poder(
          key: 'missa_bencao_mana',
          nome: 'Missa: Bênção do Mana',
          descricao: 'Concede PM temporários por 1 dia.',
        );

        final pPal = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(
              classeDefinicao: paladino,
              nivel: 5,
              poderesEscolhidos: const [julgamentoIluminacao],
            ),
          ],
          atributos: const {
            'FOR': Atributo(nome: 'FOR', valor: 2),
            'DES': Atributo(nome: 'DES', valor: 0),
            'CON': Atributo(nome: 'CON', valor: 2),
            'INT': Atributo(nome: 'INT', valor: 0),
            'SAB': Atributo(nome: 'SAB', valor: 1),
            'CAR': Atributo(nome: 'CAR', valor: 3),
          },
          divindade: Divindade.seguirOBem,
          pvAtual: 10,
          pmAtual: 15,
        );

        final cubitPal = FichaCubit(
          personagemInicial: pPal,
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubitPal,
              child: const Scaffold(body: AbaGeralView()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const Key('toggle_paladino_aura_sagrada')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.byKey(const Key('toggle_paladino_aura_sagrada')));
        await tester.pumpAndSettle();
        expect(cubitPal.personagem.pmAtual, 14);
        expect(
          EffectEngine.avaliar(cubitPal.personagem).somaPericia('VONTADE'),
          greaterThanOrEqualTo(3),
        );

        await tester.tap(find.byKey(const Key('btn_paladino_golpe_divino')));
        await tester.pumpAndSettle();
        expect(cubitPal.personagem.pmAtual, 12);

        await tester.tap(find.byKey(const Key('btn_paladino_cura_maos')));
        await tester.pumpAndSettle();
        expect(cubitPal.personagem.pmAtual, 11);
        await tester.tap(find.byKey(const Key('btn_paladino_aplicar_cura_pv')));
        await tester.pumpAndSettle();
        expect(cubitPal.personagem.pvAtual, greaterThan(10));

        await tester.ensureVisible(
          find.byKey(const Key('chip_julgamento_julgamento_divino_iluminacao')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('chip_julgamento_julgamento_divino_iluminacao')),
        );
        await tester.pumpAndSettle();
        expect(
          cubitPal.personagem.togglesCombateAtivos,
          contains('julgamento_julgamento_divino_iluminacao'),
        );
        await cubitPal.close();

        // Clérigo do Panteão + Druida
        final pCleDru = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(
              classeDefinicao: clerigo,
              nivel: 4,
              poderesEscolhidos: const [missaBencao],
            ),
            ClasseDoPersonagem(classeDefinicao: druida, nivel: 4),
          ],
          divindade: Divindade.panteao,
          canalizacaoEnergia: TipoEnergia.positiva,
          tipoCompanheiroAnimal: 'Guardião',
          pmAtual: 12,
        );
        final cubitCD = FichaCubit(
          personagemInicial: pCleDru,
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubitCD,
              child: const Scaffold(
                key: Key('scaffold_clerigo_druida'),
                body: AbaGeralView(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const Key('btn_missa_missa_bencao_mana')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.textContaining('Clérigo do Panteão'), findsOneWidget);
        await tester.tap(find.byKey(const Key('btn_missa_missa_bencao_mana')));
        await tester.pumpAndSettle();
        expect(cubitCD.personagem.pmAtual, 11);
        expect(find.byKey(const Key('texto_clerigo_missa')), findsOneWidget);

        await tester.scrollUntilVisible(
          find.byKey(const Key('card_druida_destaque')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.textContaining('Companheiro Animal: Guardião'), findsOneWidget);
        expect(find.textContaining('2 magia(s) de níveis pares'), findsOneWidget);

        await cubitCD.close();
      },
    );

    testWidgets(
      'Etapa 4 - Inventor (Oficina de Engenhocas, Fábrica 1/3, Comerciante -10%) e Nobre (Espólio na Loja e Riqueza)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 820));
        final inventor = BancoDeClasses.getById('inventor')!;
        final nobre = BancoDeClasses.getById('nobre')!;

        const engenhocaTeste = Engenhoca(
          id: 'eng_teste_1',
          nomeCustomizado: 'Disparador de Curar',
          magiaSimuladaKey: 'curar_ferimentos',
          circulo: 1,
          custoPmBase: 1,
          modoUso: 'empunhada',
          cdAtivacaoBase: 16,
        );

        final pInvNob = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(classeDefinicao: inventor, nivel: 5),
            ClasseDoPersonagem(classeDefinicao: nobre, nivel: 5),
          ],
          atributos: const {
            'FOR': Atributo(nome: 'FOR', valor: 0),
            'DES': Atributo(nome: 'DES', valor: 1),
            'CON': Atributo(nome: 'CON', valor: 1),
            'INT': Atributo(nome: 'INT', valor: 4),
            'SAB': Atributo(nome: 'SAB', valor: 0),
            'CAR': Atributo(nome: 'CAR', valor: 3),
          },
          engenhocas: const [engenhocaTeste],
          tibares: 300,
          tibaresOuro: 0,
        );

        final cubit = FichaCubit(
          personagemInicial: pInvNob,
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubit,
              child: const Scaffold(body: AbaGeralView()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1) Oficina de Engenhocas: ativar sobe CD (+5) e Novo Dia zera
        await tester.scrollUntilVisible(
          find.byKey(const Key('btn_ativar_engenhoca_eng_teste_1')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.byKey(const Key('card_inventor_destaque')), findsOneWidget);
        expect(find.textContaining('até 2 melhoria(s)'), findsOneWidget);

        await tester.tap(
          find.byKey(const Key('btn_ativar_engenhoca_eng_teste_1')),
        );
        await tester.pumpAndSettle();
        expect(cubit.personagem.engenhocas.first.usosHoje, 1);
        expect(cubit.personagem.engenhocas.first.cdAtivacaoAtual, 21);
        expect(
          find.byKey(const Key('texto_inventor_teste_engenhoca')),
          findsOneWidget,
        );

        await tester.ensureVisible(
          find.byKey(const Key('btn_resetar_engenhocas')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn_resetar_engenhocas')));
        await tester.pumpAndSettle();
        expect(cubit.personagem.engenhocas.first.usosHoje, 0);

        // 2) Riqueza do Nobre: credita TO na bolsa
        await tester.scrollUntilVisible(
          find.byKey(const Key('btn_nobre_riqueza')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.byKey(const Key('btn_nobre_riqueza')));
        await tester.pumpAndSettle();
        expect(cubit.personagem.tibaresOuro, greaterThan(0));

        // 3) Loja acoplada: Fábrica (1/3), Comerciante (-10%) e Espólio do Nobre
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubit,
              child: Builder(
                builder: (ctx) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () => abrirModalLojaInventario(
                      context: ctx,
                      cubit: cubit,
                      modo: ModoCatalogoInventario.lojaCompleta,
                    ),
                    child: const Text('Abrir Loja'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Abrir Loja'));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('chip_loja_modo_fabrica')), findsOneWidget);
        expect(
          find.byKey(const Key('chip_loja_modo_comerciante')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('chip_loja_nobre_espolio')), findsOneWidget);

        // Ativa Espólio e confere que o primeiro item aparece como Grátis
        await tester.tap(find.byKey(const Key('chip_loja_nobre_espolio')));
        await tester.pumpAndSettle();
        expect(find.text('Espólio (Grátis)'), findsWidgets);

        await cubit.close();
      },
    );

    testWidgets(
      'Feedback celular: Druida Forma Selvagem + Companheiro Animal (cards próprios), Bárbaro Totem Espiritual (+SAB PM) e Aumento de Atributo Base',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 820));
        final druida = BancoDeClasses.getById('druida')!;
        final barbaro = BancoDeClasses.getById('barbaro')!;

        const poderForma = Poder(
          key: 'forma_selvagem',
          nome: 'Forma Selvagem',
          descricao: 'Assume forma animal.',
        );
        const poderCompanheiro = Poder(
          key: 'companheiro_animal',
          nome: 'Companheiro Animal',
          descricao: 'Recebe um aliado animal.',
        );
        const poderTotem = Poder(
          key: 'totem_espiritual',
          nome: 'Totem Espiritual',
          descricao: 'Soma SAB nos PM e aprende magia de animal totêmico.',
        );

        // 1) Druida com chaves minúsculas do SQLite: ambos os cards aparecem e funcionam
        final pDru = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(
              classeDefinicao: druida,
              nivel: 3,
              poderesEscolhidos: const [poderForma, poderCompanheiro],
            ),
          ],
          pmAtual: 12,
        );
        expect(pDru.temPoderFormaSelvagem, isTrue);
        expect(pDru.temPoderCompanheiroAnimal, isTrue);

        final cubitDru = FichaCubit(
          personagemInicial: pDru,
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubitDru,
              child: const Scaffold(body: AbaGeralView()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const Key('card_druida_forma_selvagem')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.byKey(const Key('card_druida_forma_selvagem')),
          findsOneWidget,
        );
        // Assume Forma Feroz (3 PM no Nv.3, sem descontar em dobro)
        await tester.ensureVisible(
          find.byKey(const Key('btn_assumir_forma_feroz')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn_assumir_forma_feroz')));
        await tester.pumpAndSettle();
        expect(cubitDru.personagem.estaEmFormaSelvagem, isTrue);
        expect(cubitDru.personagem.pmAtual, 9);

        await tester.ensureVisible(
          find.byKey(const Key('btn_druida_reverter_forma')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn_druida_reverter_forma')));
        await tester.pumpAndSettle();
        expect(cubitDru.personagem.estaEmFormaSelvagem, isFalse);

        // Card Companheiro Animal
        await tester.scrollUntilVisible(
          find.byKey(const Key('chip_companheiro_guardiao')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.byKey(const Key('chip_companheiro_guardiao')));
        await tester.pumpAndSettle();
        expect(cubitDru.personagem.tipoCompanheiroAnimal, 'GUARDIAO');
        await cubitDru.close();

        // 2) Bárbaro com Totem Espiritual (+SAB no PM máximo) + Aumento de Atributo Base
        final pBarbSemTotem = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(classeDefinicao: barbaro, nivel: 4),
          ],
          atributos: const {
            'FOR': Atributo(nome: 'FOR', valor: 3),
            'DES': Atributo(nome: 'DES', valor: 1),
            'CON': Atributo(nome: 'CON', valor: 2),
            'INT': Atributo(nome: 'INT', valor: 0),
            'SAB': Atributo(nome: 'SAB', valor: 2),
            'CAR': Atributo(nome: 'CAR', valor: 0),
          },
        );
        final pBarbComTotem = pBarbSemTotem.copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(
              classeDefinicao: barbaro,
              nivel: 4,
              poderesEscolhidos: const [poderTotem],
            ),
          ],
          pmAtual: 10,
        );
        expect(pBarbComTotem.pmTotal, pBarbSemTotem.pmTotal + 2);

        final cubitBarb = FichaCubit(
          personagemInicial: pBarbComTotem,
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<FichaCubit>.value(
              value: cubitBarb,
              child: const Scaffold(
                key: Key('scaffold_barbaro_totem'),
                body: AbaGeralView(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Aumento de Atributo Base via sheet
        await tester.tap(find.byKey(const Key('btn_editar_atributos_base')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn_attr_base_mais_FOR')));
        await tester.pumpAndSettle();
        expect(cubitBarb.personagem.atributos['FOR']?.valor, 4);
        Navigator.of(
          tester.element(find.byKey(const Key('btn_attr_base_mais_FOR'))),
        ).pop();
        await tester.pumpAndSettle();

        // Card Totem Espiritual: escolhe Lobo e lança magia
        await tester.scrollUntilVisible(
          find.byKey(const Key('chip_totem_lobo')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.byKey(const Key('chip_totem_lobo')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('chip_totem_lobo')));
        await tester.pumpAndSettle();
        expect(
          cubitBarb.personagem.escolhasHooks['barbaro_animal_totemico'],
          'Lobo',
        );
        await tester.ensureVisible(
          find.byKey(const Key('btn_lancar_magia_totem')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn_lancar_magia_totem')));
        await tester.pumpAndSettle();
        expect(cubitBarb.personagem.pmAtual, 9);

        await cubitBarb.close();
      },
    );

    test(
      'Evolução filtra habilidades inatas de classe e Protótipo do Inventor ocupa espaço no inventário',
      () async {
        final guerreiro = BancoDeClasses.getById('guerreiro')!;
        final inventor = BancoDeClasses.getById('inventor')!;

        final pGue = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(classeDefinicao: guerreiro, nivel: 2),
          ],
        );
        final evolGue = EvolucaoCubit(
          personagem: pGue,
          repository: _MemRepo(),
        );
        final nomesGue = evolGue.state.todosItens
            .map((i) => i.poder.nome.toLowerCase())
            .toList();
        expect(nomesGue, isNot(contains('ataque especial')));
        expect(nomesGue, isNot(contains('durão')));
        expect(nomesGue, isNot(contains('ataque extra')));
        await evolGue.close();

        final pInv = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(classeDefinicao: inventor, nivel: 2),
          ],
        );
        final evolInv = EvolucaoCubit(
          personagem: pInv,
          repository: _MemRepo(),
        );
        final nomesInv = evolInv.state.todosItens
            .map((i) => i.poder.nome.toLowerCase())
            .toList();
        expect(nomesInv, isNot(contains('engenhosidade')));
        expect(nomesInv, isNot(contains('protótipo')));
        expect(nomesInv, isNot(contains('comerciante')));
        await evolInv.close();

        // Protótipo (10 alquímicos) ocupa 5 espaços reais no inventário
        final cubitInv = FichaCubit(
          personagemInicial: pInv,
          repository: _MemRepo(),
          debounceDuration: Duration.zero,
        );
        final cargaAntes = RegrasCargaService.avaliarCarga(
          cubitInv.personagem,
        ).cargaAtual;
        await cubitInv.resgatarPrototipoInventor(
          descricaoItem: 'Kit de 10 Itens Alquímicos (Protótipo)',
          espacos: 5,
        );
        expect(
          RegrasCargaService.avaliarCarga(cubitInv.personagem).cargaAtual,
          cargaAntes + 5,
        );
        await cubitInv.close();
      },
    );
  });
}
