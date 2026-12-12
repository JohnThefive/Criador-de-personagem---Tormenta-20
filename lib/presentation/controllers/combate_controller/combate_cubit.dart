import 'dart:math';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../domain/entities/equipamento/arma.dart';
import '../../../domain/entities/combate/area_persistente_combate.dart';
import '../../../domain/entities/combate/combatente.dart';
import '../../../domain/entities/combate/efeito_ativo_combate.dart';
import '../../../domain/entities/combate/grid_tatico.dart';
import '../../../domain/entities/combate/monstro.dart';
import '../../../domain/entities/combate/tipo_acao.dart';
import '../../../domain/entities/combate/tipo_dano.dart';
import '../../../domain/services/powers_service/effect_engine.dart';
import '../../../domain/entities/habilidades/modelos_habilidade_duracao.dart';
import '../../../domain/services/combate_services/calcular_stats_combatente.dart';
import '../../../domain/services/combate_services/calculadora_tatica_t20.dart';
import '../../../domain/services/combate_services/combate_engine.dart';
import '../../../domain/services/combate_services/motor_reacao_service.dart';
import '../../../domain/services/combate_services/gerenciador_duracao_combate.dart';
import '../../../domain/services/combate_services/movimento_engine.dart';
import '../../../domain/services/combate_services/resolver_magia_service.dart';
import '../../../domain/services/combate_services/seletor_alvo_magia_service.dart';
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
  final Map<String, Set<String>> _alvosFintadosPorAtacante = {};
  final Map<String, int> _rodadaFintaPorPar = {};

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
    Random? random,
  }) {
    if (participantes.isEmpty) return;
    _alvosFintadosPorAtacante.clear();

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

    // Posicionamento inicial se não fornecido (Heróis à esquerda, Inimigos em posições aleatórias livres à direita)
    final posicoes = <String, Posicao2D>{};
    if (posicoesIniciais != null) {
      posicoes.addAll(posicoesIniciais);
    } else {
      final rng = random ?? Random();
      final ocupadas = <Posicao2D>{};

      bool areaLivre(Posicao2D origem, int span) {
        if (!gridPadrao.areaDentroDosLimites(origem, span)) return false;
        for (int dx = 0; dx < span; dx++) {
          for (int dy = 0; dy < span; dy++) {
            final c = Posicao2D(origem.x + dx, origem.y + dy);
            if (ocupadas.contains(c) ||
                gridPadrao.obterTerreno(c) == TipoTerreno.obstaculo) {
              return false;
            }
          }
        }
        return true;
      }

      void marcarOcupada(Posicao2D origem, int span) {
        for (int dx = 0; dx < span; dx++) {
          for (int dy = 0; dy < span; dy++) {
            ocupadas.add(Posicao2D(origem.x + dx, origem.y + dy));
          }
        }
      }

      int yHeroi = 3;
      for (final p in participantes.where((p) => p.time == TimeCombatente.heroi)) {
        final span = p.tamanhoQuadrados;
        final candidatosHeroi = <Posicao2D>[
          Posicao2D(1, yHeroi.clamp(0, max(0, gridPadrao.altura - span))),
          for (int x = 0; x <= min(2, max(0, gridPadrao.largura - span)); x++)
            for (int y = 0; y <= max(0, gridPadrao.altura - span); y++)
              Posicao2D(x, y),
        ];
        final escolhido = candidatosHeroi.firstWhere(
          (pos) => areaLivre(pos, span),
          orElse: () => Posicao2D(0, min(yHeroi, max(0, gridPadrao.altura - span))),
        );
        posicoes[p.id] = escolhido;
        marcarOcupada(escolhido, span);
        yHeroi += span;
      }

      final xMinInimigo = min(
        max(3, gridPadrao.largura ~/ 2),
        max(0, gridPadrao.largura - 1),
      );
      for (final p in participantes.where((p) => p.time == TimeCombatente.inimigo)) {
        final span = p.tamanhoQuadrados;
        final maxX = max(0, gridPadrao.largura - span);
        final maxY = max(0, gridPadrao.altura - span);
        final candidatosDireita = <Posicao2D>[
          for (int x = min(xMinInimigo, maxX); x <= maxX; x++)
            for (int y = 0; y <= maxY; y++) Posicao2D(x, y),
        ]..shuffle(rng);

        Posicao2D? escolhido = candidatosDireita
            .where((pos) => areaLivre(pos, span))
            .firstOrNull;
        if (escolhido == null) {
          final fallback = <Posicao2D>[
            for (int x = 0; x <= maxX; x++)
              for (int y = 0; y <= maxY; y++) Posicao2D(x, y),
          ]..shuffle(rng);
          escolhido =
              fallback.where((pos) => areaLivre(pos, span)).firstOrNull ??
                  Posicao2D(maxX, maxY);
        }
        posicoes[p.id] = escolhido;
        marcarOcupada(escolhido, span);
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
    List<Combatente> filaInicial = List.from(filaOrdenada);
    int rodadaInicial = 1;
    int indiceInicial = 0;
    final logsSurpresaInicial = <String>[];

    // R69/R70: Pula combatentes surpreendidos (e inativos) no início da Rodada 1
    int verificados = 0;
    while (verificados < filaInicial.length) {
      final c = filaInicial[indiceInicial];
      if (rodadaInicial == 1 && c.ehSurpreendido && !c.imuneASurpresa) {
        logsSurpresaInicial.add(
          "⚡ ${c.nome} está SURPREENDIDO e não age na 1ª rodada (R69/R70)!",
        );
        indiceInicial++;
        verificados++;
        if (indiceInicial >= filaInicial.length) {
          indiceInicial = 0;
          rodadaInicial = 2;
          filaInicial = filaInicial
              .map(
                (x) => x.ehSurpreendido
                    ? x.copyWith(
                        condicoesAtivas: x.condicoesAtivas
                            .where(
                              (cond) => cond != CondicaoCombatente.surpreendido,
                            )
                            .toList(),
                      )
                    : x,
              )
              .toList();
          break;
        }
        continue;
      }
      if (!c.podeAgir && filaInicial.any((x) => x.podeAgir)) {
        indiceInicial = (indiceInicial + 1) % filaInicial.length;
        verificados++;
        continue;
      }
      break;
    }

    final primeiro = filaInicial[indiceInicial];

    final novoLog = [
      "⚔️ Combate iniciado! Rodada $rodadaInicial.",
      ...filaInicial.map(
        (c) => "• ${c.nome} (${c.time.name}): Iniciativa ${c.iniciativaValor}",
      ),
      ...logsSurpresaInicial,
      "👉 É o turno de ${primeiro.nome}.",
    ];

    emit(
      state.copyWith(
        filaIniciativa: filaInicial,
        rodadaAtual: rodadaInicial,
        indiceTurnoAtual: indiceInicial,
        acoesPadraoRestantes: primeiro.podeAgir ? 1 : 0,
        acoesMovimentoRestantes: primeiro.podeAgir ? 1 : 0,
        deslocamentoRestanteMetros: primeiro.podeAgir
            ? primeiro.deslocamentoEfetivoTurnoMetros
            : 0.0,
        mirouNesteTurno: false,
        ataqueNaoLetalAtivo: false,
        modoMovimentoAtivo: false,
        mapaGrid: gridPadrao,
        posicoesCombatentes: posicoes,
        celulasAlcancaveis: const {},
        custosMovimento: const {},
        statusCombate: _engine.verificarFimDeCombate(filaInicial),
        logCombate: novoLog,
        limparUltimoAtaque: true,
      ),
    );

    onEventoTurnClock?.call(
      TurnoIniciado(personagemId: primeiro.id, rodada: rodadaInicial),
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

  double _deslocamentoDisponivelParaMover(Combatente c) {
    if (state.deslocamentoRestanteMetros > 0) {
      return state.deslocamentoRestanteMetros;
    }
    if (state.temAcaoMovimento) {
      return c.deslocamentoEfetivoTurnoMetros;
    }
    return 0.0;
  }

  List<Combatente> _consumirFintaAposAtaque(
    List<Combatente> fila,
    String atacanteId,
    String defensorId,
  ) {
    final alvos = _alvosFintadosPorAtacante[atacanteId];
    if (alvos == null || !alvos.remove(defensorId)) return fila;
    if (alvos.isEmpty) _alvosFintadosPorAtacante.remove(atacanteId);
    return fila.map((c) {
      if (c.id != defensorId || !c.estaDesprevenido) return c;
      return c.copyWith(
        condicoesAtivas: c.condicoesAtivas
            .where((cond) => cond != CondicaoCombatente.desprevenido)
            .toList(),
      );
    }).toList();
  }

  bool _caminhoInvestidaLivre({
    required Posicao2D origem,
    required Posicao2D destino,
    required int tamanhoAtacante,
    required Set<Posicao2D> ocupadasPorOutros,
    required List<Barreira> barreiras,
  }) {
    if (tamanhoAtacante == 1 &&
        !_geometriaGrid.temLinhaDeEfeito(
          origem: origem,
          destinoCelula: destino,
          barreiras: barreiras,
        )) {
      return false;
    }
    final dx = destino.x - origem.x;
    final dy = destino.y - origem.y;
    final passos = max(dx.abs(), dy.abs()) * 4;
    if (passos == 0) return false;
    final visitadas = <Posicao2D>{};
    for (int i = 1; i <= passos; i++) {
      final t = i / passos;
      final px = (origem.x + 0.5 + dx * t).floor();
      final py = (origem.y + 0.5 + dy * t).floor();
      final pos = Posicao2D(px, py);
      if (pos == origem || !visitadas.add(pos)) continue;
      for (final cel in pos.celulasOcupadas(tamanhoAtacante)) {
        if (!state.mapaGrid.dentroDosLimites(cel)) return false;
        final terreno = state.mapaGrid.obterTerreno(cel);
        if (terreno == TipoTerreno.obstaculo ||
            terreno == TipoTerreno.dificil) {
          return false;
        }
        if (ocupadasPorOutros.contains(cel)) return false;
      }
    }
    return true;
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

    final deslocamentoDisponivel = _deslocamentoDisponivelParaMover(atual);
    if (deslocamentoDisponivel <= 0) {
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
      deslocamentoMaximoMetros: deslocamentoDisponivel,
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
    final combatente = state.filaIniciativa
        .where((c) => c.id == combatenteId)
        .firstOrNull;
    final posAtual = state.posicoesCombatentes[combatenteId];
    if (combatente == null || posAtual == null) return;

    final double custoGasto;
    final jaValidadoNoModo =
        combatenteId == state.combatenteAtual?.id &&
        state.celulasAlcancaveis.contains(destino);
    if (jaValidadoNoModo) {
      custoGasto = state.custosMovimento[destino] ?? custo ?? 0.0;
    } else {
      final deslocamentoDisponivel = _deslocamentoDisponivelParaMover(
        combatente,
      );
      if (deslocamentoDisponivel <= 0) return;
      final resultado = MovimentoEngine.calcularAlcancaveis(
        mapa: state.mapaGrid,
        inicio: posAtual,
        deslocamentoMaximoMetros: deslocamentoDisponivel,
        posicoesCombatentes: state.posicoesCombatentes,
        combatentesPorId: {for (final c in state.filaIniciativa) c.id: c},
        combatenteAtivoId: combatenteId,
      );
      if (!resultado.destinosValidos.contains(destino)) {
        emit(
          state.copyWith(
            logCombate: [
              ...state.logCombate,
              "⚠️ ${combatente.nome} não pode se mover para $destino (bloqueado ou fora do deslocamento).",
            ],
          ),
        );
        return;
      }
      custoGasto = resultado.custosMetros[destino] ?? 0.0;
    }

    // Consome Ação de Movimento ou converte Ação Padrão em Movimento recarregando o deslocamento
    double orcamentoAtual = state.deslocamentoRestanteMetros;
    if (orcamentoAtual <= 0 || custoGasto > orcamentoAtual + 0.001) {
      if (!gastarAcao(TipoAcao.movimento)) return;
      orcamentoAtual = combatente.deslocamentoEfetivoTurnoMetros;
    } else if (state.acoesMovimentoRestantes > 0) {
      gastarAcao(TipoAcao.movimento);
    }

    final novoRestante = (orcamentoAtual - custoGasto).clamp(0.0, 99.0);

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
    final consumiuMovimentoOriginal = state.acoesMovimentoRestantes > 0;
    if (!gastarAcao(TipoAcao.movimento)) return;

    emit(
      state.copyWith(
        mirouNesteTurno: true,
        deslocamentoRestanteMetros: consumiuMovimentoOriginal
            ? 0.0
            : state.deslocamentoRestanteMetros,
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

  /// Recarrega uma arma de disparo (Seção 8.3: Besta Leve/Funda = Movimento; Besta Pesada/Fogo = Padrão).
  bool recarregarArma(Arma arma) {
    final ator = state.combatenteAtual;
    if (ator == null) return false;
    final chave = '${ator.id}:${arma.key}';
    if (!state.armasDescarregadas.contains(chave)) return true;

    final acao = arma.acaoRecarga;
    if (acao != TipoAcao.livre && !gastarAcao(acao)) {
      emit(
        state.copyWith(
          logCombate: [
            ...state.logCombate,
            "⚠️ ${ator.nome} não possui Ação de ${acao.label} para recarregar ${arma.nome}.",
          ],
        ),
      );
      return false;
    }

    final novas = Set<String>.from(state.armasDescarregadas)..remove(chave);
    emit(
      state.copyWith(
        armasDescarregadas: novas,
        logCombate: [
          ...state.logCombate,
          "🔄 ${ator.nome} recarregou ${arma.nome} (Ação de ${acao.label}).",
        ],
      ),
    );
    return true;
  }

  void executarAtaque({
    required Combatente defensor,
    required Arma arma,
    bool alvoEngajadoEmCorpoACorpo = false,
    bool? coberturaLeve,
    bool coberturaTotal = false,
    bool camuflagemLeve = false,
    bool? camuflagemTotal,
    int bonusAtaqueExtra = 0,
    int bonusDanoExtra = 0,
    bool ehAtaqueAdicional = false,
    int custoPm = 0,
    bool permitirJanelaReacao = false,
    bool avancarTurnoAposReacao = false,
  }) {
    final atacante = state.combatenteAtual;
    if (atacante == null) return;

    if (custoPm > 0 && atacante.pmAtual < custoPm) {
      emit(
        state.copyWith(
          logCombate: [
            ...state.logCombate,
            "⚠️ ${atacante.nome} não possui PM suficiente ($custoPm PM exigidos, tem ${atacante.pmAtual} PM)!",
          ],
        ),
      );
      return;
    }

    // Validação de Alcance no Grid Tático do T20 (corpo a corpo e distância)
    final posAtacante = state.posicoesCombatentes[atacante.id];
    final posDefensor = state.posicoesCombatentes[defensor.id];
    if (posAtacante != null && posDefensor != null) {
      final distMetros = posAtacante.distanciaMetrosAreas(
        posDefensor,
        tamanhoEsta: atacante.tamanhoQuadrados,
        tamanhoOutra: defensor.tamanhoQuadrados,
      );
      final alcanceMax = arma.alcanceMetros;
      final alcanceMin = arma.alcanceMinimoMetros;
      if (alcanceMin > 0 && distMetros < alcanceMin - 0.001) {
        emit(
          state.copyWith(
            logCombate: [
              ...state.logCombate,
              "⚠️ ${defensor.nome} está adjacente (${distMetros.toStringAsFixed(1)}m)! ${arma.nome} é Alongada e exige ${alcanceMin.toStringAsFixed(1)}m (não pode atacar alvos adjacentes).",
            ],
          ),
        );
        return;
      }
      if (distMetros > alcanceMax + 0.001) {
        emit(
          state.copyWith(
            logCombate: [
              ...state.logCombate,
              arma.ehCorpoACorpo
                  ? "⚠️ ${defensor.nome} está fora de alcance (${distMetros.toStringAsFixed(1)}m)! ${arma.nome} exige ${alcanceMax.toStringAsFixed(1)}m. Use a Ação de Movimento para se aproximar."
                  : "⚠️ ${defensor.nome} está fora de alcance (${distMetros.toStringAsFixed(1)}m > ${alcanceMax.toStringAsFixed(1)}m) para ${arma.nome} (${arma.alcance})!",
            ],
          ),
        );
        return;
      }
    }

    // Validação de Recarga e Munição (Seção 8)
    final chaveRecarga = '${atacante.id}:${arma.key}';
    if (arma.exigeRecarga && state.armasDescarregadas.contains(chaveRecarga)) {
      emit(
        state.copyWith(
          logCombate: [
            ...state.logCombate,
            "⚠️ ${arma.nome} está descarregada! Gaste Ação de ${arma.acaoRecarga.label} para recarregar antes de disparar.",
          ],
        ),
      );
      return;
    }
    final tipoMun = arma.tipoMunicaoAssociada;
    final deveConsumirMunicao = tipoMun != null &&
        atacante is CombatenteJogador &&
        atacante.ficha.municoes.any((m) => m.tipo == tipoMun);
    if (deveConsumirMunicao &&
        atacante.ficha.municaoEquipadaPara(arma) == null) {
      emit(
        state.copyWith(
          logCombate: [
            ...state.logCombate,
            "⚠️ ${atacante.nome} está sem ${tipoMun.nome} para disparar ${arma.nome}!",
          ],
        ),
      );
      return;
    }

    if (!ehAtaqueAdicional && !gastarAcao(TipoAcao.padrao)) {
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

    // Consome 1 unidade de munição (independente de acerto — Seção 8.1) e marca recarga se aplicável
    if (deveConsumirMunicao) {
      final fichaPosMun = atacante.ficha.consumirMunicaoParaArma(arma);
      if (fichaPosMun != null) {
        final filaComMun = state.filaIniciativa
            .map(
              (c) => c.id == atacante.id
                  ? atacante.copyWith(ficha: fichaPosMun)
                  : c,
            )
            .toList();
        emit(state.copyWith(filaIniciativa: filaComMun));
      }
    }
    if (arma.exigeRecarga) {
      emit(
        state.copyWith(
          armasDescarregadas: {...state.armasDescarregadas, chaveRecarga},
        ),
      );
    }
    // Seção 3.2: Golpe com Escudo suspende o bônus de Defesa do escudo até o próximo turno
    if (arma.key == 'golpe_escudo' &&
        atacante is CombatenteJogador &&
        atacante.ficha.bonusEscudo > 0) {
      final efEscudo = EfeitoAtivoCombate(
        id: 'escudo_suspenso_${atacante.id}',
        nome: 'Escudo sem Defesa (Golpe com Escudo)',
        descricaoEfeito:
            '-${atacante.ficha.bonusEscudo} Defesa até o próximo turno',
        combatenteId: atacante.id,
        rodadasRestantes: 1,
        modificadores: [
          ModificadorStatEfeito(
            alvo: AlvoStatEfeito.defesa,
            valor: -atacante.ficha.bonusEscudo,
          ),
        ],
      );
      final outrosEf = state.efeitosAtivos
          .where((e) => e.id != efEscudo.id)
          .toList();
      emit(state.copyWith(efeitosAtivos: [...outrosEf, efEscudo]));
    }

    final hooks = consumirHooksAtaque(atacante.id, arma);
    final statsAtacante = CalcularStatsCombatente.calcular(
      atacante,
      state.efeitosAtivos,
    );
    final statsDefensor = CalcularStatsCombatente.calcular(
      defensor,
      state.efeitosAtivos,
    );
    final deltaPericiaAtq = arma.ehCorpoACorpo
        ? (statsAtacante.modLuta - atacante.modLuta)
        : (statsAtacante.modPontaria - atacante.modPontaria);
    final deltaDanoFor =
        (atacante is! CombatenteMonstro && arma.somaForcaAoDano)
            ? (statsAtacante.modForca - atacante.modForca)
            : 0;
    final bool coberturaLeveEfetiva =
        coberturaLeve ??
        (posAtacante != null &&
            posDefensor != null &&
            CalculadoraTaticaT20.temCoberturaLeve(
              defensor: posDefensor,
              atacante: posAtacante,
              mapaGrid: state.mapaGrid,
            ));
    final bool camuflagemTotalEfetiva =
        camuflagemTotal ?? defensor.estaInvisivel;
    final resultado = _engine.executarAtaque(
      atacante: atacante,
      defensor: defensor,
      arma: arma,
      alvoEngajadoEmCorpoACorpo: alvoEngajadoEmCorpoACorpo,
      mirou: state.mirouNesteTurno,
      ataqueNaoLetal: state.ataqueNaoLetalAtivo,
      coberturaLeve: coberturaLeveEfetiva,
      coberturaTotal: coberturaTotal,
      camuflagemLeve: camuflagemLeve,
      camuflagemTotal: camuflagemTotalEfetiva,
      bonusAtaqueExtra:
          bonusAtaqueExtra +
          hooks.ataque +
          statsAtacante.bonusAtaque +
          deltaPericiaAtq,
      bonusDanoExtra:
          bonusDanoExtra + hooks.dano + statsAtacante.bonusDano + deltaDanoFor,
      bonusDefesaDefensorExtra: statsDefensor.defesa - defensor.defesa,
    );

    // Janela de Reação Defensiva (T20): só pausa se o herói defensor REALMENTE
    // tiver uma reação defensiva na ficha (Campo de Força, Durão, Armadura Arcana, etc.) e PM!
    if (permitirJanelaReacao &&
        resultado.acerto &&
        resultado.danoTotal > 0 &&
        defensor is CombatenteJogador &&
        defensor.time == TimeCombatente.heroi) {
      final opcoesReacao = MotorReacaoService.opcoesParaHeroi(
        defensor.ficha,
        pmAtual: defensor.pmAtual,
        ehCorpoACorpo: arma.ehCorpoACorpo,
      );
      if (opcoesReacao.isNotEmpty) {
        emit(
          state.copyWith(
            reacaoPendente: ReacaoPendenteCombate(
              atacanteId: atacante.id,
              atacanteNome: atacante.nome,
              defensorId: defensor.id,
              defensorNome: defensor.nome,
              armaNome: arma.nome,
              totalAtaque: resultado.totalAtaque,
              defesaAlvo: resultado.defesaAlvo,
              danoBruto: resultado.danoTotal,
              rdExtraDefensor: statsDefensor.rdExtra,
              ehCorpoACorpo: arma.ehCorpoACorpo,
              resultadoAtaque: resultado,
              opcoes: opcoesReacao,
              avancarTurnoAposResolver: avancarTurnoAposReacao,
            ),
            logCombate: [
              ...state.logCombate,
              '⚡ ${atacante.nome} acertou ${defensor.nome} (${resultado.totalAtaque} vs DEF ${resultado.defesaAlvo} • ${resultado.danoTotal} dano) — aguardando reação defensiva!',
            ],
          ),
        );
        return;
      }
    }

    // Aplica o dano no defensor e desconta PM do atacante (se Ataque Especial / Ataque Extra / Golpe Divino etc.)
    List<Combatente> novaFila = custoPm > 0
        ? state.filaIniciativa
            .map(
              (c) => c.id == atacante.id
                  ? c.copyWith(pmAtual: max(0, c.pmAtual - custoPm))
                  : c,
            )
            .toList()
        : state.filaIniciativa;
    var novasPosicoes = state.posicoesCombatentes;
    final logsExtrasInvocacao = <String>[];
    bool defensorMorreu = false;
    if (resultado.acerto && resultado.danoTotal > 0) {
      novaFila = novaFila.map((c) {
        if (c.id == defensor.id) {
          final ferido = resultado.aplicarAo(
            c,
            naoLetal: state.ataqueNaoLetalAtivo || arma.ehDanoNaoLetalPadrao,
            rdExtra: statsDefensor.rdExtra,
          );
          if (ferido.estaMorto && !c.estaMorto) {
            defensorMorreu = true;
          }
          return ferido;
        }
        return c;
      }).toList();
    }
    novaFila = _consumirFintaAposAtaque(novaFila, atacante.id, defensor.id);

    // Invocação ao chegar a 0 PV ou morrer desaparece automaticamente da fila e do grid
    final invocacaoEliminada = novaFila
        .whereType<CombatenteInvocacao>()
        .where((inv) => inv.pvAtual <= 0 || inv.estaMorto)
        .map((inv) => inv.id)
        .toSet();
    int indiceAjustado = state.indiceTurnoAtual;
    if (invocacaoEliminada.isNotEmpty) {
      final idAtualAntes = state.combatenteAtual?.id;
      for (final c in novaFila.where((c) => invocacaoEliminada.contains(c.id))) {
        logsExtrasInvocacao.add(
          '💨 ${c.nome} desapareceu ao chegar a 0 PV.',
        );
      }
      novaFila =
          novaFila.where((c) => !invocacaoEliminada.contains(c.id)).toList();
      novasPosicoes = Map<String, Posicao2D>.from(novasPosicoes)
        ..removeWhere((k, _) => invocacaoEliminada.contains(k));
      if (novaFila.isNotEmpty && idAtualAntes != null) {
        final idx = novaFila.indexWhere((c) => c.id == idAtualAntes);
        indiceAjustado =
            idx >= 0 ? idx : state.indiceTurnoAtual.clamp(0, novaFila.length - 1);
      } else {
        indiceAjustado = 0;
      }
    }

    if (defensorMorreu) {
      onEventoTurnClock?.call(PersonagemMorreu(defensor.id));
    }

    final statusFinal = _engine.verificarFimDeCombate(novaFila);

    final novoLog = [
      ...state.logCombate,
      resultado.logResumo,
      if (resultado.acerto) "💥 ${resultado.detalheDano}",
      ...logsExtrasInvocacao,
    ];

    if (statusFinal == StatusCombate.vitoria) {
      novoLog.add("🏆 VITÓRIA! Todos os oponentes foram derrotados!");
    } else if (statusFinal == StatusCombate.derrota) {
      novoLog.add("💀 DERROTA! Todos os heróis caíram em combate!");
    }

    emit(
      state.copyWith(
        filaIniciativa: novaFila,
        indiceTurnoAtual: indiceAjustado,
        posicoesCombatentes: novasPosicoes,
        ultimoResultadoAtaque: resultado,
        statusCombate: statusFinal,
        logCombate: novoLog,
      ),
    );
  }

  /// 7b. Executa a ação padrão Fintar (Enganação vs Reflexos, alcance curto 9m)
  void executarFintar({
    required Combatente defensor,
    int? d20Enganacao,
    int? d20Reflexos,
  }) {
    final atacante = state.combatenteAtual;
    if (atacante == null) return;

    final posAtacante = state.posicoesCombatentes[atacante.id];
    final posDefensor = state.posicoesCombatentes[defensor.id];
    if (posAtacante != null && posDefensor != null) {
      final distMetros = posAtacante.distanciaMetrosAreas(
        posDefensor,
        tamanhoEsta: atacante.tamanhoQuadrados,
        tamanhoOutra: defensor.tamanhoQuadrados,
      );
      if (distMetros > 9.0 + 0.001) {
        emit(
          state.copyWith(
            logCombate: [
              ...state.logCombate,
              "⚠️ ${defensor.nome} está fora do alcance curto (9.0m) para Fintar (${distMetros.toStringAsFixed(1)}m)!",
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
            "⚠️ ${atacante.nome} não possui Ação Padrão para Fintar!",
          ],
        ),
      );
      return;
    }

    final statsAtacante = CalcularStatsCombatente.calcular(
      atacante,
      state.efeitosAtivos,
    );
    final statsDefensor = CalcularStatsCombatente.calcular(
      defensor,
      state.efeitosAtivos,
    );
    int modEnganacao = 0;
    if (atacante is CombatenteJogador) {
      modEnganacao = statsAtacante.pericia('ENGANACAO', atributoChave: 'CAR');
    } else if (atacante is CombatenteMonstro) {
      for (final e in atacante.fichaMonstro.pericias.entries) {
        final k = e.key.toLowerCase();
        if (k == 'enganação' || k == 'enganacao') {
          modEnganacao = e.value;
          break;
        }
      }
    }

    final jaEstavaDesprevenido = defensor.estaDesprevenido;
    final resultado = _engine.executarFintar(
      atacante: atacante,
      defensor: defensor,
      d20Enganacao: d20Enganacao,
      d20Reflexos: d20Reflexos,
      modEnganacaoAtacante: modEnganacao,
      modReflexosDefensor: statsDefensor.modReflexos,
    );

    if (resultado.sucesso && !jaEstavaDesprevenido) {
      (_alvosFintadosPorAtacante[atacante.id] ??= <String>{}).add(defensor.id);
      _rodadaFintaPorPar['${atacante.id}->${defensor.id}'] = state.rodadaAtual;
    }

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

    if (atacante.estaCaido || atacante.estaAgarrado) {
      emit(
        state.copyWith(
          logCombate: [
            ...state.logCombate,
            "⚠️ ${atacante.nome} não pode Atropelar enquanto estiver ${atacante.estaAgarrado ? 'agarrado' : 'caído'}!",
          ],
        ),
      );
      return;
    }

    final posAtacante = state.posicoesCombatentes[atacante.id];
    final posDefensor = state.posicoesCombatentes[defensor.id];
    if (posAtacante != null && posDefensor != null) {
      final distMetros = posAtacante.distanciaMetrosAreas(
        posDefensor,
        tamanhoEsta: atacante.tamanhoQuadrados,
        tamanhoOutra: defensor.tamanhoQuadrados,
      );
      final alcanceMax = max(1.5, _deslocamentoDisponivelParaMover(atacante));
      if (distMetros > alcanceMax + 0.001) {
        emit(
          state.copyWith(
            logCombate: [
              ...state.logCombate,
              "⚠️ ${defensor.nome} está fora do alcance de movimento para Atropelar (${distMetros.toStringAsFixed(1)}m > ${alcanceMax.toStringAsFixed(1)}m)!",
            ],
          ),
        );
        return;
      }
    }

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

    if (atacante.estaCaido || atacante.estaAgarrado || atacante.estaLento) {
      final cond = atacante.estaAgarrado
          ? 'agarrado'
          : (atacante.estaCaido ? 'caído' : 'lento');
      emit(
        state.copyWith(
          logCombate: [
            ...state.logCombate,
            "⚠️ ${atacante.nome} não pode fazer Investida enquanto estiver $cond (regra T20)!",
          ],
        ),
      );
      return;
    }

    if (!arma.ehCorpoACorpo) {
      emit(
        state.copyWith(
          logCombate: [
            ...state.logCombate,
            "⚠️ Investida exige uma arma corpo a corpo (${arma.nome} é de ataque à distância)!",
          ],
        ),
      );
      return;
    }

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
    Posicao2D? melhorDestino;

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

      // Valida linha reta desobstruída (sem paredes, terreno difícil ou criaturas no trajeto)
      final celulasOcupadasPorOutros = <Posicao2D>{};
      for (final c in state.filaIniciativa) {
        if (c.id == atacante.id) continue;
        final posOutro = state.posicoesCombatentes[c.id];
        if (posOutro != null) {
          celulasOcupadasPorOutros.addAll(
            posOutro.celulasOcupadas(c.tamanhoQuadrados),
          );
        }
      }
      final barreiras = _geometriaGrid.construirBarreirasObstaculos(
        state.mapaGrid,
      );

      int melhorDistParaAtacante = 1 << 20;
      int melhorDistEuclid2 = 1 << 20;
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
          final distDeslocamento = posAtacante.distanciaMetrosAreas(
            candidato,
            tamanhoEsta: atacante.tamanhoQuadrados,
            tamanhoOutra: atacante.tamanhoQuadrados,
          );
          if (distDeslocamento > dobroDeslocamento + 0.001) continue;
          if (!_caminhoInvestidaLivre(
            origem: posAtacante,
            destino: candidato,
            tamanhoAtacante: atacante.tamanhoQuadrados,
            ocupadasPorOutros: celulasOcupadasPorOutros,
            barreiras: barreiras,
          )) {
            continue;
          }

          final dAtk = candidato.distanciaParaArea(
            posAtacante,
            tamanhoEsta: atacante.tamanhoQuadrados,
            tamanhoOutra: atacante.tamanhoQuadrados,
          );
          final dxE = candidato.x - posAtacante.x;
          final dyE = candidato.y - posAtacante.y;
          final dEuclid2 = dxE * dxE + dyE * dyE;
          if (dAtk < melhorDistParaAtacante ||
              (dAtk == melhorDistParaAtacante && dEuclid2 < melhorDistEuclid2)) {
            melhorDistParaAtacante = dAtk;
            melhorDistEuclid2 = dEuclid2;
            melhorDestino = candidato;
          }
        }
      }

      if (melhorDestino == null) {
        emit(
          state.copyWith(
            logCombate: [
              ...state.logCombate,
              "⚠️ Caminho bloqueado para Investida (obstáculo, terreno difícil ou criatura no trajeto)!",
            ],
          ),
        );
        return;
      }
    }

    gastarAcao(TipoAcao.completa);

    final novasPosicoes = Map<String, Posicao2D>.from(state.posicoesCombatentes);
    if (melhorDestino != null) {
      novasPosicoes[atacante.id] = melhorDestino;
    }

    final hooks = consumirHooksAtaque(atacante.id, arma);
    final statsAtacante = CalcularStatsCombatente.calcular(
      atacante,
      state.efeitosAtivos,
    );
    final statsDefensor = CalcularStatsCombatente.calcular(
      defensor,
      state.efeitosAtivos,
    );
    final deltaLutaInv = statsAtacante.modLuta - atacante.modLuta;
    final deltaForInv =
        (atacante is! CombatenteMonstro && arma.somaForcaAoDano)
            ? (statsAtacante.modForca - atacante.modForca)
            : 0;
    final resInvestida = _engine.executarInvestida(
      bonusAtaqueExtra:
          hooks.ataque + statsAtacante.bonusAtaque + deltaLutaInv,
      bonusDanoExtra: hooks.dano + statsAtacante.bonusDano + deltaForInv,
      bonusDefesaDefensorExtra: statsDefensor.defesa - defensor.defesa,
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
          final ferido = resInvestida.ataque.aplicarAo(
            c,
            rdExtra: statsDefensor.rdExtra,
          );
          if (ferido.estaMorto && !c.estaMorto) defensorMorreu = true;
          return ferido;
        }
        return c;
      }).toList();
    }
    novaFila = _consumirFintaAposAtaque(novaFila, atacante.id, defensor.id);

    if (defensorMorreu) {
      onEventoTurnClock?.call(PersonagemMorreu(defensor.id));
    }

    // R63: aplica penalidade de -2 na Defesa do atacante até o início do próximo turno dele
    final efeitoPenalidadeId = 'investida_def_${atacante.id}';
    final novosEfeitos = [
      ...state.efeitosAtivos.where((e) => e.id != efeitoPenalidadeId),
      EfeitoAtivoCombate(
        id: efeitoPenalidadeId,
        nome: 'Investida (-2 Defesa)',
        descricaoEfeito: '-2 na Defesa até o início do próximo turno (Investida).',
        combatenteId: atacante.id,
        conjuradorId: atacante.id,
        duracaoTipo: TipoDuracao.definida,
        unidadeDuracao: UnidadeDuracao.rodada,
        rodadasRestantes: 1,
        modificadores: const [
          ModificadorStatEfeito(alvo: AlvoStatEfeito.defesa, valor: -2),
        ],
      ),
    ];

    final statusFinal = _engine.verificarFimDeCombate(novaFila);

    emit(
      state.copyWith(
        filaIniciativa: novaFila,
        posicoesCombatentes: novasPosicoes,
        deslocamentoRestanteMetros: 0,
        ultimoResultadoAtaque: resInvestida.ataque,
        statusCombate: statusFinal,
        efeitosAtivos: novosEfeitos,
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

    final posAtacante = state.posicoesCombatentes[atacante.id];
    final posDefensor = state.posicoesCombatentes[defensor.id];
    if (posAtacante != null && posDefensor != null) {
      final distMetros = posAtacante.distanciaMetrosAreas(
        posDefensor,
        tamanhoEsta: atacante.tamanhoQuadrados,
        tamanhoOutra: defensor.tamanhoQuadrados,
      );
      final alcanceMax = armaAtacante.alcanceMetros;
      if (distMetros > alcanceMax + 0.001) {
        emit(
          state.copyWith(
            logCombate: [
              ...state.logCombate,
              "⚠️ ${defensor.nome} está fora de alcance (${distMetros.toStringAsFixed(1)}m > ${alcanceMax.toStringAsFixed(1)}m) para a manobra Quebrar com ${armaAtacante.nome}!",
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

  /// 8. Atrasar Ação (ou reordenar iniciativa preservando o ponteiro de turno)
  void atrasarIniciativa(int novaIniciativa) {
    final atual = state.combatenteAtual;
    if (atual == null) return;

    final indiceAntes = state.indiceTurnoAtual;
    final novaFila = _engine.atrasarIniciativa(
      filaAtual: state.filaIniciativa,
      combatenteId: atual.id,
      novaIniciativa: novaIniciativa,
    );
    final novoIndiceDoAtual = novaFila.indexWhere((c) => c.id == atual.id);
    if (novoIndiceDoAtual == -1) return;

    // Se o combatente atrasou para uma posição posterior na fila, o turno passa
    // para quem assumiu seu slot anterior; caso contrário, o ponteiro segue o próprio combatente.
    final bool passouTurno = novoIndiceDoAtual > indiceAntes;
    final int novoIndiceTurno = passouTurno
        ? indiceAntes.clamp(0, novaFila.length - 1)
        : novoIndiceDoAtual;
    final proximoAtivo = novaFila[novoIndiceTurno];

    if (passouTurno) {
      final novosEfeitos = state.efeitosAtivos
          .where((e) => e.id != 'investida_def_${proximoAtivo.id}')
          .toList();
      emit(
        state.copyWith(
          filaIniciativa: novaFila,
          indiceTurnoAtual: novoIndiceTurno,
          acoesPadraoRestantes: proximoAtivo.podeAgir ? 1 : 0,
          acoesMovimentoRestantes: proximoAtivo.podeAgir ? 1 : 0,
          deslocamentoRestanteMetros: proximoAtivo.podeAgir
              ? proximoAtivo.deslocamentoEfetivoTurnoMetros
              : 0.0,
          mirouNesteTurno: false,
          modoMovimentoAtivo: false,
          celulasAlcancaveis: const {},
          custosMovimento: const {},
          efeitosAtivos: novosEfeitos,
          logCombate: [
            ...state.logCombate,
            "⏳ ${atual.nome} atrasou sua iniciativa para $novaIniciativa. 👉 Turno de ${proximoAtivo.nome}.",
          ],
        ),
      );
      onEventoTurnClock?.call(
        TurnoIniciado(
          personagemId: proximoAtivo.id,
          rodada: state.rodadaAtual,
        ),
      );
    } else {
      emit(
        state.copyWith(
          filaIniciativa: novaFila,
          indiceTurnoAtual: novoIndiceTurno,
          logCombate: [
            ...state.logCombate,
            "⏳ ${atual.nome} ajustou sua iniciativa para $novaIniciativa.",
          ],
        ),
      );
    }
  }

  /// 9. Passa para o próximo turno, processa sangramento, pula surpreendidos/incapacitados e cicla rodada
  void proximoTurno() {
    if (state.filaIniciativa.isEmpty) return;

    int proximoIndex = state.indiceTurnoAtual;
    int novaRodada = state.rodadaAtual;
    List<Combatente> filaAtualizada = List.from(state.filaIniciativa);
    final novosLogs = <String>[];

    void limparSurpresaRodada2() {
      filaAtualizada = filaAtualizada
          .map(
            (c) => c.ehSurpreendido
                ? c.copyWith(
                    condicoesAtivas: c.condicoesAtivas
                        .where(
                          (cond) => cond != CondicaoCombatente.surpreendido,
                        )
                        .toList(),
                  )
                : c,
          )
          .toList();
    }

    // Expira Fintas criadas pelo combatente que está encerrando o turno em rodadas anteriores
    // (Regra T20 R61: dura até o fim do próximo turno do atacante)
    final combatenteEncerrando =
        (proximoIndex >= 0 && proximoIndex < filaAtualizada.length)
        ? filaAtualizada[proximoIndex]
        : null;
    if (combatenteEncerrando != null) {
      final fintados = _alvosFintadosPorAtacante[combatenteEncerrando.id];
      if (fintados != null && fintados.isNotEmpty) {
        final expirados = <String>{};
        for (final alvoId in fintados) {
          final chave = '${combatenteEncerrando.id}->$alvoId';
          final rodadaCriacao = _rodadaFintaPorPar[chave];
          if (rodadaCriacao != null && rodadaCriacao < state.rodadaAtual) {
            expirados.add(alvoId);
            _rodadaFintaPorPar.remove(chave);
          }
        }
        if (expirados.isNotEmpty) {
          fintados.removeAll(expirados);
          filaAtualizada = filaAtualizada.map((c) {
            if (!expirados.contains(c.id)) return c;
            novosLogs.add(
              "⏱️ Finta de ${combatenteEncerrando.nome} em ${c.nome} expirou (fim do próximo turno).",
            );
            return c.copyWith(
              condicoesAtivas: c.condicoesAtivas
                  .where((cond) => cond != CondicaoCombatente.desprevenido)
                  .toList(),
            );
          }).toList();
        }
      }
    }

    // Avança até encontrar um combatente capaz de agir, processando sangramento e
    // pulando múltiplos surpreendidos na 1ª rodada (R69/R70) ou mortos/inconscientes.
    final maxPassos = filaAtualizada.length * 2;
    int passos = 0;
    while (passos < maxPassos) {
      passos++;
      proximoIndex++;
      if (proximoIndex >= filaAtualizada.length) {
        proximoIndex = 0;
        novaRodada++;
        if (novaRodada >= 2) {
          limparSurpresaRodada2();
        }
      }

      var candidato = filaAtualizada[proximoIndex];

      // R69/R70: Surpreendidos pulam a 1ª rodada (salvo imunes a surpresa)
      if (novaRodada == 1 &&
          candidato.ehSurpreendido &&
          !candidato.imuneASurpresa) {
        novosLogs.add(
          "⚡ ${candidato.nome} está SURPREENDIDO e não age na 1ª rodada (R69/R70)!",
        );
        continue;
      }

      // Processa início do turno (ex: Teste de Sangramento / Estabilização R71)
      final (combatenteAposInicio, logInicio) = _engine.processarInicioTurno(
        candidato,
      );
      if (logInicio.isNotEmpty) {
        novosLogs.add(logInicio);
        filaAtualizada[proximoIndex] = combatenteAposInicio;
        candidato = combatenteAposInicio;
      }

      // Se o combate acabou após sangramento ou todos incapacitados, interrompe busca
      if (_engine.verificarFimDeCombate(filaAtualizada) !=
          StatusCombate.emAndamento) {
        break;
      }

      // Mortos ou inconscientes não recebem turno ativo quando há combatentes ativos
      if (!candidato.podeAgir) {
        if (filaAtualizada.any((c) => c.podeAgir)) {
          novosLogs.add(
            "⏭️ ${candidato.nome} [${candidato.estadoVida.label}] está incapacitado e pula o turno.",
          );
          continue;
        }
        break;
      }

      break;
    }

    final novoCombatente = filaAtualizada[proximoIndex];

    // Processa duração dos efeitos ativos (rodadas apenas; cena/dia expiram por evento)
    List<EfeitoAtivoCombate> novosEfeitos = state.efeitosAtivos
        .where((e) => e.id != 'investida_def_${novoCombatente.id}')
        .toList();
    if (novaRodada > state.rodadaAtual) {
      final rodadasPassadas = novaRodada - state.rodadaAtual;
      for (int r = 0; r < rodadasPassadas; r++) {
        final resRodada = GerenciadorDuracaoCombate.processarViradaDeRodada(
          novosEfeitos,
        );
        novosEfeitos = resRodada.efeitosRestantes;
        novosLogs.addAll(resRodada.logs);
        onEventoTurnClock?.call(RodadaAvancada(state.rodadaAtual + r + 1));
      }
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
        acoesPadraoRestantes: novoCombatente.podeAgir ? 1 : 0,
        acoesMovimentoRestantes: novoCombatente.podeAgir ? 1 : 0,
        deslocamentoRestanteMetros: novoCombatente.podeAgir
            ? novoCombatente.deslocamentoEfetivoTurnoMetros
            : 0.0,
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
  double calcularAlcanceMetrosMagia(AlcanceMagia alcance) =>
      SeletorAlvoMagiaService.alcanceMetros(alcance.tipo);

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

  /// Rola teste de resistência (Fortitude, Reflexos ou Vontade) de um alvo contra a CD de uma magia.
  ({
    bool passou,
    int d20,
    int bonus,
    int total,
    String pericia,
    bool anula,
    bool reduzMetade,
  }) _rolarTesteResistenciaMagia({
    required Combatente alvo,
    required ResistenciaMagia resistencia,
    required int cdMagia,
    Random? rng,
  }) {
    final tipoLower = (resistencia.tipoTeste ?? 'fortitude').toLowerCase();
    final statsAlvo = CalcularStatsCombatente.calcular(
      alvo,
      state.efeitosAtivos,
    );
    final String periciaLabel;
    final int bonus;
    if (tipoLower.contains('ref')) {
      periciaLabel = 'Reflexos';
      bonus = statsAlvo.detalhes['reflexos']?.valorFinal ?? alvo.modReflexos;
    } else if (tipoLower.contains('von')) {
      periciaLabel = 'Vontade';
      bonus = statsAlvo.detalhes['vontade']?.valorFinal ?? alvo.modVontade;
    } else {
      periciaLabel = 'Fortitude';
      bonus = statsAlvo.detalhes['fortitude']?.valorFinal ?? alvo.modFortitude;
    }

    final d20 = (rng ?? Random()).nextInt(20) + 1;
    final total = d20 + bonus;
    final passou = total >= cdMagia;
    final resEff = resistencia.resultadoSucesso.toLowerCase();
    final reduzMetade = resEff.contains('metade') || resEff.contains('parcial');
    final anula = !reduzMetade && (resEff.contains('evita') || resEff.contains('anula'));
    return (
      passou: passou,
      d20: d20,
      bonus: bonus,
      total: total,
      pericia: periciaLabel,
      anula: anula,
      reduzMetade: reduzMetade,
    );
  }

  /// Executa o lançamento de magia com validação de PM, ação, alcance métrico
  /// e teste de resistência do alvo contra a CD da magia (T20).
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
    int? cdMagiaOverride,
    bool ignorarTesteResistencia = false,
    Random? rngResistencia,
    String? execucaoOverride,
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

    // 3. Validação da Ação exigida (livre/reação não consome ação padrão nem movimento!)
    final execNorm = (execucaoOverride ?? magia.execucao.tipo).toLowerCase();
    final ehLivreOuReacao =
        execNorm.contains('livre') || execNorm.contains('rea');
    if (!ehLivreOuReacao) {
      final tipoAcao = execNorm.contains('movimento')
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

    final resMagia = magia.resistencia;
    final exigeResistencia =
        !ignorarTesteResistencia &&
        !ehCura &&
        resMagia != null &&
        resMagia.resultadoSucesso.toLowerCase() != 'nenhuma';
    final cdEfetiva = cdMagiaOverride ??
        CalcularStatsCombatente.calcular(lancador, state.efeitosAtivos).cdMagias;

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
            int danoEfetivo = valorDanoOuCura;
            if (exigeResistencia && c.time != lancador.time) {
              final teste = _rolarTesteResistenciaMagia(
                alvo: c,
                resistencia: resMagia,
                cdMagia: cdEfetiva,
                rng: rngResistencia,
              );
              final sinalB = teste.bonus >= 0 ? '+${teste.bonus}' : '${teste.bonus}';
              if (teste.passou) {
                if (teste.anula) {
                  novosLogs.add(
                    "🛡️ ${c.nome} passou em ${teste.pericia} (d20 ${teste.d20} $sinalB = ${teste.total} ≥ CD $cdEfetiva) e anulou ${magia.nome}!",
                  );
                  return c;
                }
                if (teste.reduzMetade) {
                  danoEfetivo = valorDanoOuCura ~/ 2;
                  novosLogs.add(
                    "🛡️ ${c.nome} passou em ${teste.pericia} (d20 ${teste.d20} $sinalB = ${teste.total} ≥ CD $cdEfetiva) — dano reduzido à metade ($danoEfetivo)!",
                  );
                }
              } else {
                novosLogs.add(
                  "🎯 ${c.nome} falhou em ${teste.pericia} (d20 ${teste.d20} $sinalB = ${teste.total} < CD $cdEfetiva)!",
                );
              }
            }
            final atualizado = c.aplicarDano(
              danoEfetivo,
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

  /// 7f. Manobras Opostas oficiais do T20 (Derrubar, Agarrar, Empurrar — Luta vs Luta, 1,5m)
  void executarManobraOposta({
    required Combatente defensor,
    required String tipo, // 'derrubar' | 'agarrar' | 'empurrar'
    int? d20Atacante,
    int? d20Defensor,
  }) {
    final atacante = state.combatenteAtual;
    if (atacante == null) return;

    final posAtacante = state.posicoesCombatentes[atacante.id];
    final posDefensor = state.posicoesCombatentes[defensor.id];
    if (posAtacante != null && posDefensor != null) {
      final distMetros = posAtacante.distanciaMetrosAreas(
        posDefensor,
        tamanhoEsta: atacante.tamanhoQuadrados,
        tamanhoOutra: defensor.tamanhoQuadrados,
      );
      if (distMetros > 1.5 + 0.001) {
        emit(
          state.copyWith(
            logCombate: [
              ...state.logCombate,
              "⚠️ ${defensor.nome} está fora de alcance corpo a corpo (${distMetros.toStringAsFixed(1)}m > 1,5m) para $tipo!",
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
            "⚠️ ${atacante.nome} não possui Ação Padrão para $tipo!",
          ],
        ),
      );
      return;
    }

    final rng = Random();
    final statsAtk = CalcularStatsCombatente.calcular(
      atacante,
      state.efeitosAtivos,
    );
    final statsDef = CalcularStatsCombatente.calcular(
      defensor,
      state.efeitosAtivos,
    );
    final bonusVersatil = (tipo != 'agarrar' && atacante.armas.any((a) => a.ehVersatil))
        ? 2
        : 0;
    final rAtk = d20Atacante ?? (rng.nextInt(20) + 1);
    final rDef = d20Defensor ?? (rng.nextInt(20) + 1);
    final totAtk = rAtk + statsAtk.modLuta + statsAtk.bonusAtaque + bonusVersatil;
    final totDef = rDef + statsDef.modLuta + statsDef.bonusAtaque;
    final venceu = totAtk >= totDef;

    var novaFila = List<Combatente>.from(state.filaIniciativa);
    var novasPos = Map<String, Posicao2D>.from(state.posicoesCombatentes);
    final String log;

    if (!venceu) {
      log =
          "🛡️ ${atacante.nome} tentou ${tipo.toUpperCase()} ${defensor.nome} (Luta $totAtk vs $totDef) e falhou.";
    } else if (tipo == 'derrubar') {
      novaFila = novaFila.map((c) {
        if (c.id != defensor.id) return c;
        if (c.estaCaido) return c;
        return c.copyWith(
          condicoesAtivas: [...c.condicoesAtivas, CondicaoCombatente.caido],
        );
      }).toList();
      log =
          "💥 ${atacante.nome} DERRUBOU ${defensor.nome} (Luta $totAtk vs $totDef)! ${defensor.nome} está CAÍDO (-5 Def corpo a corpo; precisa de Ação de Movimento para levantar).";
    } else if (tipo == 'agarrar') {
      novaFila = novaFila.map((c) {
        if (c.id == defensor.id) {
          final conds = {...c.condicoesAtivas, CondicaoCombatente.agarrado, CondicaoCombatente.desprevenido}.toList();
          return c.copyWith(condicoesAtivas: conds);
        }
        if (c.id == atacante.id) {
          final conds = {...c.condicoesAtivas, CondicaoCombatente.agarrado}.toList();
          return c.copyWith(condicoesAtivas: conds);
        }
        return c;
      }).toList();
      log =
          "🤼 ${atacante.nome} AGARROU ${defensor.nome} (Luta $totAtk vs $totDef)! Ambos ficam imóveis (desl. 0m) até se soltarem.";
    } else {
      final quadrados = 1 + ((totAtk - totDef) ~/ 5);
      int movidos = 0;
      if (posAtacante != null && posDefensor != null) {
        final dx = (posDefensor.x - posAtacante.x).sign;
        final dy = (posDefensor.y - posAtacante.y).sign;
        final dirX = (dx == 0 && dy == 0) ? 1 : dx;
        var atualPos = posDefensor;
        final ocupadas = <Posicao2D>{
          for (final e in novasPos.entries)
            if (e.key != defensor.id) e.value,
        };
        for (int q = 0; q < quadrados; q++) {
          final prox = Posicao2D(atualPos.x + dirX, atualPos.y + dy);
          if (prox.x < 0 ||
              prox.y < 0 ||
              prox.x >= state.mapaGrid.largura ||
              prox.y >= state.mapaGrid.altura) {
            break;
          }
          if (state.mapaGrid.obterTerreno(prox) == TipoTerreno.obstaculo ||
              ocupadas.contains(prox)) {
            break;
          }
          atualPos = prox;
          movidos++;
        }
        novasPos[defensor.id] = atualPos;
      }
      log =
          "💨 ${atacante.nome} EMPURROU ${defensor.nome} (Luta $totAtk vs $totDef) por ${(movidos * 1.5).toStringAsFixed(1)}m!";
    }

    emit(
      state.copyWith(
        filaIniciativa: novaFila,
        posicoesCombatentes: novasPos,
        logCombate: [...state.logCombate, log],
      ),
    );
  }

  /// 7g. Levantar-se (Ação de Movimento quando Caído) ou Soltar-se (Ação Padrão quando Agarrado)
  void executarLevantarOuSoltar() {
    final atual = state.combatenteAtual;
    if (atual == null) return;

    if (atual.estaCaido) {
      if (!gastarAcao(TipoAcao.movimento)) {
        registrarLog("⚠️ ${atual.nome} precisa de 1 Ação de Movimento para levantar-se!");
        return;
      }
      final novaFila = state.filaIniciativa.map((c) {
        if (c.id != atual.id) return c;
        return c.copyWith(
          condicoesAtivas: c.condicoesAtivas
              .where((cond) => cond != CondicaoCombatente.caido)
              .toList(),
        );
      }).toList();
      emit(
        state.copyWith(
          filaIniciativa: novaFila,
          deslocamentoRestanteMetros: atual.deslocamentoMetros,
          logCombate: [
            ...state.logCombate,
            "🧍 ${atual.nome} gastou 1 Ação de Movimento e levantou-se.",
          ],
        ),
      );
      return;
    }

    if (atual.estaAgarrado) {
      if (!gastarAcao(TipoAcao.padrao)) {
        registrarLog("⚠️ ${atual.nome} precisa de 1 Ação Padrão para se soltar!");
        return;
      }
      final novaFila = state.filaIniciativa.map((c) {
        if (!c.estaAgarrado) return c;
        return c.copyWith(
          condicoesAtivas: c.condicoesAtivas
              .where((cond) => cond != CondicaoCombatente.agarrado)
              .toList(),
        );
      }).toList();
      emit(
        state.copyWith(
          filaIniciativa: novaFila,
          logCombate: [
            ...state.logCombate,
            "🔓 ${atual.nome} gastou 1 Ação Padrão e se soltou do agarrão!",
          ],
        ),
      );
    }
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
    int custoPm = 0,
  }) {
    final atacante = state.combatenteAtual;
    if (custoPm > 0 && atacante != null && atacante.pmAtual < custoPm) {
      emit(
        state.copyWith(
          logCombate: [
            ...state.logCombate,
            "⚠️ ${atacante.nome} não possui PM suficiente ($custoPm PM exigidos, tem ${atacante.pmAtual} PM)!",
          ],
        ),
      );
      return;
    }

    if (consomeAcaoPadrao && !gastarAcao(TipoAcao.padrao)) {
      emit(
        state.copyWith(
          logCombate: [
            ...state.logCombate,
            "⚠️ ${state.combatenteAtual?.nome ?? 'Combatente'} não possui Ação Padrão disponível!",
          ],
        ),
      );
      return;
    }

    final atacanteId = atacante?.id;
    var novaFila = state.filaIniciativa.map((c) {
      var atualizado = c;
      if (custoPm > 0 && atacanteId != null && c.id == atacanteId) {
        atualizado = atualizado.copyWith(pmAtual: max(0, atualizado.pmAtual - custoPm));
      }
      if (c.id == alvo.id) {
        atualizado = ehCura
            ? atualizado.aplicarCura(dano)
            : atualizado.aplicarDano(dano, tipo: tipoDano);
      }
      return atualizado;
    }).toList();

    if (!ehCura && consomeAcaoPadrao && atacanteId != null) {
      novaFila = _consumirFintaAposAtaque(novaFila, atacanteId, alvo.id);
    }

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

  /// Adiciona um efeito ativo (ex: buffs/debuffs de magia) no combatente alvo,
  /// descontando PM do conjurador (e não do alvo, quando for aliado/inimigo).
  void adicionarEfeitoAtivo(EfeitoAtivoCombate efeito, {int? custoPm}) {
    adicionarEfeitosAtivosMultiplos(
      [efeito],
      custoPm: custoPm,
      conjuradorId: efeito.conjuradorId,
    );
  }

  /// Aplica um ou mais efeitos ativos (buff/debuff em múltiplos alvos) gastando
  /// PM uma única vez do conjurador. Se [resistencia] for informada, inimigos
  /// rolam teste de resistência contra [cdMagia] antes de receber o efeito.
  void adicionarEfeitosAtivosMultiplos(
    List<EfeitoAtivoCombate> efeitos, {
    int? custoPm,
    String? conjuradorId,
    String? condicaoAplicar,
    ResistenciaMagia? resistencia,
    int? cdMagia,
    Random? rngResistencia,
  }) {
    if (efeitos.isEmpty) return;
    List<Combatente> novaFila = state.filaIniciativa;
    final novosLogs = <String>[];

    final pagadorId =
        conjuradorId ??
        efeitos.first.conjuradorId ??
        state.combatenteAtual?.id ??
        efeitos.first.combatenteId;

    final pagador = state.filaIniciativa.firstWhere(
      (c) => c.id == pagadorId,
      orElse: () => state.combatenteAtual ?? state.filaIniciativa.first,
    );

    if (custoPm != null && custoPm > 0) {
      if (pagador.pmAtual < custoPm) {
        emit(
          state.copyWith(
            logCombate: [
              ...state.logCombate,
              "⚠️ ${pagador.nome} não tem PM suficiente (${pagador.pmAtual} PM) para ativar ${efeitos.first.nome} ($custoPm PM)!",
            ],
          ),
        );
        return;
      }

      novaFila = novaFila.map((c) {
        if (c.id == pagador.id) {
          return c.copyWith(pmAtual: c.pmAtual - custoPm);
        }
        return c;
      }).toList();
    }

    // Filtra efeitos contra inimigos usando Teste de Resistência vs CD da Magia
    final exigeResistencia =
        resistencia != null &&
        resistencia.resultadoSucesso.toLowerCase() != 'nenhuma';
    final cdEfetiva = cdMagia ??
        CalcularStatsCombatente.calcular(pagador, state.efeitosAtivos).cdMagias;

    final efeitosAplicados = <EfeitoAtivoCombate>[];
    for (final ef in efeitos) {
      final alvo = state.filaIniciativa
          .where((c) => c.id == ef.combatenteId)
          .firstOrNull;
      if (exigeResistencia && alvo != null && alvo.time != pagador.time) {
        final teste = _rolarTesteResistenciaMagia(
          alvo: alvo,
          resistencia: resistencia,
          cdMagia: cdEfetiva,
          rng: rngResistencia,
        );
        final sinalB = teste.bonus >= 0 ? '+${teste.bonus}' : '${teste.bonus}';
        if (teste.passou) {
          novosLogs.add(
            "🛡️ ${alvo.nome} passou em ${teste.pericia} (d20 ${teste.d20} $sinalB = ${teste.total} ≥ CD $cdEfetiva) e resistiu a '${ef.nome}'!",
          );
          continue;
        } else {
          novosLogs.add(
            "🎯 ${alvo.nome} falhou em ${teste.pericia} (d20 ${teste.d20} $sinalB = ${teste.total} < CD $cdEfetiva) — afetado por '${ef.nome}'!",
          );
        }
      }
      efeitosAplicados.add(ef);
    }

    if (custoPm != null && custoPm > 0) {
      final nomesAlvos = efeitosAplicados
          .map(
            (e) => state.filaIniciativa
                .where((c) => c.id == e.combatenteId)
                .firstOrNull
                ?.nome,
          )
          .whereType<String>()
          .toList();
      final alvoTxt = nomesAlvos.isEmpty ? '' : ' em ${nomesAlvos.join(", ")}';
      final resumoMods = efeitos.first.todosModificadores
          .map((m) => m.rotuloCurto)
          .join(', ');
      final detalhe = [
        if (resumoMods.isNotEmpty) resumoMods,
        if (condicaoAplicar != null && condicaoAplicar.trim().isNotEmpty)
          'Condição: ${condicaoAplicar.trim()}',
      ].join(' • ');
      novosLogs.insert(
        0,
        "✨ ${pagador.nome} lançou '${efeitos.first.nome}'$alvoTxt${detalhe.isNotEmpty ? ' ($detalhe)' : ''} gastando $custoPm PM.",
      );
    } else if (efeitosAplicados.isNotEmpty) {
      novosLogs.add(
        "✨ Efeito '${efeitos.first.nome}' ativado (${efeitos.first.descricaoEfeito}).",
      );
    }

    if (condicaoAplicar != null &&
        condicaoAplicar.trim().isNotEmpty &&
        efeitosAplicados.isNotEmpty) {
      final condNorm = condicaoAplicar
          .trim()
          .toLowerCase()
          .replaceAll('í', 'i')
          .replaceAll('á', 'a')
          .replaceAll('é', 'e')
          .replaceAll('ó', 'o')
          .replaceAll('ú', 'u')
          .replaceAll('ç', 'c');
      final condEnum = CondicaoCombatente.values
          .where((v) => v.name.toLowerCase() == condNorm)
          .firstOrNull;
      if (condEnum != null) {
        final alvosIds = efeitosAplicados.map((e) => e.combatenteId).toSet();
        novaFila = novaFila.map((c) {
          if (!alvosIds.contains(c.id)) return c;
          if (c.condicoesAtivas.contains(condEnum)) return c;
          return c.copyWith(condicoesAtivas: [...c.condicoesAtivas, condEnum]);
        }).toList();
      }
    }

    emit(
      state.copyWith(
        filaIniciativa: novaFila,
        efeitosAtivos: [...state.efeitosAtivos, ...efeitosAplicados],
        celulasAlcanceMagia: const {},
        celulasAreaMagia: const {},
        limparCentroAreaMagia: true,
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

  /// Calcula as opções válidas de alvo (criaturas ou pontos no grid) para uma conjuração resolvida,
  /// refletindo automaticamente aprimoramentos que alteram alcance ou modo de alvo.
  OpcoesAlvoMagia calcularOpcoesAlvoConjuracao(
    ConjuracaoResolvida conjuracao, {
    bool apenasPontosDesocupados = false,
  }) {
    final conjurador = state.filaIniciativa
            .where((c) => c.id == conjuracao.conjuradorId)
            .firstOrNull ??
        state.combatenteAtual;
    if (conjurador == null) {
      return OpcoesAlvoMagia(
        modoAlvo: conjuracao.modoAlvo,
        alcanceMetros: SeletorAlvoMagiaService.alcanceMetros(conjuracao.alcance),
        permiteMultiplosAlvos: false,
        criaturasValidas: const [],
        pontosValidos: const {},
      );
    }
    final origem =
        state.posicoesCombatentes[conjurador.id] ?? const Posicao2D(0, 0);
    return SeletorAlvoMagiaService.calcularOpcoes(
      conjuracao: conjuracao,
      conjurador: conjurador,
      origem: origem,
      mapa: state.mapaGrid,
      todosCombatentes: state.filaIniciativa,
      posicoes: state.posicoesCombatentes,
      apenasPontosDesocupados: apenasPontosDesocupados,
    );
  }

  /// Cria uma entidade invocada em um ponto desocupado dentro do alcance da magia,
  /// inserindo-a na ordem de iniciativa com o snapshot congelado da [ConjuracaoResolvida].
  /// Se [ajustarPontoProximoSeOcupado] for true e o ponto escolhido estiver ocupado,
  /// escolhe automaticamente a célula desocupada mais próxima dentro do alcance.
  bool conjurarEntidade({
    required ConjuracaoResolvida conjuracao,
    required Posicao2D ponto,
    int? iniciativaValor,
    bool ajustarPontoProximoSeOcupado = false,
  }) {
    if (conjuracao.invocacaoResolvida == null) return false;
    final conjurador = state.filaIniciativa
        .where((c) => c.id == conjuracao.conjuradorId)
        .firstOrNull;
    if (conjurador == null) return false;

    if (conjurador.pmAtual < conjuracao.custoPmTotal) {
      registrarLog(
        '⚠️ ${conjurador.nome} não tem PM suficiente (${conjurador.pmAtual} PM) para conjurar ${conjuracao.magiaNome} (${conjuracao.custoPmTotal} PM).',
      );
      return false;
    }

    final opcoes = calcularOpcoesAlvoConjuracao(
      conjuracao,
      apenasPontosDesocupados: true,
    );
    var pontoFinal = ponto;
    final check = SeletorAlvoMagiaService.validarPonto(
      ponto: pontoFinal,
      opcoes: opcoes,
    );
    if (!check.valido) {
      if (ajustarPontoProximoSeOcupado && opcoes.pontosValidos.isNotEmpty) {
        final lista = opcoes.pontosValidos.toList()
          ..sort(
            (a, b) => a
                .distanciaMetros(ponto)
                .compareTo(b.distanciaMetros(ponto)),
          );
        pontoFinal = lista.first;
      } else {
        registrarLog('⚠️ ${check.motivo}');
        return false;
      }
    }

    final idAtualAntes = state.combatenteAtual?.id;
    final novaId =
        'inv_${conjuracao.magiaId}_${DateTime.now().microsecondsSinceEpoch}';
    final invocacao = CombatenteInvocacao.deConjuracao(
      id: novaId,
      conjuracao: conjuracao,
      time: conjurador.time,
      iniciativaValor: iniciativaValor ?? (conjurador.iniciativaValor - 1),
    );

    final filaAtualizada = state.filaIniciativa
        .map(
          (c) => c.id == conjurador.id
              ? c.copyWith(pmAtual: c.pmAtual - conjuracao.custoPmTotal)
              : c,
        )
        .toList()
      ..add(invocacao);
    final filaOrdenada = _engine.ordenarIniciativa(filaAtualizada);
    final novoIndice = idAtualAntes != null
        ? max(0, filaOrdenada.indexWhere((c) => c.id == idAtualAntes))
        : state.indiceTurnoAtual;

    final novasPosicoes = Map<String, Posicao2D>.from(state.posicoesCombatentes)
      ..[invocacao.id] = pontoFinal;

    emit(
      state.copyWith(
        filaIniciativa: filaOrdenada,
        indiceTurnoAtual: novoIndice,
        posicoesCombatentes: novasPosicoes,
        logCombate: [
          ...state.logCombate,
          conjuracao.resumoLog(conjurador.nome),
          '🐾 ${invocacao.nome} surgiu em (${ponto.x}, ${ponto.y}) [PV ${invocacao.pvMax}, DEF ${invocacao.defesa}].',
        ],
      ),
    );
    return true;
  }

  /// Remove manualmente uma entidade invocada (dispensar / destruição).
  void dispensarEntidade(String entidadeId) {
    final alvo = state.filaIniciativa
        .whereType<CombatenteInvocacao>()
        .where((c) => c.id == entidadeId)
        .firstOrNull;
    if (alvo == null) return;

    final idAtualAntes = state.combatenteAtual?.id;
    final novaFila =
        state.filaIniciativa.where((c) => c.id != entidadeId).toList();
    final novasPosicoes = Map<String, Posicao2D>.from(state.posicoesCombatentes)
      ..remove(entidadeId);
    final int novoIndice;
    if (novaFila.isEmpty) {
      novoIndice = 0;
    } else if (idAtualAntes != null) {
      final idx = novaFila.indexWhere((c) => c.id == idAtualAntes);
      novoIndice =
          idx >= 0 ? idx : state.indiceTurnoAtual.clamp(0, novaFila.length - 1);
    } else {
      novoIndice = 0;
    }

    emit(
      state.copyWith(
        filaIniciativa: novaFila,
        indiceTurnoAtual: novoIndice,
        posicoesCombatentes: novasPosicoes,
        logCombate: [
          ...state.logCombate,
          '💨 ${alvo.nome} foi dispensada do combate.',
        ],
      ),
    );
  }

  /// Cria uma área/objeto persistente no grid (ex.: Controlar Fogo / Bola de Fogo móvel),
  /// preservando o snapshot congelado da [ConjuracaoResolvida].
  bool criarAreaPersistente({
    required ConjuracaoResolvida conjuracao,
    required Posicao2D ponto,
    TipoArea? tipoAreaOverride,
    bool cobrarPm = true,
  }) {
    final conjurador = state.filaIniciativa
        .where((c) => c.id == conjuracao.conjuradorId)
        .firstOrNull;
    if (conjurador == null) return false;
    if (cobrarPm && conjurador.pmAtual < conjuracao.custoPmTotal) {
      registrarLog(
        '⚠️ ${conjurador.nome} não tem PM suficiente (${conjurador.pmAtual} PM) para criar ${conjuracao.magiaNome}.',
      );
      return false;
    }

    final tipoArea = tipoAreaOverride ?? _parseTipoArea(conjuracao.formaArea);
    final tamanhoMetros = conjuracao.areaMetros ?? 1.5;
    final posLancador =
        state.posicoesCombatentes[conjurador.id] ?? const Posicao2D(0, 0);
    final alcance = SeletorAlvoMagiaService.alcanceMetros(conjuracao.alcance);

    final calc = _geometriaGrid.calcularAreaTaticaNoMapa(
      mapa: state.mapaGrid,
      posLancador: posLancador,
      tipoArea: tipoArea,
      tamanhoMetros: tamanhoMetros,
      pontoAlvo: ponto,
      alcanceMaximoMetros: alcance,
      ehAlcancePessoal: conjuracao.modoAlvo == ModoAlvoMagia.pessoal,
    );

    final dur = ConjuracaoResolvida.interpretarDuracao(conjuracao.duracao);
    final area = AreaPersistenteCombate(
      id: 'area_${conjuracao.magiaId}_${DateTime.now().microsecondsSinceEpoch}',
      criadorId: conjurador.id,
      rotulo: conjuracao.magiaNome,
      tipoArea: tipoArea,
      tamanhoMetros: tamanhoMetros,
      centro: ponto,
      celulasAfetadas: calc.celulasArea,
      movivel: conjuracao.areaMovel,
      alcanceMovimentoMetros: conjuracao.alcanceMovimentoAreaMetros,
      duracaoTipo: dur.tipo,
      unidadeDuracao: dur.unidade,
      rodadasRestantes: dur.rodadas,
      conjuracaoSnapshot: conjuracao,
    );

    final novaFila = cobrarPm
        ? state.filaIniciativa
            .map(
              (c) => c.id == conjurador.id
                  ? c.copyWith(pmAtual: c.pmAtual - conjuracao.custoPmTotal)
                  : c,
            )
            .toList()
        : state.filaIniciativa;

    emit(
      state.copyWith(
        filaIniciativa: novaFila,
        areasPersistentes: [...state.areasPersistentes, area],
        logCombate: [
          ...state.logCombate,
          if (cobrarPm) conjuracao.resumoLog(conjurador.nome),
          '🔥 Área persistente "${area.rotulo}" criada em (${ponto.x}, ${ponto.y})${area.movivel ? " [Móvel ${area.alcanceMovimentoMetros.toStringAsFixed(0)}m]" : ""}.',
        ],
      ),
    );
    return true;
  }

  /// Move uma área persistente móvel para [novoCentro], consumindo ação de movimento e registrando log.
  bool moverAreaPersistente({
    required String areaId,
    required Posicao2D novoCentro,
    bool consumirAcaoMovimento = true,
  }) {
    final area =
        state.areasPersistentes.where((a) => a.id == areaId).firstOrNull;
    if (area == null) return false;
    if (!area.movivel) {
      registrarLog('⚠️ "${area.rotulo}" não é uma área móvel.');
      return false;
    }

    final distMetros = area.centro.distanciaMetrosAreas(novoCentro);
    if (distMetros > area.alcanceMovimentoMetros + 0.001) {
      registrarLog(
        '⚠️ "${area.rotulo}" só pode se mover até ${area.alcanceMovimentoMetros.toStringAsFixed(1)}m por turno (tentativa: ${distMetros.toStringAsFixed(1)}m).',
      );
      return false;
    }

    if (consumirAcaoMovimento && !gastarAcao(TipoAcao.movimento)) {
      registrarLog(
        '⚠️ Sem ação de movimento disponível para mover "${area.rotulo}".',
      );
      return false;
    }

    final posLancador =
        state.posicoesCombatentes[area.criadorId] ?? area.centro;
    final calc = _geometriaGrid.calcularAreaTaticaNoMapa(
      mapa: state.mapaGrid,
      posLancador: posLancador,
      tipoArea: area.tipoArea,
      tamanhoMetros: area.tamanhoMetros,
      pontoAlvo: novoCentro,
      alcanceMaximoMetros: 999,
      ehAlcancePessoal: false,
    );

    final atualizada = area.copyWith(
      centro: novoCentro,
      celulasAfetadas: calc.celulasArea,
    );
    final novasAreas = state.areasPersistentes
        .map((a) => a.id == areaId ? atualizada : a)
        .toList();

    final formula = area.conjuracaoSnapshot.formulaResultado;
    final detalheFormula = formula != null ? ' [Efeito: $formula]' : '';

    emit(
      state.copyWith(
        areasPersistentes: novasAreas,
        logCombate: [
          ...state.logCombate,
          '🔥 "${area.rotulo}" foi movida de (${area.centro.x}, ${area.centro.y}) para (${novoCentro.x}, ${novoCentro.y})$detalheFormula.',
        ],
      ),
    );
    return true;
  }

  static TipoArea _parseTipoArea(String? forma) {
    final n = forma?.trim().toLowerCase() ?? '';
    if (n.contains('cone')) return TipoArea.cone;
    if (n.contains('cubo') || n.contains('quadrado')) return TipoArea.cubo;
    if (n.contains('linha')) return TipoArea.linha;
    if (n.contains('cilindro')) return TipoArea.cilindro;
    return TipoArea.esfera;
  }

  /// Projeta o log para visão de jogadores, removendo PV/Defesa exatos de inimigos.
  List<String> get logPublicoJogadores {
    final nomesInimigos = state.filaIniciativa
        .where((c) => c.time == TimeCombatente.inimigo)
        .map((c) => c.nome)
        .toList(growable: false);
    final regexPv = RegExp(
      r'\(\s*PV[:\s]*-?\d+\s*/\s*\d+\s*\)|\bPV[:\s]*-?\d+\s*/\s*\d+',
      caseSensitive: false,
    );
    return state.logCombate
        .map((l) {
          final ehInimigo =
              nomesInimigos.any((n) => n.isNotEmpty && l.contains(n));
          return ehInimigo ? l.replaceAll(regexPv, '(PV oculto)') : l;
        })
        .toList(growable: false);
  }

  /// Dispara evento de FIM DE CENA: encerra efeitos de cena/sustentados/rodadas.
  /// Mantém efeitos de dia e NÃO restaura PM.
  void encerrarCena() {
    final res = GerenciadorDuracaoCombate.processarFimDeCena(
      state.efeitosAtivos,
    );
    final idsInvocEncerradas = state.filaIniciativa
        .whereType<CombatenteInvocacao>()
        .where(
          (inv) =>
              inv.duracaoTipo == TipoDuracao.cena ||
              inv.duracaoTipo == TipoDuracao.sustentada ||
              (inv.duracaoTipo == TipoDuracao.definida &&
                  inv.unidadeDuracao == UnidadeDuracao.rodada),
        )
        .map((inv) => inv.id)
        .toSet();
    final idAtualAntes = state.combatenteAtual?.id;
    final novaFila = idsInvocEncerradas.isEmpty
        ? state.filaIniciativa
        : state.filaIniciativa
            .where((c) => !idsInvocEncerradas.contains(c.id))
            .toList();
    final novasPosicoes = idsInvocEncerradas.isEmpty
        ? state.posicoesCombatentes
        : (Map<String, Posicao2D>.from(state.posicoesCombatentes)
          ..removeWhere((k, _) => idsInvocEncerradas.contains(k)));
    final int novoIndice = novaFila.isEmpty
        ? 0
        : (idAtualAntes != null
            ? max(0, novaFila.indexWhere((c) => c.id == idAtualAntes))
            : 0);

    final novasAreasCena = state.areasPersistentes
        .where(
          (a) =>
              a.duracaoTipo == TipoDuracao.permanente ||
              (a.duracaoTipo == TipoDuracao.definida &&
                  a.unidadeDuracao == UnidadeDuracao.dia),
        )
        .toList();

    emit(
      state.copyWith(
        filaIniciativa: novaFila,
        indiceTurnoAtual: novoIndice,
        posicoesCombatentes: novasPosicoes,
        efeitosAtivos: res.efeitosRestantes,
        areasPersistentes: novasAreasCena,
        logCombate: [
          ...state.logCombate,
          '🎬 Fim de Cena (${res.efeitosExpirados.length} efeito(s) encerrado(s); PM não restaurado).',
          ...res.logs,
          if (idsInvocEncerradas.isNotEmpty)
            '💨 ${idsInvocEncerradas.length} invocação(ões) encerrada(s) com o fim da cena.',
        ],
      ),
    );
  }

  /// Dispara evento de FIM DE DIA: encerra efeitos de cena e dia, e restaura PM (descanso).
  void encerrarDia({bool restaurarPm = true}) {
    final res = GerenciadorDuracaoCombate.processarFimDeDia(
      state.efeitosAtivos,
    );
    final idsInvocEncerradas = state.filaIniciativa
        .whereType<CombatenteInvocacao>()
        .where((inv) => inv.duracaoTipo != TipoDuracao.permanente)
        .map((inv) => inv.id)
        .toSet();
    final idAtualAntes = state.combatenteAtual?.id;
    final novaFilaFiltrada = state.filaIniciativa
        .where((c) => !idsInvocEncerradas.contains(c.id))
        .toList();
    final novaFila = restaurarPm
        ? novaFilaFiltrada
            .map(
              (c) => c.time == TimeCombatente.heroi
                  ? c.copyWith(pmAtual: c.pmMax)
                  : c,
            )
            .toList()
        : novaFilaFiltrada;
    final novasPosicoes = idsInvocEncerradas.isEmpty
        ? state.posicoesCombatentes
        : (Map<String, Posicao2D>.from(state.posicoesCombatentes)
          ..removeWhere((k, _) => idsInvocEncerradas.contains(k)));
    final int novoIndice = novaFila.isEmpty
        ? 0
        : (idAtualAntes != null
            ? max(0, novaFila.indexWhere((c) => c.id == idAtualAntes))
            : 0);

    final novasAreasDia = state.areasPersistentes
        .where((a) => a.duracaoTipo == TipoDuracao.permanente)
        .toList();

    emit(
      state.copyWith(
        filaIniciativa: novaFila,
        indiceTurnoAtual: novoIndice,
        posicoesCombatentes: novasPosicoes,
        efeitosAtivos: res.efeitosRestantes,
        areasPersistentes: novasAreasDia,
        logCombate: [
          ...state.logCombate,
          '🌙 Fim de Dia (${res.efeitosExpirados.length} efeito(s) encerrado(s)${restaurarPm ? "; PM restaurado" : ""}).',
          ...res.logs,
        ],
      ),
    );
  }

  /// Resolve a janela de reação defensiva pendente na Arena (1 toque: usar reação ou aceitar dano).
  void resolverReacaoDefensiva({String? opcaoId, Random? rng}) {
    final pendente = state.reacaoPendente;
    if (pendente == null) return;

    final defensor = state.filaIniciativa
        .where((c) => c.id == pendente.defensorId)
        .firstOrNull;
    if (defensor == null) {
      emit(state.copyWith(limparReacaoPendente: true));
      if (pendente.avancarTurnoAposResolver) proximoTurno();
      return;
    }

    final opcao = opcaoId == null
        ? null
        : pendente.opcoes.where((o) => o.id == opcaoId).firstOrNull;

    int danoFinal = pendente.danoBruto;
    int custoPm = 0;
    bool ficouCaido = false;
    final logs = <String>[];

    if (opcao != null && defensor.pmAtual >= opcao.custoPm) {
      final resReacao = MotorReacaoService.aplicarReacao(
        opcao: opcao,
        defensorNome: defensor.nome,
        totalAtaqueInimigo: pendente.totalAtaque,
        defesaOriginal: pendente.defesaAlvo,
        danoOriginal: pendente.danoBruto,
        bonusAtaqueDefensor: defensor.modLuta,
        rng: rng,
      );
      danoFinal = resReacao.danoFinal;
      custoPm = resReacao.custoPm;
      ficouCaido = resReacao.ficouCaido;
      logs.add(resReacao.logResumo);
    } else {
      logs.add(pendente.resultadoAtaque.logResumo);
    }

    bool defensorMorreu = false;
    final novaFila = state.filaIniciativa.map((c) {
      if (c.id != defensor.id) return c;
      var atualizado = custoPm > 0
          ? c.copyWith(pmAtual: max(0, c.pmAtual - custoPm))
          : c;
      if (ficouCaido && !atualizado.estaCaido) {
        atualizado = atualizado.copyWith(
          condicoesAtivas: [...atualizado.condicoesAtivas, CondicaoCombatente.caido],
        );
      }
      if (danoFinal > 0) {
        final danoComRdExtra = max(0, danoFinal - pendente.rdExtraDefensor);
        final ferido = atualizado.aplicarDano(
          danoComRdExtra,
          tipo: pendente.resultadoAtaque.tipoDano,
        );
        if (ferido.estaMorto && !atualizado.estaMorto) defensorMorreu = true;
        atualizado = ferido;
        logs.add(
          '💥 ${atualizado.nome} sofreu ${max(0, c.pvAtual - atualizado.pvAtual)} de dano final (PV: ${atualizado.pvAtual}/${atualizado.pvMax}).',
        );
      }
      return atualizado;
    }).toList();

    if (defensorMorreu) {
      onEventoTurnClock?.call(PersonagemMorreu(defensor.id));
    }

    final statusFinal = _engine.verificarFimDeCombate(novaFila);
    emit(
      state.copyWith(
        filaIniciativa: novaFila,
        statusCombate: statusFinal,
        ultimoResultadoAtaque: pendente.resultadoAtaque,
        limparReacaoPendente: true,
        logCombate: [...state.logCombate, ...logs],
      ),
    );

    if (pendente.avancarTurnoAposResolver &&
        statusFinal == StatusCombate.emAndamento) {
      proximoTurno();
    }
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
      final bool podeAtacar = posBotFinal != null &&
          posHeroi != null &&
          posBotFinal.distanciaMetrosAreas(
                posHeroi,
                tamanhoEsta: bot.tamanhoQuadrados,
                tamanhoOutra: heroiAlvo.tamanhoQuadrados,
              ) <=
              arma.alcanceMetros + 0.001;

      if (podeAtacar) {
        executarAtaque(
          defensor: heroiAlvo,
          arma: arma,
          permitirJanelaReacao: true,
          avancarTurnoAposReacao: true,
        );
        if (state.reacaoPendente != null) {
          return;
        }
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
