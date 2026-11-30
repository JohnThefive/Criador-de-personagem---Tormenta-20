import 'dart:async';
import 'dart:math';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../domain/entities/combate/grid_tatico.dart';
import '../../../domain/entities/entidade_sessao_lan/sessao_lan_modelos.dart';
import '../../../domain/entities/habilidades/modelos_habilidade_duracao.dart';
import '../../../domain/services/sessao_lan/sessao_lan_transport.dart';
import '../../../domain/services/sessao_lan/sessao_preferencias_service.dart';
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
    if (autoCarregarPreferencias) {
      carregarPreferencias();
    }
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

    final solicitacao = SolicitacaoEntradaSessao.fromFichaState(
      _lerFichaState(),
      codigoSala: codigoNormalizado,
      nomeJogador: state.nomeJogador,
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
    if (state.estadoConexao != EstadoConexaoJogador.conectado) return;
    final charId = _lerFichaState().personagem.id;
    await _clienteService.enviarAcaoMapa({
      'tipo': 'mover',
      'characterId': charId,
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
    if (state.estadoConexao != EstadoConexaoJogador.conectado) return;
    final charId = _lerFichaState().personagem.id;
    await _clienteService.enviarAcaoMapa({
      'tipo': 'projetar_area',
      'characterId': charId,
      'forma': tipo.name,
      'tamanhoMetros': tamanhoMetros,
      if (pontoAlvo != null) 'x': pontoAlvo.x,
      if (pontoAlvo != null) 'y': pontoAlvo.y,
      if (verticeAlvo != null) 'vx': verticeAlvo.vx,
      if (verticeAlvo != null) 'vy': verticeAlvo.vy,
      'rotulo': ?rotulo,
    });
  }

  /// Limpa o template de Área de Efeito projetado por este jogador.
  Future<void> limparMinhaAreaNoMapa() async {
    if (state.estadoConexao != EstadoConexaoJogador.conectado) return;
    final charId = _lerFichaState().personagem.id;
    await _clienteService.enviarAcaoMapa({
      'tipo': 'limpar_area',
      'characterId': charId,
    });
  }

  /// Envia o lançamento de uma magia (`NdX + Mod` + PM) com os alvos atingidos
  /// para resolução em 1 toque pelo Mestre na mesa LAN.
  Future<void> enviarLancamentoMagiaLan({
    required String magiaNome,
    required int custoPm,
    required String expressaoDados,
    required int valorRolado,
    required bool ehCura,
    required List<String> alvosIds,
    String? rotuloArea,
    bool ehAcaoMovimento = false,
    bool aplicarAutomatico = false,
  }) async {
    if (state.estadoConexao != EstadoConexaoJogador.conectado) return;
    final charId = _lerFichaState().personagem.id;
    await _clienteService.enviarAcaoMapa({
      'tipo': 'lancar_magia',
      'characterId': charId,
      'magiaNome': magiaNome,
      'custoPm': custoPm,
      'expressaoDados': expressaoDados,
      'valorRolado': valorRolado,
      'ehCura': ehCura,
      'alvosIds': alvosIds,
      'rotuloArea': ?rotuloArea,
      if (ehAcaoMovimento) 'ehAcaoMovimento': true,
      if (aplicarAutomatico) 'aplicarAutomatico': true,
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
    List<String> alvosIds = const [],
    bool ehCorpoACorpo = false,
    String? tipoDano,
  }) async {
    if (state.estadoConexao != EstadoConexaoJogador.conectado) return;
    final charId = _lerFichaState().personagem.id;
    await _clienteService.enviarAcaoMapa({
      'tipo': 'ataque_arma',
      'characterId': charId,
      'armaNome': armaNome,
      'd20': d20,
      'totalAtaque': totalAtaque,
      'critico': critico,
      'expressaoDano': expressaoDano,
      'valorDano': valorDano,
      'alvosIds': alvosIds,
      'ehCorpoACorpo': ehCorpoACorpo,
      'tipoDano': ?tipoDano,
    });
  }

  /// Encerra o turno do jogador atual na mesa LAN (avança a iniciativa no Mestre).
  Future<void> passarMeuTurno() async {
    if (state.estadoConexao != EstadoConexaoJogador.conectado) return;
    final charId = _lerFichaState().personagem.id;
    await _clienteService.enviarAcaoMapa({
      'tipo': 'passar_turno',
      'characterId': charId,
    });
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
      ),
    );
  }

  void _aoReceberSnapshot(SnapshotMesa snapshot) {
    if (isClosed) return;
    emit(state.copyWith(ultimoSnapshot: snapshot));
  }

  @override
  Future<void> close() async {
    await _eventosSub?.cancel();
    await _snapshotSub?.cancel();
    if (_disposeClienteAoFechar) {
      await _clienteService.dispose();
    }
    return super.close();
  }
}
