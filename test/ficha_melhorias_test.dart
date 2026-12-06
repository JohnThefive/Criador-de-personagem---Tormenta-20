import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/habilidades_complexas/linhagem_arcanista.dart';
import 'package:t20_creator/domain/entities/personagem/classe_do_personagem.dart';
import 'package:t20_creator/domain/entities/personagem/personagem.dart';
import 'package:t20_creator/domain/repositories/i_personagem_repository.dart';
import 'package:t20_creator/domain/services/data_services/call_classes.dart';
import 'package:t20_creator/domain/services/data_services/call_divindades.dart';
import 'package:t20_creator/domain/services/data_services/call_itens.dart';
import 'package:t20_creator/domain/services/data_services/call_origens.dart';
import 'package:t20_creator/domain/services/data_services/call_poderes.dart';
import 'package:t20_creator/domain/services/data_services/call_racas.dart';
import 'package:t20_creator/domain/services/data_services/catalogo_service.dart';
import 'package:t20_creator/domain/entities/personagem/resumo_level_up.dart';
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
import 'package:t20_creator/presentation/screens/ficha/widgets/modal_catalogo_magias.dart';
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
          find.textContaining('Você tem certeza que quer subir de nível?'),
          findsOneWidget,
        );
        await tester.tap(find.text('Cancelar'));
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
          find.byKey(const Key('btn_multiclasse_evolucao')),
          250,
          scrollable: find.byType(Scrollable).first,
        );

        final btnSubir = tester.widget<FilledButton>(
          find.byKey(const Key('btn_subir_nivel_inicio')),
        );
        final btnMulti = tester.widget<FilledButton>(
          find.byKey(const Key('btn_multiclasse_evolucao')),
        );
        expect(btnSubir.onPressed, isNull);
        expect(btnMulti.onPressed, isNull);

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
  });
}
