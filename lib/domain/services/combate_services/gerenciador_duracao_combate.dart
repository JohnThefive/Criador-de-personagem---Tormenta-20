import '../../entities/combate/efeito_ativo_combate.dart';
import '../../entities/habilidades/modelos_habilidade_duracao.dart';

/// CONFIRMAR NO LIVRO (T20 JdA): efeitos com duração em rodadas decrementam
/// na virada de rodada geral ou no turno do conjurador?
enum ModoContagemRodada {
  viradaDeRodadaGeral,
  turnoDoConjurador,
}

class ResultadoEventoDuracao {
  final List<EfeitoAtivoCombate> efeitosRestantes;
  final List<EfeitoAtivoCombate> efeitosExpirados;
  final List<String> logs;

  const ResultadoEventoDuracao({
    required this.efeitosRestantes,
    required this.efeitosExpirados,
    required this.logs,
  });
}

/// Motor puro de eventos de duração (rodada, turno, Fim de Cena, Fim de Dia).
class GerenciadorDuracaoCombate {
  const GerenciadorDuracaoCombate._();

  static bool _ehPorRodadas(EfeitoAtivoCombate e) =>
      e.duracaoTipo == TipoDuracao.definida &&
      e.unidadeDuracao == UnidadeDuracao.rodada;

  static ResultadoEventoDuracao processarViradaDeRodada(
    List<EfeitoAtivoCombate> efeitos, {
    ModoContagemRodada modo = ModoContagemRodada.viradaDeRodadaGeral,
  }) {
    if (modo != ModoContagemRodada.viradaDeRodadaGeral) {
      return ResultadoEventoDuracao(
        efeitosRestantes: efeitos,
        efeitosExpirados: const [],
        logs: const [],
      );
    }
    final restantes = <EfeitoAtivoCombate>[];
    final expirados = <EfeitoAtivoCombate>[];
    final logs = <String>[];

    for (final e in efeitos) {
      if (!_ehPorRodadas(e)) {
        // Cena, Dia, Sustentada e Permanente NÃO expiram por contagem de rodadas
        restantes.add(e);
        continue;
      }
      final rest = e.rodadasRestantes - 1;
      if (rest > 0) {
        restantes.add(e.copyWith(rodadasRestantes: rest));
      } else {
        expirados.add(e);
        logs.add("⌛ O efeito '${e.nome}' expirou.");
      }
    }
    return ResultadoEventoDuracao(
      efeitosRestantes: restantes,
      efeitosExpirados: expirados,
      logs: logs,
    );
  }

  static ResultadoEventoDuracao processarInicioTurno(
    List<EfeitoAtivoCombate> efeitos,
    String combatenteTurnoId, {
    ModoContagemRodada modo = ModoContagemRodada.viradaDeRodadaGeral,
  }) {
    if (modo != ModoContagemRodada.turnoDoConjurador) {
      return ResultadoEventoDuracao(
        efeitosRestantes: efeitos,
        efeitosExpirados: const [],
        logs: const [],
      );
    }
    final restantes = <EfeitoAtivoCombate>[];
    final expirados = <EfeitoAtivoCombate>[];
    final logs = <String>[];

    for (final e in efeitos) {
      final donoId = e.conjuradorId ?? e.combatenteId;
      if (!_ehPorRodadas(e) || donoId != combatenteTurnoId) {
        restantes.add(e);
        continue;
      }
      final rest = e.rodadasRestantes - 1;
      if (rest > 0) {
        restantes.add(e.copyWith(rodadasRestantes: rest));
      } else {
        expirados.add(e);
        logs.add("⌛ O efeito '${e.nome}' expirou no turno do conjurador.");
      }
    }
    return ResultadoEventoDuracao(
      efeitosRestantes: restantes,
      efeitosExpirados: expirados,
      logs: logs,
    );
  }

  /// Encerra efeitos de cena (e sustentados). Efeitos de dia e permanentes continuam ativos.
  /// Fim de cena NÃO restaura PM.
  static ResultadoEventoDuracao processarFimDeCena(
    List<EfeitoAtivoCombate> efeitos,
  ) {
    final restantes = <EfeitoAtivoCombate>[];
    final expirados = <EfeitoAtivoCombate>[];
    final logs = <String>[];

    for (final e in efeitos) {
      if (e.duracaoTipo == TipoDuracao.cena ||
          e.duracaoTipo == TipoDuracao.sustentada ||
          _ehPorRodadas(e)) {
        expirados.add(e);
        logs.add("🎬 '${e.nome}' encerrou com o Fim de Cena.");
      } else {
        restantes.add(e);
      }
    }
    return ResultadoEventoDuracao(
      efeitosRestantes: restantes,
      efeitosExpirados: expirados,
      logs: logs,
    );
  }

  /// Encerra efeitos de cena, sustentados, rodadas e dia. Mantém apenas permanentes.
  static ResultadoEventoDuracao processarFimDeDia(
    List<EfeitoAtivoCombate> efeitos,
  ) {
    final restantes = <EfeitoAtivoCombate>[];
    final expirados = <EfeitoAtivoCombate>[];
    final logs = <String>[];

    for (final e in efeitos) {
      if (e.duracaoTipo == TipoDuracao.permanente) {
        restantes.add(e);
      } else {
        expirados.add(e);
        logs.add("🌙 '${e.nome}' encerrou com o Fim de Dia.");
      }
    }
    return ResultadoEventoDuracao(
      efeitosRestantes: restantes,
      efeitosExpirados: expirados,
      logs: logs,
    );
  }
}
