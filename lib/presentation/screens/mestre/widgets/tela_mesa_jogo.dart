import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../domain/entities/combate/grid_tatico.dart';
import '../../../../domain/entities/combate/monstro.dart';
import '../../../../domain/entities/habilidades/modelos_habilidade_duracao.dart';
import '../../../../domain/entities/mestre/catalogo_condicoes_escudo_t20.dart';
import '../../../../domain/entities/mestre/modelos_mestre.dart';
import '../../../../domain/services/combate_services/dice_roll_service.dart';
import '../../../../domain/services/data_services/call_ameacas.dart';
import '../../../../features/ia/application/aplicadores/aplicador_tatico_mestre.dart';
import '../../../../features/ia/application/cubits/agente_cubit.dart';
import '../../../../features/ia/data/builders/contexto_tatico_builder.dart';
import '../../../../features/ia/domain/entities/contexto_tatico.dart';
import '../../../../features/ia/domain/entities/erro_agente.dart';
import '../../../../features/ia/domain/entities/proposta_agente.dart';
import '../../../../features/ia/domain/services/tatico_planner.dart';
import '../../../../features/ia/presentation/widgets/botao_agente.dart';
import '../../../../features/ia/presentation/widgets/proposta_tatica_sheet.dart';
import '../../../controllers/mestre_controller/mestre_cubit.dart';
import '../../../controllers/mestre_controller/mestre_state.dart';
import '../../../widgets/app_safe_scaffold.dart';
import '../../../widgets/token_avatar_widget.dart';
import '../../arena/widgets/arena_terminal_log.dart';
import '../../ficha/widgets/relatorio_combate_lan_dialog.dart';
import '../theme/mestre_theme.dart';
import 'mestre_battlemap_widget.dart';
import 'tela_bestiario_mestre.dart';

/// Ferramenta ativa na Mesa de Jogo (Parte 4)
enum FerramentaMesa {
  selecionarMover(
    'Selecionar / Mover',
    'Mover',
    Icons.near_me_outlined,
    'Seleciona tokens para abrir a ficha rápida, ajustar PV/PM e mover pelo grid respeitando o deslocamento.',
  ),
  adicionarToken(
    'Adicionar Token',
    'Token',
    Icons.person_add_alt_1_outlined,
    'Cria um novo token customizado (herói, NPC ou inimigo) e posiciona no mapa.',
  ),
  bestiario(
    'Bestiário',
    'Bestiário',
    Icons.menu_book_outlined,
    'Abre o bestiário de Tormenta 20 para invocar ameaças prontas com ficha completa no mapa.',
  ),
  fogOfWar(
    'Fog of War',
    'Névoa',
    Icons.cloud_outlined,
    'Revela ou oculta quadrados do mapa para controlar o que os jogadores conseguem enxergar.',
  ),
  areaEfeito(
    'Área de Efeito',
    'Área T20',
    Icons.crisis_alert_outlined,
    'Projeta cones, esferas, cilindros, cubos ou linhas no grid e aplica dano ou cura nos alvos atingidos.',
  ),
  medirDistancia(
    'Medir Distância',
    'Medir',
    Icons.straighten_outlined,
    'Mede a distância em metros entre dois pontos do mapa usando a regra de diagonais do T20 (1□ = 1,5m).',
  ),
  pings(
    'Pings e Marcadores',
    'Ping',
    Icons.place_outlined,
    'Envia um sinal visual temporário no mapa para destacar uma posição aos jogadores.',
  ),
  visao(
    'Mestre ⇄ Jogador',
    'Visão',
    Icons.visibility_outlined,
    'Alterna a pré-visualização entre a visão do Mestre e o que os jogadores veem (filtrando névoa e tokens ocultos).',
  );

  final String rotulo;
  final String rotuloCurto;
  final IconData icone;
  final String descricao;
  const FerramentaMesa(
    this.rotulo,
    this.rotuloCurto,
    this.icone,
    this.descricao,
  );
}

/// PARTE 4 — Tela "Mesa de jogo" (mapa selecionado) (Tormenta 20 - Android/Flutter)
/// Canvas ocupa quase toda a tela com UI mínima e translúcida.
class TelaMesaJogo extends StatefulWidget {
  final MestreCubit cubit;
  final VoidCallback onVoltarBiblioteca;

  const TelaMesaJogo({
    super.key,
    required this.cubit,
    required this.onVoltarBiblioteca,
  });

  @override
  State<TelaMesaJogo> createState() => _TelaMesaJogoState();
}

class _TelaMesaJogoState extends State<TelaMesaJogo> {
  final TransformationController _mapTransformController =
      TransformationController();
  FerramentaMesa _ferramentaAtiva = FerramentaMesa.selecionarMover;
  bool _barraMobileExpandida = false;
  bool _fogModoRevelar = true; // true: revelar, false: ocultar
  bool _painelIniciativaAberto = false;
  Offset? _posicaoMiniFicha;
  bool? _miniFichaMinimizada;

  // RF-IA6: agente tático local do Mestre (nunca publicado via LAN).
  final _agenteTatico = AgenteCubit<PlanoTaticoTurno>();
  late final StreamSubscription<MestreState> _subHashTatico;

  @override
  void initState() {
    super.initState();
    _subHashTatico = widget.cubit.stream.listen((s) {
      final atual = _agenteTatico.state;
      if (atual is! AgenteComProposta<PlanoTaticoTurno>) return;
      final hash = _hashTatico(s, atual.proposta.conteudo.atorId);
      // Saiu da VisaoMestre ou ator sumiu → hash vazio invalida a proposta.
      _agenteTatico.sincronizarHashAtual(hash ?? '');
    });
  }

  @override
  void dispose() {
    _subHashTatico.cancel();
    _agenteTatico.close();
    _mapTransformController.dispose();
    super.dispose();
  }

  static String? _hashTatico(MestreState s, String atorId) {
    try {
      return ContextoTaticoBuilder.deMestre(
        s,
        atorIdForcado: atorId,
      ).calcularStateHash();
    } on ErroAgente {
      return null;
    }
  }

  void _abrirDicaTaticaMestre(BuildContext context) {
    const planner = TaticoPlanner();
    void gerar() => _agenteTatico.gerar(
      () => planner.sugerirPlanoTurno(
        ContextoTaticoBuilder.deMestre(widget.cubit.state),
      ),
    );

    gerar();
    PropostaTaticaSheet.exibir(
      context,
      agenteCubit: _agenteTatico,
      onRegenerar: gerar,
      onAplicarOpcao: (opcao) => _aplicarDicaTaticaMestre(context, opcao),
    );
  }

