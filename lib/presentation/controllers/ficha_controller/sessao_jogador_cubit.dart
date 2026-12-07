import 'dart:async';
import 'dart:math';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../domain/entities/combate/grid_tatico.dart';
import '../../../domain/entities/entidade_sessao_lan/sessao_lan_modelos.dart';
import '../../../domain/entities/habilidades/modelos_habilidade_duracao.dart';
import '../../../domain/services/sessao_lan/sessao_lan_transport.dart';
import '../../../domain/services/sessao_lan/sessao_preferencias_service.dart';
import '../../widgets/token_avatar_widget.dart';
import 'ficha_state.dart';
import 'sessao_jogador_state.dart';

/// Gerencia o ciclo de conexão do Jogador à mesa LAN do Mestre sem acoplar
/// a entidade [Personagem] à camada de transporte.
class SessaoJogadorCubit extends Cubit<SessaoJogadorState> {
  static RegExp get regexCodigoValido => CodigoSalaLan.regexValido;

  final SessaoClienteService _clienteService;
  final FichaState Function() _lerFichaState;
  final bool _autoPersistirPreferencias;
  final bool _disposeClienteAoFechar;

  StreamSubscription<EventoSessaoCliente>? _eventosSub;
  StreamSubscription<SnapshotMesa>? _snapshotSub;
  StreamSubscription<RespostaComandoLan>? _respostasSub;
  int _seqComandoLocal = 0;
  DateTime? _ultimoEnvioAgenteAuto;
  static const Duration _debounceEnvioAgente = Duration(milliseconds: 350);

  SessaoJogadorCubit({
    required SessaoClienteService clienteService,
    required FichaState Function() lerFichaState,
    bool autoCarregarPreferencias = true,
    bool autoPersistirPreferencias = true,
    bool disposeClienteAoFechar = false,
  }) : _clienteService = clienteService,
       _lerFichaState = lerFichaState,
       _autoPersistirPreferencias = autoPersistirPreferencias,
       _disposeClienteAoFechar = disposeClienteAoFechar,
       super(const SessaoJogadorState()) {
    _eventosSub = _clienteService.eventos.listen(_aoReceberEvento);
    _snapshotSub = _clienteService.streamEstadoMesa.listen(_aoReceberSnapshot);
    _respostasSub = _clienteService.respostasComando.listen(
      _aoReceberRespostaComando,
    );
    if (autoCarregarPreferencias) {
      carregarPreferencias();
    }
  }

  String _gerarCommandId(String charId) {
    _seqComandoLocal++;
    return 'cmd_${charId}_${_seqComandoLocal}_${DateTime.now().microsecondsSinceEpoch}';
  }

  Future<String?> _enviarAcaoMapaComProtocolo(
    Map<String, dynamic> acaoBase, {
    bool incluirTurnRev = true,
  }) async {
    if (state.estadoConexao != EstadoConexaoJogador.conectado) return null;
    final charId = _lerFichaState().personagem.id;
    final commandId =
        (acaoBase['commandId']?.toString().isNotEmpty ?? false)
            ? acaoBase['commandId'].toString()
            : _gerarCommandId(charId);
    final payload = <String, dynamic>{
      ...acaoBase,
      'characterId': charId,
      'commandId': commandId,
      if (incluirTurnRev && state.ultimoSnapshot != null)
        'turnRev': state.ultimoSnapshot!.turnRev,
    };
    if (!isClosed) {
      emit(
        state.copyWith(
          comandosEmVoo: {...state.comandosEmVoo, commandId},
        ),
      );
    }
    await _clienteService.enviarAcaoMapa(payload);
    return commandId;
  }

  /// Gate Human-in-the-Loop: registra uma sugestão de ação montada por um agente
  /// local (`jogador` ou `tatico`) aguardando confirmação em 1 toque do usuário.
  void proporIntencaoAgente(IntencaoAcaoAgenteLan intencao) {
    if (isClosed) return;
    emit(state.copyWith(intencaoAgentePendente: intencao));
  }

  /// Confirma em 1 toque a intenção proposta pelo agente e envia pela LAN com
  /// `commandId` e `turnRev` (com debounce de segurança contra rajadas).
  Future<String?> confirmarIntencaoAgente({bool respeitarDebounce = true}) async {
    final pendente = state.intencaoAgentePendente;
    if (pendente == null) return null;
    if (respeitarDebounce && _ultimoEnvioAgenteAuto != null) {
      if (DateTime.now().difference(_ultimoEnvioAgenteAuto!) <
          _debounceEnvioAgente) {
        return null;
      }
    }
    _ultimoEnvioAgenteAuto = DateTime.now();
    emit(state.copyWith(limparIntencaoAgente: true));
    return _enviarAcaoMapaComProtocolo(pendente.acaoMapa);
  }

