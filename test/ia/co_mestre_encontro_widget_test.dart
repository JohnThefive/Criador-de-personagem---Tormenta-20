import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/monstro.dart';
import 'package:t20_creator/domain/services/data_services/call_ameacas.dart';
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

class _FakeEncontroGateway implements AgentGateway {
  @override
  Future<Map<String, dynamic>> gerarJson({
    required String instrucaoSistema,
    required String promptUsuario,
    List<FerramentaAgente> ferramentas = const [],
    Duration timeout = const Duration(seconds: 45),
  }) async {
    return {
      'ameacas': [
        {'id': 'goblin_salteador', 'quantidade': 2, 'papel': 'flanqueadores'},
      ],
      'ambientacao': 'Neblina espessa cobre a ponte de pedra.',
      'perigoAmbiental': 'Vento forte na ponte (Acrobacia CD 12 para não escorregar).',
      'tesouroSugerido': '120 T\$ e 2 Poções de Curar Ferimentos.',
      'dicaConducao': 'Use terreno elevado para os goblins.',
    };
  }
}

const _goblin = Monstro(
  id: 'goblin_salteador',
  nome: 'Goblin Salteador',
  nd: '1/2',
  regiao: 'masmorras',
  pvMax: 10,
  pmMax: 0,
  defesa: 14,
  iniciativa: 4,
  ataques: [AtaqueMonstro(nome: 'Adaga', bonusAtaque: 5, dano: '1d4+2')],
);

void main() {
  group('Co-Mestre RF-IA3 na aba Encontros do TelaEscudoNotas', () {
    setUp(() {
      CoMestreService.limparCache();
      BancoDeAmeacas.carregarParaTestes(monstros: const [_goblin]);
    });

    testWidgets(
      'abre Gerar Encontro na aba Encontros (após Perigos), exibe selo IA e adiciona tokens apenas no mapa conectado à sessão',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 1920);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final cubit = MestreCubit(autoPersistir: false);
        addTearDown(cubit.close);

        final mapaSessaoAntes = cubit.state.mapaConectadoSessao!;
        final tokensSessaoAntes = mapaSessaoAntes.tokens.length;

        // Cria um segundo mapa na aventura e seleciona-o fora da sessão para provar
        // que o encontro só entra no mapa conectado à sessão (mapaAtivoId).
        cubit.criarMapa(
          nome: 'Mapa Secundário Fora da Sessão',
          largura: 10,
          altura: 10,
        );
        final outroMapa = cubit.state.aventuraAtual!.mapas
            .firstWhere((m) => m.id != mapaSessaoAntes.id);
        final tokensOutroAntes = outroMapa.tokens.length;

        await tester.pumpWidget(
          MaterialApp(
            home: TelaEscudoNotas(
              cubit: cubit,
              abaInicial: TelaEscudoNotas.abaEncontros,
              agentGateway: _FakeEncontroGateway(),
              preferenciasIa: _PrefsMemoria(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Encontros'), findsOneWidget);
        expect(
          find.textContaining('Mapa conectado: ${mapaSessaoAntes.nome}'),
          findsOneWidget,
        );

        final btn = find.byKey(const Key('btn_co_mestre_encontro'));
        expect(btn, findsOneWidget);
        await tester.tap(btn);
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const Key('btn_consultar_co_mestre_encontro')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Gerado por IA'), findsOneWidget);
        expect(find.text('Reportar'), findsOneWidget);
        expect(find.textContaining('Vento forte na ponte'), findsOneWidget);
        expect(find.textContaining('120 T\$'), findsOneWidget);

        await tester.tap(find.byKey(const Key('btn_adicionar_encontro_mapa')));
        await tester.pumpAndSettle();

        final mapaSessaoDepois = cubit.state.mapaConectadoSessao!;
        final outroMapaDepois = cubit.state.aventuraAtual!.mapas
            .firstWhere((m) => m.id == outroMapa.id);

        expect(mapaSessaoDepois.tokens.length, tokensSessaoAntes + 2);
        expect(outroMapaDepois.tokens.length, tokensOutroAntes);
      },
    );

    testWidgets('oculta botão Gerar Encontro no preview de jogador', (
      tester,
    ) async {
      final cubit = MestreCubit(autoPersistir: false);
      addTearDown(cubit.close);
      cubit.alternarVisaoMestreJogador();

      await tester.pumpWidget(
        MaterialApp(
          home: TelaEscudoNotas(
            cubit: cubit,
            abaInicial: TelaEscudoNotas.abaEncontros,
            agentGateway: _FakeEncontroGateway(),
            preferenciasIa: _PrefsMemoria(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('btn_co_mestre_encontro')), findsNothing);
    });
  });
}
