import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/magia/magia.dart';
import 'package:t20_creator/domain/services/combate_services/resolver_magia_service.dart';
import 'package:t20_creator/presentation/controllers/combate_controller/combate_cubit.dart';

Combatente _combatente(String id, TimeCombatente time, {int pm = 15}) =>
    Combatente(
      id: id,
      nome: id,
      time: time,
      pvMax: 30,
      pvAtual: 30,
      pmMax: pm,
      pmAtual: pm,
      defesa: 14,
      deslocamentoMetros: 9.0,
      modIniciativa: 4,
      modLuta: 2,
      modPontaria: 2,
      modPercepcao: 2,
      modForca: 0,
      modDestreza: 2,
      modConstituicao: 1,
    );

void main() {
  group('Etapa 3.6 — Áreas persistentes móveis com snapshot aprimorado', () {
    const bolaDeFogo = Magia(
      id: 'bola_de_fogo',
      nome: 'Bola de Fogo',
      tipo: 'arcana',
      circulo: 2,
      escola: 'evocacao',
      execucao: ExecucaoMagia(tipo: 'padrao'),
      alcance: AlcanceMagia(tipo: 'medio'),
      efeito: EfeitoMagia(tipo: 'area', formaArea: 'esfera', tamanhoMetros: 1.5),
      duracao: DuracaoMagia(tipo: 'instantanea'),
      descricao: 'Esfera flamejante.',
      modoAlvoPadrao: ModoAlvoMagia.area,
      formulaBase: '6d6',
      tipoDanoBase: 'fogo',
      aprimoramentos: [
        AprimoramentoMagia(
          id: 'bf_mais_dano',
          descricao: '+2d6 de dano',
          custoAdicionalPM: 2,
          maxAplicacoes: null,
          operacoes: [
            OperacaoAprimoramento(
              tipo: TipoOperacaoAprimoramento.somarDados,
              valorTexto: '2d6',
            ),
          ],
        ),
        AprimoramentoMagia(
          id: 'bf_movel',
          descricao: 'Duração cena; esfera móvel 9m/turno',
          custoAdicionalPM: 2,
          operacoes: [
            OperacaoAprimoramento(
              tipo: TipoOperacaoAprimoramento.substituirDuracao,
              valorTexto: 'cena',
            ),
            OperacaoAprimoramento(
              tipo: TipoOperacaoAprimoramento.criarAreaMovel,
              valorNumerico: 9.0,
            ),
          ],
        ),
      ],
    );

    test('Efeito persistente móvel preserva snapshot aprimorado, move a cada turno e registra no log', () {
      final mago = _combatente('mago', TimeCombatente.heroi, pm: 15);
      final goblin = _combatente('goblin', TimeCombatente.inimigo, pm: 0);
      final cubit = CombateCubit();
      cubit.iniciarCombate(
        [mago, goblin],
        iniciativas: const {'mago': 20, 'goblin': 5},
        posicoesIniciais: const {
          'mago': Posicao2D(1, 1),
          'goblin': Posicao2D(6, 1),
        },
      );

      final res = ResolverMagiaService.resolver(
        magia: bolaDeFogo,
        aprimoramentosSelecionados: const {'bf_mais_dano': 2, 'bf_movel': 1},
        conjurador: const ContextoConjurador(
          conjuradorId: 'mago',
          pmAtual: 15,
          nivelPersonagem: 9,
        ),
      );
      expect(res.valido, isTrue);
      expect(res.conjuracao.formulaResultado, '10d6');
      expect(res.conjuracao.areaMovel, isTrue);

      expect(
        cubit.criarAreaPersistente(
          conjuracao: res.conjuracao,
          ponto: const Posicao2D(3, 1),
        ),
        isTrue,
      );
      expect(cubit.state.areasPersistentes, hasLength(1));
      final areaId = cubit.state.areasPersistentes.first.id;
      expect(
        cubit.state.areasPersistentes.first.conjuracaoSnapshot.formulaResultado,
        '10d6',
      );

      // Tentativa além de 9m falha (13,5m > 9,0m)
      expect(
        cubit.moverAreaPersistente(
          areaId: areaId,
          novoCentro: const Posicao2D(12, 1),
        ),
        isFalse,
      );

      // Movimento válido dentro de 9m funciona, consome ação de movimento e registra log com 10d6
      expect(
        cubit.moverAreaPersistente(
          areaId: areaId,
          novoCentro: const Posicao2D(6, 1),
        ),
        isTrue,
      );
      expect(cubit.state.areasPersistentes.first.centro, const Posicao2D(6, 1));
      expect(cubit.state.acoesMovimentoRestantes, 0);
      expect(
        cubit.state.logCombate.any(
          (l) => l.contains('movida') && l.contains('(6, 1)') && l.contains('10d6'),
        ),
        isTrue,
      );

      // Fim de cena remove a área persistente de cena
      cubit.encerrarCena();
      expect(cubit.state.areasPersistentes, isEmpty);
      cubit.close();
    });
  });
}