  void descartarIntencaoAgente() {
    if (isClosed || state.intencaoAgentePendente == null) return;
    emit(state.copyWith(limparIntencaoAgente: true));
  }

  /// Normaliza entrada do usuário: uppercase e prefixo `T20-` automático quando
  /// informados 4 dígitos ou `T20XXXX` sem hífen.
  static String normalizarCodigoSala(String raw) =>
      CodigoSalaLan.normalizar(raw);

  static bool ehCodigoValido(String codigo) => CodigoSalaLan.ehValido(codigo);

  Future<void> carregarPreferencias() async {
    final prefs = await SessaoPreferenciasService.carregar();
    if (isClosed) return;
    emit(
      state.copyWith(
        nomeJogador: prefs.nomeJogador,
        codigoSala: normalizarCodigoSala(prefs.ultimoCodigoSala),
      ),
    );
  }

  void definirCodigoSala(String codigo) {
    final normalizado = normalizarCodigoSala(codigo);
    emit(
      state.copyWith(
        codigoSala: normalizado,
        limparErro: state.estadoConexao == EstadoConexaoJogador.erro,
        estadoConexao: state.estadoConexao == EstadoConexaoJogador.erro
            ? EstadoConexaoJogador.desconectado
            : null,
      ),
    );
  }

  void definirHostManual(String host) {
    emit(state.copyWith(hostManual: host.trim()));
  }

  void definirNomeJogador(String nome) {
    emit(state.copyWith(nomeJogador: nome));
  }

  Future<void> conectar() async {
    final codigoNormalizado = normalizarCodigoSala(state.codigoSala);
    if (!ehCodigoValido(codigoNormalizado)) {
      emit(
        state.copyWith(
          codigoSala: codigoNormalizado,
          estadoConexao: EstadoConexaoJogador.erro,
          mensagemErro: 'Informe um código válido no formato T20-0000.',
        ),
      );
      return;
    }

    if (_autoPersistirPreferencias && SessaoPreferenciasService.podePersistir) {
      unawaited(
        SessaoPreferenciasService.salvar(
          SessaoPreferencias(
            nomeJogador: state.nomeJogador.trim(),
            ultimoCodigoSala: codigoNormalizado,
          ),
        ),
      );
    }

    final fichaAtual = _lerFichaState();
    final retratoThumb = await TokenAvatarWidget.gerarThumbnailBase64DeArquivo(
      fichaAtual.personagem.caminhoFoto,
    );
    if (isClosed) return;

    final solicitacao = SolicitacaoEntradaSessao.fromFichaState(
      fichaAtual,
      codigoSala: codigoNormalizado,
      nomeJogador: state.nomeJogador,
      retratoBase64: retratoThumb,
    );

    emit(
      state.copyWith(
        codigoSala: codigoNormalizado,
        estadoConexao: EstadoConexaoJogador.conectando,
        limparErro: true,
      ),
    );

    try {
      await _clienteService.conectar(
        codigoNormalizado,
        solicitacao,
        hostManual: state.hostManual.isEmpty ? null : state.hostManual,
      );
    } catch (e) {
      if (isClosed) return;
      emit(
        state.copyWith(
          estadoConexao: EstadoConexaoJogador.erro,
          mensagemErro: 'Não foi possível conectar: $e',
        ),
      );
    }
  }

  Future<void> desconectar() async {
    await _clienteService.desconectar();
    if (isClosed) return;
    emit(
      state.copyWith(
        estadoConexao: EstadoConexaoJogador.desconectado,
        limparErro: true,
        limparNotaMestre: true,
        limparSnapshot: true,
        limparRespostaComando: true,
        limparIntencaoAgente: true,
        comandosEmVoo: const {},
      ),
    );
  }

  Future<void> sincronizarPersonagemAtual(FichaState ficha) async {
    if (state.estadoConexao != EstadoConexaoJogador.conectado) return;
    await _clienteService.enviarAtualizacaoPersonagem(
      AtualizacaoPersonagemSessao.fromFichaState(ficha),
    );
  }

  /// Rola `1d20 + Iniciativa` do personagem (ou envia [totalManual] para dados físicos)
  /// e envia ao Mestre pelo canal LAN já existente.
  Future<({int d20, int mod, int total})?> enviarMinhaIniciativa({
    Random? random,
    int? totalManual,
  }) async {
    if (state.estadoConexao != EstadoConexaoJogador.conectado) return null;
    final ficha = _lerFichaState();
    final p = ficha.personagem;
    final mod = p.getValorPericia('INICIATIVA');
    final int d20;
    final int total;
    if (totalManual != null) {
      total = totalManual;
      d20 = totalManual - mod;
    } else {
      d20 = 1 + (random ?? Random()).nextInt(20);
      total = d20 + mod;
    }
    await _clienteService.enviarAtualizacaoPersonagem(
      AtualizacaoPersonagemSessao(
        characterId: p.id,
        pvAtual: p.pvAtual,
        pvMax: p.pvTotal,
        pmAtual: p.pmAtual,
        pmMax: p.pmTotal,
        defesa: p.defesaFinal,
        iniciativa: total,
      ),
    );
    return (d20: d20, mod: mod, total: total);
  }

