import '../../../domain/entities/combate/grid_tatico.dart';
import '../../../domain/entities/entidade_sessao_lan/sessao_lan_modelos.dart';
import '../../../domain/entities/habilidades/modelos_habilidade_duracao.dart';
import '../../../domain/entities/mestre/modelos_mestre.dart';
import '../../../domain/services/combate_services/calculadora_tatica_t20.dart';

/// Ferramenta ativa no Editor / Controlador de Mapa de Batalha do Mestre.
enum FerramentaMapaMestre {
  moverPersonagens('Mover Personagens', 'Toque em um herói e mova-o pelo grid tático.'),
  posicionarTokens('Posicionar Elenco', 'Toque em uma célula para posicionar o personagem selecionado.'),
  pintarTerreno('Pintar Terreno', 'Altere células entre Normal, Difícil (3m) e Obstáculo.'),
  nevoaDeGuerra('Fog of War (Revelar)', 'Toque nas células para revelar ou ocultar para os jogadores.');

  final String rotulo;
  final String dica;
  const FerramentaMapaMestre(this.rotulo, this.dica);
}

class MestreState {
  final List<CampanhaMestre> campanhas;
  final String? campanhaSelecionadaId;
  final String? aventuraSelecionadaId;
  final String? sessaoSelecionadaId;
  final String? mapaSelecionadoId;

  // Estado Frontend de Conexão LAN (ADR-004 UI)
  final StatusConexaoLan statusLan;
  final String ipHostLocal;
  final int portaHostLan;
  final List<String> logsRedeLan;

  // Estado do Editor e Controlador de Mapa de Batalha (RF-M6, RF-M7)
  final FerramentaMapaMestre ferramentaMapa;
  final TipoTerreno pincelTerreno;
  final String condicaoPerigoPincel;
  final String? tokenSelecionadoParaMoverId;
  final String? heroiSelecionadoParaPosicionarId;
  final Set<Posicao2D> celulasAlcancaveisToken;
  final Map<Posicao2D, double> custosMovimentoToken;
  final Map<Posicao2D, AvaliacaoPosicaoGrid> avaliacoesTaticasToken;
  final bool movimentoLivreMestre;
  final PapelView papelVisualizacao;

  // Escudo do Mestre (RF-M4)
  final List<PerigoMestre> perigos;
  final List<String> historicoNomes;
  final String? nomeGeradoAtual;
  final List<String> nomesFavoritos;

  // Estado da Mesa de Jogo (Parte 4)
  final bool enviandoMapaAosJogadores;
  final DateTime? ultimoEnvioMapa;
  final Posicao2D? pontoOrigemMedicao;
  final Posicao2D? pontoDestinoMedicao;
  final List<Posicao2D> pingsAtivos;
  final int revisaoBestiario;

  // Ferramenta de Área de Efeito T20 e Fila de Arbitragem de Magias vindas da LAN
  final List<AreaEfeitoAtivaLan> areasEfeitoAtivas;
  final TipoArea formaAreaMestre;
  final double tamanhoAreaMestreMetros;
  final List<EventoMagiaLanPendente> magiasLanPendentes;
  final RelatorioCombateLan? ultimoRelatorioCombate;

  const MestreState({
    required this.campanhas,
    this.campanhaSelecionadaId,
    this.aventuraSelecionadaId,
    this.sessaoSelecionadaId,
    this.mapaSelecionadoId,
    this.statusLan = StatusConexaoLan.desligado,
    this.ipHostLocal = '192.168.1.104',
    this.portaHostLan = 7777,
    this.logsRedeLan = const [],
    this.ferramentaMapa = FerramentaMapaMestre.moverPersonagens,
    this.pincelTerreno = TipoTerreno.obstaculo,
    this.condicaoPerigoPincel = 'Enredado',
    this.tokenSelecionadoParaMoverId,
    this.heroiSelecionadoParaPosicionarId,
    this.celulasAlcancaveisToken = const {},
    this.custosMovimentoToken = const {},
    this.avaliacoesTaticasToken = const {},
    this.movimentoLivreMestre = false,
    this.papelVisualizacao = const VisaoMestre(),
    this.perigos = const [],
    this.historicoNomes = const [],
    this.nomeGeradoAtual,
    this.nomesFavoritos = const [],
    this.enviandoMapaAosJogadores = false,
    this.ultimoEnvioMapa,
    this.pontoOrigemMedicao,
    this.pontoDestinoMedicao,
    this.pingsAtivos = const [],
    this.revisaoBestiario = 0,
    this.areasEfeitoAtivas = const [],
    this.formaAreaMestre = TipoArea.esfera,
    this.tamanhoAreaMestreMetros = 6.0,
    this.magiasLanPendentes = const [],
    this.ultimoRelatorioCombate,
  });

