import 'package:equatable/equatable.dart';
import '../../services/combate_services/resolver_magia_service.dart';
import '../habilidades/modelos_habilidade_duracao.dart';
import 'grid_tatico.dart';

/// Área ou objeto persistente em combate (ex.: Esfera Flamejante / Controlar Fogo móvel),
/// guardando o snapshot da [ConjuracaoResolvida] no momento do lançamento.
class AreaPersistenteCombate extends Equatable {
  final String id;
  final String criadorId;
  final String rotulo;
  final TipoArea tipoArea;
  final double tamanhoMetros;
  final Posicao2D centro;
  final Set<Posicao2D> celulasAfetadas;
  final bool movivel;
  final double alcanceMovimentoMetros;
  final TipoDuracao duracaoTipo;
  final UnidadeDuracao unidadeDuracao;
  final int rodadasRestantes;
  final ConjuracaoResolvida conjuracaoSnapshot;

  const AreaPersistenteCombate({
    required this.id,
    required this.criadorId,
    required this.rotulo,
    required this.tipoArea,
    required this.tamanhoMetros,
    required this.centro,
    required this.celulasAfetadas,
    required this.movivel,
    this.alcanceMovimentoMetros = 9.0,
    required this.duracaoTipo,
    required this.unidadeDuracao,
    required this.rodadasRestantes,
    required this.conjuracaoSnapshot,
  });

  AreaPersistenteCombate copyWith({
    Posicao2D? centro,
    Set<Posicao2D>? celulasAfetadas,
    int? rodadasRestantes,
  }) {
    return AreaPersistenteCombate(
      id: id,
      criadorId: criadorId,
      rotulo: rotulo,
      tipoArea: tipoArea,
      tamanhoMetros: tamanhoMetros,
      centro: centro ?? this.centro,
      celulasAfetadas: celulasAfetadas ?? this.celulasAfetadas,
      movivel: movivel,
      alcanceMovimentoMetros: alcanceMovimentoMetros,
      duracaoTipo: duracaoTipo,
      unidadeDuracao: unidadeDuracao,
      rodadasRestantes: rodadasRestantes ?? this.rodadasRestantes,
      conjuracaoSnapshot: conjuracaoSnapshot,
    );
  }

  @override
  List<Object?> get props => [
        id,
        criadorId,
        rotulo,
        tipoArea,
        tamanhoMetros,
        centro,
        celulasAfetadas,
        movivel,
        alcanceMovimentoMetros,
        duracaoTipo,
        unidadeDuracao,
        rodadasRestantes,
        conjuracaoSnapshot,
      ];
}
