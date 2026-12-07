import 'dart:math';
import 'arma.dart';

/// Tipos oficiais de munição em Tormenta 20 (Seção 8.2).
enum TipoMunicao {
  flechas,
  virotes,
  pedras,
  balas;

  String get nome => switch (this) {
        TipoMunicao.flechas => 'Flechas',
        TipoMunicao.virotes => 'Virotes',
        TipoMunicao.pedras => 'Pedras',
        TipoMunicao.balas => 'Balas',
      };

  /// Preço de 1 pacote (20 unidades) em Tibares (T$).
  double get precoPacoteTibares => switch (this) {
        TipoMunicao.flechas => 1.0,
        TipoMunicao.virotes => 2.0,
        TipoMunicao.pedras => 0.5,
        TipoMunicao.balas => 20.0,
      };

  int get quantidadePorPacote => 20;
  int get espacosPorPacote => 1;

  static TipoMunicao fromString(String raw) {
    final n = raw.trim().toLowerCase();
    for (final v in TipoMunicao.values) {
      if (v.name == n || v.nome.toLowerCase() == n) return v;
    }
    if (n.contains('virote')) return TipoMunicao.virotes;
    if (n.contains('pedra')) return TipoMunicao.pedras;
    if (n.contains('bala')) return TipoMunicao.balas;
    return TipoMunicao.flechas;
  }
}

/// Resultado da combinação não-cumulativa entre efeitos da arma e da munição (Seção 8.1).
class EfeitosCombinadosArmaMunicao {
  final int bonusAtaqueExtraDaMunicao;
  final int bonusDanoExtraDaMunicao;
  final int bonusMargemExtraDaMunicao;
  final int bonusMultExtraDaMunicao;
  final List<String> danosElementaisExtrasDaMunicao;

  const EfeitosCombinadosArmaMunicao({
    this.bonusAtaqueExtraDaMunicao = 0,
    this.bonusDanoExtraDaMunicao = 0,
    this.bonusMargemExtraDaMunicao = 0,
    this.bonusMultExtraDaMunicao = 0,
    this.danosElementaisExtrasDaMunicao = const [],
  });
}

/// Lote de munições no inventário do personagem (Seção 8).
/// Cada pacote contém 20 unidades e ocupa 1 espaço.
class Municao {
  final String id;
  final TipoMunicao tipo;
  final String? nomeCustomizado;
  final int quantidade;
  final List<String> melhorias;
  final List<String> encantos;

  const Municao({
    required this.id,
    required this.tipo,
    this.nomeCustomizado,
    this.quantidade = 20,
    this.melhorias = const [],
    this.encantos = const [],
  });

  String get nomeExibicao {
    if (nomeCustomizado != null && nomeCustomizado!.trim().isNotEmpty) {
      return nomeCustomizado!.trim();
    }
    final extras = [...melhorias, ...encantos];
    if (extras.isEmpty) return tipo.nome;
    return '${tipo.nome} (${extras.join(', ')})';
  }

  /// Cada pacote de até 20 unidades ocupa 1 espaço no inventário (Seção 8.1).
  int get espacosOcupados => quantidade <= 0 ? 0 : ((quantidade - 1) ~/ 20) + 1;

  /// Acréscimo de preço de melhorias/encantos em pacote de munição = metade do valor de arma (Seção 8.1).
  static double precoMelhoriaMunicao(double precoMelhoriaArma) =>
      precoMelhoriaArma / 2.0;

  Municao copyWith({
    String? id,
    TipoMunicao? tipo,
    String? nomeCustomizado,
    int? quantidade,
    List<String>? melhorias,
    List<String>? encantos,
  }) {
    return Municao(
      id: id ?? this.id,
      tipo: tipo ?? this.tipo,
      nomeCustomizado: nomeCustomizado ?? this.nomeCustomizado,
      quantidade: quantidade ?? this.quantidade,
      melhorias: melhorias ?? this.melhorias,
      encantos: encantos ?? this.encantos,
    );
  }

