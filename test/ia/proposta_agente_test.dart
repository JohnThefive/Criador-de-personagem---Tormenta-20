import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/features/ia/domain/entities/contexto_tatico.dart';
import 'package:t20_creator/features/ia/domain/entities/erro_agente.dart';
import 'package:t20_creator/features/ia/domain/entities/proposta_agente.dart';

void main() {
  group('PropostaAgente & ContextoTaticoTurno (Tarefa 1.1)', () {
    ContextoTaticoTurno criarContextoBase({
      int pvOrc = 20,
      int pmOrc = 6,
      Posicao2D posHeroi = const Posicao2D(1, 1),
      Set<Posicao2D> zonasHostis = const {},
      bool habilidadeEmRecarga = false,
    }) {
      return ContextoTaticoTurno(
        escopo: EscopoTatico.arenaSolo,
        rodada: 1,
        atorId: 'orc_1',
        acoesPadraoRestantes: 1,
        acoesMovimentoRestantes: 1,
        deslocamentoRestanteMetros: 9.0,
        mapa: GridMapa(
          largura: 10,
          altura: 8,
          terrenos: {const Posicao2D(3, 3): TipoTerreno.obstaculo},
        ),
        celulasZonaHostil: zonasHostis,
        combatentes: [
          CombatenteTaticoSnapshot(
            id: 'orc_1',
            nome: 'Orc Chefe',
            ehAliadoDoAtor: true,
            posicao: const Posicao2D(4, 1),
            pvAtual: pvOrc,
            pvMax: 20,
            pmAtual: pmOrc,
            pmMax: 6,
            defesa: 16,
            ataques: const [
              AtaqueTaticoCandidato(
                id: 'machado',
                nome: 'Machado de Batalha',
                bonusAtaque: 7,
                expressaoDano: '1d8+4',
              ),
            ],
            habilidades: [
              HabilidadeTaticaCandidata(
                id: 'grito_furia',
                nome: 'Grito de Fúria',
                custoPm: 2,
                emRecarga: habilidadeEmRecarga,
              ),
            ],
          ),
          CombatenteTaticoSnapshot(
            id: 'heroi_1',
            nome: 'Valeros',
            ehAliadoDoAtor: false,
            posicao: posHeroi,
            pvAtual: 25,
            pvMax: 25,
            defesa: 18,
          ),
        ],
      );
    }

    test('PropostaAgente valida exigência de rótulo IA, expiração e baseStateHash', () {
      final t0 = DateTime.utc(2026, 11, 30, 15, 0, 0);
      final ctx = criarContextoBase();
      final hashInicial = ctx.calcularStateHash();

      final propostaTatica = PropostaAgente<PlanoTaticoTurno>(
        id: 'prop_1',
        agente: TipoAgente.tatico,
        conteudo: const PlanoTaticoTurno(
          atorId: 'orc_1',
          atorNome: 'Orc Chefe',
          opcoes: [],
          tempoCalculoMs: 4,
        ),
        baseStateHash: hashInicial,
        origem: OrigemProposta.heuristica,
        geradaEm: t0,
        validade: const Duration(minutes: 2),
      );

      final propostaMentor = PropostaAgente<String>(
        id: 'prop_2',
        agente: TipoAgente.mentor,
        conteudo: 'Ataque Poderoso',
        baseStateHash: 'ficha_abc',
        origem: OrigemProposta.ia,
        geradaEm: t0,
      );

      // Invariante I8: somente OrigemProposta.ia exige rótulo "Gerado por IA"
      expect(propostaTatica.exigeRotuloIa, isFalse);
      expect(propostaMentor.exigeRotuloIa, isTrue);

      // Mesma fotografia dentro do prazo -> válida
      expect(
        propostaTatica.estaObsoleta(
          hashInicial,
          agora: t0.add(const Duration(seconds: 30)),
        ),
        isFalse,
      );

      // Expirou pelo relógio -> obsoleta
      expect(
        propostaTatica.estaObsoleta(
          hashInicial,
          agora: t0.add(const Duration(minutes: 3)),
        ),
        isTrue,
      );

      // Mudou o tabuleiro (herói moveu) -> baseStateHash diverge -> obsoleta
      final ctxAlterado = criarContextoBase(posHeroi: const Posicao2D(2, 1));
      expect(ctxAlterado.calcularStateHash(), isNot(equals(hashInicial)));
      expect(
        propostaTatica.estaObsoleta(
          ctxAlterado.calcularStateHash(),
          agora: t0.add(const Duration(seconds: 5)),
        ),
        isTrue,
      );
    });

    test('ContextoTaticoTurno.calcularStateHash é determinístico e sensível a PV, PM, recarga e zona hostil', () {
      final a = criarContextoBase();
      final b = criarContextoBase();
      expect(a.calcularStateHash(), equals(b.calcularStateHash()));

      expect(
        criarContextoBase(pvOrc: 15).calcularStateHash(),
        isNot(equals(a.calcularStateHash())),
      );
      expect(
        criarContextoBase(pmOrc: 2).calcularStateHash(),
        isNot(equals(a.calcularStateHash())),
      );
      expect(
        criarContextoBase(habilidadeEmRecarga: true).calcularStateHash(),
        isNot(equals(a.calcularStateHash())),
      );
      expect(
        criarContextoBase(
          zonasHostis: {const Posicao2D(2, 2)},
        ).calcularStateHash(),
        isNot(equals(a.calcularStateHash())),
      );
    });

    test('ErroAgente preserva metadados tipados de falha', () {
      const erro = ErroAgente(
        tipo: TipoErroAgente.semConsentimento,
        mensagemUsuario: 'Ative o consentimento para usar sugestões por IA.',
        tentavelNovamente: false,
      );
      expect(erro.tipo, TipoErroAgente.semConsentimento);
      expect(erro.toString(), contains('semConsentimento'));
    });
  });
}
