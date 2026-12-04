import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../domain/entities/combate/grid_tatico.dart';
import '../../../../domain/entities/mestre/catalogo_condicoes_escudo_t20.dart';
import '../../../../domain/entities/mestre/modelos_mestre.dart';
import '../../../../domain/services/mestre_services/historico_editor_mapa.dart';
import '../../../controllers/mestre_controller/mestre_cubit.dart';
import '../../../widgets/app_safe_scaffold.dart';
import '../theme/mestre_theme.dart';

/// PARTE 3 — Tela "Criar/Editar mapa" (Tormenta 20 - Android/Flutter)
/// Tela cheia com canvas de pré-visualização no topo com pinch-zoom e pan.
/// Controles: celular em painel inferior/abas; tablet em painel lateral direito de 320 dp.
class TelaEditorMapa extends StatefulWidget {
  final MapaBatalhaMestre? mapaOriginal;
  final MestreCubit cubit;
  final VoidCallback onSalvo;

  const TelaEditorMapa({
    super.key,
    this.mapaOriginal,
    required this.cubit,
    required this.onSalvo,
  });

  @override
  State<TelaEditorMapa> createState() => _TelaEditorMapaState();
}

class _TelaEditorMapaState extends State<TelaEditorMapa> with SingleTickerProviderStateMixin {
  static const List<({String nome, int argb})> _paletaCoresBloco = [
    (nome: 'Pedra', argb: 0xFF64748B),
    (nome: 'Grama', argb: 0xFF22C55E),
    (nome: 'Água', argb: 0xFF0EA5E9),
    (nome: 'Terra', argb: 0xFF92400E),
    (nome: 'Areia', argb: 0xFFD97706),
    (nome: 'Lava', argb: 0xFFEF4444),
    (nome: 'Arcano', argb: 0xFF9333EA),
    (nome: 'Gelo', argb: 0xFF22D3EE),
    (nome: 'Escuro', argb: 0xFF111827),
    (nome: 'Claro', argb: 0xFFE2E8F0),
  ];

  late TabController _tabController;
  late TextEditingController _nomeController;
  late TextEditingController _notasController;
  final HistoricoEditorMapa _historico = HistoricoEditorMapa(limiteMaximo: 50);

  late int _largura;
  late int _altura;
  late double _opacidadeGrid;
  late PresetFundoMapa _presetFundo;
  String? _imagemCaminhoLocal;
  late double _ajusteOffsetX;
  late double _ajusteOffsetY;
  late double _ajusteEscala;
  late double _ajusteRotacaoGraus;
  late String _corFundoHex;
  late bool _comecarComTudoOculto;
  late Map<Posicao2D, TipoTerreno> _terrenos;
  late Map<Posicao2D, String> _perigosCelulas;
  late Map<Posicao2D, int> _coresCelulas;
  bool _modoGrupo = false;
  bool _modoNavegar = false;
  Posicao2D? _inicioGrupo;
  Posicao2D? _ultimaCelulaArrastada;
  SnapshotEditorMapa? _snapshotAntesDoGesto;
  bool _gestoAlterouEstado = false;
  bool _pintandoCor = false;
  TipoTerreno _terrenoPincel = TipoTerreno.obstaculo;
  String _condicaoPerigoPincel = 'Enredado';
  int? _corPincel = 0xFF0EA5E9;
  bool _houveAlteracoes = false;
  bool _imagemGrandeAlerta = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    final m = widget.mapaOriginal;

    _largura = m?.largura ?? 16;
    _altura = m?.altura ?? 12;
    _opacidadeGrid = m?.opacidadeGrid ?? 0.4;
    _presetFundo = m?.presetFundo ?? PresetFundoMapa.masmorraPedra;
    _imagemCaminhoLocal = m?.imagemCaminhoLocal;
    _ajusteOffsetX = m?.ajusteOffsetX ?? 0.0;
    _ajusteOffsetY = m?.ajusteOffsetY ?? 0.0;
    _ajusteEscala = m?.ajusteEscala ?? 1.0;
    _ajusteRotacaoGraus = m?.ajusteRotacaoGraus ?? 0.0;
    _corFundoHex = m?.corFundoHex ?? '#1E1E24';
    _comecarComTudoOculto = m != null ? m.celulasReveladas.isEmpty : false;
    _terrenos = Map<Posicao2D, TipoTerreno>.from(m?.terrenos ?? const {});
    _perigosCelulas = Map<Posicao2D, String>.from(m?.perigosCelulas ?? const {});
    _coresCelulas = Map<Posicao2D, int>.from(m?.coresCelulas ?? const {});

