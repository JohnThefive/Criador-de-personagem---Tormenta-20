import 'tipo_dano.dart';
import 'combatente.dart';

class ResultadoAtaque {
  final String atacanteNome;
  final String defensorNome;
  final String armaNome;
  final bool acerto;
  final bool ehCritico;
  final int valorDadoNatural; // 1 a 20
  final int totalAtaque; // Dado + Modificadores
  final int defesaAlvo;
  final int danoTotal; // 0 se errou
  final TipoDano tipoDano;
  final List<({int valor, TipoDano tipo})> parcelasExtras;

  Combatente aplicarAo(
    Combatente alvo, {
    bool naoLetal = false,
    int rdExtra = 0,
  }) {
    final extra = parcelasExtras.fold<int>(0, (s, p) => s + p.valor);
    var ferido = alvo.aplicarDano(
      danoTotal - extra,
      tipo: tipoDano,
      naoLetal: naoLetal,
      rd: rdExtra,
    );
    for (final p in parcelasExtras) {
      ferido = ferido.aplicarDano(
        p.valor,
        tipo: p.tipo,
        naoLetal: naoLetal,
        rd: rdExtra,
      );
    }
    return ferido;
  }

  final String detalheDano; // Ex: "Rolagem: [5, 4] + 3 (FOR) = 12 de Corte"
  final String logResumo;

  const ResultadoAtaque({
    required this.atacanteNome,
    required this.defensorNome,
    required this.armaNome,
    required this.acerto,
    required this.ehCritico,
    required this.valorDadoNatural,
    required this.totalAtaque,
    required this.defesaAlvo,
    required this.danoTotal,
    required this.tipoDano,
    this.parcelasExtras = const [],
    required this.detalheDano,
    required this.logResumo,
  });
}
