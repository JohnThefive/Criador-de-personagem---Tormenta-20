import 'dart:collection';
import 'dart:math';

import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/combate/tipo_acao.dart';
import 'package:t20_creator/domain/entities/habilidades/modelos_habilidade_duracao.dart';
import 'package:t20_creator/domain/services/habilidades_services/geometria_grid.dart';
import 'package:t20_creator/domain/services/habilidades_services/pm_service.dart';

import '../entities/contexto_tatico.dart';
import '../entities/proposta_agente.dart';
import '../ports/tatico_port.dart';

/// Planner tático 100% determinístico e offline (ADR-005 — Fase A do Agente Tático).
///
/// Reutiliza [GeometriaGrid] (alcances, linha de efeito e áreas) e [PMService]
/// (validação de custos de PM) para enumerar apenas ações legais, pontuá-las por
/// utilidade esperada e devolver o top-3 em uma [PropostaAgente] sem nunca escrever estado.
class TaticoPlanner implements TaticoPort {
  final GeometriaGrid _geometria;
  final PMService _pmService;

  const TaticoPlanner({
    GeometriaGrid geometria = const GeometriaGrid(),
    PMService pmService = const PMService(),
  }) : _geometria = geometria,
       _pmService = pmService;

  static final RegExp _regexDados = RegExp(
    r'(\d+)[dD](\d+)(?:\s*([+-])\s*(\d+))?',
  );

  @override
  PropostaAgente<PlanoTaticoTurno> sugerirPlanoTurno(
    ContextoTaticoTurno contexto, {
    DateTime? agora,
  }) {
    final sw = Stopwatch()..start();
    final instante = agora ?? DateTime.now();
    final baseHash = contexto.calcularStateHash();
    final ator = contexto.ator;

    if (ator == null || !ator.estaAtivo) {
      sw.stop();
      return PropostaAgente<PlanoTaticoTurno>(
        id: 'tatico_${baseHash}_${instante.microsecondsSinceEpoch}',
        agente: TipoAgente.tatico,
        conteudo: PlanoTaticoTurno(
          atorId: contexto.atorId,
          atorNome: ator?.nome ?? contexto.atorId,
          opcoes: const [
            AcaoTaticaSugerida(
              id: 'encerrar_inativo',
              titulo: 'Encerrar turno',
              explicacao: 'O combatente não está ativo para realizar ações.',
              pontuacao: 0.0,
              passos: [
                PassoAcaoTatica(
                  tipo: TipoPassoTatico.encerrarTurno,
                  descricaoCurta: 'Passar turno',
                ),
              ],
            ),
          ],
          tempoCalculoMs: sw.elapsedMilliseconds,
        ),
        baseStateHash: baseHash,
        origem: OrigemProposta.heuristica,
        avisos: const [
          AvisoValidacao(
            codigo: 'ATOR_INATIVO',
            mensagem: 'Combatente atual não está ativo no mapa.',
            severidade: SeveridadeAvisoValidacao.atencao,
          ),
        ],
        geradaEm: instante,
      );
    }

    final inimigos = contexto.combatentes
        .where((c) => !c.ehAliadoDoAtor && c.estaAtivo)
        .toList(growable: false);
    final aliados = contexto.combatentes
        .where((c) => c.ehAliadoDoAtor && c.id != ator.id && c.estaAtivo)
        .toList(growable: false);

    final barreiras = _geometria.construirBarreirasObstaculos(contexto.mapa);
    final condsAtorLower = ator.condicoesAtivas
        .map((c) => c.toLowerCase().trim())
        .toSet();
    final estaCaido =
        condsAtorLower.contains('caido') || condsAtorLower.contains('caído');
    final estaAgarrado = condsAtorLower.contains('agarrado');
    final estaImovel =
        estaAgarrado ||
        condsAtorLower.contains('imovel') ||
        condsAtorLower.contains('imóvel') ||
        condsAtorLower.contains('paralisado');

    final podeMover =
        !estaImovel &&
        (contexto.acoesMovimentoRestantes > 0 ||
            contexto.acoesPadraoRestantes > 0) &&
        contexto.deslocamentoRestanteMetros > 0;
    final alcancaveis = podeMover
        ? _calcularAlcancaveis(
            contexto: contexto,
            ator: ator,
            deslocamentoMax: contexto.deslocamentoRestanteMetros,
          )
        : const <Posicao2D, double>{};

    final candidatos = <AcaoTaticaSugerida>[];
    final avisos = <AvisoValidacao>[];

    if (inimigos.isEmpty) {
      candidatos.add(
        const AcaoTaticaSugerida(
          id: 'encerrar_sem_inimigos',
          titulo: 'Encerrar turno',
          explicacao: 'Não há alvos hostis ativos no campo de batalha.',
          pontuacao: 1.0,
          passos: [
            PassoAcaoTatica(
              tipo: TipoPassoTatico.encerrarTurno,
              descricaoCurta: 'Passar turno',
            ),
          ],
        ),
      );
    } else {
      // 1. Ataques (estacionário e mover + atacar)
      _enumerarAtaques(
        contexto: contexto,
        ator: ator,
        inimigos: inimigos,
        aliados: aliados,
        barreiras: barreiras,
        alcancaveis: alcancaveis,
        destino: candidatos,
      );

      // 2. Habilidades especiais (com validação via PMService e GeometriaGrid) e recargas
      _enumerarHabilidades(
        contexto: contexto,
        ator: ator,
        inimigos: inimigos,
        aliados: aliados,
        barreiras: barreiras,
        destino: candidatos,
      );

      // 3. Manobras situacionais (Levantar, Soltar, Fintar, Investida)
      _enumerarManobras(
        contexto: contexto,
        ator: ator,
        inimigos: inimigos,
        barreiras: barreiras,
        estaCaido: estaCaido,
        estaAgarrado: estaAgarrado,
        destino: candidatos,
      );

      // 4. Reposicionamento tático (aproximação quando fora de alcance ou fuga de área persistente)
      _enumerarMovimentosTaticos(
        contexto: contexto,
        ator: ator,
        inimigos: inimigos,
        aliados: aliados,
        alcancaveis: alcancaveis,
        destino: candidatos,
      );
    }

    if (candidatos.isEmpty) {
      candidatos.add(
        const AcaoTaticaSugerida(
          id: 'encerrar_sem_acoes',
          titulo: 'Encerrar turno',
          explicacao:
              'Sem ações ou recursos disponíveis para novas jogadas neste turno.',
          pontuacao: 0.0,
          passos: [
            PassoAcaoTatica(
              tipo: TipoPassoTatico.encerrarTurno,
              descricaoCurta: 'Passar turno',
            ),
          ],
        ),
      );
    }

    candidatos.sort((a, b) {
      final cmpScore = b.pontuacao.compareTo(a.pontuacao);
      if (cmpScore != 0) return cmpScore;
      final cmpDano = b.danoEsperado.compareTo(a.danoEsperado);
      if (cmpDano != 0) return cmpDano;
      final cmpPm = a.custoPmTotal.compareTo(b.custoPmTotal);
      if (cmpPm != 0) return cmpPm;
      return a.id.compareTo(b.id);
    });

    final top3 = _selecionarTop3Diversificado(candidatos);
    if (contexto.celulasZonaHostil.contains(ator.posicao)) {
      avisos.add(
        const AvisoValidacao(
          codigo: 'EM_AREA_HOSTIL',
          mensagem:
              'Combatente está dentro de uma área persistente hostil; o planner priorizou sair dela.',
        ),
      );
    }
    if (estaCaido) {
      avisos.add(
        const AvisoValidacao(
          codigo: 'CONDICAO_CAIDO',
          mensagem:
              'Você está Caído (-5 ataque corpo a corpo e -5 Defesa corpo a corpo). Considere gastar Ação de Movimento para Levantar-se.',
          severidade: SeveridadeAvisoValidacao.atencao,
        ),
      );
    }
    if (estaAgarrado) {
      avisos.add(
        const AvisoValidacao(
          codigo: 'CONDICAO_AGARRADO',
          mensagem:
              'Você está Agarrado (deslocamento 0, -2 ataque). Use Ação Padrão para se soltar antes de reposicionar.',
          severidade: SeveridadeAvisoValidacao.atencao,
        ),
      );
    }
    if (ator.pmReservaReacaoSugerido > 0 &&
        ator.reacoesDefensivasResumo.isNotEmpty) {
      final listaReacoes = ator.reacoesDefensivasResumo.take(2).join(' / ');
      avisos.add(
        AvisoValidacao(
          codigo: 'RESERVA_PM_REACAO',
          mensagem:
              'Dica defensiva: guarde ao menos ${ator.pmReservaReacaoSugerido} PM para reagir no turno inimigo ($listaReacoes).',
        ),
      );
    }

    sw.stop();
    return PropostaAgente<PlanoTaticoTurno>(
      id: 'tatico_${baseHash}_${instante.microsecondsSinceEpoch}',
      agente: TipoAgente.tatico,
      conteudo: PlanoTaticoTurno(
        atorId: ator.id,
        atorNome: ator.nome,
        opcoes: List.unmodifiable(top3),
        tempoCalculoMs: sw.elapsedMilliseconds,
      ),
      baseStateHash: baseHash,
      origem: OrigemProposta.heuristica,
      avisos: List.unmodifiable(avisos),
      geradaEm: instante,
    );
  }

