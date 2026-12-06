import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/efeito_ativo_combate.dart';
import 'package:t20_creator/domain/entities/habilidades/modelos_habilidade_duracao.dart';
import 'package:t20_creator/domain/entities/magia/magia.dart';
import 'package:t20_creator/domain/services/combate_services/gerenciador_duracao_combate.dart';
import 'package:t20_creator/domain/services/combate_services/resolver_magia_service.dart';
import 'package:t20_creator/presentation/controllers/combate_controller/combate_cubit.dart';

Combatente _heroi({int pmAtual = 10, int pmMax = 10}) => Combatente(
      id: 'heroi_1',
      nome: 'Talude',
      time: TimeCombatente.heroi,
      pvMax: 30,
      pvAtual: 30,
      pmMax: pmMax,
      pmAtual: pmAtual,
      defesa: 14,
      deslocamentoMetros: 9.0,
      modIniciativa: 5,
      modLuta: 2,
      modPontaria: 2,
      modPercepcao: 2,
      modForca: 0,
      modDestreza: 2,
      modConstituicao: 1,
    );

Combatente _inimigo(String id) => Combatente(
      id: id,
      nome: 'Goblin $id',
      time: TimeCombatente.inimigo,
      pvMax: 12,
      pvAtual: 12,
      pmMax: 0,
      pmAtual: 0,
      defesa: 12,
      deslocamentoMetros: 9.0,
      modIniciativa: 1,
      modLuta: 2,
      modPontaria: 1,
      modPercepcao: 0,
      modForca: 0,
      modDestreza: 1,
      modConstituicao: 0,
    );

