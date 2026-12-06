import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/efeito_ativo_combate.dart';
import 'package:t20_creator/domain/entities/magia/magia.dart';
import 'package:t20_creator/domain/services/combate_services/resolver_magia_service.dart';

Magia _bolaDeFogo() => const Magia(
      id: 'bola_de_fogo',
      nome: 'Bola de Fogo',
      tipo: 'arcana',
      circulo: 2,
      escola: 'evocacao',
      execucao: ExecucaoMagia(tipo: 'padrao'),
      alcance: AlcanceMagia(tipo: 'medio'),
      efeito: EfeitoMagia(tipo: 'area', formaArea: 'esfera', tamanhoMetros: 6.0),
      duracao: DuracaoMagia(tipo: 'instantanea'),
      descricao: 'Explosão flamejante (valores ilustrativos — CONFIRMAR NO LIVRO).',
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
          id: 'bf_dobrar',
          descricao: 'Dobra o dano total (teste de ordem)',
          custoAdicionalPM: 3,
          maxAplicacoes: 1,
          operacoes: [
            OperacaoAprimoramento(
              tipo: TipoOperacaoAprimoramento.multiplicarTotal,
              valorNumerico: 2.0,
            ),
          ],
        ),
      ],
    );

Magia _armaduraArcana() => const Magia(
      id: 'armadura_arcana',
      nome: 'Armadura Arcana',
      tipo: 'arcana',
      circulo: 1,
      escola: 'abjuracao',
      execucao: ExecucaoMagia(tipo: 'padrao'),
      alcance: AlcanceMagia(tipo: 'pessoal'),
      efeito: EfeitoMagia(tipo: 'alvo'),
      duracao: DuracaoMagia(tipo: 'cena'),
      descricao: '+5 Defesa (CONFIRMAR NO LIVRO).',
      modoAlvoPadrao: ModoAlvoMagia.pessoal,
      modificadoresBase: [
        ModificadorStatEfeito(alvo: AlvoStatEfeito.defesa, valor: 5),
      ],
      aprimoramentos: [
        AprimoramentoMagia(
          id: 'aa_mais_defesa',
          descricao: '+2 na Defesa',
          custoAdicionalPM: 2,
          maxAplicacoes: 3,
          operacoes: [
            OperacaoAprimoramento(
              tipo: TipoOperacaoAprimoramento.adicionarModificador,
              modificador: ModificadorStatEfeito(
                alvo: AlvoStatEfeito.defesa,
                valor: 2,
              ),
            ),
          ],
        ),
        AprimoramentoMagia(
          id: 'aa_duracao_dia',
          descricao: 'Muda duração para dia',
          custoAdicionalPM: 2,
          maxAplicacoes: 1,
          incompativeisIds: ['aa_reacao'],
          operacoes: [
            OperacaoAprimoramento(
              tipo: TipoOperacaoAprimoramento.substituirDuracao,
              valorTexto: 'dia',
            ),
          ],
        ),
        AprimoramentoMagia(
          id: 'aa_reacao',
          descricao: 'Muda execução para reação e duração para 1 turno',
          custoAdicionalPM: 1,
          maxAplicacoes: 1,
          incompativeisIds: ['aa_duracao_dia'],
          operacoes: [
            OperacaoAprimoramento(
              tipo: TipoOperacaoAprimoramento.substituirExecucao,
              valorTexto: 'reacao',
            ),
            OperacaoAprimoramento(
              tipo: TipoOperacaoAprimoramento.substituirDuracao,
              valorTexto: '1 rodada',
            ),
          ],
        ),
      ],
    );

