import 'package:equatable/equatable.dart';

/// Identifica qual dos 3 agentes de suporte à decisão originou a proposta.
enum TipoAgente {
  mentor,
  coMestre,
  tatico,
}

/// Distingue propostas geradas por modelo generativo (exigem rótulo "Gerado por IA"
/// e botão Reportar) daquelas calculadas por heurística/planner determinístico local.
enum OrigemProposta {
  ia,
  heuristica,
}

enum SeveridadeAvisoValidacao {
  info,
  atencao,
}

/// Aviso anexado pelo validador/planner para transparência ao usuário no card de revisão.
class AvisoValidacao extends Equatable {
  final String codigo;
  final String mensagem;
  final SeveridadeAvisoValidacao severidade;

  const AvisoValidacao({
    required this.codigo,
    required this.mensagem,
    this.severidade = SeveridadeAvisoValidacao.info,
  });

  @override
  List<Object?> get props => [codigo, mensagem, severidade];
}

/// Contrato imutável retornado por qualquer agente (Invariante I2: zero poder de escrita).
///
/// Nunca executa mutações por conta própria: carrega o [baseStateHash] do estado
/// que serviu de entrada para impedir aplicação sobre um tabuleiro ou ficha obsoletos.
class PropostaAgente<T> extends Equatable {
  static const Duration validadePadrao = Duration(minutes: 5);

  final String id;
  final TipoAgente agente;
  final T conteudo;
  final String baseStateHash;
  final OrigemProposta origem;
  final List<AvisoValidacao> avisos;
  final DateTime geradaEm;
  final Duration validade;

  const PropostaAgente({
    required this.id,
    required this.agente,
    required this.conteudo,
    required this.baseStateHash,
    required this.origem,
    this.avisos = const [],
    required this.geradaEm,
    this.validade = validadePadrao,
  });

  /// Invariante I8: todo conteúdo vindo de LLM deve exibir rótulo "Gerado por IA" e opção Reportar.
  bool get exigeRotuloIa => origem == OrigemProposta.ia;

  DateTime get expiraEm => geradaEm.add(validade);

  bool estaExpirada({DateTime? agora}) {
    final instante = agora ?? DateTime.now();
    return instante.isAfter(expiraEm);
  }

  /// Verifica se o estado atual divergiu do estado base usado para gerar a proposta
  /// ou se o tempo de validade expirou (Decisão D3).
  bool estaObsoleta(String hashEstadoAtual, {DateTime? agora}) {
    if (hashEstadoAtual != baseStateHash) return true;
    return estaExpirada(agora: agora);
  }

  @override
  List<Object?> get props => [
    id,
    agente,
    conteudo,
    baseStateHash,
    origem,
    avisos,
    geradaEm,
    validade,
  ];
}
