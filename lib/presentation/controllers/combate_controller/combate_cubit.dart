import 'dart:math';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../domain/entities/equipamento/arma.dart';
import '../../../domain/entities/combate/combatente.dart';
import '../../../domain/entities/combate/efeito_ativo_combate.dart';
import '../../../domain/entities/combate/grid_tatico.dart';
import '../../../domain/entities/combate/monstro.dart';
import '../../../domain/entities/combate/tipo_acao.dart';
import '../../../domain/entities/combate/tipo_dano.dart';
import '../../../domain/services/powers_service/effect_engine.dart';
import '../../../domain/entities/habilidades/modelos_habilidade_duracao.dart';
import '../../../domain/services/combate_services/combate_engine.dart';
import '../../../domain/services/combate_services/movimento_engine.dart';
import '../../../domain/services/habilidades_services/geometria_grid.dart';
import '../../../domain/services/habilidades_services/relogio_e_cena_service.dart';
import 'combate_state.dart';
import '../../../domain/entities/magia/magia.dart';

class PreviewMagiaCombate {
  final Set<Posicao2D> celulasAlcance;
  final Set<Posicao2D> celulasArea;
  final Set<Posicao2D> celulasBloqueadas;
  final VerticeGrid? centroVertice;
  final ({int dx, int dy})? direcaoAplicada;
  final List<Combatente> alvosAfetados;
  final bool origemDentroDoAlcance;
  final bool origemTemLinhaDeEfeito;

  const PreviewMagiaCombate({
    required this.celulasAlcance,
    required this.celulasArea,
    this.celulasBloqueadas = const {},
    this.centroVertice,
    this.direcaoAplicada,
    required this.alvosAfetados,
    required this.origemDentroDoAlcance,
    this.origemTemLinhaDeEfeito = true,
  });
}

class CombateCubit extends Cubit<CombateState> {
  final CombateEngine _engine;
  final GeometriaGrid _geometriaGrid;
  final void Function(EventoTurnClock evento)? onEventoTurnClock;

  CombateCubit({
    CombateEngine? engine,
    GeometriaGrid? geometriaGrid,
    this.onEventoTurnClock,
  })  : _engine = engine ?? CombateEngine(),
        _geometriaGrid = geometriaGrid ?? const GeometriaGrid(),
        super(const CombateState());

  /// 1. Inicia o combate, define posições no grid 2D e ordena/rola a iniciativa
  void iniciarCombate(
    List<Combatente> participantes, {
    GridMapa? mapa,
    Map<String, Posicao2D>? posicoesIniciais,
    Map<String, int>? iniciativas,
  }) {
    if (participantes.isEmpty) return;

    final int maxTamanho = participantes
        .map((p) => p.tamanhoQuadrados)
        .fold(1, max);

    // Mapa tático padrão com alguns terrenos difíceis e obstáculos
    final gridPadrao =
        mapa ??
        GridMapa(
          largura: max(10, maxTamanho + 6),
          altura: max(8, maxTamanho + 2),
          terrenos: {
            const Posicao2D(4, 2): TipoTerreno.obstaculo,
            const Posicao2D(4, 3): TipoTerreno.obstaculo,
            const Posicao2D(5, 4): TipoTerreno.dificil,
            const Posicao2D(5, 5): TipoTerreno.dificil,
          },
        );

    // Posicionamento inicial se não fornecido (Heróis à esquerda, Inimigos à direita)
    final posicoes = <String, Posicao2D>{};
    if (posicoesIniciais != null) {
      posicoes.addAll(posicoesIniciais);
    } else {
      int yHeroi = 3;
      int yInimigo = 3;
      for (final p in participantes) {
        final span = p.tamanhoQuadrados;
        if (p.time == TimeCombatente.heroi) {
          final yMaxHeroi = max(0, gridPadrao.altura - span);
          posicoes[p.id] = Posicao2D(1, min(yHeroi, yMaxHeroi));
          yHeroi += span;
        } else {
          final xMaxInimigo = max(0, gridPadrao.largura - span);
          final yMaxInimigo = max(0, gridPadrao.altura - span);
          final xInimigo = min(8, xMaxInimigo);
          posicoes[p.id] = Posicao2D(xInimigo, min(yInimigo, yMaxInimigo));
          yInimigo += span;
        }
      }
    }

    final List<Combatente> filaOrdenada;
    if (iniciativas != null) {
      final participantesComIniciativa = participantes.map((p) {
        final val = iniciativas[p.id];
        return val != null ? p.copyWith(iniciativaValor: val) : p;
      }).toList();
      filaOrdenada = _engine.ordenarIniciativa(participantesComIniciativa);
    } else {
      filaOrdenada = _engine.rolarIniciativa(participantes);
    }
    final primeiro = filaOrdenada.first;

    final novoLog = [
      "⚔️ Combate iniciado! Rodada 1.",
      ...filaOrdenada.map(
        (c) => "• ${c.nome} (${c.time.name}): Iniciativa ${c.iniciativaValor}",
      ),
      "👉 É o turno de ${primeiro.nome}.",
    ];

    emit(
      state.copyWith(
        filaIniciativa: filaOrdenada,
        rodadaAtual: 1,
        indiceTurnoAtual: 0,
        acoesPadraoRestantes: 1,
        acoesMovimentoRestantes: 1,
        deslocamentoRestanteMetros: primeiro.deslocamentoEfetivoTurnoMetros,
        mirouNesteTurno: false,
        ataqueNaoLetalAtivo: false,
        modoMovimentoAtivo: false,
        mapaGrid: gridPadrao,
        posicoesCombatentes: posicoes,
        celulasAlcancaveis: const {},
        custosMovimento: const {},
        statusCombate: StatusCombate.emAndamento,
        logCombate: novoLog,
        limparUltimoAtaque: true,
      ),
    );

    onEventoTurnClock?.call(
      TurnoIniciado(personagemId: primeiro.id, rodada: 1),
    );
  }

  /// 2. Consome recursos da economia de ações do T20
  bool gastarAcao(TipoAcao tipo) {
    switch (tipo) {
      case TipoAcao.padrao:
        if (state.acoesPadraoRestantes > 0) {
          emit(
            state.copyWith(
              acoesPadraoRestantes: state.acoesPadraoRestantes - 1,
            ),
          );
          return true;
        }
        return false;

      case TipoAcao.movimento:
        if (state.acoesMovimentoRestantes > 0) {
          emit(
            state.copyWith(
              acoesMovimentoRestantes: state.acoesMovimentoRestantes - 1,
            ),
          );
          return true;
        }
        // Conversão T20: Ação Padrão pode virar Ação de Movimento
        if (state.acoesPadraoRestantes > 0) {
          emit(
            state.copyWith(
              acoesPadraoRestantes: state.acoesPadraoRestantes - 1,
              logCombate: [
                ...state.logCombate,
                "🔄 ${state.combatenteAtual?.nome} converteu 1 Ação Padrão em Movimento.",
              ],
            ),
          );
          return true;
        }
        return false;

      case TipoAcao.completa:
        if (state.acoesPadraoRestantes > 0 &&
            state.acoesMovimentoRestantes > 0) {
          emit(
            state.copyWith(acoesPadraoRestantes: 0, acoesMovimentoRestantes: 0),
          );
          return true;
        }
        return false;

      case TipoAcao.livre:
      case TipoAcao.reacao:
        return true;
    }
  }

