import '../../../domain/entities/combate/tipo_dano.dart';
import 'dart:async';
import 'dart:math';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../domain/entities/combate/combatente.dart';
import '../../../domain/entities/combate/grid_tatico.dart';
import '../../../domain/entities/combate/monstro.dart';
import '../../../domain/entities/equipamento/arma.dart';
import '../../../domain/entities/habilidades/modelos_habilidade_duracao.dart';
import '../../../domain/entities/mestre/catalogo_mestre_padrao.dart';
import '../../../domain/entities/mestre/modelos_mestre.dart';
import '../../../domain/entities/entidade_sessao_lan/sessao_lan_modelos.dart';
import '../../../domain/services/combate_services/arena_stats_collector.dart';
import '../../../domain/services/combate_services/calculadora_tatica_t20.dart';
import '../../../domain/services/combate_services/dice_roll_service.dart';
import '../../../domain/services/combate_services/movimento_engine.dart';
import '../../../domain/services/data_services/call_ameacas.dart';
import '../../../domain/services/data_services/mestre_storage_service.dart';
import '../../../domain/services/habilidades_services/geometria_grid.dart';
import '../../../domain/services/sessao_lan/sessao_lan_transport.dart';
import 'mestre_state.dart';

class MestreCubit extends Cubit<MestreState> {
  static const int maxLogsRedeLan = 50;
  static const GeometriaGrid _geometriaGrid = GeometriaGrid();
  static const Duration _intervaloCoalescingSnapshotLan = Duration(
    milliseconds: 50,
  );
  static const Duration _debouncePersistenciaPadrao = Duration(
    milliseconds: 250,
  );
  static const Duration _debouncePersistenciaMapa = Duration(
    milliseconds: 800,
  );

  final bool _autoPersistir;
  Timer? _timerPersistencia;
  Timer? _timerSnapshotLan;
  MapaBatalhaMestre? _mapaPendenteSnapshotLan;
  bool _ultimaMudancaEhEdicaoMapa = false;
  bool _hidratando = false;
  bool _pendenciaSalvar = false;

  SessaoHostService? _hostService;
  StreamSubscription<SolicitacaoEntradaSessao>? _solicitacoesLanSub;
  StreamSubscription<AtualizacaoPersonagemSessao>? _atualizacoesLanSub;
  StreamSubscription<Map<String, dynamic>>? _acoesMapaLanSub;
  StreamSubscription<String>? _desconexoesLanSub;
  final Map<String, Map<String, dynamic>> _snapshotsFichasLan = {};
  final Map<String, int> _rdHeroisLan = {};
  final Map<String, ArenaStatsCollector> _statsCombatePorHeroi = {};
  int _turnRev = 0;
  int _seqEventoEstruturado = 0;
  final List<EventoCombateEstruturadoLan> _eventosEstruturadosLan = [];

  int get turnRevAtual => _turnRev;

  SnapshotMesa _criarSnapshotLanSeguro(MapaBatalhaMestre mapa) {
    return SnapshotMesa.sanitizadoDeMapa(
      mapa,
      areasEfeito: state.areasEfeitoAtivas,
      ultimoRelatorioCombate: state.ultimoRelatorioCombate,
      turnRev: _turnRev,
      eventosEstruturados: List.unmodifiable(_eventosEstruturadosLan),
    );
  }

  void _registrarEventoEstruturado({
    required String tipo,
    required String resumo,
    String? commandId,
    String? atorId,
    String? atorNome,
    List<String> alvosIds = const [],
    Map<String, dynamic> dados = const {},
  }) {
    _seqEventoEstruturado++;
    _eventosEstruturadosLan.add(
      EventoCombateEstruturadoLan(
        seq: _seqEventoEstruturado,
        commandId: commandId,
        tipo: tipo,
        atorId: atorId,
        atorNome: atorNome,
        alvosIds: alvosIds,
        resumo: resumo,
        dados: dados,
      ),
    );
    if (_eventosEstruturadosLan.length > 30) {
      _eventosEstruturadosLan.removeAt(0);
    }
  }

  void _responderComandoLan(
    String characterId,
    String? commandId, {
    required bool aceito,
    CodigoRejeicaoComandoLan? codigoErro,
    String? mensagem,
    bool retryable = false,
  }) {
    if (_hostService == null || commandId == null || commandId.isEmpty) return;
    final resposta = aceito
        ? RespostaComandoLan.ack(
            commandId: commandId,
            turnRev: _turnRev,
            mensagem: mensagem,
          )
        : RespostaComandoLan.rejected(
            commandId: commandId,
            codigoErro: codigoErro ?? CodigoRejeicaoComandoLan.unknown,
            mensagem: mensagem ?? 'Comando rejeitado pelo Host.',
            turnRev: _turnRev,
            retryable: retryable,
          );
    unawaited(_hostService!.enviarRespostaComando(characterId, resposta));
  }

  CodigoRejeicaoComandoLan _classificarErroAcaoCombate(
    MapaBatalhaMestre mapa,
    String charId, {
    required bool movimento,
  }) {
    if (mapa.tokenTurnoAtualId != null && mapa.tokenTurnoAtualId != charId) {
      return CodigoRejeicaoComandoLan.notYourTurn;
    }
    return movimento
        ? CodigoRejeicaoComandoLan.noMoveAction
        : CodigoRejeicaoComandoLan.noStandardAction;
  }

  ArenaStatsCollector _obterStatsHeroi(String charId) =>
      _statsCombatePorHeroi.putIfAbsent(charId, ArenaStatsCollector.new);

  void _reiniciarStatsCombate(MapaBatalhaMestre mapa) {
    _statsCombatePorHeroi.clear();
    for (final t in mapa.tokens.where((t) => t.ehHeroi)) {
      _statsCombatePorHeroi[t.id] = ArenaStatsCollector();
    }
    if (state.ultimoRelatorioCombate != null) {
      emit(state.copyWith(limparRelatorioCombate: true));
    }
  }

  MestreCubit({bool autoPersistir = true, SessaoHostService? sessaoHostService})
    : _autoPersistir = autoPersistir,
      super(_criarEstadoInicial()) {
    if (sessaoHostService != null) {
      vincularSessaoHostService(sessaoHostService);
    }
    if (_autoPersistir) {
      unawaited(carregarDoDisco());
    }
  }

  List<String> _anexarLogRedeLan(String mensagem) {
    final lista = [...state.logsRedeLan, mensagem];
    if (lista.length <= maxLogsRedeLan) return lista;
    return lista.sublist(lista.length - maxLogsRedeLan);
  }

  void _agendarPublicacaoSnapshotLan(MapaBatalhaMestre mapa) {
    if (_hostService == null || state.statusLan == StatusConexaoLan.desligado) {
      return;
    }
    _mapaPendenteSnapshotLan = mapa;
    if (_timerSnapshotLan?.isActive ?? false) return;
    _timerSnapshotLan = Timer(
      _intervaloCoalescingSnapshotLan,
      _despacharSnapshotLanPendente,
    );
  }

  void _despacharSnapshotLanPendente() {
    _timerSnapshotLan = null;
    final mapa = _mapaPendenteSnapshotLan;
    _mapaPendenteSnapshotLan = null;
    if (isClosed ||
        mapa == null ||
        _hostService == null ||
        state.statusLan == StatusConexaoLan.desligado) {
      return;
    }
    unawaited(
      _hostService!.publicarSnapshotMesa(_criarSnapshotLanSeguro(mapa)),
    );
  }

  /// Vincula ou troca o transporte host LAN consumido pelo Painel do Mestre.
  void vincularSessaoHostService(SessaoHostService? host) {
    unawaited(_solicitacoesLanSub?.cancel());
    unawaited(_atualizacoesLanSub?.cancel());
    unawaited(_acoesMapaLanSub?.cancel());
    unawaited(_desconexoesLanSub?.cancel());
    _hostService = host;
    if (host == null) return;
    _solicitacoesLanSub = host.solicitacoesEntrada.listen(
      (solicitacao) => receberSolicitacaoEntradaLan(solicitacao),
    );
    _atualizacoesLanSub = host.atualizacoesPersonagem.listen(
      aplicarAtualizacaoPersonagemLan,
    );
    _acoesMapaLanSub = host.acoesMapa.listen(aplicarAcaoMapaJogadorLan);
    _desconexoesLanSub = host.desconexoesCliente.listen(
      marcarJogadorDesconectadoLan,
    );
    unawaited(() async {
      final ip = await host.descobrirIpLocal();
      if (!isClosed && ip != null && ip.isNotEmpty && ip != state.ipHostLocal) {
        emit(state.copyWith(ipHostLocal: ip));
      }
    }());
  }

  /// Snapshot completo da ficha enviado pelo jogador via LAN (se disponível).
  Map<String, dynamic>? obterSnapshotFichaJogador(String characterId) =>
      _snapshotsFichasLan[characterId];

  static final Random _random = Random();
  int _idSeq = 0;

  String _nextId(String prefix) =>
      '${prefix}_${DateTime.now().microsecondsSinceEpoch}_${++_idSeq}';

  @override
  void onChange(Change<MestreState> change) {
    super.onChange(change);
    final ehEdicaoMapa = _ultimaMudancaEhEdicaoMapa;
    _ultimaMudancaEhEdicaoMapa = false;
    if (!_autoPersistir || _hidratando || !MestreStorageService.podePersistir) {
      return;
    }
    _pendenciaSalvar = true;
    _timerPersistencia?.cancel();
    _timerPersistencia = Timer(
      ehEdicaoMapa ? _debouncePersistenciaMapa : _debouncePersistenciaPadrao,
      () => unawaited(salvarAgora()),
    );
  }

  @override
  Future<void> close() async {
    await _solicitacoesLanSub?.cancel();
    await _atualizacoesLanSub?.cancel();
    await _acoesMapaLanSub?.cancel();
    await _desconexoesLanSub?.cancel();
    _timerSnapshotLan?.cancel();
    _timerSnapshotLan = null;
    _mapaPendenteSnapshotLan = null;
    _timerPersistencia?.cancel();
    if (_autoPersistir && _pendenciaSalvar) {
      await salvarAgora();
    }
    return super.close();
  }

  /// Carrega o último estado salvo do Mestre, mescla ameaças customizadas
  /// e reidrata fichas de catálogo omitidas na serialização (`omitirMonstroCatalogo`).
  Future<void> carregarDoDisco() async {
    final snap = await MestreStorageService.carregar();
    if (snap == null || isClosed) return;

    _hidratando = true;
    try {
      BancoDeAmeacas.mesclarCustomizadas(snap.ameacasCustomizadas);
      final campanhasHidratadas = await _hidratarMonstrosCatalogo(
        snap.campanhas,
      );
      if (isClosed) return;
      final temCampanhas = campanhasHidratadas.isNotEmpty;
      emit(
        state.copyWith(
          campanhas: campanhasHidratadas,
          limparSelecaoContexto: true,
          campanhaSelecionadaId: temCampanhas
              ? snap.campanhaSelecionadaId
              : null,
          aventuraSelecionadaId: temCampanhas
              ? snap.aventuraSelecionadaId
              : null,
          sessaoSelecionadaId: temCampanhas ? snap.sessaoSelecionadaId : null,
          mapaSelecionadoId: temCampanhas ? snap.mapaSelecionadoId : null,
          perigos: snap.perigos ?? state.perigos,
          historicoNomes: snap.historicoNomes,
          nomeGeradoAtual: snap.nomeGeradoAtual,
          nomesFavoritos: snap.nomesFavoritos,
          limparTokenSelecionado: true,
          celulasAlcancaveisToken: const {},
          custosMovimentoToken: const {},
          revisaoBestiario: state.revisaoBestiario + 1,
        ),
      );
      _pendenciaSalvar = false;
    } finally {
      _hidratando = false;
    }
  }

  Future<List<CampanhaMestre>> _hidratarMonstrosCatalogo(
    List<CampanhaMestre> campanhas,
  ) async {
    final idsPendentes = <String>{};
    void coletar(List<MapaBatalhaMestre> mapas) {
      for (final m in mapas) {
        for (final t in m.tokens) {
          if (t.monstro == null &&
              t.monstroId != null &&
              t.monstroId!.trim().isNotEmpty) {
            idsPendentes.add(t.monstroId!.trim());
          }
        }
      }
    }

    for (final c in campanhas) {
      coletar(c.mapas);
      for (final a in c.aventuras) {
        coletar(a.mapas);
      }
    }
    if (idsPendentes.isEmpty) return campanhas;

    if (!BancoDeAmeacas.indiceCarregado) {
      await BancoDeAmeacas.carregar();
    }
    final resolvidos = <String, Monstro>{};
    for (final id in idsPendentes) {
      final m = await BancoDeAmeacas.getByIdAsync(id);
      if (m != null) resolvidos[id] = m;
    }
    if (resolvidos.isEmpty) return campanhas;

    MapaBatalhaMestre hidratarMapa(MapaBatalhaMestre mapa) {
      var mudou = false;
      final novosTokens = mapa.tokens.map((t) {
        if (t.monstro == null && t.monstroId != null) {
          final m = resolvidos[t.monstroId!.trim()];
          if (m != null) {
            mudou = true;
            return t.copyWith(monstro: m);
          }
        }
        return t;
      }).toList();
      return mudou ? mapa.copyWith(tokens: novosTokens) : mapa;
    }

    return campanhas.map((c) {
      return c.copyWith(
        mapas: c.mapas.map(hidratarMapa).toList(),
        aventuras: c.aventuras
            .map((a) => a.copyWith(mapas: a.mapas.map(hidratarMapa).toList()))
            .toList(),
      );
    }).toList();
  }

  /// Persiste imediatamente o estado atual do Mestre e suas ameaças customizadas.
  Future<void> salvarAgora() async {
    _timerPersistencia?.cancel();
    _pendenciaSalvar = false;
    await MestreStorageService.salvar(
      MestreEstadoPersistido(
        campanhas: state.campanhas,
        campanhaSelecionadaId: state.campanhaSelecionadaId,
        aventuraSelecionadaId: state.aventuraSelecionadaId,
        sessaoSelecionadaId: state.sessaoSelecionadaId,
        mapaSelecionadoId: state.mapaSelecionadoId,
        perigos: state.perigos,
        historicoNomes: state.historicoNomes,
        nomeGeradoAtual: state.nomeGeradoAtual,
        nomesFavoritos: state.nomesFavoritos,
        ameacasCustomizadas: BancoDeAmeacas.customizadas,
      ),
    );
  }

  /// Cria ou atualiza uma ameaça customizada do Mestre no catálogo e persiste.
  Monstro salvarAmeacaCustomizada(Monstro monstro) {
    final idFinal = monstro.id.trim().isEmpty
        ? _nextId('custom_ameaca')
        : monstro.id.trim();
    final normalizado = Monstro(
      id: idFinal,
      nome: monstro.nome.trim(),
      nd: monstro.nd,
      regiao: monstro.regiao,
      papel: monstro.papel,
      tipoCriatura: monstro.tipoCriatura,
      subtipo: monstro.subtipo,
      tamanho: monstro.tamanho,
      pvMax: monstro.pvMax,
      pmMax: monstro.pmMax,
      defesa: monstro.defesa,
      deslocamentoMetros: monstro.deslocamentoMetros,
      deslocamentos: monstro.deslocamentos,
      iniciativa: monstro.iniciativa,
      percepcao: monstro.percepcao,
      sentidos: monstro.sentidos,
      fortitude: monstro.fortitude,
      reflexos: monstro.reflexos,
      vontade: monstro.vontade,
      rd: monstro.rd,
      imunidadesEfeitos: monstro.imunidadesEfeitos,
      imunidadesDano: monstro.imunidadesDano,
      vulnerabilidadesDano: monstro.vulnerabilidadesDano,
      habilidadesDefensivas: monstro.habilidadesDefensivas,
      modForca: monstro.modForca,
      modDestreza: monstro.modDestreza,
      modConstituicao: monstro.modConstituicao,
      modInteligencia: monstro.modInteligencia,
      modSabedoria: monstro.modSabedoria,
      modCarisma: monstro.modCarisma,
      forcaNula: monstro.forcaNula,
      destrezaNula: monstro.destrezaNula,
      constituicaoNula: monstro.constituicaoNula,
      pericias: monstro.pericias,
      ataques: monstro.ataques,
      habilidades: monstro.habilidades,
      equipamento: monstro.equipamento,
      tesouro: monstro.tesouro,
      recursoExtraivel: monstro.recursoExtraivel,
      customizado: true,
    );
    BancoDeAmeacas.adicionarOuAtualizarCustomizada(normalizado);
    emit(state.copyWith(revisaoBestiario: state.revisaoBestiario + 1));
    return normalizado;
  }

  /// Remove uma ameaça customizada do catálogo e atualiza a persistência.
  void excluirAmeacaCustomizada(String id) {
    BancoDeAmeacas.removerCustomizada(id);
    emit(state.copyWith(revisaoBestiario: state.revisaoBestiario + 1));
  }

  static MestreState _criarEstadoInicial() {
    // Conjunto de células inicialmente reveladas no mapa de exemplo
    final reveladasIniciais = <Posicao2D>{};
    for (int y = 0; y < 8; y++) {
      for (int x = 0; x < 7; x++) {
        reveladasIniciais.add(Posicao2D(x, y));
      }
    }

    final mapaInicial = MapaBatalhaMestre(
      id: 'mapa_1',
      nome: 'Ruínas da Estrada de Yuvalin',
      largura: 12,
      altura: 8,
      presetFundo: PresetFundoMapa.florestaArton,
      terrenos: {
        const Posicao2D(4, 2): TipoTerreno.obstaculo,
        const Posicao2D(4, 3): TipoTerreno.obstaculo,
        const Posicao2D(5, 4): TipoTerreno.dificil,
        const Posicao2D(5, 5): TipoTerreno.dificil,
        const Posicao2D(8, 1): TipoTerreno.obstaculo,
        const Posicao2D(8, 2): TipoTerreno.obstaculo,
      },
      celulasReveladas: reveladasIniciais,
      tokens: const [
        TokenNoMapa(
          id: 'tok_ameaca_1',
          nome: 'Batedor Purista',
          posicao: Posicao2D(9, 4),
          ehHeroi: false,
          tipo: TipoCombatenteMapa.inimigo,
          pvAtual: 24,
          pvMax: 24,
          pmAtual: 6,
          pmMax: 6,
          defesa: 16,
          deslocamentoMetros: 9.0,
          visibilidade: SomenteMestre(),
        ),
      ],
    );

    final sessaoInicial = SessaoJogo(
      id: 'sessao_1',
      numero: 1,
      titulo: 'Sessão #01 — Emboscada na Estrada Real',
      objetivoResumo:
          'Os heróis escoltam a caravana até Yuvalin e precisam atravessar as ruínas antigas.',
      mapaAtivoId: 'mapa_1',
      codigoSalaLan: 'T20-7492',
      checklistNotas: const [
        ItemChecklistNota(
          id: 'chk_1',
          texto: 'Apresentar a caravana e o comerciante Thalon',
          concluido: true,
        ),
        ItemChecklistNota(
          id: 'chk_2',
          texto: 'Emboscada dos batedores puristas na curva do rio',
          concluido: false,
        ),
        ItemChecklistNota(
          id: 'chk_3',
          texto: 'Pistas sobre a mina abandonada no norte',
          concluido: false,
        ),
      ],
      notasSessaoTexto:
          'Clima úmido e chuvoso. Visibilidade média. O líder dos puristas possui um broche com o símbolo do Deus da Guerra.',
      elenco: const [],
    );

    final aventuraInicial = AventuraMestre(
      id: 'av_1',
      nome: 'Ato I: O Segredo das Minas',
      sinopse:
          'Investigações sobre contrabando de aço-rubi nos arredores da guilda de mineradores.',
      sessoes: [sessaoInicial],
      mapas: [
        mapaInicial,
        MapaBatalhaMestre(
          id: 'mapa_2',
          nome: 'Taverna do Javali Dourado',
          largura: 10,
          altura: 8,
          presetFundo: PresetFundoMapa.tavernaMadeira,
          celulasReveladas: reveladasIniciais,
        ),
      ],
      notas: [
        NotaMestre(
          id: 'nota_1',
          titulo: 'Segredo do Capataz Ezequias',
          conteudo:
              'Ezequias guarda uma chave de bronze no bolso interno. CD 20 de Percepção ou Ladinagem para notar.',
          visibilidade: const SomenteMestre(),
          atualizadoEm: DateTime(2026, 11, 7),
        ),
        NotaMestre(
          id: 'nota_2',
          titulo: 'Rumor da Cidade: A Caravana Perdida',
          conteudo:
              'A Guilda Mercante oferece 200 T\$ por informações sobre o carregamento desaparecido no norte.',
          visibilidade: const ParaTodos(),
          atualizadoEm: DateTime(2026, 11, 7),
        ),
      ],
      handouts: const [
        HandoutMestre(
          id: 'hand_1',
          titulo: 'Carta Selada da Guilda',
          descricao:
              'Pergaminho com o selo de Yuvalin autorizando a passagem pelos portões leste.',
          entregueAosJogadores: true,
          lidoPorJogadores: ['Lucas', 'Mariana'],
        ),
      ],
    );

    final campanhaInicial = CampanhaMestre(
      id: 'camp_1',
      nome: 'Coração de Rubi',
      descricao:
          'Jornada épica através de Arton contra a corrupção da Tormenta.',
      patamar: 'Iniciante (Nível 1 a 4)',
      aventuras: [aventuraInicial],
      mapas: aventuraInicial.mapas,
    );

    return MestreState(
      campanhas: [campanhaInicial],
      campanhaSelecionadaId: campanhaInicial.id,
      aventuraSelecionadaId: aventuraInicial.id,
      sessaoSelecionadaId: sessaoInicial.id,
      mapaSelecionadoId: mapaInicial.id,
      perigos: CatalogoMestrePadrao.perigosPadraoT20,
      logsRedeLan: const [
        '[Sistema] Painel do Mestre inicializado (Modo Offline / Preparação).',
      ],
    );
  }

  // ===========================================================================
  // 1. HIERARQUIA: CAMPANHA -> AVENTURA -> SESSÃO
  // ===========================================================================

  /// Gera um código curto de sala LAN no formato `T20-XXXX`.
  String gerarCodigoLanSugerido() => 'T20-${1000 + _random.nextInt(8999)}';

  /// Normaliza um código de sala para o formato `T20-XXXX` quando informados
  /// apenas 4 dígitos (`7492`) ou `T207492` sem hífen.
  static String normalizarCodigoLan(String raw) =>
      CodigoSalaLan.normalizar(raw);

  /// Retorna o código LAN efetivo da sessão/campanha ativa normalizado.
  String get codigoSalaLanAtivo {
    final sesCodigo = state.sessaoAtual?.codigoSalaLan.trim();
    if (sesCodigo != null && sesCodigo.isNotEmpty) {
      return normalizarCodigoLan(sesCodigo);
    }
    final campCodigo = state.campanhaAtual?.codigoConexaoLan?.trim();
    if (campCodigo != null && campCodigo.isNotEmpty) {
      return normalizarCodigoLan(campCodigo);
    }
    return 'T20-0000';
  }

