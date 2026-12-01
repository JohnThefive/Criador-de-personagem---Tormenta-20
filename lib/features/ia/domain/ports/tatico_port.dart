import '../entities/contexto_tatico.dart';
import '../entities/proposta_agente.dart';

/// Porta pura de domínio para o Agente Tático.
///
/// Invariante I2: recebe apenas um snapshot imutável ([ContextoTaticoTurno]) e
/// devolve uma [PropostaAgente] sem jamais mutar estado de combate.
abstract interface class TaticoPort {
  PropostaAgente<PlanoTaticoTurno> sugerirPlanoTurno(
    ContextoTaticoTurno contexto, {
    DateTime? agora,
  });
}