  /// Cabeça da fila de arbitragem LAN (compatibilidade com a UI de resolução rápida).
  EventoMagiaLanPendente? get magiaLanPendente =>
      magiasLanPendentes.firstOrNull;

  CampanhaMestre? get campanhaAtual {
    if (campanhas.isEmpty) return null;
    return campanhas
            .where((c) => c.id == campanhaSelecionadaId)
            .firstOrNull ??
        campanhas.first;
  }

  AventuraMestre? get aventuraAtual {
    final camp = campanhaAtual;
    if (camp == null || camp.aventuras.isEmpty) return null;
    return camp.aventuras
            .where((a) => a.id == aventuraSelecionadaId)
            .firstOrNull ??
        camp.aventuras.first;
  }

  SessaoJogo? get sessaoAtual {
    final av = aventuraAtual;
    if (av == null || av.sessoes.isEmpty) return null;
    return av.sessoes
            .where((s) => s.id == sessaoSelecionadaId)
            .firstOrNull ??
        av.sessoes.first;
  }

  MapaBatalhaMestre? get mapaAtual {
    final av = aventuraAtual;
    if (av == null || av.mapas.isEmpty) return null;
    final idAlvo = mapaSelecionadoId ?? sessaoAtual?.mapaAtivoId;
    return av.mapas.where((m) => m.id == idAlvo).firstOrNull ?? av.mapas.first;
  }

  /// Mapa explicitamente conectado à sessão atual (`sessaoAtual.mapaAtivoId`).
  /// Retorna `null` se não houver sessão ativa ou se a sessão não tiver mapa vinculado.
  MapaBatalhaMestre? get mapaConectadoSessao {
    final av = aventuraAtual;
    final idMapaSessao = sessaoAtual?.mapaAtivoId;
    if (av == null || idMapaSessao == null || idMapaSessao.isEmpty) {
      return null;
    }
    return av.mapas.where((m) => m.id == idMapaSessao).firstOrNull;
  }

  /// Retorna o mapa projetado conforme o papel atual (Visão do Mestre vs Ver como Jogador).
  MapaBatalhaMestre? get mapaProjetado {
    final m = mapaAtual;
    if (m == null) return null;
    return projectMapaFor(papelVisualizacao, m);
  }

  bool get estaEmPreviewJogador => papelVisualizacao is! VisaoMestre;

