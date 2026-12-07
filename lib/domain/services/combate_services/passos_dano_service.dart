/// Tabela oficial de Passos de Dano de Tormenta 20 (Seção 7 — T20 JdA).
///
/// Toda alteração de passo (positiva ou negativa) é feita exclusivamente por
/// consulta à tabela abaixo, nunca por operações aritméticas sobre dados/faces.
/// Piso: `1` | Teto máximo: `4d12`.
class PassosDanoService {
  const PassosDanoService._();

  /// Linhas oficiais da tabela de progressão:
  /// `[ -2, -1, Normal, +1, +2, +3 ]`
  static const Map<String, List<String>> _tabelaLinhas = {
    '1d3': ['1', '1d2', '1d3', '1d4', '1d6', '1d8'],
    '1d4': ['1d2', '1d3', '1d4', '1d6', '1d8', '1d10'],
    '1d6': ['1d3', '1d4', '1d6', '1d8', '1d10', '1d12'],
    '1d8': ['1d4', '1d6', '1d8', '1d10', '1d12', '3d6'],
    '2d4': ['1d4', '1d6', '2d4', '1d10', '1d12', '3d6'],
    '1d10': ['1d6', '1d8', '1d10', '1d12', '3d6', '4d6'],
    '1d12': ['1d8', '1d10', '1d12', '3d6', '4d6', '4d8'],
    '2d6': ['1d8', '1d10', '2d6', '3d6', '4d6', '4d8'],
    '3d4': ['1d8', '1d10', '3d4', '3d6', '4d6', '4d8'],
    '2d8': ['1d10', '2d6', '2d8', '3d8', '4d8', '4d10'],
    '2d10': ['2d6', '2d8', '2d10', '3d10', '4d10', '4d12'],
  };

  /// Sequência estendida para passos encadeados acima de +3 ou dados já avançados.
  static const List<String> _trilhaEstendida = [
    '1',
    '1d2',
    '1d3',
    '1d4',
    '1d6',
    '1d8',
    '1d10',
    '1d12',
    '3d6',
    '4d6',
    '4d8',
    '4d10',
    '4d12',
  ];

  /// Aplica [passos] (negativos ou positivos) ao [danoBase] consultando a tabela oficial.
  /// Preserva eventuais sufixos extras (ex.: `'1d8 + 1d6 fogo'` → `'1d10 + 1d6 fogo'`).
  static String aplicarPassos(String danoBase, int passos) {
    final limpo = danoBase.trim();
    if (limpo.isEmpty || passos == 0) return limpo;

    // Separa dado principal de possíveis dados elementais/extras após '+'
    final partes = limpo.split('+');
    final principalRaw = partes.first.trim();
    final sufixo = partes.length > 1
        ? ' + ${partes.skip(1).map((e) => e.trim()).join(' + ')}'
        : '';

    final key = principalRaw.toLowerCase().replaceAll(' ', '');
    final convertido = _consultarTabela(key, passos);
    return '$convertido$sufixo';
  }

  static String _consultarTabela(String key, int passos) {
    final linha = _tabelaLinhas[key];
    if (linha != null) {
      // Índice 2 é 'Normal'; -2..+3 mapeia diretamente para 0..5
      final idx = 2 + passos;
      if (idx >= 0 && idx < linha.length) {
        return linha[idx];
      }
      if (idx < 0) return '1';
      // Passos além de +3: continua a partir do +3 na trilha estendida até 4d12
      final excesso = idx - (linha.length - 1);
      final baseAlto = linha.last;
      return _avancarNaTrilha(baseAlto, excesso);
    }

    // Casos já avançados (3d6, 3d8, 3d10, 4d6, 4d8, 4d10, 4d12, 1d2, 1)
    if (key == '3d8') {
      const trilha8 = ['1d10', '2d6', '2d8', '3d8', '4d8', '4d10', '4d12'];
      final idx = (3 + passos).clamp(0, trilha8.length - 1);
      return trilha8[idx];
    }
    if (key == '3d10') {
      const trilha10 = ['2d6', '2d8', '2d10', '3d10', '4d10', '4d12'];
      final idx = (3 + passos).clamp(0, trilha10.length - 1);
      return trilha10[idx];
    }

    return _avancarNaTrilha(key, passos);
  }

  static String _avancarNaTrilha(String key, int passos) {
    final idx = _trilhaEstendida.indexOf(key);
    if (idx < 0) return key;
    final destino = (idx + passos).clamp(0, _trilhaEstendida.length - 1);
    return _trilhaEstendida[destino];
  }
}
