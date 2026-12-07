import 'poder.dart';

/// Opções de canalização de energia permitidas pela divindade.
enum CanalizacaoOpcao { apenasPositiva, apenasNegativa, qualquer }

/// Tipo de energia que pode ser canalizada pelo devoto.
enum TipoEnergia { positiva, negativa, qualquer }

/// Entidade imutável que representa uma divindade do Panteão de Tormenta 20.
class Divindade {
  final String id;
  final String nome;
  final String titulo; // Ex: "O Deus da Justiça", "A Deusa da Ambição"
  final String crencasObjetivos;
  final String simboloSagrado;
  final CanalizacaoOpcao canalizacaoPermitida;
  final String armaPreferidaId;
  final List<String> obrigacoesERestricoes;
  final List<String>
  classesPermitidas; // Vazio = todas; ou IDs de classes com restrição específica
  final List<String> poderesConcedidosIds;
  final List<Poder> poderesConcedidos;

  const Divindade({
    required this.id,
    required this.nome,
    required this.titulo,
    required this.crencasObjetivos,
    required this.simboloSagrado,
    required this.canalizacaoPermitida,
    required this.armaPreferidaId,
    this.obrigacoesERestricoes = const [],
    this.classesPermitidas = const [],
    this.poderesConcedidosIds = const [],
    this.poderesConcedidos = const [],
  });

  // Getters para compatibilidade reversa com códigos anteriores
  String get descricao => crencasObjetivos;
  String get armaPreferida => armaPreferidaId;
  String get textoObrigacoesERestricoes => obrigacoesERestricoes.join('\n\n');

  /// Indica opções oficiais alternativas que não concedem Poderes Concedidos
  /// (Paladino "Seguir o Bem" e Clérigo "Cultuar o Panteão").
  bool get ehDevocaoSemPoderConcedido =>
      id == 'o_bem' || id == 'o-bem' || id == 'panteao';

  /// Opção oficial de Paladino (T20 JdA): seguir o Bem sem cultuar um deus específico.
  static const Divindade seguirOBem = Divindade(
    id: 'o_bem',
    nome: 'O Bem',
    titulo: 'Caminho do Herói (Sem Divindade Específica)',
    crencasObjetivos:
        'Em vez de cultuar uma divindade específica, o paladino dedica sua vida aos ideais do Bem, protegendo inocentes e combatendo a tirania em Arton.',
    simboloSagrado: '',
    canalizacaoPermitida: CanalizacaoOpcao.apenasPositiva,
    armaPreferidaId: '',
    obrigacoesERestricoes: [
      'Você não recebe Poderes Concedidos de divindade, mas possui todas as habilidades da classe Paladino (incluindo Abençoado e Código do Herói).',
    ],
    classesPermitidas: ['paladino'],
  );

  /// Opção oficial de Clérigo (T20 JdA): cultuar o Panteão como um todo.
  static const Divindade panteao = Divindade(
    id: 'panteao',
    nome: 'O Panteão',
    titulo: 'Os Vinte Deuses de Arton',
    crencasObjetivos:
        'Como alternativa, você cultua o Panteão como um todo, servindo ao equilíbrio e à vontade coletiva dos vinte deuses maiores de Arton.',
    simboloSagrado: 'Símbolo sagrado representando os vinte deuses do Panteão.',
    canalizacaoPermitida: CanalizacaoOpcao.qualquer,
    armaPreferidaId: 'Maça',
    obrigacoesERestricoes: [
      'Não recebe nenhum Poder Concedido, mas sua única obrigação e restrição é não usar armas cortantes ou perfurantes (porque derramam sangue, algo que clérigos do Panteão consideram proibido).',
      'Sua arma preferida é a maça e você pode canalizar energia positiva ou negativa à sua escolha (uma vez feita, essa escolha não pode ser mudada).',
    ],
    classesPermitidas: ['clerigo'],
  );

  TipoEnergia get energiaCanalizada {
    switch (canalizacaoPermitida) {
      case CanalizacaoOpcao.apenasPositiva:
        return TipoEnergia.positiva;
      case CanalizacaoOpcao.apenasNegativa:
        return TipoEnergia.negativa;
      case CanalizacaoOpcao.qualquer:
        return TipoEnergia.qualquer;
    }
  }