  /// 3. Ativa/desativa o destaque do Grid para movimentação
  void alternarModoMovimento() {
    if (state.modoMovimentoAtivo) {
      emit(
        state.copyWith(
          modoMovimentoAtivo: false,
          celulasAlcancaveis: const {},
          custosMovimento: const {},
        ),
      );
      return;
    }

    final atual = state.combatenteAtual;
    if (atual == null || !atual.podeAgir) return;

    final posAtual = state.posicoesCombatentes[atual.id];
    if (posAtual == null) return;

    if (!state.temAcaoMovimento && state.deslocamentoRestanteMetros <= 0) {
      emit(
        state.copyWith(
          logCombate: [
            ...state.logCombate,
            "⚠️ ${atual.nome} não possui Ação de Movimento ou deslocamento restante!",
          ],
        ),
      );
      return;
    }

    final combatentesMap = {for (final c in state.filaIniciativa) c.id: c};

    final resultado = MovimentoEngine.calcularAlcancaveis(
      mapa: state.mapaGrid,
      inicio: posAtual,
      deslocamentoMaximoMetros: state.deslocamentoRestanteMetros,
      posicoesCombatentes: state.posicoesCombatentes,
      combatentesPorId: combatentesMap,
      combatenteAtivoId: atual.id,
    );

    emit(
      state.copyWith(
        modoMovimentoAtivo: true,
        celulasAlcancaveis: resultado.destinosValidos,
        custosMovimento: resultado.custosMetros,
      ),
    );
  }

  /// 4. Move o combatente para uma célula de destino válida no Grid
  void moverCombatente(
    String combatenteId,
    Posicao2D destino, {
    double? custo,
  }) {
    if (custo == null && !state.celulasAlcancaveis.contains(destino)) return;

    final custoGasto = custo ?? state.custosMovimento[destino] ?? 0.0;
    final combatente = state.filaIniciativa.firstWhere(
      (c) => c.id == combatenteId,
    );

    // Desconta Ação de Movimento se ainda não foi consumida
    if (state.acoesMovimentoRestantes > 0) {
      gastarAcao(TipoAcao.movimento);
    }

    final novoRestante = (state.deslocamentoRestanteMetros - custoGasto).clamp(
      0.0,
      99.0,
    );

    final novasPosicoes = Map<String, Posicao2D>.from(
      state.posicoesCombatentes,
    );
    novasPosicoes[combatenteId] = destino;

    emit(
      state.copyWith(
        posicoesCombatentes: novasPosicoes,
        deslocamentoRestanteMetros: novoRestante,
        modoMovimentoAtivo: false,
        celulasAlcancaveis: const {},
        custosMovimento: const {},
        logCombate: [
          ...state.logCombate,
          "🚶 ${combatente.nome} moveu-se para $destino (gastou ${custoGasto.toStringAsFixed(1)}m).",
        ],
      ),
    );
  }

  /// 5. Alterna a intenção de dano letal vs não letal
  void alternarAtaqueNaoLetal() {
    final novoModo = !state.ataqueNaoLetalAtivo;
    emit(
      state.copyWith(
        ataqueNaoLetalAtivo: novoModo,
        logCombate: [
          ...state.logCombate,
          novoModo
              ? "🛡️ Modo de Dano Não Letal ATIVADO (-5 no teste de ataque)."
              : "⚔️ Modo de Dano Letal reativado.",
        ],
      ),
    );
  }

  /// 6. Executa a ação de movimento "Mirar"
  void executarAcaoMirar() {
    if (!gastarAcao(TipoAcao.movimento)) return;

    emit(
      state.copyWith(
        mirouNesteTurno: true,
        logCombate: [
          ...state.logCombate,
          "🎯 ${state.combatenteAtual?.nome} usou ação de movimento para Mirar.",
        ],
      ),
    );
  }

  /// 7. Executa o ataque, aplica dano (letal ou não) e verifica fim de combate
  ({int ataque, int dano}) consumirHooksAtaque(String id, Arma arma) {
    final c = state.filaIniciativa.where((c) => c.id == id).firstOrNull;
    if (c is! CombatenteJogador) return (ataque: 0, dano: 0);
    final r = EffectEngine.prepararAtaque(c.ficha, corpoACorpo: arma.ehCorpoACorpo);
    if (r.ativos.length != c.ficha.togglesCombateAtivos.length) {
      atualizarCombatente(c.copyWith(ficha: c.ficha.copyWith(togglesCombateAtivos: r.ativos)));
    }
    return (ataque: r.ataque, dano: r.dano);
  }

  void executarAtaque({
    required Combatente defensor,
    required Arma arma,
    bool alvoEngajadoEmCorpoACorpo = false,
    int bonusAtaqueExtra = 0,
    int bonusDanoExtra = 0,
  }) {
    final atacante = state.combatenteAtual;
    if (atacante == null) return;

    // Validação de Alcance no Grid Tático do T20
    final posAtacante = state.posicoesCombatentes[atacante.id];
    final posDefensor = state.posicoesCombatentes[defensor.id];
    if (posAtacante != null && posDefensor != null) {
      final bool ehAdjacente = posAtacante.ehAdjacenteArea(
        posDefensor,
        tamanhoEsta: atacante.tamanhoQuadrados,
        tamanhoOutra: defensor.tamanhoQuadrados,
      );
      if (arma.ehCorpoACorpo && !ehAdjacente) {
        final distMetros = posAtacante.distanciaMetrosAreas(
          posDefensor,
          tamanhoEsta: atacante.tamanhoQuadrados,
          tamanhoOutra: defensor.tamanhoQuadrados,
        );
        emit(
          state.copyWith(
            logCombate: [
              ...state.logCombate,
              "⚠️ ${defensor.nome} está fora de alcance (${distMetros.toStringAsFixed(1)}m)! Armas corpo a corpo exigem adjacência (1,5m). Use a Ação de Movimento para se aproximar.",
            ],
          ),
        );
        return;
      }
    }

    if (!gastarAcao(TipoAcao.padrao)) {
      emit(
        state.copyWith(
          logCombate: [
            ...state.logCombate,
            "⚠️ ${atacante.nome} não possui Ação Padrão disponível para agredir neste turno!",
          ],
        ),
      );
      return;
    }

    final hooks = consumirHooksAtaque(atacante.id, arma);
    final resultado = _engine.executarAtaque(
      atacante: atacante,
      defensor: defensor,
      arma: arma,
      alvoEngajadoEmCorpoACorpo: alvoEngajadoEmCorpoACorpo,
      mirou: state.mirouNesteTurno,
      ataqueNaoLetal: state.ataqueNaoLetalAtivo,
      bonusAtaqueExtra: bonusAtaqueExtra + hooks.ataque,
      bonusDanoExtra: bonusDanoExtra + hooks.dano,
    );

    // Aplica o dano no defensor usando as regras de ciclo de vida do T20
    List<Combatente> novaFila = state.filaIniciativa;
    bool defensorMorreu = false;
    if (resultado.acerto && resultado.danoTotal > 0) {
      novaFila = novaFila.map((c) {
        if (c.id == defensor.id) {
          final ferido = resultado.aplicarAo(
            c,
            naoLetal: state.ataqueNaoLetalAtivo,
          );
          if (ferido.estaMorto && !c.estaMorto) {
            defensorMorreu = true;
          }
          return ferido;
        }
        return c;
      }).toList();
    }

    if (defensorMorreu) {
      onEventoTurnClock?.call(PersonagemMorreu(defensor.id));
    }

    final statusFinal = _engine.verificarFimDeCombate(novaFila);

    final novoLog = [
      ...state.logCombate,
      resultado.logResumo,
      if (resultado.acerto) "💥 ${resultado.detalheDano}",
    ];

    if (statusFinal == StatusCombate.vitoria) {
      novoLog.add("🏆 VITÓRIA! Todos os oponentes foram derrotados!");
    } else if (statusFinal == StatusCombate.derrota) {
      novoLog.add("💀 DERROTA! Todos os heróis caíram em combate!");
    }

    emit(
      state.copyWith(
        filaIniciativa: novaFila,
        ultimoResultadoAtaque: resultado,
        statusCombate: statusFinal,
        logCombate: novoLog,
      ),
    );
  }