  // ===========================================================================
  // 1. ENUMERAÇÃO DE ATAQUES (ESTACIONÁRIO E MOVER + ATACAR)
  // ===========================================================================

  void _enumerarAtaques({
    required ContextoTaticoTurno contexto,
    required CombatenteTaticoSnapshot ator,
    required List<CombatenteTaticoSnapshot> inimigos,
    required List<CombatenteTaticoSnapshot> aliados,
    required List<Barreira> barreiras,
    required Map<Posicao2D, double> alcancaveis,
    required List<AcaoTaticaSugerida> destino,
  }) {
    for (final ataque in ator.ataques) {
      if (!_temAcaoPara(contexto, ataque.acao)) continue;
      if (!_validarCustoPm(ator, ataque.custoPm, ataque.id, ataque.nome)) {
        continue;
      }

      final podeCombinarComMovimento =
          ataque.acao != TipoAcao.completa &&
          contexto.acoesMovimentoRestantes > 0 &&
          contexto.acoesPadraoRestantes > 0 &&
          alcancaveis.isNotEmpty;

      for (final alvo in inimigos) {
        // 1a. Avalia atacar da posição atual
        if (_ataqueAlcanza(
          origem: ator.posicao,
          tamanhoOrigem: ator.tamanhoQuadrados,
          alvo: alvo,
          ataque: ataque,
          barreiras: barreiras,
        )) {
          destino.add(
            _construirCandidatoAtaque(
              contexto: contexto,
              ator: ator,
              alvo: alvo,
              ataque: ataque,
              posicaoFinal: ator.posicao,
              custoMovimento: null,
              aliados: aliados,
              inimigos: inimigos,
            ),
          );
        }

        // 1b. Avalia mover + atacar a partir da melhor célula alcançável
        if (podeCombinarComMovimento) {
          Posicao2D? melhorPos;
          double melhorScorePos = -1e9;
          double melhorCusto = 0.0;

          for (final entry in alcancaveis.entries) {
            final pos = entry.key;
            if (pos == ator.posicao) continue;
            if (!_ataqueAlcanza(
              origem: pos,
              tamanhoOrigem: ator.tamanhoQuadrados,
              alvo: alvo,
              ataque: ataque,
              barreiras: barreiras,
            )) {
              continue;
            }
            final scorePos = _pontuarPosicao(
              pos: pos,
              ator: ator,
              alvoPrincipal: alvo,
              ehCorpoACorpo: ataque.ehCorpoACorpo,
              aliados: aliados,
              inimigos: inimigos,
              contexto: contexto,
            ) - (entry.value * 0.15);

            if (scorePos > melhorScorePos) {
              melhorScorePos = scorePos;
              melhorPos = pos;
              melhorCusto = entry.value;
            }
          }

          if (melhorPos != null) {
            destino.add(
              _construirCandidatoAtaque(
                contexto: contexto,
                ator: ator,
                alvo: alvo,
                ataque: ataque,
                posicaoFinal: melhorPos,
                custoMovimento: melhorCusto,
                aliados: aliados,
                inimigos: inimigos,
              ),
            );
          }
        }
      }
    }
  }

