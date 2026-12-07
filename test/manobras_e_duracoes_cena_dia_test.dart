import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/combate/monstro.dart';
import 'package:t20_creator/domain/entities/equipamento/arma.dart';
import 'package:t20_creator/domain/entities/mestre/modelos_mestre.dart';
import 'package:t20_creator/domain/entities/personagem/efeito_temporario.dart';
import 'package:t20_creator/domain/entities/personagem/personagem.dart';
import 'package:t20_creator/domain/repositories/i_personagem_repository.dart';
import 'package:t20_creator/presentation/controllers/combate_controller/combate_cubit.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/ficha_cubit.dart';
import 'package:t20_creator/presentation/controllers/mestre_controller/mestre_cubit.dart';

class _RepoMem implements IPersonagemRepository {
  @override
  Future<void> excluir(String id) async {}
  @override
  Future<Personagem?> obterPorId(String id) async => null;
  @override
  Future<List<Personagem>> obterTodos() async => const [];
  @override
  Future<void> salvar(Personagem p) async {}
}

const _espada = Arma(
  key: 'espada',
  nome: 'Espada',
  proficiencia: ProficienciaArma.marcial,
  empunhadura: EmpunhaduraArma.umaMao,
  proposito: PropositoArma.corpoACorpo,
  dano: '1d8',
  tipoDano: TipoDanoArma.corte,
  alcance: '1,5m',
  descricao: 'Espada',
);