  /// 7b. Executa a ação padrão Fintar (Enganação vs Reflexos)
  void executarFintar({
    required Combatente defensor,
    int? d20Enganacao,
    int? d20Reflexos,
  }) {
    final atacante = state.combatenteAtual;
    if (atacante == null) return;
    if (!gastarAcao(TipoAcao.padrao)) {
      emit(
        state.copyWith(
          logCombate: [
            ...state.logCombate,
            "⚠️ ${atacante.nome} não possui Ação Padrão para Fintar!",
          ],
        ),
      );
      return;
    }

    final resultado = _engine.executarFintar(
      atacante: atacante,
      defensor: defensor,
      d20Enganacao: d20Enganacao,
      d20Reflexos: d20Reflexos,
    );

    final novaFila = state.filaIniciativa.map((c) {
      return c.id == defensor.id ? resultado.defensorAtualizado : c;
    }).toList();

    emit(
      state.copyWith(
        filaIniciativa: novaFila,
        logCombate: [...state.logCombate, resultado.log],
      ),
    );
  }

  /// 7c. Executa a manobra Atropelar durante o movimento (Luta vs Luta)
  void executarAtropelar({
    required Combatente defensor,
    int? d20Atacante,
    int? d20Defensor,
  }) {
    final atacante = state.combatenteAtual;
    if (atacante == null) return;

    if (!gastarAcao(TipoAcao.movimento)) {
      if (!gastarAcao(TipoAcao.padrao)) {
        emit(
          state.copyWith(
            logCombate: [
              ...state.logCombate,
              "⚠️ ${atacante.nome} não possui ações para Atropelar!",
            ],
          ),
        );
        return;
      }
    }

    final resultado = _engine.executarAtropelar(
      atacante: atacante,
      defensor: defensor,
      d20Atacante: d20Atacante,
      d20Defensor: d20Defensor,
    );

    final novaFila = state.filaIniciativa.map((c) {
      return c.id == defensor.id ? resultado.defensorAtualizado : c;
    }).toList();

    emit(
      state.copyWith(
        filaIniciativa: novaFila,
        logCombate: [...state.logCombate, resultado.log],
      ),
    );
  }

  /// 7d. Executa a ação completa Investida (+2 no ataque, -2 na Defesa)
  void executarInvestida({
    required Combatente defensor,
    required Arma arma,
    int? d20Teste,
  }) {
    final atacante = state.combatenteAtual;
    if (atacante == null) return;

    if (state.acoesPadraoRestantes < 1 || state.acoesMovimentoRestantes < 1) {
      emit(
        state.copyWith(
          logCombate: [
            ...state.logCombate,
            "⚠️ Investida é uma AÇÃO COMPLETA (exige 1 Padrão e 1 Movimento disponíveis)!",
          ],
        ),
      );
      return;
    }

    final posAtacante = state.posicoesCombatentes[atacante.id];
    final posDefensor = state.posicoesCombatentes[defensor.id];
    double distanciaMetros = 3.0;

    if (posAtacante != null && posDefensor != null) {
      distanciaMetros = posAtacante.distanciaMetrosAreas(
        posDefensor,
        tamanhoEsta: atacante.tamanhoQuadrados,
        tamanhoOutra: defensor.tamanhoQuadrados,
      );
      if (distanciaMetros < 3.0) {
        emit(
          state.copyWith(
            logCombate: [
              ...state.logCombate,
              "⚠️ Investida exige distância mínima de 3 metros (2 quadrados)!",
            ],
          ),
        );
        return;
      }
      final dobroDeslocamento = atacante.deslocamentoEfetivoTurnoMetros * 2;
      if (distanciaMetros > dobroDeslocamento) {
        emit(
          state.copyWith(
            logCombate: [
              ...state.logCombate,
              "⚠️ Alvo muito distante (${distanciaMetros.toStringAsFixed(1)}m)! Máximo em investida: ${dobroDeslocamento.toStringAsFixed(1)}m.",
            ],
          ),
        );
        return;
      }
    }

    gastarAcao(TipoAcao.completa);

    // Reposiciona o atacante adjacente ao defensor no grid respeitando footprints N×N
    final novasPosicoes = Map<String, Posicao2D>.from(state.posicoesCombatentes);
    if (posAtacante != null && posDefensor != null) {
      final celulasOcupadasPorOutros = <Posicao2D>{};
      for (final c in state.filaIniciativa) {
        if (c.id == atacante.id) continue;
        final posOutro = novasPosicoes[c.id];
        if (posOutro != null) {
          celulasOcupadasPorOutros.addAll(
            posOutro.celulasOcupadas(c.tamanhoQuadrados),
          );
        }
      }

      Posicao2D? melhorDestino;
      int melhorDistParaAtacante = 1 << 20;
      for (int x = 0; x <= state.mapaGrid.largura - atacante.tamanhoQuadrados; x++) {
        for (int y = 0; y <= state.mapaGrid.altura - atacante.tamanhoQuadrados; y++) {
          final candidato = Posicao2D(x, y);
          if (!candidato.ehAdjacenteArea(
            posDefensor,
            tamanhoEsta: atacante.tamanhoQuadrados,
            tamanhoOutra: defensor.tamanhoQuadrados,
          )) {
            continue;
          }
          final celulasCandidato = candidato.celulasOcupadas(atacante.tamanhoQuadrados);
          final bloqueado = celulasCandidato.any((cel) =>
              celulasOcupadasPorOutros.contains(cel) ||
              state.mapaGrid.obterTerreno(cel) == TipoTerreno.obstaculo);
          if (bloqueado) continue;

          final dAtk = candidato.distanciaParaArea(
            posAtacante,
            tamanhoEsta: atacante.tamanhoQuadrados,
            tamanhoOutra: atacante.tamanhoQuadrados,
          );
          if (dAtk < melhorDistParaAtacante) {
            melhorDistParaAtacante = dAtk;
            melhorDestino = candidato;
          }
        }
      }

      novasPosicoes[atacante.id] = melhorDestino ?? posAtacante;
    }

    final hooks = consumirHooksAtaque(atacante.id, arma);
    final resInvestida = _engine.executarInvestida(
      bonusAtaqueExtra: hooks.ataque,
      bonusDanoExtra: hooks.dano,
      atacante: atacante,
      defensor: defensor,
      arma: arma,
      distanciaMetros: distanciaMetros,
      d20Teste: d20Teste,
    );

    List<Combatente> novaFila = state.filaIniciativa;
    bool defensorMorreu = false;
    if (resInvestida.ataque.acerto && resInvestida.ataque.danoTotal > 0) {
      novaFila = novaFila.map((c) {
        if (c.id == defensor.id) {
          final ferido = resInvestida.ataque.aplicarAo(c);
          if (ferido.estaMorto && !c.estaMorto) defensorMorreu = true;
          return ferido;
        }
        return c;
      }).toList();
    }

    if (defensorMorreu) {
      onEventoTurnClock?.call(PersonagemMorreu(defensor.id));
    }

    final statusFinal = _engine.verificarFimDeCombate(novaFila);

    emit(
      state.copyWith(
        filaIniciativa: novaFila,
        posicoesCombatentes: novasPosicoes,
        deslocamentoRestanteMetros: 0,
        ultimoResultadoAtaque: resInvestida.ataque,
        statusCombate: statusFinal,
        logCombate: [
          ...state.logCombate,
          resInvestida.log,
          if (resInvestida.ataque.acerto) "💥 ${resInvestida.ataque.detalheDano}",
        ],
      ),
    );
  }