  void _aplicarDicaTaticaMestre(
    BuildContext context,
    AcaoTaticaSugerida opcao,
  ) {
    final atual = _agenteTatico.state;
    if (atual is! AgenteComProposta<PlanoTaticoTurno>) return;
    final atorId = atual.proposta.conteudo.atorId;
    final hash = _hashTatico(widget.cubit.state, atorId);
    if (hash == null || _agenteTatico.validarParaAplicar(hash) == null) return;

    final avisos = aplicarOpcaoTaticaNoMestre(widget.cubit, atorId, opcao);
    _agenteTatico.descartar();
    if (avisos.isNotEmpty) {
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text(avisos.join('\n'))));
    }
  }

  void _aplicarFatorZoomMapa(double fator) {
    final matrix = _mapTransformController.value.clone();
    final escalaAtual = matrix.getMaxScaleOnAxis();
    if (escalaAtual <= 0) return;
    final escalaAlvo = (escalaAtual * fator).clamp(0.5, 3.5);
    final fatorEfetivo = escalaAlvo / escalaAtual;
    if ((fatorEfetivo - 1.0).abs() < 0.001) return;
    final tamanho = context.size;
    final fx = tamanho != null ? tamanho.width / 2 : 0.0;
    final fy = tamanho != null ? tamanho.height / 2 : 0.0;
    final nova = Matrix4.identity()
      ..translateByDouble(fx, fy, 0.0, 1.0)
      ..scaleByDouble(fatorEfetivo, fatorEfetivo, 1.0, 1.0)
      ..translateByDouble(-fx, -fy, 0.0, 1.0)
      ..multiply(matrix);
    _mapTransformController.value = nova;
  }

  void _zoomInMapa() => _aplicarFatorZoomMapa(1.25);

  void _zoomOutMapa() => _aplicarFatorZoomMapa(0.8);

  void _resetZoomMapa() {
    _mapTransformController.value = Matrix4.identity();
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<MestreCubit, MestreState>(
      bloc: widget.cubit,
      listenWhen: (prev, curr) =>
          curr.ultimoRelatorioCombate != null &&
          curr.ultimoRelatorioCombate?.id != prev.ultimoRelatorioCombate?.id,
      listener: (context, state) {
        final relatorio = state.ultimoRelatorioCombate;
        if (relatorio != null) {
          exibirRelatorioCombateLan(context, relatorio);
        }
      },
      child: BlocSelector<MestreCubit, MestreState, bool>(
        bloc: widget.cubit,
        selector: (s) => s.mapaAtual == null,
        builder: (context, semMapa) {
          if (semMapa) {
            return Scaffold(
              backgroundColor: MestreCores.escuroBackground,
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Nenhum mapa selecionado.',
                      style: TextStyle(color: MestreCores.escuroOnSurface),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: widget.onVoltarBiblioteca,
                      child: const Text('Voltar à Biblioteca de Mapas'),
                    ),
                  ],
                ),
              ),
            );
          }

          return Scaffold(
            backgroundColor: Colors.black,
            body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final maxW = constraints.maxWidth;
                final maxH = constraints.maxHeight;
                final ehTablet = maxW >= 600;
                final bottomSubBarra = ehTablet ? 16.0 : 66.0;

                return Stack(
                  children: [
                    // 1. O CANVAS DO MAPA OCUPA QUASE TODA A TELA
                    Positioned.fill(
                      child: MestreBattlemapWidget(
                        cubit: widget.cubit,
                        transformationController: _mapTransformController,
                        mostrarBannerStatus: false,
                        mostrarControlesZoom: false,
                        modoMedicao:
                            _ferramentaAtiva == FerramentaMesa.medirDistancia,
                        modoPing: _ferramentaAtiva == FerramentaMesa.pings,
                        modoAreaEfeito:
                            _ferramentaAtiva == FerramentaMesa.areaEfeito,
                        fogModoRevelar: _fogModoRevelar,
                      ),
                    ),

                    // Medição de Distância (só reconstrói quando origem/destino mudarem)
                    if (ehTablet || !_barraMobileExpandida)
                      Positioned(
                        bottom: bottomSubBarra,
                        left: ehTablet ? 80 : 12,
                        right: ehTablet ? 68 : 12,
                        child:
                            BlocSelector<
                              MestreCubit,
                              MestreState,
                              ({Posicao2D? orig, Posicao2D? dest})
                            >(
                              bloc: widget.cubit,
                              selector: (s) => (
                                orig: s.pontoOrigemMedicao,
                                dest: s.pontoDestinoMedicao,
                              ),
                              builder: (context, medicao) {
                                if (_ferramentaAtiva !=
                                        FerramentaMesa.medirDistancia ||
                                    medicao.orig == null) {
                                  return const SizedBox.shrink();
                                }
                                return _buildOverlayMedicaoDistancia(
                                  context,
                                  medicao.orig!,
                                  medicao.dest,
                                );
                              },
                            ),
                      ),

                    // 2. TOPO EMPILHADO SEM SOBREPOSIÇÃO (BARRA, STATUS, INICIATIVA E MAGIA LAN)
                    Positioned(
                      top: 8,
                      left: 8,
                      right: 8,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildBarraSuperiorTranslucida(
                            context,
                            compacto: maxW < 520,
                          ),
                          const SizedBox(height: 6),
                          Padding(
                            padding: EdgeInsets.only(left: ehTablet ? 68 : 0),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: _buildBannerModoAtivo(context),
                            ),
                          ),
                          _buildBarraIniciativa(
                            context,
                            indentLeft: ehTablet ? 68 : 0,
                          ),
                          _buildCardMagiaLanPendente(
                            context,
                            indentLeft: ehTablet ? 68 : 0,
                          ),
                        ],
                      ),
                    ),

                    // 3. CONTROLES DE ZOOM INDEPENDENTES DO PAINEL DE UTILIDADES
                    if (ehTablet)
                      Positioned(
                        right: 12,
                        bottom: 16,
                        child: _buildControlesZoomMapa(horizontal: false),
                      )
                    else
                      Positioned(
                        left: 12,
                        bottom: 16,
                        child: _buildControlesZoomMapa(horizontal: true),
                      ),

                    // 4. BARRA / PAINEL DE UTILIDADES DO MESTRE (RESPONSIVA)
                    if (ehTablet)
                      Positioned(
                        left: 12,
                        top: 80,
                        bottom: 80,
                        child: _buildBarraVerticalTablet(context),
                      )
                    else ...[
                      if (_barraMobileExpandida)
                        Positioned(
                          bottom: 66,
                          left: 12,
                          right: 12,
                          child: _buildPainelUtilidadesMobile(context),
                        ),
                      Positioned(
                        bottom: 16,
                        right: 12,
                        child: _buildBotaoUtilidadesMobile(context),
                      ),
                    ],

                    // Sub-barra contextual do Fog of War
                    if (_ferramentaAtiva == FerramentaMesa.fogOfWar &&
                        (ehTablet || !_barraMobileExpandida))
                      Positioned(
                        bottom: bottomSubBarra,
                        left: ehTablet ? 80 : 12,
                        right: ehTablet ? 68 : 12,
                        child: Align(
                          alignment: Alignment.bottomLeft,
                          child: _buildSubBarraFogOfWar(context),
                        ),
                      ),

                    // Sub-barra contextual de Área de Efeito T20
                    if (_ferramentaAtiva == FerramentaMesa.areaEfeito &&
                        (ehTablet || !_barraMobileExpandida))
                      Positioned(
                        bottom: bottomSubBarra,
                        left: ehTablet ? 80 : 12,
                        right: ehTablet ? 68 : 12,
                        child: _buildSubBarraAreaEfeito(context),
                      ),

                    // Log de combate (reuso direto de ArenaTerminalLog)
                    if (_ferramentaAtiva != FerramentaMesa.fogOfWar &&
                        _ferramentaAtiva != FerramentaMesa.areaEfeito &&
                        _ferramentaAtiva != FerramentaMesa.medirDistancia &&
                        (ehTablet || !_barraMobileExpandida))
                      Positioned(
                        bottom: bottomSubBarra,
                        left: ehTablet ? 80 : 12,
                        right: ehTablet ? 68 : 12,
                        child: BlocSelector<MestreCubit, MestreState, List<String>>(
                          bloc: widget.cubit,
                          selector: (s) =>
                              s.mapaAtual?.logCombateRecente ?? const [],
                          builder: (context, logs) {
                            if (logs.isEmpty) return const SizedBox.shrink();
                            return InkWell(
                              key: const Key('log_combate_mestre_vtt'),
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => showModalBottomSheet<void>(
                                context: context,
                                backgroundColor: const Color(0xFF0F172A),
                                builder: (_) => SafeArea(
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: SizedBox(
                                      height: 280,
                                      child: ArenaTerminalLog(
                                        logs: logs,
                                        expanded: true,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              child: ArenaTerminalLog(logs: logs, height: 72),
                            );
                          },
                        ),
                      ),

                    // 5. MINI FICHA FLUTUANTE ARRASTÁVEL DO TOKEN SELECIONADO
                    BlocSelector<MestreCubit, MestreState, TokenNoMapa?>(
                      bloc: widget.cubit,
                      selector: (s) {
                        final id = s.tokenSelecionadoParaMoverId;
                        final mapa = s.mapaAtual;
                        if (id == null || mapa == null) return null;
                        return mapa.tokens.where((t) => t.id == id).firstOrNull;
                      },
                      builder: (context, token) {
                        if (token == null) {
                          return const Positioned(
                            left: 0,
                            top: 0,
                            width: 0,
                            height: 0,
                            child: SizedBox.shrink(),
                          );
                        }
                        return _buildMiniFichaFlutuante(
                          context,
                          token,
                          maxW,
                          maxH,
                        );
                      },
                    ),
                  ],
                );
              },
            ),
          ),
        );
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // BARRA SUPERIOR TRANSLÚCIDA
  // ---------------------------------------------------------------------------

  Widget _buildBarraSuperiorTranslucida(
    BuildContext context, {
    required bool compacto,
  }) {
    return BlocSelector<
      MestreCubit,
      MestreState,
      ({
        String nomeMapa,
        bool salaAberta,
        int conectados,
        int total,
        bool enviando,
        bool enviado,
        bool emCombate,
        int rodada,
      })
    >(
      bloc: widget.cubit,
      selector: (s) {
        final sessao = s.sessaoAtual;
        final mapa = s.mapaAtual;
        return (
          nomeMapa: mapa?.nome ?? 'Mapa',
          salaAberta: s.statusLan != StatusConexaoLan.desligado,
          conectados:
              sessao?.elenco.where((e) => e.conectadoViaLan).length ?? 0,
          total: sessao?.elenco.length ?? 0,
          enviando: s.enviandoMapaAosJogadores,
          enviado: s.ultimoEnvioMapa != null,
          emCombate: mapa?.tokenTurnoAtualId != null,
          rodada: mapa?.rodadaCombate ?? 1,
        );
      },
      builder: (context, info) {
        final corPonto = info.salaAberta
            ? MestreCores.statusOnlineEscuro
            : MestreCores.statusOffline;
        final iniciativaVisivel = _painelIniciativaAberto || info.emCombate;

        final botaoEnviar = FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: info.enviando
                ? MestreCores.escuroVinho
                : MestreCores.escuroOuro,
            foregroundColor: info.enviando
                ? Colors.white
                : MestreCores.escuroOuroTexto,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          icon: info.enviando
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.send_rounded, size: 14),
          label: Text(
            info.enviando
                ? 'Enviando…'
                : (info.enviado ? 'Enviado!' : 'Enviar aos jogadores'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
          ),
          onPressed: () => widget.cubit.enviarMapaAosJogadores(),
        );

        final linhaPrincipal = Row(
          children: [
            IconButton(
              icon: const Icon(
                Icons.arrow_back,
                color: MestreCores.escuroOnSurface,
                size: 20,
              ),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 34, minHeight: 36),
              visualDensity: VisualDensity.compact,
              tooltip: 'Biblioteca de Mapas',
              onPressed: widget.onVoltarBiblioteca,
            ),
            const SizedBox(width: 2),
            // Seletor de Mapa
            Expanded(
              child: InkWell(
                onTap: () => _exibirSheetTrocarMapa(context),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          info.nomeMapa,
                          style: const TextStyle(
                            fontFamily: 'serif',
                            color: MestreCores.escuroOnSurface,
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const Icon(
                        Icons.arrow_drop_down,
                        color: MestreCores.escuroOuro,
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),

            // Botão de Descanso do Grupo (T20 JdA)
            Tooltip(
              message: 'Descanso do Grupo',
              child: InkWell(
                key: const Key('btn_descanso_grupo_mestre'),
                borderRadius: BorderRadius.circular(8),
                onTap: () => _exibirSheetDescansoGrupo(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: MestreCores.escuroSurfaceContainer,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: MestreCores.escuroOutline),
                  ),
                  child: const Icon(
                    Icons.hotel_outlined,
                    size: 14,
                    color: MestreCores.escuroOuro,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),

            // Botão do Rastreador de Iniciativa
            Tooltip(
              message: 'Rastreador de Iniciativa',
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(
                  () => _painelIniciativaAberto = !_painelIniciativaAberto,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: iniciativaVisivel
                        ? MestreCores.escuroVinho
                        : MestreCores.escuroSurfaceContainer,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: iniciativaVisivel
                          ? MestreCores.escuroOuro
                          : MestreCores.escuroOutline,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.sports_kabaddi_outlined,
                        size: 14,
                        color: iniciativaVisivel
                            ? MestreCores.escuroOuro
                            : MestreCores.escuroOnSurface,
                      ),
                      if (info.emCombate) ...[
                        const SizedBox(width: 4),
                        Text(
                          'Rd ${info.rodada}',
                          style: const TextStyle(
                            color: MestreCores.escuroOuro,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),

            // Indicador interativo da LAN (toque abre/encerra a sala LAN)
            Tooltip(
              message: info.salaAberta
                  ? 'Sala LAN aberta (toque para encerrar)'
                  : 'Sala LAN fechada (toque para abrir)',
              child: InkWell(
                key: const Key('badge_lan_mesa_jogo'),
                borderRadius: BorderRadius.circular(8),
                onTap: () => widget.cubit.alternarServidorLan(),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: MestreCores.escuroSurfaceContainer,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: info.salaAberta
                          ? MestreCores.statusOnlineEscuro
                          : MestreCores.escuroOutline,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.circle, size: 7, color: corPonto),
                      const SizedBox(width: 4),
                      Text(
                        '${info.conectados}/${info.total}',
                        style: MestreCores.estiloMono.copyWith(
                          color: MestreCores.escuroOnSurface,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            if (!compacto) ...[
              const SizedBox(width: 6),
              // Botão [Enviar mapa aos jogadores]
              botaoEnviar,
            ],
          ],
        );

        return Container(
          key: const Key('barra_superior_mesa_jogo'),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: MestreCores.escuroSurface.withValues(alpha: 0.90),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white12),
            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8)],
          ),
          child: compacto
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    linhaPrincipal,
                    const SizedBox(height: 6),
                    SizedBox(height: 32, child: botaoEnviar),
                  ],
                )
              : linhaPrincipal,
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // BANNER COMPACTO DE MODO ATIVO / PREVIEW (ABAIXO DA BARRA SUPERIOR)
  // ---------------------------------------------------------------------------

  Widget _buildBannerModoAtivo(BuildContext context) {
    return BlocSelector<
      MestreCubit,
      MestreState,
      ({bool emPreview, FerramentaMapaMestre ferramenta})
    >(
      bloc: widget.cubit,
      selector: (s) => (
        emPreview: s.estaEmPreviewJogador,
        ferramenta: s.ferramentaMapa,
      ),
      builder: (context, info) {
        final emPreview = info.emPreview;
        final String texto;
        final IconData icone;

        if (emPreview) {
          texto = 'Preview: Visão do Jogador (névoa e ocultos filtrados)';
          icone = Icons.visibility;
        } else if (_ferramentaAtiva == FerramentaMesa.areaEfeito) {
          texto = 'Modo: Área de Efeito T20 — toque no mapa para posicionar';
          icone = Icons.crisis_alert_outlined;
        } else if (_ferramentaAtiva == FerramentaMesa.medirDistancia) {
          texto = 'Modo: Medir Distância — toque na origem e no destino';
          icone = Icons.straighten_outlined;
        } else if (_ferramentaAtiva == FerramentaMesa.pings) {
          texto = 'Modo: Pings — toque no mapa para destacar uma posição';
          icone = Icons.place_outlined;
        } else {
          texto = 'Modo: ${info.ferramenta.rotulo} — ${info.ferramenta.dica}';
          icone = _ferramentaAtiva.icone;
        }

        return Container(
          key: const Key('banner_modo_mesa_jogo'),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: MestreCores.escuroSurface.withValues(alpha: 0.90),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: emPreview
                  ? Colors.cyanAccent
                  : MestreCores.escuroOuro.withValues(alpha: 0.55),
            ),
            boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 6)],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icone,
                size: 14,
                color: emPreview ? Colors.cyanAccent : MestreCores.escuroOuro,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  texto,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: MestreCores.escuroOnSurface,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // RASTREADOR DE INICIATIVA E TURNOS
  // ---------------------------------------------------------------------------

  Widget _buildBarraIniciativa(BuildContext context, {double indentLeft = 0}) {
    return BlocSelector<MestreCubit, MestreState, MapaBatalhaMestre?>(
      bloc: widget.cubit,
      selector: (s) => s.mapaAtual,
      builder: (context, mapa) {
        if (mapa == null) return const SizedBox.shrink();
        final emCombate = mapa.tokenTurnoAtualId != null;
        final aguardando = mapa.aguardandoIniciativaJogadores;
        if (!_painelIniciativaAberto && !emCombate && !aguardando) {
          return const SizedBox.shrink();
        }
        final ordenados = MestreCubit.ordenarTokensPorIniciativa(mapa.tokens);
        final herois = mapa.tokens.where((t) => t.ehHeroi).toList();
        final heroisProntos = herois.where((t) => t.iniciativa != null).length;

        return Padding(
          padding: EdgeInsets.only(top: 6, left: indentLeft),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: MestreCores.escuroSurface.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: (emCombate || aguardando)
                    ? MestreCores.escuroOuro.withValues(alpha: 0.65)
                    : Colors.white12,
              ),
              boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8)],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (aguardando) ...[
                  Row(
                    children: [
                      const Icon(
                        Icons.hourglass_top,
                        size: 14,
                        color: MestreCores.escuroOuro,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Aguardando iniciativa dos jogadores ($heroisProntos/${herois.length})',
                          style: const TextStyle(
                            color: MestreCores.escuroOuro,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      TextButton(
                        key: const Key('btn_iniciar_turnos_agora'),
                        style: TextButton.styleFrom(
                          foregroundColor: MestreCores.escuroOuro,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () =>
                            widget.cubit.iniciarTurnosAposIniciativa(),
                        child: const Text(
                          'Começar agora',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Divider(color: Colors.white12, height: 8),
                ],
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: MestreCores.escuroVinho,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Rd ${mapa.rodadaCombate}',
                        style: const TextStyle(
                          color: MestreCores.escuroOuro,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    TextButton.icon(
                      key: const Key('btn_iniciar_combate_surpresa'),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.amberAccent,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded, size: 15),
                      label: const Text(
                        'Iniciar',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onPressed: ordenados.isEmpty
                          ? null
                          : () => _abrirDialogIniciarCombate(context, mapa),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: MestreCores.escuroOuro,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                      icon: const Icon(Icons.casino_outlined, size: 15),
                      label: const Text(
                        'Rolar',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onPressed: ordenados.isEmpty
                          ? null
                          : () {
                              setState(() => _painelIniciativaAberto = true);
                              widget.cubit.rolarIniciativaCena();
                            },
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: ordenados.isEmpty
                          ? const Text(
                              'Adicione combatentes ao mapa para iniciar a fila.',
                              style: TextStyle(
                                color: MestreCores.escuroOnSurfaceVariant,
                                fontSize: 11,
                              ),
                              overflow: TextOverflow.ellipsis,
                            )
                    : SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: ordenados.map((t) {
                            final ativo = t.id == mapa.tokenTurnoAtualId;
                            return Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () {
                                  if (widget
                                          .cubit
                                          .state
                                          .tokenSelecionadoParaMoverId !=
                                      t.id) {
                                    widget.cubit.aoClicarTokenNoMapa(t);
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: ativo
                                        ? MestreCores.escuroVinho
                                        : MestreCores.escuroSurfaceContainer,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: ativo
                                          ? MestreCores.escuroOuro
                                          : MestreCores.escuroOutline,
                                      width: ativo ? 1.5 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      InkWell(
                                        onTap: () =>
                                            _editarIniciativaDialog(context, t),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 5,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.black38,
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                          child: Text(
                                            '${t.iniciativa ?? '–'}',
                                            style: MestreCores.estiloMono
                                                .copyWith(
                                                  color: ativo
                                                      ? MestreCores.escuroOuro
                                                      : MestreCores
                                                            .escuroOnSurface,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        t.nome,
                                        style: TextStyle(
                                          color: ativo
                                              ? Colors.white
                                              : MestreCores.escuroOnSurface,
                                          fontSize: 11,
                                          fontWeight: ativo
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                          decoration: t.pvAtual <= 0
                                              ? TextDecoration.lineThrough
                                              : null,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
              ),
              const SizedBox(width: 4),
              if (emCombate)
                BlocSelector<MestreCubit, MestreState, bool>(
                  bloc: widget.cubit,
                  selector: (s) => s.papelVisualizacao is VisaoMestre,
                  builder: (context, ehVisaoMestre) => !ehVisaoMestre
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: BotaoAgente(
                            key: const Key('btn_dica_tatica_mestre'),
                            agente: TipoAgente.tatico,
                            rotulo: 'Dica',
                            compacto: true,
                            onPressed: () => _abrirDicaTaticaMestre(context),
                          ),
                        ),
                ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: MestreCores.escuroOuro,
                  foregroundColor: MestreCores.escuroOuroTexto,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.skip_next, size: 15),
                label: const Text(
                  'Próx.',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                ),
                onPressed: ordenados.isEmpty
                    ? null
                    : () => widget.cubit.avancarTurno(),
              ),
                    PopupMenuButton<String>(
                      key: const Key('menu_duracao_mestre_mapa'),
                      icon: const Icon(
                        Icons.hourglass_bottom,
                        size: 18,
                        color: Colors.amberAccent,
                      ),
                      tooltip: 'Fim de Cena / Fim de Dia',
                      onSelected: (v) {
                        if (v == 'cena') {
                          widget.cubit.encerrarCenaNoMapa();
                        } else if (v == 'dia') {
                          widget.cubit.encerrarDiaNaSessao();
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'cena',
                          child: Text('🎬 Fim de Cena (mantém efeitos de Dia)'),
                        ),
                        PopupMenuItem(
                          value: 'dia',
                          child: Text('🌙 Fim de Dia (encerra Cena e Dia)'),
                        ),
                      ],
                    ),
                    if (emCombate || aguardando)
                      IconButton(
                        icon: const Icon(
                          Icons.stop_circle_outlined,
                          size: 18,
                          color: MestreCores.escuroOnSurfaceVariant,
                        ),
                        tooltip: 'Encerrar combate',
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          widget.cubit.encerrarCombate();
                          setState(() => _painelIniciativaAberto = false);
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _abrirDialogIniciarCombate(
    BuildContext context,
    MapaBatalhaMestre mapa,
  ) async {
    final surpresos = <String>{
      for (final t in mapa.tokens)
        if (t.condicoes.any((c) => c.toLowerCase() == 'surpreendido')) t.id,
    };
    final temHerois = mapa.tokens.any((t) => t.ehHeroi);

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: MestreCores.escuroSurface,
          title: const Text(
            'Iniciar combate',
            style: TextStyle(color: MestreCores.escuroOnSurface, fontSize: 16),
          ),
          content: SizedBox(
            width: 320,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    temHerois
                        ? 'Marque quem foi pego Surpreendido (perde a 1ª rodada). Inimigos rolam automático e jogadores recebem o botão para rolar a iniciativa.'
                        : 'Marque quem foi pego Surpreendido (perde a 1ª rodada).',
                    style: const TextStyle(
                      color: MestreCores.escuroOnSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final t in mapa.tokens)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      activeColor: MestreCores.escuroOuro,
                      title: Text(
                        t.nome,
                        style: const TextStyle(
                          color: MestreCores.escuroOnSurface,
                          fontSize: 13,
                        ),
                      ),
                      subtitle: Text(
                        t.ehHeroi ? 'Jogador' : 'Inimigo / NPC',
                        style: const TextStyle(
                          color: MestreCores.escuroOnSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                      value: surpresos.contains(t.id),
                      onChanged: (v) => setDialogState(() {
                        if (v == true) {
                          surpresos.add(t.id);
                        } else {
                          surpresos.remove(t.id);
                        }
                      }),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: MestreCores.escuroOuro,
                foregroundColor: MestreCores.escuroOuroTexto,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(temHerois ? 'Pedir iniciativa' : 'Iniciar'),
            ),
          ],
        ),
      ),
    );

    if (confirmar == true) {
      setState(() => _painelIniciativaAberto = true);
      widget.cubit.iniciarCombateComSurpresa(idsSurpresos: surpresos);
    }
  }

  Future<void> _editarIniciativaDialog(
    BuildContext context,
    TokenNoMapa token,
  ) async {
    final novoValor = await showDialog<int>(
      context: context,
      builder: (_) => _DialogEditarIniciativa(token: token),
    );
    if (novoValor != null) {
      widget.cubit.definirIniciativaToken(token.id, novoValor);
    }
  }

  // ---------------------------------------------------------------------------
  // CONTROLES DE ZOOM INDEPENDENTES DO PAINEL DE UTILIDADES
  // ---------------------------------------------------------------------------

  Widget _buildControlesZoomMapa({required bool horizontal}) {
    final botoes = <Widget>[
      IconButton(
        icon: const Icon(
          Icons.remove,
          size: 18,
          color: MestreCores.escuroOnSurface,
        ),
        tooltip: 'Afastar (-)',
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
        onPressed: _zoomOutMapa,
      ),
      horizontal
          ? Container(width: 1, height: 20, color: Colors.white12)
          : const Divider(color: Colors.white12, height: 1),
      IconButton(
        icon: const Icon(
          Icons.center_focus_strong,
          size: 18,
          color: MestreCores.escuroOuro,
        ),
        tooltip: 'Centralizar mapa',
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
        onPressed: _resetZoomMapa,
      ),
      horizontal
          ? Container(width: 1, height: 20, color: Colors.white12)
          : const Divider(color: Colors.white12, height: 1),
      IconButton(
        icon: const Icon(
          Icons.add,
          size: 18,
          color: MestreCores.escuroOnSurface,
        ),
        tooltip: 'Aproximar (+)',
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
        onPressed: _zoomInMapa,
      ),
    ];

    return Container(
      key: const Key('controles_zoom_mapa'),
      decoration: BoxDecoration(
        color: MestreCores.escuroSurface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8)],
      ),
      child: horizontal
          ? Row(mainAxisSize: MainAxisSize.min, children: botoes)
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: botoes.reversed.toList(),
            ),
    );
  }

  // ---------------------------------------------------------------------------
  // BARRA DE FERRAMENTAS: TABLET (VERTICAL 56 DP)
  // ---------------------------------------------------------------------------

  Widget _buildBarraVerticalTablet(BuildContext context) {
    return BlocSelector<MestreCubit, MestreState, bool>(
      bloc: widget.cubit,
      selector: (s) => s.estaEmPreviewJogador,
      builder: (context, emPreviewJogador) {
        return Container(
          width: 56,
          decoration: BoxDecoration(
            color: MestreCores.escuroSurface.withValues(alpha: 0.90),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white12),
            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 10)],
          ),
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ...FerramentaMesa.values.map((f) {
                    final sel = f == FerramentaMesa.visao
                        ? emPreviewJogador
                        : _ferramentaAtiva == f;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: GestureDetector(
                        onLongPress: () =>
                            _exibirPopupDetalheFerramenta(context, f),
                        child: IconButton(
                          icon: Icon(f.icone, size: 22),
                          color: sel
                              ? MestreCores.escuroOuro
                              : MestreCores.escuroOnSurfaceVariant,
                          style: IconButton.styleFrom(
                            backgroundColor: sel
                                ? MestreCores.escuroVinho
                                : Colors.transparent,
                          ),
                          tooltip: f.rotulo,
                          onPressed: () => _selecionarFerramenta(f),
                        ),
                      ),
                    );
                  }),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    child: Divider(color: Colors.white12, height: 1),
                  ),
                  IconButton(
                    key: const Key('btn_ajuda_utilidades_mestre'),
                    icon: const Icon(Icons.help_outline, size: 20),
                    color: MestreCores.escuroOuro,
                    tooltip: 'O que faz cada ferramenta?',
                    onPressed: () => _exibirPopupAjudaFerramentas(context),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // PAINEL DE UTILIDADES DO MESTRE: CELULAR (INDEPENDENTE DO ZOOM, SEM OVERFLOW)
  // ---------------------------------------------------------------------------

  Widget _buildBotaoUtilidadesMobile(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: const Key('btn_utilidades_mestre_mobile'),
        borderRadius: BorderRadius.circular(12),
        onTap: () =>
            setState(() => _barraMobileExpandida = !_barraMobileExpandida),
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: _barraMobileExpandida
                ? MestreCores.escuroVinho
                : MestreCores.escuroOuro,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _barraMobileExpandida
                  ? MestreCores.escuroOuro
                  : Colors.transparent,
            ),
            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8)],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _barraMobileExpandida ? Icons.close : _ferramentaAtiva.icone,
                size: 18,
                color: _barraMobileExpandida
                    ? MestreCores.escuroOuro
                    : MestreCores.escuroOuroTexto,
              ),
              const SizedBox(width: 6),
              Text(
                _barraMobileExpandida ? 'Fechar' : 'Ferramentas',
                style: TextStyle(
                  color: _barraMobileExpandida
                      ? MestreCores.escuroOuro
                      : MestreCores.escuroOuroTexto,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPainelUtilidadesMobile(BuildContext context) {
    final primeiraLinha = FerramentaMesa.values.sublist(0, 4);
    final segundaLinha = FerramentaMesa.values.sublist(4, 8);

    return BlocSelector<MestreCubit, MestreState, bool>(
      bloc: widget.cubit,
      selector: (s) => s.estaEmPreviewJogador,
      builder: (context, emPreviewJogador) {
        return Material(
          color: Colors.transparent,
          child: Container(
            key: const Key('painel_utilidades_mestre_mobile'),
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            decoration: BoxDecoration(
              color: MestreCores.escuroSurface.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: MestreCores.escuroOutline),
              boxShadow: const [
                BoxShadow(color: Colors.black87, blurRadius: 12),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.auto_fix_high_outlined,
                      size: 15,
                      color: MestreCores.escuroOuro,
                    ),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text(
                        'Utilidades do Mestre',
                        style: TextStyle(
                          color: MestreCores.escuroOnSurface,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    InkWell(
                      key: const Key('btn_ajuda_utilidades_mestre'),
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _exibirPopupAjudaFerramentas(context),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: MestreCores.escuroSurfaceContainer,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: MestreCores.escuroOuro.withValues(
                              alpha: 0.55,
                            ),
                          ),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.help_outline,
                              size: 14,
                              color: MestreCores.escuroOuro,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'O que faz?',
                              style: TextStyle(
                                color: MestreCores.escuroOuro,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _buildLinhaFerramentasMobile(
                  context,
                  primeiraLinha,
                  emPreviewJogador,
                ),
                const SizedBox(height: 6),
                _buildLinhaFerramentasMobile(
                  context,
                  segundaLinha,
                  emPreviewJogador,
                ),
                const SizedBox(height: 6),
                const Text(
                  'Toque longo em um botão ou toque em "O que faz?" para ver detalhes.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: MestreCores.escuroOnSurfaceVariant,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildLinhaFerramentasMobile(
    BuildContext context,
    List<FerramentaMesa> ferramentas,
    bool emPreviewJogador,
  ) {
    return Row(
      children: [
        for (int i = 0; i < ferramentas.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: _buildBotaoFerramentaMobileTile(
              context,
              ferramentas[i],
              emPreviewJogador,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBotaoFerramentaMobileTile(
    BuildContext context,
    FerramentaMesa f,
    bool emPreviewJogador,
  ) {
    final sel = f == FerramentaMesa.visao
        ? emPreviewJogador
        : _ferramentaAtiva == f;
    final corDestaque = f == FerramentaMesa.visao && sel
        ? Colors.cyanAccent
        : MestreCores.escuroOuro;

    return Tooltip(
      message: f.rotulo,
      triggerMode: TooltipTriggerMode.manual,
      child: InkWell(
        key: Key('btn_ferramenta_mestre_${f.name}'),
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          _selecionarFerramenta(f);
          setState(() => _barraMobileExpandida = false);
        },
        onLongPress: () => _exibirPopupDetalheFerramenta(context, f),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          decoration: BoxDecoration(
            color: sel
                ? MestreCores.escuroVinho
                : MestreCores.escuroSurfaceContainer,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: sel ? corDestaque : MestreCores.escuroOutline,
              width: sel ? 1.4 : 1.0,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                f.icone,
                size: 20,
                color: sel ? corDestaque : MestreCores.escuroOnSurface,
              ),
              const SizedBox(height: 4),
              Text(
                f.rotuloCurto,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: sel ? corDestaque : MestreCores.escuroOnSurfaceVariant,
                  fontSize: 10.5,
                  fontWeight: sel ? FontWeight.bold : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _exibirPopupAjudaFerramentas(BuildContext context) async {
    final maxH = MediaQuery.sizeOf(context).height;
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        key: const Key('popup_ajuda_ferramentas_mestre'),
        backgroundColor: MestreCores.escuroSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: MestreCores.escuroOuro.withValues(alpha: 0.6),
          ),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 420, maxHeight: maxH * 0.72),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.help_outline,
                      size: 18,
                      color: MestreCores.escuroOuro,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Utilidades do Mestre',
                        style: TextStyle(
                          color: MestreCores.escuroOnSurface,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.close,
                        size: 18,
                        color: MestreCores.escuroOnSurfaceVariant,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'Toque em qualquer item para ativá-lo no mapa.',
                  style: TextStyle(
                    color: MestreCores.escuroOnSurfaceVariant,
                    fontSize: 11.5,
                  ),
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: FerramentaMesa.values.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, index) {
                      final f = FerramentaMesa.values[index];
                      return InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          _selecionarFerramenta(f);
                          if (_barraMobileExpandida) {
                            setState(() => _barraMobileExpandida = false);
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: MestreCores.escuroSurfaceContainer,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: MestreCores.escuroOutline,
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: MestreCores.escuroVinho,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  f.icone,
                                  size: 18,
                                  color: MestreCores.escuroOuro,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      f.rotulo,
                                      style: const TextStyle(
                                        color: MestreCores.escuroOnSurface,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      f.descricao,
                                      style: const TextStyle(
                                        color:
                                            MestreCores.escuroOnSurfaceVariant,
                                        fontSize: 11.5,
                                        height: 1.3,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text(
                      'Fechar',
                      style: TextStyle(color: MestreCores.escuroOuro),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _exibirPopupDetalheFerramenta(
    BuildContext context,
    FerramentaMesa ferramenta,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        key: Key('popup_detalhe_ferramenta_${ferramenta.name}'),
        backgroundColor: MestreCores.escuroSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: MestreCores.escuroOuro.withValues(alpha: 0.7),
          ),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: MestreCores.escuroVinho,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        ferramenta.icone,
                        size: 20,
                        color: MestreCores.escuroOuro,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        ferramenta.rotulo,
                        style: const TextStyle(
                          color: MestreCores.escuroOnSurface,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  ferramenta.descricao,
                  style: const TextStyle(
                    color: MestreCores.escuroOnSurfaceVariant,
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: const Text(
                          'Fechar',
                          style: TextStyle(
                            color: MestreCores.escuroOnSurfaceVariant,
                          ),
                        ),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: MestreCores.escuroOuro,
                          foregroundColor: MestreCores.escuroOuroTexto,
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _selecionarFerramenta(ferramenta);
                          if (_barraMobileExpandida) {
                            setState(() => _barraMobileExpandida = false);
                          }
                        },
                        child: const Text(
                          'Usar agora',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _selecionarFerramenta(FerramentaMesa f) {
    if (f == FerramentaMesa.visao) {
      widget.cubit.alternarVisaoMestreJogador();
      return;
    }

    if (f == FerramentaMesa.adicionarToken) {
      _exibirSheetCriarTokenCombatente(context, abaInicial: 0);
      return;
    }

    if (f == FerramentaMesa.bestiario) {
      _exibirSheetCriarTokenCombatente(context, abaInicial: 1);
      return;
    }

    if (_ferramentaAtiva == FerramentaMesa.medirDistancia &&
        f != FerramentaMesa.medirDistancia) {
      widget.cubit.limparMedicao();
    }

    setState(() => _ferramentaAtiva = f);

    if (f == FerramentaMesa.selecionarMover) {
      widget.cubit.selecionarFerramentaMapa(
        FerramentaMapaMestre.moverPersonagens,
      );
    } else if (f == FerramentaMesa.fogOfWar) {
      widget.cubit.selecionarFerramentaMapa(FerramentaMapaMestre.nevoaDeGuerra);
    } else if (f == FerramentaMesa.medirDistancia ||
        f == FerramentaMesa.pings ||
        f == FerramentaMesa.areaEfeito) {
      widget.cubit.selecionarFerramentaMapa(
        FerramentaMapaMestre.moverPersonagens,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // SUB-BARRA FOG OF WAR (REVELAR / OCULTAR / REVELAR TUDO / OCULTAR TUDO)
  // ---------------------------------------------------------------------------

  Widget _buildSubBarraFogOfWar(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: MestreCores.escuroSurface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white24),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ChoiceChip(
            label: const Text('Revelar', style: TextStyle(fontSize: 11)),
            selected: _fogModoRevelar,
            selectedColor: MestreCores.escuroOuro,
            visualDensity: VisualDensity.compact,
            onSelected: (_) => setState(() => _fogModoRevelar = true),
          ),
          ChoiceChip(
            label: const Text('Ocultar', style: TextStyle(fontSize: 11)),
            selected: !_fogModoRevelar,
            selectedColor: MestreCores.statusAlertaEscuro,
            visualDensity: VisualDensity.compact,
            onSelected: (_) => setState(() => _fogModoRevelar = false),
          ),
          TextButton.icon(
            icon: const Icon(Icons.wb_sunny_outlined, size: 14),
            label: const Text('Revelar tudo', style: TextStyle(fontSize: 11)),
            style: TextButton.styleFrom(
              foregroundColor: MestreCores.escuroOuro,
              visualDensity: VisualDensity.compact,
            ),
            onPressed: () => widget.cubit.revelarTodoMapa(),
          ),
          TextButton.icon(
            icon: const Icon(Icons.nights_stay_outlined, size: 14),
            label: const Text('Ocultar tudo', style: TextStyle(fontSize: 11)),
            style: TextButton.styleFrom(
              foregroundColor: MestreCores.escuroOnSurfaceVariant,
              visualDensity: VisualDensity.compact,
            ),
            onPressed: () => widget.cubit.ocultarTodoMapa(),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SUB-BARRA ÁREA DE EFEITO T20 (CONE / ESFERA / CILINDRO / CUBO / LINHA)
  // ---------------------------------------------------------------------------

  Widget _buildSubBarraAreaEfeito(BuildContext context) {
    const formas = <({TipoArea tipo, String rotulo})>[
      (tipo: TipoArea.cone, rotulo: 'Cone'),
      (tipo: TipoArea.esfera, rotulo: 'Esfera (Raio)'),
      (tipo: TipoArea.cilindro, rotulo: 'Cilindro'),
      (tipo: TipoArea.cubo, rotulo: 'Cubo/Quad.'),
      (tipo: TipoArea.linha, rotulo: 'Linha'),
    ];
    const tamanhos = <double>[1.5, 3.0, 4.5, 6.0, 9.0, 12.0, 15.0];

    return BlocBuilder<MestreCubit, MestreState>(
      bloc: widget.cubit,
      buildWhen: (prev, curr) =>
          prev.formaAreaMestre != curr.formaAreaMestre ||
          prev.tamanhoAreaMestreMetros != curr.tamanhoAreaMestreMetros ||
          prev.areasEfeitoAtivas != curr.areasEfeitoAtivas ||
          prev.mapaAtual?.tokens != curr.mapaAtual?.tokens,
      builder: (context, state) {
        final atingidos = widget.cubit.tokensAfetadosPelaArea();
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: MestreCores.escuroSurface.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Colors.amberAccent.withValues(alpha: 0.5),
            ),
            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8)],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text(
                    'Forma:',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  for (final f in formas)
                    ChoiceChip(
                      key: Key('chip_mestre_aoe_${f.tipo.name}'),
                      label: Text(
                        f.rotulo,
                        style: const TextStyle(fontSize: 11),
                      ),
                      selected: state.formaAreaMestre == f.tipo,
                      selectedColor: Colors.amber.shade800,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => widget.cubit
                          .configurarFerramentaAreaMestre(forma: f.tipo),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text(
                    'Tamanho:',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  for (final m in tamanhos)
                    ChoiceChip(
                      key: Key(
                        'chip_mestre_aoe_tam_${m == m.roundToDouble() ? "${m.toInt()}m" : "${m}m"}',
                      ),
                      label: Text(
                        m == m.roundToDouble()
                            ? '${m.toInt()}m'
                            : '${m.toStringAsFixed(1).replaceAll('.', ',')}m',
                        style: const TextStyle(fontSize: 11),
                      ),
                      selected:
                          (state.tamanhoAreaMestreMetros - m).abs() < 0.01,
                      selectedColor: Colors.indigo,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => widget.cubit
                          .configurarFerramentaAreaMestre(tamanhoMetros: m),
                    ),
                  if (state.areasEfeitoAtivas.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    FilledButton.tonalIcon(
                      key: const Key('btn_mestre_aplicar_dano_area'),
                      icon: const Icon(Icons.bolt, size: 15),
                      label: Text(
                        'Dano/Cura (${atingidos.length} alvo${atingidos.length == 1 ? '' : 's'})',
                        style: const TextStyle(fontSize: 11),
                      ),
                      onPressed: atingidos.isEmpty
                          ? null
                          : () =>
                                _exibirDialogDanoAreaMestre(context, atingidos),
                    ),
                    TextButton.icon(
                      key: const Key('btn_mestre_limpar_areas'),
                      icon: const Icon(Icons.clear, size: 14),
                      label: const Text(
                        'Limpar',
                        style: TextStyle(fontSize: 11),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.redAccent,
                      ),
                      onPressed: () => widget.cubit.limparAreasEfeito(),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  void _exibirDialogDanoAreaMestre(
    BuildContext context,
    List<TokenNoMapa> atingidos,
  ) {
    int qtdDados = 4;
    int tipoDado = 6;
    int modDano = 0;
    bool ehCura = false;
    final roller = DiceRollService();

    showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final expr = modDano == 0
                ? '${qtdDados}d$tipoDado'
                : (modDano > 0
                      ? '${qtdDados}d$tipoDado+$modDano'
                      : '${qtdDados}d$tipoDado$modDano');
            return AlertDialog(
              backgroundColor: const Color(0xFF1E293B),
              title: Text(
                'Rolar e Aplicar na Área (${atingidos.length} alvos)',
                style: const TextStyle(color: Colors.white, fontSize: 15),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Alvos: ${atingidos.map((t) => t.nome).join(', ')}',
                      style: const TextStyle(
                        color: Colors.amberAccent,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      children: [
                        ChoiceChip(
                          label: const Text('Dano'),
                          selected: !ehCura,
                          selectedColor: Colors.red.shade800,
                          onSelected: (_) =>
                              setDialogState(() => ehCura = false),
                        ),
                        ChoiceChip(
                          label: const Text('Cura'),
                          selected: ehCura,
                          selectedColor: Colors.green.shade800,
                          onSelected: (_) =>
                              setDialogState(() => ehCura = true),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [2, 4, 6, 8, 10, 12, 20, 100].map((faces) {
                        return ChoiceChip(
                          label: Text('d$faces'),
                          selected: tipoDado == faces,
                          selectedColor: Colors.indigo,
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) =>
                              setDialogState(() => tipoDado = faces),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Qtd. Dados:',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                        Row(
                          children: [
                            IconButton(
                              icon: const Icon(
                                Icons.remove_circle_outline,
                                color: Colors.white70,
                              ),
                              onPressed: qtdDados > 1
                                  ? () => setDialogState(() => qtdDados--)
                                  : null,
                            ),
                            Text(
                              '$qtdDados',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.add_circle_outline,
                                color: Colors.white70,
                              ),
                              onPressed: () => setDialogState(() => qtdDados++),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Modificador:',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                        Row(
                          children: [
                            IconButton(
                              icon: const Icon(
                                Icons.remove_circle_outline,
                                color: Colors.white70,
                              ),
                              onPressed: () => setDialogState(() => modDano--),
                            ),
                            Text(
                              modDano >= 0 ? '+$modDano' : '$modDano',
                              style: const TextStyle(
                                color: Colors.cyanAccent,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.add_circle_outline,
                                color: Colors.white70,
                              ),
                              onPressed: () => setDialogState(() => modDano++),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancelar'),
                ),
                OutlinedButton(
                  onPressed: () {
                    final r = roller.rolarDano(expressaoDano: expr);
                    widget.cubit.aplicarDanoOuCuraEmLote(
                      tokenIds: atingidos.map((t) => t.id).toList(),
                      valor: r.total,
                      ehCura: ehCura,
                      ehMetade: true,
                      motivo:
                          '🎲 Área Mestre ($expr = ${r.total}, Metade = ${(r.total / 2).floor()}) em ${atingidos.length} alvos.',
                    );
                    Navigator.pop(ctx);
                  },
                  child: Text('Metade ($expr)'),
                ),
                FilledButton(
                  onPressed: () {
                    final r = roller.rolarDano(expressaoDano: expr);
                    widget.cubit.aplicarDanoOuCuraEmLote(
                      tokenIds: atingidos.map((t) => t.id).toList(),
                      valor: r.total,
                      ehCura: ehCura,
                      motivo:
                          '🎲 Área Mestre ($expr = ${r.total}) em ${atingidos.length} alvos.',
                    );
                    Navigator.pop(ctx);
                  },
                  child: Text('Total ($expr)'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // CARD FLUTUANTE DE RESOLUÇÃO 1-TOQUE PARA MAGIA LAN (OPÇÃO A)
  // ---------------------------------------------------------------------------

  Widget _buildCardMagiaLanPendente(
    BuildContext context, {
    double indentLeft = 0,
  }) {
    return BlocBuilder<MestreCubit, MestreState>(
      bloc: widget.cubit,
      buildWhen: (prev, curr) =>
          prev.magiasLanPendentes != curr.magiasLanPendentes ||
          prev.mapaAtual?.tokens != curr.mapaAtual?.tokens,
      builder: (context, state) {
        final pendente = state.magiaLanPendente;
        final totalFila = state.magiasLanPendentes.length;
        final mapa = state.mapaAtual;
        if (pendente == null || mapa == null) {
          return const SizedBox.shrink();
        }

        final tokensPorId = <String, TokenNoMapa>{
          for (final t in mapa.tokens) t.id: t,
        };
        final alvosTokens = pendente.alvosPendentesIds
            .map((id) => tokensPorId[id])
            .whereType<TokenNoMapa>()
            .toList();

        return Padding(
          padding: EdgeInsets.only(top: 6, left: indentLeft),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Container(
                key: const Key('card_magia_lan_pendente_mestre'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.96),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.amberAccent, width: 1.5),
                  boxShadow: const [
                    BoxShadow(color: Colors.black87, blurRadius: 12),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.auto_awesome,
                          color: Colors.amberAccent,
                          size: 16,
                        ),
                        if (totalFila > 1) ...[
                          const SizedBox(width: 6),
                          Container(
                            key: const Key('badge_fila_arbitragem_lan'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.amberAccent.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Fila 1/$totalFila',
                              style: const TextStyle(
                                color: Colors.amberAccent,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${pendente.lancadorNome} lançou ${pendente.magiaNome} (${pendente.custoPm} PM • ${pendente.expressaoDados} = ${pendente.valorRolado} ${pendente.ehCura ? "Cura" : "Dano"})',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        IconButton(
                          key: const Key('btn_fechar_magia_lan_pendente'),
                          icon: const Icon(
                            Icons.close,
                            size: 18,
                            color: Colors.white54,
                          ),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () =>
                              widget.cubit.descartarMagiaLanPendente(),
                        ),
                      ],
                    ),
                    if (pendente.cdMagia != null ||
                        pendente.resistenciaResumo != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        '🎯 ${pendente.cdMagia != null ? "CD ${pendente.cdMagia}" : "Resistência"}${pendente.resistenciaResumo != null ? " • ${pendente.resistenciaResumo}" : ""}',
                        style: const TextStyle(
                          color: Color(0xFFFBBF24),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    if (pendente.rotuloArea != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        '📐 Área: ${pendente.rotuloArea}',
                        style: const TextStyle(
                          color: Colors.cyanAccent,
                          fontSize: 11,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    if (alvosTokens.isEmpty)
                      const Text(
                        'Nenhum token atingido na área.',
                        style: TextStyle(color: Colors.white70, fontSize: 11.5),
                      )
                    else ...[
                      for (final tok in alvosTokens)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${tok.ehHeroi ? "🔵" : "🔴"} ${tok.nome} (${tok.pvAtual}/${tok.pvMax} PV)',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              TextButton(
                                key: Key('btn_magia_lan_total_${tok.id}'),
                                style: TextButton.styleFrom(
                                  foregroundColor: pendente.ehCura
                                      ? Colors.greenAccent
                                      : Colors.redAccent,
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: () =>
                                    widget.cubit.resolverAlvoMagiaLanPendente(
                                      tokenId: tok.id,
                                      aplicar: true,
                                    ),
                                child: Text(
                                  pendente.ehCura
                                      ? 'Total (+${pendente.valorRolado})'
                                      : 'Total (-${pendente.valorRolado})',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              if (!pendente.ehCura)
                                TextButton(
                                  key: Key('btn_magia_lan_metade_${tok.id}'),
                                  style: TextButton.styleFrom(
                                    foregroundColor: Colors.orangeAccent,
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  onPressed: () =>
                                      widget.cubit.resolverAlvoMagiaLanPendente(
                                        tokenId: tok.id,
                                        aplicar: true,
                                        ehMetade: true,
                                      ),
                                  child: Text(
                                    'Metade (-${pendente.valorMetade})',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              TextButton(
                                key: Key('btn_magia_lan_ignorar_${tok.id}'),
                                style: TextButton.styleFrom(
                                  foregroundColor: Colors.white54,
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: () =>
                                    widget.cubit.resolverAlvoMagiaLanPendente(
                                      tokenId: tok.id,
                                      aplicar: false,
                                    ),
                                child: const Text(
                                  'Ignorar',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (alvosTokens.length > 1) ...[
                        const Divider(color: Colors.white12, height: 10),
                        Wrap(
                          spacing: 8,
                          children: [
                            FilledButton.tonal(
                              key: const Key('btn_magia_lan_total_todos'),
                              onPressed: () => widget.cubit
                                  .resolverTodosMagiaLanPendente(aplicar: true),
                              child: Text(
                                'Total em Todos (${alvosTokens.length})',
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                            if (!pendente.ehCura)
                              OutlinedButton(
                                key: const Key('btn_magia_lan_metade_todos'),
                                onPressed: () =>
                                    widget.cubit.resolverTodosMagiaLanPendente(
                                      aplicar: true,
                                      ehMetade: true,
                                    ),
                                child: Text(
                                  'Metade em Todos (-${pendente.valorMetade})',
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // OVERLAY MEDIÇÃO DE DISTÂNCIA
  // ---------------------------------------------------------------------------

  Widget _buildOverlayMedicaoDistancia(
    BuildContext context,
    Posicao2D orig,
    Posicao2D? dest,
  ) {
    final String textoMedicao;
    if (dest == null) {
      textoMedicao =
          'Origem (${orig.x}, ${orig.y}) — toque no destino para medir';
    } else {
      final dx = (dest.x - orig.x).abs();
      final dy = (dest.y - orig.y).abs();
      final diagonais = min(dx, dy);
      final retas = (dx - dy).abs();
      final metros = (retas * 1.5) + (diagonais * 3.0); // Regra diagonal 3m T20
      textoMedicao =
          'Distância: ${metros.toStringAsFixed(1)} metros ($retas retas + $diagonais diag)';
    }

    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: MestreCores.escuroSurface.withValues(alpha: 0.95),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: MestreCores.escuroOuro),
          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 10)],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.straighten,
              color: MestreCores.escuroOuro,
              size: 20,
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                textoMedicao,
                style: const TextStyle(
                  color: MestreCores.escuroOnSurface,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 12),
            IconButton(
              icon: const Icon(
                Icons.close,
                size: 16,
                color: MestreCores.escuroOnSurfaceVariant,
              ),
              onPressed: () => widget.cubit.limparMedicao(),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // MINI FICHA FLUTUANTE DO TOKEN SELECIONADO (ARRASTÁVEL E MINIMIZÁVEL)
  // ---------------------------------------------------------------------------

  Widget _buildMiniFichaFlutuante(
    BuildContext context,
    TokenNoMapa token,
    double maxW,
    double maxH,
  ) {
    final monstro = token.monstro ??
        (token.monstroId != null ? BancoDeAmeacas.getById(token.monstroId!) : null);
    final minimizada = _miniFichaMinimizada ?? token.ehHeroi;

    final ehTablet = maxW >= 600;
    final larguraCard = ehTablet ? 344.0 : (maxW - 16).clamp(240.0, 380.0);
    final maxLeft = (maxW - larguraCard - 8.0).clamp(8.0, maxW);
    final maxTop = (maxH - 68.0).clamp(68.0, maxH);

    final defaultLeft = ehTablet
        ? (maxW - larguraCard - 12.0).clamp(8.0, maxLeft)
        : (maxW - larguraCard) / 2;
    final defaultTop = ehTablet ? 68.0 : (maxH - 270.0).clamp(68.0, maxTop);

    final posAtual = _posicaoMiniFicha ?? Offset(defaultLeft, defaultTop);
    final left = posAtual.dx.clamp(8.0, maxLeft);
    final top = posAtual.dy.clamp(64.0, maxTop);
    final maxHeightDisponivel = (maxH - top - 8.0).clamp(110.0, maxH * 0.62);

    return Positioned(
      left: left,
      top: top,
      width: larguraCard,
      child: Material(
        color: Colors.transparent,
        child: Container(
          constraints: BoxConstraints(maxHeight: maxHeightDisponivel),
          padding: const EdgeInsets.fromLTRB(10, 8, 8, 10),
          decoration: BoxDecoration(
            color: MestreCores.escuroSurface.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: MestreCores.escuroOutline),
            boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 14)],
          ),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Cabeçalho arrastável (handle livre no mapa)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanUpdate: (details) {
                      setState(() {
                        final base =
                            _posicaoMiniFicha ??
                            Offset(defaultLeft, defaultTop);
                        _posicaoMiniFicha = Offset(
                          (base.dx + details.delta.dx).clamp(8.0, maxLeft),
                          (base.dy + details.delta.dy).clamp(64.0, maxTop),
                        );
                      });
                    },
                    child: Row(
                      children: [
                        const Tooltip(
                          message: 'Arrastar mini ficha',
                          child: Icon(
                            Icons.drag_indicator,
                            size: 18,
                            color: MestreCores.escuroOnSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: token.ehHeroi
                                ? MestreCores.escuroVinho
                                : MestreCores.statusAlertaEscuro,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: TokenAvatarWidget(
                            nome: token.nome,
                            retrato: token.retrato,
                            iconeRaca: token.iconeRaca,
                            size: 28,
                            fontSize: 12,
                            duasIniciais: false,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                token.nome.isEmpty ? 'Combatente' : token.nome,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: MestreCores.escuroOnSurface,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                minimizada
                                    ? 'PV ${token.pvAtual}/${token.pvMax} • Def ${token.defesa} • ${token.deslocamentoMetros}m'
                                    : [
                                        if (monstro != null)
                                          'ND ${monstro.nd} (${monstro.papel.label})',
                                        'Def: ${token.defesa}',
                                        'Desl: ${token.deslocamentoMetros}m',
                                        if (token.tamanhoQuadrados > 1)
                                          '${token.tamanhoQuadrados}×${token.tamanhoQuadrados}',
                                        token.visivelParaJogadores
                                            ? 'Visível'
                                            : 'Oculto',
                                      ].join(' • '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: MestreCores.escuroOnSurfaceVariant,
                                  fontSize: 10.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!minimizada) ...[
                          IconButton(
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            padding: EdgeInsets.zero,
                            icon: Icon(
                              token.visivelParaJogadores
                                  ? Icons.visibility
                                  : Icons.visibility_off,
                              size: 18,
                              color: token.visivelParaJogadores
                                  ? MestreCores.statusOnlineEscuro
                                  : MestreCores.statusAlertaEscuro,
                            ),
                            tooltip: 'Mostrar/Ocultar para jogadores',
                            onPressed: () => widget.cubit
                                .alternarVisibilidadeToken(token.id),
                          ),
                          IconButton(
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            padding: EdgeInsets.zero,
                            icon: const Icon(
                              Icons.delete_outline,
                              size: 18,
                              color: MestreCores.statusAlertaEscuro,
                            ),
                            tooltip: 'Remover do mapa',
                            onPressed: () =>
                                widget.cubit.removerTokenDoMapa(token.id),
                          ),
                        ],
                        IconButton(
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            minimizada ? Icons.expand_more : Icons.expand_less,
                            size: 20,
                            color: MestreCores.escuroOuro,
                          ),
                          tooltip: minimizada
                              ? 'Expandir ficha'
                              : 'Minimizar ficha',
                          onPressed: () => setState(
                            () => _miniFichaMinimizada = !minimizada,
                          ),
                        ),
                        IconButton(
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          padding: EdgeInsets.zero,
                          icon: const Icon(
                            Icons.close,
                            size: 18,
                            color: MestreCores.escuroOnSurfaceVariant,
                          ),
                          tooltip: 'Desselecionar token',
                          onPressed: () =>
                              widget.cubit.aoClicarTokenNoMapa(token),
                        ),
                      ],
                    ),
                  ),

                  if (!minimizada) ...[
                    const SizedBox(height: 8),

                    // PV e PM com botões rápidos (+/-) e toque para lote/RD
                    Row(
                      children: [
                        Expanded(
                          child: _buildAjustePontos(
                            'PV',
                            token.pvAtual,
                            token.pvMax,
                            Colors.redAccent,
                            (delta) {
                              widget.cubit.ajustarPvToken(token.id, delta);
                            },
                            onEditarEmLote: () =>
                                _exibirSheetAjustePontosEmLote(
                                  context,
                                  token: token,
                                  rotulo: 'PV',
                                  atual: token.pvAtual,
                                  maxValor: token.pvMax,
                                  cor: Colors.redAccent,
                                  rd: token.monstro?.rd ?? const {},
                                  onDelta: (d) =>
                                      widget.cubit.ajustarPvToken(token.id, d),
                                ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildAjustePontos(
                            'PM',
                            token.pmAtual,
                            token.pmMax,
                            Colors.blueAccent,
                            (delta) {
                              widget.cubit.ajustarPmToken(token.id, delta);
                            },
                            onEditarEmLote: () =>
                                _exibirSheetAjustePontosEmLote(
                                  context,
                                  token: token,
                                  rotulo: 'PM',
                                  atual: token.pmAtual,
                                  maxValor: token.pmMax,
                                  cor: Colors.blueAccent,
                                  rd: const {},
                                  onDelta: (d) =>
                                      widget.cubit.ajustarPmToken(token.id, d),
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Condições Ativas (chips)
                    Row(
                      children: [
                        const Text(
                          'Condições: ',
                          style: TextStyle(
                            color: MestreCores.escuroOnSurfaceVariant,
                            fontSize: 11,
                          ),
                        ),
                        Expanded(
                          child: Wrap(
                            spacing: 4,
                            children: [
                              ...token.condicoes.map(
                                (c) => Chip(
                                  label: Text(
                                    c,
                                    style: const TextStyle(fontSize: 10),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  onDeleted: () => widget.cubit
                                      .removerCondicaoToken(token.id, c),
                                ),
                              ),
                              ActionChip(
                                label: const Text(
                                  '+ Condição',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: MestreCores.escuroOuro,
                                  ),
                                ),
                                visualDensity: VisualDensity.compact,
                                onPressed: () => _exibirDialogAdicionarCondicao(
                                  context,
                                  token,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    // Buffs / Debuffs com contagem de rodadas (tela do Mestre)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 6),
                          child: Text(
                            'Efeitos: ',
                            style: TextStyle(
                              color: MestreCores.escuroOnSurfaceVariant,
                              fontSize: 11,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            children: [
                              ...token.efeitos.map(
                                (ef) => _buildChipEfeitoToken(token, ef),
                              ),
                              ActionChip(
                                label: const Text(
                                  '+ Buff/Debuff',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: MestreCores.escuroOuro,
                                  ),
                                ),
                                visualDensity: VisualDensity.compact,
                                onPressed: () =>
                                    _exibirSheetAdicionarEfeito(context, token),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    if (monstro != null) ...[
                      if (monstro.ataques.isNotEmpty &&
                          widget.cubit.state.mapaAtual != null) ...[
                        const SizedBox(height: 6),
                        _buildSecaoAtaqueMonstroNoMapa(
                          context,
                          mapa: widget.cubit.state.mapaAtual!,
                          atacante: token,
                          monstro: monstro,
                        ),
                      ],
                      const SizedBox(height: 4),
                      Theme(
                        data: ThemeData.dark(useMaterial3: true),
                        child: ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          childrenPadding: const EdgeInsets.only(top: 4),
                          dense: true,
                          iconColor: MestreCores.escuroOuro,
                          collapsedIconColor: MestreCores.escuroOuro,
                          title: const Text(
                            'Ficha Rápida de Combate',
                            style: TextStyle(
                              color: MestreCores.escuroOuro,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          children: [
                            FichaRapidaMonstroCard(
                              monstro: monstro,
                              habilidadesRecargaGastas: token.habilidadesGastas,
                              onAlternarRecarga: (nomeHab) =>
                                  widget.cubit.alternarRecargaHabilidadeToken(
                                    token.id,
                                    nomeHab,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSecaoAtaqueMonstroNoMapa(
    BuildContext context, {
    required MapaBatalhaMestre mapa,
    required TokenNoMapa atacante,
    required Monstro monstro,
  }) {
    final alvos = mapa.tokens
        .where((t) => t.id != atacante.id && t.ehHeroi)
        .toList();
    if (alvos.isEmpty) return const SizedBox.shrink();

    alvos.sort((a, b) {
      final da = atacante.posicao.distanciaMetrosAreas(
        a.posicao,
        tamanhoEsta: atacante.tamanhoQuadrados,
        tamanhoOutra: a.tamanhoQuadrados,
      );
      final db = atacante.posicao.distanciaMetrosAreas(
        b.posicao,
        tamanhoEsta: atacante.tamanhoQuadrados,
        tamanhoOutra: b.tamanhoQuadrados,
      );
      return da.compareTo(db);
    });

    String alvoSelecionadoId = alvos.first.id;
    return StatefulBuilder(
      builder: (ctx, setLocal) {
        final alvoAtual =
            alvos.where((a) => a.id == alvoSelecionadoId).firstOrNull ??
            alvos.first;
        return Container(
          key: const Key('secao_ataque_monstro_no_mapa'),
          width: double.infinity,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: MestreCores.escuroSurfaceContainer,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: const Color(0xFFB91C1C).withValues(alpha: 0.45),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '⚔️ Atacar Alvo (d20 vs DEF • PV auto)',
                style: TextStyle(
                  color: Colors.amberAccent,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final h in alvos)
                    ChoiceChip(
                      label: Text(
                        '${h.nome} (${atacante.posicao.distanciaMetrosAreas(h.posicao, tamanhoEsta: atacante.tamanhoQuadrados, tamanhoOutra: h.tamanhoQuadrados).toStringAsFixed(1)}m)',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: h.id == alvoAtual.id
                              ? Colors.white
                              : Colors.white70,
                        ),
                      ),
                      selected: h.id == alvoAtual.id,
                      backgroundColor: const Color(0xFF0F172A),
                      selectedColor: const Color(0xFFB91C1C),
                      checkmarkColor: Colors.white,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) =>
                          setLocal(() => alvoSelecionadoId = h.id),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final atq in monstro.ataques)
                    FilledButton.icon(
                      key: Key('btn_mestre_atacar_${atq.nome}'),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFB91C1C),
                        foregroundColor: Colors.white,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                      ),
                      icon: const Icon(Icons.casino, size: 13),
                      label: Text(
                        '${atq.nome} (+${atq.bonusAtaque} • ${atq.dano})',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onPressed: () {
                        widget.cubit.executarAtaqueMonstroNoMapa(
                          atacanteId: atacante.id,
                          alvoId: alvoAtual.id,
                          ataque: atq,
                        );
                      },
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAjustePontos(
    String rotulo,
    int atual,
    int maxValor,
    Color cor,
    ValueChanged<int> onDelta, {
    VoidCallback? onEditarEmLote,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: MestreCores.escuroSurfaceContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: onEditarEmLote,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  '$rotulo: $atual/$maxValor',
                  maxLines: 1,
                  style: TextStyle(
                    color: cor,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    decoration: onEditarEmLote != null
                        ? TextDecoration.underline
                        : null,
                    decorationStyle: TextDecorationStyle.dotted,
                    decorationColor: cor.withValues(alpha: 0.7),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: () => onDelta(-1),
                child: const Padding(
                  padding: EdgeInsets.all(3),
                  child: Icon(Icons.remove, size: 16, color: Colors.white70),
                ),
              ),
              InkWell(
                onTap: () => onDelta(1),
                child: const Padding(
                  padding: EdgeInsets.all(3),
                  child: Icon(Icons.add, size: 16, color: Colors.white70),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _exibirSheetAjustePontosEmLote(
    BuildContext context, {
    required TokenNoMapa token,
    required String rotulo,
    required int atual,
    required int maxValor,
    required Color cor,
    required Map<String, int> rd,
    required ValueChanged<int> onDelta,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: MestreCores.escuroSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => _SheetAjustePontosEmLote(
        tokenNome: token.nome,
        rotulo: rotulo,
        atual: atual,
        maxValor: maxValor,
        cor: cor,
        rd: rd,
        onDelta: onDelta,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SHEET: CRIAR INIMIGO / NPC OU ESCOLHER DO BESTIÁRIO (PARTE 4)
  // ---------------------------------------------------------------------------

  void _exibirSheetCriarTokenCombatente(
    BuildContext context, {
    int abaInicial = 0,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: MestreCores.escuroSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => _SheetCriarTokenCombatente(
        cubit: widget.cubit,
        abaInicial: abaInicial,
      ),
    );
  }

  void _exibirDialogAdicionarCondicao(BuildContext context, TokenNoMapa token) {
    const condicoesComuns = [
      'Abalado',
      'Caído',
      'Cego',
      'Desprevenido',
      'Enfeitiçado',
      'Fatigado',
      'Furtivo',
      'Imobilizado',
      'Inconsciente',
      'Lento',
      'Sangrando',
      'Surpreendido',
      'Vulnerável',
    ];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: MestreCores.escuroSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => AppBottomSheetContainer(
        scrollable: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Aplicar Condição',
              style: TextStyle(
                fontFamily: 'serif',
                color: MestreCores.escuroOnSurface,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: condicoesComuns.map((c) {
                return ActionChip(
                  label: Text(c, style: const TextStyle(fontSize: 11)),
                  onPressed: () {
                    widget.cubit.adicionarCondicaoToken(token.id, c);
                    Navigator.pop(ctx);
                  },
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  void _exibirSheetDescansoGrupo(BuildContext context) {
    final opcoes =
        <({String titulo, String subtitulo, double mult, bool total, IconData icone, Color cor})>[
      (
        titulo: 'Descanso Ruim',
        subtitulo: 'Recupera ½ do Nível em PV e PM (mín. 1)',
        mult: 0.5,
        total: false,
        icone: Icons.bedtime_off_outlined,
        cor: Colors.orangeAccent,
      ),
      (
        titulo: 'Descanso Normal',
        subtitulo: 'Recupera 1× o Nível em PV e PM (padrão T20)',
        mult: 1.0,
        total: false,
        icone: Icons.hotel_outlined,
        cor: Colors.lightBlueAccent,
      ),
      (
        titulo: 'Descanso Confortável',
        subtitulo: 'Recupera 2× o Nível em PV e PM',
        mult: 2.0,
        total: false,
        icone: Icons.king_bed_outlined,
        cor: Colors.greenAccent,
      ),
      (
        titulo: 'Descanso Luxuoso',
        subtitulo: 'Recupera 3× o Nível em PV e PM',
        mult: 3.0,
        total: false,
        icone: Icons.auto_awesome,
        cor: MestreCores.escuroOuro,
      ),
      (
        titulo: 'Recuperação Total (100%)',
        subtitulo: 'Restaura PV e PM máximos de todos os heróis',
        mult: 1.0,
        total: true,
        icone: Icons.favorite_outline,
        cor: Colors.pinkAccent,
      ),
    ];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: MestreCores.escuroSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => AppBottomSheetContainer(
        scrollable: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Descanso do Grupo',
              style: TextStyle(
                fontFamily: 'serif',
                color: MestreCores.escuroOnSurface,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Recupera PV e PM de todos os heróis no mapa e sincroniza via LAN.',
              style: TextStyle(
                color: MestreCores.escuroOnSurfaceVariant,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 12),
            ...opcoes.map(
              (op) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: MestreCores.escuroSurfaceContainer,
                  borderRadius: BorderRadius.circular(10),
                  child: ListTile(
                    dense: true,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: const BorderSide(color: MestreCores.escuroOutline),
                    ),
                    leading: Icon(op.icone, color: op.cor, size: 20),
                    title: Text(
                      op.titulo,
                      style: const TextStyle(
                        color: MestreCores.escuroOnSurface,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    subtitle: Text(
                      op.subtitulo,
                      style: const TextStyle(
                        color: MestreCores.escuroOnSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                    onTap: () {
                      final qtd = widget.cubit.aplicarDescansoGrupo(
                        multiplicador: op.mult,
                        rotulo: op.titulo,
                        recuperacaoTotal: op.total,
                      );
                      Navigator.pop(ctx);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              qtd > 0
                                  ? '${op.titulo} aplicado a $qtd herói(s).'
                                  : 'Nenhum herói no mapa ativo para descansar.',
                            ),
                          ),
                        );
                      }
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _exibirSheetTrocarMapa(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: MestreCores.escuroSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => BlocBuilder<MestreCubit, MestreState>(
        bloc: widget.cubit,
        builder: (ctx, currentState) {
          final aventura = currentState.aventuraAtual;
          final mapaAtivoId = currentState.mapaAtual?.id;
          return AppBottomSheetContainer(
            scrollable: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Trocar Mapa Ativo',
                  style: TextStyle(
                    fontFamily: 'serif',
                    color: MestreCores.escuroOnSurface,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                ...(aventura?.mapas ?? []).map(
                  (m) => ListTile(
                    title: Text(
                      m.nome,
                      style: const TextStyle(
                        color: MestreCores.escuroOnSurface,
                      ),
                    ),
                    subtitle: Text(
                      '${m.largura}×${m.altura} • ${m.tokens.length} combatentes',
                      style: const TextStyle(
                        color: MestreCores.escuroOnSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                    trailing: m.id == mapaAtivoId
                        ? const Icon(Icons.check, color: MestreCores.escuroOuro)
                        : null,
                    onTap: () {
                      widget.cubit.selecionarMapa(m.id);
                      Navigator.pop(ctx);
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildChipEfeitoToken(TokenNoMapa token, EfeitoTokenMapa ef) {
    final cor = ef.ehBuff ? Colors.greenAccent : Colors.orangeAccent;
    final duracaoTxt = ef.rodadasRestantes == null
        ? 'Cena'
        : '⏳ ${ef.rodadasRestantes} rd';
    final prefixo = ef.ehBuff ? '▲' : '▼';

    return Tooltip(
      message: ef.ativo
          ? 'Ativo ($duracaoTxt) • Toque para pausar'
          : 'Inativo/Pausado ($duracaoTxt) • Toque para reativar',
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () =>
            widget.cubit.alternarAtivacaoEfeitoToken(token.id, ef.id),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: ef.ativo
                ? cor.withValues(alpha: 0.16)
                : Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: ef.ativo
                  ? cor.withValues(alpha: 0.7)
                  : MestreCores.escuroOutline,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$prefixo ${ef.nome} • $duracaoTxt',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: ef.ativo ? cor : MestreCores.escuroOnSurfaceVariant,
                  decoration: ef.ativo ? null : TextDecoration.lineThrough,
                ),
              ),
              if (ef.rodadasRestantes != null) ...[
                const SizedBox(width: 4),
                GestureDetector(
                  onTap: () => widget.cubit.ajustarRodadasEfeitoToken(
                    token.id,
                    ef.id,
                    -1,
                  ),
                  child: const Icon(
                    Icons.remove_circle_outline,
                    size: 13,
                    color: MestreCores.escuroOnSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 2),
                GestureDetector(
                  onTap: () => widget.cubit.ajustarRodadasEfeitoToken(
                    token.id,
                    ef.id,
                    1,
                  ),
                  child: const Icon(
                    Icons.add_circle_outline,
                    size: 13,
                    color: MestreCores.escuroOnSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(width: 3),
              GestureDetector(
                onTap: () =>
                    widget.cubit.removerEfeitoToken(token.id, ef.id),
                child: const Icon(
                  Icons.close,
                  size: 13,
                  color: MestreCores.escuroOnSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _exibirSheetAdicionarEfeito(BuildContext context, TokenNoMapa token) {
    final nomeCtrl = TextEditingController();
    final buscaCtrl = TextEditingController();
    bool ehBuff = false;
    int? rodadas = 3;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: MestreCores.escuroSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final filtro = buscaCtrl.text.trim().toLowerCase();
            final condicoesFiltradas = CatalogoCondicoesEscudoT20.todas
                .where(
                  (c) =>
                      filtro.isEmpty ||
                      c.nome.toLowerCase().contains(filtro) ||
                      c.descricao.toLowerCase().contains(filtro),
                )
                .toList();

            void aplicar(String nome) {
              final limpo = nome.trim();
              if (limpo.isEmpty) return;
              widget.cubit.adicionarEfeitoToken(
                token.id,
                EfeitoTokenMapa(
                  id: 'ef_${DateTime.now().microsecondsSinceEpoch}',
                  nome: limpo,
                  ehBuff: ehBuff,
                  ativo: true,
                  rodadasRestantes: rodadas,
                ),
              );
              Navigator.pop(ctx);
            }

            return Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 14,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.78,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Adicionar Buff / Debuff — ${token.nome}',
                      style: const TextStyle(
                        fontFamily: 'serif',
                        color: MestreCores.escuroOnSurface,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        ChoiceChip(
                          label: const Text('▲ Buff'),
                          selected: ehBuff,
                          selectedColor: Colors.green.withValues(alpha: 0.35),
                          onSelected: (_) => setModalState(() => ehBuff = true),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: const Text('▼ Debuff / Condição'),
                          selected: !ehBuff,
                          selectedColor:
                              Colors.deepOrange.withValues(alpha: 0.35),
                          onSelected: (_) =>
                              setModalState(() => ehBuff = false),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          'Duração:',
                          style: TextStyle(
                            color: MestreCores.escuroOnSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                        for (final opcao in <int?>[null, 1, 2, 3, 5, 10])
                          ChoiceChip(
                            label: Text(
                              opcao == null ? 'Cena' : '$opcao rd',
                              style: const TextStyle(fontSize: 11),
                            ),
                            visualDensity: VisualDensity.compact,
                            selected: rodadas == opcao,
                            onSelected: (_) =>
                                setModalState(() => rodadas = opcao),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: nomeCtrl,
                            style: const TextStyle(
                              color: MestreCores.escuroOnSurface,
                              fontSize: 13,
                            ),
                            decoration: const InputDecoration(
                              isDense: true,
                              labelText: 'Nome personalizado (ex: Bênção +2)',
                              border: OutlineInputBorder(),
                            ),
                            onSubmitted: aplicar,
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () => aplicar(nomeCtrl.text),
                          child: const Text('Aplicar'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: buscaCtrl,
                      style: const TextStyle(
                        color: MestreCores.escuroOnSurface,
                        fontSize: 12,
                      ),
                      decoration: const InputDecoration(
                        isDense: true,
                        prefixIcon: Icon(Icons.search, size: 18),
                        hintText: 'Ou escolha uma condição do Escudo T20...',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setModalState(() {}),
                    ),
                    const SizedBox(height: 6),
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: condicoesFiltradas.length,
                        itemBuilder: (_, idx) {
                          final c = condicoesFiltradas[idx];
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              c.nome,
                              style: const TextStyle(
                                color: MestreCores.escuroOnSurface,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              c.descricao,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: MestreCores.escuroOnSurfaceVariant,
                                fontSize: 11,
                              ),
                            ),
                            trailing: const Icon(
                              Icons.add_circle_outline,
                              color: MestreCores.escuroOuro,
                              size: 18,
                            ),
                            onTap: () => aplicar(c.nome),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      nomeCtrl.dispose();
      buscaCtrl.dispose();
    });
  }
}

class _SheetCriarTokenCombatente extends StatefulWidget {
  final MestreCubit cubit;
  final int abaInicial;

  const _SheetCriarTokenCombatente({required this.cubit, this.abaInicial = 0});

  @override
  State<_SheetCriarTokenCombatente> createState() =>
      _SheetCriarTokenCombatenteState();
}

class _SheetCriarTokenCombatenteState
    extends State<_SheetCriarTokenCombatente> {
  late final TextEditingController _nomeController;
  late final TextEditingController _pvController;
  late final TextEditingController _pmController;
  late final TextEditingController _defController;
  late final TextEditingController _iniController;

  TipoCombatenteMapa _tipo = TipoCombatenteMapa.inimigo;
  int _tamanho = 1;
  bool _visivelAosJogadores = false;
  int _duplicarN = 1;

  @override
  void initState() {
    super.initState();
    _nomeController = TextEditingController(text: 'Ameaça de Arton');
    _pvController = TextEditingController(text: '20');
    _pmController = TextEditingController(text: '10');
    _defController = TextEditingController(text: '15');
    _iniController = TextEditingController(text: '10');
  }

  @override
  void dispose() {
    _nomeController.dispose();
    _pvController.dispose();
    _pmController.dispose();
    _defController.dispose();
    _iniController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final alturaModal = MediaQuery.sizeOf(context).height * 0.82;
    return DefaultTabController(
      length: 2,
      initialIndex: widget.abaInicial.clamp(0, 1),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: alturaModal,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Adicionar Combatente ao Mapa',
                      style: TextStyle(
                        fontFamily: 'serif',
                        color: MestreCores.escuroOnSurface,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.close,
                        color: MestreCores.escuroOnSurfaceVariant,
                        size: 20,
                      ),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              const TabBar(
                indicatorColor: MestreCores.escuroOuro,
                labelColor: MestreCores.escuroOuro,
                unselectedLabelColor: MestreCores.escuroOnSurfaceVariant,
                tabs: [
                  Tab(
                    icon: Icon(Icons.edit_outlined, size: 16),
                    text: 'Customizado',
                  ),
                  Tab(
                    icon: Icon(Icons.pets_outlined, size: 16),
                    text: 'Escolher do Bestiário',
                  ),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    SingleChildScrollView(
                      padding: EdgeInsets.only(
                        left: 16,
                        right: 16,
                        top: 12,
                        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Segmented Button: Inimigo / NPC / Aliado
                          SegmentedButton<TipoCombatenteMapa>(
                            segments: const [
                              ButtonSegment(
                                value: TipoCombatenteMapa.inimigo,
                                label: Text('Inimigo'),
                              ),
                              ButtonSegment(
                                value: TipoCombatenteMapa.npc,
                                label: Text('NPC'),
                              ),
                              ButtonSegment(
                                value: TipoCombatenteMapa.aliado,
                                label: Text('Aliado'),
                              ),
                            ],
                            selected: {_tipo},
                            onSelectionChanged: (val) =>
                                setState(() => _tipo = val.first),
                          ),
                          const SizedBox(height: 10),

                          TextField(
                            controller: _nomeController,
                            style: const TextStyle(
                              color: MestreCores.escuroOnSurface,
                              fontSize: 13,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Nome da Criatura/NPC',
                              enabledBorder: OutlineInputBorder(
                                borderSide: BorderSide(
                                  color: MestreCores.escuroOutline,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderSide: BorderSide(
                                  color: MestreCores.escuroOuro,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),

                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _pvController,
                                  keyboardType: TextInputType.number,
                                  style: const TextStyle(
                                    color: MestreCores.escuroOnSurface,
                                    fontSize: 12,
                                  ),
                                  decoration: const InputDecoration(
                                    labelText: 'PV',
                                    enabledBorder: OutlineInputBorder(
                                      borderSide: BorderSide(
                                        color: MestreCores.escuroOutline,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _pmController,
                                  keyboardType: TextInputType.number,
                                  style: const TextStyle(
                                    color: MestreCores.escuroOnSurface,
                                    fontSize: 12,
                                  ),
                                  decoration: const InputDecoration(
                                    labelText: 'PM',
                                    enabledBorder: OutlineInputBorder(
                                      borderSide: BorderSide(
                                        color: MestreCores.escuroOutline,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _defController,
                                  keyboardType: TextInputType.number,
                                  style: const TextStyle(
                                    color: MestreCores.escuroOnSurface,
                                    fontSize: 12,
                                  ),
                                  decoration: const InputDecoration(
                                    labelText: 'Defesa',
                                    enabledBorder: OutlineInputBorder(
                                      borderSide: BorderSide(
                                        color: MestreCores.escuroOutline,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _iniController,
                                  keyboardType: TextInputType.number,
                                  style: const TextStyle(
                                    color: MestreCores.escuroOnSurface,
                                    fontSize: 12,
                                  ),
                                  decoration: const InputDecoration(
                                    labelText: 'Iniciativa',
                                    enabledBorder: OutlineInputBorder(
                                      borderSide: BorderSide(
                                        color: MestreCores.escuroOutline,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),

                          // Tamanho em Quadrados
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Tamanho do Token:',
                                style: TextStyle(
                                  color: MestreCores.escuroOnSurface,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  ChoiceChip(
                                    label: const Text('1×1 Médio'),
                                    selected: _tamanho == 1,
                                    onSelected: (_) =>
                                        setState(() => _tamanho = 1),
                                  ),
                                  ChoiceChip(
                                    label: const Text('2×2 Grande'),
                                    selected: _tamanho == 2,
                                    onSelected: (_) =>
                                        setState(() => _tamanho = 2),
                                  ),
                                  ChoiceChip(
                                    label: const Text('3×3 Enorme'),
                                    selected: _tamanho == 3,
                                    onSelected: (_) =>
                                        setState(() => _tamanho = 3),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),

                          SwitchListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'Visível aos Jogadores',
                              style: TextStyle(
                                color: MestreCores.escuroOnSurface,
                                fontSize: 12,
                              ),
                            ),
                            value: _visivelAosJogadores,
                            activeThumbColor: MestreCores.escuroOuro,
                            onChanged: (val) =>
                                setState(() => _visivelAosJogadores = val),
                          ),

                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Duplicar × N para grupos:',
                                style: TextStyle(
                                  color: MestreCores.escuroOnSurface,
                                  fontSize: 12,
                                ),
                              ),
                              Row(
                                children: [
                                  IconButton(
                                    icon: const Icon(
                                      Icons.remove,
                                      size: 16,
                                      color: MestreCores.escuroOuro,
                                    ),
                                    onPressed: _duplicarN > 1
                                        ? () => setState(() => _duplicarN--)
                                        : null,
                                  ),
                                  Text(
                                    '$_duplicarN',
                                    style: const TextStyle(
                                      color: MestreCores.escuroOnSurface,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.add,
                                      size: 16,
                                      color: MestreCores.escuroOuro,
                                    ),
                                    onPressed: _duplicarN < 8
                                        ? () => setState(() => _duplicarN++)
                                        : null,
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),

                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: MestreCores.escuroOuro,
                              foregroundColor: MestreCores.escuroOuroTexto,
                              minimumSize: const Size.fromHeight(48),
                            ),
                            onPressed: () {
                              final pv = int.tryParse(_pvController.text) ?? 20;
                              final pm = int.tryParse(_pmController.text) ?? 10;
                              final def =
                                  int.tryParse(_defController.text) ?? 15;
                              final ini = int.tryParse(_iniController.text);
                              final nomeBase =
                                  _nomeController.text.trim().isEmpty
                                  ? 'Ameaça'
                                  : _nomeController.text.trim();

                              final mapa = widget.cubit.state.mapaAtual;
                              final posInicial = mapa != null
                                  ? Posicao2D(
                                      (_tipo == TipoCombatenteMapa.aliado
                                              ? 2
                                              : mapa.largura - 2)
                                          .clamp(0, mapa.largura - 1),
                                      1.clamp(0, mapa.altura - 1),
                                    )
                                  : null;

                              widget.cubit.adicionarTokenCustomizadoNoMapa(
                                nome: nomeBase,
                                ehHeroi:
                                    _tipo == TipoCombatenteMapa.heroi ||
                                    _tipo == TipoCombatenteMapa.aliado,
                                tipo: _tipo,
                                pvMax: pv,
                                pmMax: pm,
                                defesa: def,
                                iniciativa: ini,
                                tamanhoQuadrados: _tamanho,
                                ocultoParaJogadores: !_visivelAosJogadores,
                                posicao: posInicial,
                                quantidade: _duplicarN,
                              );
                              Navigator.pop(context);
                            },
                            child: Text(
                              'Adicionar ($_duplicarN)',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Theme(
                      data: MestreCores.homeStyleTheme,
                      child: TelaBestiarioMestre(
                        cubit: widget.cubit,
                        onAmeacaAdicionada: (_) => Navigator.pop(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DialogEditarIniciativa extends StatefulWidget {
  final TokenNoMapa token;

  const _DialogEditarIniciativa({required this.token});

  @override
  State<_DialogEditarIniciativa> createState() =>
      _DialogEditarIniciativaState();
}

class _DialogEditarIniciativaState extends State<_DialogEditarIniciativa> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(
      text: widget.token.iniciativa?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: MestreCores.escuroSurface,
      title: Text(
        'Iniciativa de ${widget.token.nome}',
        style: const TextStyle(
          color: MestreCores.escuroOnSurface,
          fontSize: 15,
        ),
      ),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(signed: true),
        style: const TextStyle(color: MestreCores.escuroOnSurface),
        decoration: const InputDecoration(
          labelText: 'Valor da iniciativa',
          enabledBorder: OutlineInputBorder(
            borderSide: BorderSide(color: MestreCores.escuroOutline),
          ),
          focusedBorder: OutlineInputBorder(
            borderSide: BorderSide(color: MestreCores.escuroOuro),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: MestreCores.escuroOuro,
            foregroundColor: MestreCores.escuroOuroTexto,
          ),
          onPressed: () {
            final parsed = int.tryParse(_ctrl.text.trim());
            if (parsed != null) Navigator.pop(context, parsed);
          },
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}

class _SheetAjustePontosEmLote extends StatefulWidget {
  final String tokenNome;
  final String rotulo;
  final int atual;
  final int maxValor;
  final Color cor;
  final Map<String, int> rd;
  final ValueChanged<int> onDelta;

  const _SheetAjustePontosEmLote({
    required this.tokenNome,
    required this.rotulo,
    required this.atual,
    required this.maxValor,
    required this.cor,
    required this.rd,
    required this.onDelta,
  });

  @override
  State<_SheetAjustePontosEmLote> createState() =>
      _SheetAjustePontosEmLoteState();
}

class _SheetAjustePontosEmLoteState extends State<_SheetAjustePontosEmLote> {
  late final TextEditingController _valorCtrl;
  String? _rdSelecionadaKey;

  @override
  void initState() {
    super.initState();
    _valorCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _valorCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rdValor = _rdSelecionadaKey != null
        ? (widget.rd[_rdSelecionadaKey] ?? 0)
        : 0;
    final valorDigitado = int.tryParse(_valorCtrl.text.trim()) ?? 0;
    final danoLiquido = max(0, valorDigitado - rdValor);

    return Theme(
      data: ThemeData.dark(useMaterial3: true),
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${widget.rotulo} em lote • ${widget.tokenNome} (${widget.atual}/${widget.maxValor})',
              style: TextStyle(
                fontFamily: 'serif',
                color: widget.cor,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [-10, -5, 5, 10].map((atalho) {
                return OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: atalho < 0
                        ? Colors.redAccent
                        : Colors.greenAccent,
                    side: BorderSide(
                      color: atalho < 0
                          ? Colors.redAccent.withValues(alpha: 0.6)
                          : Colors.greenAccent.withValues(alpha: 0.6),
                    ),
                  ),
                  onPressed: () {
                    widget.onDelta(atalho);
                    Navigator.pop(context);
                  },
                  child: Text(atalho > 0 ? '+$atalho' : '$atalho'),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _valorCtrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: MestreCores.escuroOnSurface),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: widget.rotulo == 'PV'
                    ? 'Valor de dano ou cura'
                    : 'Valor de gasto ou recuperação',
                enabledBorder: const OutlineInputBorder(
                  borderSide: BorderSide(color: MestreCores.escuroOutline),
                ),
                focusedBorder: const OutlineInputBorder(
                  borderSide: BorderSide(color: MestreCores.escuroOuro),
                ),
              ),
            ),
            if (widget.rotulo == 'PV' && widget.rd.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Text(
                'Aplicar RD ao dano:',
                style: TextStyle(
                  color: MestreCores.escuroOnSurfaceVariant,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('Sem RD'),
                    selected: _rdSelecionadaKey == null,
                    onSelected: (_) => setState(() => _rdSelecionadaKey = null),
                  ),
                  ...widget.rd.entries.map(
                    (e) => ChoiceChip(
                      label: Text('${e.key} ${e.value}'),
                      selected: _rdSelecionadaKey == e.key,
                      onSelected: (_) => setState(
                        () => _rdSelecionadaKey = _rdSelecionadaKey == e.key
                            ? null
                            : e.key,
                      ),
                    ),
                  ),
                ],
              ),
              if (valorDigitado > 0 && rdValor > 0) ...[
                const SizedBox(height: 6),
                Text(
                  'Dano final com RD ($_rdSelecionadaKey $rdValor): $danoLiquido',
                  style: const TextStyle(
                    color: MestreCores.escuroOuro,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.redAccent,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: valorDigitado <= 0
                        ? null
                        : () {
                            final perda = widget.rotulo == 'PV'
                                ? danoLiquido
                                : valorDigitado;
                            widget.onDelta(-perda);
                            Navigator.pop(context);
                          },
                    child: Text(
                      widget.rotulo == 'PV' ? 'Aplicar Dano' : 'Gastar PM',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: MestreCores.escuroOuro,
                      foregroundColor: MestreCores.escuroOuroTexto,
                    ),
                    onPressed: valorDigitado <= 0
                        ? null
                        : () {
                            widget.onDelta(valorDigitado);
                            Navigator.pop(context);
                          },
                    child: Text(widget.rotulo == 'PV' ? 'Curar' : 'Recuperar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