  Future<void> _sincronizarHostLanAtivo() async {
    if (_hostService == null || state.statusLan == StatusConexaoLan.desligado) {
      return;
    }
    final codigoSala = codigoSalaLanAtivo;
    final ipDetectado = await _hostService!.descobrirIpLocal();
    final ipFinal = (ipDetectado != null && ipDetectado.isNotEmpty)
        ? ipDetectado
        : state.ipHostLocal;
    if (!isClosed && ipFinal != state.ipHostLocal) {
      emit(
        state.copyWith(
          ipHostLocal: ipFinal,
          logsRedeLan: _anexarLogRedeLan(
            '🌐 [Host LAN] IP local detectado: $ipFinal:${state.portaHostLan}.',
          ),
        ),
      );
    }
    await _hostService!.iniciar(
      ip: ipFinal,
      porta: state.portaHostLan,
      codigoSala: codigoSala,
    );
    final mapa = state.mapaAtual;
    if (mapa != null) {
      await _hostService!.publicarSnapshotMesa(
        _criarSnapshotLanSeguro(mapa),
      );
    }
  }

  /// Envia um mapa para o acervo da campanha (adiciona ou atualiza pelo id).
  void enviarMapaParaCampanha({
    required String campanhaId,
    required MapaBatalhaMestre mapa,
  }) {
    final camp = state.campanhas.where((c) => c.id == campanhaId).firstOrNull;
    if (camp == null) return;

    final existe = camp.mapas.any((m) => m.id == mapa.id);
    final mapasAtualizados = existe
        ? camp.mapas.map((m) => m.id == mapa.id ? mapa : m).toList()
        : [...camp.mapas, mapa];

    emit(
      state.copyWith(
        campanhas: _substituirCampanha(camp.copyWith(mapas: mapasAtualizados)),
      ),
    );
  }

  /// Ativa a sessão escolhida e prepara o mapa selecionado da campanha para
  /// jogar na Mesa de Jogo.
  void abrirSessaoComMapa({
    required String campanhaId,
    required String aventuraId,
    required String sessaoId,
    String? mapaId,
  }) {
    final camp = state.campanhas.where((c) => c.id == campanhaId).firstOrNull;
    if (camp == null) return;
    final av = camp.aventuras.where((a) => a.id == aventuraId).firstOrNull;
    if (av == null) return;
    final ses = av.sessoes.where((s) => s.id == sessaoId).firstOrNull;
    if (ses == null) return;

    var mapasAv = av.mapas;
    if (mapaId != null && !mapasAv.any((m) => m.id == mapaId)) {
      final mapaCampanha = camp.mapas.where((m) => m.id == mapaId).firstOrNull;
      if (mapaCampanha != null) {
        mapasAv = [...mapasAv, mapaCampanha];
      }
    }

    final sesAtualizada = ses.copyWith(
      mapaAtivoId: mapaId ?? ses.mapaAtivoId,
    );
    final avAtualizada = av.copyWith(
      mapas: mapasAv,
      sessoes: av.sessoes
          .map((s) => s.id == sessaoId ? sesAtualizada : s)
          .toList(),
    );
    final campAtualizada = camp.copyWith(
      aventuras: camp.aventuras
          .map((a) => a.id == aventuraId ? avAtualizada : a)
          .toList(),
    );

    emit(
      state.copyWith(
        campanhas: _substituirCampanha(campAtualizada),
        campanhaSelecionadaId: campanhaId,
        aventuraSelecionadaId: aventuraId,
        sessaoSelecionadaId: sessaoId,
        mapaSelecionadoId: mapaId ?? state.mapaSelecionadoId,
      ),
    );
    unawaited(_sincronizarHostLanAtivo());
  }

  void selecionarCampanha(String campanhaId) {
    final camp = state.campanhas.where((c) => c.id == campanhaId).firstOrNull;
    if (camp == null) return;
    final primAventura = camp.aventuras.firstOrNull;
    final primSessao = primAventura?.sessoes.firstOrNull;
    final primMapa = primAventura?.mapas.firstOrNull;

    emit(
      state.copyWith(
        campanhaSelecionadaId: camp.id,
        aventuraSelecionadaId: primAventura?.id,
        sessaoSelecionadaId: primSessao?.id,
        mapaSelecionadoId: primSessao?.mapaAtivoId ?? primMapa?.id,
        limparSelecaoContexto: true,
        limparTokenSelecionado: true,
        celulasAlcancaveisToken: const {},
      ),
    );
    unawaited(_sincronizarHostLanAtivo());
  }

  CampanhaMestre criarCampanha({
    required String nome,
    String descricao = '',
    String patamar = 'Iniciante (Nível 1 a 4)',
    String? codigoConexaoLan,
    bool criarEstruturaPadrao = true,
  }) {
    final id = _nextId('camp');
    final codigoNormalizado = normalizarCodigoLan(codigoConexaoLan ?? '');
    final codigoFinal =
        codigoNormalizado.isEmpty ? null : codigoNormalizado;

    if (!criarEstruturaPadrao) {
      final novaCampanha = CampanhaMestre(
        id: id,
        nome: nome.trim().isEmpty ? 'Nova Campanha T20' : nome.trim(),
        descricao: descricao.trim(),
        patamar: patamar,
        codigoConexaoLan: codigoFinal,
        aventuras: const [],
      );

      emit(
        state.copyWith(
          campanhas: [...state.campanhas, novaCampanha],
          campanhaSelecionadaId: novaCampanha.id,
          aventuraSelecionadaId: null,
          sessaoSelecionadaId: null,
          mapaSelecionadoId: null,
          limparSelecaoContexto: true,
          limparTokenSelecionado: true,
          celulasAlcancaveisToken: const {},
        ),
      );
      return novaCampanha;
    }

    final avId = _nextId('av');
    final sesId = _nextId('ses');
    final mapId = _nextId('map');

    final reveladas = <Posicao2D>{
      for (int y = 0; y < 8; y++)
        for (int x = 0; x < 10; x++) Posicao2D(x, y),
    };

    final novoMapa = MapaBatalhaMestre(
      id: mapId,
      nome: 'Mapa Principal',
      largura: 10,
      altura: 8,
      celulasReveladas: reveladas,
    );

    final novaSessao = SessaoJogo(
      id: sesId,
      numero: 1,
      titulo: 'Sessão #01 — Início da Jornada',
      objetivoResumo: 'Reunir o grupo e introduzir o gancho da aventura.',
      mapaAtivoId: mapId,
      codigoSalaLan: codigoFinal ?? gerarCodigoLanSugerido(),
    );

    final novaAventura = AventuraMestre(
      id: avId,
      nome: 'Aventura 1: O Chamado',
      sinopse: descricao,
      sessoes: [novaSessao],
      mapas: [novoMapa],
    );

    final novaCampanha = CampanhaMestre(
      id: id,
      nome: nome.trim().isEmpty ? 'Nova Campanha T20' : nome.trim(),
      descricao: descricao.trim(),
      patamar: patamar,
      codigoConexaoLan: codigoFinal,
      aventuras: [novaAventura],
    );

    emit(
      state.copyWith(
        campanhas: [...state.campanhas, novaCampanha],
        campanhaSelecionadaId: novaCampanha.id,
        aventuraSelecionadaId: novaAventura.id,
        sessaoSelecionadaId: novaSessao.id,
        mapaSelecionadoId: novoMapa.id,
      ),
    );
    return novaCampanha;
  }

  void selecionarAventura(String aventuraId) {
    final camp = state.campanhaAtual;
    if (camp == null) return;
    final av = camp.aventuras.where((a) => a.id == aventuraId).firstOrNull;
    if (av == null) return;
    final primSessao = av.sessoes.firstOrNull;
    final primMapa = av.mapas.firstOrNull;

    emit(
      state.copyWith(
        campanhaSelecionadaId: camp.id,
        aventuraSelecionadaId: av.id,
        sessaoSelecionadaId: primSessao?.id,
        mapaSelecionadoId: primSessao?.mapaAtivoId ?? primMapa?.id,
        limparSelecaoContexto: true,
        limparTokenSelecionado: true,
        celulasAlcancaveisToken: const {},
      ),
    );
    unawaited(_sincronizarHostLanAtivo());
  }

  AventuraMestre? criarAventura({
    String? campanhaId,
    required String nome,
    String sinopse = '',
    bool criarSessaoPadrao = true,
  }) {
    final camp = campanhaId != null
        ? state.campanhas.where((c) => c.id == campanhaId).firstOrNull
        : state.campanhaAtual;
    if (camp == null) return null;

    final avId = _nextId('av');

    if (!criarSessaoPadrao) {
      final novaAv = AventuraMestre(
        id: avId,
        nome: nome.trim().isEmpty ? 'Nova Aventura' : nome.trim(),
        sinopse: sinopse.trim(),
        sessoes: const [],
        mapas: const [],
      );
      final campanhas = _substituirCampanha(
        camp.copyWith(aventuras: [...camp.aventuras, novaAv]),
      );
      emit(
        state.copyWith(
          campanhas: campanhas,
          campanhaSelecionadaId: camp.id,
          aventuraSelecionadaId: novaAv.id,
          sessaoSelecionadaId: null,
          mapaSelecionadoId: null,
          limparSelecaoContexto: true,
          limparTokenSelecionado: true,
          celulasAlcancaveisToken: const {},
        ),
      );
      return novaAv;
    }

    final sesId = _nextId('ses');
    final mapId = _nextId('map');

    final reveladas = <Posicao2D>{
      for (int y = 0; y < 8; y++)
        for (int x = 0; x < 10; x++) Posicao2D(x, y),
    };

    final novoMapa = MapaBatalhaMestre(
      id: mapId,
      nome: 'Mapa Tático 1',
      largura: 10,
      altura: 8,
      celulasReveladas: reveladas,
    );

    final novaSessao = SessaoJogo(
      id: sesId,
      numero: 1,
      titulo: 'Sessão #01 — ${nome.trim()}',
      objetivoResumo: sinopse.trim(),
      mapaAtivoId: mapId,
      codigoSalaLan: camp.codigoConexaoLan ?? gerarCodigoLanSugerido(),
    );

    final novaAv = AventuraMestre(
      id: avId,
      nome: nome.trim().isEmpty ? 'Nova Aventura' : nome.trim(),
      sinopse: sinopse.trim(),
      sessoes: [novaSessao],
      mapas: [novoMapa],
    );

    final campanhas = _substituirCampanha(
      camp.copyWith(aventuras: [...camp.aventuras, novaAv]),
    );
    emit(
      state.copyWith(
        campanhas: campanhas,
        campanhaSelecionadaId: camp.id,
        aventuraSelecionadaId: novaAv.id,
        sessaoSelecionadaId: novaSessao.id,
        mapaSelecionadoId: novoMapa.id,
      ),
    );
    return novaAv;
  }

  void selecionarSessao(String sessaoId) {
    final av = state.aventuraAtual;
    if (av == null) return;
    final ses = av.sessoes.where((s) => s.id == sessaoId).firstOrNull;
    if (ses == null) return;

    emit(
      state.copyWith(
        sessaoSelecionadaId: ses.id,
        mapaSelecionadoId: ses.mapaAtivoId ?? state.mapaSelecionadoId,
      ),
    );
    unawaited(_sincronizarHostLanAtivo());
  }

  SessaoJogo? criarSessao({
    String? campanhaId,
    String? aventuraId,
    required String titulo,
    String objetivoResumo = '',
  }) {
    final camp = campanhaId != null
        ? state.campanhas.where((c) => c.id == campanhaId).firstOrNull
        : state.campanhaAtual;
    if (camp == null) return null;

    final av = aventuraId != null
        ? camp.aventuras.where((a) => a.id == aventuraId).firstOrNull
        : state.aventuraAtual;
    if (av == null) return null;

    final proximoNumero = av.sessoes.length + 1;
    final novaSessao = SessaoJogo(
      id: _nextId('ses'),
      numero: proximoNumero,
      titulo: titulo.trim().isEmpty ? 'Sessão #$proximoNumero' : titulo.trim(),
      objetivoResumo: objetivoResumo.trim(),
      mapaAtivoId: av.mapas.firstOrNull?.id,
      elenco: av.sessoes.lastOrNull?.elenco ?? const [],
      codigoSalaLan: camp.codigoConexaoLan ?? gerarCodigoLanSugerido(),
    );

    final avAtualizada = av.copyWith(sessoes: [...av.sessoes, novaSessao]);
    final campAtualizada = camp.copyWith(
      aventuras: camp.aventuras
          .map((a) => a.id == av.id ? avAtualizada : a)
          .toList(),
    );

    emit(
      state.copyWith(
        campanhas: _substituirCampanha(campAtualizada),
        campanhaSelecionadaId: camp.id,
        aventuraSelecionadaId: av.id,
        sessaoSelecionadaId: novaSessao.id,
      ),
    );
    return novaSessao;
  }

  // ===========================================================================
  // 2. FRONTEND DE CONEXÃO LAN E CONVITE DE JOGADORES (ADR-004 UI + RF-M1)
  // ===========================================================================

  void alternarServidorLan() {
    final novoStatus = state.statusLan == StatusConexaoLan.desligado
        ? StatusConexaoLan.aguardandoJogadores
        : StatusConexaoLan.desligado;

    final codigoSala = codigoSalaLanAtivo;
    final logMsg = novoStatus == StatusConexaoLan.aguardandoJogadores
        ? '📡 [Host LAN] Sala aberta em ${state.ipHostLocal}:${state.portaHostLan} (Código: $codigoSala).'
        : '🔌 [Host LAN] Sala encerrada pelo Mestre.';

    if (novoStatus == StatusConexaoLan.desligado) {
      _timerSnapshotLan?.cancel();
      _timerSnapshotLan = null;
      _mapaPendenteSnapshotLan = null;
    }

    emit(
      state.copyWith(
        statusLan: novoStatus,
        logsRedeLan: _anexarLogRedeLan(logMsg),
      ),
    );

    if (_hostService != null) {
      if (novoStatus == StatusConexaoLan.aguardandoJogadores) {
        unawaited(_sincronizarHostLanAtivo());
      } else {
        unawaited(_hostService!.encerrar());
      }
    }
  }

  /// Define manualmente o código da sala LAN no formato `T20-XXXX`.
  /// Retorna `true` se o código for válido e aplicado.
  bool definirCodigoSalaLan(String codigo) {
    final ses = state.sessaoAtual;
    if (ses == null) return false;
    final normalizado = normalizarCodigoLan(codigo);
    if (!CodigoSalaLan.ehValido(normalizado)) return false;

    var campanhas = _substituirSessao(
      ses.copyWith(codigoSalaLan: normalizado),
    );
    if (campanhas == null) return false;
    final campAtual = state.campanhaAtual;
    if (campAtual != null &&
        campAtual.codigoConexaoLan != null &&
        campAtual.codigoConexaoLan!.isNotEmpty) {
      campanhas = campanhas
          .map(
            (c) => c.id == campAtual.id
                ? c.copyWith(codigoConexaoLan: normalizado)
                : c,
          )
          .toList();
    }
    emit(
      state.copyWith(
        campanhas: campanhas,
        logsRedeLan: _anexarLogRedeLan(
          '🔑 Código PIN da sala atualizado: $normalizado.',
        ),
      ),
    );
    unawaited(_sincronizarHostLanAtivo());
    return true;
  }

  void gerarNovoCodigoSalaLan() {
    definirCodigoSalaLan(gerarCodigoLanSugerido());
  }

  /// Recebe uma [SolicitacaoEntradaSessao] real ou via Loopback e coloca no
  /// elenco com status [StatusRevisaoFicha.pendente] para aprovação do Mestre.
  void receberSolicitacaoEntradaLan(
    SolicitacaoEntradaSessao solicitacao, {
    String? ipJogador,
  }) {
    final ses = state.sessaoAtual;
    if (ses == null) return;

    final codigoRecebido = normalizarCodigoLan(solicitacao.codigoSala);
    final codigoSessao = normalizarCodigoLan(ses.codigoSalaLan);
    final codigoCampanha = normalizarCodigoLan(
      state.campanhaAtual?.codigoConexaoLan ?? '',
    );
    if (codigoRecebido != codigoSessao &&
        (codigoCampanha.isEmpty || codigoRecebido != codigoCampanha)) {
      return;
    }

    if (solicitacao.snapshotPersonagem != null) {
      _snapshotsFichasLan[solicitacao.characterId] =
          solicitacao.snapshotPersonagem!;
      final rdSnap = (solicitacao.snapshotPersonagem!['rdTotal'] as num?)?.toInt() ??
          (solicitacao.snapshotPersonagem!['rdPadrao'] as num?)?.toInt();
      if (rdSnap != null && rdSnap >= 0) {
        _rdHeroisLan[solicitacao.characterId] = rdSnap;
      }
    }

    final ipFinal = ipJogador ?? solicitacao.ipRemoto ?? 'LAN';
    final entrada = solicitacao.toElencoEntry(
      statusRevisao: StatusRevisaoFicha.pendente,
      conectadoViaLan: true,
      ipJogador: ipFinal,
    );

    final existe = ses.elenco.any((e) => e.characterId == entrada.characterId);
    final novoElenco = existe
        ? ses.elenco
              .map((e) => e.characterId == entrada.characterId ? entrada : e)
              .toList()
        : [...ses.elenco, entrada];

    final campanhas = _substituirSessao(ses.copyWith(elenco: novoElenco));
    if (campanhas == null) return;

    emit(
      state.copyWith(
        campanhas: campanhas,
        logsRedeLan: _anexarLogRedeLan(
          '📩 [JOIN / LAN] ${entrada.nomeJogador} ($ipFinal) enviou a ficha "${entrada.nomePersonagem}" (Aguardando Revisão RF-M1).',
        ),
      ),
    );
  }

  /// Marca um jogador como desconectado no elenco quando o socket LAN cai ou fecha.
  void marcarJogadorDesconectadoLan(String characterId) {
    final ses = state.sessaoAtual;
    if (ses == null) return;

    final alvo = ses.elenco
        .where((e) => e.characterId == characterId)
        .firstOrNull;
    if (alvo == null || !alvo.conectadoViaLan) return;

    final novoElenco = ses.elenco
        .map(
          (e) => e.characterId == characterId
              ? e.copyWith(conectadoViaLan: false)
              : e,
        )
        .toList();

    final campanhas = _substituirSessao(ses.copyWith(elenco: novoElenco));
    if (campanhas == null) return;

    emit(
      state.copyWith(
        campanhas: campanhas,
        logsRedeLan: _anexarLogRedeLan(
          '🔌 [LAN] ${alvo.nomePersonagem} (${alvo.nomeJogador}) desconectou da sala.',
        ),
      ),
    );
  }

  /// Aplica atualização de PV/PM/Defesa enviada pelo Jogador conectado via LAN.
  void aplicarAtualizacaoPersonagemLan(AtualizacaoPersonagemSessao dto) {
    final ses = state.sessaoAtual;
    if (ses == null) return;

    if (dto.rdTotal != null && dto.rdTotal! >= 0) {
      _rdHeroisLan[dto.characterId] = dto.rdTotal!;
    }

    final novoElenco = ses.elenco.map((e) {
      if (e.characterId != dto.characterId) return e;
      return e.copyWith(
        classeResumo: dto.classeResumo ?? e.classeResumo,
        pvAtual: dto.pvAtual,
        pvMax: dto.pvMax,
        pmAtual: dto.pmAtual,
        pmMax: dto.pmMax,
        defesa: dto.defesa,
        deslocamentoMetros: dto.deslocamentoMetros ?? e.deslocamentoMetros,
      );
    }).toList();

    final campanhas = _substituirSessao(ses.copyWith(elenco: novoElenco));
    if (campanhas != null) {
      emit(state.copyWith(campanhas: campanhas));
    }

    final mapa = state.mapaAtual;
    if (mapa == null) return;
    final temToken = mapa.tokens.any((t) => t.id == dto.characterId);
    if (!temToken) return;

    final novosTokens = mapa.tokens.map((t) {
      if (t.id != dto.characterId) return t;
      return t.copyWith(
        pvAtual: dto.pvAtual.clamp(0, dto.pvMax),
        pvMax: dto.pvMax,
        pmAtual: dto.pmAtual.clamp(0, dto.pmMax),
        pmMax: dto.pmMax,
        defesa: dto.defesa,
        deslocamentoMetros: dto.deslocamentoMetros ?? t.deslocamentoMetros,
        iniciativa: dto.iniciativa ?? t.iniciativa,
        condicoes: dto.condicoes ?? t.condicoes,
      );
    }).toList();

    final todosHeroisRolaram =
        mapa.aguardandoIniciativaJogadores &&
        novosTokens.where((t) => t.ehHeroi).every((t) => t.iniciativa != null);

    if (todosHeroisRolaram) {
      final primeiro = _primeiroTokenAptoRodada1(novosTokens);
      _atualizarMapaAtual(
        mapa.copyWith(
          tokens: novosTokens,
          rodadaCombate: 1,
          tokenTurnoAtualId: primeiro?.id,
          aguardandoIniciativaJogadores: false,
          acoesPadraoRestantes: 1,
          acoesMovimentoRestantes: 1,
        ),
      );
      return;
    }

    _atualizarMapaAtual(mapa.copyWith(tokens: novosTokens));
  }

  /// RF-M1: Aprova, solicita alterações ou recusa a ficha de um jogador da sessão.
  void atualizarStatusRevisaoFicha(
    String characterId,
    StatusRevisaoFicha novoStatus, {
    String? notaRevisao,
  }) {
    final ses = state.sessaoAtual;
    if (ses == null) return;

    ElencoSessaoEntry? heroiAprovado;
    final novoElenco = ses.elenco.map((e) {
      if (e.characterId == characterId) {
        final atualizado = e.copyWith(
          statusRevisao: novoStatus,
          notaRevisao: notaRevisao,
        );
        if (novoStatus == StatusRevisaoFicha.aprovada) {
          heroiAprovado = atualizado;
        }
        return atualizado;
      }
      return e;
    }).toList();

    _atualizarSessaoAtual(ses.copyWith(elenco: novoElenco));

    if (heroiAprovado != null) {
      adicionarHeroiNoMapa(heroiAprovado!);
    }

    if (_hostService != null) {
      unawaited(
        _hostService!.notificarRevisaoFicha(
          characterId,
          novoStatus,
          notaRevisao: notaRevisao,
        ),
      );
      final mapa = state.mapaAtual;
      if (mapa != null && state.statusLan != StatusConexaoLan.desligado) {
        unawaited(
          _hostService!.publicarSnapshotMesa(
            _criarSnapshotLanSeguro(mapa),
          ),
        );
      }
    }
  }

  /// Envia uma nota do Mestre para o jogador conectado via LAN sem alterar seu status de aprovação.
  void enviarNotaParaJogadorLan(String characterId, String nota) {
    final ses = state.sessaoAtual;
    if (ses == null) return;
    final notaLimpa = nota.trim();
    if (notaLimpa.isEmpty) return;

    ElencoSessaoEntry? alvo;
    final novoElenco = ses.elenco.map((e) {
      if (e.characterId == characterId) {
        alvo = e.copyWith(notaRevisao: notaLimpa);
        return alvo!;
      }
      return e;
    }).toList();

    if (alvo == null) return;
    _atualizarSessaoAtual(ses.copyWith(elenco: novoElenco));
    if (_hostService != null) {
      unawaited(
        _hostService!.notificarRevisaoFicha(
          characterId,
          alvo!.statusRevisao,
          notaRevisao: notaLimpa,
        ),
      );
    }
  }

  void removerPersonagemDaSessao(String characterId) {
    final ses = state.sessaoAtual;
    if (ses == null) return;
    _atualizarSessaoAtual(
      ses.copyWith(
        elenco: ses.elenco.where((e) => e.characterId != characterId).toList(),
      ),
    );
  }