  factory Divindade.fromJson(
    Map<String, dynamic> json, {
    Map<String, Poder>? catalogoPoderes,
  }) {
    CanalizacaoOpcao parseCanalizacao(dynamic valor) {
      final str = valor?.toString().trim().toLowerCase() ?? '';
      if (str == 'apenasnegativa' || str == 'negativa') {
        return CanalizacaoOpcao.apenasNegativa;
      }
      if (str == 'qualquer') {
        return CanalizacaoOpcao.qualquer;
      }
      return CanalizacaoOpcao.apenasPositiva;
    }

    final List<Poder> poderesList = [];
    if (json['poderesConcedidos'] is List) {
      poderesList.addAll(
        (json['poderesConcedidos'] as List<dynamic>)
            .map((p) => Poder.fromJson(Map<String, dynamic>.from(p as Map))),
      );
    }

    final List<String> poderesIds = List<String>.from(
      json['poderesConcedidosIds'] ?? const [],
    );
    if (poderesIds.isEmpty && poderesList.isNotEmpty) {
      poderesIds.addAll(poderesList.map((p) => p.key));
    }

    if (poderesList.isEmpty && catalogoPoderes != null && poderesIds.isNotEmpty) {
      for (final id in poderesIds) {
        final idNorm = id.trim().toLowerCase();
        final poder = catalogoPoderes[idNorm] ??
            catalogoPoderes[idNorm.replaceAll('-', '_')] ??
            catalogoPoderes[idNorm.replaceAll('_', '-')];
        if (poder != null) {
          poderesList.add(poder);
        } else {
          final nomeFormatado = id
              .split('_')
              .map((w) => w.isNotEmpty ? '${w[0].toUpperCase()}${w.substring(1)}' : '')
              .join(' ');
          poderesList.add(
            Poder(
              key: id,
              nome: nomeFormatado,
              descricao: 'Poder concedido divino de Tormenta 20.',
            ),
          );
        }
      }
    }

    return Divindade(
      id: json['id']?.toString() ?? '',
      nome: json['nome']?.toString() ?? '',
      titulo: json['titulo']?.toString() ?? '',
      crencasObjetivos:
          (json['crencasObjetivos'] ?? json['descricao'])?.toString() ?? '',
      simboloSagrado: json['simboloSagrado']?.toString() ?? '',
      canalizacaoPermitida: parseCanalizacao(json['canalizacaoPermitida']),
      armaPreferidaId:
          (json['armaPreferidaId'] ?? json['armaPreferida'])?.toString() ?? '',
      obrigacoesERestricoes: List<String>.from(
        json['obrigacoesERestricoes'] ?? const [],
      ),
      classesPermitidas: List<String>.from(
        json['classesPermitidas'] ?? const [],
      ),
      poderesConcedidosIds: poderesIds,
      poderesConcedidos: poderesList,
    );
  }

  Map<String, dynamic> toJson() {
    String canalizacaoString() {
      switch (canalizacaoPermitida) {
        case CanalizacaoOpcao.apenasPositiva:
          return 'apenasPositiva';
        case CanalizacaoOpcao.apenasNegativa:
          return 'apenasNegativa';
        case CanalizacaoOpcao.qualquer:
          return 'qualquer';
      }
    }

    return {
      'id': id,
      'nome': nome,
      'titulo': titulo,
      'crencasObjetivos': crencasObjetivos,
      'simboloSagrado': simboloSagrado,
      'canalizacaoPermitida': canalizacaoString(),
      'armaPreferidaId': armaPreferidaId,
      'obrigacoesERestricoes': obrigacoesERestricoes,
      'classesPermitidas': classesPermitidas,
      'poderesConcedidosIds': poderesConcedidosIds,
      'poderesConcedidos': poderesConcedidos
          .map((p) => {'key': p.key, 'nome': p.nome, 'descricao': p.descricao})
          .toList(),
    };
  }

  Divindade copyWith({
    String? id,
    String? nome,
    String? titulo,
    String? crencasObjetivos,
    String? simboloSagrado,
    CanalizacaoOpcao? canalizacaoPermitida,
    String? armaPreferidaId,
    List<String>? obrigacoesERestricoes,
    List<String>? classesPermitidas,
    List<String>? poderesConcedidosIds,
    List<Poder>? poderesConcedidos,
  }) {
    return Divindade(
      id: id ?? this.id,
      nome: nome ?? this.nome,
      titulo: titulo ?? this.titulo,
      crencasObjetivos: crencasObjetivos ?? this.crencasObjetivos,
      simboloSagrado: simboloSagrado ?? this.simboloSagrado,
      canalizacaoPermitida: canalizacaoPermitida ?? this.canalizacaoPermitida,
      armaPreferidaId: armaPreferidaId ?? this.armaPreferidaId,
      obrigacoesERestricoes:
          obrigacoesERestricoes ?? this.obrigacoesERestricoes,
      classesPermitidas: classesPermitidas ?? this.classesPermitidas,
      poderesConcedidosIds: poderesConcedidosIds ?? this.poderesConcedidosIds,
      poderesConcedidos: poderesConcedidos ?? this.poderesConcedidos,
    );
  }
}