    _nomeController = TextEditingController(text: m?.nome ?? 'Novo Mapa Tático');
    _notasController = TextEditingController(text: m?.notas ?? '');
  }

  @override
  void dispose() {
    _tabController.dispose();
    _nomeController.dispose();
    _notasController.dispose();
    super.dispose();
  }

  SnapshotEditorMapa _criarSnapshot() {
    return SnapshotEditorMapa(
      largura: _largura,
      altura: _altura,
      opacidadeGrid: _opacidadeGrid,
      presetFundo: _presetFundo,
      imagemCaminhoLocal: _imagemCaminhoLocal,
      ajusteOffsetX: _ajusteOffsetX,
      ajusteOffsetY: _ajusteOffsetY,
      ajusteEscala: _ajusteEscala,
      ajusteRotacaoGraus: _ajusteRotacaoGraus,
      corFundoHex: _corFundoHex,
      comecarComTudoOculto: _comecarComTudoOculto,
      terrenos: Map<Posicao2D, TipoTerreno>.from(_terrenos),
      perigosCelulas: Map<Posicao2D, String>.from(_perigosCelulas),
      coresCelulas: Map<Posicao2D, int>.from(_coresCelulas),
    );
  }

  void _restaurarSnapshot(SnapshotEditorMapa snap) {
    setState(() {
      _largura = snap.largura;
      _altura = snap.altura;
      _opacidadeGrid = snap.opacidadeGrid;
      _presetFundo = snap.presetFundo;
      _imagemCaminhoLocal = snap.imagemCaminhoLocal;
      _ajusteOffsetX = snap.ajusteOffsetX;
      _ajusteOffsetY = snap.ajusteOffsetY;
      _ajusteEscala = snap.ajusteEscala;
      _ajusteRotacaoGraus = snap.ajusteRotacaoGraus;
      _corFundoHex = snap.corFundoHex;
      _comecarComTudoOculto = snap.comecarComTudoOculto;
      _terrenos = Map<Posicao2D, TipoTerreno>.from(snap.terrenos);
      _perigosCelulas = Map<Posicao2D, String>.from(snap.perigosCelulas);
      _coresCelulas = Map<Posicao2D, int>.from(snap.coresCelulas);
      _inicioGrupo = null;
      _houveAlteracoes = true;
    });
  }

  /// Executa uma mutação pontual registrando o snapshot anterior no histórico de undo.
  void _executarAcaoEditavel(VoidCallback mutacao) {
    final anterior = _criarSnapshot();
    _historico.registrar(anterior);
    setState(() {
      mutacao();
      _houveAlteracoes = true;
    });
  }

  /// Agrupa gestos contínuos (pintura por arrasto ou sliders) em uma única entrada de undo.
  void _iniciarGestoEditavel() {
    _snapshotAntesDoGesto = _criarSnapshot();
    _gestoAlterouEstado = false;
  }

  void _finalizarGestoEditavel() {
    final snap = _snapshotAntesDoGesto;
    if (snap != null && _gestoAlterouEstado) {
      setState(() => _historico.registrar(snap));
    }
    _snapshotAntesDoGesto = null;
    _gestoAlterouEstado = false;
  }

  void _desfazer() {
    final anterior = _historico.desfazer(_criarSnapshot());
    if (anterior != null) {
      _restaurarSnapshot(anterior);
    }
  }

  void _refazer() {
    final proximo = _historico.refazer(_criarSnapshot());
    if (proximo != null) {
      _restaurarSnapshot(proximo);
    }
  }

  void _marcarAlteracao() {
    if (!_houveAlteracoes) {
      setState(() => _houveAlteracoes = true);
    }
  }

  void _aplicarPincelNaCelula(Posicao2D pos) {
    if (_pintandoCor) {
      if (_corPincel == null) {
        _coresCelulas.remove(pos);
      } else {
        _coresCelulas[pos] = _corPincel!;
      }
    } else {
      if (_terrenoPincel == TipoTerreno.normal) {
        _terrenos.remove(pos);
        _perigosCelulas.remove(pos);
      } else {
        _terrenos[pos] = _terrenoPincel;
        if (_terrenoPincel == TipoTerreno.perigo) {
          _perigosCelulas[pos] = _condicaoPerigoPincel;
        } else {
          _perigosCelulas.remove(pos);
        }
      }
    }
  }

  void _aoArrastarCelulaCanvas(Posicao2D pos) {
    if (_ultimaCelulaArrastada == pos) return;
    _ultimaCelulaArrastada = pos;
    _gestoAlterouEstado = true;
    setState(() {
      _terrenos = Map<Posicao2D, TipoTerreno>.from(_terrenos);
      _perigosCelulas = Map<Posicao2D, String>.from(_perigosCelulas);
      _coresCelulas = Map<Posicao2D, int>.from(_coresCelulas);
      _aplicarPincelNaCelula(pos);
      _houveAlteracoes = true;
    });
  }

  void _aoTocarCelulaCanvas(Posicao2D pos) {
    if (!_modoGrupo) {
      _executarAcaoEditavel(() {
        _terrenos = Map<Posicao2D, TipoTerreno>.from(_terrenos);
        _perigosCelulas = Map<Posicao2D, String>.from(_perigosCelulas);
        _coresCelulas = Map<Posicao2D, int>.from(_coresCelulas);
        _aplicarPincelNaCelula(pos);
      });
      return;
    }

    final inicio = _inicioGrupo;
    if (inicio == null) {
      setState(() => _inicioGrupo = pos);
      return;
    }

    final minX = inicio.x < pos.x ? inicio.x : pos.x;
    final maxX = inicio.x > pos.x ? inicio.x : pos.x;
    final minY = inicio.y < pos.y ? inicio.y : pos.y;
    final maxY = inicio.y > pos.y ? inicio.y : pos.y;

    _executarAcaoEditavel(() {
      _terrenos = Map<Posicao2D, TipoTerreno>.from(_terrenos);
      _perigosCelulas = Map<Posicao2D, String>.from(_perigosCelulas);
      _coresCelulas = Map<Posicao2D, int>.from(_coresCelulas);
      for (int y = minY; y <= maxY; y++) {
        for (int x = minX; x <= maxX; x++) {
          _aplicarPincelNaCelula(Posicao2D(x, y));
        }
      }
      _inicioGrupo = null;
    });
  }

  void _salvar() {
    final nome = _nomeController.text.trim().isEmpty
        ? 'Mapa Sem Nome'
        : _nomeController.text.trim();

    final terrenosAjustados = Map<Posicao2D, TipoTerreno>.fromEntries(
      _terrenos.entries.where(
        (e) =>
            e.value != TipoTerreno.normal &&
            e.key.x >= 0 &&
            e.key.x < _largura &&
            e.key.y >= 0 &&
            e.key.y < _altura,
      ),
    );
    final perigosAjustados = Map<Posicao2D, String>.fromEntries(
      _perigosCelulas.entries.where(
        (e) => terrenosAjustados[e.key] == TipoTerreno.perigo,
      ),
    );
    final coresAjustadas = Map<Posicao2D, int>.fromEntries(
      _coresCelulas.entries.where(
        (e) =>
            e.key.x >= 0 &&
            e.key.x < _largura &&
            e.key.y >= 0 &&
            e.key.y < _altura,
      ),
    );

    if (widget.mapaOriginal != null) {
      final original = widget.mapaOriginal!;
      final Set<Posicao2D> celulasReveladas;
      if (_comecarComTudoOculto) {
        celulasReveladas = <Posicao2D>{};
      } else if (original.celulasReveladas.isEmpty) {
        celulasReveladas = {
          for (int y = 0; y < _altura; y++)
            for (int x = 0; x < _largura; x++) Posicao2D(x, y),
        };
      } else {
        celulasReveladas = original.celulasReveladas
            .where((p) =>
                p.x >= 0 && p.x < _largura && p.y >= 0 && p.y < _altura)
            .toSet();
      }

      final tokensAjustados = original.tokens
          .map(
            (t) => t.copyWith(
              posicao: Posicao2D(
                t.posicao.x.clamp(0, _largura - 1),
                t.posicao.y.clamp(0, _altura - 1),
              ),
            ),
          )
          .toList();

      final mapaEditado = original.copyWith(
        nome: nome,
        largura: _largura,
        altura: _altura,
        presetFundo: _presetFundo,
        imagemCaminhoLocal: _imagemCaminhoLocal,
        limparImagemCustomizada: _imagemCaminhoLocal == null,
        opacidadeGrid: _opacidadeGrid,
        gridVisivel: true,
        ajusteOffsetX: _ajusteOffsetX,
        ajusteOffsetY: _ajusteOffsetY,
        ajusteEscala: _ajusteEscala,
        ajusteRotacaoGraus: _ajusteRotacaoGraus,
        corFundoHex: _corFundoHex,
        notas: _notasController.text.trim(),
        celulasReveladas: celulasReveladas,
        tokens: tokensAjustados,
        terrenos: terrenosAjustados,
        perigosCelulas: perigosAjustados,
        coresCelulas: coresAjustadas,
      );
      widget.cubit.salvarConfiguracoesMapaCompleto(mapaEditado);
    } else {
      widget.cubit.criarMapa(
        nome: nome,
        largura: _largura,
        altura: _altura,
        preset: _presetFundo,
        imagemCaminhoLocal: _imagemCaminhoLocal,
        opacidadeGrid: _opacidadeGrid,
        gridVisivel: true,
        ajusteOffsetX: _ajusteOffsetX,
        ajusteOffsetY: _ajusteOffsetY,
        ajusteEscala: _ajusteEscala,
        ajusteRotacaoGraus: _ajusteRotacaoGraus,
        corFundoHex: _corFundoHex,
        notas: _notasController.text.trim(),
        comecarComTudoOculto: _comecarComTudoOculto,
        terrenos: terrenosAjustados,
        perigosCelulas: perigosAjustados,
        coresCelulas: coresAjustadas,
      );
    }
    widget.onSalvo();
  }

  Future<bool> _aoTentarVoltar() async {
    if (!_houveAlteracoes) return true;
    final sair = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: MestreCores.escuroSurface,
        title: const Text('Alterações não salvas', style: TextStyle(color: MestreCores.escuroOnSurface)),
        content: const Text(
          'Você tem alterações não salvas no mapa. Tem certeza de que deseja sair?',
          style: TextStyle(color: MestreCores.escuroOnSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Continuar editando', style: TextStyle(color: MestreCores.escuroOuro)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: MestreCores.statusAlertaEscuro),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sair sem salvar'),
          ),
        ],
      ),
    );
    return sair ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_houveAlteracoes,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final ok = await _aoTentarVoltar();
        if (ok && context.mounted) {
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        backgroundColor: MestreCores.escuroBackground,
        appBar: AppBar(
          systemOverlayStyle: T20SystemUi.estiloEscuro,
          backgroundColor: MestreCores.escuroSurface,
          foregroundColor: MestreCores.escuroOnSurface,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () async {
              final ok = await _aoTentarVoltar();
              if (ok && context.mounted) Navigator.pop(context);
            },
          ),
          title: Text(
            widget.mapaOriginal != null ? 'Editar Mapa: ${_nomeController.text}' : 'Criar Novo Mapa',
            style: const TextStyle(fontFamily: 'serif', fontSize: 16, fontWeight: FontWeight.bold),
          ),
          actions: [
            IconButton(
              key: const Key('btn_editor_undo'),
              tooltip: 'Desfazer',
              icon: const Icon(Icons.undo),
              onPressed: _historico.podeDesfazer ? _desfazer : null,
            ),
            IconButton(
              key: const Key('btn_editor_redo'),
              tooltip: 'Refazer',
              icon: const Icon(Icons.redo),
              onPressed: _historico.podeRefazer ? _refazer : null,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: MestreCores.escuroOuro,
                  foregroundColor: MestreCores.escuroOuroTexto,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                icon: const Icon(Icons.save, size: 16),
                label: const Text('Salvar', style: TextStyle(fontWeight: FontWeight.bold)),
                onPressed: _salvar,
              ),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isTablet = constraints.maxWidth >= 840;
              if (isTablet) {
                return Row(
                  children: [
                    Expanded(child: _buildCanvasPreview()),
                    const VerticalDivider(color: MestreCores.escuroOutline, width: 1),
                    SizedBox(width: 340, child: _buildPainelControles()),
                  ],
                );
              } else {
                return Column(
                  children: [
                    Expanded(flex: 3, child: _buildCanvasPreview()),
                    const Divider(color: MestreCores.escuroOutline, height: 1),
                    Expanded(flex: 4, child: _buildPainelControles()),
                  ],
                );
              }
            },
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // CANVAS DE PRÉ-VISUALIZAÇÃO (PINCH-ZOOM, PAN E PINTURA DE BLOCOS)
  // ---------------------------------------------------------------------------

  Widget _buildCanvasPreview() {
    final statusTexto = _modoNavegar
        ? 'Modo Mover/Zoom • Arraste ou faça pinça para aproximar'
        : (_inicioGrupo != null
              ? '1º canto (${_inicioGrupo!.x}, ${_inicioGrupo!.y}) — toque no canto oposto'
              : '$_largura×$_altura (${(_largura * 1.5).toStringAsFixed(1)}m × ${(_altura * 1.5).toStringAsFixed(1)}m) • ${_modoGrupo ? "Toque 2 cantos" : "Toque ou arraste para pintar"}');

    return Container(
      color: Colors.black,
      child: Column(
        children: [
          Expanded(
            child: InteractiveViewer(
              panEnabled: _modoNavegar,
              scaleEnabled: _modoNavegar,
              minScale: 0.5,
              maxScale: 4.0,
              boundaryMargin: const EdgeInsets.all(80),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: AspectRatio(
                    aspectRatio: _largura / _altura,
                    child: Container(
                      decoration: BoxDecoration(
                        color: MestreCores.corFundoPreset(_presetFundo),
                        border: Border.all(
                          color: MestreCores.escuroOuro.withValues(alpha: 0.6),
                          width: 1.5,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black87,
                            blurRadius: 10,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final cellW = constraints.maxWidth / _largura;
                          final cellH = constraints.maxHeight / _altura;

                          Posicao2D posFromLocal(Offset p) => Posicao2D(
                            (p.dx / cellW).floor().clamp(0, _largura - 1),
                            (p.dy / cellH).floor().clamp(0, _altura - 1),
                          );

                          return Listener(
                            behavior: HitTestBehavior.opaque,
                            onPointerDown: (!_modoNavegar && !_modoGrupo)
                                ? (e) {
                                    _ultimaCelulaArrastada = null;
                                    _iniciarGestoEditavel();
                                    _aoArrastarCelulaCanvas(
                                      posFromLocal(e.localPosition),
                                    );
                                  }
                                : null,
                            onPointerMove: (!_modoNavegar && !_modoGrupo)
                                ? (e) => _aoArrastarCelulaCanvas(
                                    posFromLocal(e.localPosition),
                                  )
                                : null,
                            onPointerUp: (!_modoNavegar && !_modoGrupo)
                                ? (_) {
                                    _ultimaCelulaArrastada = null;
                                    _finalizarGestoEditavel();
                                  }
                                : null,
                            onPointerCancel: (!_modoNavegar && !_modoGrupo)
                                ? (_) {
                                    _ultimaCelulaArrastada = null;
                                    _finalizarGestoEditavel();
                                  }
                                : null,
                            child: GestureDetector(
                              key: const Key('canvas_editor_mapa'),
                              behavior: HitTestBehavior.opaque,
                              onTapUp: (!_modoNavegar && _modoGrupo)
                                  ? (d) => _aoTocarCelulaCanvas(
                                      posFromLocal(d.localPosition),
                                    )
                                  : null,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  if (_imagemCaminhoLocal != null)
                                    Positioned.fill(
                                      child: ClipRect(
                                        child: RepaintBoundary(
                                          child: Transform.translate(
                                            offset: Offset(
                                              _ajusteOffsetX,
                                              _ajusteOffsetY,
                                            ),
                                            child: Transform.rotate(
                                              angle:
                                                  _ajusteRotacaoGraus *
                                                  (3.1415926535 / 180),
                                              child: Transform.scale(
                                                scale: _ajusteEscala,
                                                child: _construirImagemFundo(),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  Positioned.fill(
                                    child: RepaintBoundary(
                                      child: CustomPaint(
                                        painter: _GridEditorPainter(
                                          largura: _largura,
                                          altura: _altura,
                                          opacidade: _opacidadeGrid,
                                          terrenos: _terrenos,
                                          coresCelulas: _coresCelulas,
                                          inicioGrupo: _inicioGrupo,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Barra inferior do canvas: status + alternador Pintar / Mover-Zoom (nunca cobre o grid)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            color: const Color(0xFF110C0E),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    statusTexto,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _inicioGrupo != null
                          ? MestreCores.escuroOuro
                          : Colors.white70,
                      fontSize: 11,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: const Key('btn_editor_alternar_navegar'),
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => setState(() {
                      _modoNavegar = !_modoNavegar;
                      _ultimaCelulaArrastada = null;
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: _modoNavegar
                            ? MestreCores.escuroSurface
                            : MestreCores.escuroVinho,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: _modoNavegar
                              ? Colors.cyanAccent
                              : MestreCores.escuroOuro,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _modoNavegar
                                ? Icons.pan_tool_outlined
                                : Icons.brush_outlined,
                            size: 14,
                            color: _modoNavegar
                                ? Colors.cyanAccent
                                : MestreCores.escuroOuro,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            _modoNavegar ? 'Mover/Zoom' : 'Pintar',
                            style: TextStyle(
                              color: _modoNavegar
                                  ? Colors.cyanAccent
                                  : MestreCores.escuroOuro,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirImagemFundo() {
    final caminho = _imagemCaminhoLocal;
    if (caminho == null || caminho.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    return Image.file(
      File(caminho),
      fit: BoxFit.cover,
      cacheWidth: 1600,
      errorBuilder: (_, _, _) => Container(
        color: Colors.black45,
        child: const Center(
          child: Icon(Icons.broken_image, color: Colors.white54, size: 36),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // PAINEL DE CONTROLES COM ABAS (BLOCOS, GRID, IMAGEM, OPÇÕES)
  // ---------------------------------------------------------------------------

  Widget _buildPainelControles() {
    return Container(
      color: MestreCores.escuroSurface,
      child: Column(
        children: [
          TabBar(
            controller: _tabController,
            labelColor: MestreCores.escuroOuro,
            unselectedLabelColor: MestreCores.escuroOnSurfaceVariant,
            indicatorColor: MestreCores.escuroOuro,
            labelPadding: const EdgeInsets.symmetric(horizontal: 6),
            tabs: const [
              Tab(icon: Icon(Icons.brush_outlined, size: 18), text: 'Blocos'),
              Tab(icon: Icon(Icons.grid_on, size: 18), text: 'Grid'),
              Tab(icon: Icon(Icons.image_outlined, size: 18), text: 'Imagem'),
              Tab(icon: Icon(Icons.settings_outlined, size: 18), text: 'Opções'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildAbaBlocos(),
                _buildAbaGrid(),
                _buildAbaImagem(),
                _buildAbaOpcoes(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ABA 1: BLOCOS (TERRENOS T20 + COR INDIVIDUAL OU EM GRUPO)
  Widget _buildAbaBlocos() {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        const Text(
          'Modo de pintura',
          style: TextStyle(
            color: MestreCores.escuroOnSurface,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            ChoiceChip(
              key: const Key('chip_editor_modo_individual'),
              label: const Text('Individual (1 bloco)', style: TextStyle(fontSize: 11)),
              selected: !_modoGrupo,
              selectedColor: MestreCores.escuroOuro,
              visualDensity: VisualDensity.compact,
              onSelected: (_) => setState(() {
                _modoGrupo = false;
                _inicioGrupo = null;
              }),
            ),
            ChoiceChip(
              key: const Key('chip_editor_modo_grupo'),
              label: const Text('Grupo (área)', style: TextStyle(fontSize: 11)),
              selected: _modoGrupo,
              selectedColor: MestreCores.escuroOuro,
              visualDensity: VisualDensity.compact,
              onSelected: (_) => setState(() {
                _modoGrupo = true;
                _inicioGrupo = null;
              }),
            ),
          ],
        ),
        const SizedBox(height: 12),

        const Text(
          'Tipo de bloco (Terreno T20)',
          style: TextStyle(
            color: MestreCores.escuroOnSurface,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ChoiceChip(
              key: const Key('chip_editor_terreno_obstaculo'),
              label: const Text('Obstáculo (×)', style: TextStyle(fontSize: 11)),
              selected: !_pintandoCor && _terrenoPincel == TipoTerreno.obstaculo,
              selectedColor: MestreCores.escuroOuro,
              visualDensity: VisualDensity.compact,
              onSelected: (_) => setState(() {
                _pintandoCor = false;
                _terrenoPincel = TipoTerreno.obstaculo;
              }),
            ),
            ChoiceChip(
              key: const Key('chip_editor_terreno_dificil'),
              label: const Text('Terreno Difícil (△)', style: TextStyle(fontSize: 11)),
              selected: !_pintandoCor && _terrenoPincel == TipoTerreno.dificil,
              selectedColor: MestreCores.escuroOuro,
              visualDensity: VisualDensity.compact,
              onSelected: (_) => setState(() {
                _pintandoCor = false;
                _terrenoPincel = TipoTerreno.dificil;
              }),
            ),
            ChoiceChip(
              key: const Key('chip_editor_terreno_perigo'),
              label: const Text('Perigo (⚠)', style: TextStyle(fontSize: 11)),
              selected: !_pintandoCor && _terrenoPincel == TipoTerreno.perigo,
              selectedColor: Colors.redAccent,
              visualDensity: VisualDensity.compact,
              onSelected: (_) => setState(() {
                _pintandoCor = false;
                _terrenoPincel = TipoTerreno.perigo;
              }),
            ),
            ChoiceChip(
              key: const Key('chip_editor_terreno_normal'),
              label: const Text('Normal (limpar)', style: TextStyle(fontSize: 11)),
              selected: !_pintandoCor && _terrenoPincel == TipoTerreno.normal,
              selectedColor: MestreCores.escuroOuro,
              visualDensity: VisualDensity.compact,
              onSelected: (_) => setState(() {
                _pintandoCor = false;
                _terrenoPincel = TipoTerreno.normal;
              }),
            ),
          ],
        ),
        if (!_pintandoCor && _terrenoPincel == TipoTerreno.perigo) ...[
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            key: const Key('dropdown_editor_condicao_perigo'),
            initialValue: CatalogoCondicoesEscudoT20.todas
                    .any((c) => c.nome == _condicaoPerigoPincel)
                ? _condicaoPerigoPincel
                : CatalogoCondicoesEscudoT20.todas.first.nome,
            isExpanded: true,
            dropdownColor: MestreCores.escuroSurface,
            style: const TextStyle(
              color: MestreCores.escuroOnSurface,
              fontSize: 12,
            ),
            decoration: const InputDecoration(
              isDense: true,
              labelText: 'Condição do Perigo (Escudo T20)',
              border: OutlineInputBorder(),
            ),
            items: CatalogoCondicoesEscudoT20.todas
                .map(
                  (c) => DropdownMenuItem<String>(
                    value: c.nome,
                    child: Text(c.nome, overflow: TextOverflow.ellipsis),
                  ),
                )
                .toList(),
            onChanged: (val) {
              if (val == null) return;
              setState(() => _condicaoPerigoPincel = val);
            },
          ),
          if (CatalogoCondicoesEscudoT20.porNome(_condicaoPerigoPincel) !=
              null) ...[
            const SizedBox(height: 4),
            Text(
              CatalogoCondicoesEscudoT20.porNome(_condicaoPerigoPincel)!.descricao,
              style: const TextStyle(
                color: MestreCores.escuroOnSurfaceVariant,
                fontSize: 10.5,
              ),
            ),
          ],
        ],
        const SizedBox(height: 12),

        const Text(
          'Cor do bloco',
          style: TextStyle(
            color: MestreCores.escuroOnSurface,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final cor in _paletaCoresBloco)
              Tooltip(
                message: cor.nome,
                child: InkWell(
                  key: Key('cor_bloco_${cor.nome}'),
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => setState(() {
                    _pintandoCor = true;
                    _corPincel = cor.argb;
                  }),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: Color(cor.argb),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _pintandoCor && _corPincel == cor.argb
                            ? MestreCores.escuroOuro
                            : Colors.white30,
                        width: _pintandoCor && _corPincel == cor.argb ? 3 : 1.2,
                      ),
                    ),
                  ),
                ),
              ),
            ChoiceChip(
              key: const Key('chip_editor_limpar_cor'),
              label: const Text('Limpar cor', style: TextStyle(fontSize: 11)),
              selected: _pintandoCor && _corPincel == null,
              selectedColor: MestreCores.escuroOuro,
              visualDensity: VisualDensity.compact,
              onSelected: (_) => setState(() {
                _pintandoCor = true;
                _corPincel = null;
              }),
            ),
          ],
        ),
      ],
    );
  }

  // ABA 3: GRID
  Widget _buildAbaGrid() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Steppers Largura e Altura (Máx 30x30)
        _buildStepperLinha('Colunas (Largura)', _largura, (v) {
          _executarAcaoEditavel(() => _largura = v.clamp(4, 30));
        }),
        _buildStepperLinha('Linhas (Altura)', _altura, (v) {
          _executarAcaoEditavel(() => _altura = v.clamp(4, 30));
        }),

        const SizedBox(height: 10),
        const Text(
          'Escala T20: 1 quadrado = 1,5 m de combate.',
          style: TextStyle(color: MestreCores.escuroOnSurfaceVariant, fontSize: 11),
        ),
        const SizedBox(height: 14),

        // Opacidade das Linhas
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Opacidade da Grade', style: TextStyle(color: MestreCores.escuroOnSurface, fontSize: 12)),
            Text('${(_opacidadeGrid * 100).toInt()}%', style: const TextStyle(color: MestreCores.escuroOuro, fontSize: 12, fontWeight: FontWeight.bold)),
          ],
        ),
        Slider(
          value: _opacidadeGrid,
          min: 0.1,
          max: 1.0,
          activeColor: MestreCores.escuroOuro,
          onChangeStart: (_) => _iniciarGestoEditavel(),
          onChanged: (v) {
            _gestoAlterouEstado = true;
            setState(() => _opacidadeGrid = v);
            _marcarAlteracao();
          },
          onChangeEnd: (_) => _finalizarGestoEditavel(),
        ),
      ],
    );
  }

  Widget _buildStepperLinha(String rotulo, int valor, ValueChanged<int> onMudou) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(rotulo, style: const TextStyle(color: MestreCores.escuroOnSurface, fontSize: 12)),
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.remove_circle_outline, color: MestreCores.escuroOuro, size: 20),
                onPressed: valor > 4 ? () => onMudou(valor - 1) : null,
              ),
              Container(
                width: 36,
                alignment: Alignment.center,
                child: Text('$valor', style: MestreCores.estiloMono.copyWith(color: MestreCores.escuroOnSurface, fontSize: 14)),
              ),
              IconButton(
                icon: const Icon(Icons.add_circle_outline, color: MestreCores.escuroOuro, size: 20),
                onPressed: valor < 30 ? () => onMudou(valor + 1) : null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ABA 4: IMAGEM
  Widget _buildAbaImagem() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Escolha da Galeria
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: MestreCores.escuroVinho,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(44),
          ),
          icon: const Icon(Icons.photo_library_outlined, size: 18),
          label: const Text('Carregar Imagem da Galeria'),
          onPressed: _selecionarImagemGaleria,
        ),
        if (_imagemGrandeAlerta) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: MestreCores.statusAlertaEscuro.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: MestreCores.statusAlertaEscuro),
            ),
            child: Row(
              children: [
                const Icon(Icons.warning_amber, color: MestreCores.statusAlertaEscuro, size: 16),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Imagem > 5 MB detectada. Pode causar lentidão no host.',
                    style: TextStyle(color: MestreCores.statusAlertaEscuro, fontSize: 11),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    setState(() => _imagemGrandeAlerta = false);
                  },
                  child: const Text('Otimizar', style: TextStyle(color: MestreCores.escuroOuro, fontSize: 11, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),

        // Presets Temáticos
        const Text('Presets Temáticos de Arton', style: TextStyle(color: MestreCores.escuroOnSurface, fontSize: 12, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: PresetFundoMapa.values.where((p) => p != PresetFundoMapa.imagemCustomizada).map((preset) {
            final sel = _presetFundo == preset && _imagemCaminhoLocal == null;
            return ChoiceChip(
              label: Text(preset.rotulo, style: const TextStyle(fontSize: 11)),
              selected: sel,
              selectedColor: MestreCores.escuroOuro,
              onSelected: (_) {
                _executarAcaoEditavel(() {
                  _presetFundo = preset;
                  _imagemCaminhoLocal = null;
                });
              },
            );
          }).toList(),
        ),

        const SizedBox(height: 14),
        if (_imagemCaminhoLocal != null) ...[
          const Divider(color: MestreCores.escuroOutline),
          const Text('Ajuste fino da Imagem com o Grid', style: TextStyle(color: MestreCores.escuroOnSurface, fontSize: 12, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          // Zoom
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Escala / Zoom', style: TextStyle(color: MestreCores.escuroOnSurfaceVariant, fontSize: 11)),
              Text('${_ajusteEscala.toStringAsFixed(2)}x', style: const TextStyle(color: MestreCores.escuroOuro, fontSize: 11)),
            ],
          ),
          Slider(
            value: _ajusteEscala,
            min: 0.5,
            max: 2.5,
            activeColor: MestreCores.escuroOuro,
            onChangeStart: (_) => _iniciarGestoEditavel(),
            onChanged: (v) {
              _gestoAlterouEstado = true;
              setState(() => _ajusteEscala = v);
              _marcarAlteracao();
            },
            onChangeEnd: (_) => _finalizarGestoEditavel(),
          ),
          // Rotação
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Rotação', style: TextStyle(color: MestreCores.escuroOnSurfaceVariant, fontSize: 11)),
              Text('${_ajusteRotacaoGraus.toInt()}°', style: const TextStyle(color: MestreCores.escuroOuro, fontSize: 11)),
            ],
          ),
          Slider(
            value: _ajusteRotacaoGraus,
            min: -180.0,
            max: 180.0,
            activeColor: MestreCores.escuroOuro,
            onChangeStart: (_) => _iniciarGestoEditavel(),
            onChanged: (v) {
              _gestoAlterouEstado = true;
              setState(() => _ajusteRotacaoGraus = v);
              _marcarAlteracao();
            },
            onChangeEnd: (_) => _finalizarGestoEditavel(),
          ),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: MestreCores.statusAlertaEscuro),
            icon: const Icon(Icons.delete_outline, size: 16),
            label: const Text('Remover Imagem de Fundo'),
            onPressed: () {
              _executarAcaoEditavel(() => _imagemCaminhoLocal = null);
            },
          ),
        ],
      ],
    );
  }

  Future<void> _selecionarImagemGaleria() async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: ImageSource.gallery);
      if (!mounted) return;
      if (picked != null) {
        final length = await picked.length();
        if (!mounted) return;
        _executarAcaoEditavel(() {
          _imagemCaminhoLocal = picked.path;
          _presetFundo = PresetFundoMapa.imagemCustomizada;
          _imagemGrandeAlerta = length > 5 * 1024 * 1024;
        });
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível carregar a imagem selecionada da galeria.',
          ),
          backgroundColor: MestreCores.statusAlertaEscuro,
        ),
      );
    }
  }

  // ABA 5: OPÇÕES
  Widget _buildAbaOpcoes() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _nomeController,
          style: const TextStyle(color: MestreCores.escuroOnSurface, fontSize: 13),
          decoration: const InputDecoration(
            labelText: 'Nome do Mapa',
            labelStyle: TextStyle(color: MestreCores.escuroOnSurfaceVariant),
            enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: MestreCores.escuroOutline)),
            focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: MestreCores.escuroOuro)),
          ),
          onChanged: (_) => _marcarAlteracao(),
        ),
        const SizedBox(height: 14),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Começar com tudo oculto (Fog of War)', style: TextStyle(color: MestreCores.escuroOnSurface, fontSize: 13, fontWeight: FontWeight.bold)),
          subtitle: const Text('Os jogadores não verão nenhuma célula até que você as revele.', style: TextStyle(color: MestreCores.escuroOnSurfaceVariant, fontSize: 11)),
          value: _comecarComTudoOculto,
          activeThumbColor: MestreCores.escuroOuro,
          onChanged: (val) {
            _executarAcaoEditavel(() => _comecarComTudoOculto = val);
          },
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _notasController,
          maxLines: 4,
          style: const TextStyle(color: MestreCores.escuroOnSurface, fontSize: 12),
          decoration: const InputDecoration(
            labelText: 'Notas do Mestre sobre o Mapa',
            hintText: 'Ex.: Portas trancadas (CD 20), armadilha de poço no corredor leste...',
            labelStyle: TextStyle(color: MestreCores.escuroOnSurfaceVariant),
            hintStyle: TextStyle(color: Colors.white24),
            enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: MestreCores.escuroOutline)),
            focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: MestreCores.escuroOuro)),
          ),
          onChanged: (_) => _marcarAlteracao(),
        ),
      ],
    );
  }
}

