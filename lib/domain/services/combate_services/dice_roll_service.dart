import 'dart:math';

enum TipoVantagem { normal, vantagem, desvantagem }

/// Resultado imutável e estruturado de uma rolagem de d20.
class ResultadoD20 {
  final int d20;
  final int? d20Segundo;
  final int modificador;
  final String nomeModificador;
  final TipoVantagem tipoVantagem;

  const ResultadoD20({
    required this.d20,
    this.d20Segundo,
    required this.modificador,
    required this.nomeModificador,
    this.tipoVantagem = TipoVantagem.normal,
  });

  int get total => d20 + modificador;
  bool get ehVinteNatural => d20 == 20;
  bool get ehUmNatural => d20 == 1;

  String get modFormatado => modificador >= 0 ? '+$modificador' : '$modificador';

  String get decomposicao {
    if (tipoVantagem != TipoVantagem.normal && d20Segundo != null) {
      final sufixo = tipoVantagem == TipoVantagem.vantagem ? 'Vantagem' : 'Desvantagem';
      return 'd20 ($d20 [dados: $d20, $d20Segundo ($sufixo)]) + $nomeModificador ($modFormatado) = $total';
    }
    return 'd20 ($d20) + $nomeModificador ($modFormatado) = $total';
  }

  @override
  String toString() => 'ResultadoD20(total: $total, $decomposicao)';
}

class ResultadoDano {
  final int total;
  final int? _totalSemCritico;
  final List<int> dadosRolados;
  final int bonusFixo;
  final bool ehCritico;
  final String decomposicao;

  const ResultadoDano({
    required this.total,
    int? totalSemCritico,
    required this.dadosRolados,
    required this.bonusFixo,
    this.ehCritico = false,
    required this.decomposicao,
  }) : _totalSemCritico = totalSemCritico;

  /// Dano sem o multiplicador de acerto crítico (para alvos imunes a crítico).
  int get totalSemCritico => _totalSemCritico ?? total;

  @override
  String toString() => 'ResultadoDano(total: $total, $decomposicao)';
}

/// Serviço desacoplado e testável para rolagens de d20 e dano com Random injetável.
class DiceRollService {
  final Random _random;

  DiceRollService({Random? random}) : _random = random ?? Random();

  /// Rola 1d100 (1 a 100) para chance de falha (camuflagem/cegueira).
  int rolarD100() => 1 + _random.nextInt(100);

  /// Executa rolagem de d20 (1 a 20) com suporte a modificador e vantagem/desvantagem
  ResultadoD20 rolarD20({
    int modificador = 0,
    String nomeModificador = 'Modificador',
    TipoVantagem vantagem = TipoVantagem.normal,
  }) {
    final primeiroDado = 1 + _random.nextInt(20);

    if (vantagem == TipoVantagem.normal) {
      return ResultadoD20(
        d20: primeiroDado,
        modificador: modificador,
        nomeModificador: nomeModificador,
        tipoVantagem: TipoVantagem.normal,
      );
    }

    final segundoDado = 1 + _random.nextInt(20);

    final dadoFinal = vantagem == TipoVantagem.vantagem
        ? max(primeiroDado, segundoDado)
        : min(primeiroDado, segundoDado);

    return ResultadoD20(
      d20: dadoFinal,
      d20Segundo: dadoFinal == primeiroDado ? segundoDado : primeiroDado,
      modificador: modificador,
      nomeModificador: nomeModificador,
      tipoVantagem: vantagem,
    );
  }

  /// Rola dados de dano baseados em expressão (ex: "1d8", "1d8+3", "2d6")
  /// Em Tormenta 20, acertos críticos multiplicam a quantidade de dados da arma (ex: 1d8 x2 -> 2d8)
  ResultadoDano rolarDano({
    required String expressaoDano,
    int bonusExtra = 0,
    String? dadoExtra,
    bool ehCritico = false,
    int multiplicadorCritico = 2,
  }) {
    final regex = RegExp(r'(\d+)\s*d\s*(\d+)(?:\s*([+-])\s*(\d+))?', caseSensitive: false);
    final match = regex.firstMatch(expressaoDano.trim());

    int qtdDados = 1;
    int faces = 6;
    int bonusBase = 0;

    if (match != null) {
      qtdDados = int.tryParse(match.group(1) ?? '1') ?? 1;
      faces = int.tryParse(match.group(2) ?? '6') ?? 6;
      if (match.group(3) != null && match.group(4) != null) {
        final sinal = match.group(3) == '-' ? -1 : 1;
        bonusBase = sinal * (int.tryParse(match.group(4)!) ?? 0);
      }
    }

    final qtdDadosBase = qtdDados;
    if (ehCritico) {
      qtdDados *= multiplicadorCritico;
    }

    final dadosRolados = <int>[];
    for (int i = 0; i < qtdDados; i++) {
      dadosRolados.add(1 + _random.nextInt(faces));
    }

    // Processa um ou mais dados extras opcionais (ex: "1d6" ou "3d6 + 2d8")
    final dadosExtrasRolados = <int>[];
    if (dadoExtra != null && dadoExtra.trim().isNotEmpty) {
      final matches = RegExp(
        r'(\d+)\s*d\s*(\d+)',
        caseSensitive: false,
      ).allMatches(dadoExtra);
      for (final extraMatch in matches) {
        final extraQtd = int.tryParse(extraMatch.group(1) ?? '1') ?? 1;
        final extraFaces = int.tryParse(extraMatch.group(2) ?? '6') ?? 6;
        for (int i = 0; i < extraQtd; i++) {
          final v = 1 + _random.nextInt(extraFaces);
          dadosRolados.add(v);
          dadosExtrasRolados.add(v);
        }
      }
    }

    final somaDados = dadosRolados.fold<int>(0, (a, b) => a + b);
    final totalBonus = bonusBase + bonusExtra;
    final total = max(1, somaDados + totalBonus);
    final somaDadosBase = dadosRolados
            .take(qtdDadosBase)
            .fold<int>(0, (a, b) => a + b) +
        dadosExtrasRolados.fold<int>(0, (a, b) => a + b);
    final totalSemCritico = ehCritico
        ? max(1, somaDadosBase + totalBonus)
        : total;

    final prefixoCritico = ehCritico ? ' [CRÍTICO x$multiplicadorCritico]' : '';
    final extraStr = dadoExtra != null && dadoExtra.isNotEmpty ? ' + $dadoExtra' : '';
    final bonusStr = totalBonus != 0 ? (totalBonus > 0 ? ' + $totalBonus' : ' - ${totalBonus.abs()}') : '';

    final decomposicao = '$expressaoDano$prefixoCritico$extraStr (dados: ${dadosRolados.join('+')})$bonusStr = $total';

    return ResultadoDano(
      total: total,
      totalSemCritico: totalSemCritico,
      dadosRolados: dadosRolados,
      bonusFixo: totalBonus,
      ehCritico: ehCritico,
      decomposicao: decomposicao,
    );
  }
}