void main() {
  group('Etapa 3.3 — Eventos de duração (Fim de Cena, Fim de Dia, Rodadas)', () {
    test('Buff de cena permanece ativo por quantas rodadas a cena durar (mesmo com reforços) e só encerra no Fim de Cena sem restaurar PM', () {
      final cubit = CombateCubit();
      cubit.iniciarCombate([_heroi(pmAtual: 10, pmMax: 10), _inimigo('g1')]);

      // Gasta 3 PM ativando Armadura Arcana (duração: cena)
      cubit.adicionarEfeitoAtivo(
        const EfeitoAtivoCombate(
          id: 'arm_cena',
          nome: 'Armadura Arcana',
          descricaoEfeito: '+5 Defesa',
          combatenteId: 'heroi_1',
          conjuradorId: 'heroi_1',
          duracaoTipo: TipoDuracao.cena,
          modificadores: [
            ModificadorStatEfeito(alvo: AlvoStatEfeito.defesa, valor: 5),
          ],
        ),
        custoPm: 3,
      );

      // Simula 6 rodadas inteiras + reforços chegando no meio da cena
      for (int i = 0; i < 12; i++) {
        cubit.proximoTurno();
      }
      expect(cubit.state.rodadaAtual, greaterThanOrEqualTo(6));
      expect(cubit.state.efeitosAtivos.any((e) => e.id == 'arm_cena'), isTrue);

      // Fim de cena encerra o buff de cena, mas NÃO restaura PM (continua com 7 PM)
      cubit.encerrarCena();
      expect(cubit.state.efeitosAtivos, isEmpty);
      final heroiPosCena = cubit.state.filaIniciativa
          .firstWhere((c) => c.id == 'heroi_1');
      expect(heroiPosCena.pmAtual, 7);
      cubit.close();
    });

    test('Aprimoramento cena -> dia sobrevive ao Fim de Cena e só encerra no Fim de Dia (restaurando PM)', () {
      const armadura = Magia(
        id: 'armadura_arcana',
        nome: 'Armadura Arcana',
        tipo: 'arcana',
        circulo: 1,
        escola: 'abjuracao',
        execucao: ExecucaoMagia(tipo: 'padrao'),
        alcance: AlcanceMagia(tipo: 'pessoal'),
        efeito: EfeitoMagia(tipo: 'alvo'),
        duracao: DuracaoMagia(tipo: 'cena'),
        descricao: '+5 Defesa',
        modificadoresBase: [
          ModificadorStatEfeito(alvo: AlvoStatEfeito.defesa, valor: 5),
        ],
        aprimoramentos: [
          AprimoramentoMagia(
            id: 'aa_dia',
            descricao: 'Muda duração para dia',
            custoAdicionalPM: 2,
            operacoes: [
              OperacaoAprimoramento(
                tipo: TipoOperacaoAprimoramento.substituirDuracao,
                valorTexto: 'dia',
              ),
            ],
          ),
        ],
      );

      final res = ResolverMagiaService.resolver(
        magia: armadura,
        aprimoramentosSelecionados: const {'aa_dia': 1},
        conjurador: const ContextoConjurador(
          conjuradorId: 'heroi_1',
          pmAtual: 10,
          nivelPersonagem: 5,
        ),
      );
      final efeitoDia = res.conjuracao.criarEfeitoAtivo(
        id: 'ef_dia',
        alvoId: 'heroi_1',
      );
      expect(efeitoDia.duracaoTipo, TipoDuracao.definida);
      expect(efeitoDia.unidadeDuracao, UnidadeDuracao.dia);
      expect(efeitoDia.rotuloDuracao, 'Fim do dia');

      final cubit = CombateCubit();
      cubit.iniciarCombate([_heroi(pmAtual: 10, pmMax: 10), _inimigo('g1')]);
      cubit.adicionarEfeitoAtivo(efeitoDia, custoPm: res.conjuracao.custoPmTotal);

      // Fim de cena: efeito de dia SOBREVIVE, PM não restaura (7 PM)
      cubit.encerrarCena();
      expect(cubit.state.efeitosAtivos.any((e) => e.id == 'ef_dia'), isTrue);
      expect(
        cubit.state.filaIniciativa.firstWhere((c) => c.id == 'heroi_1').pmAtual,
        7,
      );

      // Fim de dia: efeito de dia ENCERRA e PM é restaurado para 10
      cubit.encerrarDia();
      expect(cubit.state.efeitosAtivos, isEmpty);
      expect(
        cubit.state.filaIniciativa.firstWhere((c) => c.id == 'heroi_1').pmAtual,
        10,
      );
      cubit.close();
    });

    test('Efeito por rodadas decrementa automaticamente (virada de rodada geral e turno do conjurador)', () {
      const efeito2r = EfeitoAtivoCombate(
        id: 'ef_2r',
        nome: 'Velocidade Curta',
        descricaoEfeito: '2 rodadas',
        combatenteId: 'heroi_1',
        conjuradorId: 'heroi_1',
        duracaoTipo: TipoDuracao.definida,
        unidadeDuracao: UnidadeDuracao.rodada,
        rodadasRestantes: 2,
      );

      // Modo virada de rodada geral
      final r1 = GerenciadorDuracaoCombate.processarViradaDeRodada([efeito2r]);
      expect(r1.efeitosRestantes.single.rodadasRestantes, 1);
      final r2 = GerenciadorDuracaoCombate.processarViradaDeRodada(
        r1.efeitosRestantes,
      );
      expect(r2.efeitosRestantes, isEmpty);
      expect(r2.efeitosExpirados.single.id, 'ef_2r');

      // Modo turno do conjurador (não decrementa no turno do inimigo)
      final tInimigo = GerenciadorDuracaoCombate.processarInicioTurno(
        [efeito2r],
        'g1',
        modo: ModoContagemRodada.turnoDoConjurador,
      );
      expect(tInimigo.efeitosRestantes.single.rodadasRestantes, 2);

      final tHeroi = GerenciadorDuracaoCombate.processarInicioTurno(
        tInimigo.efeitosRestantes,
        'heroi_1',
        modo: ModoContagemRodada.turnoDoConjurador,
      );
      expect(tHeroi.efeitosRestantes.single.rodadasRestantes, 1);
    });
  });
}
