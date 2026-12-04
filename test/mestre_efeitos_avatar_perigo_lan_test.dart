import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/entidade_sessao_lan/sessao_lan_modelos.dart';
import 'package:t20_creator/domain/entities/mestre/catalogo_condicoes_escudo_t20.dart';
import 'package:t20_creator/domain/entities/mestre/modelos_mestre.dart';
import 'package:t20_creator/presentation/controllers/mestre_controller/mestre_cubit.dart';
import 'package:t20_creator/presentation/controllers/mestre_controller/mestre_state.dart';

void main() {
  group('Buffs/Debuffs com rodadas no Mestre (auto-remoção + somente Mestre)', () {
    test('decrementa efeitos ativos na virada de rodada e apaga ao chegar em 0', () {
      final cubit = MestreCubit();
      addTearDown(cubit.close);
      cubit.criarMapa(nome: 'Arena Teste', largura: 10, altura: 10);

      cubit.adicionarTokenCustomizadoNoMapa(
        nome: 'Goblin Chefe',
        ehHeroi: false,
        tipo: TipoCombatenteMapa.inimigo,
        pvMax: 30,
        defesa: 16,
        iniciativa: 15,
      );
      cubit.adicionarTokenCustomizadoNoMapa(
        nome: 'Arqueiro',
        ehHeroi: true,
        tipo: TipoCombatenteMapa.heroi,
        pvMax: 25,
        defesa: 14,
        iniciativa: 10,
      );

      final tokens = cubit.state.mapaAtual!.tokens;
      final goblin = tokens.firstWhere((t) => t.nome == 'Goblin Chefe');

      cubit.adicionarEfeitoToken(
        goblin.id,
        const EfeitoTokenMapa(
          id: 'ef_buff_1',
          nome: 'Bênção +2',
          ehBuff: true,
          ativo: true,
          rodadasRestantes: 1,
        ),
      );
      cubit.adicionarEfeitoToken(
        goblin.id,
        const EfeitoTokenMapa(
          id: 'ef_debuff_pausado',
          nome: 'Abalado',
          ehBuff: false,
          ativo: false,
          rodadasRestantes: 2,
        ),
      );
      cubit.adicionarEfeitoToken(
        goblin.id,
        const EfeitoTokenMapa(
          id: 'ef_cena',
          nome: 'Inspiração',
          ehBuff: true,
          ativo: true,
          rodadasRestantes: null,
        ),
      );

      cubit.iniciarCombateComSurpresa(aguardarJogadores: false);
      final totalCombatentes = cubit.state.mapaAtual!.tokens.length;

      // Avança até o último turno da rodada 1 (ainda não virou rodada)
      for (int i = 0; i < totalCombatentes - 1; i++) {
        cubit.avancarTurno();
      }
      var goblinAtual = cubit.state.mapaAtual!.tokens.firstWhere(
        (t) => t.id == goblin.id,
      );
      expect(goblinAtual.efeitos.length, 3);
      expect(
        goblinAtual.efeitos
            .firstWhere((e) => e.id == 'ef_buff_1')
            .rodadasRestantes,
        1,
      );

      // Mais 1 turno -> vira para Rodada 2: ef_buff_1 chega a 0 e é removido
      cubit.avancarTurno();
      goblinAtual = cubit.state.mapaAtual!.tokens.firstWhere(
        (t) => t.id == goblin.id,
      );
      expect(goblinAtual.efeitos.any((e) => e.id == 'ef_buff_1'), isFalse);
      // Pausado mantém 2 rodadas
      expect(
        goblinAtual.efeitos
            .firstWhere((e) => e.id == 'ef_debuff_pausado')
            .rodadasRestantes,
        2,
      );
      // Cena permanece
      expect(goblinAtual.efeitos.any((e) => e.id == 'ef_cena'), isTrue);
      // Log do mapa registra lembrete de expiração
      expect(
        cubit.state.mapaAtual!.logCombateRecente.any(
          (l) => l.contains('Bênção +2') && l.contains('Goblin Chefe'),
        ),
        isTrue,
      );
    });

    test('SnapshotMesa sanitizado oculta efeitos de inimigos (Mestre-only)', () {
      const inimigo = TokenNoMapa(
        id: 'mob_1',
        nome: 'Orc Brutamontes',
        posicao: Posicao2D(3, 3),
        ehHeroi: false,
        pvAtual: 40,
        pvMax: 40,
        visibilidade: ParaTodos(),
        efeitos: [
          EfeitoTokenMapa(
            id: 'ef_1',
            nome: 'Fúria',
            ehBuff: true,
            ativo: true,
            rodadasRestantes: 3,
          ),
        ],
      );
      final mapa = MapaBatalhaMestre(
        id: 'm1',
        nome: 'Masmorra',
        largura: 8,
        altura: 8,
        celulasReveladas: {const Posicao2D(3, 3)},
        tokens: const [inimigo],
      );

      final snap = SnapshotMesa.sanitizadoDeMapa(mapa);
      expect(snap.tokensVisiveis.length, 1);
      expect(snap.tokensVisiveis.first.efeitos, isEmpty);
    });
  });

  group('Avatar de Token (Foto / Ícone da Raça) na LAN e Mapa', () {
    test('retrato Base64 e iconeRaca sobrevivem JSON e SnapshotMesa', () {
      const sol = SolicitacaoEntradaSessao(
        codigoSala: 'T20-1234',
        characterId: 'char_1',
        nomeJogador: 'João',
        nomePersonagem: 'Kael',
        classeResumo: 'Elfo • Caçador Nv 5',
        pvAtual: 38,
        pvMax: 40,
        pmAtual: 14,
        pmMax: 16,
        defesa: 17,
        deslocamentoMetros: 12.0,
        retrato: 'data:image/png;base64,iVBORw0KGgo=',
        iconeRaca: 'elfo',
      );

      final roundtrip = SolicitacaoEntradaSessao.fromJson(sol.toJson());
      expect(roundtrip.retrato, sol.retrato);
      expect(roundtrip.iconeRaca, 'elfo');

      final elencoEntry = roundtrip.toElencoEntry();
      expect(elencoEntry.retrato, sol.retrato);
      expect(elencoEntry.iconeRaca, 'elfo');

      final tok = TokenNoMapa(
        id: elencoEntry.characterId,
        nome: elencoEntry.nomePersonagem,
        posicao: const Posicao2D(1, 1),
        ehHeroi: true,
        retrato: elencoEntry.retrato,
        iconeRaca: elencoEntry.iconeRaca,
        visibilidade: const ParaTodos(),
      );
      final mapa = MapaBatalhaMestre(
        id: 'm_av',
        nome: 'Floresta',
        largura: 6,
        altura: 6,
        celulasReveladas: {const Posicao2D(1, 1)},
        tokens: [tok],
      );
      final snapJson = SnapshotMesa.sanitizadoDeMapa(mapa).toJson();
      final snap = SnapshotMesa.fromJson(snapJson);
      expect(snap.tokensVisiveis.first.retrato, sol.retrato);
      expect(snap.tokensVisiveis.first.iconeRaca, 'elfo');
    });
  });

  group('Bloco de Perigo (Terreno + Condição Escudo + Fog of War + Lembrete)', () {
    test('catálogo de condições do Escudo T20 contém condições oficiais', () {
      expect(CatalogoCondicoesEscudoT20.todas.length, greaterThanOrEqualTo(30));
      expect(CatalogoCondicoesEscudoT20.porNome('Enredado'), isNotNull);
      expect(CatalogoCondicoesEscudoT20.porNome('Cego'), isNotNull);
    });

    test('pintar Perigo, filtrar por Fog of War e alertar sem auto-aplicar', () {
      final cubit = MestreCubit();
      addTearDown(cubit.close);
      cubit.criarMapa(
        nome: 'Pântano',
        largura: 8,
        altura: 8,
        comecarComTudoOculto: false,
      );

      cubit.selecionarFerramentaMapa(FerramentaMapaMestre.pintarTerreno);
      cubit.selecionarPincelTerreno(TipoTerreno.perigo);
      cubit.selecionarCondicaoPerigoPincel('Enredado');
      cubit.aoClicarCelulaMapa(const Posicao2D(2, 2));

      final mapaComPerigo = cubit.state.mapaAtual!;
      expect(mapaComPerigo.terrenos[const Posicao2D(2, 2)], TipoTerreno.perigo);
      expect(mapaComPerigo.perigosCelulas[const Posicao2D(2, 2)], 'Enredado');

      // Serialização preserva perigosCelulas
      final mapaRestaurado = MapaBatalhaMestre.fromJson(mapaComPerigo.toJson());
      expect(mapaRestaurado.terrenos[const Posicao2D(2, 2)], TipoTerreno.perigo);
      expect(mapaRestaurado.perigosCelulas[const Posicao2D(2, 2)], 'Enredado');

      // Fog of War oculta célula de perigo não revelada
      final mapaOculto = mapaComPerigo.copyWith(celulasReveladas: const {});
      final snapOculto = SnapshotMesa.sanitizadoDeMapa(mapaOculto);
      expect(snapOculto.perigosCelulas, isEmpty);

      // Mover token sobre célula de Perigo registra lembrete, mas NÃO auto-aplica condição
      cubit.adicionarTokenCustomizadoNoMapa(
        nome: 'Valeros',
        ehHeroi: true,
        tipo: TipoCombatenteMapa.heroi,
        pvMax: 30,
        defesa: 16,
        posicao: const Posicao2D(1, 2),
      );
      final heroi = cubit.state.mapaAtual!.tokens.firstWhere(
        (t) => t.nome == 'Valeros',
      );
      cubit.selecionarFerramentaMapa(FerramentaMapaMestre.moverPersonagens);
      cubit.aoClicarTokenNoMapa(heroi);
      cubit.aoClicarCelulaMapa(const Posicao2D(2, 2));

      final heroiMovido = cubit.state.mapaAtual!.tokens.firstWhere(
        (t) => t.id == heroi.id,
      );
      expect(heroiMovido.posicao, const Posicao2D(2, 2));
      expect(heroiMovido.condicoes, isEmpty);
      expect(heroiMovido.efeitos, isEmpty);
      expect(
        cubit.state.mapaAtual!.logCombateRecente.any(
          (l) => l.contains('Perigo (Enredado)') && l.contains('Valeros'),
        ),
        isTrue,
      );
    });
  });
}