  AcaoTaticaSugerida _construirCandidatoAtaque({
    required ContextoTaticoTurno contexto,
    required CombatenteTaticoSnapshot ator,
    required CombatenteTaticoSnapshot alvo,
    required AtaqueTaticoCandidato ataque,
    required Posicao2D posicaoFinal,
    required double? custoMovimento,
    required List<CombatenteTaticoSnapshot> aliados,
    required List<CombatenteTaticoSnapshot> inimigos,
  }) {
    final flanqueando =
        ataque.ehCorpoACorpo &&
        _estaFlanqueando(posicaoFinal, alvo.posicao, aliados);
    final modAtaque = ataque.bonusAtaque + (flanqueando ? 2 : 0);
    final eval = _avaliarAtaqueMatematico(
      expressaoDano: ataque.expressaoDano,
      bonusDanoFixo: ataque.bonusDanoFixo,
      modAtaque: modAtaque,
      defesaAlvo: alvo.defesa,
      margemAmeaca: ataque.margemAmeaca,
      multiplicadorCritico: ataque.multiplicadorCritico,
    );

    final tags = <String>[];
    double bonusTatico = 0.0;

    if (flanqueando) {
      bonusTatico += 4.5;
      tags.add('Flanco (+2 Atq)');
    }

    // Foco em alvo ferido / finalização
    if (eval.danoEsperado >= alvo.pvAtual) {
      bonusTatico += 8.0;
      tags.add('Alta chance de derrubar');
    } else if (alvo.razaoPv <= 0.5) {
      bonusTatico += 4.0 * (1.0 - alvo.razaoPv);
      tags.add('Alvo ferido');
    }

    // Vantagem/risco posicional
    final bonusPos = _pontuarPosicao(
      pos: posicaoFinal,
      ator: ator,
      alvoPrincipal: alvo,
      ehCorpoACorpo: ataque.ehCorpoACorpo,
      aliados: aliados,
      inimigos: inimigos,
      contexto: contexto,
      tagsOut: tags,
    );
    bonusTatico += bonusPos;

    // Penalidade por custo de PM (conservação de recursos + reserva para reação defensiva)
    final quebraReservaReacao =
        ator.pmReservaReacaoSugerido > 0 &&
        ataque.custoPm > 0 &&
        (ator.pmAtual - ataque.custoPm) < ator.pmReservaReacaoSugerido;
    if (quebraReservaReacao) {
      tags.add('Consome PM de reação');
    } else if (ataque.custoPm > 0 && ataque.bonusAtaquePoder > 0) {
      tags.add('Poder (+${ataque.bonusAtaquePoder} Atq)');
    } else if (ataque.ehAtaqueAdicional) {
      tags.add('Ataque Adicional');
    }
    final penalidadePm =
        (ataque.custoPm * 1.4) + (quebraReservaReacao ? 2.8 : 0.0);
    final pontuacao =
        (eval.danoEsperado * 2.2) +
        (eval.probAcerto * 6.0) +
        bonusTatico -
        penalidadePm;

    final passos = <PassoAcaoTatica>[];
    if (custoMovimento != null && posicaoFinal != ator.posicao) {
      passos.add(
        PassoAcaoTatica(
          tipo: TipoPassoTatico.mover,
          destinoMovimento: posicaoFinal,
          custoMovimentoMetros: custoMovimento,
          descricaoCurta:
              'Mover para (${posicaoFinal.x}, ${posicaoFinal.y}) [${custoMovimento.toStringAsFixed(1)}m]',
        ),
      );
    }
    passos.add(
      PassoAcaoTatica(
        tipo: TipoPassoTatico.atacar,
        alvoId: alvo.id,
        alvosAfetadosIds: [alvo.id],
        ataqueId: ataque.id,
        armaKeyBase: ataque.armaKeyBase,
        bonusAtaqueExtra: ataque.bonusAtaquePoder,
        bonusDanoExtra: ataque.bonusDanoPoder,
        ehAtaqueAdicional: ataque.ehAtaqueAdicional,
        custoPm: ataque.custoPm,
        descricaoCurta: 'Atacar ${alvo.nome} com ${ataque.nome}',
      ),
    );

    final pctAcerto = (eval.probAcerto * 100).round();
    final titulo = passos.length > 1
        ? 'Mover e atacar ${alvo.nome} (${ataque.nome})'
        : 'Atacar ${alvo.nome} com ${ataque.nome}';
    final detalhesTags = tags.isEmpty ? '' : ' • ${tags.join(", ")}';
    final pmTexto = ataque.custoPm > 0 ? ' • ${ataque.custoPm} PM' : '';

    return AcaoTaticaSugerida(
      id: 'atq_${ataque.id}_${alvo.id}_${posicaoFinal.x}_${posicaoFinal.y}',
      titulo: titulo,
      explicacao:
          '$pctAcerto% de acerto, dano médio esperado ${eval.danoEsperado.toStringAsFixed(1)}$pmTexto$detalhesTags.',
      pontuacao: pontuacao,
      danoEsperado: eval.danoEsperado,
      chanceAcerto: eval.probAcerto,
      custoPmTotal: ataque.custoPm,
      passos: List.unmodifiable(passos),
      tagsVantagem: List.unmodifiable(tags),
    );
  }

  // ===========================================================================
  // 2. ENUMERAÇÃO DE HABILIDADES (PMService + GeometriaGrid) E RECARGAS
  // ===========================================================================