void main() {
  group('Manobras de Combate T20 — turnos, condições e regras', () {
    test('Finta expira automaticamente ao fim do próximo turno do atacante se ele não atacar', () {
      final heroi = Combatente.doPersonagem(
        Personagem.inicial().copyWith(id: 'h1', nome: 'Ladino', pvAtual: 20),
      );
      final orc = CombatenteMonstro.doMonstro(
        const Monstro(
          id: 'o1',
          nome: 'Orc',
          nd: '1',
          pvMax: 30,
          defesa: 14,
          iniciativa: 5,
        ),
        time: TimeCombatente.inimigo,
      );
      final cubit = CombateCubit();
      addTearDown(cubit.close);
      cubit.iniciarCombate(
        [heroi, orc],
        posicoesIniciais: const {'h1': Posicao2D(2, 2), 'o1': Posicao2D(4, 2)},
        iniciativas: const {'h1': 20, 'o1': 5},
      );

      // Rodada 1: Herói finta Orc (sucesso garantido: d20 20 vs 1)
      cubit.executarFintar(defensor: orc, d20Enganacao: 20, d20Reflexos: 1);
      expect(
        cubit.state.filaIniciativa
            .firstWhere((c) => c.id == 'o1')
            .estaDesprevenido,
        isTrue,
      );

      // Fim do turno do Herói (R1) -> Orc (R1) -> Herói (R2): ainda desprevenido!
      cubit.proximoTurno();
      cubit.proximoTurno();
      expect(
        cubit.state.filaIniciativa
            .firstWhere((c) => c.id == 'o1')
            .estaDesprevenido,
        isTrue,
      );

      // Herói encerra turno da R2 SEM atacar -> Finta expira!
      cubit.proximoTurno();
      expect(
        cubit.state.filaIniciativa
            .firstWhere((c) => c.id == 'o1')
            .estaDesprevenido,
        isFalse,
      );
    });

    test('Investida bloqueada quando Caído ou Agarrado; Derrubar, Agarrar, Empurrar e Levantar/Soltar funcionam', () {
      final heroi = Combatente.doPersonagem(
        Personagem.inicial().copyWith(
          id: 'h1',
          nome: 'Guerreiro',
          pvAtual: 30,
          armas: const [_espada],
        ),
      );
      final orc = CombatenteMonstro.doMonstro(
        const Monstro(
          id: 'o1',
          nome: 'Orc',
          nd: '1',
          pvMax: 30,
          defesa: 14,
          iniciativa: 5,
        ),
        time: TimeCombatente.inimigo,
      );
      final cubit = CombateCubit();
      addTearDown(cubit.close);
      cubit.iniciarCombate(
        [heroi, orc],
        mapa: const GridMapa(largura: 10, altura: 8),
        posicoesIniciais: const {'h1': Posicao2D(2, 2), 'o1': Posicao2D(3, 2)},
        iniciativas: const {'h1': 20, 'o1': 5},
      );

      // 1. Derrubar -> Orc fica Caído
      cubit.executarManobraOposta(
        defensor: orc,
        tipo: 'derrubar',
        d20Atacante: 20,
        d20Defensor: 1,
      );
      expect(
        cubit.state.filaIniciativa.firstWhere((c) => c.id == 'o1').estaCaido,
        isTrue,
      );

      // 2. Próximo turno do herói: Empurrar move o Orc no grid
      cubit.proximoTurno();
      cubit.proximoTurno();
      final orcAtual = cubit.state.filaIniciativa.firstWhere((c) => c.id == 'o1');
      cubit.executarManobraOposta(
        defensor: orcAtual,
        tipo: 'empurrar',
        d20Atacante: 20,
        d20Defensor: 1,
      );
      expect(cubit.state.posicoesCombatentes['o1']!.x, greaterThan(3));

      // 3. Agarrar -> bloqueia Investida e zera deslocamento; Soltar libera
      cubit.iniciarCombate(
        [heroi, orc],
        mapa: const GridMapa(largura: 10, altura: 8),
        posicoesIniciais: const {'h1': Posicao2D(2, 2), 'o1': Posicao2D(3, 2)},
        iniciativas: const {'h1': 20, 'o1': 5},
      );
      cubit.executarManobraOposta(
        defensor: orc,
        tipo: 'agarrar',
        d20Atacante: 20,
        d20Defensor: 1,
      );
      final hAgarrado = cubit.state.filaIniciativa.firstWhere((c) => c.id == 'h1');
      expect(hAgarrado.estaAgarrado, isTrue);
      expect(hAgarrado.deslocamentoEfetivoTurnoMetros, equals(0.0));

      cubit.proximoTurno();
      cubit.proximoTurno();
      cubit.executarInvestida(defensor: orc, arma: _espada);
      expect(
        cubit.state.logCombate.any((l) => l.contains('não pode fazer Investida')),
        isTrue,
      );

      cubit.executarLevantarOuSoltar();
      expect(
        cubit.state.filaIniciativa.firstWhere((c) => c.id == 'h1').estaAgarrado,
        isFalse,
      );
    });
  });

  group('Durações Cena vs Dia e Persistência entre Mapas (LAN/Mestre/Ficha)', () {
    test('MestreCubit migra efeitos de 1 Dia ao trocar de mapa e só encerra no Fim de Dia', () {
      final mestre = MestreCubit(autoPersistir: false);
      addTearDown(mestre.close);

      final mapa1 = mestre.state.mapaAtual!;
      // Cria um 2º mapa na aventura com o mesmo herói posicionado
      mestre.criarMapa(nome: 'Masmorra Profunda', largura: 12, altura: 10);
      final avAtual = mestre.state.aventuraAtual!;
      final mapa2 = avAtual.mapas.last;

      // Adiciona herói nos dois mapas
      const heroiToken1 = TokenNoMapa(
        id: 'heroi_1',
        nome: 'Talude',
        ehHeroi: true,
        posicao: Posicao2D(2, 2),
        efeitos: [
          EfeitoTokenMapa(
            id: 'ef_cena',
            nome: 'Armadura Arcana (+4 Def)',
            ehBuff: true,
            duracao: 'cena',
          ),
          EfeitoTokenMapa(
            id: 'ef_dia',
            nome: 'Vestimenta da Fé (+2 Def)',
            ehBuff: true,
            duracao: 'dia',
          ),
        ],
      );
      const heroiToken2 = TokenNoMapa(
        id: 'heroi_1',
        nome: 'Talude',
        ehHeroi: true,
        posicao: Posicao2D(1, 1),
      );

      final campAtual = mestre.state.campanhaAtual!;
      final novasAventuras = campAtual.aventuras.map((av) {
        if (av.id != avAtual.id) return av;
        final novosMapas = av.mapas.map((m) {
          if (m.id == mapa1.id) return m.copyWith(tokens: [heroiToken1]);
          if (m.id == mapa2.id) return m.copyWith(tokens: [heroiToken2]);
          return m;
        }).toList();
        return av.copyWith(mapas: novosMapas);
      }).toList();
      mestre.emit(
        mestre.state.copyWith(
          campanhas: [campAtual.copyWith(aventuras: novasAventuras)],
        ),
      );
      mestre.selecionarMapa(mapa1.id);

      // 1. Fim de Cena no Mapa 1 remove efeito 'cena' mas MANTÉM efeito 'dia'
      mestre.encerrarCenaNoMapa();
      var tok1 = mestre.state.mapaAtual!.tokens.firstWhere((t) => t.id == 'heroi_1');
      expect(tok1.efeitos.any((e) => e.id == 'ef_cena'), isFalse);
      expect(tok1.efeitos.any((e) => e.id == 'ef_dia'), isTrue);

      // 2. Trocar para Mapa 2 migra automaticamente o efeito 'dia' (sem gastar PM de novo!)
      mestre.selecionarMapa(mapa2.id);
      var tok2 = mestre.state.mapaAtual!.tokens.firstWhere((t) => t.id == 'heroi_1');
      expect(tok2.efeitos.any((e) => e.id == 'ef_dia'), isTrue);

      // 3. Fim de Dia encerra o efeito 'dia' em todos os mapas
      mestre.encerrarDiaNaSessao();
      tok2 = mestre.state.mapaAtual!.tokens.firstWhere((t) => t.id == 'heroi_1');
      expect(tok2.efeitos, isEmpty);
    });

    test('FichaCubit.encerrarCena mantém efeitos de Dia e encerrarDia limpa efeitos de Dia', () async {
      final fichaCubit = FichaCubit(
        personagemInicial: Personagem.inicial().copyWith(
          id: 'p1',
          nome: 'Clérigo',
          efeitosTemporarios: const [
            EfeitoTemporario(
              id: 'e_cena',
              nome: 'Bênção',
              duracao: DuracaoEfeito.cena,
            ),
            EfeitoTemporario(
              id: 'e_dia',
              nome: 'Vestimenta da Fé',
              duracao: DuracaoEfeito.dia,
              modDefesa: 2,
            ),
            EfeitoTemporario(
              id: 'e_perm',
              nome: 'Marca Arcana',
              duracao: DuracaoEfeito.permanente,
            ),
          ],
        ),
        repository: _RepoMem(),
        debounceDuration: Duration.zero,
      );
      addTearDown(fichaCubit.close);

      await fichaCubit.encerrarCena();
      expect(
        fichaCubit.personagem.efeitosTemporarios.map((e) => e.id),
        equals(['e_dia', 'e_perm']),
      );

      await fichaCubit.encerrarDia();
      expect(
        fichaCubit.personagem.efeitosTemporarios.map((e) => e.id),
        equals(['e_perm']),
      );
    });
  });
}
