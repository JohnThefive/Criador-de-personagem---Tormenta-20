import 'dart:math';
import '../../entities/combate/combatente.dart';
import '../../entities/combate/grid_tatico.dart';
import '../../entities/habilidades/modelos_habilidade_duracao.dart';
import '../../entities/magia/magia.dart';
import 'resolver_magia_service.dart';

/// Opções válidas de alvo calculadas a partir de uma [ConjuracaoResolvida].
class OpcoesAlvoMagia {
  final ModoAlvoMagia modoAlvo;
  final double alcanceMetros;
  final bool permiteMultiplosAlvos;
  final List<Combatente> criaturasValidas;
  final Set<Posicao2D> pontosValidos;

  const OpcoesAlvoMagia({
    required this.modoAlvo,
    required this.alcanceMetros,
    required this.permiteMultiplosAlvos,
    required this.criaturasValidas,
    required this.pontosValidos,
  });
}

/// Motor puro para cálculo de alcance dinâmico e modos de alvo (pessoal, criatura,
/// múltiplas criaturas, ponto, área, nenhum), refletindo aprimoramentos resolvidos.
class SeletorAlvoMagiaService {
  const SeletorAlvoMagiaService._();

  static double alcanceMetros(String tipoAlcance) {
    final n = tipoAlcance.trim().toLowerCase();
    if (n.contains('pessoal')) return 0.0;
    if (n.contains('toque')) return kMetrosPorQuadradoT20; // 1.5m
    if (n.contains('curto')) return 9.0;
    if (n.contains('medio') || n.contains('médio')) return 30.0;
    if (n.contains('longo')) return 90.0;
    if (n.contains('ilimitado')) return double.infinity;
    final match = RegExp(r'(\d+(?:[.,]\d+)?)\s*m').firstMatch(n);
    if (match != null) {
      return double.tryParse(match.group(1)!.replaceAll(',', '.')) ?? 9.0;
    }
    return 9.0;
  }

  static OpcoesAlvoMagia calcularOpcoes({
    required ConjuracaoResolvida conjuracao,
    required Combatente conjurador,
    required Posicao2D origem,
    required GridMapa mapa,
    required List<Combatente> todosCombatentes,
    required Map<String, Posicao2D> posicoes,
    bool apenasPontosDesocupados = false,
  }) {
    final alcance = alcanceMetros(conjuracao.alcance);
    final modo = conjuracao.modoAlvo;

    if (modo == ModoAlvoMagia.nenhum) {
      return OpcoesAlvoMagia(
        modoAlvo: modo,
        alcanceMetros: alcance,
        permiteMultiplosAlvos: false,
        criaturasValidas: const [],
        pontosValidos: const {},
      );
    }

    if (modo == ModoAlvoMagia.pessoal) {
      return OpcoesAlvoMagia(
        modoAlvo: modo,
        alcanceMetros: 0.0,
        permiteMultiplosAlvos: false,
        criaturasValidas: [conjurador],
        pontosValidos: {origem},
      );
    }

    final ocupadas = posicoes.values.toSet();
    final pontos = <Posicao2D>{};
    for (int y = 0; y < mapa.altura; y++) {
      for (int x = 0; x < mapa.largura; x++) {
        final pos = Posicao2D(x, y);
        if (modo == ModoAlvoMagia.ponto &&
            mapa.obterTerreno(pos) == TipoTerreno.obstaculo) {
          continue;
        }
        if (apenasPontosDesocupados && ocupadas.contains(pos)) continue;
        final dist = _distanciaMetros(origem, pos);
        if (dist <= alcance + 0.001) {
          pontos.add(pos);
        }
      }
    }

    final criaturas = <Combatente>[];
    if (modo == ModoAlvoMagia.criatura ||
        modo == ModoAlvoMagia.multiplasCriaturas) {
      for (final c in todosCombatentes) {
        final pos = posicoes[c.id];
        if (pos == null) continue;
        final dist = origem.distanciaMetrosAreas(
          pos,
          tamanhoEsta: conjurador.tamanhoQuadrados,
          tamanhoOutra: c.tamanhoQuadrados,
        );
        if (dist <= alcance + 0.001) {
          criaturas.add(c);
        }
      }
    }

    return OpcoesAlvoMagia(
      modoAlvo: modo,
      alcanceMetros: alcance,
      permiteMultiplosAlvos: modo == ModoAlvoMagia.multiplasCriaturas,
      criaturasValidas: List<Combatente>.unmodifiable(criaturas),
      pontosValidos: Set<Posicao2D>.unmodifiable(pontos),
    );
  }

  static ({bool valido, String? motivo}) validarPonto({
    required Posicao2D ponto,
    required OpcoesAlvoMagia opcoes,
  }) {
    if (!opcoes.pontosValidos.contains(ponto)) {
      return (
        valido: false,
        motivo:
            'Ponto (${ponto.x}, ${ponto.y}) inválido ou fora do alcance (${opcoes.alcanceMetros.toStringAsFixed(1)}m).',
      );
    }
    return (valido: true, motivo: null);
  }

  static double _distanciaMetros(Posicao2D a, Posicao2D b) {
    final quadrados = max((a.x - b.x).abs(), (a.y - b.y).abs());
    return quadrados * kMetrosPorQuadradoT20;
  }
}