  void _enumerarHabilidades({
    required ContextoTaticoTurno contexto,
    required CombatenteTaticoSnapshot ator,
    required List<CombatenteTaticoSnapshot> inimigos,
    required List<CombatenteTaticoSnapshot> aliados,
    required List<Barreira> barreiras,
    required List<AcaoTaticaSugerida> destino,
  }) {
    for (final hab in ator.habilidades) {
      // Habilidade em recarga: nunca pode ser usada; sugere recarregar se houver ação compatível
      if (hab.emRecarga) {
        final acaoRec = hab.acaoRecarga;
        if (acaoRec != null && _temAcaoPara(contexto, acaoRec)) {
          final danoBase = _mediaExpressaoDados(hab.expressaoDanoOuCura ?? '2d6');
          destino.add(
            AcaoTaticaSugerida(
              id: 'rec_${hab.id}',
              titulo: 'Recarregar ${hab.nome}',
              explicacao:
                  'Habilidade em recarga; gastar ação de ${acaoRec.label} prepara ${hab.nome} para o próximo turno.',
              pontuacao: 5.5 + (danoBase * 0.4),
              custoPmTotal: 0,
              passos: [
                PassoAcaoTatica(
                  tipo: TipoPassoTatico.recarregarHabilidade,
                  habilidadeId: hab.id,
                  descricaoCurta: 'Recarregar ${hab.nome} (${acaoRec.label})',
                ),
              ],
              tagsVantagem: const ['Recarga tática'],
            ),
          );
        }
        continue;
      }

      if (!_temAcaoPara(contexto, hab.acao)) continue;
      if (!_validarCustoPm(ator, hab.custoPm, hab.id, hab.nome)) continue;

      // 2.0. Buff de Cena/Dia ainda não ativo (evita sugerir buff duplicado)
      if (hab.ehBuff) {
        if (hab.jaAtiva) continue;
        final bonusInicio = contexto.rodada <= 2 ? 12.0 : 6.0;
        final bonusDefesaBaixa = ator.razaoPv < 0.7 ? 3.0 : 0.0;
        final score = bonusInicio + bonusDefesaBaixa - (hab.custoPm * 1.2);
        destino.add(
          AcaoTaticaSugerida(
            id: 'hab_buff_${hab.id}',
            titulo: 'Ativar ${hab.nome} (Buff)',
            explicacao:
                'Buff ainda não ativo neste combate (${hab.custoPm} PM). Excelente para abrir a cena.',
            pontuacao: score,
            danoEsperado: 0.0,
            custoPmTotal: hab.custoPm,
            passos: [
              PassoAcaoTatica(
                tipo: TipoPassoTatico.usarHabilidade,
                habilidadeId: hab.id,
                magiaId: hab.magiaId,
                alvoId: ator.id,
                alvosAfetadosIds: [ator.id],
                custoPm: hab.custoPm,
                descricaoCurta: 'Ativar ${hab.nome} (${hab.custoPm} PM)',
              ),
            ],
            tagsVantagem: [
              'Buff de Cena/Dia',
              if (hab.custoPm > 0) '${hab.custoPm} PM',
            ],
          ),
        );
        continue;
      }

      final mediaEfeito = _mediaExpressaoDados(
        hab.expressaoDanoOuCura ?? (hab.ehCura ? '2d8+2' : '2d6'),
      );

      // 2a. Habilidade de cura em aliado/próprio ferido
      if (hab.ehCura) {
        final alvosCura = [ator, ...aliados].where((c) => c.estaFerido).toList();
        for (final aliado in alvosCura) {
          final dist = ator.posicao.distanciaMetrosAreas(
            aliado.posicao,
            tamanhoEsta: ator.tamanhoQuadrados,
            tamanhoOutra: aliado.tamanhoQuadrados,
          );
          if (!hab.ehAlcancePessoal && dist > hab.alcanceMetros + 1e-6) {
            continue;
          }
          if (hab.ehAlcancePessoal && aliado.id != ator.id) continue;
          final curaUtil = min(mediaEfeito, (aliado.pvMax - aliado.pvAtual).toDouble());
          final urgencia = (1.0 - aliado.razaoPv) * 14.0;
          final score = (curaUtil * 1.8) + urgencia - (hab.custoPm * 1.3);
          destino.add(
            AcaoTaticaSugerida(
              id: 'hab_cura_${hab.id}_${aliado.id}',
              titulo: 'Usar ${hab.nome} em ${aliado.nome}',
              explicacao:
                  'Recupera em média ${curaUtil.toStringAsFixed(1)} PV em ${aliado.nome} (${hab.custoPm} PM).',
              pontuacao: score,
              danoEsperado: 0.0,
              custoPmTotal: hab.custoPm,
              passos: [
                PassoAcaoTatica(
                  tipo: TipoPassoTatico.usarHabilidade,
                  habilidadeId: hab.id,
                  magiaId: hab.magiaId,
                  alvoId: aliado.id,
                  alvosAfetadosIds: [aliado.id],
                  custoPm: hab.custoPm,
                  descricaoCurta: 'Usar ${hab.nome} em ${aliado.nome}',
                ),
              ],
              tagsVantagem: const ['Suporte / Cura'],
            ),
          );
        }
        continue;
      }

      // 2b. Habilidade em área (usa GeometriaGrid.calcularAreaTaticaNoMapa)
      if (hab.ehEmArea) {
        for (final alvoAncora in inimigos) {
          final calc = _geometria.calcularAreaTaticaNoMapa(
            mapa: contexto.mapa,
            posLancador: ator.posicao,
            tipoArea: hab.tipoArea!,
            tamanhoMetros: hab.tamanhoAreaMetros!,
            pontoAlvo: hab.ehAlcancePessoal ? ator.posicao : alvoAncora.posicao,
            alcanceMaximoMetros: hab.alcanceMetros,
            ehAlcancePessoal: hab.ehAlcancePessoal,
          );
          if (!calc.origemDentroDoAlcance || !calc.origemTemLinhaDeEfeito) {
            continue;
          }

          final inimigosAtingidos = inimigos
              .where(
                (i) => i.posicao
                    .celulasOcupadas(i.tamanhoQuadrados)
                    .any(calc.celulasArea.contains),
              )
              .toList();
          if (inimigosAtingidos.isEmpty) continue;

          final aliadosAtingidos = aliados
              .where(
                (a) => a.posicao
                    .celulasOcupadas(a.tamanhoQuadrados)
                    .any(calc.celulasArea.contains),
              )
              .length;

          // Expectativa de dano considerando teste de resistência (metade no sucesso ~45%)
          final fatorResistencia = hab.cdResistencia != null ? 0.78 : 1.0;
          final danoTotalEsperado =
              inimigosAtingidos.length * mediaEfeito * fatorResistencia;
          final penalidadeFogoAmigo = aliadosAtingidos * mediaEfeito * 1.8;
          final score =
              (danoTotalEsperado * 2.1) -
              penalidadeFogoAmigo -
              (hab.custoPm * 1.5);

          final tags = <String>[
            'Área (${inimigosAtingidos.length} alvo${inimigosAtingidos.length > 1 ? "s" : ""})',
            if (aliadosAtingidos > 0) 'Atenção: $aliadosAtingidos aliado(s) na área',
          ];

          destino.add(
            AcaoTaticaSugerida(
              id: 'hab_area_${hab.id}_${alvoAncora.id}',
              titulo: 'Usar ${hab.nome} em área (${inimigosAtingidos.length} alvo${inimigosAtingidos.length > 1 ? "s" : ""})',
              explicacao:
                  'Atinge ${inimigosAtingidos.map((e) => e.nome).join(", ")} com dano esperado total ${danoTotalEsperado.toStringAsFixed(1)} (${hab.custoPm} PM).',
              pontuacao: score,
              danoEsperado: danoTotalEsperado,
              custoPmTotal: hab.custoPm,
              passos: [
                PassoAcaoTatica(
                  tipo: TipoPassoTatico.usarHabilidade,
                  habilidadeId: hab.id,
                  magiaId: hab.magiaId,
                  alvoId: alvoAncora.id,
                  alvosAfetadosIds: inimigosAtingidos.map((e) => e.id).toList(),
                  pontoArea: alvoAncora.posicao,
                  verticeArea: calc.centroVertice,
                  custoPm: hab.custoPm,
                  descricaoCurta:
                      'Usar ${hab.nome} (${hab.custoPm} PM) em ${inimigosAtingidos.length} alvo(s)',
                ),
              ],
              tagsVantagem: List.unmodifiable(tags),
            ),
          );
        }
        continue;
      }

      // 2c. Habilidade ofensiva de alvo único
      for (final alvo in inimigos) {
        final dist = ator.posicao.distanciaMetrosAreas(
          alvo.posicao,
          tamanhoEsta: ator.tamanhoQuadrados,
          tamanhoOutra: alvo.tamanhoQuadrados,
        );
        if (!hab.ehAlcancePessoal && dist > hab.alcanceMetros + 1e-6) {
          continue;
        }
        if (!hab.ehAlcancePessoal &&
            !_geometria.temLinhaDeEfeito(
              origem: ator.posicao,
              destinoCelula: alvo.posicao,
              barreiras: barreiras,
            )) {
          continue;
        }
        final fatorResistencia = hab.cdResistencia != null ? 0.78 : 1.0;
        final danoEsp = mediaEfeito * fatorResistencia;
        final bonusFerido = alvo.razaoPv <= 0.5 ? 3.5 : 0.0;
        final score = (danoEsp * 2.1) + bonusFerido - (hab.custoPm * 1.5);
        destino.add(
          AcaoTaticaSugerida(
            id: 'hab_alvo_${hab.id}_${alvo.id}',
            titulo: 'Usar ${hab.nome} em ${alvo.nome}',
            explicacao:
                'Dano esperado ${danoEsp.toStringAsFixed(1)} contra ${alvo.nome} (${hab.custoPm} PM).',
            pontuacao: score,
            danoEsperado: danoEsp,
            custoPmTotal: hab.custoPm,
            passos: [
              PassoAcaoTatica(
                tipo: TipoPassoTatico.usarHabilidade,
                habilidadeId: hab.id,
                magiaId: hab.magiaId,
                alvoId: alvo.id,
                alvosAfetadosIds: [alvo.id],
                custoPm: hab.custoPm,
                descricaoCurta: 'Usar ${hab.nome} em ${alvo.nome}',
              ),
            ],
            tagsVantagem: [
              if (hab.custoPm > 0) '${hab.custoPm} PM',
              if (alvo.razaoPv <= 0.5) 'Alvo ferido',
            ],
          ),
        );
      }
    }
  }