  // ===========================================================================
  // 3. MAPAS DE BATALHA, IMAGEM DE FUNDO E MOVIMENTAÇÃO NO GRID (RF-M6, RF-M7)
  // ===========================================================================

  void selecionarMapa(String mapaId) {
    // Migra automaticamente efeitos de duração "dia" e "permanente" dos heróis do mapa anterior
    // para o novo mapa, evitando que o jogador precise gastar PM de novo ao trocar de mapa!
    final mapaAnterior = state.mapaAtual;
    final efeitosPersistentesPorHeroi = <String, List<EfeitoTokenMapa>>{};
    if (mapaAnterior != null && mapaAnterior.id != mapaId) {
      for (final tok in mapaAnterior.tokens) {
        if (!tok.ehHeroi) continue;
        final persistentes = tok.efeitos
            .where((e) => e.ativo && e.persisteEntreMapas)
            .toList();
        if (persistentes.isNotEmpty) {
          efeitosPersistentesPorHeroi[tok.id] = persistentes;
        }
      }
    }

    final ses = state.sessaoAtual;
    var campanhas = (ses != null
            ? _substituirSessao(ses.copyWith(mapaAtivoId: mapaId))
            : null) ??
        state.campanhas;

    if (efeitosPersistentesPorHeroi.isNotEmpty) {
      campanhas = campanhas.map((camp) {
        final novasAventuras = camp.aventuras.map((av) {
          final novosMapas = av.mapas.map((m) {
            if (m.id != mapaId) return m;
            final novosTokens = m.tokens.map((t) {
              final extras = efeitosPersistentesPorHeroi[t.id];
              if (extras == null || extras.isEmpty) return t;
              final idsExistentes = t.efeitos.map((e) => e.id).toSet();
              final faltantes =
                  extras.where((e) => !idsExistentes.contains(e.id)).toList();
              if (faltantes.isEmpty) return t;
              return t.copyWith(efeitos: [...t.efeitos, ...faltantes]);
            }).toList();
            return m.copyWith(tokens: novosTokens);
          }).toList();
          return av.copyWith(mapas: novosMapas);
        }).toList();
        return camp.copyWith(aventuras: novasAventuras);
      }).toList();
    }

    emit(
      state.copyWith(
        campanhas: campanhas,
        mapaSelecionadoId: mapaId,
        limparTokenSelecionado: true,
        celulasAlcancaveisToken: const {},
        custosMovimentoToken: const {},
      ),
    );
    final mapa = state.mapaAtual;
    if (mapa != null &&
        _hostService != null &&
        state.statusLan != StatusConexaoLan.desligado) {
      unawaited(
        _hostService!.publicarSnapshotMesa(
          _criarSnapshotLanSeguro(mapa),
        ),
      );
    }
  }

  /// Fim de Cena no Modo Mestre: remove efeitos de duração 'cena', 'sustentada' e 'rodadas'
  /// de todos os tokens do mapa atual, MANTENDO efeitos de 'dia' e 'permanente'.
  void encerrarCenaNoMapa() {
    final mapa = state.mapaAtual;
    if (mapa == null) return;
    int removidos = 0;
    final novosTokens = mapa.tokens.map((t) {
      final mantidos = t.efeitos.where((e) => e.persisteEntreMapas).toList();
      removidos += t.efeitos.length - mantidos.length;
      return t.copyWith(efeitos: mantidos);
    }).toList();
    final msg =
        '🎬 Fim de Cena: $removidos efeito(s) de cena/rodadas encerrado(s) (efeitos de 1 Dia mantidos).';
    _atualizarMapaAtual(
      _anexarLogCombateMapa(mapa.copyWith(tokens: novosTokens), msg),
    );
  }

  /// Fim de Dia (Descanso) no Modo Mestre: remove efeitos de 'cena', 'sustentada', 'rodadas'
  /// e 'dia' de TODOS os mapas da campanha atual, MANTENDO apenas 'permanente'.
  void encerrarDiaNaSessao() {
    final campAtual = state.campanhaAtual;
    if (campAtual == null) return;
    int removidos = 0;
    final novasCampanhas = state.campanhas.map((c) {
      if (c.id != campAtual.id) return c;
      final novasAventuras = c.aventuras.map((av) {
        final novosMapas = av.mapas.map((m) {
          final novosTokens = m.tokens.map((t) {
            final mantidos =
                t.efeitos.where((e) => e.duracao == 'permanente').toList();
            removidos += t.efeitos.length - mantidos.length;
            return t.copyWith(efeitos: mantidos);
          }).toList();
          return m.copyWith(tokens: novosTokens);
        }).toList();
        return av.copyWith(mapas: novosMapas);
      }).toList();
      return c.copyWith(aventuras: novasAventuras);
    }).toList();
    emit(state.copyWith(campanhas: novasCampanhas));
    final mapa = state.mapaAtual;
    if (mapa != null) {
      final msg =
          '🌙 Fim de Dia (Descanso): $removidos efeito(s) de cena/dia encerrado(s).';
      _atualizarMapaAtual(_anexarLogCombateMapa(mapa, msg));
    }
  }

  void criarMapa({
    required String nome,
    required int largura,
    required int altura,
    PresetFundoMapa preset = PresetFundoMapa.masmorraPedra,
    String? imagemCaminhoLocal,
    double opacidadeGrid = 0.35,
    bool gridVisivel = true,
    double ajusteOffsetX = 0.0,
    double ajusteOffsetY = 0.0,
    double ajusteEscala = 1.0,
    double ajusteRotacaoGraus = 0.0,
    String? corFundoHex,
    String notas = '',
    bool comecarComTudoOculto = false,
    Map<Posicao2D, TipoTerreno> terrenos = const {},
    Map<Posicao2D, String> perigosCelulas = const {},
    Map<Posicao2D, int> coresCelulas = const {},
  }) {
    final av = state.aventuraAtual;
    if (av == null) return;

    final id = _nextId('map');
    final l = largura.clamp(4, 30);
    final a = altura.clamp(4, 30);

    final reveladas = comecarComTudoOculto
        ? const <Posicao2D>{}
        : <Posicao2D>{
            for (int y = 0; y < a; y++)
              for (int x = 0; x < l; x++) Posicao2D(x, y),
          };

    // Posiciona automaticamente o elenco aprovado da sessão atual no novo mapa
    final tokensIniciais = <TokenNoMapa>[];
    final elenco = state.sessaoAtual?.elenco ?? const [];
    int idxY = 1;
    for (final e in elenco.where(
      (el) => el.statusRevisao == StatusRevisaoFicha.aprovada,
    )) {
      tokensIniciais.add(
        TokenNoMapa(
          id: e.characterId,
          nome: e.nomePersonagem,
          posicao: Posicao2D(1, idxY.clamp(0, a - 1)),
          ehHeroi: true,
          pvAtual: e.pvAtual,
          pvMax: e.pvMax,
          deslocamentoMetros: e.deslocamentoMetros,
          retrato: e.retrato,
          iconeRaca: e.iconeRaca,
          visibilidade: const ParaTodos(),
        ),
      );
      idxY++;
    }

    final terrenosValidos = Map<Posicao2D, TipoTerreno>.fromEntries(
      terrenos.entries.where(
        (e) =>
            e.value != TipoTerreno.normal &&
            e.key.x >= 0 &&
            e.key.x < l &&
            e.key.y >= 0 &&
            e.key.y < a,
      ),
    );
    final perigosValidos = Map<Posicao2D, String>.fromEntries(
      perigosCelulas.entries.where(
        (e) =>
            terrenosValidos[e.key] == TipoTerreno.perigo &&
            e.value.trim().isNotEmpty,
      ),
    );
    final coresValidas = Map<Posicao2D, int>.fromEntries(
      coresCelulas.entries.where(
        (e) => e.key.x >= 0 && e.key.x < l && e.key.y >= 0 && e.key.y < a,
      ),
    );

    final novoMapa = MapaBatalhaMestre(
      id: id,
      nome: nome.trim().isEmpty ? 'Novo Mapa Tático' : nome.trim(),
      largura: l,
      altura: a,
      presetFundo: imagemCaminhoLocal != null
          ? PresetFundoMapa.imagemCustomizada
          : preset,
      imagemCaminhoLocal: imagemCaminhoLocal,
      opacidadeGrid: opacidadeGrid.clamp(0.05, 1.0),
      gridVisivel: gridVisivel,
      ajusteOffsetX: ajusteOffsetX,
      ajusteOffsetY: ajusteOffsetY,
      ajusteEscala: ajusteEscala,
      ajusteRotacaoGraus: ajusteRotacaoGraus,
      corFundoHex: corFundoHex,
      notas: notas.trim(),
      terrenos: terrenosValidos,
      perigosCelulas: perigosValidos,
      coresCelulas: coresValidas,
      celulasReveladas: reveladas,
      tokens: tokensIniciais,
    );

    _atualizarAventuraAtual(
      av.copyWith(mapas: [...av.mapas, novoMapa]),
      mapaSelecionadoId: novoMapa.id,
    );
    final camp = state.campanhaAtual;
    if (camp != null) {
      enviarMapaParaCampanha(campanhaId: camp.id, mapa: novoMapa);
    }
  }

  void definirImagemFundoMapa(String caminhoImagem) {
    final mapa = state.mapaAtual;
    if (mapa == null) return;
    _atualizarMapaAtual(
      mapa.copyWith(
        imagemCaminhoLocal: caminhoImagem,
        presetFundo: PresetFundoMapa.imagemCustomizada,
      ),
    );
  }

  void selecionarFerramentaMapa(FerramentaMapaMestre ferramenta) {
    emit(
      state.copyWith(
        ferramentaMapa: ferramenta,
        limparTokenSelecionado: true,
        celulasAlcancaveisToken: const {},
      ),
    );
  }

  void selecionarPincelTerreno(TipoTerreno terreno) {
    emit(state.copyWith(pincelTerreno: terreno));
  }

  void selecionarCondicaoPerigoPincel(String condicao) {
    final limpo = condicao.trim();
    if (limpo.isEmpty) return;
    emit(
      state.copyWith(
        pincelTerreno: TipoTerreno.perigo,
        condicaoPerigoPincel: limpo,
      ),
    );
  }

  /// RF-M7: Alterna entre a Visão do Mestre e o Preview "Ver como Jogador".
  void alternarVisaoMestreJogador() {
    final novoPapel = state.estaEmPreviewJogador
        ? const VisaoMestre()
        : const VisaoMestreComoJogador();
    emit(state.copyWith(papelVisualizacao: novoPapel));
  }

  void adicionarHeroiNoMapa(ElencoSessaoEntry heroi, {Posicao2D? posicao}) {
    final mapa = state.mapaAtual;
    if (mapa == null) return;

    final jaExiste = mapa.tokens.any((t) => t.id == heroi.characterId);
    if (jaExiste && posicao == null) return;

    final posFinal =
        posicao ??
        Posicao2D(1, (mapa.tokens.length + 1).clamp(0, mapa.altura - 1));

    final novoToken = TokenNoMapa(
      id: heroi.characterId,
      nome: heroi.nomePersonagem,
      posicao: posFinal,
      ehHeroi: true,
      tipo: TipoCombatenteMapa.heroi,
      pvAtual: heroi.pvAtual,
      pvMax: heroi.pvMax,
      pmAtual: heroi.pmAtual,
      pmMax: heroi.pmMax,
      defesa: heroi.defesa,
      deslocamentoMetros: heroi.deslocamentoMetros,
      retrato: heroi.retrato,
      iconeRaca: heroi.iconeRaca,
      visibilidade: const ParaTodos(),
    );

    final novosTokens = [
      ...mapa.tokens.where((t) => t.id != heroi.characterId),
      novoToken,
    ];

    _atualizarMapaAtual(mapa.copyWith(tokens: novosTokens));
  }

  void adicionarTokenCustomizadoNoMapa({
    required String nome,
    required bool ehHeroi,
    required int pvMax,
    int pmMax = 10,
    int defesa = 15,
    int? iniciativa,
    int tamanhoQuadrados = 1,
    TipoCombatenteMapa? tipo,
    bool ocultoParaJogadores = false,
    Posicao2D? posicao,
    int quantidade = 1,
  }) {
    final mapa = state.mapaAtual;
    if (mapa == null || quantidade <= 0) return;

    final nomeBase = nome.trim().isEmpty ? 'Combatente' : nome.trim();
    final posicoesLivres = _sortearPosicoesLivres(
      mapa,
      quantidade: quantidade,
      span: tamanhoQuadrados,
      ehHeroi: ehHeroi,
      preferida: posicao,
    );
    final tipoFinal =
        tipo ??
        (ehHeroi ? TipoCombatenteMapa.heroi : TipoCombatenteMapa.inimigo);
    final visFinal = ocultoParaJogadores
        ? const SomenteMestre()
        : const ParaTodos();

    final novosTokens = <TokenNoMapa>[];
    for (int i = 0; i < quantidade; i++) {
      novosTokens.add(
        TokenNoMapa(
          id: _nextId('tok'),
          nome: quantidade > 1 ? '$nomeBase #${i + 1}' : nomeBase,
          posicao: posicoesLivres[i],
          ehHeroi: ehHeroi,
          tipo: tipoFinal,
          pvAtual: pvMax,
          pvMax: pvMax,
          pmAtual: pmMax,
          pmMax: pmMax,
          defesa: defesa,
          iniciativa: iniciativa,
          tamanhoQuadrados: tamanhoQuadrados,
          visibilidade: visFinal,
        ),
      );
    }

    _atualizarMapaAtual(
      mapa.copyWith(tokens: [...mapa.tokens, ...novosTokens]),
    );
  }

  /// Sorteia posições livres no mapa evitando sobreposição com tokens existentes,
  /// obstáculos e empilhamento entre múltiplas instâncias adicionadas juntas.
  List<Posicao2D> _sortearPosicoesLivres(
    MapaBatalhaMestre mapa, {
    required int quantidade,
    required int span,
    required bool ehHeroi,
    Posicao2D? preferida,
    Random? random,
  }) {
    final rng = random ?? Random();
    final int spanClamped =
        span.clamp(1, max<int>(1, min<int>(mapa.largura, mapa.altura))).toInt();
    final int maxX = max<int>(0, mapa.largura - spanClamped);
    final int maxY = max<int>(0, mapa.altura - spanClamped);
    final ocupadas = <Posicao2D>{};
    for (final t in mapa.tokens) {
      final ts = t.tamanhoQuadrados.clamp(1, max(1, mapa.largura));
      for (int dx = 0; dx < ts; dx++) {
        for (int dy = 0; dy < ts; dy++) {
          ocupadas.add(Posicao2D(t.posicao.x + dx, t.posicao.y + dy));
        }
      }
    }

    bool areaLivre(Posicao2D origem) {
      if (origem.x < 0 || origem.y < 0 || origem.x > maxX || origem.y > maxY) {
        return false;
      }
      for (int dx = 0; dx < spanClamped; dx++) {
        for (int dy = 0; dy < spanClamped; dy++) {
          final c = Posicao2D(origem.x + dx, origem.y + dy);
          if (ocupadas.contains(c) ||
              mapa.terrenos[c] == TipoTerreno.obstaculo) {
            return false;
          }
        }
      }
      return true;
    }

    void marcar(Posicao2D origem) {
      for (int dx = 0; dx < spanClamped; dx++) {
        for (int dy = 0; dy < spanClamped; dy++) {
          ocupadas.add(Posicao2D(origem.x + dx, origem.y + dy));
        }
      }
    }

    final int xMinPref = ehHeroi
        ? 0
        : min<int>(max<int>(3, mapa.largura ~/ 2), maxX);
    final int xMaxPref = ehHeroi ? min<int>(2, maxX) : maxX;
    final candidatosPref = <Posicao2D>[
      for (int x = xMinPref; x <= xMaxPref; x++)
        for (int y = 0; y <= maxY; y++) Posicao2D(x, y),
    ]..shuffle(rng);
    final candidatosTodos = <Posicao2D>[
      for (int x = 0; x <= maxX; x++)
        for (int y = 0; y <= maxY; y++) Posicao2D(x, y),
    ]..shuffle(rng);

    final escolhidos = <Posicao2D>[];
    for (int i = 0; i < quantidade; i++) {
      Posicao2D? pos;
      if (i == 0 && preferida != null) {
        final pref = Posicao2D(
          preferida.x.clamp(0, maxX).toInt(),
          preferida.y.clamp(0, maxY).toInt(),
        );
        if (areaLivre(pref)) pos = pref;
      }
      pos ??= candidatosPref.where(areaLivre).firstOrNull;
      pos ??= candidatosTodos.where(areaLivre).firstOrNull;
      pos ??= Posicao2D(
        (preferida?.x ?? maxX).clamp(0, maxX).toInt(),
        (preferida?.y ?? maxY).clamp(0, maxY).toInt(),
      );
      escolhidos.add(pos);
      marcar(pos);
    }
    return escolhidos;
  }

  /// Adiciona uma ou mais instâncias de uma ameaça do Bestiário vinculadas à sua ficha [Monstro].
  /// Quando [apenasMapaSessao] é `true`, insere exclusivamente no mapa conectado à sessão ativa
  /// (`state.mapaConectadoSessao`), retornando `false` caso a sessão não tenha mapa vinculado.
  bool adicionarAmeacaNoMapa(
    Monstro monstro, {
    Posicao2D? posicao,
    bool ocultoParaJogadores = true,
    int quantidade = 1,
    bool apenasMapaSessao = false,
  }) {
    final mapa = apenasMapaSessao
        ? state.mapaConectadoSessao
        : state.mapaAtual;
    if (mapa == null || quantidade <= 0) return false;

    final combatenteBase = CombatenteMonstro.doMonstro(monstro);
    final posicoesLivres = _sortearPosicoesLivres(
      mapa,
      quantidade: quantidade,
      span: monstro.tamanhoQuadrados,
      ehHeroi: false,
      preferida: posicao,
    );
    final visFinal = ocultoParaJogadores
        ? const SomenteMestre()
        : const ParaTodos();

    final novosTokens = <TokenNoMapa>[];
    for (int i = 0; i < quantidade; i++) {
      novosTokens.add(
        TokenNoMapa(
          id: _nextId('tok_mon'),
          nome: quantidade > 1 ? '${monstro.nome} #${i + 1}' : monstro.nome,
          posicao: posicoesLivres[i],
          ehHeroi: false,
          tipo: TipoCombatenteMapa.inimigo,
          pvAtual: monstro.pvMax,
          pvMax: monstro.pvMax,
          pmAtual: monstro.pmMax,
          pmMax: monstro.pmMax,
          defesa: monstro.defesa,
          tamanhoQuadrados: monstro.tamanhoQuadrados,
          iniciativa: monstro.iniciativa,
          deslocamentoMetros: combatenteBase.deslocamentoMetros,
          visibilidade: visFinal,
          monstroId: monstro.id,
          monstro: monstro,
        ),
      );
    }

    _atualizarMapaAtual(
      mapa.copyWith(tokens: [...mapa.tokens, ...novosTokens]),
    );
    return true;
  }

  /// RF-M7: Revela ou oculta um token específico no mapa para os jogadores.
  void alternarVisibilidadeToken(String tokenId) {
    final mapa = state.mapaAtual;
    if (mapa == null) return;

    final novosTokens = mapa.tokens.map((t) {
      if (t.id == tokenId) {
        final novaVis = t.visivelParaJogadores
            ? const SomenteMestre()
            : const ParaTodos();
        return t.copyWith(visibilidade: novaVis);
      }
      return t;
    }).toList();

    _atualizarMapaAtual(mapa.copyWith(tokens: novosTokens));
  }

  void removerTokenDoMapa(String tokenId) {
    final mapa = state.mapaAtual;
    if (mapa == null) return;
    final restantes = mapa.tokens.where((t) => t.id != tokenId).toList();
    String? proximoTurno = mapa.tokenTurnoAtualId;
    var limparTurno = false;
    if (mapa.tokenTurnoAtualId == tokenId) {
      if (restantes.isEmpty) {
        proximoTurno = null;
        limparTurno = true;
      } else {
        final ordenados = ordenarTokensPorIniciativa(mapa.tokens);
        final idx = ordenados.indexWhere((t) => t.id == tokenId);
        final candidatas = ordenados.where((t) => t.id != tokenId).toList();
        proximoTurno =
            candidatas[idx >= 0 && idx < candidatas.length ? idx : 0].id;
      }
    }
    final campanhas = _substituirMapa(
      mapa.copyWith(
        tokens: restantes,
        tokenTurnoAtualId: proximoTurno,
        limparTurnoAtual: limparTurno,
      ),
    );
    if (campanhas == null) return;
    final limparSel = state.tokenSelecionadoParaMoverId == tokenId;
    emit(
      state.copyWith(
        campanhas: campanhas,
        limparTokenSelecionado: limparSel,
        celulasAlcancaveisToken: limparSel ? const {} : null,
        custosMovimentoToken: limparSel ? const {} : null,
      ),
    );
  }

