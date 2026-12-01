import 'package:equatable/equatable.dart';

/// Categorias padronizadas de falha dos agentes para exibição clara na UI (Decisão D6).
enum TipoErroAgente {
  semConsentimento,
  semRede,
  timeout,
  cotaExcedida,
  respostaInvalida,
  estadoInvalido,
  acessoNegadoPapel,
  servicoIndisponivel,
  desconhecido,
}

/// Exceção/falha tipada de domínio para os agentes de suporte à decisão.
class ErroAgente extends Equatable implements Exception {
  final TipoErroAgente tipo;
  final String mensagemUsuario;
  final String? detalheTecnico;
  final bool tentavelNovamente;

  const ErroAgente({
    required this.tipo,
    required this.mensagemUsuario,
    this.detalheTecnico,
    this.tentavelNovamente = false,
  });

  @override
  String toString() =>
      'ErroAgente(${tipo.name}: $mensagemUsuario${detalheTecnico != null ? " [$detalheTecnico]" : ""})';

  @override
  List<Object?> get props => [
    tipo,
    mensagemUsuario,
    detalheTecnico,
    tentavelNovamente,
  ];
}
