/// Porta de domínio para chamadas a modelos de IA generativa (ADR-005, D1/I1).
///
/// Sempre retorna um JSON estruturado (`Map<String, dynamic>`), nunca muta
/// estado do app e não depende de `flutter` nem `firebase_*`.
abstract interface class AgentGateway {
  Future<Map<String, dynamic>> gerarJson({
    required String instrucaoSistema,
    required String promptUsuario,
    Duration timeout = const Duration(seconds: 45),
  });
}
