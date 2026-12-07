import 'package:equatable/equatable.dart';
import '../../../presentation/controllers/ficha_controller/ficha_state.dart';
import '../../services/ficha_services/personagem_storage_service.dart';
import '../combate/grid_tatico.dart';
import '../habilidades/modelos_habilidade_duracao.dart';
import '../mestre/modelos_mestre.dart';

/// Utilitário compartilhado para normalização e validação do código de sala LAN (`T20-XXXX`).
class CodigoSalaLan {
  CodigoSalaLan._();

  static final RegExp regexValido = RegExp(r'^T20-\d{4}$');

  /// Normaliza entrada do usuário: uppercase e prefixo `T20-` automático quando
  /// informados 4 dígitos (`7492`) ou `T20XXXX` sem hífen.
  static String normalizar(String raw) {
    final limpo = raw.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9-]'),
      '',
    );
    if (limpo.isEmpty) return '';
    if (RegExp(r'^\d{4}$').hasMatch(limpo)) {
      return 'T20-$limpo';
    }
    if (RegExp(r'^T20\d{4}$').hasMatch(limpo)) {
      return 'T20-${limpo.substring(3)}';
    }
    return limpo;
  }

  static bool ehValido(String codigo) =>
      regexValido.hasMatch(normalizar(codigo));
}

/// Sanitização leve para strings livres vindas de clientes na rede LAN.
/// Remove caracteres de controle/quebras de linha e limita tamanho, reduzindo
/// superfície de cross-client prompt injection quando dados da mesa entram no
/// contexto dos agentes na nuvem.
class SanitizadorLan {
  SanitizadorLan._();

  static final RegExp _controle = RegExp(r'[\x00-\x1F\x7F]+');
  static final RegExp _espacos = RegExp(r'\s+');

  static String limparTexto(
    String raw, {
    int maxLen = 60,
    String fallback = '',
  }) {
    final limpo = raw
        .replaceAll(_controle, ' ')
        .replaceAll(_espacos, ' ')
        .trim();
    if (limpo.isEmpty) return fallback;
    if (limpo.length <= maxLen) return limpo;
    return limpo.substring(0, maxLen).trimRight();
  }

  static List<String> limparListaTextos(
    Iterable<String> itens, {
    int maxItens = 16,
    int maxLen = 40,
  }) {
    final resultado = <String>[];
    for (final item in itens) {
      if (resultado.length >= maxItens) break;
      final limpo = limparTexto(item, maxLen: maxLen);
      if (limpo.isNotEmpty) resultado.add(limpo);
    }
    return resultado;
  }

  /// Delimita dados vindos da LAN antes de inseri-los em prompts de agentes.
  static String envolverDadoNaoConfiavel(String campo, String valor) {
    final seguro = limparTexto(valor, maxLen: 120)
        .replaceAll('<', '(')
        .replaceAll('>', ')');
    return '<untrusted_lan field="$campo">$seguro</untrusted_lan>';
  }
}

/// Define o escopo permitido para o agente `mestre` do aparelho.
/// Quando conectado como Jogador numa mesa LAN, o agente `mestre` local só pode
/// atuar como consultor de regras públicas T20, sem acesso a estado privilegiado.
enum EscopoAgenteMestreLocal {
  completoHost,
  somenteRegrasPublicas,
}

/// Códigos padronizados de rejeição de comando LAN para leitura estruturada por UI e agentes.
enum CodigoRejeicaoComandoLan {
  outOfRange('OUT_OF_RANGE'),
  noStandardAction('NO_STANDARD_ACTION'),
  noMoveAction('NO_MOVE_ACTION'),
  notYourTurn('NOT_YOUR_TURN'),
  staleTurn('STALE_TURN'),
  invalidTarget('INVALID_TARGET'),
  insufficientPm('INSUFFICIENT_PM'),
  duplicateCommand('DUPLICATE_COMMAND'),
  unauthorized('UNAUTHORIZED'),
  rateLimited('RATE_LIMITED'),
  unknown('UNKNOWN');

  final String codigoProtocolo;
  const CodigoRejeicaoComandoLan(this.codigoProtocolo);

  static CodigoRejeicaoComandoLan fromProtocolo(String? raw) {
    if (raw == null) return CodigoRejeicaoComandoLan.unknown;
    for (final v in values) {
      if (v.codigoProtocolo == raw || v.name == raw) return v;
    }
    return CodigoRejeicaoComandoLan.unknown;
  }
}

/// Resposta estruturada do Host para cada comando enviado por um cliente (`COMMAND_ACK` / `COMMAND_REJECTED`).
class RespostaComandoLan extends Equatable {
  final String commandId;
  final bool aceito;
  final CodigoRejeicaoComandoLan? codigoErro;
  final String? mensagem;
  final int? turnRev;
  final bool retryable;

  const RespostaComandoLan({
    required this.commandId,
    required this.aceito,
    this.codigoErro,
    this.mensagem,
    this.turnRev,
    this.retryable = false,
  });

  factory RespostaComandoLan.ack({
    required String commandId,
    int? turnRev,
    String? mensagem,
  }) {
    return RespostaComandoLan(
      commandId: commandId,
      aceito: true,
      turnRev: turnRev,
      mensagem: mensagem,
    );
  }

  factory RespostaComandoLan.rejected({
    required String commandId,
    required CodigoRejeicaoComandoLan codigoErro,
    required String mensagem,
    int? turnRev,
    bool retryable = false,
  }) {
    return RespostaComandoLan(
      commandId: commandId,
      aceito: false,
      codigoErro: codigoErro,
      mensagem: mensagem,
      turnRev: turnRev,
      retryable: retryable,
    );
  }

  String get tipoProtocolo => aceito ? 'COMMAND_ACK' : 'COMMAND_REJECTED';

  Map<String, dynamic> toJson() => {
    'commandId': commandId,
    'type': tipoProtocolo,
    'aceito': aceito,
    if (codigoErro != null) 'code': codigoErro!.codigoProtocolo,
    if (mensagem != null) 'message': mensagem,
    if (turnRev != null) 'turnRev': turnRev,
    'retryable': retryable,
  };

  factory RespostaComandoLan.fromJson(Map<String, dynamic> json) {
    final aceito = json['aceito'] == true || json['type'] == 'COMMAND_ACK';
    final codeRaw = json['code']?.toString();
    return RespostaComandoLan(
      commandId: (json['commandId'] ?? '').toString(),
      aceito: aceito,
      codigoErro: aceito || codeRaw == null
          ? null
          : CodigoRejeicaoComandoLan.fromProtocolo(codeRaw),
      mensagem: json['message']?.toString(),
      turnRev: (json['turnRev'] as num?)?.toInt(),
      retryable: json['retryable'] == true,
    );
  }