void main() {
  group('Etapa 3.2 — Resolução de conjuração com aprimoramentos', () {
    test('Bola de Fogo com +2d6 aplicado 2x resolve 6d6 -> 10d6, custo 7 PM e gera prévia ▲ e log', () {
      final res = ResolverMagiaService.resolver(
        magia: _bolaDeFogo(),
        aprimoramentosSelecionados: const {'bf_mais_dano': 2},
        conjurador: const ContextoConjurador(
          conjuradorId: 'mago_1',
          conjuradorNome: 'Talude',
          pmAtual: 15,
          nivelPersonagem: 8,
        ),
      );

      expect(res.valido, isTrue);
      expect(res.conjuracao.custoPmBase, 3);
      expect(res.conjuracao.custoPmTotal, 7);
      expect(res.conjuracao.formulaResultado, '10d6');
      expect(
        res.conjuracao.diffsVsBase.map((d) => d.textoFormatado),
        contains('▲ Dano: 6d6 → 10d6'),
      );
      final log = res.conjuracao.resumoLog('Talude');
      expect(log, contains('Bola de Fogo'));
      expect(log, contains('+2d6 de dano (2x)'));
      expect(log, contains('7 PM'));
    });

    test('Armadura Arcana aprimorada gera snapshot congelado no EfeitoAtivoCombate', () {
      final res = ResolverMagiaService.resolver(
        magia: _armaduraArcana(),
        aprimoramentosSelecionados: const {
          'aa_mais_defesa': 1,
          'aa_duracao_dia': 1,
        },
        conjurador: const ContextoConjurador(
          conjuradorId: 'mago_1',
          pmAtual: 10,
          nivelPersonagem: 6,
        ),
      );

      expect(res.valido, isTrue);
      expect(res.conjuracao.custoPmTotal, 5); // 1 base + 2 + 2
      expect(res.conjuracao.duracao, 'dia');
      expect(
        res.conjuracao.diffsVsBase.map((d) => d.textoFormatado),
        containsAll(['▲ Duração: cena → dia', '▲ defesa: +5 → +7']),
      );

      final efeito = res.conjuracao.criarEfeitoAtivo(
        id: 'ef_1',
        alvoId: 'mago_1',
      );
      expect(efeito.conjuracaoSnapshot, equals(res.conjuracao));
      expect(
        efeito.modificadores.fold<int>(0, (s, m) => s + m.valor),
        7,
      );
    });

    test('Bloqueia confirmação quando PM insuficiente ou acima do limite de PM por magia', () {
      // PM insuficiente (tem 4, precisa de 7)
      final semPm = ResolverMagiaService.resolver(
        magia: _bolaDeFogo(),
        aprimoramentosSelecionados: const {'bf_mais_dano': 2},
        conjurador: const ContextoConjurador(
          conjuradorId: 'mago_1',
          pmAtual: 4,
          nivelPersonagem: 10,
        ),
      );
      expect(semPm.valido, isFalse);
      expect(
        semPm.motivosBloqueioConfirmacao.any((m) => m.contains('PM insuficiente')),
        isTrue,
      );

      // Acima do limite de PM por magia (nível 5, precisa de 7)
      final acimaLimite = ResolverMagiaService.resolver(
        magia: _bolaDeFogo(),
        aprimoramentosSelecionados: const {'bf_mais_dano': 2},
        conjurador: const ContextoConjurador(
          conjuradorId: 'mago_1',
          pmAtual: 20,
          nivelPersonagem: 5,
        ),
      );
      expect(acimaLimite.valido, isFalse);
      expect(
        acimaLimite.motivosBloqueioConfirmacao
            .any((m) => m.contains('limite de PM')),
        isTrue,
      );
    });

    test('Dois aprimoramentos incompatíveis não podem ser marcados ao mesmo tempo', () {
      final res = ResolverMagiaService.resolver(
        magia: _armaduraArcana(),
        aprimoramentosSelecionados: const {
          'aa_duracao_dia': 1,
          'aa_reacao': 1,
        },
        conjurador: const ContextoConjurador(
          conjuradorId: 'mago_1',
          pmAtual: 20,
          nivelPersonagem: 10,
        ),
      );
      expect(res.valido, isFalse);
      expect(
        res.motivosBloqueioConfirmacao.any((m) => m.contains('incompatíveis')),
        isTrue,
      );
      expect(res.bloqueiosPorAprimoramento['aa_reacao'], contains('Incompatível'));
    });

    test('Ordem explícita: Fase 2 (soma) executa antes da Fase 3 (multiplicação)', () {
      // Mesmo passando bf_dobrar antes de bf_mais_dano, soma (6+2=8) acontece antes de dobrar (8*2=16d6)
      final res = ResolverMagiaService.resolver(
        magia: _bolaDeFogo(),
        aprimoramentosSelecionados: const {
          'bf_dobrar': 1,
          'bf_mais_dano': 1,
        },
        conjurador: const ContextoConjurador(
          conjuradorId: 'mago_1',
          pmAtual: 20,
          nivelPersonagem: 10,
        ),
      );
      expect(res.valido, isTrue);
      expect(res.conjuracao.formulaResultado, '16d6');
    });
  });
}