  /// 7e. Executa a manobra Quebrar contra arma ou escudo do oponente
  void executarManobraQuebrar({
    required Combatente defensor,
    required Arma armaAtacante,
    required String nomeItem,
    required int defesaItem,
    required int pvItem,
    required int rdItem,
    int? d20Teste,
  }) {
    final atacante = state.combatenteAtual;
    if (atacante == null) return;

    if (!gastarAcao(TipoAcao.padrao)) {
      emit(
        state.copyWith(
          logCombate: [
            ...state.logCombate,
            "⚠️ ${atacante.nome} não possui Ação Padrão para a manobra Quebrar!",
          ],
        ),
      );
      return;
    }

    final res = _engine.executarManobraQuebrar(
      atacante: atacante,
      armaAtacante: armaAtacante,
      defesaObjeto: defesaItem,
      pvMaxObjeto: pvItem,
      pvAtualObjeto: pvItem,
      rdObjeto: rdItem,
      d20Teste: d20Teste,
    );

    emit(
      state.copyWith(
        logCombate: [
          ...state.logCombate,
          "⚔️ Manobra Quebrar contra $nomeItem de ${defensor.nome}:",
          res.log,
        ],
      ),
    );
  }

  /// Atualiza o combatente na fila de iniciativa e recalcula status de vitória/derrota
  void atualizarCombatente(Combatente atualizado) {
    final novaFila = state.filaIniciativa.map((c) {
      return c.id == atualizado.id ? atualizado : c;
    }).toList();

    final statusFinal = _engine.verificarFimDeCombate(novaFila);
    final novoLog = List<String>.from(state.logCombate);
    if (statusFinal == StatusCombate.vitoria &&
        state.statusCombate != StatusCombate.vitoria) {
      novoLog.add("🏆 VITÓRIA! Todos os oponentes foram derrotados!");
    } else if (statusFinal == StatusCombate.derrota &&
        state.statusCombate != StatusCombate.derrota) {
      novoLog.add("💀 DERROTA! Todos os heróis caíram em combate!");
    }

    emit(
      state.copyWith(
        filaIniciativa: novaFila,
        statusCombate: statusFinal,
        logCombate: novoLog,
      ),
    );
  }

  /// 8. Atrasar Ação
  void atrasarIniciativa(int novaIniciativa) {
    final atual = state.combatenteAtual;
    if (atual == null) return;

    final novaFila = _engine.atrasarIniciativa(
      filaAtual: state.filaIniciativa,
      combatenteId: atual.id,
      novaIniciativa: novaIniciativa,
    );

    emit(
      state.copyWith(
        filaIniciativa: novaFila,
        logCombate: [
          ...state.logCombate,
          "⏳ ${atual.nome} atrasou sua iniciativa para $novaIniciativa.",
        ],
      ),
    );
  }

  /// 9. Passa para o próximo turno, processa sangramento e cicla rodada
  void proximoTurno() {
    if (state.filaIniciativa.isEmpty) return;

    int proximoIndex = state.indiceTurnoAtual + 1;
    int novaRodada = state.rodadaAtual;
    bool avancouRodada = false;

    if (proximoIndex >= state.filaIniciativa.length) {
      proximoIndex = 0;
      novaRodada++;
      avancouRodada = true;
    }

    List<Combatente> filaAtualizada = List.from(state.filaIniciativa);
    final novosLogs = <String>[];

    // R70: A partir da 2ª rodada, os surpreendidos agem normalmente (remove CondicaoCombatente.surpreendido)
    if (avancouRodada && novaRodada >= 2) {
      filaAtualizada = filaAtualizada.map((c) {
        if (c.ehSurpreendido) {
          return c.copyWith(
            condicoesAtivas: c.condicoesAtivas
                .where((cond) => cond != CondicaoCombatente.surpreendido)
                .toList(),
          );
        }
        return c;
      }).toList();
    }

    var novoCombatente = filaAtualizada[proximoIndex];

    // R69 e R70: Surpreendidos pulam a 1ª rodada (salvo imunes a surpresa)
    if (novaRodada == 1 &&
        novoCombatente.ehSurpreendido &&
        !novoCombatente.imuneASurpresa) {
      novosLogs.add(
        "⚡ ${novoCombatente.nome} está SURPREENDIDO e não age na 1ª rodada (R69/R70)!",
      );
      proximoIndex++;
      if (proximoIndex >= filaAtualizada.length) {
        proximoIndex = 0;
        novaRodada++;
        avancouRodada = true;
        filaAtualizada = filaAtualizada.map((c) {
          if (c.ehSurpreendido) {
            return c.copyWith(
              condicoesAtivas: c.condicoesAtivas
                  .where((cond) => cond != CondicaoCombatente.surpreendido)
                  .toList(),
            );
          }
          return c;
        }).toList();
      }
      novoCombatente = filaAtualizada[proximoIndex];
    }

    // Processa início do turno (ex: Teste de Sangramento / Estabilização)
    final (combatenteAposInicio, logInicio) = _engine.processarInicioTurno(
      novoCombatente,
    );

    if (logInicio.isNotEmpty) {
      novosLogs.add(logInicio);
      filaAtualizada[proximoIndex] = combatenteAposInicio;
      novoCombatente = combatenteAposInicio;
    }

    // Processa duração dos efeitos ativos na virada de rodada
    List<EfeitoAtivoCombate> novosEfeitos = state.efeitosAtivos;
    if (novaRodada > state.rodadaAtual) {
      final atualizados = <EfeitoAtivoCombate>[];
      for (final efeito in state.efeitosAtivos) {
        final rest = efeito.rodadasRestantes - 1;
        if (rest > 0) {
          atualizados.add(efeito.copyWith(rodadasRestantes: rest));
        } else {
          novosLogs.add("⌛ O efeito '${efeito.nome}' expirou.");
        }
      }
      novosEfeitos = atualizados;
      onEventoTurnClock?.call(RodadaAvancada(novaRodada));
    }

    onEventoTurnClock?.call(
      TurnoIniciado(personagemId: novoCombatente.id, rodada: novaRodada),
    );

    final statusFinal = _engine.verificarFimDeCombate(filaAtualizada);

    novosLogs.add(
      "Turno de ${novoCombatente.nome} [${novoCombatente.estadoVida.label}] (Rodada $novaRodada).",
    );

    emit(
      state.copyWith(
        filaIniciativa: filaAtualizada,
        indiceTurnoAtual: proximoIndex,
        rodadaAtual: novaRodada,
        acoesPadraoRestantes: 1,
        acoesMovimentoRestantes: 1,
        deslocamentoRestanteMetros: novoCombatente.deslocamentoEfetivoTurnoMetros,
        mirouNesteTurno: false,
        modoMovimentoAtivo: false,
        celulasAlcancaveis: const {},
        custosMovimento: const {},
        statusCombate: statusFinal,
        limparUltimoAtaque: true,
        efeitosAtivos: novosEfeitos,
        logCombate: [...state.logCombate, ...novosLogs],
      ),
    );
  }

