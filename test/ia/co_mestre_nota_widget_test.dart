import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/entidade_sessao_lan/sessao_lan_modelos.dart';
import 'package:t20_creator/features/ia/data/preferencias_ia_repository.dart';
import 'package:t20_creator/features/ia/domain/ports/agent_gateway.dart';
import 'package:t20_creator/features/ia/domain/services/co_mestre_service.dart';
import 'package:t20_creator/presentation/controllers/mestre_controller/mestre_cubit.dart';
import 'package:t20_creator/presentation/screens/mestre/widgets/tela_escudo_notas.dart';

class _PrefsMemoria extends PreferenciasIaRepository {
  @override
  Future<PreferenciasIa> carregar() async => PreferenciasIa(
    iaAtivada: true,
    dataConsentimento: DateTime(2026, 12, 1),
    diaCota: '2026-12-01',
    chamadasHoje: 0,
  );
}

class _FakeNotaGateway implements AgentGateway {
  @override
  Future<Map<String, dynamic>> gerarJson({
    required String instrucaoSistema,
    required String promptUsuario,
    List<FerramentaAgente> ferramentas = const [],
    Duration timeout = const Duration(seconds: 45),
  }) async {
    return {
      'titulo': 'Bilhete Secreto do Culto',
      'conteudo': 'O traidor da taverna entregará a chave à meia-noite.',
      'itensChecklist': ['Pedir teste de Percepção CD 15 na taverna'],
    };
  }
}

void main() {
  group('Co-Mestre RF-IA4 no TelaEscudoNotas (Tarefa 3.4)', () {
    setUp(CoMestreService.limparCache);

    testWidgets(
      'gera rascunho Somente Mestre, salva nas notas privadas + checklist e nunca vaza no Snapshot LAN',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 1920);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final cubit = MestreCubit(autoPersistir: false);
        addTearDown(cubit.close);

        await tester.pumpWidget(
          MaterialApp(
            home: TelaEscudoNotas(
              cubit: cubit,
              abaInicial: TelaEscudoNotas.abaNotas, // Notas da Sessão
              agentGateway: _FakeNotaGateway(),
              preferenciasIa: _PrefsMemoria(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final btn = find.byKey(const Key('btn_co_mestre_nota'));
        expect(btn, findsOneWidget);
        await tester.tap(btn);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('btn_consultar_co_mestre_nota')));
        await tester.pumpAndSettle();

        expect(find.text('Gerado por IA'), findsOneWidget);
        expect(find.text('Somente Mestre'), findsOneWidget);
        expect(find.text('Bilhete Secreto do Culto'), findsOneWidget);

        await tester.tap(find.byKey(const Key('btn_salvar_nota_privada')));
        await tester.pumpAndSettle();

        final ses = cubit.state.sessaoAtual!;
        expect(ses.notasSessaoTexto, contains('Bilhete Secreto do Culto'));
        expect(
          ses.notasSessaoTexto,
          contains('O traidor da taverna entregará a chave à meia-noite.'),
        );
        expect(
          ses.checklistNotas.map((c) => c.texto),
          contains('Pedir teste de Percepção CD 15 na taverna'),
        );

        // Invariante I5: nada do rascunho privado vaza no snapshot LAN.
        final snapshotJson = SnapshotMesa.sanitizadoDeMapa(
          cubit.state.mapaAtual!,
        ).toJson().toString();
        expect(snapshotJson, isNot(contains('Bilhete Secreto')));
        expect(snapshotJson, isNot(contains('traidor')));
      },
    );

    testWidgets('oculta botão Co-Mestre no preview de jogador', (tester) async {
      final cubit = MestreCubit(autoPersistir: false);
      addTearDown(cubit.close);
      cubit.alternarVisaoMestreJogador();

      await tester.pumpWidget(
        MaterialApp(
          home: TelaEscudoNotas(
            cubit: cubit,
            abaInicial: TelaEscudoNotas.abaNotas,
            agentGateway: _FakeNotaGateway(),
            preferenciasIa: _PrefsMemoria(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('btn_co_mestre_nota')), findsNothing);
    });
  });
}
