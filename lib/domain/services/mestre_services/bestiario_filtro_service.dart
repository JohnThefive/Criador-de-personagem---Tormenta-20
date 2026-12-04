import '../../entities/combate/monstro.dart';

/// Critérios de ordenação disponíveis no bestiário do Mestre.
enum OrdenacaoBestiario {
  nomeAZ('Nome (A-Z)'),
  nomeZA('Nome (Z-A)'),
  ndCrescente('ND (crescente)'),
  ndDecrescente('ND (decrescente)');

  final String rotulo;
  const OrdenacaoBestiario(this.rotulo);
}

/// Modalidade do filtro por Nível de Desafio (ND).
enum ModoFiltroNd {
  desativado,
  fixo,
  faixa,
}

/// Estado imutável do filtro por ND (valor fixo ou faixa numérica).
class FiltroNdBestiario {
  final ModoFiltroNd modo;
  final String? valorFixo;
  final String faixaMin;
  final String faixaMax;

  const FiltroNdBestiario({
    this.modo = ModoFiltroNd.desativado,
    this.valorFixo,
    this.faixaMin = '0',
    this.faixaMax = 'S+',
  });

  static const FiltroNdBestiario vazio = FiltroNdBestiario();

  bool get ativo =>
      (modo == ModoFiltroNd.fixo && valorFixo != null && valorFixo!.isNotEmpty) ||
      modo == ModoFiltroNd.faixa;

  /// Texto compacto para exibição em chip de filtro ativo.
  String get descricaoCurta {
    if (modo == ModoFiltroNd.fixo && valorFixo != null) {
      return 'ND $valorFixo';
    }
    if (modo == ModoFiltroNd.faixa) {
      return 'ND $faixaMin até $faixaMax';
    }
    return '';
  }

  /// Verifica se o [nd] textual atende ao filtro usando a escala numérica unificada.
  bool corresponde(String nd) {
    if (!ativo) return true;
    final valor = AmeacaResumo.parseNdNumerico(nd);
    if (modo == ModoFiltroNd.fixo && valorFixo != null) {
      return valor == AmeacaResumo.parseNdNumerico(valorFixo!);
    }
    if (modo == ModoFiltroNd.faixa) {
      final min = AmeacaResumo.parseNdNumerico(faixaMin);
      final max = AmeacaResumo.parseNdNumerico(faixaMax);
      final limiteInf = min <= max ? min : max;
      final limiteSup = min <= max ? max : min;
      return valor >= limiteInf && valor <= limiteSup;
    }
    return true;
  }
}

/// Serviço puro de filtragem por ND e ordenação para o bestiário do Tormenta 20.
class BestiarioFiltroService {
  const BestiarioFiltroService._();

  /// Escala ordenada de NDs oficiais do Tormenta 20 (incluindo fracionários e especiais).
  /// Usada tanto no Dropdown (valor fixo) quanto nos degraus discretos do RangeSlider.
  static const List<String> escalaNdRotulos = [
    '0',
    '1/4',
    '1/2',
    '1',
    '2',
    '3',
    '4',
    '5',
    '6',
    '7',
    '8',
    '9',
    '10',
    '11',
    '12',
    '13',
    '14',
    '15',
    '16',
    '17',
    '18',
    '19',
    '20',
    '21',
    '22',
    'S',
    'S+',
  ];

  /// Retorna o índice na [escalaNdRotulos] mais próximo para um ND textual.
  static int indiceNaEscala(String nd) {
    final alvo = AmeacaResumo.parseNdNumerico(nd);
    for (int i = 0; i < escalaNdRotulos.length; i++) {
      if (AmeacaResumo.parseNdNumerico(escalaNdRotulos[i]) == alvo) {
        return i;
      }
    }
    return 0;
  }

  /// Aplica filtro por ND e ordenação sobre [itens], retornando uma nova lista ordenada.
  static List<AmeacaResumo> aplicar({
    required List<AmeacaResumo> itens,
    FiltroNdBestiario filtroNd = FiltroNdBestiario.vazio,
    OrdenacaoBestiario ordenacao = OrdenacaoBestiario.nomeAZ,
  }) {
    final filtrados = filtroNd.ativo
        ? itens.where((r) => filtroNd.corresponde(r.nd)).toList()
        : List<AmeacaResumo>.from(itens);

    int compararNome(AmeacaResumo a, AmeacaResumo b) =>
        a.nome.toLowerCase().compareTo(b.nome.toLowerCase());

    filtrados.sort((a, b) {
      switch (ordenacao) {
        case OrdenacaoBestiario.nomeAZ:
          return compararNome(a, b);
        case OrdenacaoBestiario.nomeZA:
          return compararNome(b, a);
        case OrdenacaoBestiario.ndCrescente:
          final cmp = a.ndNumerico.compareTo(b.ndNumerico);
          return cmp != 0 ? cmp : compararNome(a, b);
        case OrdenacaoBestiario.ndDecrescente:
          final cmp = b.ndNumerico.compareTo(a.ndNumerico);
          return cmp != 0 ? cmp : compararNome(a, b);
      }
    });

    return filtrados;
  }
}
