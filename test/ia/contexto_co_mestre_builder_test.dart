import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/monstro.dart';
import 'package:t20_creator/domain/entities/mestre/modelos_mestre.dart';
import 'package:t20_creator/domain/services/data_services/call_ameacas.dart';
import 'package:t20_creator/features/ia/data/builders/contexto_co_mestre_builder.dart';
import 'package:t20_creator/features/ia/domain/entities/contexto_co_mestre.dart';
import 'package:t20_creator/features/ia/domain/entities/erro_agente.dart';
import 'package:t20_creator/presentation/controllers/mestre_controller/mestre_cubit.dart';

void main() {
  group('ContextoCoMestreBuilder (Tarefa 3.2)', () {
    setUp(() {
      BancoDeAmeacas.carregarParaTestes(
        resumos: const [
          AmeacaResumo(
            id: 'goblin_1',
            nome: 'Goblin Salteador',
            nd: '1',
            regiao: 'masmorras',
            papel: PapelMonstro.lacaio,
            tipoCriatura: 'Humanoide',
          ),
          AmeacaResumo(
            id: 'esqueleto_3',
            nome: 'Esqueleto Guerreiro',
            nd: '3',
            regiao: 'masmorras',
            papel: PapelMonstro.solo,
            tipoCriatura: 'Morto-vivo',
          ),
          AmeacaResumo(
            id: 'dragao_20',
            nome: 'Dragão Ancião',
            nd: '20',
            regiao: 'masmorras',
            papel: PapelMonstro.solo,
            tipoCriatura: 'Monstro',
          ),
          AmeacaResumo(
            id: 'lobo_3',
            nome: 'Lobo das Neves',
            nd: '3',
            regiao: 'ermos',
            papel: PapelMonstro.solo,
            tipoCriatura: 'Animal',
          ),
        ],
      );
    });

    test('bloqueia estritamente fora de VisaoMestre (RF-IA3 e RF-IA4)', () {
      final cubit = MestreCubit(autoPersistir: false);
      addTearDown(cubit.close);

      cubit.alternarVisaoMestreJogador();

      expect(
        () => ContextoCoMestreBuilder.deEncontro(cubit.state),
        throwsA(
          isA<ErroAgente>().having(
            (e) => e.tipo,
            'tipo',
            TipoErroAgente.acessoNegadoPapel,
          ),
        ),
      );
      expect(
        () => ContextoCoMestreBuilder.deNota(
          cubit.state,
          tipo: TipoRascunhoNarrativo.cena,
          tema: 'Taverna',
        ),
        throwsA(
          isA<ErroAgente>().having(
            (e) => e.tipo,
            'tipo',
            TipoErroAgente.acessoNegadoPapel,
          ),
        ),
      );
    });

    test('extrai nível médio (incluindo multiclasse) e filtra bestiário por faixa de ND e região', () {
      final cubit = MestreCubit(autoPersistir: false);
      addTearDown(cubit.close);

      final ses = cubit.state.sessaoAtual!;
      final av = cubit.state.aventuraAtual!;
      final camp = cubit.state.campanhaAtual!;

      final novaSes = ses.copyWith(
        elenco: const [
          ElencoSessaoEntry(
            characterId: 'p1',
            nomePersonagem: 'Valeros',
            nomeJogador: 'Ana',
            classeResumo: 'Guerreiro Nv. 2 / Caçador Nv. 1', // total 3
            pvAtual: 30,
            pvMax: 30,
            pmAtual: 10,
            pmMax: 10,
            defesa: 18,
          ),
          ElencoSessaoEntry(
            characterId: 'p2',
            nomePersonagem: 'Allan',
            nomeJogador: 'João',
            classeResumo: 'Arcanista Nv. 3',
            pvAtual: 16,
            pvMax: 16,
            pmAtual: 20,
            pmMax: 20,
            defesa: 14,
          ),
        ],
      );
      final novaAv = av.copyWith(
        sessoes: av.sessoes.map((s) => s.id == ses.id ? novaSes : s).toList(),
      );
      final novaCamp = camp.copyWith(
        aventuras: camp.aventuras.map((a) => a.id == av.id ? novaAv : a).toList(),
      );
      final estado = cubit.state.copyWith(
        campanhas: cubit.state.campanhas
            .map((c) => c.id == camp.id ? novaCamp : c)
            .toList(),
      );

      final ctx = ContextoCoMestreBuilder.deEncontro(
        estado,
        regiaoFiltro: 'masmorras',
        tema: 'morto-vivo na cripta',
      );

      expect(ctx.qtdJogadores, 2);
      expect(ctx.nivelMedioGrupo, closeTo(3.0, 0.001));
      expect(ctx.pvMedioGrupo, 23);
      expect(ctx.defesaMediaGrupo, 16);

      final ids = ctx.candidatosBestiario.map((c) => c.id).toList();
      expect(ids, containsAll(['esqueleto_3', 'goblin_1']));
      expect(ids, isNot(contains('dragao_20'))); // fora da faixa de ND
      expect(ids, isNot(contains('lobo_3'))); // outra região
      expect(ids.first, 'esqueleto_3'); // priorizado pelo tema "morto-vivo"
    });
  });
}