  /// Converte o tipo de alcance da Magia para a distância máxima em metros no T20
  double calcularAlcanceMetrosMagia(AlcanceMagia alcance) {
    switch (alcance.tipo.toLowerCase()) {
      case 'pessoal':
        return 0.0;
      case 'toque':
        return 1.5;
      case 'curto':
        return 9.0;
      case 'medio':
      case 'médio':
        return 30.0;
      case 'longo':
        return 90.0;
      default:
        return 9.0;
    }
  }

  /// Retorna o custo base de PM em Tormenta 20 conforme o círculo da magia
  int calcularCustoPmMagia(Magia magia) {
    switch (magia.circulo) {
      case 1:
        return 1;
      case 2:
        return 3;
      case 3:
        return 6;
      case 4:
        return 10;
      case 5:
        return 15;
      default:
        return magia.circulo;
    }
  }

  /// Calcula as células de alcance, as células da área de efeito (Cone, Esfera/Cilindro,
  /// Cubo/Quadrado, Linha ou Alvo Único), barreiras (linha de efeito) e os combatentes atingidos.
  PreviewMagiaCombate calcularPreviewMagia({
    required Magia magia,
    TipoArea? tipoAreaOverride,
    double? tamanhoMetrosOverride,
    Posicao2D? pontoAlvo,
    VerticeGrid? verticeAlvo,
  }) {
    final lancador = state.combatenteAtual;
    final posLancador =
        (lancador != null ? state.posicoesCombatentes[lancador.id] : null) ??
        const Posicao2D(0, 0);
    final spanLancador = lancador?.tamanhoQuadrados ?? 1;

    final alcanceMaximo = calcularAlcanceMetrosMagia(magia.alcance);
    final mapa = state.mapaGrid;
    final ehAlcancePessoal = magia.alcance.tipo.toLowerCase() == 'pessoal';

    // 1. Células dentro do alcance da magia
    final celulasAlcance = <Posicao2D>{};
    for (int y = 0; y < mapa.altura; y++) {
      for (int x = 0; x < mapa.largura; x++) {
        final cel = Posicao2D(x, y);
        final dist = posLancador.distanciaMetrosAreas(
          cel,
          tamanhoEsta: spanLancador,
          tamanhoOutra: 1,
        );
        if (dist <= alcanceMaximo + 1e-6) {
          celulasAlcance.add(cel);
        }
      }
    }

    final areaPadrao = magia.efeito.extrairAreaPadrao(
      alcanceDetalhes: magia.alcance.detalhes,
    );
    final TipoArea? tipoEfetivo = tipoAreaOverride ?? areaPadrao?.tipo;
    final double tamanhoMetros =
        tamanhoMetrosOverride ?? (areaPadrao?.tamanhoMetros ?? 1.5);
    final destino = pontoAlvo ?? posLancador;

    // 2. Alvo Único (tipoEfetivo == null): apenas o quadrado do alvo
    if (tipoEfetivo == null) {
      final barreiras = _geometriaGrid.construirBarreirasObstaculos(mapa);
      final temLoE = _geometriaGrid.temLinhaDeEfeito(
        origem: posLancador,
        destinoCelula: destino,
        barreiras: barreiras,
      );
      final celulasArea = <Posicao2D>{
        if (mapa.dentroDosLimites(destino) &&
            mapa.obterTerreno(destino) != TipoTerreno.obstaculo)
          destino,
      };
      final dentroAlcance = ehAlcancePessoal || celulasAlcance.contains(destino);
      final alvos = temLoE
          ? _combatentesNaArea(
              celulasArea,
              lancadorId: lancador?.id,
              incluirLancador: destino == posLancador || ehAlcancePessoal,
            )
          : const <Combatente>[];
      return PreviewMagiaCombate(
        celulasAlcance: celulasAlcance,
        celulasArea: celulasArea,
        alvosAfetados: alvos,
        origemDentroDoAlcance: dentroAlcance,
        origemTemLinhaDeEfeito: temLoE,
      );
    }

    // 3. Delega a geometria tática oficial de T20 ao GeometriaGrid
    final calc = _geometriaGrid.calcularAreaTaticaNoMapa(
      mapa: mapa,
      posLancador: posLancador,
      tipoArea: tipoEfetivo,
      tamanhoMetros: tamanhoMetros,
      pontoAlvo: destino,
      verticeAlvo: verticeAlvo,
      alcanceMaximoMetros: alcanceMaximo,
      ehAlcancePessoal: ehAlcancePessoal,
      celulasAlcancePrecalculadas: celulasAlcance,
    );

    final alvosAfetados = _combatentesNaArea(
      calc.celulasArea,
      lancadorId: lancador?.id,
      incluirLancador: !ehAlcancePessoal,
    );

    return PreviewMagiaCombate(
      celulasAlcance: celulasAlcance,
      celulasArea: calc.celulasArea,
      celulasBloqueadas: calc.celulasBloqueadas,
      centroVertice: calc.centroVertice,
      direcaoAplicada: calc.direcaoAplicada,
      alvosAfetados: alvosAfetados,
      origemDentroDoAlcance: calc.origemDentroDoAlcance,
      origemTemLinhaDeEfeito: calc.origemTemLinhaDeEfeito,
    );
  }

  List<Combatente> _combatentesNaArea(
    Set<Posicao2D> celulasArea, {
    String? lancadorId,
    bool incluirLancador = false,
  }) {
    final atingidos = <Combatente>[];
    for (final c in state.filaIniciativa) {
      if (c.pvAtual <= 0) continue;
      if (!incluirLancador && c.id == lancadorId) continue;
      final pos = state.posicoesCombatentes[c.id];
      if (pos == null) continue;
      final span = c.tamanhoQuadrados;
      bool tocou = false;
      for (int dx = 0; dx < span && !tocou; dx++) {
        for (int dy = 0; dy < span && !tocou; dy++) {
          if (celulasArea.contains(Posicao2D(pos.x + dx, pos.y + dy))) {
            tocou = true;
          }
        }
      }
      if (tocou) {
        atingidos.add(c);
      }
    }
    return atingidos;
  }