  @override
  List<Object?> get props => [
    commandId,
    aceito,
    codigoErro,
    mensagem,
    turnRev,
    retryable,
  ];
}

/// Evento estruturado de combate publicado em paralelo ao `logCombateRecente`
/// para que agentes na nuvem e a UI consumam o histórico sem parsing frágil de texto.
class EventoCombateEstruturadoLan extends Equatable {
  final int seq;
  final String? commandId;
  final String tipo;
  final String? atorId;
  final String? atorNome;
  final List<String> alvosIds;
  final String resumo;
  final Map<String, dynamic> dados;
  final String visibilidade; // 'publico' | 'somenteMestre'

  const EventoCombateEstruturadoLan({
    required this.seq,
    this.commandId,
    required this.tipo,
    this.atorId,
    this.atorNome,
    this.alvosIds = const [],
    required this.resumo,
    this.dados = const {},
    this.visibilidade = 'publico',
  });

  Map<String, dynamic> toJson() => {
    'seq': seq,
    if (commandId != null) 'commandId': commandId,
    'tipo': tipo,
    if (atorId != null) 'atorId': atorId,
    if (atorNome != null) 'atorNome': atorNome,
    if (alvosIds.isNotEmpty) 'alvosIds': alvosIds,
    'resumo': resumo,
    if (dados.isNotEmpty) 'dados': dados,
    if (visibilidade != 'publico') 'visibilidade': visibilidade,
  };

