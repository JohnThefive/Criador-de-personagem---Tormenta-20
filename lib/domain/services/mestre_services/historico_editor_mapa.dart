import 'dart:collection';
import '../../entities/combate/grid_tatico.dart';
import '../../entities/mestre/modelos_mestre.dart';

/// Snapshot imutável do estado editável do mapa no editor.
/// Usado nas pilhas de undo/redo para restaurar terrenos, cores e configurações do mapa.
class SnapshotEditorMapa {
  final int largura;
  final int altura;
  final double opacidadeGrid;
  final PresetFundoMapa presetFundo;
  final String? imagemCaminhoLocal;
  final double ajusteOffsetX;
  final double ajusteOffsetY;
  final double ajusteEscala;
  final double ajusteRotacaoGraus;
  final String corFundoHex;
  final bool comecarComTudoOculto;
  final Map<Posicao2D, TipoTerreno> terrenos;
  final Map<Posicao2D, String> perigosCelulas;
  final Map<Posicao2D, int> coresCelulas;

  SnapshotEditorMapa({
    required this.largura,
    required this.altura,
    required this.opacidadeGrid,
    required this.presetFundo,
    required this.imagemCaminhoLocal,
    required this.ajusteOffsetX,
    required this.ajusteOffsetY,
    required this.ajusteEscala,
    required this.ajusteRotacaoGraus,
    required this.corFundoHex,
    required this.comecarComTudoOculto,
    required Map<Posicao2D, TipoTerreno> terrenos,
    required Map<Posicao2D, String> perigosCelulas,
    required Map<Posicao2D, int> coresCelulas,
  })  : terrenos = Map.unmodifiable(terrenos),
        perigosCelulas = Map.unmodifiable(perigosCelulas),
        coresCelulas = Map.unmodifiable(coresCelulas);
}

/// Gerenciador de histórico Undo/Redo baseado em snapshots imutáveis com limite fixo.
///
/// Cada ação editável empilha o estado anterior em `_undo` e limpa `_redo`.
/// Quando `_undo` ultrapassa [limiteMaximo], a entrada mais antiga é descartada
/// para evitar crescimento ilimitado de memória.
class HistoricoEditorMapa {
  final int limiteMaximo;
  final ListQueue<SnapshotEditorMapa> _undo = ListQueue<SnapshotEditorMapa>();
  final ListQueue<SnapshotEditorMapa> _redo = ListQueue<SnapshotEditorMapa>();

  HistoricoEditorMapa({this.limiteMaximo = 50}) : assert(limiteMaximo > 0);

  bool get podeDesfazer => _undo.isNotEmpty;
  bool get podeRefazer => _redo.isNotEmpty;
  int get tamanhoUndo => _undo.length;
  int get tamanhoRedo => _redo.length;

  /// Registra o [estadoAnterior] antes de aplicar uma nova edição e limpa a pilha de redo.
  void registrar(SnapshotEditorMapa estadoAnterior) {
    _undo.addLast(estadoAnterior);
    while (_undo.length > limiteMaximo) {
      _undo.removeFirst();
    }
    _redo.clear();
  }

  /// Desfaz a última edição: empilha [estadoAtual] em redo e retorna o snapshot anterior.
  SnapshotEditorMapa? desfazer(SnapshotEditorMapa estadoAtual) {
    if (_undo.isEmpty) return null;
    final anterior = _undo.removeLast();
    _redo.addLast(estadoAtual);
    return anterior;
  }

  /// Refaz a última edição desfeita: empilha [estadoAtual] em undo e retorna o snapshot refeito.
  SnapshotEditorMapa? refazer(SnapshotEditorMapa estadoAtual) {
    if (_redo.isEmpty) return null;
    final proximo = _redo.removeLast();
    _undo.addLast(estadoAtual);
    return proximo;
  }

  void limpar() {
    _undo.clear();
    _redo.clear();
  }
}