  /// Seleciona um token no mapa e calcula seu alcance tático usando `MovimentoEngine` (R73).
  void aoClicarTokenNoMapa(TokenNoMapa token) {
    final mapa = state.mapaAtual;
    if (mapa == null) return;

    if (state.tokenSelecionadoParaMoverId == token.id) {
      emit(
        state.copyWith(
          limparTokenSelecionado: true,
          celulasAlcancaveisToken: const {},
          custosMovimentoToken: const {},
        ),
      );
      return;
    }

    // Se estiver em modo Movimento Livre do Mestre, todas as células livres são válidas
    if (state.movimentoLivreMestre) {
      final ocupadas = <Posicao2D>{
        for (final t in mapa.tokens)
          if (t.id != token.id)
            ...t.posicao.celulasOcupadas(t.tamanhoQuadrados),
      };
      final span = token.tamanhoQuadrados;
      final todasLivres = <Posicao2D>{
        for (int y = 0; y <= max(0, mapa.altura - span); y++)
          for (int x = 0; x <= max(0, mapa.largura - span); x++)
            if (!Posicao2D(x, y)
                .celulasOcupadas(span)
                .any((c) => ocupadas.contains(c)))
              Posicao2D(x, y),
      };
      emit(
        state.copyWith(
          ferramentaMapa: FerramentaMapaMestre.moverPersonagens,
          tokenSelecionadoParaMoverId: token.id,
          celulasAlcancaveisToken: todasLivres,
          custosMovimentoToken: const {},
        ),
      );
      return;
    }

    // Em combate ativo (fora de Movimento Livre), só calcula alcance de movimento
    // para o token do turno atual que ainda possua Ação de Movimento ou Padrão.
    if (mapa.tokenTurnoAtualId != null) {
      final podeMoverEmCombate =
          mapa.tokenTurnoAtualId == token.id &&
          (mapa.acoesMovimentoRestantes > 0 || mapa.acoesPadraoRestantes > 0);
      if (!podeMoverEmCombate) {
        emit(
          state.copyWith(
            ferramentaMapa: FerramentaMapaMestre.moverPersonagens,
            tokenSelecionadoParaMoverId: token.id,
            celulasAlcancaveisToken: const {},
            custosMovimentoToken: const {},
          ),
        );
        return;
      }
    }

    // Cálculo tático oficial T20 via MovimentoEngine
    final posicoes = <String, Posicao2D>{
      for (final t in mapa.tokens) t.id: t.posicao,
    };
    final combatentes = <String, Combatente>{
      for (final t in mapa.tokens)
        t.id: t.monstro != null
            ? CombatenteMonstro.doMonstro(
                t.monstro!,
                idInstancia: t.id,
                time: t.ehHeroi ? TimeCombatente.heroi : TimeCombatente.inimigo,
                pvAtual: t.pvAtual,
                pmAtual: t.pmAtual,
              )
            : Combatente(
                id: t.id,
                nome: t.nome,
                time: t.ehHeroi ? TimeCombatente.heroi : TimeCombatente.inimigo,
                pvMax: t.pvMax,
                pvAtual: t.pvAtual,
                pmMax: t.pmMax,
                pmAtual: t.pmAtual,
                defesa: t.defesa,
                deslocamentoMetros: t.deslocamentoMetros,
                modIniciativa: t.iniciativa ?? 0,
                modLuta: 0,
                modPontaria: 0,
                modPercepcao: 0,
                modForca: 0,
                modDestreza: 0,
                modConstituicao: 0,
                tamanhoQuadrados: t.tamanhoQuadrados,
              ),
    };

    final deslocamentoEfetivo = _deslocamentoEfetivoToken(token);
    final gridMapa = mapa.comoGridMapa;
    final resultado = MovimentoEngine.calcularAlcancaveis(
      mapa: gridMapa,
      inicio: token.posicao,
      deslocamentoMaximoMetros: deslocamentoEfetivo,
      posicoesCombatentes: posicoes,
      combatentesPorId: combatentes,
      combatenteAtivoId: token.id,
    );
    final combatenteAtivo = combatentes[token.id];
    final avaliacoesTaticas = combatenteAtivo != null
        ? CalculadoraTaticaT20.avaliarPosicoesGrid(
            posHeroi: token.posicao,
            alcancaveis: resultado.destinosValidos,
            heroi: combatenteAtivo,
            todosCombatentes: combatentes.values.toList(),
            posicoes: posicoes,
            mapaGrid: gridMapa,
          )
        : const <Posicao2D, AvaliacaoPosicaoGrid>{};

    emit(
      state.copyWith(
        ferramentaMapa: FerramentaMapaMestre.moverPersonagens,
        tokenSelecionadoParaMoverId: token.id,
        celulasAlcancaveisToken: resultado.destinosValidos,
        custosMovimentoToken: resultado.custosMetros,
        avaliacoesTaticasToken: avaliacoesTaticas,
      ),
    );
  }

  /// Interação principal ao tocar em uma célula $(x, y)$ do Grid de Batalha.
  /// Move um token para [novaPos] respeitando os limites do grid e obstáculos.
  void moverToken(String tokenId, Posicao2D novaPos) {
    final mapa = state.mapaAtual;
    if (mapa == null) return;
    if (novaPos.x < 0 ||
        novaPos.y < 0 ||
        novaPos.x >= mapa.largura ||
        novaPos.y >= mapa.altura) {
      return;
    }

    final token = mapa.tokens.where((t) => t.id == tokenId).firstOrNull;
    if (token == null) return;

    final ocupadas = novaPos.celulasOcupadas(token.tamanhoQuadrados);
    final foraOuBloqueado = ocupadas.any(
      (c) =>
          c.x < 0 ||
          c.y < 0 ||
          c.x >= mapa.largura ||
          c.y >= mapa.altura ||
          mapa.terrenos[c] == TipoTerreno.obstaculo,
    );
    if (foraOuBloqueado) return;

    final novosTokens = mapa.tokens
        .map((t) => t.id == tokenId ? t.copyWith(posicao: novaPos) : t)
        .toList();
    _atualizarMapaAtual(mapa.copyWith(tokens: novosTokens));
  }