  /// Atualiza o overlay visual de alcance e área de magia no tabuleiro VTT
  void atualizarPreviewMagia({
    Set<Posicao2D> celulasAlcance = const {},
    Set<Posicao2D> celulasArea = const {},
    VerticeGrid? centroVertice,
  }) {
    emit(
      state.copyWith(
        celulasAlcanceMagia: celulasAlcance,
        celulasAreaMagia: celulasArea,
        centroAreaMagia: centroVertice,
        limparCentroAreaMagia: centroVertice == null,
      ),
    );
  }

  /// Limpa o overlay visual de alcance e área de magia do tabuleiro VTT
  void limparPreviewMagia() {
    if (state.celulasAlcanceMagia.isEmpty &&
        state.celulasAreaMagia.isEmpty &&
        state.centroAreaMagia == null) {
      return;
    }
    emit(
      state.copyWith(
        celulasAlcanceMagia: const {},
        celulasAreaMagia: const {},
        limparCentroAreaMagia: true,
      ),
    );
  }

  /// Executa o lançamento de magia com validação de PM, ação e alcance métrico
  void lancarMagia({
    required Magia magia,
    Combatente? alvo,
    List<Combatente>? alvosAfetados,
    int? valorDanoOuCura,
    bool ehCura = false,
    TipoDano? tipoDano,
    bool ehLuz = false,
    int? custoPmOverride,
    String? resumoRolagem,
    String? resumoArea,
  }) {
    final lancador = state.combatenteAtual;
    if (lancador == null) return;
    final custoBase = calcularCustoPmMagia(magia);
    final custoPm = custoPmOverride != null
        ? (custoPmOverride < 1 ? 1 : custoPmOverride)
        : custoBase;
    // 1. Validação de PM suficiente
    if (lancador.pmAtual < custoPm) {
      emit(
        state.copyWith(
          logCombate: [
            ...state.logCombate,
            "⚠️ ${lancador.nome} não possui PM suficiente para lançar ${magia.nome}! (Exige $custoPm PM, tem ${lancador.pmAtual} PM).",
          ],
        ),
      );
      return;
    }
    // 2. Validação de Alcance no Grid Tático (antes de consumir a ação)
    final alcanceMaximo = calcularAlcanceMetrosMagia(magia.alcance);
    final posLancador = state.posicoesCombatentes[lancador.id];
    final usaAreaMultiAlvo = alvosAfetados != null;
    if (!usaAreaMultiAlvo &&
        alvo != null &&
        posLancador != null &&
        magia.alcance.tipo != 'pessoal') {
      final posAlvo = state.posicoesCombatentes[alvo.id];
      if (posAlvo != null) {
        final distMetros = posLancador.distanciaMetrosAreas(
          posAlvo,
          tamanhoEsta: lancador.tamanhoQuadrados,
          tamanhoOutra: alvo.tamanhoQuadrados,
        );
        if (distMetros > alcanceMaximo) {
          emit(
            state.copyWith(
              logCombate: [
                ...state.logCombate,
                "⚠️ Alvo fora de alcance para ${magia.nome}! Distância: ${distMetros.toStringAsFixed(1)}m (Alcance ${magia.alcance.tipo}: ${alcanceMaximo}m).",
              ],
            ),
          );
          return;
        }
      }
    }

    // 3. Validação da Ação exigida (padrão, movimento, etc.)
    final tipoAcao = magia.execucao.tipo.toLowerCase().contains('movimento')
        ? TipoAcao.movimento
        : TipoAcao.padrao;
    if (!gastarAcao(tipoAcao)) {
      emit(
        state.copyWith(
          logCombate: [
            ...state.logCombate,
            "⚠️ ${lancador.nome} não possui ação disponível para lançar ${magia.nome}!",
          ],
        ),
      );
      return;
    }
    // 4. Deduz o PM do Lançador e atualiza a fila de combate
    final lancadorComMenosPm = lancador.copyWith(
      pmAtual: lancador.pmAtual - custoPm,
    );
    List<Combatente> novaFila = state.filaIniciativa.map((c) {
      return c.id == lancador.id ? lancadorComMenosPm : c;
    }).toList();
    // 5. Aplica dano ou cura nos alvos se especificado
    final ehCuraDeLuz =
        ehLuz ||
        (ehCura &&
            (magia.escola.toLowerCase().contains('evoc') ||
                magia.nome.toLowerCase().contains('luz') ||
                magia.nome.toLowerCase().contains('curar')));

    final novosLogs = <String>[
      "✨ ${lancador.nome} lançou ${magia.nome}${resumoArea != null ? ' [$resumoArea]' : ''} gastando $custoPm PM (restam ${lancadorComMenosPm.pmAtual} PM).",
      if (resumoRolagem != null && resumoRolagem.trim().isNotEmpty)
        "🎲 Rolagem de ${magia.nome}: ${resumoRolagem.trim()}.",
    ];

    final listaAlvos = usaAreaMultiAlvo
        ? alvosAfetados
        : (alvo != null ? <Combatente>[alvo] : const <Combatente>[]);
    final idsAlvos = listaAlvos.map((a) => a.id).toSet();

    if (idsAlvos.isNotEmpty && valorDanoOuCura != null && valorDanoOuCura > 0) {
      novaFila = novaFila.map((c) {
        if (idsAlvos.contains(c.id)) {
          if (ehCura) {
            final atualizado = c.aplicarCura(
              valorDanoOuCura,
              magica: true,
              ehLuz: ehCuraDeLuz,
            );
            if (c.ehConstruto) {
              novosLogs.add(
                "⚙️ ${c.nome} é um Construto e não recupera PV por efeitos de cura.",
              );
            } else if (c.ehMortoVivo && ehCuraDeLuz) {
              final danoReal = c.pvAtual - atualizado.pvAtual;
              novosLogs.add(
                "☀️ ${c.nome} é Morto-Vivo e sofreu $danoReal de dano de luz pela magia de cura!",
              );
            } else {
              novosLogs.add("💚 ${c.nome} foi curado em $valorDanoOuCura PV!");
            }
            return atualizado;
          } else {
            final atualizado = c.aplicarDano(
              valorDanoOuCura,
              tipo: tipoDano,
            );
            final delta = atualizado.pvAtual - c.pvAtual;
            if (delta > 0) {
              novosLogs.add(
                "💀 ${c.nome} absorveu dano de trevas e recuperou $delta PV!",
              );
            } else if (delta == 0) {
              novosLogs.add(
                "🛡️ ${c.nome} resistiu/é imune ao dano de ${magia.nome}!",
              );
            } else {
              novosLogs.add(
                "💥 ${c.nome} sofreu ${-delta} de dano mágico de ${magia.nome}!",
              );
            }
            return atualizado;
          }
        }
        return c;
      }).toList();
    } else if (usaAreaMultiAlvo && idsAlvos.isEmpty) {
      novosLogs.add("📐 Nenhum combatente estava dentro da área afetada.");
    }
    final statusFinal = _engine.verificarFimDeCombate(novaFila);
    emit(
      state.copyWith(
        filaIniciativa: novaFila,
        statusCombate: statusFinal,
        celulasAlcanceMagia: const {},
        celulasAreaMagia: const {},
        limparCentroAreaMagia: true,
        logCombate: [...state.logCombate, ...novosLogs],
      ),
    );
  }

