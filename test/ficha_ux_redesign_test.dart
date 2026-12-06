import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/equipamento/arma.dart';
import 'package:t20_creator/domain/entities/personagem/atributos.dart';
import 'package:t20_creator/domain/entities/personagem/classe.dart';
import 'package:t20_creator/domain/entities/personagem/classe_do_personagem.dart';
import 'package:t20_creator/domain/entities/personagem/efeito_temporario.dart';
import 'package:t20_creator/domain/entities/personagem/pericias.dart';
import 'package:t20_creator/domain/entities/personagem/personagem.dart';
import 'package:t20_creator/domain/entities/personagem/raca.dart';
import 'package:t20_creator/domain/repositories/i_personagem_repository.dart';
import 'package:t20_creator/domain/services/data_services/call_pericias.dart';
import 'package:t20_creator/domain/services/ficha_services/regras_carga_service.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/ficha_cubit.dart';
import 'package:t20_creator/presentation/screens/ficha/ficha_screen.dart';
import 'package:t20_creator/presentation/screens/ficha/widgets/dialogo_rolagem_dado.dart';
import 'package:t20_creator/presentation/screens/ficha/widgets/ficha_tokens.dart';

class _FakeRepo implements IPersonagemRepository {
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
  group('Redesign UX da Ficha T20 — Bugs P0 e Tokens', () {
    test('P0-1: Condição Caído mantém Defesa base, exibe condicional (-5 CaC / +5 Dist) e reduz Deslocamento para 1,5m', () {
      final caido = CatalogoCondicoesT20.condicoesPadrao.firstWhere(
        (c) => c.id == 'cond_caido',
      );
      expect(caido.modDefesa, 0);

      final base = Personagem.inicial().copyWith(
        atributos: {
          ...Personagem.inicial().atributos,
          'DES': const Atributo(nome: 'Destreza', valor: 3),
        },
      );
      expect(base.defesaFinal, 13);
      expect(base.deslocamentoEfetivoMetros, 9.0);
      expect(base.detalheDefesaCondicional, isNull);

      final comCaido = base.copyWith(efeitosTemporarios: [caido]);
      expect(comCaido.estaCaido, isTrue);
      expect(comCaido.defesaFinal, 13);
      expect(comCaido.detalheDefesaCondicional, '8 CaC • 18 Dist');
      expect(comCaido.deslocamentoEfetivoMetros, 1.5);
      expect(comCaido.deslocamentoEfetivoFormatado, '1,5m');
    });

    test('P0-2: Formatação oficial das escolas de magia sempre com acento', () {
      expect(FichaTokens.formatarEscolaMagia('abjuracao'), 'Abjuração');
      expect(FichaTokens.formatarEscolaMagia('adivinhacao'), 'Adivinhação');
      expect(FichaTokens.formatarEscolaMagia('convocacao'), 'Convocação');
      expect(FichaTokens.formatarEscolaMagia('evocacao'), 'Evocação');
      expect(FichaTokens.formatarEscolaMagia('ilusao'), 'Ilusão');
      expect(FichaTokens.formatarEscolaMagia('transmutacao'), 'Transmutação');
    });

    test(
      'Regras T20 JdA: Carga com FOR negativa (-1/pt), Descanso = Nível, Deslocamento da Sílfide = 6m',
      () {
        expect(RegrasCargaService.calcularLimiteCarga(2), 14);
        expect(RegrasCargaService.calcularLimiteCarga(0), 10);
        expect(RegrasCargaService.calcularLimiteCarga(-1), 9);
        expect(RegrasCargaService.calcularLimiteCarga(-2), 8);

        final p = Personagem.inicial().copyWith(
          atributos: {
            ...Personagem.inicial().atributos,
            'CON': const Atributo(nome: 'CON', valor: 4),
          },
          raca: const Raca(
            id: 'silfide',
            nome: 'Sílfide',
            descricaoRaca: '',
            icone: 'player',
            modificadores: {'CAR': 2, 'DES': 1, 'FOR': -2},
            habilidadesRaca: {},
          ),
        );
        expect(p.curaDescansoNormalPV, 1);
        expect(p.curaDescansoNormalPM, 1);
        expect(p.deslocamentoRacialSugeridoMetros, 6.0);
        expect(p.deslocamentoEfetivoFormatado, '6m');
      },
    );

    testWidgets('Tokens semânticos de cor respondem ao tema claro e escuro', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Builder(
            builder: (ctx) {
              expect(FichaTokens.hpColor(ctx, 0.8), const Color(0xFF4ADE80));
              expect(FichaTokens.hpColor(ctx, 0.4), const Color(0xFFFBBF24));
              expect(FichaTokens.hpColor(ctx, 0.1), const Color(0xFFF87171));
              return const SizedBox.shrink();
            },
          ),
        ),
      );
    });

    test('Validação lógica de XP bloqueia negativos e valores absurdos', () async {
      final cubit = FichaCubit(
        personagemInicial: Personagem.inicial(),
        repository: _FakeRepo(),
      );
      await cubit.adicionarXP(-50);
      expect(cubit.personagem.experienciaAtual, 0);
      expect(cubit.state.mensagemErro, isNotNull);

      await cubit.adicionarXP(9999999);
      expect(cubit.personagem.experienciaAtual, 0);
      expect(cubit.state.mensagemErro, contains('máximo'));

      await cubit.adicionarXP(1000);
      expect(cubit.personagem.experienciaAtual, 1000);
      await cubit.close();
    });

    testWidgets(
      'Ataque em 2 etapas dá autonomia ao jogador (não auto-rola, permite ajustar e rolar Ataque → Dano)',
      (tester) async {
        BancoDePericias.carregarParaTestes(const [
          Pericia(
            key: 'LUTA',
            label: 'Luta',
            atributoChave: 'FOR',
            somenteTreinada: false,
            penalidadeArmadura: false,
            descricao: 'Combate corpo a corpo',
            acoesExecutadas: 'Atacar',
          ),
        ]);
        final espada = Arma(
          key: 'espada_longa',
          nome: 'Espada Longa',
          proficiencia: ProficienciaArma.values.first,
          proposito: PropositoArma.corpoACorpo,
          empunhadura: EmpunhaduraArma.umaMao,
          dano: '1d8',
          margemAmeaca: 19,
          multiplicadorCritico: 2,
          tipoDano: TipoDanoArma.corte,
          precoTibar: 15,
          espacos: 1,
          descricao: 'Lâmina reta de aço.',
        );
        final p = Personagem.inicial();

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  onPressed: () =>
                      mostrarDialogoAtaqueArma(ctx, personagem: p, arma: espada),
                  child: const Text('Abrir Ataque'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Abrir Ataque'));
        await tester.pumpAndSettle();

        // Aguarda ação do jogador (nada rolado automaticamente)
        expect(find.byKey(const Key('ataque_aguardando_rolagem')), findsOneWidget);
        expect(find.byKey(const Key('ataque_resultado_final')), findsNothing);

        // Jogador inicia rolagem de ataque
        await tester.tap(find.byKey(const Key('btn_rolar_ataque')));
        await tester.pump();
        expect(find.byKey(const Key('ataque_resultado_final')), findsOneWidget);

        // Avança para etapa de Dano (1d8) e rola dano
        final btnIrDano = find.byKey(const Key('btn_ir_para_dano'));
        await tester.ensureVisible(btnIrDano);
        await tester.tap(btnIrDano);
        await tester.pump();
        expect(find.byKey(const Key('ataque_aguardando_rolagem')), findsOneWidget);
        final btnRolarDano = find.byKey(const Key('btn_rolar_dano'));
        await tester.ensureVisible(btnRolarDano);
        await tester.tap(btnRolarDano);
        await tester.pump();
        expect(find.byKey(const Key('dano_resultado_final')), findsOneWidget);
      },
    );

    testWidgets(
      'Abas próprias (Poderes e Sessão), botão SUBIR DE NÍVEL e atualização instantânea sem lazy load',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(500, 900));
        final p = Personagem.inicial().copyWith(
          classe_do_personagem: [
            ClasseDoPersonagem(
              classeDefinicao: const Classe(
                idClasse: 'guerreiro',
                nome: 'Guerreiro',
                pvInicial: 20,
                pvPorNivel: 5,
                pmInicial: 3,
                pmPorNivel: 3,
                proficiencias: [],
                periciasFixas: ['LUTA'],
                periciasOpcoes: [],
                qtdPericiasEscolha: 0,
                descricaoclasse: 'Combatente',
              ),
              nivel: 1,
            ),
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            home: FichaScreen(personagemInicial: p, repository: _FakeRepo()),
          ),
        );
        await tester.pumpAndSettle();

        // Abas próprias presentes na barra de navegação
        expect(find.byKey(const Key('nav_aba_poderes')), findsOneWidget);
        expect(find.byKey(const Key('nav_aba_sessão')), findsOneWidget);

        final cubit = tester
            .element(find.byType(IndexedStack))
            .read<FichaCubit>();

        // Mudança de Deslocamento reflete instantaneamente na Ficha
        expect(find.text('9m'), findsOneWidget);
        await cubit.definirDeslocamentoCustom(12);
        await tester.pump();
        expect(find.text('12m'), findsOneWidget);

        // Mudança de Tibares reflete instantaneamente na aba Inventário
        await tester.tap(find.byKey(const Key('nav_aba_inventário')));
        await tester.pump();
        expect(find.byKey(const Key('card_bolsa_tibares')), findsOneWidget);
        await cubit.definirTibares(ouro: 7);
        await tester.pump();
        expect(find.text('7'), findsWidgets);

        // Aba Mais mostra Nível no topo, botão SUBIR DE NÍVEL e atualiza XP instantaneamente
        await tester.tap(find.byKey(const Key('nav_aba_mais')));
        await tester.pump();
        expect(find.byKey(const Key('btn_subir_nivel_mais')), findsOneWidget);
        expect(find.text('SUBIR DE NÍVEL'), findsOneWidget);

        await cubit.adicionarXP(500);
        await tester.pump();
        expect(find.textContaining('500 /'), findsOneWidget);

        // Aba Poderes exibe sub-abas Poderes, Inatas, Resumo e Progresso + seletor oficial de Proficiências
        await tester.tap(find.byKey(const Key('nav_aba_poderes')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('subaba_poderes_poderes')), findsOneWidget);
        expect(find.byKey(const Key('subaba_poderes_inatas')), findsOneWidget);
        expect(find.byKey(const Key('subaba_poderes_resumo')), findsOneWidget);
        expect(find.byKey(const Key('subaba_poderes_progresso')), findsOneWidget);

        await tester.tap(find.text('Resumo'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('btn_adicionar_proficiencia_resumo')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Armas de Fogo'), findsOneWidget);
        await tester.tap(find.text('Armas de Fogo'));
        await tester.pumpAndSettle();
        expect(find.text('Armas de Fogo'), findsOneWidget);
      },
    );

    testWidgets(
      'Barra inferior exibe indicador de scroll em telas estreitas (360px)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 800));
        await tester.pumpWidget(
          MaterialApp(
            home: FichaScreen(
              personagemInicial: Personagem.inicial(),
              repository: _FakeRepo(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('nav_scroll_dir')), findsOneWidget);
      },
    );
  });
}