  /// Processa ações de mapa enviadas por um jogador via LAN após validação de identidade no Host.
  /// Valida de forma autoritativa: aprovação, Fog of War, colisão com outros tokens e alcance (MovimentoEngine),
  /// além de projeção de Áreas de Efeito T20 e lançamento de magias (`NdX + Mod`).
  void aplicarAcaoMapaJogadorLan(Map<String, dynamic> acao) {
    final tipo = acao['tipo']?.toString();
    final charId = acao['characterId']?.toString();
    final commandId = acao['commandId']?.toString();
    final turnRevRecebido = (acao['turnRev'] as num?)?.toInt();
    if (tipo == null || charId == null || charId.isEmpty) return;

    final ses = state.sessaoAtual;
    final entradaElenco = ses?.elenco
        .where(
          (e) =>
              e.characterId == charId &&
              e.statusRevisao == StatusRevisaoFicha.aprovada,
        )
        .firstOrNull;
    if (entradaElenco == null) {
      _responderComandoLan(
        charId,
        commandId,
        aceito: false,
        codigoErro: CodigoRejeicaoComandoLan.unauthorized,
        mensagem: 'Ficha não aprovada na sessão.',
      );
      return;
    }

    final mapa = state.mapaAtual;
    if (mapa == null) return;
    final token = mapa.tokens.where((t) => t.id == charId).firstOrNull;

    final dependeDeTurno =
        tipo == 'mover' ||
        tipo == 'lancar_magia' ||
        tipo == 'ataque_arma' ||
        tipo == 'passar_turno';
    if (dependeDeTurno &&
        turnRevRecebido != null &&
        mapa.tokenTurnoAtualId != null &&
        turnRevRecebido != _turnRev) {
      _responderComandoLan(
        charId,
        commandId,
        aceito: false,
        codigoErro: CodigoRejeicaoComandoLan.staleTurn,
        mensagem:
            'Estado de turno defasado (recebido $turnRevRecebido, atual $_turnRev). Sincronize e tente novamente.',
        retryable: true,
      );
      return;
    }

    if (tipo == 'limpar_area') {
      limparAreasEfeito(criadorId: charId);
      _responderComandoLan(charId, commandId, aceito: true);
      return;
    }

    if (tipo == 'projetar_area') {
      final formaStr = acao['forma']?.toString();
      final tipoArea = TipoArea.values.firstWhere(
        (e) => e.name == formaStr,
        orElse: () => TipoArea.esfera,
      );
      final tamanhoMetros =
          ((acao['tamanhoMetros'] as num?)?.toDouble() ?? 6.0).clamp(1.5, 60.0);
      final x = (acao['x'] as num?)?.toInt();
      final y = (acao['y'] as num?)?.toInt();
      final vx = (acao['vx'] as num?)?.toInt();
      final vy = (acao['vy'] as num?)?.toInt();
      final rotuloBruto = acao['rotulo']?.toString();
      final rotulo = (rotuloBruto != null && rotuloBruto.trim().isNotEmpty)
          ? SanitizadorLan.limparTexto(rotuloBruto, maxLen: 60)
          : '${entradaElenco.nomePersonagem} • ${tipoArea.name.toUpperCase()}';

      final posOrigem = token?.posicao ?? const Posicao2D(0, 0);
      final pontoAlvo = (x != null && y != null)
          ? Posicao2D(
              x.clamp(0, max(0, mapa.largura - 1)),
              y.clamp(0, max(0, mapa.altura - 1)),
            )
          : posOrigem;
      final verticeAlvo = (vx != null && vy != null)
          ? VerticeGrid(
              vx.clamp(1, max(1, mapa.largura - 1)),
              vy.clamp(1, max(1, mapa.altura - 1)),
            )
          : null;

      final calc = _geometriaGrid.calcularAreaTaticaNoMapa(
        mapa: mapa.comoGridMapa,
        posLancador: posOrigem,
        tipoArea: tipoArea,
        tamanhoMetros: tamanhoMetros,
        pontoAlvo: pontoAlvo,
        verticeAlvo: verticeAlvo,
      );

      final novaArea = AreaEfeitoAtivaLan(
        id: 'aoe_$charId',
        criadorId: charId,
        rotulo: rotulo,
        tipo: tipoArea,
        tamanhoMetros: tamanhoMetros,
        celulasAfetadas: calc.celulasArea,
        celulasBloqueadas: calc.celulasBloqueadas,
        centroVertice: calc.centroVertice,
        ehDoMestre: false,
      );
      final outras = state.areasEfeitoAtivas
          .where((a) => a.criadorId != charId)
          .toList();
      emit(state.copyWith(areasEfeitoAtivas: [...outras, novaArea]));
      _agendarPublicacaoSnapshotLan(mapa);
      _responderComandoLan(charId, commandId, aceito: true);
      return;
    }

    // Reação Defensiva T20 (infinitas por rodada enquanto houver PM; fora do turno, sem consumir ações)
    if (tipo == 'reacao_defensiva') {
      final nomeReacao = SanitizadorLan.limparTexto(
        acao['nomeReacao']?.toString() ?? 'Reação Defensiva',
        maxLen: 60,
        fallback: 'Reação Defensiva',
      );
      final custoPm = ((acao['custoPm'] as num?)?.toInt() ?? 0).clamp(0, 99);
      final pvReembolsado =
          ((acao['pvReembolsado'] as num?)?.toInt() ?? 0).clamp(0, 999);
      final aplicarCaido = acao['aplicarCaido'] == true;
      final resumoRaw = acao['resumo']?.toString();
      final resumo = (resumoRaw != null && resumoRaw.trim().isNotEmpty)
          ? SanitizadorLan.limparTexto(resumoRaw, maxLen: 140)
          : null;

      final novosTokens = mapa.tokens.map((t) {
        if (t.id != charId) return t;
        final novoPm = (t.pmAtual - custoPm).clamp(0, t.pmMax * 2);
        final novoPv = pvReembolsado > 0
            ? (t.pvAtual + pvReembolsado).clamp(0, t.pvMax)
            : t.pvAtual;
        final novasConds = aplicarCaido && !t.condicoes.contains('Caído')
            ? [...t.condicoes, 'Caído']
            : t.condicoes;
        return t.copyWith(
          pmAtual: novoPm,
          pvAtual: novoPv,
          condicoes: novasConds,
        );
      }).toList();

      final partes = <String>[
        '🛡️ ${entradaElenco.nomePersonagem} usou reação $nomeReacao',
        if (custoPm > 0) '(-$custoPm PM)',
        if (pvReembolsado > 0) '(+$pvReembolsado PV abatido)',
        if (aplicarCaido) '(Caído)',
        if (resumo != null) '— $resumo',
      ];
      final msgReacao = '${partes.join(' ')}.';
      _registrarEventoEstruturado(
        tipo: 'REACAO_DEFENSIVA',
        commandId: commandId,
        atorId: charId,
        atorNome: entradaElenco.nomePersonagem,
        resumo: msgReacao,
        dados: {
          'nomeReacao': nomeReacao,
          'custoPm': custoPm,
          'pvReembolsado': pvReembolsado,
          'aplicarCaido': aplicarCaido,
        },
      );
      final mapaAtualizado = _anexarLogCombateMapa(
        mapa.copyWith(tokens: novosTokens),
        msgReacao,
      );
      _atualizarMapaAtual(mapaAtualizado);
      emit(state.copyWith(logsRedeLan: _anexarLogRedeLan(msgReacao)));
      _responderComandoLan(charId, commandId, aceito: true);
      return;
    }

    if (tipo == 'passar_turno') {
      if (mapa.tokenTurnoAtualId != null && mapa.tokenTurnoAtualId == charId) {
        _registrarEventoEstruturado(
          tipo: 'TURNO_ENCERRADO',
          commandId: commandId,
          atorId: charId,
          atorNome: entradaElenco.nomePersonagem,
          resumo: '${entradaElenco.nomePersonagem} encerrou o turno.',
        );
        avancarTurno();
        _responderComandoLan(charId, commandId, aceito: true);
      } else {
        _responderComandoLan(
          charId,
          commandId,
          aceito: false,
          codigoErro: CodigoRejeicaoComandoLan.notYourTurn,
          mensagem: 'Não é o seu turno para encerrar.',
        );
      }
      return;
    }

    if (tipo == 'lancar_magia') {
      final magiaNome = SanitizadorLan.limparTexto(
        acao['magiaNome']?.toString() ?? 'Magia',
        maxLen: 60,
        fallback: 'Magia',
      );
      final alvosRawPre = (acao['alvosIds'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toSet();
      final alcanceMagiaMax = (acao['alcanceMetros'] as num?)?.toDouble();
      if (token != null && alcanceMagiaMax != null && alcanceMagiaMax.isFinite) {
        double? distMagia;
        final px = (acao['pontoAlvoX'] as num?)?.toInt();
        final py = (acao['pontoAlvoY'] as num?)?.toInt();
        if (px != null && py != null) {
          distMagia = token.posicao.distanciaMetrosAreas(
            Posicao2D(px, py),
            tamanhoEsta: token.tamanhoQuadrados,
            tamanhoOutra: 1,
          );
        } else {
          final alvoMagia = mapa.tokens
              .where((t) => alvosRawPre.contains(t.id))
              .firstOrNull;
          if (alvoMagia != null) {
            distMagia = token.posicao.distanciaMetrosAreas(
              alvoMagia.posicao,
              tamanhoEsta: token.tamanhoQuadrados,
              tamanhoOutra: alvoMagia.tamanhoQuadrados,
            );
          }
        }
        if (distMagia != null && distMagia > alcanceMagiaMax + 0.001) {
          final aviso =
              '⚠️ ${entradaElenco.nomePersonagem}: $magiaNome fora de alcance (${distMagia.toStringAsFixed(1)}m > ${alcanceMagiaMax.toStringAsFixed(1)}m)!';
          _atualizarMapaAtual(_anexarLogCombateMapa(mapa, aviso));
          emit(state.copyWith(logsRedeLan: _anexarLogRedeLan(aviso)));
          _responderComandoLan(
            charId,
            commandId,
            aceito: false,
            codigoErro: CodigoRejeicaoComandoLan.outOfRange,
            mensagem: aviso,
          );
          return;
        }
      }

      final ehAcaoMovimento = acao['ehAcaoMovimento'] == true;
      final ehAcaoLivreOuReacao = acao['ehAcaoLivreOuReacao'] == true;
      final aplicacaoAcao = ehAcaoLivreOuReacao
          ? (ok: true, novoMapa: mapa, motivo: null)
          : _consumirAcaoEmCombate(
              mapa,
              charId,
              movimento: ehAcaoMovimento,
            );
      if (!aplicacaoAcao.ok) {
        final codigoErro = _classificarErroAcaoCombate(
          mapa,
          charId,
          movimento: ehAcaoMovimento,
        );
        final aviso = '⚠️ ${entradaElenco.nomePersonagem}: ${aplicacaoAcao.motivo}';
        _atualizarMapaAtual(_anexarLogCombateMapa(mapa, aviso));
        emit(state.copyWith(logsRedeLan: _anexarLogRedeLan(aviso)));
        _responderComandoLan(
          charId,
          commandId,
          aceito: false,
          codigoErro: codigoErro,
          mensagem: aplicacaoAcao.motivo ?? 'Sem ação disponível.',
        );
        return;
      }

      final custoPm = ((acao['custoPm'] as num?)?.toInt() ?? 1).clamp(0, 99);
      final expressaoDados = SanitizadorLan.limparTexto(
        acao['expressaoDados']?.toString() ?? '1d6',
        maxLen: 40,
        fallback: '1d6',
      );
      final valorRolado =
          ((acao['valorRolado'] as num?)?.toInt() ?? 0).clamp(0, 999);
      final ehCura = acao['ehCura'] == true;
      final aplicarAutomatico = acao['aplicarAutomatico'] == true;
      final rotuloAreaRaw = acao['rotuloArea']?.toString();
      final rotuloArea = rotuloAreaRaw == null
          ? null
          : SanitizadorLan.limparTexto(rotuloAreaRaw, maxLen: 60);
      final alvosRaw = (acao['alvosIds'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toSet();

      final areaDoJogador = state.areasEfeitoAtivas
          .where((a) => a.criadorId == charId)
          .firstOrNull;
      final alvosPorArea =
          (areaDoJogador != null && areaDoJogador.celulasAfetadas.isNotEmpty)
          ? tokensAfetadosPelaArea(areaDoJogador).map((t) => t.id).toSet()
          : const <String>{};
      final alvosValidosIds = mapa.tokens
          .where((t) => alvosPorArea.contains(t.id) || alvosRaw.contains(t.id))
          .map((t) => t.id)
          .toList();

      final modoAplicacao = acao['modoAplicacao']?.toString() ?? 'dano_cura';
      final resumoEfeitoRaw = acao['resumoEfeito']?.toString();
      final resumoEfeito = (resumoEfeitoRaw != null && resumoEfeitoRaw.trim().isNotEmpty)
          ? SanitizadorLan.limparTexto(resumoEfeitoRaw, maxLen: 120)
          : null;
      final ehBuff = acao['ehBuff'] != false;
      final condicaoRaw = acao['condicao']?.toString();
      final condicaoLimpa = (condicaoRaw != null && condicaoRaw.trim().isNotEmpty)
          ? SanitizadorLan.limparTexto(condicaoRaw, maxLen: 40)
          : null;
      final duracaoRodadas = (acao['duracaoRodadas'] as num?)?.toInt();
      final duracaoTipoLan = acao['duracaoTipo']?.toString() ??
          ((duracaoRodadas != null && duracaoRodadas > 0) ? 'rodadas' : 'cena');
      final cdMagia = (acao['cdMagia'] as num?)?.toInt();
      final resTipo = acao['resistenciaTipo']?.toString();
      final resEfeito = acao['resistenciaEfeito']?.toString().toLowerCase();
      final exigeResistenciaLan =
          cdMagia != null &&
          cdMagia > 0 &&
          resEfeito != null &&
          resEfeito.isNotEmpty &&
          resEfeito != 'nenhuma';

      var mapaPosAcao = aplicacaoAcao.novoMapa;
      if (custoPm > 0) {
        mapaPosAcao = mapaPosAcao.copyWith(
          tokens: mapaPosAcao.tokens
              .map(
                (t) => t.id == charId
                    ? t.copyWith(pmAtual: (t.pmAtual - custoPm).clamp(0, t.pmMax * 2))
                    : t,
              )
              .toList(),
        );
      }

      // Modo Efeito / Buff / Debuff / Condição na LAN: aplica EfeitoTokenMapa + condição (com teste de CD contra inimigos!)
      if (modoAplicacao == 'efeito') {
        final alvosEfeitoIds = alvosValidosIds.isEmpty ? [charId] : alvosValidosIds;
        final alvosSet = alvosEfeitoIds.toSet();
        final nomeEfeitoToken = resumoEfeito != null
            ? '$magiaNome ($resumoEfeito)'
            : magiaNome;
        final agoraMicros = DateTime.now().microsecondsSinceEpoch;
        final rngRes = Random();
        final logsResistencia = <String>[];
        final alvosEfetivamenteAfetados = <String>[];
        final novosTokens = mapaPosAcao.tokens.map((t) {
          if (!alvosSet.contains(t.id)) return t;
          if (exigeResistenciaLan && !t.ehHeroi) {
            final d20 = rngRes.nextInt(20) + 1;
            final bonusRes = t.bonusResistenciaPara(resTipo).clamp(-10, 40);
            final total = d20 + bonusRes;
            if (total >= cdMagia) {
              logsResistencia.add(
                '🛡️ ${t.nome} passou em ${resTipo ?? "Resistência"} (d20 $d20 + $bonusRes = $total ≥ CD $cdMagia) e resistiu a $magiaNome!',
              );
              return t;
            }
            logsResistencia.add(
              '🎯 ${t.nome} falhou em ${resTipo ?? "Resistência"} (d20 $d20 + $bonusRes = $total < CD $cdMagia)!',
            );
          }
          alvosEfetivamenteAfetados.add(t.id);
          final novoEfeito = EfeitoTokenMapa(
            id: 'ef_lan_${agoraMicros}_${t.id}',
            nome: nomeEfeitoToken,
            ehBuff: ehBuff,
            ativo: true,
            rodadasRestantes:
                (duracaoRodadas != null && duracaoRodadas > 0) ? duracaoRodadas : null,
            duracao: duracaoTipoLan,
          );
          final novasConds = (condicaoLimpa != null && !t.condicoes.contains(condicaoLimpa))
              ? [...t.condicoes, condicaoLimpa]
              : t.condicoes;
          return t.copyWith(
            efeitos: [...t.efeitos, novoEfeito],
            condicoes: novasConds,
          );
        }).toList();
        _obterStatsHeroi(charId).registrarMagia(custoPm: custoPm, dano: 0);
        final nomesAlvos = novosTokens
            .where((t) => alvosEfetivamenteAfetados.contains(t.id))
            .map((t) => t.nome)
            .join(', ');
        final detalheTxt = [
          ?resumoEfeito,
          if (condicaoLimpa != null) 'Condição: $condicaoLimpa',
        ].join(' • ');
        final msgEfeito =
            '✨ ${entradaElenco.nomePersonagem} lançou $magiaNome ($custoPm PM)${detalheTxt.isNotEmpty ? " [$detalheTxt]" : ""}${nomesAlvos.isNotEmpty ? " — afetou: $nomesAlvos" : " (resistido)"}.';
        _registrarEventoEstruturado(
          tipo: 'MAGIA_EFEITO_APLICADO',
          commandId: commandId,
          atorId: charId,
          atorNome: entradaElenco.nomePersonagem,
          alvosIds: alvosEfetivamenteAfetados,
          resumo: msgEfeito,
          dados: {
            'magiaNome': magiaNome,
            'custoPm': custoPm,
            'resumoEfeito': ?resumoEfeito,
            'condicao': ?condicaoLimpa,
          },
        );
        var mapaAtualizado = _anexarLogCombateMapa(
          mapaPosAcao.copyWith(tokens: novosTokens),
          msgEfeito,
        );
        for (final lr in logsResistencia) {
          mapaAtualizado = _anexarLogCombateMapa(mapaAtualizado, lr);
        }
        _atualizarMapaAtual(mapaAtualizado);
        emit(state.copyWith(logsRedeLan: _anexarLogRedeLan(msgEfeito)));
        _responderComandoLan(charId, commandId, aceito: true);
        return;
      }

      // Modo Utilidade / Narrativa (gasta PM + registra no log sem rolagem artificial)
      if (modoAplicacao == 'utilidade') {
        _obterStatsHeroi(charId).registrarMagia(custoPm: custoPm, dano: 0);
        final msgUtil =
            '✨ ${entradaElenco.nomePersonagem} lançou $magiaNome ($custoPm PM)${resumoEfeito != null ? " — $resumoEfeito" : ""}.';
        _registrarEventoEstruturado(
          tipo: 'MAGIA_UTILIDADE',
          commandId: commandId,
          atorId: charId,
          atorNome: entradaElenco.nomePersonagem,
          alvosIds: alvosValidosIds,
          resumo: msgUtil,
          dados: {'magiaNome': magiaNome, 'custoPm': custoPm},
        );
        final mapaAtualizado = _anexarLogCombateMapa(mapaPosAcao, msgUtil);
        _atualizarMapaAtual(mapaAtualizado);
        emit(state.copyWith(logsRedeLan: _anexarLogRedeLan(msgUtil)));
        _responderComandoLan(charId, commandId, aceito: true);
        return;
      }

      // Modo Invocação (Conjurar Monstro, Servo, etc.): spawna token aliado no mapa
      if (modoAplicacao == 'invocacao') {
        final nomeInvRaw = acao['nomeInvocacao']?.toString();
        final nomeInv = (nomeInvRaw != null && nomeInvRaw.trim().isNotEmpty)
            ? SanitizadorLan.limparTexto(nomeInvRaw, maxLen: 40)
            : 'Invocação ($magiaNome)';
        final px = (acao['pontoAlvoX'] as num?)?.toInt();
        final py = (acao['pontoAlvoY'] as num?)?.toInt();
        final posBase = (px != null && py != null)
            ? Posicao2D(
                px.clamp(0, max(0, mapaPosAcao.largura - 1)),
                py.clamp(0, max(0, mapaPosAcao.altura - 1)),
              )
            : (token != null
                ? Posicao2D(
                    (token.posicao.x + 1).clamp(0, max(0, mapaPosAcao.largura - 1)),
                    token.posicao.y,
                  )
                : const Posicao2D(0, 0));
        final pvInv = ((acao['pvInvocacao'] as num?)?.toInt() ?? 20).clamp(1, 500);
        final defInv = ((acao['defesaInvocacao'] as num?)?.toInt() ?? 0).clamp(0, 60);
        final tamInv = ((acao['tamanhoInvocacao'] as num?)?.toInt() ?? 1).clamp(1, 4);
        final novoTokenInv = TokenNoMapa(
          id: 'inv_${charId}_${DateTime.now().microsecondsSinceEpoch}',
          nome: nomeInv,
          ehHeroi: true,
          posicao: posBase,
          pvAtual: pvInv,
          pvMax: pvInv,
          defesa: defInv,
          tamanhoQuadrados: tamInv,
          iniciativa: token?.iniciativa ?? 10,
        );
        _obterStatsHeroi(charId).registrarMagia(custoPm: custoPm, dano: 0);
        final msgInv =
            '🐉 ${entradaElenco.nomePersonagem} conjurou $nomeInv via $magiaNome ($custoPm PM) em (${posBase.x}, ${posBase.y}).';
        _registrarEventoEstruturado(
          tipo: 'MAGIA_INVOCACAO',
          commandId: commandId,
          atorId: charId,
          atorNome: entradaElenco.nomePersonagem,
          resumo: msgInv,
          dados: {
            'magiaNome': magiaNome,
            'custoPm': custoPm,
            'nomeInvocacao': nomeInv,
          },
        );
        final mapaAtualizado = _anexarLogCombateMapa(
          mapaPosAcao.copyWith(tokens: [...mapaPosAcao.tokens, novoTokenInv]),
          msgInv,
        );
        _atualizarMapaAtual(mapaAtualizado);
        emit(state.copyWith(logsRedeLan: _anexarLogRedeLan(msgInv)));
        _responderComandoLan(charId, commandId, aceito: true);
        return;
      }

      final msgLog =
          '✨ ${entradaElenco.nomePersonagem} lançou $magiaNome ($custoPm PM • $expressaoDados = $valorRolado ${ehCura ? "Cura" : "Dano"})${alvosValidosIds.isNotEmpty ? " em ${alvosValidosIds.length} alvo(s)" : ""}.';

      // Modo Arena automático (cura ou magia sem resistência): aplica PV na hora!
      if (aplicarAutomatico && alvosValidosIds.isNotEmpty && valorRolado > 0) {
        final alvosSet = alvosValidosIds.toSet();
        int danoTotalMagia = 0;
        final novosTokens = mapaPosAcao.tokens.map((t) {
          if (!alvosSet.contains(t.id)) return t;
          final novoPv = ehCura
              ? (t.pvAtual + valorRolado).clamp(-100, t.pvMax * 2)
              : (t.pvAtual - valorRolado).clamp(-100, t.pvMax * 2);
          if (!ehCura) {
            danoTotalMagia += valorRolado;
            if (t.ehHeroi) {
              _obterStatsHeroi(t.id).registrarDanoRecebido(valorRolado);
            }
          }
          _sincronizarPvElenco(t.id, novoPv);
          return t.copyWith(pvAtual: novoPv);
        }).toList();
        _obterStatsHeroi(charId).registrarMagia(
          custoPm: custoPm,
          dano: danoTotalMagia,
        );
        _registrarEventoEstruturado(
          tipo: 'MAGIA_APLICADA',
          commandId: commandId,
          atorId: charId,
          atorNome: entradaElenco.nomePersonagem,
          alvosIds: alvosValidosIds,
          resumo: msgLog,
          dados: {
            'magiaNome': magiaNome,
            'custoPm': custoPm,
            'valorRolado': valorRolado,
            'ehCura': ehCura,
          },
        );
        final mapaAtualizado = _anexarLogCombateMapa(
          mapaPosAcao.copyWith(tokens: novosTokens),
          msgLog,
        );
        _atualizarMapaAtual(mapaAtualizado);
        emit(state.copyWith(logsRedeLan: _anexarLogRedeLan(msgLog)));
        _responderComandoLan(charId, commandId, aceito: true);
        _verificarFimDeCombateAutomatico(mapaAtualizado);
        return;
      }

      _obterStatsHeroi(charId).registrarMagia(custoPm: custoPm, dano: 0);

      // Magias com resistência / arbitragem do Mestre: enfileira na fila FIFO de arbitragem
      final resResumo = (resTipo != null && resTipo.isNotEmpty)
          ? '$resTipo${resEfeito != null && resEfeito.isNotEmpty ? " ($resEfeito)" : ""}'
          : null;
      final evento = EventoMagiaLanPendente(
        id: 'mag_lan_${DateTime.now().microsecondsSinceEpoch}',
        lancadorId: charId,
        lancadorNome: entradaElenco.nomePersonagem,
        magiaNome: magiaNome,
        custoPm: custoPm,
        expressaoDados: expressaoDados,
        valorRolado: valorRolado,
        ehCura: ehCura,
        rotuloArea: rotuloArea ?? areaDoJogador?.rotulo,
        alvosPendentesIds: alvosValidosIds,
        cdMagia: cdMagia,
        resistenciaResumo: resResumo,
      );

      _registrarEventoEstruturado(
        tipo: 'MAGIA_PENDENTE_ARBITRAGEM',
        commandId: commandId,
        atorId: charId,
        atorNome: entradaElenco.nomePersonagem,
        alvosIds: alvosValidosIds,
        resumo: msgLog,
        dados: {
          'magiaNome': magiaNome,
          'custoPm': custoPm,
          'valorRolado': valorRolado,
          'ehCura': ehCura,
        },
      );
      _atualizarMapaAtual(_anexarLogCombateMapa(mapaPosAcao, msgLog));
      emit(
        state.copyWith(
          magiasLanPendentes: [...state.magiasLanPendentes, evento],
          logsRedeLan: _anexarLogRedeLan(msgLog),
        ),
      );
      _responderComandoLan(
        charId,
        commandId,
        aceito: true,
        mensagem: 'Magia enfileirada para arbitragem do Mestre.',
      );
      return;
    }

    if (tipo == 'ataque_arma') {
      final ehAtaqueAdicional = acao['ehAtaqueAdicional'] == true;
      final custoPmAtaque = ((acao['custoPm'] as num?)?.toInt() ?? 0).clamp(0, 99);
      final aplicacaoAcao = ehAtaqueAdicional
          ? (ok: true, novoMapa: mapa, motivo: null)
          : _consumirAcaoEmCombate(
              mapa,
              charId,
              movimento: false,
            );
      if (!aplicacaoAcao.ok) {
        final codigoErro = _classificarErroAcaoCombate(
          mapa,
          charId,
          movimento: false,
        );
        final aviso = '⚠️ ${entradaElenco.nomePersonagem}: ${aplicacaoAcao.motivo}';
        _atualizarMapaAtual(_anexarLogCombateMapa(mapa, aviso));
        emit(state.copyWith(logsRedeLan: _anexarLogRedeLan(aviso)));
        _responderComandoLan(
          charId,
          commandId,
          aceito: false,
          codigoErro: codigoErro,
          mensagem: aplicacaoAcao.motivo ?? 'Sem ação padrão disponível.',
        );
        return;
      }

      final armaNome = SanitizadorLan.limparTexto(
        acao['armaNome']?.toString() ?? 'Ataque',
        maxLen: 60,
        fallback: 'Ataque',
      );
      final d20 = ((acao['d20'] as num?)?.toInt() ?? 10).clamp(1, 20);
      final totalAtaque = (acao['totalAtaque'] as num?)?.toInt() ?? d20;
      final critico = acao['critico'] == true;
      final expressaoDano = SanitizadorLan.limparTexto(
        acao['expressaoDano']?.toString() ?? '1d6',
        maxLen: 40,
        fallback: '1d6',
      );
      final valorDano = ((acao['valorDano'] as num?)?.toInt() ?? 0).clamp(
        0,
        999,
      );
      final valorDanoNormal = (acao['valorDanoNormal'] as num?)
          ?.toInt()
          .clamp(0, 999);
      final ehCorpoACorpo = acao['ehCorpoACorpo'] == true;
      final tipoDanoRaw = acao['tipoDano']?.toString();
      final tipoDano = tipoDanoRaw == null
          ? null
          : SanitizadorLan.limparTexto(tipoDanoRaw, maxLen: 30);
      final alvosRaw = (acao['alvosIds'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toSet();
      final alvosValidos = mapa.tokens
          .where((t) => alvosRaw.contains(t.id))
          .toList();

      // Com alvo definido: resolve exatamente como no Arena (alcance + d20 vs Defesa + RD + PV)
      if (alvosValidos.isNotEmpty) {
        final alvo = alvosValidos.first;
        if (token != null) {
          final alcanceMax = (acao['alcanceMetros'] as num?)?.toDouble() ??
              Arma.calcularAlcanceMetros(
                acao['alcanceArma']?.toString() ?? '',
                ehCorpoACorpo: ehCorpoACorpo,
              );
          final dist = token.posicao.distanciaMetrosAreas(
            alvo.posicao,
            tamanhoEsta: token.tamanhoQuadrados,
            tamanhoOutra: alvo.tamanhoQuadrados,
          );
          if (dist > alcanceMax + 0.001) {
            final aviso =
                '⚠️ ${entradaElenco.nomePersonagem}: ${alvo.nome} fora de alcance (${dist.toStringAsFixed(1)}m > ${alcanceMax.toStringAsFixed(1)}m) para $armaNome!';
            _atualizarMapaAtual(_anexarLogCombateMapa(mapa, aviso));
            emit(state.copyWith(logsRedeLan: _anexarLogRedeLan(aviso)));
            _responderComandoLan(
              charId,
              commandId,
              aceito: false,
              codigoErro: CodigoRejeicaoComandoLan.outOfRange,
              mensagem: aviso,
            );
            return;
          }
        }

        var mapaPosAtaque = aplicacaoAcao.novoMapa;
        if (custoPmAtaque > 0) {
          mapaPosAtaque = mapaPosAtaque.copyWith(
            tokens: mapaPosAtaque.tokens
                .map(
                  (t) => t.id == charId
                      ? t.copyWith(
                          pmAtual: (t.pmAtual - custoPmAtaque).clamp(0, t.pmMax * 2),
                        )
                      : t,
                )
                .toList(),
          );
        }
        final defesaAlvo = _defesaEfetivaToken(
          alvo,
          ehCorpoACorpo: ehCorpoACorpo,
        );
        final penalidadeAtacanteCaido =
            (token != null && ehCorpoACorpo && _tokenTemCondicao(token, const {'caido'}))
                ? -5
                : 0;
        final totalAtaqueEfetivo = totalAtaque + penalidadeAtacanteCaido;
        final acertou =
            d20 == 20 || (d20 != 1 && totalAtaqueEfetivo >= defesaAlvo);
        final mapaPosAcao = mapaPosAtaque;

        if (!acertou) {
          _obterStatsHeroi(charId).registrarAtaque(
            acerto: false,
            ehCritico: false,
            dano: 0,
          );
          final motivoErro = d20 == 1
              ? 'Falha Crítica (1 natural)'
              : (alvo.ehHeroi
                    ? 'Atq $totalAtaque vs DEF $defesaAlvo'
                    : 'Atq $totalAtaque');
          final msgErro =
              '🛡️ ${entradaElenco.nomePersonagem} atacou ${alvo.nome} com $armaNome e errou ($motivoErro).';
          _registrarEventoEstruturado(
            tipo: 'ATAQUE_ERROU',
            commandId: commandId,
            atorId: charId,
            atorNome: entradaElenco.nomePersonagem,
            alvosIds: [alvo.id],
            resumo: msgErro,
            dados: {
              'armaNome': armaNome,
              'acertou': false,
              'totalAtaque': totalAtaque,
              'falhaCritica': d20 == 1,
            },
          );
          _atualizarMapaAtual(_anexarLogCombateMapa(mapaPosAcao, msgErro));
          emit(state.copyWith(logsRedeLan: _anexarLogRedeLan(msgErro)));
          _responderComandoLan(charId, commandId, aceito: true);
          return;
        }

        final imuneCritico = _tokenImuneACritico(alvo);
        final criticoEfetivo = critico && !imuneCritico;
        final danoBrutoAlvo = (critico && imuneCritico)
            ? (valorDanoNormal ?? valorDano)
            : valorDano;
        final (danoEfetivo, rdAplicada) = _aplicarDanoComRdToken(
          alvo,
          danoBrutoAlvo,
          tipoDano: tipoDano,
        );
        _obterStatsHeroi(charId).registrarAtaque(
          acerto: true,
          ehCritico: criticoEfetivo,
          dano: danoEfetivo,
        );
        if (alvo.ehHeroi) {
          _obterStatsHeroi(alvo.id).registrarDanoRecebido(danoEfetivo);
        }
        final novoPv = (alvo.pvAtual - danoEfetivo).clamp(-100, alvo.pvMax * 2);
        final novosTokens = mapaPosAcao.tokens
            .map((t) => t.id == alvo.id ? t.copyWith(pvAtual: novoPv) : t)
            .toList();
        _sincronizarPvElenco(alvo.id, novoPv);

        final rotuloCrit = criticoEfetivo
            ? ' CRÍTICO!'
            : (critico && imuneCritico ? ' [Imune a Crítico]' : '');
        final rotuloRd = rdAplicada > 0 ? ' [RD $rdAplicada]' : '';
        final saudePos = EstadoSaudePublico.calcular(novoPv, alvo.pvMax);
        final msgAcerto = alvo.ehHeroi
            ? '⚔️ ${entradaElenco.nomePersonagem} acertou$rotuloCrit ${alvo.nome} com $armaNome (Atq $totalAtaque vs DEF $defesaAlvo) • Dano $danoEfetivo$rotuloRd (PV $novoPv/${alvo.pvMax}).'
            : '⚔️ ${entradaElenco.nomePersonagem} acertou$rotuloCrit ${alvo.nome} com $armaNome (Atq $totalAtaque) • Dano $danoEfetivo$rotuloRd (${saudePos.rotulo}).';

        _registrarEventoEstruturado(
          tipo: 'ATAQUE_ACERTOU',
          commandId: commandId,
          atorId: charId,
          atorNome: entradaElenco.nomePersonagem,
          alvosIds: [alvo.id],
          resumo: msgAcerto,
          dados: {
            'armaNome': armaNome,
            'acertou': true,
            'critico': criticoEfetivo,
            'danoAplicado': danoEfetivo,
            'estadoSaudeAlvo': saudePos.name,
          },
        );
        final mapaAtualizado = _anexarLogCombateMapa(
          mapaPosAcao.copyWith(tokens: novosTokens),
          msgAcerto,
        );
        _atualizarMapaAtual(mapaAtualizado);
        emit(state.copyWith(logsRedeLan: _anexarLogRedeLan(msgAcerto)));
        _responderComandoLan(charId, commandId, aceito: true);
        _verificarFimDeCombateAutomatico(mapaAtualizado);
        return;
      }

      // Sem alvo selecionado: enfileira card pendente para arbitragem do Mestre
      final rotuloCrit = critico ? ' • CRÍTICO!' : '';
      final tituloEvento =
          '⚔️ $armaNome (Atq $totalAtaque [d20=$d20]$rotuloCrit)';
      final msgLog =
          '⚔️ ${entradaElenco.nomePersonagem} rolou $armaNome: Atq $totalAtaque (d20=$d20)$rotuloCrit • Dano $valorDano ($expressaoDano).';

      final evento = EventoMagiaLanPendente(
        id: 'atq_lan_${DateTime.now().microsecondsSinceEpoch}',
        lancadorId: charId,
        lancadorNome: entradaElenco.nomePersonagem,
        magiaNome: tituloEvento,
        custoPm: 0,
        expressaoDados: expressaoDano,
        valorRolado: valorDano,
        ehCura: false,
        alvosPendentesIds: const [],
      );

      _registrarEventoEstruturado(
        tipo: 'ATAQUE_PENDENTE_ARBITRAGEM',
        commandId: commandId,
        atorId: charId,
        atorNome: entradaElenco.nomePersonagem,
        resumo: msgLog,
        dados: {
          'armaNome': armaNome,
          'totalAtaque': totalAtaque,
          'critico': critico,
          'valorDano': valorDano,
        },
      );
      _atualizarMapaAtual(_anexarLogCombateMapa(aplicacaoAcao.novoMapa, msgLog));
      emit(
        state.copyWith(
          magiasLanPendentes: [...state.magiasLanPendentes, evento],
          logsRedeLan: _anexarLogRedeLan(msgLog),
        ),
      );
      _responderComandoLan(charId, commandId, aceito: true);
      return;
    }

    if (tipo != 'mover' || token == null) {
      _responderComandoLan(
        charId,
        commandId,
        aceito: false,
        codigoErro: CodigoRejeicaoComandoLan.invalidTarget,
        mensagem: 'Token ou ação inválida no mapa.',
      );
      return;
    }

    final aplicacaoMov = _consumirAcaoEmCombate(mapa, charId, movimento: true);
    if (!aplicacaoMov.ok) {
      final codigoErro = _classificarErroAcaoCombate(
        mapa,
        charId,
        movimento: true,
      );
      final aviso = '⚠️ ${entradaElenco.nomePersonagem}: ${aplicacaoMov.motivo}';
      _atualizarMapaAtual(_anexarLogCombateMapa(mapa, aviso));
      emit(state.copyWith(logsRedeLan: _anexarLogRedeLan(aviso)));
      _responderComandoLan(
        charId,
        commandId,
        aceito: false,
        codigoErro: codigoErro,
        mensagem: aplicacaoMov.motivo ?? 'Sem ação de movimento disponível.',
      );
      return;
    }

    final x = (acao['x'] as num?)?.toInt();
    final y = (acao['y'] as num?)?.toInt();
    if (x == null || y == null) {
      _responderComandoLan(
        charId,
        commandId,
        aceito: false,
        codigoErro: CodigoRejeicaoComandoLan.invalidTarget,
        mensagem: 'Coordenadas de destino ausentes.',
      );
      return;
    }

    final destino = Posicao2D(x, y);
    if (destino == token.posicao) {
      _responderComandoLan(charId, commandId, aceito: true);
      return;
    }

    // 1. Não permite mover para célula fora dos limites ou sob Névoa de Guerra
    final celulasDestino = destino.celulasOcupadas(token.tamanhoQuadrados);
    final invalidaOuOculta = celulasDestino.any(
      (c) =>
          c.x < 0 ||
          c.y < 0 ||
          c.x >= mapa.largura ||
          c.y >= mapa.altura ||
          !mapa.celulasReveladas.contains(c) ||
          mapa.terrenos[c] == TipoTerreno.obstaculo,
    );
    if (invalidaOuOculta) {
      _responderComandoLan(
        charId,
        commandId,
        aceito: false,
        codigoErro: CodigoRejeicaoComandoLan.invalidTarget,
        mensagem: 'Célula de destino bloqueada, oculta ou fora do mapa.',
      );
      return;
    }

    // 2. Validação de colisão com outros tokens presentes no mapa
    final celulasOcupadasPorOutros = <Posicao2D>{
      for (final outro in mapa.tokens)
        if (outro.id != token.id)
          ...outro.posicao.celulasOcupadas(outro.tamanhoQuadrados),
    };
    if (celulasDestino.any(celulasOcupadasPorOutros.contains)) {
      _responderComandoLan(
        charId,
        commandId,
        aceito: false,
        codigoErro: CodigoRejeicaoComandoLan.invalidTarget,
        mensagem: 'Célula de destino ocupada por outro combatente.',
      );
      return;
    }

    // 3. Validação autoritativa de alcance pelo MovimentoEngine
    final posicoes = <String, Posicao2D>{
      for (final t in mapa.tokens) t.id: t.posicao,
    };
    final combatentes = <String, Combatente>{
      for (final t in mapa.tokens)
        t.id: Combatente(
          id: t.id,
          nome: t.nome,
          time: t.ehHeroi ? TimeCombatente.heroi : TimeCombatente.inimigo,
          pvMax: t.pvMax,
          pvAtual: t.pvAtual,
          pmMax: t.pmMax,
          pmAtual: t.pmAtual,
          defesa: t.defesa,
          deslocamentoMetros: t.deslocamentoMetros,
          modIniciativa: t.iniciativa ?? 0,
          modLuta: 0,
          modPontaria: 0,
          modPercepcao: 0,
          modForca: 0,
          modDestreza: 0,
          modConstituicao: 0,
          tamanhoQuadrados: t.tamanhoQuadrados,
        ),
    };

    final deslocamentoEfetivo = _deslocamentoEfetivoToken(token);
    final resultado = MovimentoEngine.calcularAlcancaveis(
      mapa: mapa.comoGridMapa,
      inicio: token.posicao,
      deslocamentoMaximoMetros: deslocamentoEfetivo,
      posicoesCombatentes: posicoes,
      combatentesPorId: combatentes,
      combatenteAtivoId: token.id,
    );
    if (!resultado.destinosValidos.contains(destino)) {
      _responderComandoLan(
        charId,
        commandId,
        aceito: false,
        codigoErro: CodigoRejeicaoComandoLan.outOfRange,
        mensagem: 'Destino além do deslocamento disponível.',
      );
      return;
    }

    final origem = token.posicao;
    final novosTokensMov = aplicacaoMov.novoMapa.tokens
        .map((t) => t.id == charId ? t.copyWith(posicao: destino) : t)
        .toList();
    _registrarEventoEstruturado(
      tipo: 'MOVIMENTO',
      commandId: commandId,
      atorId: charId,
      atorNome: entradaElenco.nomePersonagem,
      resumo:
          '${entradaElenco.nomePersonagem} moveu-se para (${destino.x}, ${destino.y}).',
      dados: {
        'origem': {'x': origem.x, 'y': origem.y},
        'destino': {'x': destino.x, 'y': destino.y},
      },
    );
    var mapaMovLan = aplicacaoMov.novoMapa.copyWith(tokens: novosTokensMov);
    final perigoLan = mapaMovLan.terrenos[destino] == TipoTerreno.perigo
        ? mapaMovLan.perigosCelulas[destino]
        : null;
    if (perigoLan != null && perigoLan.isNotEmpty) {
      mapaMovLan = _anexarLogCombateMapa(
        mapaMovLan,
        '⚠️ ${entradaElenco.nomePersonagem} entrou em Perigo ($perigoLan) — Mestre decide aplicar.',
      );
    }
    _atualizarMapaAtual(mapaMovLan);
    _responderComandoLan(charId, commandId, aceito: true);
  }

  // ===========================================================================
  // REGRAS DE COMBATE DO ARENA APLICADAS À MESA DO MESTRE / LAN
  // ===========================================================================

  MapaBatalhaMestre _anexarLogCombateMapa(MapaBatalhaMestre mapa, String msg) {
    final atualizados = [...mapa.logCombateRecente, msg];
    final cortados = atualizados.length > 10
        ? atualizados.sublist(atualizados.length - 10)
        : atualizados;
    return mapa.copyWith(logCombateRecente: cortados);
  }

  static String _normalizarChaveCondicao(String condicao) {
    return condicao
        .trim()
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('à', 'a')
        .replaceAll('â', 'a')
        .replaceAll('ã', 'a')
        .replaceAll('é', 'e')
        .replaceAll('ê', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ô', 'o')
        .replaceAll('õ', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ç', 'c');
  }

  bool _tokenTemCondicao(TokenNoMapa token, Set<String> chaves) {
    return token.condicoes.any(
      (c) => chaves.contains(_normalizarChaveCondicao(c)),
    );
  }

  /// Deslocamento efetivo do token considerando condições T20 JdA (Caído = 1,5m; Imóvel/Paralisado/Agarrado = 0m).
  double _deslocamentoEfetivoToken(TokenNoMapa token) {
    if (_tokenTemCondicao(token, const {
      'imovel',
      'paralisado',
      'agarrado',
      'petrificado',
    })) {
      return 0.0;
    }
    if (_tokenTemCondicao(token, const {'caido'})) {
      return min(token.deslocamentoMetros, 1.5);
    }
    return token.deslocamentoMetros;
  }

  /// Defesa efetiva do token aplicando condições T20 JdA (Desprevenido/Surpreendido/Cego -5,
  /// Indefeso -10, Vulnerável -2, Caído -5 CaC / +5 Distância).
  int _defesaEfetivaToken(TokenNoMapa alvo, {bool ehCorpoACorpo = true}) {
    int defesa = alvo.defesa;
    if (_tokenTemCondicao(alvo, const {'indefeso'})) {
      defesa -= 10;
    } else if (_tokenTemCondicao(alvo, const {
      'desprevenido',
      'surpreendido',
    })) {
      defesa -= 5;
    }
    if (_tokenTemCondicao(alvo, const {'cego'})) {
      defesa -= 5;
    }
    if (_tokenTemCondicao(alvo, const {'vulneravel'})) {
      defesa -= 2;
    }
    if (_tokenTemCondicao(alvo, const {'caido'})) {
      defesa += ehCorpoACorpo ? -5 : 5;
    }
    return defesa;
  }

  /// Consome Ação Padrão ou de Movimento durante combate ativo (idêntico ao Arena).
  ({bool ok, String? motivo, MapaBatalhaMestre novoMapa})
  _consumirAcaoEmCombate(
    MapaBatalhaMestre mapa,
    String atorId, {
    required bool movimento,
  }) {
    // Fora de combate (sem rastreador de turnos ativo): ações livres.
    if (mapa.tokenTurnoAtualId == null) {
      return (ok: true, motivo: null, novoMapa: mapa);
    }
    if (mapa.tokenTurnoAtualId != atorId) {
      return (
        ok: false,
        motivo: 'Aguarde o seu turno para agir.',
        novoMapa: mapa,
      );
    }
    if (movimento) {
      if (mapa.acoesMovimentoRestantes > 0) {
        return (
          ok: true,
          motivo: null,
          novoMapa: mapa.copyWith(
            acoesMovimentoRestantes: mapa.acoesMovimentoRestantes - 1,
          ),
        );
      }
      if (mapa.acoesPadraoRestantes > 0) {
        return (
          ok: true,
          motivo: null,
          novoMapa: mapa.copyWith(
            acoesPadraoRestantes: mapa.acoesPadraoRestantes - 1,
          ),
        );
      }
      return (
        ok: false,
        motivo: 'Sem Ação de Movimento disponível neste turno.',
        novoMapa: mapa,
      );
    }
    if (mapa.acoesPadraoRestantes > 0) {
      return (
        ok: true,
        motivo: null,
        novoMapa: mapa.copyWith(
          acoesPadraoRestantes: mapa.acoesPadraoRestantes - 1,
        ),
      );
    }
    return (
      ok: false,
      motivo: 'Sem Ação Padrão disponível neste turno.',
      novoMapa: mapa,
    );
  }

  /// Verifica se o token (monstro construto/morto-vivo/imunidade ou herói Golem) é imune a acertos críticos (R67).
  bool _tokenImuneACritico(TokenNoMapa alvo) {
    final monstro = alvo.monstro ??
        (alvo.monstroId != null ? BancoDeAmeacas.getById(alvo.monstroId!) : null);
    if (monstro != null && Combatente.doMonstro(monstro).imuneACritico) {
      return true;
    }
    if (alvo.ehHeroi) {
      final entrada = state.sessaoAtual?.elenco
          .where((e) => e.characterId == alvo.id)
          .firstOrNull;
      if (entrada != null) {
        final raca = (entrada.iconeRaca ?? '').toLowerCase();
        final resumo = entrada.classeResumo.toLowerCase();
        if (raca == 'golem' || resumo.contains('golem')) return true;
      }
    }
    return false;
  }

  /// Aplica imunidade, vulnerabilidade e RD do monstro vinculado (ou RD do herói LAN) ao dano bruto recebido.
  (int danoEfetivo, int rdAplicada) _aplicarDanoComRdToken(
    TokenNoMapa alvo,
    int danoBruto, {
    String? tipoDano,
  }) {
    if (danoBruto <= 0) return (danoBruto, 0);
    if (alvo.ehHeroi) {
      final rdHeroi = _rdHeroisLan[alvo.id] ?? 0;
      if (rdHeroi <= 0) return (danoBruto, 0);
      return ((danoBruto - rdHeroi).clamp(0, 999), rdHeroi);
    }
    final monstro = alvo.monstro ??
        (alvo.monstroId != null ? BancoDeAmeacas.getById(alvo.monstroId!) : null);
    if (monstro == null) return (danoBruto, 0);

    final tipoEnum = tipoDano != null && tipoDano.trim().isNotEmpty
        ? TipoDano.fromString(tipoDano)
        : null;
    final combMonstro = CombatenteMonstro.doMonstro(monstro);
    if (tipoEnum != null && combMonstro.imuneADano(tipoEnum)) {
      return (0, danoBruto);
    }
    final danoAjustado = (tipoEnum != null && combMonstro.vulneravelADano(tipoEnum))
        ? (danoBruto * 1.5).floor()
        : danoBruto;

    if (monstro.rd.isEmpty) return (danoAjustado, 0);
    int rd = 0;
    final tipoLower = tipoDano?.toLowerCase() ?? '';
    final tipoRotulo = TipoDano.values
        .where((t) => t.name == tipoLower)
        .firstOrNull
        ?.label
        .toLowerCase();
    for (final e in monstro.rd.entries) {
      final k = e.key.toLowerCase();
      if (k == 'geral' ||
          k == 'todos' ||
          (tipoLower.isNotEmpty && (k == tipoLower || k == tipoRotulo))) {
        if (e.value > rd) rd = e.value;
      }
    }
    final efetivo = (danoAjustado - rd).clamp(0, 999);
    return (efetivo, rd);
  }

  /// Mantém o PV do elenco da sessão sincronizado quando um herói sofre dano/cura no mapa.
  void _sincronizarPvElenco(String tokenId, int novoPv) {
    final ses = state.sessaoAtual;
    if (ses == null) return;
    final existe = ses.elenco.any((e) => e.characterId == tokenId);
    if (!existe) return;
    final novoElenco = ses.elenco
        .map(
          (e) => e.characterId == tokenId
              ? e.copyWith(pvAtual: novoPv.clamp(-100, e.pvMax * 2))
              : e,
        )
        .toList();
    final campanhas = _substituirSessao(ses.copyWith(elenco: novoElenco));
    if (campanhas != null) {
      emit(state.copyWith(campanhas: campanhas));
    }
  }

  /// Executa um ataque de monstro/NPC controlado pelo Mestre contra um alvo no mapa,
  /// usando as mesmas regras do Arena (alcance + d20 vs Defesa + Crítico + desconto automático de PV).
  String executarAtaqueMonstroNoMapa({
    required String atacanteId,
    required String alvoId,
    required AtaqueMonstro ataque,
    Random? random,
  }) {
    final mapa = state.mapaAtual;
    if (mapa == null) return 'Nenhum mapa ativo.';
    final atacante = mapa.tokens.where((t) => t.id == atacanteId).firstOrNull;
    final alvo = mapa.tokens.where((t) => t.id == alvoId).firstOrNull;
    if (atacante == null || alvo == null) {
      return 'Atacante ou alvo não encontrado no mapa.';
    }

    // Valida turno e Ação Padrão quando o combate está ativo
    final aplicacaoAcao = _consumirAcaoEmCombate(
      mapa,
      atacante.id,
      movimento: false,
    );
    if (!aplicacaoAcao.ok) {
      final aviso = '⚠️ ${atacante.nome}: ${aplicacaoAcao.motivo}';
      _atualizarMapaAtual(_anexarLogCombateMapa(mapa, aviso));
      emit(state.copyWith(logsRedeLan: _anexarLogRedeLan(aviso)));
      return aviso;
    }

    // Valida alcance da arma/ataque (corpo a corpo e distância)
    final alcLower = ataque.alcance.toLowerCase().trim();
    final ehCorpoACorpo =
        alcLower.isEmpty ||
        alcLower.contains('corpo') ||
        alcLower == '1,5m' ||
        alcLower == '1.5m' ||
        alcLower.contains('adjacente');
    final alcanceMax = Arma.calcularAlcanceMetros(
      ataque.alcance,
      ehCorpoACorpo: ehCorpoACorpo,
    );
    final dist = atacante.posicao.distanciaMetrosAreas(
      alvo.posicao,
      tamanhoEsta: atacante.tamanhoQuadrados,
      tamanhoOutra: alvo.tamanhoQuadrados,
    );
    if (dist > alcanceMax + 0.001) {
      final aviso =
          '⚠️ ${alvo.nome} fora de alcance (${dist.toStringAsFixed(1)}m > ${alcanceMax.toStringAsFixed(1)}m) para ${ataque.nome}!';
      _atualizarMapaAtual(_anexarLogCombateMapa(mapa, aviso));
      emit(state.copyWith(logsRedeLan: _anexarLogRedeLan(aviso)));
      return aviso;
    }

    final roller = DiceRollService(random: random);
    final penalidadeAtacanteCaido =
        (ehCorpoACorpo && _tokenTemCondicao(atacante, const {'caido'}))
            ? -5
            : 0;
    final rollAtq = roller.rolarD20(
      modificador: ataque.bonusAtaque + penalidadeAtacanteCaido,
      nomeModificador: ataque.nome,
    );
    final defesaAlvo = _defesaEfetivaToken(
      alvo,
      ehCorpoACorpo: ehCorpoACorpo,
    );
    final acertou =
        rollAtq.d20 == 20 || (rollAtq.d20 != 1 && rollAtq.total >= defesaAlvo);
    final mapaPosAcao = aplicacaoAcao.novoMapa;

    if (!acertou) {
      final motivoErro = rollAtq.d20 == 1
          ? 'Falha Crítica (1 natural)'
          : 'Atq ${rollAtq.total} (d20=${rollAtq.d20}) vs DEF $defesaAlvo';
      final msgErro =
          '🛡️ ${atacante.nome} atacou ${alvo.nome} com ${ataque.nome} e errou ($motivoErro).';
      _atualizarMapaAtual(_anexarLogCombateMapa(mapaPosAcao, msgErro));
      emit(state.copyWith(logsRedeLan: _anexarLogRedeLan(msgErro)));
      return msgErro;
    }

    final critico =
        rollAtq.d20 >= ataque.margemAmeaca && !_tokenImuneACritico(alvo);
    final rollDano = roller.rolarDano(
      expressaoDano: ataque.dano,
      dadoExtra: ataque.parcelasExtras.isEmpty ? ataque.danoExtra : null,
      ehCritico: critico,
      multiplicadorCritico: ataque.multiplicadorCritico,
    );
    var danoTotal = _aplicarDanoComRdToken(alvo, rollDano.total, tipoDano: ataque.tipoDanoBruto ?? ataque.tipoDano.name).$1;
    for (final parcela in ataque.parcelasExtras) {
      final extra = roller.rolarDano(expressaoDano: parcela.dano);
      danoTotal += _aplicarDanoComRdToken(alvo, extra.total, tipoDano: parcela.tipo).$1;
    }
    if (alvo.ehHeroi) {
      _obterStatsHeroi(alvo.id).registrarDanoRecebido(danoTotal);
    }
    final novoPv = (alvo.pvAtual - danoTotal).clamp(-100, alvo.pvMax * 2);
    final novosTokens = mapaPosAcao.tokens
        .map((t) => t.id == alvo.id ? t.copyWith(pvAtual: novoPv) : t)
        .toList();
    _sincronizarPvElenco(alvo.id, novoPv);

    final rotuloCrit = critico ? ' CRÍTICO ×${ataque.multiplicadorCritico}!' : '';
    final msgAcerto =
        '⚔️ ${atacante.nome} acertou$rotuloCrit ${alvo.nome} com ${ataque.nome} (Atq ${rollAtq.total} [d20=${rollAtq.d20}] vs DEF $defesaAlvo) • Dano $danoTotal (PV $novoPv/${alvo.pvMax}).';

    _atualizarMapaAtual(
      _anexarLogCombateMapa(
        mapaPosAcao.copyWith(tokens: novosTokens),
        msgAcerto,
      ),
    );
    emit(state.copyWith(logsRedeLan: _anexarLogRedeLan(msgAcerto)));
    return msgAcerto;
  }

  void aoClicarCelulaMapa(Posicao2D pos, {bool? fogModoRevelar}) {
    final mapa = state.mapaAtual;
    if (mapa == null) return;

    switch (state.ferramentaMapa) {
      case FerramentaMapaMestre.moverPersonagens:
        final tokenId = state.tokenSelecionadoParaMoverId;
        if (tokenId == null) {
          // Se clicou numa célula onde há um token, seleciona esse token
          final tokNaCelula = mapa.tokens
              .where(
                (t) =>
                    t.posicao.celulasOcupadas(t.tamanhoQuadrados).contains(pos),
              )
              .firstOrNull;
          if (tokNaCelula != null) {
            aoClicarTokenNoMapa(tokNaCelula);
          }
          return;
        }

        final podeMover =
            state.movimentoLivreMestre ||
            state.celulasAlcancaveisToken.contains(pos);
        if (!podeMover) return;

        var mapaBase = mapa;
        if (!state.movimentoLivreMestre && mapa.tokenTurnoAtualId != null) {
          final aplicacaoMov = _consumirAcaoEmCombate(
            mapa,
            tokenId,
            movimento: true,
          );
          if (!aplicacaoMov.ok) return;
          mapaBase = aplicacaoMov.novoMapa;
        }

        TokenNoMapa? tokenMovido;
        final novosTokens = mapaBase.tokens.map((t) {
          if (t.id == tokenId) {
            tokenMovido = t.copyWith(posicao: pos);
            return tokenMovido!;
          }
          return t;
        }).toList();

        var mapaMovido = mapaBase.copyWith(tokens: novosTokens);
        final perigoDestino = mapaMovido.terrenos[pos] == TipoTerreno.perigo
            ? mapaMovido.perigosCelulas[pos]
            : null;
        if (tokenMovido != null &&
            perigoDestino != null &&
            perigoDestino.isNotEmpty) {
          mapaMovido = _anexarLogCombateMapa(
            mapaMovido,
            '⚠️ ${tokenMovido!.nome} entrou em Perigo ($perigoDestino) — Mestre decide aplicar.',
          );
        }
        final campanhas = _substituirMapa(mapaMovido);
        if (campanhas == null) return;
        emit(
          state.copyWith(
            campanhas: campanhas,
            limparTokenSelecionado: true,
            celulasAlcancaveisToken: const {},
            custosMovimentoToken: const {},
          ),
        );
        if (_hostService != null &&
            state.statusLan != StatusConexaoLan.desligado) {
          unawaited(
            _hostService!.publicarSnapshotMesa(
              _criarSnapshotLanSeguro(mapaMovido),
            ),
          );
        }
        break;

      case FerramentaMapaMestre.posicionarTokens:
        final elenco = state.sessaoAtual?.elenco ?? const [];
        final heroiId =
            state.heroiSelecionadoParaPosicionarId ??
            elenco.firstOrNull?.characterId;
        if (heroiId == null) return;
        final heroi = elenco.where((e) => e.characterId == heroiId).firstOrNull;
        if (heroi != null) {
          adicionarHeroiNoMapa(heroi, posicao: pos);
        }
        break;

      case FerramentaMapaMestre.pintarTerreno:
        final novosTerrenos = Map<Posicao2D, TipoTerreno>.from(mapa.terrenos);
        final novosPerigos = Map<Posicao2D, String>.from(mapa.perigosCelulas);
        if (state.pincelTerreno == TipoTerreno.normal ||
            (novosTerrenos[pos] == state.pincelTerreno &&
                (state.pincelTerreno != TipoTerreno.perigo ||
                    novosPerigos[pos] == state.condicaoPerigoPincel))) {
          novosTerrenos.remove(pos);
          novosPerigos.remove(pos);
        } else {
          novosTerrenos[pos] = state.pincelTerreno;
          if (state.pincelTerreno == TipoTerreno.perigo) {
            novosPerigos[pos] = state.condicaoPerigoPincel;
          } else {
            novosPerigos.remove(pos);
          }
        }
        _atualizarMapaAtual(
          mapa.copyWith(terrenos: novosTerrenos, perigosCelulas: novosPerigos),
        );
        break;

      case FerramentaMapaMestre.nevoaDeGuerra:
        final jaRevelada = mapa.celulasReveladas.contains(pos);
        if (fogModoRevelar == true && jaRevelada) return;
        if (fogModoRevelar == false && !jaRevelada) return;
        final novasReveladas = Set<Posicao2D>.from(mapa.celulasReveladas);
        if (fogModoRevelar == true) {
          novasReveladas.add(pos);
        } else if (fogModoRevelar == false) {
          novasReveladas.remove(pos);
        } else {
          if (jaRevelada) {
            novasReveladas.remove(pos);
          } else {
            novasReveladas.add(pos);
          }
        }
        _atualizarMapaAtual(mapa.copyWith(celulasReveladas: novasReveladas));
        break;
    }
  }

  void revelarTodoMapa() {
    final mapa = state.mapaAtual;
    if (mapa == null) return;
    final todas = <Posicao2D>{
      for (int y = 0; y < mapa.altura; y++)
        for (int x = 0; x < mapa.largura; x++) Posicao2D(x, y),
    };
    _atualizarMapaAtual(mapa.copyWith(celulasReveladas: todas));
  }

  void ocultarTodoMapa() {
    final mapa = state.mapaAtual;
    if (mapa == null) return;
    _atualizarMapaAtual(mapa.copyWith(celulasReveladas: const {}));
  }

  // ===========================================================================
  // HELPERS INTERNOS IMUTÁVEIS
  // ===========================================================================

  List<CampanhaMestre> _substituirCampanha(CampanhaMestre campAtualizada) {
    return state.campanhas.map((c) {
      return c.id == campAtualizada.id ? campAtualizada : c;
    }).toList();
  }

  List<CampanhaMestre>? _substituirAventura(AventuraMestre avAtualizada) {
    final camp = state.campanhaAtual;
    if (camp == null) return null;
    final novasAventuras = camp.aventuras.map((a) {
      return a.id == avAtualizada.id ? avAtualizada : a;
    }).toList();
    return _substituirCampanha(camp.copyWith(aventuras: novasAventuras));
  }

  List<CampanhaMestre>? _substituirSessao(SessaoJogo sesAtualizada) {
    final av = state.aventuraAtual;
    if (av == null) return null;
    final novasSessoes = av.sessoes.map((s) {
      return s.id == sesAtualizada.id ? sesAtualizada : s;
    }).toList();
    return _substituirAventura(av.copyWith(sessoes: novasSessoes));
  }

  List<CampanhaMestre>? _substituirMapa(MapaBatalhaMestre mapaAtualizado) {
    final camp = state.campanhaAtual;
    final av = state.aventuraAtual;
    if (camp == null || av == null) return null;

    final novosMapasAventura = av.mapas
        .map((m) => m.id == mapaAtualizado.id ? mapaAtualizado : m)
        .toList();
    final avAtualizada = av.copyWith(mapas: novosMapasAventura);
    final novasAventuras = camp.aventuras
        .map((a) => a.id == avAtualizada.id ? avAtualizada : a)
        .toList();
    final novosMapasCampanha = camp.mapas
        .map((m) => m.id == mapaAtualizado.id ? mapaAtualizado : m)
        .toList();

    return _substituirCampanha(
      camp.copyWith(
        aventuras: novasAventuras,
        mapas: novosMapasCampanha,
      ),
    );
  }

  void _atualizarCampanhaAtual(
    CampanhaMestre campAtualizada, {
    String? aventuraSelecionadaId,
    String? sessaoSelecionadaId,
    String? mapaSelecionadoId,
  }) {
    emit(
      state.copyWith(
        campanhas: _substituirCampanha(campAtualizada),
        aventuraSelecionadaId: aventuraSelecionadaId,
        sessaoSelecionadaId: sessaoSelecionadaId,
        mapaSelecionadoId: mapaSelecionadoId,
      ),
    );
  }

  void _atualizarAventuraAtual(
    AventuraMestre avAtualizada, {
    String? sessaoSelecionadaId,
    String? mapaSelecionadoId,
  }) {
    final campanhas = _substituirAventura(avAtualizada);
    if (campanhas == null) return;
    emit(
      state.copyWith(
        campanhas: campanhas,
        sessaoSelecionadaId: sessaoSelecionadaId,
        mapaSelecionadoId: mapaSelecionadoId,
      ),
    );
  }

  void _atualizarSessaoAtual(SessaoJogo sesAtualizada) {
    final campanhas = _substituirSessao(sesAtualizada);
    if (campanhas == null) return;
    emit(state.copyWith(campanhas: campanhas));
  }

  void _atualizarMapaAtual(MapaBatalhaMestre mapaAtualizado) {
    final campanhas = _substituirMapa(mapaAtualizado);
    if (campanhas == null) return;
    _ultimaMudancaEhEdicaoMapa = true;
    emit(state.copyWith(campanhas: campanhas));
    _agendarPublicacaoSnapshotLan(mapaAtualizado);
  }

  // ===========================================================================
  // GERENCIAMENTO DA HIERARQUIA: RENOMEAR, DUPLICAR, EXCLUIR
  // ===========================================================================

  void renomearCampanha(String id, String novoNome) {
    final camp = state.campanhas.where((c) => c.id == id).firstOrNull;
    if (camp == null) return;
    final atualizada = camp.copyWith(
      nome: novoNome.trim().isEmpty ? camp.nome : novoNome.trim(),
    );
    _atualizarCampanhaAtual(atualizada);
  }

  void duplicarCampanha(String id) {
    final camp = state.campanhas.where((c) => c.id == id).firstOrNull;
    if (camp == null) return;
    final clone = CampanhaMestre(
      id: _nextId('camp'),
      nome: '${camp.nome} (Cópia)',
      descricao: camp.descricao,
      patamar: camp.patamar,
      codigoConexaoLan: camp.codigoConexaoLan,
      aventuras: camp.aventuras,
    );
    emit(state.copyWith(campanhas: [...state.campanhas, clone]));
  }

  void excluirCampanha(String id) {
    final novas = state.campanhas.where((c) => c.id != id).toList();
    final proxima = novas.firstOrNull;
    final proxAv = proxima?.aventuras.firstOrNull;
    final proxSes = proxAv?.sessoes.firstOrNull;
    final proxMap = proxAv?.mapas.firstOrNull;

    emit(
      state.copyWith(
        campanhas: novas,
        campanhaSelecionadaId: proxima?.id,
        aventuraSelecionadaId: proxAv?.id,
        sessaoSelecionadaId: proxSes?.id,
        mapaSelecionadoId: proxSes?.mapaAtivoId ?? proxMap?.id,
        limparSelecaoContexto: true,
        limparTokenSelecionado: true,
        celulasAlcancaveisToken: const {},
        custosMovimentoToken: const {},
      ),
    );
  }

  void renomearAventura(String id, String novoNome) {
    final camp = state.campanhaAtual;
    if (camp == null) return;
    final av = camp.aventuras.where((a) => a.id == id).firstOrNull;
    if (av == null) return;
    _atualizarAventuraAtual(
      av.copyWith(nome: novoNome.trim().isEmpty ? av.nome : novoNome.trim()),
    );
  }

  void duplicarAventura(String id) {
    final camp = state.campanhaAtual;
    if (camp == null) return;
    final av = camp.aventuras.where((a) => a.id == id).firstOrNull;
    if (av == null) return;
    final clone = AventuraMestre(
      id: _nextId('av'),
      nome: '${av.nome} (Cópia)',
      sinopse: av.sinopse,
      sessoes: av.sessoes,
      mapas: av.mapas,
      notas: av.notas,
      handouts: av.handouts,
    );
    final novasAventuras = [...camp.aventuras, clone];
    _atualizarCampanhaAtual(camp.copyWith(aventuras: novasAventuras));
  }

  void excluirAventura(String id, {String? campanhaId}) {
    final camp = campanhaId != null
        ? state.campanhas.where((c) => c.id == campanhaId).firstOrNull
        : state.campanhaAtual;
    if (camp == null) return;
    final novasAventuras = camp.aventuras.where((a) => a.id != id).toList();
    final proxAv = novasAventuras.firstOrNull;
    final proxSes = proxAv?.sessoes.firstOrNull;
    final proxMap = proxAv?.mapas.firstOrNull;
    final campanhas = _substituirCampanha(
      camp.copyWith(aventuras: novasAventuras),
    );
    emit(
      state.copyWith(
        campanhas: campanhas,
        campanhaSelecionadaId: camp.id,
        aventuraSelecionadaId: proxAv?.id,
        sessaoSelecionadaId: proxSes?.id,
        mapaSelecionadoId: proxSes?.mapaAtivoId ?? proxMap?.id,
        limparSelecaoContexto: true,
      ),
    );
  }

  void renomearSessao(String id, String novoTitulo) {
    final av = state.aventuraAtual;
    if (av == null) return;
    final ses = av.sessoes.where((s) => s.id == id).firstOrNull;
    if (ses == null) return;
    _atualizarSessaoAtual(
      ses.copyWith(
        titulo: novoTitulo.trim().isEmpty ? ses.titulo : novoTitulo.trim(),
      ),
    );
  }

  void duplicarSessao(String id) {
    final av = state.aventuraAtual;
    if (av == null) return;
    final ses = av.sessoes.where((s) => s.id == id).firstOrNull;
    if (ses == null) return;
    final clone = SessaoJogo(
      id: _nextId('ses'),
      numero: av.sessoes.length + 1,
      titulo: '${ses.titulo} (Cópia)',
      objetivoResumo: ses.objetivoResumo,
      mapaAtivoId: ses.mapaAtivoId,
      elenco: ses.elenco,
      nivelAutomacao: ses.nivelAutomacao,
      codigoSalaLan: 'T20-${1000 + _random.nextInt(8999)}',
      statusSessao: ses.statusSessao,
      data: DateTime.now(),
      checklistNotas: ses.checklistNotas,
      notasSessaoTexto: ses.notasSessaoTexto,
      notaFixada: ses.notaFixada,
    );
    _atualizarAventuraAtual(av.copyWith(sessoes: [...av.sessoes, clone]));
  }

  void excluirSessao(String id, {String? campanhaId, String? aventuraId}) {
    final camp = campanhaId != null
        ? state.campanhas.where((c) => c.id == campanhaId).firstOrNull
        : state.campanhaAtual;
    if (camp == null) return;
    final av = aventuraId != null
        ? camp.aventuras.where((a) => a.id == aventuraId).firstOrNull
        : state.aventuraAtual;
    if (av == null) return;

    final novasSessoes = av.sessoes.where((s) => s.id != id).toList();
    final avAtualizada = av.copyWith(sessoes: novasSessoes);
    final campAtualizada = camp.copyWith(
      aventuras: camp.aventuras
          .map((a) => a.id == av.id ? avAtualizada : a)
          .toList(),
    );

    emit(
      state.copyWith(
        campanhas: _substituirCampanha(campAtualizada),
        campanhaSelecionadaId: camp.id,
        aventuraSelecionadaId: av.id,
        sessaoSelecionadaId: novasSessoes.firstOrNull?.id,
        limparSelecaoContexto: true,
      ),
    );
  }

  void alterarStatusSessao(String id, StatusSessao novoStatus) {
    final av = state.aventuraAtual;
    if (av == null) return;
    final ses = av.sessoes.where((s) => s.id == id).firstOrNull;
    if (ses == null) return;
    _atualizarSessaoAtual(ses.copyWith(statusSessao: novoStatus));
  }

  // ===========================================================================
  // GERENCIAMENTO DA BIBLIOTECA DE MAPAS (PARTE 2)
  // ===========================================================================

  void renomearMapa(String id, String novoNome) {
    final av = state.aventuraAtual;
    if (av == null) return;
    final mapa = av.mapas.where((m) => m.id == id).firstOrNull;
    if (mapa == null) return;
    _atualizarMapaAtual(
      mapa.copyWith(
        nome: novoNome.trim().isEmpty ? mapa.nome : novoNome.trim(),
      ),
    );
  }

  void duplicarMapa(String id) {
    final av = state.aventuraAtual;
    if (av == null) return;
    final mapa = av.mapas.where((m) => m.id == id).firstOrNull;
    if (mapa == null) return;
    final mapaClonado = MapaBatalhaMestre(
      id: _nextId('map'),
      nome: '${mapa.nome} (Cópia)',
      largura: mapa.largura,
      altura: mapa.altura,
      presetFundo: mapa.presetFundo,
      imagemCaminhoLocal: mapa.imagemCaminhoLocal,
      opacidadeGrid: mapa.opacidadeGrid,
      gridVisivel: mapa.gridVisivel,
      ajusteOffsetX: mapa.ajusteOffsetX,
      ajusteOffsetY: mapa.ajusteOffsetY,
      ajusteEscala: mapa.ajusteEscala,
      ajusteRotacaoGraus: mapa.ajusteRotacaoGraus,
      corFundoHex: mapa.corFundoHex,
      notas: mapa.notas,
      terrenos: Map.from(mapa.terrenos),
      perigosCelulas: Map.from(mapa.perigosCelulas),
      celulasReveladas: Set.from(mapa.celulasReveladas),
      tokens: List.from(mapa.tokens),
    );
    _atualizarAventuraAtual(av.copyWith(mapas: [...av.mapas, mapaClonado]));
  }

  void excluirMapa(String id) {
    final av = state.aventuraAtual;
    if (av == null || av.mapas.length <= 1) return;
    final novosMapas = av.mapas.where((m) => m.id != id).toList();
    _atualizarAventuraAtual(av.copyWith(mapas: novosMapas));
  }

  void salvarConfiguracoesMapaCompleto(MapaBatalhaMestre mapaEditado) {
    final l = mapaEditado.largura.clamp(4, 30);
    final a = mapaEditado.altura.clamp(4, 30);

    bool dentroDoGrid(Posicao2D p) =>
        p.x >= 0 && p.x < l && p.y >= 0 && p.y < a;

    final tokensAjustados = mapaEditado.tokens.map((t) {
      final maxX = max(0, l - t.tamanhoQuadrados);
      final maxY = max(0, a - t.tamanhoQuadrados);
      return t.copyWith(
        posicao: Posicao2D(
          t.posicao.x.clamp(0, maxX),
          t.posicao.y.clamp(0, maxY),
        ),
      );
    }).toList();

    final terrenosFiltrados = <Posicao2D, TipoTerreno>{
      for (final entry in mapaEditado.terrenos.entries)
        if (dentroDoGrid(entry.key)) entry.key: entry.value,
    };

    final perigosFiltrados = <Posicao2D, String>{
      for (final entry in mapaEditado.perigosCelulas.entries)
        if (dentroDoGrid(entry.key) &&
            terrenosFiltrados[entry.key] == TipoTerreno.perigo)
          entry.key: entry.value,
    };

    final reveladasFiltradas = mapaEditado.celulasReveladas
        .where(dentroDoGrid)
        .toSet();

    _atualizarMapaAtual(
      mapaEditado.copyWith(
        largura: l,
        altura: a,
        tokens: tokensAjustados,
        terrenos: terrenosFiltrados,
        perigosCelulas: perigosFiltrados,
        celulasReveladas: reveladasFiltradas,
      ),
    );
  }

  // ===========================================================================
  // COMBATENTES E TOKENS (PARTE 4)
  // ===========================================================================

  void ajustarPvToken(String tokenId, int delta) {
    final mapa = state.mapaAtual;
    if (mapa == null) return;
    final tokenAlvo = mapa.tokens.where((t) => t.id == tokenId).firstOrNull;
    if (mapa.tokenTurnoAtualId != null &&
        tokenAlvo != null &&
        tokenAlvo.ehHeroi &&
        delta < 0) {
      _obterStatsHeroi(tokenId).registrarDanoRecebido(-delta);
    }
    final novosTokens = mapa.tokens.map((t) {
      if (t.id == tokenId) {
        final novoPv = (t.pvAtual + delta).clamp(-100, t.pvMax * 2);
        return t.copyWith(pvAtual: novoPv);
      }
      return t;
    }).toList();
    final mapaAtualizado = mapa.copyWith(tokens: novosTokens);
    _atualizarMapaAtual(mapaAtualizado);
    if (delta < 0) {
      _verificarFimDeCombateAutomatico(mapaAtualizado);
    }
  }

  void ajustarPmToken(String tokenId, int delta) {
    final mapa = state.mapaAtual;
    if (mapa == null) return;
    final novosTokens = mapa.tokens.map((t) {
      if (t.id == tokenId) {
        final novoPm = (t.pmAtual + delta).clamp(0, t.pmMax * 2);
        return t.copyWith(pmAtual: novoPm);
      }
      return t;
    }).toList();
    _atualizarMapaAtual(mapa.copyWith(tokens: novosTokens));
  }

  /// Extrai o nível total do herói a partir do resumo de classe (ex.: "Guerreiro 3" → 3).
  int _nivelHeroiElenco(String characterId) {
    final entry = state.sessaoAtual?.elenco
        .where((e) => e.characterId == characterId)
        .firstOrNull;
    if (entry == null) return 1;
    final numeros = RegExp(r'\d+')
        .allMatches(entry.classeResumo)
        .map((m) => int.tryParse(m.group(0) ?? '') ?? 0)
        .fold<int>(0, (acc, n) => acc + n);
    return numeros > 0 ? numeros : 1;
  }

  /// Aplica Descanso do Grupo (T20 JdA: Ruim 0.5x, Normal 1x, Confortável 2x, Luxuoso 3x Nível ou 100%)
  /// a todos os heróis no mapa ativo e sincroniza PV/PM no elenco e pela LAN.
  int aplicarDescansoGrupo({
    required double multiplicador,
    required String rotulo,
    bool recuperacaoTotal = false,
  }) {
    final mapa = state.mapaAtual;
    if (mapa == null) return 0;

    int heroisRecuperados = 0;
    final atualizadosPorId = <String, ({int pv, int pm})>{};

    final novosTokens = mapa.tokens.map((t) {
      if (!t.ehHeroi) return t;
      heroisRecuperados++;
      final int novoPv;
      final int novoPm;
      if (recuperacaoTotal) {
        novoPv = max(t.pvAtual, t.pvMax);
        novoPm = max(t.pmAtual, t.pmMax);
      } else {
        final nivel = _nivelHeroiElenco(t.id);
        final rec = max(1, (nivel * multiplicador).floor());
        novoPv = t.pvAtual >= t.pvMax
            ? t.pvAtual
            : min(t.pvMax, t.pvAtual + rec);
        novoPm = t.pmAtual >= t.pmMax
            ? t.pmAtual
            : min(t.pmMax, t.pmAtual + rec);
      }
      atualizadosPorId[t.id] = (pv: novoPv, pm: novoPm);
      return t.copyWith(pvAtual: novoPv, pmAtual: novoPm);
    }).toList();

    if (heroisRecuperados == 0) return 0;

    final ses = state.sessaoAtual;
    if (ses != null) {
      final novoElenco = ses.elenco.map((e) {
        final upd = atualizadosPorId[e.characterId];
        if (upd == null) return e;
        return e.copyWith(pvAtual: upd.pv, pmAtual: upd.pm);
      }).toList();
      final campanhas = _substituirSessao(ses.copyWith(elenco: novoElenco));
      if (campanhas != null) {
        emit(state.copyWith(campanhas: campanhas));
      }
    }

    final log =
        '🏕️ Descanso do Grupo ($rotulo) aplicado a $heroisRecuperados herói(s).';
    _atualizarMapaAtual(
      _anexarLogCombateMapa(mapa.copyWith(tokens: novosTokens), log),
    );
    emit(state.copyWith(logsRedeLan: _anexarLogRedeLan(log)));
    return heroisRecuperados;
  }

  void adicionarCondicaoToken(String tokenId, String condicao) {
    final mapa = state.mapaAtual;
    if (mapa == null) return;
    final novosTokens = mapa.tokens.map((t) {
      if (t.id == tokenId && !t.condicoes.contains(condicao)) {
        return t.copyWith(condicoes: [...t.condicoes, condicao]);
      }
      return t;
    }).toList();
    _atualizarMapaAtual(mapa.copyWith(tokens: novosTokens));
  }

  void removerCondicaoToken(String tokenId, String condicao) {
    final mapa = state.mapaAtual;
    if (mapa == null) return;
    final novosTokens = mapa.tokens.map((t) {
      if (t.id == tokenId) {
        final novas = t.condicoes.where((c) => c != condicao).toList();
        return t.copyWith(condicoes: novas);
      }
      return t;
    }).toList();
    _atualizarMapaAtual(mapa.copyWith(tokens: novosTokens));
  }

  /// Adiciona um efeito (buff/debuff/condição com duração opcional) a um token.
  /// Fica restrito à tela do Mestre (não propagado aos jogadores na LAN).
  void adicionarEfeitoToken(String tokenId, EfeitoTokenMapa efeito) {
    final mapa = state.mapaAtual;
    if (mapa == null) return;
    final nomeLimpo = efeito.nome.trim();
    if (nomeLimpo.isEmpty) return;
    final efeitoNormalizado = efeito.copyWith(nome: nomeLimpo);
    final novosTokens = mapa.tokens.map((t) {
      if (t.id != tokenId) return t;
      return t.copyWith(efeitos: [...t.efeitos, efeitoNormalizado]);
    }).toList();
    _atualizarMapaAtual(mapa.copyWith(tokens: novosTokens));
  }

  /// Alterna se um efeito do token está ativo (conta rodadas) ou inativo (pausado).
  void alternarAtivacaoEfeitoToken(String tokenId, String efeitoId) {
    final mapa = state.mapaAtual;
    if (mapa == null) return;
    final novosTokens = mapa.tokens.map((t) {
      if (t.id != tokenId) return t;
      final novosEfeitos = t.efeitos
          .map((e) => e.id == efeitoId ? e.copyWith(ativo: !e.ativo) : e)
          .toList();
      return t.copyWith(efeitos: novosEfeitos);
    }).toList();
    _atualizarMapaAtual(mapa.copyWith(tokens: novosTokens));
  }

  /// Ajusta a duração em rodadas de um efeito; remove automaticamente se chegar a <= 0.
  void ajustarRodadasEfeitoToken(String tokenId, String efeitoId, int delta) {
    final mapa = state.mapaAtual;
    if (mapa == null) return;
    final novosTokens = mapa.tokens.map((t) {
      if (t.id != tokenId) return t;
      final novosEfeitos = <EfeitoTokenMapa>[];
      for (final e in t.efeitos) {
        if (e.id != efeitoId) {
          novosEfeitos.add(e);
          continue;
        }
        final atual = e.rodadasRestantes;
        if (atual == null) {
          if (delta > 0) {
            novosEfeitos.add(e.copyWith(rodadasRestantes: delta));
          } else {
            novosEfeitos.add(e);
          }
          continue;
        }
        final novoValor = atual + delta;
        if (novoValor > 0) {
          novosEfeitos.add(e.copyWith(rodadasRestantes: novoValor));
        }
      }
      return t.copyWith(efeitos: novosEfeitos);
    }).toList();
    _atualizarMapaAtual(mapa.copyWith(tokens: novosTokens));
  }

  /// Remove manualmente um efeito (buff/debuff) de um token.
  void removerEfeitoToken(String tokenId, String efeitoId) {
    final mapa = state.mapaAtual;
    if (mapa == null) return;
    final novosTokens = mapa.tokens.map((t) {
      if (t.id != tokenId) return t;
      return t.copyWith(
        efeitos: t.efeitos.where((e) => e.id != efeitoId).toList(),
      );
    }).toList();
    _atualizarMapaAtual(mapa.copyWith(tokens: novosTokens));
  }

  /// Marca ou desmarca uma habilidade com recarga como gasta no token.
  void alternarRecargaHabilidadeToken(String tokenId, String nomeHabilidade) {
    final mapa = state.mapaAtual;
    if (mapa == null) return;
    final novosTokens = mapa.tokens.map((t) {
      if (t.id != tokenId) return t;
      final gastas = t.habilidadesGastas.contains(nomeHabilidade)
          ? t.habilidadesGastas.where((h) => h != nomeHabilidade).toList()
          : [...t.habilidadesGastas, nomeHabilidade];
      return t.copyWith(habilidadesGastas: gastas);
    }).toList();
    _atualizarMapaAtual(mapa.copyWith(tokens: novosTokens));
  }

  /// Ordena tokens por iniciativa decrescente (desempate por bônus de monstro, depois nome).
  static List<TokenNoMapa> ordenarTokensPorIniciativa(
    List<TokenNoMapa> tokens,
  ) {
    final copia = List<TokenNoMapa>.of(tokens);
    copia.sort((a, b) {
      final cmpInic = (b.iniciativa ?? -999).compareTo(a.iniciativa ?? -999);
      if (cmpInic != 0) return cmpInic;
      final cmpMod = (b.monstro?.iniciativa ?? 0).compareTo(
        a.monstro?.iniciativa ?? 0,
      );
      if (cmpMod != 0) return cmpMod;
      return a.nome.toLowerCase().compareTo(b.nome.toLowerCase());
    });
    return copia;
  }

  static bool _estaSurpreendido(TokenNoMapa t) =>
      t.condicoes.any((c) => c.toLowerCase() == 'surpreendido');

  static TokenNoMapa? _primeiroTokenAptoRodada1(List<TokenNoMapa> tokens) {
    final ordenados = ordenarTokensPorIniciativa(tokens);
    if (ordenados.isEmpty) return null;
    return ordenados.where((t) => !_estaSurpreendido(t)).firstOrNull ??
        ordenados.first;
  }

  /// Inicia o combate marcando quem foi pego Surpreendido, rolando iniciativa
  /// automática dos inimigos e liberando o botão de iniciativa para os jogadores
  /// rolarem seu próprio dado pela LAN (quando houver heróis no mapa).
  void iniciarCombateComSurpresa({
    Set<String> idsSurpresos = const {},
    bool aguardarJogadores = true,
    Random? random,
  }) {
    final mapa = state.mapaAtual;
    if (mapa == null || mapa.tokens.isEmpty) return;
    _reiniciarStatsCombate(mapa);
    final rng = random ?? _random;

    final temHerois = mapa.tokens.any((t) => t.ehHeroi);
    final esperar = aguardarJogadores && temHerois;

    final atualizados = mapa.tokens.map((t) {
      final semSurpresa = t.condicoes
          .where((c) => c.toLowerCase() != 'surpreendido')
          .toList();
      final condicoes = idsSurpresos.contains(t.id)
          ? [...semSurpresa, 'Surpreendido']
          : semSurpresa;

      if (esperar && t.ehHeroi) {
        return t.copyWith(limparIniciativa: true, condicoes: condicoes);
      }
      final mod = t.monstro?.iniciativa ?? 0;
      final rolado = 1 + rng.nextInt(20) + mod;
      return t.copyWith(iniciativa: rolado, condicoes: condicoes);
    }).toList();

    if (esperar) {
      _atualizarMapaAtual(
        mapa.copyWith(
          tokens: atualizados,
          rodadaCombate: 1,
          limparTurnoAtual: true,
          aguardandoIniciativaJogadores: true,
          acoesPadraoRestantes: 1,
          acoesMovimentoRestantes: 1,
        ),
      );
      return;
    }

    final primeiro = _primeiroTokenAptoRodada1(atualizados);
    _atualizarMapaAtual(
      mapa.copyWith(
        tokens: atualizados,
        rodadaCombate: 1,
        tokenTurnoAtualId: primeiro?.id,
        aguardandoIniciativaJogadores: false,
        acoesPadraoRestantes: 1,
        acoesMovimentoRestantes: 1,
      ),
    );
  }

  /// Inicia os turnos imediatamente com as iniciativas já recebidas (ex.: se um
  /// jogador estiver offline), rolando 1d20 apenas para quem ainda não rolou.
  void iniciarTurnosAposIniciativa({Random? random}) {
    final mapa = state.mapaAtual;
    if (mapa == null || mapa.tokens.isEmpty) return;
    final rng = random ?? _random;

    final atualizados = mapa.tokens.map((t) {
      if (t.iniciativa != null) return t;
      final mod = t.monstro?.iniciativa ?? 0;
      return t.copyWith(iniciativa: 1 + rng.nextInt(20) + mod);
    }).toList();

    final primeiro = _primeiroTokenAptoRodada1(atualizados);
    _atualizarMapaAtual(
      mapa.copyWith(
        tokens: atualizados,
        rodadaCombate: 1,
        tokenTurnoAtualId: primeiro?.id,
        aguardandoIniciativaJogadores: false,
        acoesPadraoRestantes: 1,
        acoesMovimentoRestantes: 1,
      ),
    );
  }

  /// Rola 1d20 + modificador para os combatentes da cena, reinicia na rodada 1 e destaca o 1º turno.
  void rolarIniciativaCena({
    bool manterHeroisComValor = false,
    Random? random,
  }) {
    final mapa = state.mapaAtual;
    if (mapa == null || mapa.tokens.isEmpty) return;
    _reiniciarStatsCombate(mapa);
    final rng = random ?? _random;

    final atualizados = mapa.tokens.map((t) {
      if (manterHeroisComValor && t.ehHeroi && t.iniciativa != null) {
        return t;
      }
      final mod = t.monstro?.iniciativa ?? 0;
      final rolado = 1 + rng.nextInt(20) + mod;
      return t.copyWith(iniciativa: rolado);
    }).toList();

    final primeiro = _primeiroTokenAptoRodada1(atualizados);
    _atualizarMapaAtual(
      mapa.copyWith(
        tokens: atualizados,
        rodadaCombate: 1,
        tokenTurnoAtualId: primeiro?.id,
        aguardandoIniciativaJogadores: false,
        acoesPadraoRestantes: 1,
        acoesMovimentoRestantes: 1,
      ),
    );
  }

  /// Atualiza manualmente o valor de iniciativa de um token (ex: rolagem física de jogador).
  void definirIniciativaToken(String tokenId, int valor) {
    final mapa = state.mapaAtual;
    if (mapa == null) return;
    final novosTokens = mapa.tokens
        .map((t) => t.id == tokenId ? t.copyWith(iniciativa: valor) : t)
        .toList();
    final todosHeroisRolaram =
        mapa.aguardandoIniciativaJogadores &&
        novosTokens.where((t) => t.ehHeroi).every((t) => t.iniciativa != null);
    if (todosHeroisRolaram) {
      final primeiro = _primeiroTokenAptoRodada1(novosTokens);
      _atualizarMapaAtual(
        mapa.copyWith(
          tokens: novosTokens,
          rodadaCombate: 1,
          tokenTurnoAtualId: primeiro?.id,
          aguardandoIniciativaJogadores: false,
          acoesPadraoRestantes: 1,
          acoesMovimentoRestantes: 1,
        ),
      );
      return;
    }
    _atualizarMapaAtual(mapa.copyWith(tokens: novosTokens));
  }

  /// Avança o turno ativo na fila de iniciativa; na Rodada 1 pula combatentes
  /// com a condição `Surpreendido` e remove a surpresa ao virar para a Rodada 2.
  void avancarTurno() {
    final mapa = state.mapaAtual;
    if (mapa == null || mapa.tokens.isEmpty) return;
    final ordenados = ordenarTokensPorIniciativa(mapa.tokens);
    final idxAtual = ordenados.indexWhere(
      (t) => t.id == mapa.tokenTurnoAtualId,
    );

    if (idxAtual == -1) {
      final primeiro = mapa.rodadaCombate == 1
          ? _primeiroTokenAptoRodada1(ordenados)
          : ordenados.first;
      _turnRev++;
      _atualizarMapaAtual(
        mapa.copyWith(
          tokenTurnoAtualId: primeiro?.id,
          aguardandoIniciativaJogadores: false,
          acoesPadraoRestantes: 1,
          acoesMovimentoRestantes: 1,
        ),
      );
      return;
    }

    int proxIdx = idxAtual + 1;
    if (mapa.rodadaCombate == 1) {
      while (proxIdx < ordenados.length &&
          _estaSurpreendido(ordenados[proxIdx])) {
        proxIdx++;
      }
    }

    final virouRodada = proxIdx >= ordenados.length;
    final novaRodada = virouRodada
        ? mapa.rodadaCombate + 1
        : mapa.rodadaCombate;
    final logsExpirados = <String>[];
    final tokensFinais = virouRodada
        ? mapa.tokens.map((t) {
            var atualizado = t;
            if (mapa.rodadaCombate == 1 && _estaSurpreendido(atualizado)) {
              atualizado = atualizado.copyWith(
                condicoes: atualizado.condicoes
                    .where((c) => c.toLowerCase() != 'surpreendido')
                    .toList(),
              );
            }
            if (atualizado.efeitos.isNotEmpty) {
              final novosEfeitos = <EfeitoTokenMapa>[];
              var alterouEfeitos = false;
              for (final ef in atualizado.efeitos) {
                if (!ef.ativo || ef.rodadasRestantes == null) {
                  novosEfeitos.add(ef);
                  continue;
                }
                alterouEfeitos = true;
                final restante = ef.rodadasRestantes! - 1;
                if (restante > 0) {
                  novosEfeitos.add(ef.copyWith(rodadasRestantes: restante));
                } else {
                  logsExpirados.add(
                    '⏱️ Efeito "${ef.nome}" expirou e foi removido de ${atualizado.nome}.',
                  );
                }
              }
              if (alterouEfeitos) {
                atualizado = atualizado.copyWith(efeitos: novosEfeitos);
              }
            }
            return atualizado;
          }).toList()
        : mapa.tokens;
    final proxToken = virouRodada ? ordenados.first : ordenados[proxIdx];

    final novoLog = logsExpirados.isEmpty
        ? mapa.logCombateRecente
        : [
            ...mapa.logCombateRecente,
            ...logsExpirados,
          ];
    final logLimitado = novoLog.length > 50
        ? novoLog.sublist(novoLog.length - 50)
        : novoLog;

    _turnRev++;
    _atualizarMapaAtual(
      mapa.copyWith(
        tokens: tokensFinais,
        rodadaCombate: novaRodada,
        tokenTurnoAtualId: proxToken.id,
        acoesPadraoRestantes: 1,
        acoesMovimentoRestantes: 1,
        logCombateRecente: logLimitado,
      ),
    );
  }

  RelatorioCombateLan _gerarRelatorioCombateAtual(
    MapaBatalhaMestre mapa, {
    required bool vitoria,
  }) {
    final rodadas = max(1, mapa.rodadaCombate);
    final idsHerois = <String>{
      for (final t in mapa.tokens.where((t) => t.ehHeroi)) t.id,
      ..._statsCombatePorHeroi.keys,
    };
    final lista = <EstatisticaJogadorCombateLan>[];
    for (final id in idsHerois) {
      final tok = mapa.tokens.where((t) => t.id == id).firstOrNull;
      final elenco = state.sessaoAtual?.elenco
          .where((e) => e.characterId == id)
          .firstOrNull;
      final nome = tok?.nome ?? elenco?.nomePersonagem ?? 'Herói';
      final stats = _statsCombatePorHeroi[id] ?? ArenaStatsCollector();
      final rep = stats.gerarRelatorio(rodadas: rodadas, vitoria: vitoria);
      lista.add(
        EstatisticaJogadorCombateLan(
          characterId: id,
          nomePersonagem: nome,
          rodadasTotais: rodadas,
          totalAtaques: rep.totalAtaquesRealizados,
          totalAcertos: rep.totalAcertos,
          totalCriticos: rep.totalCriticos,
          danoTotalCausado: rep.danoTotalCausado,
          maiorDanoGolpe: rep.maiorDanoGolpe,
          danoTotalRecebido: rep.danoTotalRecebido,
          pmGasto: rep.pmGasto,
          magiasLancadas: rep.magiasLancadas,
        ),
      );
    }
    lista.sort((a, b) => b.danoTotalCausado.compareTo(a.danoTotalCausado));
    return RelatorioCombateLan(
      id: 'rel_${DateTime.now().microsecondsSinceEpoch}',
      rodadasTotais: rodadas,
      vitoria: vitoria,
      jogadores: lista,
    );
  }

  /// Verifica se todos os inimigos do mapa chegaram a 0 PV durante combate ativo
  /// e encerra automaticamente exibindo as estatísticas individuais e do grupo.
  void _verificarFimDeCombateAutomatico(MapaBatalhaMestre mapa) {
    if (mapa.tokenTurnoAtualId == null) return;
    final inimigos = mapa.tokens.where((t) => !t.ehHeroi).toList();
    if (inimigos.isEmpty) return;
    if (inimigos.every((t) => t.pvAtual <= 0)) {
      encerrarCombate(vitoriaAutomatica: true);
    }
  }

  /// Encerra o rastreador de turnos na cena atual sem remover tokens e gera
  /// o relatório consolidado de combate para o Mestre e todos os jogadores LAN.
  void encerrarCombate({bool vitoriaAutomatica = false}) {
    final mapa = state.mapaAtual;
    if (mapa == null) return;
    final inimigos = mapa.tokens.where((t) => !t.ehHeroi).toList();
    final vitoria =
        vitoriaAutomatica ||
        (inimigos.isNotEmpty && inimigos.every((t) => t.pvAtual <= 0));
    final gerarRelatorio =
        mapa.tokenTurnoAtualId != null ||
        _statsCombatePorHeroi.isNotEmpty ||
        vitoriaAutomatica;
    final relatorioCandidato = gerarRelatorio
        ? _gerarRelatorioCombateAtual(mapa, vitoria: vitoria)
        : null;
    final houveAtividade =
        vitoria ||
        mapa.rodadaCombate > 1 ||
        (relatorioCandidato?.jogadores.any(
              (j) =>
                  j.totalAtaques > 0 ||
                  j.danoTotalCausado > 0 ||
                  j.danoTotalRecebido > 0 ||
                  j.pmGasto > 0 ||
                  j.magiasLancadas > 0,
            ) ??
            false);
    final relatorio =
        (relatorioCandidato != null &&
            relatorioCandidato.jogadores.isNotEmpty &&
            houveAtividade)
        ? relatorioCandidato
        : null;
    _statsCombatePorHeroi.clear();

    final mapaEncerrado = mapa.copyWith(
      rodadaCombate: 1,
      limparTurnoAtual: true,
      aguardandoIniciativaJogadores: false,
      acoesPadraoRestantes: 1,
      acoesMovimentoRestantes: 1,
      logCombateRecente: const [],
    );
    final campanhas = _substituirMapa(mapaEncerrado);
    if (campanhas == null) return;
    _ultimaMudancaEhEdicaoMapa = true;
    emit(
      state.copyWith(
        campanhas: campanhas,
        ultimoRelatorioCombate: relatorio,
      ),
    );
    _agendarPublicacaoSnapshotLan(mapaEncerrado);
  }

  void enviarMapaAosJogadores() {
    final mapa = state.mapaAtual;
    if (mapa != null &&
        _hostService != null &&
        state.statusLan != StatusConexaoLan.desligado) {
      unawaited(
        _hostService!.publicarSnapshotMesa(
          _criarSnapshotLanSeguro(mapa),
        ),
      );
    }
    emit(state.copyWith(enviandoMapaAosJogadores: true));
    Future.delayed(const Duration(milliseconds: 600), () {
      if (!isClosed) {
        emit(
          state.copyWith(
            enviandoMapaAosJogadores: false,
            ultimoEnvioMapa: DateTime.now(),
          ),
        );
      }
    });
  }

  void registrarPontoMedicao(Posicao2D pos) {
    if (state.pontoOrigemMedicao == null || state.pontoDestinoMedicao != null) {
      emit(state.copyWith(pontoOrigemMedicao: pos, limparDestinoMedicao: true));
    } else {
      emit(state.copyWith(pontoDestinoMedicao: pos));
    }
  }

  void limparMedicao() {
    emit(state.copyWith(limparMedicao: true));
  }

  void soltarPing(Posicao2D pos) {
    final lista = [...state.pingsAtivos, pos];
    emit(state.copyWith(pingsAtivos: lista));
    Future.delayed(const Duration(seconds: 4), () {
      if (!isClosed) {
        final atualizados = state.pingsAtivos.where((p) => p != pos).toList();
        emit(state.copyWith(pingsAtivos: atualizados));
      }
    });
  }

  // ===========================================================================
  // ÁREAS DE EFEITO T20 E RESOLUÇÃO DE MAGIAS LAN (OPÇÃO A)
  // ===========================================================================

  void configurarFerramentaAreaMestre({
    TipoArea? forma,
    double? tamanhoMetros,
  }) {
    emit(
      state.copyWith(
        formaAreaMestre: forma,
        tamanhoAreaMestreMetros: tamanhoMetros,
      ),
    );
  }

  /// Projeta ou atualiza o template de Área de Efeito do Mestre no mapa atual
  /// e sincroniza com os jogadores conectados via LAN (respeitando Fog of War).
  void projetarAreaMestre({
    Posicao2D? pontoAlvo,
    VerticeGrid? verticeAlvo,
    Posicao2D? origemOverride,
    String? rotulo,
  }) {
    final mapa = state.mapaAtual;
    if (mapa == null) return;

    final tokenOrigemId =
        state.tokenSelecionadoParaMoverId ?? mapa.tokenTurnoAtualId;
    final tokenOrigem = tokenOrigemId != null
        ? mapa.tokens.where((t) => t.id == tokenOrigemId).firstOrNull
        : null;
    final tipo = state.formaAreaMestre;
    final metros = state.tamanhoAreaMestreMetros;
    final ehDirecional = tipo == TipoArea.cone || tipo == TipoArea.linha;
    final posOrigem =
        origemOverride ??
        tokenOrigem?.posicao ??
        (ehDirecional
            ? const Posicao2D(0, 0)
            : (pontoAlvo ?? const Posicao2D(0, 0)));
    final calc = _geometriaGrid.calcularAreaTaticaNoMapa(
      mapa: mapa.comoGridMapa,
      posLancador: posOrigem,
      tipoArea: tipo,
      tamanhoMetros: metros,
      pontoAlvo: pontoAlvo ?? posOrigem,
      verticeAlvo: verticeAlvo,
    );

    final areaMestre = AreaEfeitoAtivaLan(
      id: 'aoe_mestre',
      criadorId: 'mestre',
      rotulo:
          rotulo ?? 'Mestre • ${tipo.name.toUpperCase()} ${metros.toStringAsFixed(1)}m',
      tipo: tipo,
      tamanhoMetros: metros,
      celulasAfetadas: calc.celulasArea,
      celulasBloqueadas: calc.celulasBloqueadas,
      centroVertice: calc.centroVertice,
      ehDoMestre: true,
    );

    final outras = state.areasEfeitoAtivas
        .where((a) => a.criadorId != 'mestre')
        .toList();
    emit(state.copyWith(areasEfeitoAtivas: [...outras, areaMestre]));
    _agendarPublicacaoSnapshotLan(mapa);
  }

  /// Remove templates de Área de Efeito (todos ou apenas os de [criadorId]).
  void limparAreasEfeito({String? criadorId}) {
    if (state.areasEfeitoAtivas.isEmpty) return;
    final novas = criadorId == null
        ? const <AreaEfeitoAtivaLan>[]
        : state.areasEfeitoAtivas
              .where((a) => a.criadorId != criadorId)
              .toList();
    emit(state.copyWith(areasEfeitoAtivas: novas));
    final mapa = state.mapaAtual;
    if (mapa != null) {
      _agendarPublicacaoSnapshotLan(mapa);
    }
  }

  /// Retorna todos os tokens do mapa atual que tocam nos quadrados afetados por [area]
  /// (ou pela área ativa do Mestre/mais recente caso [area] seja omitida).
  List<TokenNoMapa> tokensAfetadosPelaArea([AreaEfeitoAtivaLan? area]) {
    final mapa = state.mapaAtual;
    final areaAlvo = area ?? state.areasEfeitoAtivas.lastOrNull;
    if (mapa == null || areaAlvo == null) return const [];

    final celulas = areaAlvo.celulasAfetadas;
    if (celulas.isEmpty) return const [];

    final atingidos = <TokenNoMapa>[];
    for (final tok in mapa.tokens) {
      final ocupadas = tok.posicao.celulasOcupadas(tok.tamanhoQuadrados);
      if (ocupadas.any(celulas.contains)) {
        atingidos.add(tok);
      }
    }
    return atingidos;
  }

  /// Aplica dano ou cura em lote a múltiplos tokens do mapa atual de uma só vez.
  void aplicarDanoOuCuraEmLote({
    required List<String> tokenIds,
    required int valor,
    bool ehCura = false,
    bool ehMetade = false,
    String? motivo,
    String? atacanteHeroiId,
  }) {
    final mapa = state.mapaAtual;
    if (mapa == null || tokenIds.isEmpty || valor <= 0) return;

    final idsSet = tokenIds.toSet();
    final valorEfetivo = ehMetade ? (valor / 2).floor() : valor;
    final delta = ehCura ? valorEfetivo : -valorEfetivo;

    int danoTotalAplicado = 0;
    final novosTokens = mapa.tokens.map((t) {
      if (!idsSet.contains(t.id)) return t;
      final novoPv = (t.pvAtual + delta).clamp(0, max(1, t.pvMax)).toInt();
      if (!ehCura && valorEfetivo > 0) {
        danoTotalAplicado += valorEfetivo;
        if (t.ehHeroi) {
          _obterStatsHeroi(t.id).registrarDanoRecebido(valorEfetivo);
        }
      }
      return t.copyWith(pvAtual: novoPv);
    }).toList();

    if (!ehCura &&
        atacanteHeroiId != null &&
        atacanteHeroiId.isNotEmpty &&
        danoTotalAplicado > 0) {
      // Já registrou custoPm + contagem da magia no lançamento; acumula o dano resolvido.
      _obterStatsHeroi(atacanteHeroiId).registrarDanoMagia(danoTotalAplicado);
    }

    final mapaAtualizado = mapa.copyWith(tokens: novosTokens);
    _atualizarMapaAtual(mapaAtualizado);
    if (motivo != null && motivo.trim().isNotEmpty) {
      emit(state.copyWith(logsRedeLan: _anexarLogRedeLan(motivo)));
    }
    if (!ehCura) {
      _verificarFimDeCombateAutomatico(mapaAtualizado);
    }
  }

  /// Resolve um único alvo de [magiaLanPendente] (Opção A: Total, Metade ou Ignorar).
  void resolverAlvoMagiaLanPendente({
    required String tokenId,
    required bool aplicar,
    bool ehMetade = false,
  }) {
    final pendente = state.magiaLanPendente;
    if (pendente == null) return;

    if (aplicar) {
      aplicarDanoOuCuraEmLote(
        tokenIds: [tokenId],
        valor: pendente.valorRolado,
        ehCura: pendente.ehCura,
        ehMetade: ehMetade,
        atacanteHeroiId: pendente.lancadorId,
      );
    }

    final restantes = pendente.alvosPendentesIds
        .where((id) => id != tokenId)
        .toList();
    if (restantes.isEmpty) {
      emit(state.copyWith(limparMagiaLanPendente: true));
    } else {
      final atualizada = pendente.copyWith(alvosPendentesIds: restantes);
      final novaFila = [atualizada, ...state.magiasLanPendentes.skip(1)];
      emit(state.copyWith(magiasLanPendentes: novaFila));
    }
  }

  /// Resolve todos os alvos restantes de [magiaLanPendente] de uma só vez (Total, Metade ou Ignorar).
  void resolverTodosMagiaLanPendente({
    required bool aplicar,
    bool ehMetade = false,
  }) {
    final pendente = state.magiaLanPendente;
    if (pendente == null) return;

    if (aplicar && pendente.alvosPendentesIds.isNotEmpty) {
      aplicarDanoOuCuraEmLote(
        tokenIds: pendente.alvosPendentesIds,
        valor: pendente.valorRolado,
        ehCura: pendente.ehCura,
        ehMetade: ehMetade,
        atacanteHeroiId: pendente.lancadorId,
      );
    }
    emit(state.copyWith(limparMagiaLanPendente: true));
  }

  void descartarMagiaLanPendente() {
    if (state.magiaLanPendente == null) return;
    emit(state.copyWith(limparMagiaLanPendente: true));
  }

  // ===========================================================================
  // NOTAS DA SESSÃO E CHECKLIST (PARTE 5)
  // ===========================================================================

  void atualizarNotasSessao(String texto) {
    final ses = state.sessaoAtual;
    if (ses == null) return;
    _atualizarSessaoAtual(ses.copyWith(notasSessaoTexto: texto));
  }

  void alternarFixarNotaSessao() {
    final ses = state.sessaoAtual;
    if (ses == null) return;
    _atualizarSessaoAtual(ses.copyWith(notaFixada: !ses.notaFixada));
  }

  void adicionarItemChecklist(String texto) {
    final ses = state.sessaoAtual;
    if (ses == null || texto.trim().isEmpty) return;
    final item = ItemChecklistNota(id: _nextId('chk'), texto: texto.trim());
    _atualizarSessaoAtual(
      ses.copyWith(checklistNotas: [...ses.checklistNotas, item]),
    );
  }

  void alternarItemChecklist(String itemId) {
    final ses = state.sessaoAtual;
    if (ses == null) return;
    final novos = ses.checklistNotas.map((it) {
      return it.id == itemId ? it.copyWith(concluido: !it.concluido) : it;
    }).toList();
    _atualizarSessaoAtual(ses.copyWith(checklistNotas: novos));
  }

  void removerItemChecklist(String itemId) {
    final ses = state.sessaoAtual;
    if (ses == null) return;
    final novos = ses.checklistNotas.where((it) => it.id != itemId).toList();
    _atualizarSessaoAtual(ses.copyWith(checklistNotas: novos));
  }

  // ===========================================================================
  // PERIGOS E GERADOR DE NOMES (PARTE 5)
  // ===========================================================================

  void alternarFixarPerigo(String perigoId) {
    final novos = state.perigos.map((p) {
      return p.id == perigoId ? p.copyWith(fixado: !p.fixado) : p;
    }).toList();
    emit(state.copyWith(perigos: novos));
  }

  void gerarNomeAleatorio({
    required String raca,
    required String genero,
    required String tom,
  }) {
    final nomesBanco =
        CatalogoMestrePadrao.bancoNomesPorRaca[raca] ??
        CatalogoMestrePadrao.bancoNomesPorRaca['Humano']!;
    final sobrenomes =
        CatalogoMestrePadrao.bancoSobrenomesPorRaca[raca] ??
        CatalogoMestrePadrao.bancoSobrenomesPorRaca['Humano']!;

    final poolNomes = _filtrarPorGenero(nomesBanco, genero);
    final primeiroNome = poolNomes[_random.nextInt(poolNomes.length)];
    final sobrenome = _escolherSobrenomePorTom(sobrenomes, tom);

    final nomeCompleto = '$primeiroNome $sobrenome';
    final historico = [nomeCompleto, ...state.historicoNomes.take(19)];
    emit(
      state.copyWith(nomeGeradoAtual: nomeCompleto, historicoNomes: historico),
    );
  }

  List<String> _filtrarPorGenero(List<String> nomes, String genero) {
    if (genero == 'Feminino') {
      final fem = nomes
          .where((n) => n.endsWith('a') || n.endsWith('n') || n.endsWith('y'))
          .toList();
      if (fem.isNotEmpty) return fem;
    } else if (genero == 'Masculino') {
      final masc = nomes.where((n) => !n.endsWith('a')).toList();
      if (masc.isNotEmpty) return masc;
    }
    return nomes;
  }

  String _escolherSobrenomePorTom(List<String> sobrenomes, String tom) {
    final base = sobrenomes[_random.nextInt(sobrenomes.length)];
    switch (tom) {
      case 'Épico':
        const titulosEpicos = ['o Destemido', 'Lâmina-Rubra', 'da Aurora'];
        return _random.nextBool()
            ? base
            : '$base, ${titulosEpicos[_random.nextInt(titulosEpicos.length)]}';
      case 'Cômico':
        const apelidos = ['Pés-Trocados', 'Quebra-Caneco', 'Sem-Sortudo'];
        return apelidos[_random.nextInt(apelidos.length)];
      case 'Rústico':
        const rusticos = ['da Pedra', 'do Mato', 'Couro-Cru'];
        return _random.nextBool()
            ? base
            : rusticos[_random.nextInt(rusticos.length)];
      default:
        return base;
    }
  }

  void favoritarNome(String nome) {
    if (state.nomesFavoritos.contains(nome)) {
      final novos = state.nomesFavoritos.where((n) => n != nome).toList();
      emit(state.copyWith(nomesFavoritos: novos));
    } else {
      emit(state.copyWith(nomesFavoritos: [nome, ...state.nomesFavoritos]));
    }
  }
}
