import 'dart:async';

/// Tipo de dado suportado nos parâmetros de uma ferramenta declarada à LLM.
enum TipoParametroFerramenta {
  texto,
  numero,
  inteiro,
  listaObjetos,
}

/// Parâmetro de uma ferramenta declarada para *function calling*.
class ParametroFerramenta {
  final String nome;
  final String descricao;
  final TipoParametroFerramenta tipo;
  final bool obrigatorio;
  final List<ParametroFerramenta> propriedadesItem;

  const ParametroFerramenta({
    required this.nome,
    required this.descricao,
    this.tipo = TipoParametroFerramenta.texto,
    this.obrigatorio = false,
    this.propriedadesItem = const [],
  });
}

/// Ferramenta somente-leitura exposta ao modelo de IA durante uma consulta.
class FerramentaAgente {
  final String nome;
  final String descricao;
  final List<ParametroFerramenta> parametros;
  final FutureOr<Map<String, Object?>> Function(Map<String, Object?> args)
  executar;

  const FerramentaAgente({
    required this.nome,
    required this.descricao,
    this.parametros = const [],
    required this.executar,
  });
}

/// Porta de domínio para chamadas a modelos de IA generativa (ADR-005, D1/I1).
///
/// Sempre retorna um JSON estruturado (`Map<String, dynamic>`), nunca muta
/// estado do app e não depende de `flutter` nem `firebase_*`.
abstract interface class AgentGateway {
  Future<Map<String, dynamic>> gerarJson({
    required String instrucaoSistema,
    required String promptUsuario,
    List<FerramentaAgente> ferramentas = const [],
    Duration timeout = const Duration(seconds: 45),
  });
}