  MestreState copyWith({
    List<CampanhaMestre>? campanhas,
    String? campanhaSelecionadaId,
    String? aventuraSelecionadaId,
    String? sessaoSelecionadaId,
    String? mapaSelecionadoId,
    bool limparSelecaoContexto = false,
    StatusConexaoLan? statusLan,
    String? ipHostLocal,
    int? portaHostLan,
    List<String>? logsRedeLan,
    FerramentaMapaMestre? ferramentaMapa,
    TipoTerreno? pincelTerreno,
    String? condicaoPerigoPincel,
    String? tokenSelecionadoParaMoverId,
    bool limparTokenSelecionado = false,
    String? heroiSelecionadoParaPosicionarId,
    Set<Posicao2D>? celulasAlcancaveisToken,
    Map<Posicao2D, double>? custosMovimentoToken,
    Map<Posicao2D, AvaliacaoPosicaoGrid>? avaliacoesTaticasToken,
    bool? movimentoLivreMestre,
    PapelView? papelVisualizacao,
    List<PerigoMestre>? perigos,
    List<String>? historicoNomes,
    String? nomeGeradoAtual,
    List<String>? nomesFavoritos,
    bool? enviandoMapaAosJogadores,
    DateTime? ultimoEnvioMapa,
    Posicao2D? pontoOrigemMedicao,
    bool limparMedicao = false,
    bool limparDestinoMedicao = false,
    Posicao2D? pontoDestinoMedicao,
    List<Posicao2D>? pingsAtivos,
    int? revisaoBestiario,
    List<AreaEfeitoAtivaLan>? areasEfeitoAtivas,
    TipoArea? formaAreaMestre,
    double? tamanhoAreaMestreMetros,
    List<EventoMagiaLanPendente>? magiasLanPendentes,
    bool limparMagiaLanPendente = false,
    RelatorioCombateLan? ultimoRelatorioCombate,
    bool limparRelatorioCombate = false,
  }) {
    final filaMagias = limparMagiaLanPendente
        ? (this.magiasLanPendentes.length > 1
              ? this.magiasLanPendentes.sublist(1)
              : const <EventoMagiaLanPendente>[])
        : (magiasLanPendentes ?? this.magiasLanPendentes);
    return MestreState(
      campanhas: campanhas ?? this.campanhas,
      campanhaSelecionadaId: limparSelecaoContexto
          ? campanhaSelecionadaId
          : (campanhaSelecionadaId ?? this.campanhaSelecionadaId),
      aventuraSelecionadaId: limparSelecaoContexto
          ? aventuraSelecionadaId
          : (aventuraSelecionadaId ?? this.aventuraSelecionadaId),
      sessaoSelecionadaId: limparSelecaoContexto
          ? sessaoSelecionadaId
          : (sessaoSelecionadaId ?? this.sessaoSelecionadaId),
      mapaSelecionadoId: limparSelecaoContexto
          ? mapaSelecionadoId
          : (mapaSelecionadoId ?? this.mapaSelecionadoId),
      statusLan: statusLan ?? this.statusLan,
      ipHostLocal: ipHostLocal ?? this.ipHostLocal,
      portaHostLan: portaHostLan ?? this.portaHostLan,
      logsRedeLan: logsRedeLan ?? this.logsRedeLan,
      ferramentaMapa: ferramentaMapa ?? this.ferramentaMapa,
      pincelTerreno: pincelTerreno ?? this.pincelTerreno,
      condicaoPerigoPincel: condicaoPerigoPincel ?? this.condicaoPerigoPincel,
      tokenSelecionadoParaMoverId: limparTokenSelecionado
          ? null
          : (tokenSelecionadoParaMoverId ?? this.tokenSelecionadoParaMoverId),
      heroiSelecionadoParaPosicionarId: heroiSelecionadoParaPosicionarId ??
          this.heroiSelecionadoParaPosicionarId,
      celulasAlcancaveisToken:
          celulasAlcancaveisToken ?? this.celulasAlcancaveisToken,
      custosMovimentoToken: custosMovimentoToken ?? this.custosMovimentoToken,
      avaliacoesTaticasToken:
          avaliacoesTaticasToken ??
          (celulasAlcancaveisToken != null && celulasAlcancaveisToken.isEmpty
              ? const {}
              : this.avaliacoesTaticasToken),
      movimentoLivreMestre: movimentoLivreMestre ?? this.movimentoLivreMestre,
      papelVisualizacao: papelVisualizacao ?? this.papelVisualizacao,
      perigos: perigos ?? this.perigos,
      historicoNomes: historicoNomes ?? this.historicoNomes,
      nomeGeradoAtual: nomeGeradoAtual ?? this.nomeGeradoAtual,
      nomesFavoritos: nomesFavoritos ?? this.nomesFavoritos,
      enviandoMapaAosJogadores:
          enviandoMapaAosJogadores ?? this.enviandoMapaAosJogadores,
      ultimoEnvioMapa: ultimoEnvioMapa ?? this.ultimoEnvioMapa,
      pontoOrigemMedicao:
          limparMedicao ? null : (pontoOrigemMedicao ?? this.pontoOrigemMedicao),
      pontoDestinoMedicao: (limparMedicao || limparDestinoMedicao)
          ? null
          : (pontoDestinoMedicao ?? this.pontoDestinoMedicao),
      pingsAtivos: pingsAtivos ?? this.pingsAtivos,
      revisaoBestiario: revisaoBestiario ?? this.revisaoBestiario,
      areasEfeitoAtivas: areasEfeitoAtivas ?? this.areasEfeitoAtivas,
      formaAreaMestre: formaAreaMestre ?? this.formaAreaMestre,
      tamanhoAreaMestreMetros:
          tamanhoAreaMestreMetros ?? this.tamanhoAreaMestreMetros,
      magiasLanPendentes: filaMagias,
      ultimoRelatorioCombate: limparRelatorioCombate
          ? null
          : (ultimoRelatorioCombate ?? this.ultimoRelatorioCombate),
    );
  }
}