  /// Combina efeitos de melhorias/encantos da [municao] com a [arma] SEM acumular
  /// efeitos equivalentes (Seção 8.1: prevalece sempre o maior de cada categoria).
  static EfeitosCombinadosArmaMunicao combinarEfeitosComArma(
    Arma arma,
    Municao? municao,
  ) {
    if (municao == null || municao.quantidade <= 0) {
      return const EfeitosCombinadosArmaMunicao();
    }

    int melhAtqArma = arma.melhorias.contains('PUNGENTE')
        ? 2
        : (arma.melhorias.contains('CERTEIRA') ? 1 : 0);
    int melhAtqMun = municao.melhorias.contains('PUNGENTE')
        ? 2
        : (municao.melhorias.contains('CERTEIRA') ? 1 : 0);
    int encAtqArma = arma.encantos.contains('MAGNIFICA')
        ? 4
        : (arma.encantos.contains('FORMIDAVEL') ? 2 : 0);
    int encAtqMun = municao.encantos.contains('MAGNIFICA')
        ? 4
        : (municao.encantos.contains('FORMIDAVEL') ? 2 : 0);

    final int extraAtq = max<int>(0, melhAtqMun - melhAtqArma) +
        max<int>(0, encAtqMun - encAtqArma);

    int melhDanoArma = arma.melhorias.contains('ATROZ')
        ? 2
        : (arma.melhorias.contains('CRUEL') ? 1 : 0);
    int melhDanoMun = municao.melhorias.contains('ATROZ')
        ? 2
        : (municao.melhorias.contains('CRUEL') ? 1 : 0);
    int geloArma = arma.melhorias.contains('MATERIAL_GELO_ETERNO') ? 2 : 0;
    int geloMun = municao.melhorias.contains('MATERIAL_GELO_ETERNO') ? 2 : 0;
    int encDanoArma = encAtqArma; // Formidável +2 / Magnífica +4 também dão dano
    int encDanoMun = encAtqMun;

    final int extraDano = max<int>(0, melhDanoMun - melhDanoArma) +
        max<int>(0, geloMun - geloArma) +
        max<int>(0, encDanoMun - encDanoArma);

    // Margem de ameaça (Precisa +1, Mitral +1) sem acumular mesma melhoria
    int extraMargem = 0;
    if (municao.melhorias.contains('PRECISA') &&
        !arma.melhorias.contains('PRECISA')) {
      extraMargem += 1;
    }
    if (municao.melhorias.contains('MATERIAL_MITRAL') &&
        !arma.melhorias.contains('MATERIAL_MITRAL')) {
      extraMargem += 1;
    }

    // Multiplicador de crítico (Maciça +1) sem acumular
    int extraMult = 0;
    if (municao.melhorias.contains('MACICA') &&
        !arma.melhorias.contains('MACICA')) {
      extraMult += 1;
    }

    // Encantos elementais (só adiciona os que a arma ainda não possui)
    const mapaElem = {
      'FLAMEJANTE': '1d6 fogo',
      'CONGELANTE': '1d6 frio',
      'ELETRICA': '1d6 eletr.',
      'CORROSIVA': '1d6 ácido',
      'SAGRADA': '1d6 luz',
      'PROFANA': '1d6 trevas',
    };
    final extrasElem = <String>[];
    for (final e in mapaElem.entries) {
      if (municao.encantos.contains(e.key) && !arma.encantos.contains(e.key)) {
        extrasElem.add(e.value);
      }
    }

    return EfeitosCombinadosArmaMunicao(
      bonusAtaqueExtraDaMunicao: extraAtq,
      bonusDanoExtraDaMunicao: extraDano,
      bonusMargemExtraDaMunicao: extraMargem,
      bonusMultExtraDaMunicao: extraMult,
      danosElementaisExtrasDaMunicao: List.unmodifiable(extrasElem),
    );
  }

  factory Municao.fromJson(Map<String, dynamic> json) {
    return Municao(
      id: json['id']?.toString() ?? '',
      tipo: TipoMunicao.fromString(json['tipo']?.toString() ?? 'flechas'),
      nomeCustomizado: json['nomeCustomizado']?.toString(),
      quantidade: (json['quantidade'] as num?)?.toInt() ?? 20,
      melhorias: List<String>.from(json['melhorias'] ?? const []),
      encantos: List<String>.from(json['encantos'] ?? const []),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'tipo': tipo.name,
        if (nomeCustomizado != null && nomeCustomizado!.isNotEmpty)
          'nomeCustomizado': nomeCustomizado,
        'quantidade': quantidade,
        if (melhorias.isNotEmpty) 'melhorias': melhorias,
        if (encantos.isNotEmpty) 'encantos': encantos,
      };
}