  /// Solicita movimentação apenas do próprio token na sessão conectada.
  Future<void> moverMeuToken(Posicao2D destino) async {
    await _enviarAcaoMapaComProtocolo({
      'tipo': 'mover',
      'x': destino.x,
      'y': destino.y,
    });
  }

  /// Projeta um template de Área de Efeito T20 no mapa compartilhado da sessão LAN.
  Future<void> projetarAreaNoMapa({
    required TipoArea tipo,
    required double tamanhoMetros,
    Posicao2D? pontoAlvo,
    VerticeGrid? verticeAlvo,
    String? rotulo,
  }) async {
    await _enviarAcaoMapaComProtocolo(
      {
        'tipo': 'projetar_area',
        'forma': tipo.name,
        'tamanhoMetros': tamanhoMetros,
        if (pontoAlvo != null) 'x': pontoAlvo.x,
        if (pontoAlvo != null) 'y': pontoAlvo.y,
        if (verticeAlvo != null) 'vx': verticeAlvo.vx,
        if (verticeAlvo != null) 'vy': verticeAlvo.vy,
        'rotulo': ?rotulo,
      },
      incluirTurnRev: false,
    );
  }

  /// Limpa o template de Área de Efeito projetado por este jogador.
  Future<void> limparMinhaAreaNoMapa() async {
    await _enviarAcaoMapaComProtocolo(
      {'tipo': 'limpar_area'},
      incluirTurnRev: false,
    );
  }

  /// Envia o lançamento de uma magia pela LAN suportando todos os modos T20:
  /// - `'dano_cura'`: dano ou cura (PV) com rolagem `NdX + Mod`
  /// - `'efeito'`: buff/debuff de estatísticas ou condição em si mesmo ou alvos
  /// - `'invocacao'`: conjurar criatura/entidade aliada no mapa
  /// - `'utilidade'`: gasto de PM + registro narrativo no log sem dados forçados
  Future<void> enviarLancamentoMagiaLan({
    required String magiaNome,
    required int custoPm,
    required String expressaoDados,
    required int valorRolado,
    required bool ehCura,
    required List<String> alvosIds,
    String? rotuloArea,
    bool ehAcaoMovimento = false,
    bool ehAcaoLivreOuReacao = false,
    bool aplicarAutomatico = false,
    double? alcanceMetros,
    int? pontoAlvoX,
    int? pontoAlvoY,
    String modoAplicacao = 'dano_cura',
    String? resumoEfeito,
    bool ehBuff = true,
    String? condicao,
    int? duracaoRodadas,
    String? duracaoTipo,
    String? nomeInvocacao,
    int? pvInvocacao,
    int? defesaInvocacao,
    int? tamanhoInvocacao,
    int? cdMagia,
    String? resistenciaTipo,
    String? resistenciaEfeito,
  }) async {
    await _enviarAcaoMapaComProtocolo({
      'tipo': 'lancar_magia',
      'magiaNome': magiaNome,
      'custoPm': custoPm,
      'expressaoDados': expressaoDados,
      'valorRolado': valorRolado,
      'ehCura': ehCura,
      'alvosIds': alvosIds,
      'rotuloArea': ?rotuloArea,
      if (ehAcaoMovimento) 'ehAcaoMovimento': true,
      if (ehAcaoLivreOuReacao) 'ehAcaoLivreOuReacao': true,
      if (aplicarAutomatico) 'aplicarAutomatico': true,
      'alcanceMetros': ?alcanceMetros,
      'pontoAlvoX': ?pontoAlvoX,
      'pontoAlvoY': ?pontoAlvoY,
      if (modoAplicacao != 'dano_cura') 'modoAplicacao': modoAplicacao,
      if (resumoEfeito != null && resumoEfeito.trim().isNotEmpty)
        'resumoEfeito': resumoEfeito.trim(),
      if (modoAplicacao == 'efeito') 'ehBuff': ehBuff,
      if (condicao != null && condicao.trim().isNotEmpty)
        'condicao': condicao.trim(),
      if (duracaoRodadas != null && duracaoRodadas > 0)
        'duracaoRodadas': duracaoRodadas,
      if (duracaoTipo != null && duracaoTipo.trim().isNotEmpty)
        'duracaoTipo': duracaoTipo.trim(),
      if (nomeInvocacao != null && nomeInvocacao.trim().isNotEmpty)
        'nomeInvocacao': nomeInvocacao.trim(),
      'pvInvocacao': ?pvInvocacao,
      'defesaInvocacao': ?defesaInvocacao,
      'tamanhoInvocacao': ?tamanhoInvocacao,
      'cdMagia': ?cdMagia,
      'resistenciaTipo': ?resistenciaTipo,
      'resistenciaEfeito': ?resistenciaEfeito,
    });
  }