  // ===========================================================================
  // 3. MANOBRAS SITUACIONAIS (LEVANTAR, SOLTAR, FINTAR, INVESTIDA)
  // ===========================================================================

  void _enumerarManobras({
    required ContextoTaticoTurno contexto,
    required CombatenteTaticoSnapshot ator,
    required List<CombatenteTaticoSnapshot> inimigos,
    required List<Barreira> barreiras,
    required bool estaCaido,
    required bool estaAgarrado,
    required List<AcaoTaticaSugerida> destino,
  }) {
    if (estaCaido && contexto.acoesMovimentoRestantes > 0) {
      destino.add(
        const AcaoTaticaSugerida(
          id: 'manobra_levantar',
          titulo: 'Levantar-se (Ação de Movimento)',
          explicacao:
              'Remove a condição Caído (-5 ataque e -5 Defesa corpo a corpo) e libera a Ação Padrão.',
          pontuacao: 24.0,
          custoPmTotal: 0,
          passos: [
            PassoAcaoTatica(
              tipo: TipoPassoTatico.manobra,
              manobraTipo: 'levantar',
              descricaoCurta: 'Levantar-se (Ação de Movimento)',
            ),
          ],
          tagsVantagem: ['Remove penalidade Caído'],
        ),
      );
    }

    if (estaAgarrado && contexto.acoesPadraoRestantes > 0) {
      destino.add(
        const AcaoTaticaSugerida(
          id: 'manobra_soltar',
          titulo: 'Soltar-se de Agarrar (Ação Padrão)',
          explicacao:
              'Tenta escapar da condição Agarrado para recuperar deslocamento e eliminar -2 no ataque.',
          pontuacao: 22.0,
          custoPmTotal: 0,
          passos: [
            PassoAcaoTatica(
              tipo: TipoPassoTatico.manobra,
              manobraTipo: 'soltar',
              descricaoCurta: 'Soltar-se (Ação Padrão)',
            ),
          ],
          tagsVantagem: ['Escapa de Agarrado'],
        ),
      );
    }

    // Fintar: útil quando há alvo em alcance curto (9m) com Defesa alta e há Ação de Movimento livre
    if (!estaCaido &&
        !estaAgarrado &&
        contexto.acoesMovimentoRestantes > 0 &&
        contexto.acoesPadraoRestantes > 0 &&
        ator.ataques.isNotEmpty) {
      final melhorBonusAtq = ator.ataques
          .map((a) => a.bonusAtaque)
          .reduce(max);
      for (final alvo in inimigos) {
        final dist = ator.posicao.distanciaMetrosAreas(
          alvo.posicao,
          tamanhoEsta: ator.tamanhoQuadrados,
          tamanhoOutra: alvo.tamanhoQuadrados,
        );
        if (dist > 9.0 + 1e-6) continue;
        final jaDesprevenido = alvo.condicoesAtivas.any(
          (c) => c.toLowerCase().contains('desprevenido'),
        );
        if (jaDesprevenido) continue;
        // Só recomenda Fintar quando o alvo tem Defesa alta em relação ao ataque do herói
        if (alvo.defesa - melhorBonusAtq >= 12) {
          destino.add(
            AcaoTaticaSugerida(
              id: 'manobra_fintar_${alvo.id}',
              titulo: 'Fintar ${alvo.nome} (Ação de Movimento)',
              explicacao:
                  '${alvo.nome} tem Defesa alta (${alvo.defesa}). Fintar deixa o alvo Desprevenido (-2 Def) para seu próximo ataque.',
              pontuacao: 11.5,
              custoPmTotal: 0,
              passos: [
                PassoAcaoTatica(
                  tipo: TipoPassoTatico.manobra,
                  manobraTipo: 'fintar',
                  alvoId: alvo.id,
                  alvosAfetadosIds: [alvo.id],
                  descricaoCurta: 'Fintar ${alvo.nome} (-2 Def)',
                ),
              ],
              tagsVantagem: const ['Finta (-2 Def)', '0 PM'],
            ),
          );
        }
      }
    }

    // Investida (+2 Atq): quando o inimigo está além do alcance normal (deslocamento + 1.5m),
    // mas dentro de 2x deslocamento + 1.5m, e há ação completa (Padrão + Movimento)
    final ataqueMele = ator.ataques
        .where((a) => a.ehCorpoACorpo && a.custoPm == 0)
        .firstOrNull;
    final deslocamentoEfetivo = min(
      contexto.deslocamentoRestanteMetros,
      ator.deslocamentoMetros,
    );
    if (!estaCaido &&
        !estaAgarrado &&
        ataqueMele != null &&
        contexto.acoesPadraoRestantes > 0 &&
        contexto.acoesMovimentoRestantes > 0 &&
        deslocamentoEfetivo > 0) {
      final alcanceNormal = deslocamentoEfetivo + ataqueMele.alcanceMetros;
      final alcanceInvestida =
          (deslocamentoEfetivo * 2) + ataqueMele.alcanceMetros;
      for (final alvo in inimigos) {
        final dist = ator.posicao.distanciaMetrosAreas(
          alvo.posicao,
          tamanhoEsta: ator.tamanhoQuadrados,
          tamanhoOutra: alvo.tamanhoQuadrados,
        );
        if (dist > alcanceNormal + 1e-6 && dist <= alcanceInvestida + 1e-6) {
          // Investida em T20 exige linha reta sem obstáculos bloqueando o trajeto
          if (!_geometria.temLinhaDeEfeito(
            origem: ator.posicao,
            destinoCelula: alvo.posicao,
            barreiras: barreiras,
          )) {
            continue;
          }
          final eval = _avaliarAtaqueMatematico(
            expressaoDano: ataqueMele.expressaoDano,
            bonusDanoFixo: ataqueMele.bonusDanoFixo,
            modAtaque: ataqueMele.bonusAtaque + 2,
            defesaAlvo: alvo.defesa,
            margemAmeaca: ataqueMele.margemAmeaca,
            multiplicadorCritico: ataqueMele.multiplicadorCritico,
          );
          destino.add(
            AcaoTaticaSugerida(
              id: 'manobra_investida_${alvo.id}',
              titulo: 'Investida contra ${alvo.nome} (+2 Atq)',
              explicacao:
                  'Percorre até 2× deslocamento para atacar ${alvo.nome} com +2 no ataque (dano esperado ${eval.danoEsperado.toStringAsFixed(1)}, -2 Def até próximo turno).',
              pontuacao: (eval.danoEsperado * 2.0) + (eval.probAcerto * 5.0) + 2.0,
              danoEsperado: eval.danoEsperado,
              chanceAcerto: eval.probAcerto,
              custoPmTotal: 0,
              passos: [
                PassoAcaoTatica(
                  tipo: TipoPassoTatico.manobra,
                  manobraTipo: 'investida',
                  alvoId: alvo.id,
                  alvosAfetadosIds: [alvo.id],
                  ataqueId: ataqueMele.id,
                  armaKeyBase: ataqueMele.armaKeyBase,
                  descricaoCurta: 'Investida em ${alvo.nome} (+2 Atq)',
                ),
              ],
              tagsVantagem: const ['Investida (+2 Atq)', '2× Deslocamento'],
            ),
          );
        }
      }
    }
  }