class _GridEditorPainter extends CustomPainter {
  final int largura;
  final int altura;
  final double opacidade;
  final Map<Posicao2D, TipoTerreno> terrenos;
  final Map<Posicao2D, int> coresCelulas;
  final Posicao2D? inicioGrupo;

  _GridEditorPainter({
    required this.largura,
    required this.altura,
    required this.opacidade,
    this.terrenos = const {},
    this.coresCelulas = const {},
    this.inicioGrupo,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cellW = size.width / largura;
    final cellH = size.height / altura;
    final minDim = cellW < cellH ? cellW : cellH;

    // 1. Cores customizadas por bloco
    if (coresCelulas.isNotEmpty) {
      final corPaint = Paint()..style = PaintingStyle.fill;
      for (final entry in coresCelulas.entries) {
        final p = entry.key;
        if (p.x < 0 || p.x >= largura || p.y < 0 || p.y >= altura) continue;
        corPaint.color = Color(entry.value).withValues(alpha: 0.72);
        canvas.drawRect(
          Rect.fromLTWH(p.x * cellW, p.y * cellH, cellW, cellH),
          corPaint,
        );
      }
    }

    // 2. Terrenos T20 (Obstáculo × e Terreno Difícil △)
    if (terrenos.isNotEmpty) {
      final obstFill = Paint()..color = Colors.black.withValues(alpha: 0.72);
      final obstMark = Paint()
        ..color = Colors.white54
        ..strokeWidth = 1.4
        ..style = PaintingStyle.stroke;
      final difFill = Paint()
        ..color = const Color(0xFFD97706).withValues(alpha: 0.34);
      final difMark = Paint()
        ..color = Colors.amberAccent.withValues(alpha: 0.9)
        ..strokeWidth = 1.3
        ..style = PaintingStyle.stroke;
      final perigoFill = Paint()
        ..color = const Color(0xFFDC2626).withValues(alpha: 0.36);
      final perigoMark = Paint()
        ..color = Colors.amberAccent.withValues(alpha: 0.95)
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;

      for (final entry in terrenos.entries) {
        final p = entry.key;
        if (p.x < 0 || p.x >= largura || p.y < 0 || p.y >= altura) continue;
        final rect = Rect.fromLTWH(p.x * cellW, p.y * cellH, cellW, cellH);
        if (entry.value == TipoTerreno.obstaculo) {
          canvas.drawRect(rect, obstFill);
          final pad = minDim * 0.28;
          canvas.drawLine(
            Offset(rect.left + pad, rect.top + pad),
            Offset(rect.right - pad, rect.bottom - pad),
            obstMark,
          );
          canvas.drawLine(
            Offset(rect.right - pad, rect.top + pad),
            Offset(rect.left + pad, rect.bottom - pad),
            obstMark,
          );
        } else if (entry.value == TipoTerreno.dificil) {
          canvas.drawRect(rect, difFill);
          final iconSize = minDim * 0.24;
          final topRight = Offset(rect.right - 3, rect.top + 3);
          final path = Path()
            ..moveTo(topRight.dx - iconSize, topRight.dy + iconSize)
            ..lineTo(topRight.dx - iconSize * 0.5, topRight.dy)
            ..lineTo(topRight.dx, topRight.dy + iconSize)
            ..close();
          canvas.drawPath(path, difMark);
        } else if (entry.value == TipoTerreno.perigo) {
          canvas.drawRect(rect, perigoFill);
          final cx = rect.center.dx;
          final topY = rect.top + minDim * 0.24;
          final midY = rect.top + minDim * 0.58;
          final dotY = rect.top + minDim * 0.74;
          canvas.drawLine(Offset(cx, topY), Offset(cx, midY), perigoMark);
          canvas.drawCircle(
            Offset(cx, dotY),
            (minDim * 0.045).clamp(1.2, 4.0),
            perigoMark..style = PaintingStyle.fill,
          );
          perigoMark.style = PaintingStyle.stroke;
        }
      }
    }

    // 3. Linhas do Grid (sempre visíveis)
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: opacidade)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    for (int x = 0; x <= largura; x++) {
      canvas.drawLine(Offset(x * cellW, 0), Offset(x * cellW, size.height), paint);
    }
    for (int y = 0; y <= altura; y++) {
      canvas.drawLine(Offset(0, y * cellH), Offset(size.width, y * cellH), paint);
    }

    // 4. Destaque do 1º canto no modo Grupo
    if (inicioGrupo != null &&
        inicioGrupo!.x >= 0 &&
        inicioGrupo!.x < largura &&
        inicioGrupo!.y >= 0 &&
        inicioGrupo!.y < altura) {
      final rect = Rect.fromLTWH(
        inicioGrupo!.x * cellW,
        inicioGrupo!.y * cellH,
        cellW,
        cellH,
      );
      canvas.drawRect(
        rect,
        Paint()
          ..color = MestreCores.escuroOuro
          ..strokeWidth = 2.4
          ..style = PaintingStyle.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GridEditorPainter oldDelegate) {
    return oldDelegate.largura != largura ||
        oldDelegate.altura != altura ||
        oldDelegate.opacidade != opacidade ||
        !identical(oldDelegate.terrenos, terrenos) ||
        !identical(oldDelegate.coresCelulas, coresCelulas) ||
        oldDelegate.inicioGrupo != inicioGrupo;
  }
}