  /// 10. Aplica ajuste direto de dano ou cura no combatente (Pilar VTT: Resolução Rápida na Mesa)
  void aplicarAjusteVtt({
    required String combatenteId,
    required int valor,
    required String motivo,
    bool ehCura = false,
    bool ehMetade = false,
    TipoDano? tipoDano,
    bool ehLuz = false,
    bool ehReparoConstruto = false,
  }) {
    final valorFinal = ehMetade ? (valor / 2).floor() : valor;
    if (valorFinal <= 0) return;

    final novosLogs = <String>[];
    final novaFila = state.filaIniciativa.map((c) {
      if (c.id == combatenteId) {
        if (ehCura) {
          final atualizado = c.aplicarCura(
            valorFinal,
            ehLuz: ehLuz,
            ehReparoConstruto: ehReparoConstruto,
          );
          if (c.ehConstruto && !ehReparoConstruto) {
            novosLogs.add(
              "⚙️ ${c.nome} (Construto) ignorou a cura ($motivo) — use Ofício (artesão).",
            );
          } else if (c.ehMortoVivo && ehLuz) {
            novosLogs.add(
              "☀️ ${c.nome} (Morto-Vivo) sofreu dano de luz ($motivo).",
            );
          } else {
            novosLogs.add("💚 ${c.nome} recuperou $valorFinal PV ($motivo).");
          }
          return atualizado;
        } else {
          final atualizado = c.aplicarDano(valorFinal, tipo: tipoDano);
          final delta = atualizado.pvAtual - c.pvAtual;
          if (delta > 0) {
            novosLogs.add(
              "💀 ${c.nome} (Morto-Vivo) recuperou $delta PV com dano de trevas ($motivo).",
            );
          } else {
            final prefixo = ehMetade ? "💥 [1/2 Dano (Resistiu)]" : "💥 [Dano Total]";
            final danoEfetivo = c.pvAtual - atualizado.pvAtual;
            novosLogs.add(
              "$prefixo ${c.nome} sofreu $danoEfetivo de dano efetivo ($motivo).",
            );
          }
          return atualizado;
        }
      }
      return c;
    }).toList();

    final statusFinal = _engine.verificarFimDeCombate(novaFila);
    emit(
      state.copyWith(
        filaIniciativa: novaFila,
        statusCombate: statusFinal,
        logCombate: [...state.logCombate, ...novosLogs],
      ),
    );
  }

  /// 11. Aplicação manual de dano/cura com registro para desfazer (Pilar 3: Sistema de Honestidade)
  void aplicarDanoManual({
    required Combatente alvo,
    required int dano,
    required String descricaoAcao,
    bool consomeAcaoPadrao = true,
    bool ehCura = false,
    TipoDano? tipoDano,
  }) {
    if (consomeAcaoPadrao) {
      gastarAcao(TipoAcao.padrao);
    }

    final novaFila = state.filaIniciativa.map((c) {
      if (c.id == alvo.id) {
        return ehCura ? c.aplicarCura(dano) : c.aplicarDano(dano, tipo: tipoDano);
      }
      return c;
    }).toList();

    final statusFinal = _engine.verificarFimDeCombate(novaFila);

    emit(
      state.copyWith(
        filaIniciativa: novaFila,
        statusCombate: statusFinal,
        logCombate: [
          ...state.logCombate,
          descricaoAcao,
        ],
      ),
    );
  }

  /// Registra uma mensagem informativa ou aviso diretamente no log de combate (sem pop-ups intrusivos)
  void registrarLog(String mensagem) {
    emit(state.copyWith(logCombate: [...state.logCombate, mensagem]));
  }

  /// Adiciona um efeito ativo (ex: buffs de magia) no combatente
  void adicionarEfeitoAtivo(EfeitoAtivoCombate efeito, {int? custoPm}) {
    List<Combatente> novaFila = state.filaIniciativa;
    final novosLogs = <String>[];

    if (custoPm != null && custoPm > 0) {
      final combatente = state.filaIniciativa.firstWhere(
        (c) => c.id == efeito.combatenteId,
        orElse: () => state.combatenteAtual!,
      );

      if (combatente.pmAtual < custoPm) {
        emit(
          state.copyWith(
            logCombate: [
              ...state.logCombate,
              "⚠️ ${combatente.nome} não tem PM suficiente (${combatente.pmAtual} PM) para ativar ${efeito.nome} ($custoPm PM)!",
            ],
          ),
        );
        return;
      }

      novaFila = novaFila.map((c) {
        if (c.id == combatente.id) {
          return c.copyWith(pmAtual: c.pmAtual - custoPm);
        }
        return c;
      }).toList();
      novosLogs.add("✨ ${combatente.nome} ativou o efeito '${efeito.nome}' gastando $custoPm PM.");
    } else {
      novosLogs.add("✨ Efeito '${efeito.nome}' ativado (${efeito.descricaoEfeito}).");
    }

    emit(
      state.copyWith(
        filaIniciativa: novaFila,
        efeitosAtivos: [...state.efeitosAtivos, efeito],
        logCombate: [...state.logCombate, ...novosLogs],
      ),
    );
  }

  /// Remove um efeito ativo pelo ID
  void removerEfeitoAtivo(String efeitoId) {
    final efeito = state.efeitosAtivos.where((e) => e.id == efeitoId).firstOrNull;
    if (efeito == null) return;

    emit(
      state.copyWith(
        efeitosAtivos: state.efeitosAtivos.where((e) => e.id != efeitoId).toList(),
        logCombate: [
          ...state.logCombate,
          "❌ Efeito '${efeito.nome}' foi removido.",
        ],
      ),
    );
  }