  // ===========================================================================
  // 4. MOVIMENTOS TÁTICOS (APROXIMAÇÃO / FUGA DE ÁREA HOSTIL)
  // ===========================================================================

  void _enumerarMovimentosTaticos({
    required ContextoTaticoTurno contexto,
    required CombatenteTaticoSnapshot ator,
    required List<CombatenteTaticoSnapshot> inimigos,
    required List<CombatenteTaticoSnapshot> aliados,
    required Map<Posicao2D, double> alcancaveis,
    required List<AcaoTaticaSugerida> destino,
  }) {
    if (alcancaveis.isEmpty) return;

    // 3a. Se está dentro de uma área persistente hostil, sugere sair dela para célula segura
    if (contexto.celulasZonaHostil.contains(ator.posicao)) {
      Posicao2D? melhorFuga;
      double melhorScore = -1e9;
      double melhorCusto = 0.0;
      for (final entry in alcancaveis.entries) {
        final pos = entry.key;
        if (pos == ator.posicao) continue;
        if (_ocupaZonaHostil(pos, ator.tamanhoQuadrados, contexto.celulasZonaHostil)) {
          continue;
        }
        final score =
            16.0 +
            _pontuarPosicao(
              pos: pos,
              ator: ator,
              alvoPrincipal: inimigos.first,
              ehCorpoACorpo: true,
              aliados: aliados,
              inimigos: inimigos,
              contexto: contexto,
            ) -
            (entry.value * 0.2);
        if (score > melhorScore) {
          melhorScore = score;
          melhorFuga = pos;
          melhorCusto = entry.value;
        }
      }
      if (melhorFuga != null) {
        destino.add(
          AcaoTaticaSugerida(
            id: 'fugir_area_${melhorFuga.x}_${melhorFuga.y}',
            titulo: 'Sair da área hostil para (${melhorFuga.x}, ${melhorFuga.y})',
            explicacao:
                'Reposiciona-se fora da área persistente gastando ${melhorCusto.toStringAsFixed(1)}m de deslocamento.',
            pontuacao: melhorScore,
            passos: [
              PassoAcaoTatica(
                tipo: TipoPassoTatico.mover,
                destinoMovimento: melhorFuga,
                custoMovimentoMetros: melhorCusto,
                descricaoCurta:
                    'Sair da área hostil -> (${melhorFuga.x}, ${melhorFuga.y})',
              ),
            ],
            tagsVantagem: const ['Evita área hostil'],
          ),
        );
      }
    }

    // 3b. Aproximação do inimigo mais próximo (útil quando nenhum ataque está ao alcance)
    final alvoMaisProximo = _inimigoMaisProximo(ator, inimigos);
    final distAtual = ator.posicao.distanciaMetrosAreas(
      alvoMaisProximo.posicao,
      tamanhoEsta: ator.tamanhoQuadrados,
      tamanhoOutra: alvoMaisProximo.tamanhoQuadrados,
    );

    Posicao2D? melhorAprox;
    double menorDist = distAtual;
    double custoAprox = 0.0;
    double melhorScoreAprox = -1e9;

    for (final entry in alcancaveis.entries) {
      final pos = entry.key;
      if (pos == ator.posicao) continue;
      final dist = pos.distanciaMetrosAreas(
        alvoMaisProximo.posicao,
        tamanhoEsta: ator.tamanhoQuadrados,
        tamanhoOutra: alvoMaisProximo.tamanhoQuadrados,
      );
      if (dist >= distAtual) continue;

      final naZonaHostil = _ocupaZonaHostil(
        pos,
        ator.tamanhoQuadrados,
        contexto.celulasZonaHostil,
      );
      final score =
          ((distAtual - dist) * 1.4) +
          (_temCoberturaContra(pos, alvoMaisProximo.posicao, contexto.mapa)
              ? 3.0
              : 0.0) -
          (naZonaHostil ? 18.0 : 0.0);

      if (score > melhorScoreAprox ||
          (score == melhorScoreAprox && dist < menorDist)) {
        melhorScoreAprox = score;
        menorDist = dist;
        melhorAprox = pos;
        custoAprox = entry.value;
      }
    }

    if (melhorAprox != null) {
      final tags = <String>[
        'Aproximação',
        if (_temCoberturaContra(melhorAprox, alvoMaisProximo.posicao, contexto.mapa))
          'Cobertura (+5 DEF)',
      ];
      destino.add(
        AcaoTaticaSugerida(
          id: 'aprox_${alvoMaisProximo.id}_${melhorAprox.x}_${melhorAprox.y}',
          titulo:
              'Avançar em direção a ${alvoMaisProximo.nome} (${melhorAprox.x}, ${melhorAprox.y})',
          explicacao:
              'Reduz a distância de ${distAtual.toStringAsFixed(1)}m para ${menorDist.toStringAsFixed(1)}m (${custoAprox.toStringAsFixed(1)}m gastos).',
          pontuacao: max(1.0, melhorScoreAprox),
          passos: [
            PassoAcaoTatica(
              tipo: TipoPassoTatico.mover,
              destinoMovimento: melhorAprox,
              custoMovimentoMetros: custoAprox,
              descricaoCurta:
                  'Avançar para (${melhorAprox.x}, ${melhorAprox.y}) [${custoAprox.toStringAsFixed(1)}m]',
            ),
          ],
          tagsVantagem: List.unmodifiable(tags),
        ),
      );
    }
  }