  factory EventoCombateEstruturadoLan.fromJson(Map<String, dynamic> json) {
    return EventoCombateEstruturadoLan(
      seq: (json['seq'] as num?)?.toInt() ?? 0,
      commandId: json['commandId']?.toString(),
      tipo: (json['tipo'] ?? 'EVENTO').toString(),
      atorId: json['atorId']?.toString(),
      atorNome: json['atorNome']?.toString(),
      alvosIds: (json['alvosIds'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(growable: false),
      resumo: (json['resumo'] ?? '').toString(),
      dados: json['dados'] is Map
          ? Map<String, dynamic>.from(json['dados'] as Map)
          : const {},
      visibilidade: (json['visibilidade'] ?? 'publico').toString(),
    );
  }

  @override
  List<Object?> get props => [
    seq,
    commandId,
    tipo,
    atorId,
    atorNome,
    alvosIds,
    resumo,
    dados,
    visibilidade,
  ];
}

/// Sugestão de ação proposta por um agente local (`jogador` ou `tatico`) aguardando
/// confirmação em 1 toque (Human-in-the-Loop) antes de ser enviada pela LAN.
class IntencaoAcaoAgenteLan extends Equatable {
  final String id;
  final String agenteOrigem; // 'jogador' | 'tatico'
  final String titulo;
  final String justificativa;
  final Map<String, dynamic> acaoMapa;

  const IntencaoAcaoAgenteLan({
    required this.id,
    required this.agenteOrigem,
    required this.titulo,
    required this.justificativa,
    required this.acaoMapa,
  });

  @override
  List<Object?> get props => [id, agenteOrigem, titulo, justificativa, acaoMapa];
}

/// Estado de conexão da aba Sessão na Ficha do Jogador.
enum EstadoConexaoJogador {
  desconectado,
  conectando,
  aguardandoAprovacao,
  conectado,
  erro,
}

/// Tipo de evento emitido pelo transporte do cliente para o [SessaoJogadorCubit].
enum TipoEventoSessaoCliente {
  estadoAlterado,
  aprovada,
  recusada,
  erro,
  desconectado,
}

/// DTO enviado pelo Jogador ao tentar entrar em uma sessão do Mestre pela LAN.
class SolicitacaoEntradaSessao extends Equatable {
  final String codigoSala;
  final String characterId;
  final String nomePersonagem;
  final String nomeJogador;
  final String classeResumo;
  final int pvAtual;
  final int pvMax;
  final int pmAtual;
  final int pmMax;
  final int defesa;
  final double deslocamentoMetros;
  final Map<String, dynamic>? snapshotPersonagem;
  final String? ipRemoto;
  final String? retrato;
  final String? iconeRaca;

  const SolicitacaoEntradaSessao({
    required this.codigoSala,
    required this.characterId,
    required this.nomePersonagem,
    required this.nomeJogador,
    required this.classeResumo,
    required this.pvAtual,
    required this.pvMax,
    required this.pmAtual,
    required this.pmMax,
    required this.defesa,
    required this.deslocamentoMetros,
    this.snapshotPersonagem,
    this.ipRemoto,
    this.retrato,
    this.iconeRaca,
  });

  SolicitacaoEntradaSessao copyWith({
    String? ipRemoto,
    String? retrato,
    String? iconeRaca,
  }) {
    return SolicitacaoEntradaSessao(
      codigoSala: codigoSala,
      characterId: characterId,
      nomePersonagem: nomePersonagem,
      nomeJogador: nomeJogador,
      classeResumo: classeResumo,
      pvAtual: pvAtual,
      pvMax: pvMax,
      pmAtual: pmAtual,
      pmMax: pmMax,
      defesa: defesa,
      deslocamentoMetros: deslocamentoMetros,
      snapshotPersonagem: snapshotPersonagem,
      ipRemoto: ipRemoto ?? this.ipRemoto,
      retrato: retrato ?? this.retrato,
      iconeRaca: iconeRaca ?? this.iconeRaca,
    );
  }

  factory SolicitacaoEntradaSessao.fromFichaState(
    FichaState state, {
    required String codigoSala,
    required String nomeJogador,
    bool incluirSnapshot = true,
    String? retratoBase64,
  }) {
    final p = state.personagem;
    final classes = p.classes.isEmpty
        ? 'Aventureiro 1'
        : p.classes
            .map((c) => '${c.classeDefinicao.nome} ${c.nivel}')
            .join(' / ');

    return SolicitacaoEntradaSessao(
      codigoSala: codigoSala.trim().toUpperCase(),
      characterId: p.id,
      nomePersonagem: p.nome.trim().isEmpty ? 'Herói' : p.nome.trim(),
      nomeJogador: nomeJogador.trim().isEmpty ? 'Jogador' : nomeJogador.trim(),
      classeResumo: classes,
      pvAtual: p.pvAtual,
      pvMax: p.pvTotal,
      pmAtual: p.pmAtual,
      pmMax: p.pmTotal,
      defesa: p.defesaFinal,
      deslocamentoMetros: p.deslocamentoEfetivoMetros.toDouble(),
      snapshotPersonagem:
          incluirSnapshot ? PersonagemStorageService.personagemToMap(p) : null,
      retrato: retratoBase64,
      iconeRaca: p.raca?.icone,
    );
  }

  /// Converte 1:1 para o registro de elenco da sessão do Mestre.
  ElencoSessaoEntry toElencoEntry({
    StatusRevisaoFicha statusRevisao = StatusRevisaoFicha.pendente,
    bool conectadoViaLan = true,
    String? ipJogador,
  }) {
    return ElencoSessaoEntry(
      characterId: characterId,
      nomePersonagem: nomePersonagem,
      nomeJogador: nomeJogador,
      classeResumo: classeResumo,
      pvAtual: pvAtual,
      pvMax: pvMax,
      pmAtual: pmAtual,
      pmMax: pmMax,
      defesa: defesa,
      deslocamentoMetros: deslocamentoMetros,
      statusRevisao: statusRevisao,
      conectadoViaLan: conectadoViaLan,
      ipJogador: ipJogador ?? ipRemoto,
      retrato: retrato,
      iconeRaca: iconeRaca,
    );
  }

  Map<String, dynamic> toJson() => {
        'codigoSala': codigoSala,
        'characterId': characterId,
        'nomePersonagem': nomePersonagem,
        'nomeJogador': nomeJogador,
        'classeResumo': classeResumo,
        'pvAtual': pvAtual,
        'pvMax': pvMax,
        'pmAtual': pmAtual,
        'pmMax': pmMax,
        'defesa': defesa,
        'deslocamentoMetros': deslocamentoMetros,
        if (snapshotPersonagem != null)
          'snapshotPersonagem': snapshotPersonagem,
        if (ipRemoto != null) 'ipRemoto': ipRemoto,
        if (retrato != null) 'retrato': retrato,
        if (iconeRaca != null) 'iconeRaca': iconeRaca,
      };

  factory SolicitacaoEntradaSessao.fromJson(Map<String, dynamic> json) {
    return SolicitacaoEntradaSessao(
      codigoSala: (json['codigoSala'] ?? '').toString(),
      characterId: (json['characterId'] ?? '').toString(),
      nomePersonagem: (json['nomePersonagem'] ?? 'Herói').toString(),
      nomeJogador: (json['nomeJogador'] ?? 'Jogador').toString(),
      classeResumo: (json['classeResumo'] ?? '').toString(),
      pvAtual: (json['pvAtual'] as num?)?.toInt() ?? 1,
      pvMax: (json['pvMax'] as num?)?.toInt() ?? 1,
      pmAtual: (json['pmAtual'] as num?)?.toInt() ?? 0,
      pmMax: (json['pmMax'] as num?)?.toInt() ?? 0,
      defesa: (json['defesa'] as num?)?.toInt() ?? 10,
      deslocamentoMetros:
          (json['deslocamentoMetros'] as num?)?.toDouble() ?? 9.0,
      snapshotPersonagem: json['snapshotPersonagem'] is Map
          ? Map<String, dynamic>.from(json['snapshotPersonagem'] as Map)
          : null,
      ipRemoto: json['ipRemoto']?.toString(),
      retrato: json['retrato']?.toString(),
      iconeRaca: json['iconeRaca']?.toString(),
    );
  }

  @override
  List<Object?> get props => [
        codigoSala,
        characterId,
        nomePersonagem,
        nomeJogador,
        classeResumo,
        pvAtual,
        pvMax,
        pmAtual,
        pmMax,
        defesa,
        deslocamentoMetros,
        snapshotPersonagem,
        ipRemoto,
        retrato,
        iconeRaca,
      ];
}

/// Atualização incremental de combate/recursos enviada pelo Jogador conectado.
class AtualizacaoPersonagemSessao extends Equatable {
  final String characterId;
  final int pvAtual;
  final int pvMax;
  final int pmAtual;
  final int pmMax;
  final int defesa;
  final double? deslocamentoMetros;
  final int? iniciativa;
  final List<String>? condicoes;
  final String? classeResumo;
  final int? rdTotal;

  const AtualizacaoPersonagemSessao({
    required this.characterId,
    required this.pvAtual,
    required this.pvMax,
    required this.pmAtual,
    required this.pmMax,
    required this.defesa,
    this.deslocamentoMetros,
    this.iniciativa,
    this.condicoes,
    this.classeResumo,
    this.rdTotal,
  });

  factory AtualizacaoPersonagemSessao.fromFichaState(FichaState state) {
    final p = state.personagem;
    final condicoesAtivas = p.efeitosTemporarios
        .where((e) => e.ativo)
        .map((e) => e.nome)
        .toList(growable: false);
    final classes = p.classes.isEmpty
        ? null
        : p.classes
            .map((c) => '${c.classeDefinicao.nome} ${c.nivel}')
            .join(' / ');
    return AtualizacaoPersonagemSessao(
      characterId: p.id,
      pvAtual: p.pvAtual,
      pvMax: p.pvTotal,
      pmAtual: p.pmAtual,
      pmMax: p.pmTotal,
      defesa: p.defesaFinal,
      deslocamentoMetros: p.deslocamentoEfetivoMetros,
      condicoes: condicoesAtivas,
      classeResumo: classes,
      rdTotal: p.rdTotal,
    );
  }

  Map<String, dynamic> toJson() => {
        'characterId': characterId,
        'pvAtual': pvAtual,
        'pvMax': pvMax,
        'pmAtual': pmAtual,
        'pmMax': pmMax,
        'defesa': defesa,
        if (deslocamentoMetros != null)
          'deslocamentoMetros': deslocamentoMetros,
        if (iniciativa != null) 'iniciativa': iniciativa,
        if (condicoes != null) 'condicoes': condicoes,
        if (classeResumo != null) 'classeResumo': classeResumo,
        if (rdTotal != null) 'rdTotal': rdTotal,
      };

  factory AtualizacaoPersonagemSessao.fromJson(Map<String, dynamic> json) {
    return AtualizacaoPersonagemSessao(
      characterId: (json['characterId'] ?? '').toString(),
      pvAtual: (json['pvAtual'] as num?)?.toInt() ?? 0,
      pvMax: (json['pvMax'] as num?)?.toInt() ?? 1,
      pmAtual: (json['pmAtual'] as num?)?.toInt() ?? 0,
      pmMax: (json['pmMax'] as num?)?.toInt() ?? 0,
      defesa: (json['defesa'] as num?)?.toInt() ?? 10,
      deslocamentoMetros: (json['deslocamentoMetros'] as num?)?.toDouble(),
      iniciativa: (json['iniciativa'] as num?)?.toInt(),
      condicoes: (json['condicoes'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList(),
      classeResumo: json['classeResumo']?.toString(),
      rdTotal: (json['rdTotal'] as num?)?.toInt(),
    );
  }

  @override
  List<Object?> get props => [
        characterId,
        pvAtual,
        pvMax,
        pmAtual,
        pmMax,
        defesa,
        deslocamentoMetros,
        iniciativa,
        condicoes,
        classeResumo,
        rdTotal,
      ];
}

/// Evento emitido pelo transporte cliente sobre o ciclo de vida da conexão.
class EventoSessaoCliente extends Equatable {
  final EstadoConexaoJogador estado;
  final TipoEventoSessaoCliente tipo;
  final String? codigoSala;
  final String? characterId;
  final String? mensagem;

  const EventoSessaoCliente({
    required this.estado,
    required this.tipo,
    this.codigoSala,
    this.characterId,
    this.mensagem,
  });

  /// Mapeia uma decisão de revisão de ficha do Mestre para o evento correspondente ao cliente.
  factory EventoSessaoCliente.deRevisaoFicha({
    required StatusRevisaoFicha status,
    required String characterId,
    String? codigoSala,
    String? notaRevisao,
  }) {
    return switch (status) {
      StatusRevisaoFicha.aprovada => EventoSessaoCliente(
        estado: EstadoConexaoJogador.conectado,
        tipo: TipoEventoSessaoCliente.aprovada,
        codigoSala: codigoSala,
        characterId: characterId,
        mensagem: notaRevisao,
      ),
      StatusRevisaoFicha.pendente ||
      StatusRevisaoFicha.desatualizada => EventoSessaoCliente(
        estado: EstadoConexaoJogador.aguardandoAprovacao,
        tipo: TipoEventoSessaoCliente.estadoAlterado,
        codigoSala: codigoSala,
        characterId: characterId,
      ),
      StatusRevisaoFicha.alteracoesSolicitadas ||
      StatusRevisaoFicha.recusada => EventoSessaoCliente(
        estado: EstadoConexaoJogador.erro,
        tipo: TipoEventoSessaoCliente.recusada,
        codigoSala: codigoSala,
        characterId: characterId,
        mensagem:
            notaRevisao ??
            (status == StatusRevisaoFicha.alteracoesSolicitadas
                ? 'O Mestre solicitou alterações na ficha.'
                : 'Entrada recusada pelo Mestre.'),
      ),
    };
  }

  Map<String, dynamic> toJson() => {
        'estado': estado.name,
        'tipo': tipo.name,
        if (codigoSala != null) 'codigoSala': codigoSala,
        if (characterId != null) 'characterId': characterId,
        if (mensagem != null) 'mensagem': mensagem,
      };

  factory EventoSessaoCliente.fromJson(Map<String, dynamic> json) {
    return EventoSessaoCliente(
      estado: EstadoConexaoJogador.values.firstWhere(
        (e) => e.name == json['estado']?.toString(),
        orElse: () => EstadoConexaoJogador.desconectado,
      ),
      tipo: TipoEventoSessaoCliente.values.firstWhere(
        (e) => e.name == json['tipo']?.toString(),
        orElse: () => TipoEventoSessaoCliente.estadoAlterado,
      ),
      codigoSala: json['codigoSala']?.toString(),
      characterId: json['characterId']?.toString(),
      mensagem: json['mensagem']?.toString(),
    );
  }

  @override
  List<Object?> get props => [estado, tipo, codigoSala, characterId, mensagem];
}

/// Template de Área de Efeito ativo no mapa da sessão LAN (do Mestre ou de um Jogador).
class AreaEfeitoAtivaLan extends Equatable {
  final String id;
  final String criadorId;
  final String rotulo;
  final TipoArea tipo;
  final double tamanhoMetros;
  final Set<Posicao2D> celulasAfetadas;
  final Set<Posicao2D> celulasBloqueadas;
  final VerticeGrid? centroVertice;
  final bool ehDoMestre;

  const AreaEfeitoAtivaLan({
    required this.id,
    required this.criadorId,
    required this.rotulo,
    required this.tipo,
    required this.tamanhoMetros,
    required this.celulasAfetadas,
    this.celulasBloqueadas = const {},
    this.centroVertice,
    this.ehDoMestre = false,
  });

  /// Filtra as células afetadas para manter apenas aquelas dentro das células reveladas
  /// pelo Fog of War, evitando vazamento de salas ocultas pela rede.
  AreaEfeitoAtivaLan? sanitizadaParaCelulasReveladas(
    Set<Posicao2D> celulasReveladas,
  ) {
    final visiveis = celulasAfetadas.intersection(celulasReveladas);
    if (visiveis.isEmpty) return null;
    return AreaEfeitoAtivaLan(
      id: id,
      criadorId: criadorId,
      rotulo: rotulo,
      tipo: tipo,
      tamanhoMetros: tamanhoMetros,
      celulasAfetadas: visiveis,
      centroVertice: centroVertice,
      ehDoMestre: ehDoMestre,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'criadorId': criadorId,
        'rotulo': rotulo,
        'tipo': tipo.name,
        'tamanhoMetros': tamanhoMetros,
        'celulasAfetadas': celulasAfetadas
            .map((p) => {'x': p.x, 'y': p.y})
            .toList(growable: false),
        if (centroVertice != null) 'centroVertice': centroVertice!.toJson(),
        'ehDoMestre': ehDoMestre,
      };

  factory AreaEfeitoAtivaLan.fromJson(Map<String, dynamic> json) {
    final celsRaw = json['celulasAfetadas'] as List<dynamic>? ?? const [];
    final vertRaw = json['centroVertice'] as Map?;
    return AreaEfeitoAtivaLan(
      id: (json['id'] ?? '').toString(),
      criadorId: (json['criadorId'] ?? '').toString(),
      rotulo: (json['rotulo'] ?? 'Área').toString(),
      tipo: TipoArea.values.firstWhere(
        (e) => e.name == json['tipo']?.toString(),
        orElse: () => TipoArea.esfera,
      ),
      tamanhoMetros: (json['tamanhoMetros'] as num?)?.toDouble() ?? 6.0,
      celulasAfetadas: celsRaw
          .whereType<Map>()
          .map(
            (m) => Posicao2D(
              (m['x'] as num?)?.toInt() ?? 0,
              (m['y'] as num?)?.toInt() ?? 0,
            ),
          )
          .toSet(),
      centroVertice: vertRaw != null
          ? VerticeGrid.fromJson(Map<String, dynamic>.from(vertRaw))
          : null,
      ehDoMestre: json['ehDoMestre'] == true,
    );
  }

  @override
  List<Object?> get props => [
        id,
        criadorId,
        rotulo,
        tipo,
        tamanhoMetros,
        celulasAfetadas,
        celulasBloqueadas,
        centroVertice,
        ehDoMestre,
      ];
}

/// Magia lançada por um Jogador conectado via LAN aguardando resolução rápida (1 toque)
/// pelo Mestre (Total / Metade / Ignorar por alvo ou em lote).
class EventoMagiaLanPendente extends Equatable {
  final String id;
  final String lancadorId;
  final String lancadorNome;
  final String magiaNome;
  final int custoPm;
  final String expressaoDados;
  final int valorRolado;
  final bool ehCura;
  final String? rotuloArea;
  final List<String> alvosPendentesIds;
  final int? cdMagia;
  final String? resistenciaResumo;

  const EventoMagiaLanPendente({
    required this.id,
    required this.lancadorId,
    required this.lancadorNome,
    required this.magiaNome,
    required this.custoPm,
    required this.expressaoDados,
    required this.valorRolado,
    required this.ehCura,
    this.rotuloArea,
    required this.alvosPendentesIds,
    this.cdMagia,
    this.resistenciaResumo,
  });

  int get valorMetade => (valorRolado / 2).floor();

  EventoMagiaLanPendente copyWith({List<String>? alvosPendentesIds}) {
    return EventoMagiaLanPendente(
      id: id,
      lancadorId: lancadorId,
      lancadorNome: lancadorNome,
      magiaNome: magiaNome,
      custoPm: custoPm,
      expressaoDados: expressaoDados,
      valorRolado: valorRolado,
      ehCura: ehCura,
      rotuloArea: rotuloArea,
      alvosPendentesIds: alvosPendentesIds ?? this.alvosPendentesIds,
      cdMagia: cdMagia,
      resistenciaResumo: resistenciaResumo,
    );
  }

  @override
  List<Object?> get props => [
        id,
        lancadorId,
        lancadorNome,
        magiaNome,
        custoPm,
        expressaoDados,
        valorRolado,
        ehCura,
        rotuloArea,
        alvosPendentesIds,
      ];
}

/// Métricas individuais de um jogador ao final de um combate na sessão LAN.
class EstatisticaJogadorCombateLan extends Equatable {
  final String characterId;
  final String nomePersonagem;
  final int rodadasTotais;
  final int totalAtaques;
  final int totalAcertos;
  final int totalCriticos;
  final int danoTotalCausado;
  final int maiorDanoGolpe;
  final int danoTotalRecebido;
  final int pmGasto;
  final int magiasLancadas;

  const EstatisticaJogadorCombateLan({
    required this.characterId,
    required this.nomePersonagem,
    required this.rodadasTotais,
    this.totalAtaques = 0,
    this.totalAcertos = 0,
    this.totalCriticos = 0,
    this.danoTotalCausado = 0,
    this.maiorDanoGolpe = 0,
    this.danoTotalRecebido = 0,
    this.pmGasto = 0,
    this.magiasLancadas = 0,
  });

  int get totalErros => totalAtaques - totalAcertos;

  double get dpr => rodadasTotais > 0 ? danoTotalCausado / rodadasTotais : 0.0;

  double get taxaAcerto =>
      totalAtaques > 0 ? (totalAcertos / totalAtaques) * 100.0 : 0.0;

  double get taxaCritico =>
      totalAcertos > 0 ? (totalCriticos / totalAcertos) * 100.0 : 0.0;

  Map<String, dynamic> toJson() => {
        'characterId': characterId,
        'nomePersonagem': nomePersonagem,
        'rodadasTotais': rodadasTotais,
        'totalAtaques': totalAtaques,
        'totalAcertos': totalAcertos,
        'totalCriticos': totalCriticos,
        'danoTotalCausado': danoTotalCausado,
        'maiorDanoGolpe': maiorDanoGolpe,
        'danoTotalRecebido': danoTotalRecebido,
        'pmGasto': pmGasto,
        'magiasLancadas': magiasLancadas,
      };

  factory EstatisticaJogadorCombateLan.fromJson(Map<String, dynamic> json) {
    return EstatisticaJogadorCombateLan(
      characterId: (json['characterId'] ?? '').toString(),
      nomePersonagem: (json['nomePersonagem'] ?? 'Herói').toString(),
      rodadasTotais: (json['rodadasTotais'] as num?)?.toInt() ?? 1,
      totalAtaques: (json['totalAtaques'] as num?)?.toInt() ?? 0,
      totalAcertos: (json['totalAcertos'] as num?)?.toInt() ?? 0,
      totalCriticos: (json['totalCriticos'] as num?)?.toInt() ?? 0,
      danoTotalCausado: (json['danoTotalCausado'] as num?)?.toInt() ?? 0,
      maiorDanoGolpe: (json['maiorDanoGolpe'] as num?)?.toInt() ?? 0,
      danoTotalRecebido: (json['danoTotalRecebido'] as num?)?.toInt() ?? 0,
      pmGasto: (json['pmGasto'] as num?)?.toInt() ?? 0,
      magiasLancadas: (json['magiasLancadas'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  List<Object?> get props => [
        characterId,
        nomePersonagem,
        rodadasTotais,
        totalAtaques,
        totalAcertos,
        totalCriticos,
        danoTotalCausado,
        maiorDanoGolpe,
        danoTotalRecebido,
        pmGasto,
        magiasLancadas,
      ];
}

/// Relatório consolidado de combate da mesa LAN (individual por jogador + destaques do grupo).
class RelatorioCombateLan extends Equatable {
  final String id;
  final int rodadasTotais;
  final bool vitoria;
  final List<EstatisticaJogadorCombateLan> jogadores;

  const RelatorioCombateLan({
    required this.id,
    required this.rodadasTotais,
    required this.vitoria,
    required this.jogadores,
  });

  int get danoTotalGrupo =>
      jogadores.fold(0, (s, j) => s + j.danoTotalCausado);

  int get danoRecebidoGrupo =>
      jogadores.fold(0, (s, j) => s + j.danoTotalRecebido);

  int get ataquesTotalGrupo =>
      jogadores.fold(0, (s, j) => s + j.totalAtaques);

  int get pmTotalGrupo => jogadores.fold(0, (s, j) => s + j.pmGasto);

  EstatisticaJogadorCombateLan? _melhorPor(
    int Function(EstatisticaJogadorCombateLan) metrica,
  ) {
    EstatisticaJogadorCombateLan? melhor;
    int maior = 0;
    for (final j in jogadores) {
      final v = metrica(j);
      if (v > maior) {
        maior = v;
        melhor = j;
      }
    }
    return melhor;
  }

  EstatisticaJogadorCombateLan? get maiorDanoCausado =>
      _melhorPor((j) => j.danoTotalCausado);

  EstatisticaJogadorCombateLan? get maiorDanoSofrido =>
      _melhorPor((j) => j.danoTotalRecebido);

  EstatisticaJogadorCombateLan? get maisAtaques =>
      _melhorPor((j) => j.totalAtaques);

  EstatisticaJogadorCombateLan? get maiorGolpe =>
      _melhorPor((j) => j.maiorDanoGolpe);

  EstatisticaJogadorCombateLan? get maiorGastoPm =>
      _melhorPor((j) => j.pmGasto);

  EstatisticaJogadorCombateLan? estatisticaDoJogador(String characterId) =>
      jogadores.where((j) => j.characterId == characterId).firstOrNull;

  Map<String, dynamic> toJson() => {
        'id': id,
        'rodadasTotais': rodadasTotais,
        'vitoria': vitoria,
        'jogadores': jogadores.map((j) => j.toJson()).toList(growable: false),
      };

  factory RelatorioCombateLan.fromJson(Map<String, dynamic> json) {
    final rawList = json['jogadores'] as List<dynamic>? ?? const [];
    return RelatorioCombateLan(
      id: (json['id'] ?? '').toString(),
      rodadasTotais: (json['rodadasTotais'] as num?)?.toInt() ?? 1,
      vitoria: json['vitoria'] == true,
      jogadores: rawList
          .whereType<Map>()
          .map(
            (m) => EstatisticaJogadorCombateLan.fromJson(
              Map<String, dynamic>.from(m),
            ),
          )
          .toList(growable: false),
    );
  }

  @override
  List<Object?> get props => [id, rodadasTotais, vitoria, jogadores];
}

/// Snapshot sanitizado do [MapaBatalhaMestre] enviado pelo Host aos jogadores.
/// Nunca inclui tokens ocultos ao jogador nem a ficha completa de monstros do Mestre.
class SnapshotMesa extends Equatable {
  final String mapaId;
  final String nomeMapa;
  final int largura;
  final int altura;
  final int rodadaCombate;
  final int turnRev;
  final String? tokenTurnoAtualId;
  final bool aguardandoIniciativaJogadores;
  final int acoesPadraoRestantes;
  final int acoesMovimentoRestantes;
  final List<String> logCombateRecente;
  final List<EventoCombateEstruturadoLan> eventosEstruturadosRecentes;
  final PresetFundoMapa presetFundo;
  final bool gridVisivel;
  final double opacidadeGrid;
  final Map<Posicao2D, TipoTerreno> terrenos;
  final Map<Posicao2D, String> perigosCelulas;
  final Map<Posicao2D, int> coresCelulas;
  final Set<Posicao2D> celulasReveladas;
  final List<TokenNoMapa> tokensVisiveis;
  final List<AreaEfeitoAtivaLan> areasEfeitoVisiveis;
  final RelatorioCombateLan? ultimoRelatorioCombate;

  const SnapshotMesa({
    required this.mapaId,
    required this.nomeMapa,
    required this.largura,
    required this.altura,
    this.rodadaCombate = 1,
    this.turnRev = 0,
    this.tokenTurnoAtualId,
    this.aguardandoIniciativaJogadores = false,
    this.acoesPadraoRestantes = 1,
    this.acoesMovimentoRestantes = 1,
    this.logCombateRecente = const [],
    this.eventosEstruturadosRecentes = const [],
    this.presetFundo = PresetFundoMapa.masmorraPedra,
    this.gridVisivel = true,
    this.opacidadeGrid = 0.35,
    this.terrenos = const {},
    this.perigosCelulas = const {},
    this.coresCelulas = const {},
    this.celulasReveladas = const {},
    this.tokensVisiveis = const [],
    this.areasEfeitoVisiveis = const [],
    this.ultimoRelatorioCombate,
  });

  /// Constrói a visão segura para jogadores a partir de um [MapaBatalhaMestre].
  /// Aplica [projectMapaFor] com [VisaoMestreComoJogador] para jamais vazar
  /// terrenos, perigos, tokens ou áreas de efeito em células sob Névoa de Guerra pela rede,
  /// e mascara PV/PM/Defesa exatos de tokens não-heróis (`ehHeroi == false`) em
  /// um estado qualitativo público ([EstadoSaudePublico]).
  factory SnapshotMesa.sanitizadoDeMapa(
    MapaBatalhaMestre mapa, {
    List<AreaEfeitoAtivaLan> areasEfeito = const [],
    RelatorioCombateLan? ultimoRelatorioCombate,
    int turnRev = 0,
    List<EventoCombateEstruturadoLan> eventosEstruturados = const [],
  }) {
    final mapaProjetado = projectMapaFor(const VisaoMestreComoJogador(), mapa);
    final tokensSeguros = mapaProjetado.tokens
        .map(
          (t) {
            final saudePublica = EstadoSaudePublico.calcular(t.pvAtual, t.pvMax);
            if (!t.ehHeroi) {
              return TokenNoMapa(
                id: t.id,
                nome: t.nome,
                posicao: t.posicao,
                ehHeroi: false,
                tipo: t.tipo,
                pvAtual: 0,
                pvMax: 0,
                pmAtual: 0,
                pmMax: 0,
                defesa: 0,
                deslocamentoMetros: t.deslocamentoMetros,
                tamanhoQuadrados: t.tamanhoQuadrados,
                condicoes: t.condicoes,
                retrato: t.retrato,
                iconeRaca: t.iconeRaca,
                visibilidade: t.visibilidade,
                iniciativa: t.iniciativa,
                statsOcultos: true,
                estadoSaudePublico: saudePublica,
              );
            }
            return TokenNoMapa(
              id: t.id,
              nome: t.nome,
              posicao: t.posicao,
              ehHeroi: true,
              tipo: t.tipo,
              pvAtual: t.pvAtual,
              pvMax: t.pvMax,
              pmAtual: t.pmAtual,
              pmMax: t.pmMax,
              defesa: t.defesa,
              deslocamentoMetros: t.deslocamentoMetros,
              tamanhoQuadrados: t.tamanhoQuadrados,
              condicoes: t.condicoes,
              retrato: t.retrato,
              iconeRaca: t.iconeRaca,
              visibilidade: t.visibilidade,
              iniciativa: t.iniciativa,
              statsOcultos: false,
              estadoSaudePublico: saudePublica,
            );
          },
        )
        .toList(growable: false);

    final turnoVisivel =
        tokensSeguros.any((t) => t.id == mapaProjetado.tokenTurnoAtualId)
            ? mapaProjetado.tokenTurnoAtualId
            : null;

    final areasSeguras = <AreaEfeitoAtivaLan>[];
    for (final area in areasEfeito) {
      final sanitizada = area.sanitizadaParaCelulasReveladas(
        mapaProjetado.celulasReveladas,
      );
      if (sanitizada != null) {
        areasSeguras.add(sanitizada);
      }
    }

    final nomesInimigos = mapa.tokens
        .where((t) => !t.ehHeroi)
        .map((t) => t.nome)
        .toList(growable: false);
    final logsSanitizados = mapaProjetado.logCombateRecente
        .map((l) => _sanitizarLinhaLog(l, nomesInimigos))
        .toList(growable: false);

    final idsInimigos = mapa.tokens
        .where((t) => !t.ehHeroi)
        .map((t) => t.id)
        .toSet();
    final eventosSanitizados = eventosEstruturados
        .where((ev) => ev.visibilidade != 'somenteMestre')
        .map((ev) {
          final envolveInimigo = ev.alvosIds.any(idsInimigos.contains);
          final resumoLimpo = _sanitizarLinhaLog(ev.resumo, nomesInimigos);
          if (!envolveInimigo || ev.dados.isEmpty) {
            return EventoCombateEstruturadoLan(
              seq: ev.seq,
              commandId: ev.commandId,
              tipo: ev.tipo,
              atorId: ev.atorId,
              atorNome: ev.atorNome,
              alvosIds: ev.alvosIds,
              resumo: resumoLimpo,
              dados: ev.dados,
              visibilidade: ev.visibilidade,
            );
          }
          final dadosLimpos = Map<String, dynamic>.from(ev.dados)
            ..remove('pvAtual')
            ..remove('pvMax')
            ..remove('defesa')
            ..remove('defesaAlvo');
          return EventoCombateEstruturadoLan(
            seq: ev.seq,
            commandId: ev.commandId,
            tipo: ev.tipo,
            atorId: ev.atorId,
            atorNome: ev.atorNome,
            alvosIds: ev.alvosIds,
            resumo: resumoLimpo,
            dados: dadosLimpos,
            visibilidade: ev.visibilidade,
          );
        })
        .toList(growable: false);

    return SnapshotMesa(
      mapaId: mapaProjetado.id,
      nomeMapa: mapaProjetado.nome,
      largura: mapaProjetado.largura,
      altura: mapaProjetado.altura,
      rodadaCombate: mapaProjetado.rodadaCombate,
      turnRev: turnRev,
      tokenTurnoAtualId: turnoVisivel,
      aguardandoIniciativaJogadores: mapaProjetado.aguardandoIniciativaJogadores,
      acoesPadraoRestantes: mapaProjetado.acoesPadraoRestantes,
      acoesMovimentoRestantes: mapaProjetado.acoesMovimentoRestantes,
      logCombateRecente: List.unmodifiable(logsSanitizados),
      eventosEstruturadosRecentes: List.unmodifiable(eventosSanitizados),
      presetFundo: mapaProjetado.presetFundo,
      gridVisivel: mapaProjetado.gridVisivel,
      opacidadeGrid: mapaProjetado.opacidadeGrid,
      terrenos: Map<Posicao2D, TipoTerreno>.from(mapaProjetado.terrenos),
      perigosCelulas: Map<Posicao2D, String>.from(mapaProjetado.perigosCelulas),
      coresCelulas: Map<Posicao2D, int>.from(mapaProjetado.coresCelulas),
      celulasReveladas: Set<Posicao2D>.from(mapaProjetado.celulasReveladas),
      tokensVisiveis: tokensSeguros,
      areasEfeitoVisiveis: List.unmodifiable(areasSeguras),
      ultimoRelatorioCombate: ultimoRelatorioCombate,
    );
  }

  static final _regexPvExplicito = RegExp(
    r'\(\s*PV[:\s]*-?\d+\s*/\s*\d+\s*\)|\bPV[:\s]*-?\d+\s*/\s*\d+',
    caseSensitive: false,
  );
  static final _regexDefesaAlvo = RegExp(
    r'\s*vs\s+DEF\s+\d+',
    caseSensitive: false,
  );

  static String _sanitizarLinhaLog(String linha, List<String> nomesInimigos) {
    final mencionaInimigo = nomesInimigos.any(
      (n) => n.isNotEmpty && linha.contains(n),
    );
    if (!mencionaInimigo) return linha;
    return linha
        .replaceAll(_regexPvExplicito, '(PV oculto)')
        .replaceAll(_regexDefesaAlvo, '');
  }

  Map<String, dynamic> toJson() => {
        'mapaId': mapaId,
        'nomeMapa': nomeMapa,
        'largura': largura,
        'altura': altura,
        'rodadaCombate': rodadaCombate,
        'turnRev': turnRev,
        if (tokenTurnoAtualId != null) 'tokenTurnoAtualId': tokenTurnoAtualId,
        if (aguardandoIniciativaJogadores)
          'aguardandoIniciativaJogadores': true,
        'acoesPadraoRestantes': acoesPadraoRestantes,
        'acoesMovimentoRestantes': acoesMovimentoRestantes,
        if (logCombateRecente.isNotEmpty)
          'logCombateRecente': logCombateRecente,
        if (eventosEstruturadosRecentes.isNotEmpty)
          'eventosEstruturadosRecentes': eventosEstruturadosRecentes
              .map((e) => e.toJson())
              .toList(growable: false),
        'presetFundo': presetFundo.name,
        'gridVisivel': gridVisivel,
        'opacidadeGrid': opacidadeGrid,
        'terrenos': terrenos.entries
            .where((e) => e.value != TipoTerreno.normal)
            .map(
              (e) => {
                'x': e.key.x,
                'y': e.key.y,
                'tipo': e.value.name,
              },
            )
            .toList(growable: false),
        if (perigosCelulas.isNotEmpty)
          'perigosCelulas': perigosCelulas.entries
              .map(
                (e) => {
                  'x': e.key.x,
                  'y': e.key.y,
                  'condicao': e.value,
                },
              )
              .toList(growable: false),
        if (coresCelulas.isNotEmpty)
          'coresCelulas': coresCelulas.entries
              .map((e) => {'x': e.key.x, 'y': e.key.y, 'cor': e.value})
              .toList(growable: false),
        'celulasReveladas': celulasReveladas
            .map((p) => {'x': p.x, 'y': p.y})
            .toList(growable: false),
        'tokensVisiveis':
            tokensVisiveis.map((t) => t.toJson()).toList(growable: false),
        if (areasEfeitoVisiveis.isNotEmpty)
          'areasEfeitoVisiveis': areasEfeitoVisiveis
              .map((a) => a.toJson())
              .toList(growable: false),
        if (ultimoRelatorioCombate != null)
          'ultimoRelatorioCombate': ultimoRelatorioCombate!.toJson(),
      };

  factory SnapshotMesa.fromJson(Map<String, dynamic> json) {
    final terrenosRaw = json['terrenos'] as List<dynamic>? ?? const [];
    final perigosRaw = json['perigosCelulas'] as List<dynamic>? ?? const [];
    final coresRaw = json['coresCelulas'] as List<dynamic>? ?? const [];
    final reveladasRaw = json['celulasReveladas'] as List<dynamic>? ?? const [];
    final tokensRaw = json['tokensVisiveis'] as List<dynamic>? ?? const [];
    final areasRaw = json['areasEfeitoVisiveis'] as List<dynamic>? ?? const [];
    final eventosRaw =
        json['eventosEstruturadosRecentes'] as List<dynamic>? ?? const [];
    final relatorioRaw = json['ultimoRelatorioCombate'] as Map?;

    final mapaTerrenos = <Posicao2D, TipoTerreno>{};
    for (final item in terrenosRaw.whereType<Map>()) {
      final x = (item['x'] as num?)?.toInt();
      final y = (item['y'] as num?)?.toInt();
      final tipoStr = item['tipo']?.toString();
      if (x == null || y == null || tipoStr == null) continue;
      final tipo = TipoTerreno.values.firstWhere(
        (t) => t.name == tipoStr,
        orElse: () => TipoTerreno.normal,
      );
      if (tipo != TipoTerreno.normal) {
        mapaTerrenos[Posicao2D(x, y)] = tipo;
      }
    }

    final mapaPerigos = <Posicao2D, String>{};
    for (final item in perigosRaw.whereType<Map>()) {
      final x = (item['x'] as num?)?.toInt();
      final y = (item['y'] as num?)?.toInt();
      final cond = item['condicao']?.toString().trim() ?? '';
      if (x != null && y != null && cond.isNotEmpty) {
        mapaPerigos[Posicao2D(x, y)] = cond;
      }
    }

    final mapaCores = <Posicao2D, int>{};
    for (final item in coresRaw.whereType<Map>()) {
      final x = (item['x'] as num?)?.toInt();
      final y = (item['y'] as num?)?.toInt();
      final cor = (item['cor'] as num?)?.toInt();
      if (x != null && y != null && cor != null) {
        mapaCores[Posicao2D(x, y)] = cor;
      }
    }

    return SnapshotMesa(
      mapaId: (json['mapaId'] ?? '').toString(),
      nomeMapa: (json['nomeMapa'] ?? 'Mapa').toString(),
      largura: (json['largura'] as num?)?.toInt() ?? 16,
      altura: (json['altura'] as num?)?.toInt() ?? 12,
      rodadaCombate: (json['rodadaCombate'] as num?)?.toInt() ?? 1,
      turnRev: (json['turnRev'] as num?)?.toInt() ?? 0,
      tokenTurnoAtualId: json['tokenTurnoAtualId']?.toString(),
      aguardandoIniciativaJogadores:
          json['aguardandoIniciativaJogadores'] == true,
      acoesPadraoRestantes: (json['acoesPadraoRestantes'] as num?)?.toInt() ?? 1,
      acoesMovimentoRestantes:
          (json['acoesMovimentoRestantes'] as num?)?.toInt() ?? 1,
      logCombateRecente: (json['logCombateRecente'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList(growable: false) ??
          const [],
      eventosEstruturadosRecentes: eventosRaw
          .whereType<Map>()
          .map(
            (m) => EventoCombateEstruturadoLan.fromJson(
              Map<String, dynamic>.from(m),
            ),
          )
          .toList(growable: false),
      presetFundo: PresetFundoMapa.values.firstWhere(
        (e) => e.name == json['presetFundo']?.toString(),
        orElse: () => PresetFundoMapa.masmorraPedra,
      ),
      gridVisivel: json['gridVisivel'] != false,
      opacidadeGrid: (json['opacidadeGrid'] as num?)?.toDouble() ?? 0.35,
      terrenos: mapaTerrenos,
      perigosCelulas: mapaPerigos,
      coresCelulas: mapaCores,
      celulasReveladas: reveladasRaw
          .whereType<Map>()
          .map(
            (m) => Posicao2D(
              (m['x'] as num?)?.toInt() ?? 0,
              (m['y'] as num?)?.toInt() ?? 0,
            ),
          )
          .toSet(),
      tokensVisiveis: tokensRaw
          .whereType<Map>()
          .map((m) => TokenNoMapa.fromJson(Map<String, dynamic>.from(m)))
          .where((t) => t.visivelParaJogadores)
          .toList(growable: false),
      areasEfeitoVisiveis: areasRaw
          .whereType<Map>()
          .map((m) => AreaEfeitoAtivaLan.fromJson(Map<String, dynamic>.from(m)))
          .toList(growable: false),
      ultimoRelatorioCombate: relatorioRaw != null
          ? RelatorioCombateLan.fromJson(
              Map<String, dynamic>.from(relatorioRaw),
            )
          : null,
    );
  }

  @override
  List<Object?> get props => [
        mapaId,
        nomeMapa,
        largura,
        altura,
        rodadaCombate,
        turnRev,
        tokenTurnoAtualId,
        aguardandoIniciativaJogadores,
        acoesPadraoRestantes,
        acoesMovimentoRestantes,
        logCombateRecente,
        eventosEstruturadosRecentes,
        presetFundo,
        gridVisivel,
        opacidadeGrid,
        terrenos,
        perigosCelulas,
        coresCelulas,
        celulasReveladas,
        tokensVisiveis,
        areasEfeitoVisiveis,
        ultimoRelatorioCombate,
      ];
}