  /// Envia um ataque com arma (rolagem d20 + dano + crítico) pela LAN para
  /// resolução automática d20 vs Defesa e desconto de PV no Mestre (regras Arena).
  Future<void> enviarAtaqueArmaLan({
    required String armaNome,
    required int d20,
    required int totalAtaque,
    required bool critico,
    required String expressaoDano,
    required int valorDano,
    int? valorDanoNormal,
    List<String> alvosIds = const [],
    bool ehCorpoACorpo = false,
    String? tipoDano,
    String? alcanceArma,
    double? alcanceMetros,
    bool ehAtaqueAdicional = false,
    int custoPm = 0,
  }) async {
    await _enviarAcaoMapaComProtocolo({
      'tipo': 'ataque_arma',
      'armaNome': armaNome,
      'd20': d20,
      'totalAtaque': totalAtaque,
      'critico': critico,
      'expressaoDano': expressaoDano,
      'valorDano': valorDano,
      'valorDanoNormal': ?valorDanoNormal,
      'alvosIds': alvosIds,
      'ehCorpoACorpo': ehCorpoACorpo,
      'tipoDano': ?tipoDano,
      'alcanceArma': ?alcanceArma,
      'alcanceMetros': ?alcanceMetros,
      if (ehAtaqueAdicional) 'ehAtaqueAdicional': true,
      if (custoPm > 0) 'custoPm': custoPm,
    });
  }

  /// Encerra o turno do jogador atual na mesa LAN (avança a iniciativa no Mestre).
  Future<void> passarMeuTurno() async {
    await _enviarAcaoMapaComProtocolo({'tipo': 'passar_turno'});
  }

  /// Envia uma reação defensiva fora do turno pela LAN (não consome Ação Padrão/Movimento).
  /// Ex.: Campo de Força (RD 30), Durão (metade do dano), Armadura Arcana (+6 Def), Rolamento Defensivo.
  Future<void> enviarReacaoDefensivaLan({
    required String nomeReacao,
    required int custoPm,
    int pvReembolsado = 0,
    bool aplicarCaido = false,
    String? resumo,
  }) async {
    await _enviarAcaoMapaComProtocolo(
      {
        'tipo': 'reacao_defensiva',
        'nomeReacao': nomeReacao,
        'custoPm': custoPm,
        if (pvReembolsado > 0) 'pvReembolsado': pvReembolsado,
        if (aplicarCaido) 'aplicarCaido': true,
        if (resumo != null && resumo.trim().isNotEmpty)
          'resumo': resumo.trim(),
      },
      incluirTurnRev: false,
    );
  }

  void _aoReceberEvento(EventoSessaoCliente evento) {
    if (isClosed) return;
    final limparTudo =
        evento.estado == EstadoConexaoJogador.desconectado ||
        evento.estado == EstadoConexaoJogador.erro;
    final msg = evento.mensagem?.trim();
    final novaNota =
        evento.estado == EstadoConexaoJogador.conectado &&
            msg != null &&
            msg.isNotEmpty
        ? msg
        : null;

    emit(
      state.copyWith(
        estadoConexao: evento.estado,
        codigoSala: evento.codigoSala ?? state.codigoSala,
        mensagemErro: evento.estado == EstadoConexaoJogador.erro
            ? evento.mensagem
            : null,
        limparErro: evento.estado != EstadoConexaoJogador.erro,
        notaDoMestre: novaNota,
        limparNotaMestre: limparTudo,
        limparSnapshot: limparTudo,
        limparRespostaComando: limparTudo,
        limparIntencaoAgente: limparTudo,
        comandosEmVoo: limparTudo ? const {} : null,
      ),
    );
  }

  void _aoReceberSnapshot(SnapshotMesa snapshot) {
    if (isClosed) return;
    emit(state.copyWith(ultimoSnapshot: snapshot));
  }

  void _aoReceberRespostaComando(RespostaComandoLan resposta) {
    if (isClosed) return;
    final restantes = Set<String>.from(state.comandosEmVoo)
      ..remove(resposta.commandId);
    emit(
      state.copyWith(
        ultimaRespostaComando: resposta,
        comandosEmVoo: restantes,
      ),
    );
  }

  @override
  Future<void> close() async {
    await _eventosSub?.cancel();
    await _snapshotSub?.cancel();
    await _respostasSub?.cancel();
    if (_disposeClienteAoFechar) {
      await _clienteService.dispose();
    }
    return super.close();
  }
}