  // ===========================================================================
  // AUXILIARES DETERMINÍSTICOS (PMService, Geometria, Dijkstra e Matemática T20)
  // ===========================================================================

  bool _temAcaoPara(ContextoTaticoTurno ctx, TipoAcao acao) {
    return switch (acao) {
      TipoAcao.padrao => ctx.acoesPadraoRestantes > 0,
      TipoAcao.movimento =>
        ctx.acoesMovimentoRestantes > 0 || ctx.acoesPadraoRestantes > 0,
      TipoAcao.completa =>
        ctx.acoesPadraoRestantes > 0 && ctx.acoesMovimentoRestantes > 0,
      TipoAcao.livre || TipoAcao.reacao => true,
    };
  }

  /// Delega a checagem de PM ao [PMService] oficial do domínio.
  bool _validarCustoPm(
    CombatenteTaticoSnapshot ator,
    int custoPm,
    String id,
    String nome,
  ) {
    if (custoPm <= 0) return true;
    final habilidade = Habilidade(
      id: id,
      nome: nome,
      tipo: TipoHabilidade.ativada,
      origem: OrigemHabilidade.outra,
      acao: TipoAcao.padrao,
      custo: CustoHabilidade(fixo: custoPm),
    );
    final estadoPm = EstadoPersonagemHabilidade(
      id: ator.id,
      nivelTotal: max(1, ator.nivelTotal),
      pmState: PMState(
        pmMaxBase: max(ator.pmMax, ator.pmAtual),
        pmAtual: ator.pmAtual,
      ),
    );
    return _pmService
        .validarCustosPreAtivacao(
          habilidade: habilidade,
          personagem: estadoPm,
        )
        .valido;
  }

  bool _ataqueAlcanza({
    required Posicao2D origem,
    required int tamanhoOrigem,
    required CombatenteTaticoSnapshot alvo,
    required AtaqueTaticoCandidato ataque,
    required List<Barreira> barreiras,
  }) {
    if (ataque.ehCorpoACorpo) {
      return origem.ehAdjacenteArea(
        alvo.posicao,
        tamanhoEsta: tamanhoOrigem,
        tamanhoOutra: alvo.tamanhoQuadrados,
      );
    }
    final dist = origem.distanciaMetrosAreas(
      alvo.posicao,
      tamanhoEsta: tamanhoOrigem,
      tamanhoOutra: alvo.tamanhoQuadrados,
    );
    if (dist > ataque.alcanceMetros + 1e-6) return false;
    return _geometria.temLinhaDeEfeito(
      origem: origem,
      destinoCelula: alvo.posicao,
      barreiras: barreiras,
    );
  }

  double _pontuarPosicao({
    required Posicao2D pos,
    required CombatenteTaticoSnapshot ator,
    required CombatenteTaticoSnapshot alvoPrincipal,
    required bool ehCorpoACorpo,
    required List<CombatenteTaticoSnapshot> aliados,
    required List<CombatenteTaticoSnapshot> inimigos,
    required ContextoTaticoTurno contexto,
    List<String>? tagsOut,
  }) {
    double score = 0.0;

    final emZonaHostil = _ocupaZonaHostil(
      pos,
      ator.tamanhoQuadrados,
      contexto.celulasZonaHostil,
    );
    if (emZonaHostil) {
      score -= 18.0;
      tagsOut?.add('Dentro de área hostil');
    } else if (_ocupaZonaHostil(
      ator.posicao,
      ator.tamanhoQuadrados,
      contexto.celulasZonaHostil,
    )) {
      score += 8.0;
      tagsOut?.add('Sai de área hostil');
    }

    if (_temCoberturaContra(pos, alvoPrincipal.posicao, contexto.mapa)) {
      score += 3.0;
      tagsOut?.add('Cobertura (+5 DEF)');
    }

    if (!ehCorpoACorpo) {
      final ameacaAdjacente = inimigos.any(
        (i) => pos.ehAdjacenteArea(
          i.posicao,
          tamanhoEsta: ator.tamanhoQuadrados,
          tamanhoOutra: i.tamanhoQuadrados,
        ),
      );
      if (ameacaAdjacente) {
        score -= 4.5;
      } else {
        final distMin = inimigos
            .map(
              (i) => pos.distanciaMetrosAreas(
                i.posicao,
                tamanhoEsta: ator.tamanhoQuadrados,
                tamanhoOutra: i.tamanhoQuadrados,
              ),
            )
            .reduce(min);
        if (distMin >= 6.0) {
          score += 2.5;
          tagsOut?.add('Distância segura');
        }
      }
    }

    return score;
  }

  bool _ocupaZonaHostil(
    Posicao2D pos,
    int tamanhoQuadrados,
    Set<Posicao2D> zonasHostis,
  ) {
    if (zonasHostis.isEmpty) return false;
    return pos.celulasOcupadas(tamanhoQuadrados).any(zonasHostis.contains);
  }

  bool _estaFlanqueando(
    Posicao2D atacante,
    Posicao2D defensor,
    List<CombatenteTaticoSnapshot> aliados,
  ) {
    if (!atacante.ehAdjacente(defensor)) return false;
    for (final aliado in aliados) {
      if (aliado.posicao.ehAdjacente(defensor) &&
          (atacante.x + aliado.posicao.x == 2 * defensor.x) &&
          (atacante.y + aliado.posicao.y == 2 * defensor.y)) {
        return true;
      }
    }
    return false;
  }

  bool _temCoberturaContra(
    Posicao2D pos,
    Posicao2D posInimigo,
    GridMapa mapa,
  ) {
    final distInimigo = pos.distanciaMetros(posInimigo);
    for (int dx = -1; dx <= 1; dx++) {
      for (int dy = -1; dy <= 1; dy++) {
        if (dx == 0 && dy == 0) continue;
        final vizinho = Posicao2D(pos.x + dx, pos.y + dy);
        if (mapa.obterTerreno(vizinho) == TipoTerreno.obstaculo &&
            vizinho.distanciaMetros(posInimigo) < distInimigo) {
          return true;
        }
      }
    }
    return false;
  }

  CombatenteTaticoSnapshot _inimigoMaisProximo(
    CombatenteTaticoSnapshot ator,
    List<CombatenteTaticoSnapshot> inimigos,
  ) {
    CombatenteTaticoSnapshot melhor = inimigos.first;
    double menor = ator.posicao.distanciaMetrosAreas(
      melhor.posicao,
      tamanhoEsta: ator.tamanhoQuadrados,
      tamanhoOutra: melhor.tamanhoQuadrados,
    );
    for (final i in inimigos.skip(1)) {
      final d = ator.posicao.distanciaMetrosAreas(
        i.posicao,
        tamanhoEsta: ator.tamanhoQuadrados,
        tamanhoOutra: i.tamanhoQuadrados,
      );
      if (d < menor) {
        menor = d;
        melhor = i;
      }
    }
    return melhor;
  }