  /// 12. IA Tática do Bot: move-se no grid em direção ao herói se necessário e agride
  void executarTurnoBot() {
    final bot = state.combatenteAtual;
    if (bot == null || !bot.podeAgir) {
      proximoTurno();
      return;
    }

    final heroiAlvo = state.filaIniciativa.firstWhere(
      (c) => c.time == TimeCombatente.heroi && c.pvAtual > 0,
      orElse: () => state.filaIniciativa.first,
    );

    final posBot = state.posicoesCombatentes[bot.id];
    final posHeroi = state.posicoesCombatentes[heroiAlvo.id];
    final arma = bot.armas.isNotEmpty ? bot.armas.first : null;

    // 1. Se tem arma corpo a corpo e não está adjacente ao herói, move-se em direção a ele
    if (posBot != null &&
        posHeroi != null &&
        arma != null &&
        arma.ehCorpoACorpo &&
        !posBot.ehAdjacenteArea(
          posHeroi,
          tamanhoEsta: bot.tamanhoQuadrados,
          tamanhoOutra: heroiAlvo.tamanhoQuadrados,
        )) {
      if (state.temAcaoMovimento) {
        final alcancaveis = MovimentoEngine.calcularAlcancaveis(
          mapa: state.mapaGrid,
          inicio: posBot,
          deslocamentoMaximoMetros: state.deslocamentoRestanteMetros > 0
              ? state.deslocamentoRestanteMetros
              : bot.deslocamentoEfetivoTurnoMetros,
          posicoesCombatentes: state.posicoesCombatentes,
          combatentesPorId: {for (var c in state.filaIniciativa) c.id: c},
          combatenteAtivoId: bot.id,
        );

        // Seleciona a célula válida que mais aproxima o bot do herói
        Posicao2D? melhorDestino;
        int menorDistancia = posBot.distanciaParaArea(
          posHeroi,
          tamanhoEsta: bot.tamanhoQuadrados,
          tamanhoOutra: heroiAlvo.tamanhoQuadrados,
        );

        for (final destino in alcancaveis.destinosValidos) {
          final dist = destino.distanciaParaArea(
            posHeroi,
            tamanhoEsta: bot.tamanhoQuadrados,
            tamanhoOutra: heroiAlvo.tamanhoQuadrados,
          );
          if (dist < menorDistancia) {
            menorDistancia = dist;
            melhorDestino = destino;
          }
        }

        if (melhorDestino != null) {
          moverCombatente(
            bot.id,
            melhorDestino,
            custo: alcancaveis.custosMetros[melhorDestino],
          );
        }
      }
    }

    // 2. Se tiver ação padrão, verifica se tem alcance e agride
    final posBotFinal = state.posicoesCombatentes[bot.id];
    if (arma != null && state.acoesPadraoRestantes > 0) {
      final bool podeAtacar =
          !arma.ehCorpoACorpo ||
          (posBotFinal != null &&
              posHeroi != null &&
              posBotFinal.ehAdjacenteArea(
                posHeroi,
                tamanhoEsta: bot.tamanhoQuadrados,
                tamanhoOutra: heroiAlvo.tamanhoQuadrados,
              ));

      if (podeAtacar) {
        executarAtaque(defensor: heroiAlvo, arma: arma);
      } else {
        emit(
          state.copyWith(
            logCombate: [
              ...state.logCombate,
              "🛡️ ${bot.nome} aproximou-se, mas ainda não possui alcance para golpear.",
            ],
          ),
        );
      }
    } else {
      emit(
        state.copyWith(
          logCombate: [
            ...state.logCombate,
            "💤 ${bot.nome} aguarda atentamente.",
          ],
        ),
      );
    }

    proximoTurno();
  }

  /// Executa habilidade especial de um [CombatenteMonstro], controlando PM, ação e recarga.
  void usarHabilidadeMonstro(
    HabilidadeMonstro habilidade, {
    Combatente? alvo,
    int? valorDanoOuCura,
    TipoDano? tipoDano,
    bool ehCura = false,
    bool ehLuz = false,
  }) {
    final atual = state.combatenteAtual;
    if (atual is! CombatenteMonstro) return;

    if (atual.habilidadeEmRecarga(habilidade.nome)) {
      emit(
        state.copyWith(
          logCombate: [
            ...state.logCombate,
            "⏳ ${habilidade.nome} precisa ser recarregada (ação de ${habilidade.recarga ?? 'recarga'}) antes de ser usada novamente!",
          ],
        ),
      );
      return;
    }

    final custoPm = habilidade.custoPm;
    if (atual.pmAtual < custoPm) {
      emit(
        state.copyWith(
          logCombate: [
            ...state.logCombate,
            "⚠️ ${atual.nome} não possui PM suficiente para ${habilidade.nome} (exige $custoPm PM).",
          ],
        ),
      );
      return;
    }

    final tipoAcao = _parseTipoAcao(habilidade.acao);
    if (tipoAcao != null && !gastarAcao(tipoAcao)) {
      emit(
        state.copyWith(
          logCombate: [
            ...state.logCombate,
            "⚠️ ${atual.nome} não possui ação (${tipoAcao.label}) para usar ${habilidade.nome}!",
          ],
        ),
      );
      return;
    }

    CombatenteMonstro atualizado = atual.copyWith(
      pmAtual: atual.pmAtual - custoPm,
    );
    if (habilidade.recarga != null && habilidade.recarga!.trim().isNotEmpty) {
      atualizado = atualizado.marcarHabilidadeEmRecarga(habilidade.nome);
    }

    List<Combatente> novaFila = state.filaIniciativa.map((c) {
      return c.id == atual.id ? atualizado : c;
    }).toList();

    final logs = <String>[
      "🔥 ${atual.nome} usou ${habilidade.nome}${custoPm > 0 ? ' ($custoPm PM)' : ''}"
          "${habilidade.recarga != null ? ' [Entrou em recarga: ${habilidade.recarga}]' : ''}.",
    ];

    if (alvo != null && valorDanoOuCura != null && valorDanoOuCura > 0) {
      novaFila = novaFila.map((c) {
        if (c.id == alvo.id) {
          if (ehCura) {
            final res = c.aplicarCura(valorDanoOuCura, ehLuz: ehLuz);
            logs.add("💚 ${alvo.nome} afetado por cura de ${habilidade.nome}.");
            return res;
          } else {
            final res = c.aplicarDano(valorDanoOuCura, tipo: tipoDano);
            final danoEfetivo = c.pvAtual - res.pvAtual;
            logs.add("💥 ${alvo.nome} sofreu ${danoEfetivo >= 0 ? danoEfetivo : 0} de dano (${habilidade.nome}).");
            return res;
          }
        }
        return c;
      }).toList();
    }

    final statusFinal = _engine.verificarFimDeCombate(novaFila);
    emit(
      state.copyWith(
        filaIniciativa: novaFila,
        statusCombate: statusFinal,
        logCombate: [...state.logCombate, ...logs],
      ),
    );
  }

  /// Recarrega habilidade de [CombatenteMonstro] gastando a ação especificada na ficha.
  void recarregarHabilidadeMonstro(HabilidadeMonstro habilidade) {
    final atual = state.combatenteAtual;
    if (atual is! CombatenteMonstro) return;
    if (!atual.habilidadeEmRecarga(habilidade.nome)) return;

    final tipoAcao = _parseTipoAcao(habilidade.recarga ?? 'movimento') ??
        TipoAcao.movimento;
    if (!gastarAcao(tipoAcao)) {
      emit(
        state.copyWith(
          logCombate: [
            ...state.logCombate,
            "⚠️ ${atual.nome} não possui ação (${tipoAcao.label}) para recarregar ${habilidade.nome}!",
          ],
        ),
      );
      return;
    }

    final recarregado = atual.recarregarHabilidade(habilidade.nome);
    final novaFila = state.filaIniciativa.map((c) {
      return c.id == atual.id ? recarregado : c;
    }).toList();

    emit(
      state.copyWith(
        filaIniciativa: novaFila,
        logCombate: [
          ...state.logCombate,
          "🔄 ${atual.nome} gastou ação de ${tipoAcao.label} e recarregou ${habilidade.nome}!",
        ],
      ),
    );
  }

  TipoAcao? _parseTipoAcao(String? acaoRaw) {
    if (acaoRaw == null) return null;
    final n = acaoRaw.trim().toLowerCase();
    if (n.isEmpty || n.contains('passiva')) return null;
    if (n.contains('completa')) return TipoAcao.completa;
    if (n.contains('movimento')) return TipoAcao.movimento;
    if (n.contains('livre')) return TipoAcao.livre;
    if (n.contains('reac') || n.contains('reaç')) return TipoAcao.reacao;
    return TipoAcao.padrao;
  }
}