  ({double probAcerto, double danoEsperado}) _avaliarAtaqueMatematico({
    required String expressaoDano,
    required int bonusDanoFixo,
    required int modAtaque,
    required int defesaAlvo,
    required int margemAmeaca,
    required int multiplicadorCritico,
  }) {
    final valorAlvo = defesaAlvo - modAtaque;
    int facesAcerto = 0;
    int facesCritico = 0;
    for (int d = 1; d <= 20; d++) {
      if (d == 1) continue;
      final acertou = d == 20 || d >= valorAlvo;
      if (acertou) {
        facesAcerto++;
        if (d >= margemAmeaca) {
          facesCritico++;
        }
      }
    }
    final pAcerto = facesAcerto / 20.0;
    final pCritico = facesCritico / 20.0;
    final pNormal = max(0.0, pAcerto - pCritico);

    final parsed = _parseDadosComBonus(expressaoDano);
    final modTotal = parsed.bonus + bonusDanoFixo;
    final mediaDados = parsed.qtd * ((parsed.faces + 1) / 2.0);
    final danoNormal = max(1.0, mediaDados + modTotal);
    final danoCritico = max(
      1.0,
      (parsed.qtd * multiplicadorCritico) * ((parsed.faces + 1) / 2.0) +
          modTotal,
    );
    final danoEsperado = (pNormal * danoNormal) + (pCritico * danoCritico);
    return (probAcerto: pAcerto, danoEsperado: danoEsperado);
  }

  ({int qtd, int faces, int bonus}) _parseDadosComBonus(String expr) {
    final m = _regexDados.firstMatch(expr.trim());
    if (m == null) {
      return (qtd: 1, faces: 6, bonus: 0);
    }
    final qtd = int.parse(m.group(1)!);
    final faces = int.parse(m.group(2)!);
    int bonus = 0;
    if (m.group(3) != null && m.group(4) != null) {
      final val = int.parse(m.group(4)!);
      bonus = m.group(3) == '-' ? -val : val;
    }
    return (qtd: qtd, faces: faces, bonus: bonus);
  }

  double _mediaExpressaoDados(String expr) {
    final p = _parseDadosComBonus(expr);
    return max(1.0, p.qtd * ((p.faces + 1) / 2.0) + p.bonus);
  }

  /// Dijkstra puro em Dart respeitando terreno normal/difícil, obstáculos e ocupação de tokens.
  Map<Posicao2D, double> _calcularAlcancaveis({
    required ContextoTaticoTurno contexto,
    required CombatenteTaticoSnapshot ator,
    required double deslocamentoMax,
  }) {
    final mapa = contexto.mapa;
    final span = ator.tamanhoQuadrados;
    final ocupadasPorOutros = <Posicao2D>{};
    final bloqueadasPorInimigos = <Posicao2D>{};

    for (final c in contexto.combatentes) {
      if (c.id == ator.id || !c.estaAtivo) continue;
      final cels = c.posicao.celulasOcupadas(c.tamanhoQuadrados);
      ocupadasPorOutros.addAll(cels);
      if (!c.ehAliadoDoAtor) {
        bloqueadasPorInimigos.addAll(cels);
      }
    }

    bool cabeNaPosicao(Posicao2D p, {required bool destinoFinal}) {
      for (final c in p.celulasOcupadas(span)) {
        if (!mapa.dentroDosLimites(c)) return false;
        if (mapa.obterTerreno(c) == TipoTerreno.obstaculo) return false;
        if (bloqueadasPorInimigos.contains(c)) return false;
        if (destinoFinal && ocupadasPorOutros.contains(c)) return false;
      }
      return true;
    }

    final custos = <Posicao2D, double>{ator.posicao: 0.0};
    final fila = Queue<Posicao2D>()..add(ator.posicao);

    const direcoes = [
      (dx: 1, dy: 0, diag: false),
      (dx: -1, dy: 0, diag: false),
      (dx: 0, dy: 1, diag: false),
      (dx: 0, dy: -1, diag: false),
      (dx: 1, dy: 1, diag: true),
      (dx: 1, dy: -1, diag: true),
      (dx: -1, dy: 1, diag: true),
      (dx: -1, dy: -1, diag: true),
    ];

    while (fila.isNotEmpty) {
      final atual = fila.removeFirst();
      final custoAtual = custos[atual]!;

      for (final d in direcoes) {
        final prox = Posicao2D(atual.x + d.dx, atual.y + d.dy);
        if (d.diag) {
          final passoX = Posicao2D(atual.x + d.dx, atual.y);
          final passoY = Posicao2D(atual.x, atual.y + d.dy);
          final quinaBloqueada =
              !mapa.areaDentroDosLimites(passoX, span) ||
              !mapa.areaDentroDosLimites(passoY, span) ||
              passoX
                  .celulasOcupadas(span)
                  .any((c) => mapa.obterTerreno(c) == TipoTerreno.obstaculo) ||
              passoY
                  .celulasOcupadas(span)
                  .any((c) => mapa.obterTerreno(c) == TipoTerreno.obstaculo);
          if (quinaBloqueada) continue;
        }
        if (!cabeNaPosicao(prox, destinoFinal: false)) continue;

        final ehDificil = prox
            .celulasOcupadas(span)
            .any((c) => mapa.obterTerreno(c) == TipoTerreno.dificil);
        final passo = d.diag
            ? (ehDificil ? 4.5 : 3.0)
            : (ehDificil ? 3.0 : 1.5);
        final novoCusto = custoAtual + passo;
        if (novoCusto > deslocamentoMax + 1e-6) continue;

        final anterior = custos[prox];
        if (anterior == null || novoCusto < anterior - 1e-6) {
          custos[prox] = novoCusto;
          fila.add(prox);
        }
      }
    }

    final validos = <Posicao2D, double>{};
    for (final e in custos.entries) {
      if (e.key == ator.posicao) continue;
      if (cabeNaPosicao(e.key, destinoFinal: true)) {
        validos[e.key] = e.value;
      }
    }
    return validos;
  }

  List<AcaoTaticaSugerida> _selecionarTop3Diversificado(
    List<AcaoTaticaSugerida> ordenados,
  ) {
    final selecionados = <AcaoTaticaSugerida>[];
    final assinaturas = <String>{};

    for (final cand in ordenados) {
      if (selecionados.length >= 3) break;
      final chave = cand.passos
          .map((p) => '${p.tipo.name}:${p.ataqueId ?? p.habilidadeId ?? ""}:${p.alvoId ?? ""}')
          .join('|');
      if (assinaturas.add(chave)) {
        selecionados.add(cand);
      }
    }
    return selecionados;
  }
}
