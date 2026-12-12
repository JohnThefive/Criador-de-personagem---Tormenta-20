import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../domain/entities/combate/combatente.dart';
import '../../../../domain/entities/combate/efeito_ativo_combate.dart';
import '../../../../domain/entities/combate/grid_tatico.dart';
import '../../../../domain/entities/combate/monstro.dart';
import '../../../../domain/entities/combate/tipo_acao.dart';
import '../../../../domain/entities/entidade_sessao_lan/sessao_lan_modelos.dart';
import '../../../../domain/entities/habilidades/modelos_habilidade_duracao.dart';
import '../../../../domain/entities/magia/magia.dart';
import '../../../../domain/entities/mestre/modelos_mestre.dart';
import '../../../../domain/entities/personagem/efeito_temporario.dart';
import '../../../../domain/services/combate_services/calculadora_tatica_t20.dart';
import '../../../../domain/services/combate_services/classificador_magia_combate.dart';
import '../../../../domain/services/combate_services/dice_roll_service.dart';
import '../../../../domain/services/combate_services/motor_ataque_generico_service.dart';
import '../../../../domain/services/combate_services/motor_reacao_service.dart';
import '../../../../domain/services/combate_services/movimento_engine.dart';
import '../../../../domain/services/combate_services/seletor_alvo_magia_service.dart';
import '../../../../domain/services/data_services/call_magias.dart';
import '../../../../domain/services/ficha_services/calculo_ficha_service.dart';
import '../../../../domain/services/habilidades_services/geometria_grid.dart';
import '../../../controllers/ficha_controller/ficha_cubit.dart';
import '../../../controllers/ficha_controller/sessao_jogador_cubit.dart';
import '../../../controllers/ficha_controller/sessao_jogador_state.dart';
import '../../../widgets/app_safe_scaffold.dart';
import '../../../widgets/token_avatar_widget.dart';
import '../../arena/widgets/arena_magia_sheet.dart';
import '../../arena/widgets/arena_terminal_log.dart';
import '../../arena/widgets/d20_dice.dart';
import 'dialogo_rolagem_dado.dart';
import 'relatorio_combate_lan_dialog.dart';

/// Visão em tela cheia do mapa da mesa enviada pelo Mestre para o Jogador.
class MapaJogadorScreen extends StatelessWidget {
  const MapaJogadorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SessaoJogadorCubit, SessaoJogadorState>(
      builder: (context, state) {
        final snap = state.ultimoSnapshot;

        return Scaffold(
          backgroundColor: const Color(0xFF0F172A),
          appBar: AppBar(
            systemOverlayStyle: T20SystemUi.estiloEscuro,
            backgroundColor: const Color(0xFFC62828),
            foregroundColor: Colors.white,
            title: Text(
              snap?.nomeMapa ?? 'Mapa da Mesa',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            actions: [
              if (snap != null)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black26,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'Rodada ${snap.rodadaCombate}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          body: SafeArea(
            top: false,
            child: !state.estaConectado || snap == null
                ? const Center(
                    child: Text(
                      'Aguardando mapa ativo da sessão...',
                      style: TextStyle(color: Colors.white70),
                    ),
                  )
                : const MapaMesaJogadorWidget(),
          ),
        );
      },
    );
  }
}

/// Widget interativo do mapa tático do jogador (pode ser usado em tela cheia
/// ou em miniatura embutida dentro da Ficha).
class MapaMesaJogadorWidget extends StatefulWidget {
  final bool compacto;

  const MapaMesaJogadorWidget({super.key, this.compacto = false});

  @override
  State<MapaMesaJogadorWidget> createState() => _MapaMesaJogadorWidgetState();
}

/// Abas da hotbar tática VTT na base do mapa do jogador.
enum _AbaHotbarVtt { nenhuma, ataques, magias, testes }

class _MapaMesaJogadorWidgetState extends State<MapaMesaJogadorWidget> {
  static const GeometriaGrid _geometriaGrid = GeometriaGrid();
  static final RegExp _regexDadoDescricao = RegExp(
    r'(\d+)\s*d\s*(2|4|6|8|10|12|20|100)(?:\s*([+-])\s*(\d+))?\b',
    caseSensitive: false,
  );

  String? _tokenSelecionadoId;

  // Aba ativa na hotbar VTT (Magia/Área, Ataques ou Testes)
  _AbaHotbarVtt _abaAtiva = _AbaHotbarVtt.nenhuma;
  // Armas de disparo aguardando recarga na LAN (ex.: Besta Leve, Besta Pesada, Pistola, Mosquete)
  final Set<String> _armasDescarregadasLan = {};
  bool get _modoMagiaAtivo => _abaAtiva == _AbaHotbarVtt.magias;
  Magia? _magiaSelecionada;
  TipoArea? _tipoAreaEscolhida = TipoArea.esfera;
  double _tamanhoAreaMetros = 6.0;
  Posicao2D? _pontoAlvoArea;
  VerticeGrid? _verticeAlvoArea;
  int _pmEscolhido = 1;
  int _qtdDados = 2;
  int _tipoDado = 6;
  int _modificadorDano = 0;
  bool _ehCuraMagia = false;
  final DiceRollService _roller = DiceRollService();
  final Set<String> _poderesAtaqueLanIds = {};
  bool _ataqueAdicionalLan = false;

  // Estado da rolagem de iniciativa estilo Arena (D20 animado ou dado físico manual)
  bool _rolandoIniciativa = false;
  int? _d20IniciativaRolado;
  int? _totalIniciativaRolado;
  final TextEditingController _iniciativaManualCtrl = TextEditingController();
  String? _ultimoRelatorioExibidoId;

  // Cache de memoização para evitar executar Dijkstra a cada frame de build().
  SnapshotMesa? _cacheSnapshot;
  String? _cacheTokenSelecionadoId;
  String? _cacheMeuCharId;
  double? _cacheMeuDeslocamento;
  ({
    Set<Posicao2D> destinos,
    Map<Posicao2D, double> custos,
    Map<Posicao2D, AvaliacaoPosicaoGrid> avaliacoes,
  }) _cacheAlcance = (
    destinos: const {},
    custos: const {},
    avaliacoes: const {},
  );

  @override
  void dispose() {
    _iniciativaManualCtrl.dispose();
    super.dispose();
  }

  Color _corFundoMapa(PresetFundoMapa preset) => switch (preset) {
    PresetFundoMapa.masmorraPedra => const Color(0xFF1E293B),
    PresetFundoMapa.florestaArton => const Color(0xFF143321),
    PresetFundoMapa.tavernaMadeira => const Color(0xFF3E2723),
    PresetFundoMapa.desertoHalakTur => const Color(0xFF4E3B1E),
    PresetFundoMapa.areaTormenta => const Color(0xFF3B0A1E),
    PresetFundoMapa.imagemCustomizada => const Color(0xFF1E293B),
  };

  ({
    Set<Posicao2D> destinos,
    Map<Posicao2D, double> custos,
    Map<Posicao2D, AvaliacaoPosicaoGrid> avaliacoes,
  })
  _obterAlcanceMemoizado(
    SnapshotMesa snap,
    String meuCharId,
    double meuDeslocamentoFicha,
  ) {
    if (_cacheTokenSelecionadoId == _tokenSelecionadoId &&
        _cacheMeuCharId == meuCharId &&
        _cacheMeuDeslocamento == meuDeslocamentoFicha &&
        (identical(_cacheSnapshot, snap) || _cacheSnapshot == snap)) {
      return _cacheAlcance;
    }

    final calculado = _calcularAlcance(snap, meuCharId, meuDeslocamentoFicha);
    _cacheSnapshot = snap;
    _cacheTokenSelecionadoId = _tokenSelecionadoId;
    _cacheMeuCharId = meuCharId;
    _cacheMeuDeslocamento = meuDeslocamentoFicha;
    _cacheAlcance = calculado;
    return calculado;
  }

  ({
    Set<Posicao2D> destinos,
    Map<Posicao2D, double> custos,
    Map<Posicao2D, AvaliacaoPosicaoGrid> avaliacoes,
  }) _calcularAlcance(
    SnapshotMesa snap,
    String meuCharId,
    double meuDeslocamentoFicha,
  ) {
    final selId = _tokenSelecionadoId;
    if (selId == null) {
      return (destinos: const {}, custos: const {}, avaliacoes: const {});
    }
    final tok = snap.tokensVisiveis.where((t) => t.id == selId).firstOrNull;
    if (tok == null) {
      return (destinos: const {}, custos: const {}, avaliacoes: const {});
    }

    final deslocamento = tok.id == meuCharId
        ? meuDeslocamentoFicha
        : tok.deslocamentoMetros;

    final posicoes = <String, Posicao2D>{
      for (final t in snap.tokensVisiveis) t.id: t.posicao,
    };
    final combatentes = <String, Combatente>{
      for (final t in snap.tokensVisiveis)
        t.id: Combatente(
          id: t.id,
          nome: t.nome,
          time: t.ehHeroi ? TimeCombatente.heroi : TimeCombatente.inimigo,
          pvMax: t.pvMax,
          pvAtual: t.pvAtual,
          pmMax: t.pmMax,
          pmAtual: t.pmAtual,
          defesa: t.defesa,
          deslocamentoMetros: t.id == meuCharId
              ? meuDeslocamentoFicha
              : t.deslocamentoMetros,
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

    final gridMapa = GridMapa(
      largura: snap.largura,
      altura: snap.altura,
      terrenos: snap.terrenos,
    );
    final resultado = MovimentoEngine.calcularAlcancaveis(
      mapa: gridMapa,
      inicio: tok.posicao,
      deslocamentoMaximoMetros: deslocamento,
      posicoesCombatentes: posicoes,
      combatentesPorId: combatentes,
      combatenteAtivoId: tok.id,
    );

    // Avalia apenas tokens revelados (não vaza inimigos sob Fog of War)
    final combatentesVisiveis = <Combatente>[
      for (final t in snap.tokensVisiveis)
        if (t.ehHeroi || snap.celulasReveladas.contains(t.posicao))
          if (combatentes[t.id] != null) combatentes[t.id]!,
    ];
    final combatenteAtivo = combatentes[tok.id];
    final avaliacoes = combatenteAtivo != null
        ? CalculadoraTaticaT20.avaliarPosicoesGrid(
            posHeroi: tok.posicao,
            alcancaveis: resultado.destinosValidos,
            heroi: combatenteAtivo,
            todosCombatentes: combatentesVisiveis,
            posicoes: posicoes,
            mapaGrid: gridMapa,
          )
        : const <Posicao2D, AvaliacaoPosicaoGrid>{};

    return (
      destinos: resultado.destinosValidos,
      custos: resultado.custosMetros,
      avaliacoes: avaliacoes,
    );
  }

  String get _expressaoDadosFormatada {
    final base = '${_qtdDados}d$_tipoDado';
    if (_modificadorDano > 0) return '$base+$_modificadorDano';
    if (_modificadorDano < 0) return '$base$_modificadorDano';
    return base;
  }

  int _custoBaseMagia(Magia m) => switch (m.circulo) {
    1 => 1,
    2 => 3,
    3 => 6,
    4 => 10,
    5 => 15,
    _ => m.circulo,
  };

  void _selecionarMagiaLan(Magia? magia, SnapshotMesa snap, String meuCharId) {
    if (magia == null) {
      setState(() => _magiaSelecionada = null);
      return;
    }
    final custoBase = _custoBaseMagia(magia);
    final matchDado = _regexDadoDescricao.firstMatch(magia.descricao);
    final qtdSugerida = matchDado != null
        ? (int.tryParse(matchDado.group(1)!) ?? 2).clamp(1, 30)
        : 2;
    final faceSugerida = matchDado != null
        ? (int.tryParse(matchDado.group(2)!) ?? 6)
        : 6;
    int modSugerido = 0;
    if (matchDado != null &&
        matchDado.group(3) != null &&
        matchDado.group(4) != null) {
      final sinal = matchDado.group(3) == '-' ? -1 : 1;
      modSugerido = (sinal * (int.tryParse(matchDado.group(4)!) ?? 0)).clamp(
        -50,
        99,
      );
    }

    final areaPadrao = magia.efeito.extrairAreaPadrao(
      alcanceDetalhes: magia.alcance.detalhes,
    );
    final ehCura =
        magia.escola.toLowerCase().contains('cura') ||
        magia.nome.toLowerCase().contains('curar');

    setState(() {
      _magiaSelecionada = magia;
      _pmEscolhido = math.max(1, custoBase);
      _qtdDados = qtdSugerida;
      _tipoDado = [2, 4, 6, 8, 10, 12, 20, 100].contains(faceSugerida)
          ? faceSugerida
          : 6;
      _modificadorDano = modSugerido;
      _ehCuraMagia = ehCura;
      _tipoAreaEscolhida = areaPadrao?.tipo;
      if (areaPadrao != null) {
        _tamanhoAreaMetros = areaPadrao.tamanhoMetros;
      }
    });
    _sincronizarAreaNaLan(snap, meuCharId);
  }

  void _sincronizarAreaNaLan(SnapshotMesa snap, String meuCharId) {
    final tipo = _tipoAreaEscolhida;
    final sessaoCubit = context.read<SessaoJogadorCubit>();
    if (!_modoMagiaAtivo || tipo == null) {
      unawaited(sessaoCubit.limparMinhaAreaNoMapa());
      return;
    }
    final meuToken = snap.tokensVisiveis
        .where((t) => t.id == meuCharId)
        .firstOrNull;
    final posAlvo = _pontoAlvoArea ?? meuToken?.posicao ?? const Posicao2D(0, 0);
    final usaVertice = tipo == TipoArea.esfera || tipo == TipoArea.cilindro;
    final vert = usaVertice
        ? (_verticeAlvoArea ??
              VerticeGrid(
                posAlvo.x.clamp(1, math.max(1, snap.largura - 1)),
                posAlvo.y.clamp(1, math.max(1, snap.altura - 1)),
              ))
        : null;
    final rotulo = _magiaSelecionada != null
        ? '${_magiaSelecionada!.nome} (${tipo.name.toUpperCase()} ${_tamanhoAreaMetros.toStringAsFixed(1)}m)'
        : '${tipo.name.toUpperCase()} ${_tamanhoAreaMetros.toStringAsFixed(1)}m';
    unawaited(
      sessaoCubit.projetarAreaNoMapa(
        tipo: tipo,
        tamanhoMetros: _tamanhoAreaMetros,
        pontoAlvo: posAlvo,
        verticeAlvo: vert,
        rotulo: rotulo,
      ),
    );
  }

  ({
    Set<Posicao2D> celulasArea,
    VerticeGrid? centroVertice,
    List<TokenNoMapa> tokensAfetados,
  }) _calcularPreviewAreaLocal(SnapshotMesa snap, String meuCharId) {
    if (!_modoMagiaAtivo) {
      return (
        celulasArea: const {},
        centroVertice: null,
        tokensAfetados: const [],
      );
    }
    final meuToken = snap.tokensVisiveis
        .where((t) => t.id == meuCharId)
        .firstOrNull;
    final posLancador = meuToken?.posicao ?? const Posicao2D(0, 0);
    final pontoAlvo = _pontoAlvoArea ?? posLancador;
    final tipo = _tipoAreaEscolhida;

    if (tipo == null) {
      final celulas = <Posicao2D>{pontoAlvo};
      final alvos = snap.tokensVisiveis.where((t) {
        return t.posicao
            .celulasOcupadas(t.tamanhoQuadrados)
            .any(celulas.contains);
      }).toList();
      return (
        celulasArea: celulas,
        centroVertice: null,
        tokensAfetados: alvos,
      );
    }

    final mapa = GridMapa(
      largura: snap.largura,
      altura: snap.altura,
      terrenos: snap.terrenos,
    );
    final usaVertice = tipo == TipoArea.esfera || tipo == TipoArea.cilindro;
    final vert = usaVertice
        ? (_verticeAlvoArea ??
              VerticeGrid(
                pontoAlvo.x.clamp(1, math.max(1, snap.largura - 1)),
                pontoAlvo.y.clamp(1, math.max(1, snap.altura - 1)),
              ))
        : null;

    final calc = _geometriaGrid.calcularAreaTaticaNoMapa(
      mapa: mapa,
      posLancador: posLancador,
      tipoArea: tipo,
      tamanhoMetros: _tamanhoAreaMetros,
      pontoAlvo: pontoAlvo,
      verticeAlvo: vert,
    );
    final celulasVisiveis = calc.celulasArea.intersection(
      snap.celulasReveladas,
    );
    final ehPessoal =
        _magiaSelecionada?.alcance.tipo.toLowerCase() == 'pessoal';

    final alvos = snap.tokensVisiveis.where((t) {
      if (ehPessoal && t.id == meuCharId) return false;
      return t.posicao
          .celulasOcupadas(t.tamanhoQuadrados)
          .any(celulasVisiveis.contains);
    }).toList();

    return (
      celulasArea: celulasVisiveis,
      centroVertice: calc.centroVertice,
      tokensAfetados: alvos,
    );
  }

  double? _distanciaAlvoMagiaLan(
    SnapshotMesa snap,
    String meuCharId,
    List<TokenNoMapa> alvosAfetados,
  ) {
    final meuToken = snap.tokensVisiveis
        .where((t) => t.id == meuCharId)
        .firstOrNull;
    if (meuToken == null) return null;
    if (_magiaSelecionada?.alcance.tipo.toLowerCase().contains('pessoal') ==
        true) {
      return 0.0;
    }
    if (_pontoAlvoArea != null) {
      return meuToken.posicao.distanciaMetrosAreas(
        _pontoAlvoArea!,
        tamanhoEsta: meuToken.tamanhoQuadrados,
        tamanhoOutra: 1,
      );
    }
    if (alvosAfetados.isNotEmpty) {
      final alvo = alvosAfetados.first;
      return meuToken.posicao.distanciaMetrosAreas(
        alvo.posicao,
        tamanhoEsta: meuToken.tamanhoQuadrados,
        tamanhoOutra: alvo.tamanhoQuadrados,
      );
    }
    return null;
  }

  Future<void> _rolarELancarMagiaNaLan(
    SnapshotMesa snap,
    String meuCharId,
    List<TokenNoMapa> alvosAfetados,
  ) async {
    final magia = _magiaSelecionada;
    final alcanceMax = magia != null
        ? SeletorAlvoMagiaService.alcanceMetros(magia.alcance.tipo)
        : double.infinity;
    final distMagia = _distanciaAlvoMagiaLan(snap, meuCharId, alvosAfetados);
    if (distMagia != null &&
        alcanceMax.isFinite &&
        distMagia > alcanceMax + 0.001) {
      return;
    }

    final fichaCubit = context.read<FichaCubit>();
    final sessaoCubit = context.read<SessaoJogadorCubit>();
    final nomeMagia = magia?.nome ?? 'Magia em Área';
    final ok = await fichaCubit.tentarAtivarComPM(
      _pmEscolhido,
      nomeAcao: nomeMagia,
    );
    if (!mounted) return;
    if (!ok) {
      return;
    }

    final rolagem = _roller.rolarDano(expressaoDano: _expressaoDadosFormatada);
    final tipo = _tipoAreaEscolhida;
    final rotuloArea = tipo != null
        ? '${tipo.name.toUpperCase()} ${_tamanhoAreaMetros.toStringAsFixed(1)}m'
        : 'Alvo Único';
    final ehAcaoMovimento =
        magia?.execucao.tipo.toLowerCase().contains('movimento') ?? false;
    final temResistencia = magia?.resistencia != null;
    final aplicarAuto = _ehCuraMagia || (magia != null && !temResistencia);

    await sessaoCubit.enviarLancamentoMagiaLan(
      magiaNome: nomeMagia,
      custoPm: _pmEscolhido,
      expressaoDados: _expressaoDadosFormatada,
      valorRolado: rolagem.total,
      ehCura: _ehCuraMagia,
      alvosIds: alvosAfetados.map((t) => t.id).toList(),
      rotuloArea: rotuloArea,
      ehAcaoMovimento: ehAcaoMovimento,
      aplicarAutomatico: aplicarAuto,
      alcanceMetros: alcanceMax.isFinite ? alcanceMax : null,
      pontoAlvoX: _pontoAlvoArea?.x,
      pontoAlvoY: _pontoAlvoArea?.y,
    );
    await sessaoCubit.sincronizarPersonagemAtual(fichaCubit.state);
  }

  /// Abre o mesmo Grimório genérico do Modo Arena conectado à mesa LAN
  /// (Buff/Debuff de Defesa/Atributos/Resistências, Dano/Cura, Invocação e Só PM).
  Future<void> _abrirGrimorioCompletoLan(
    SnapshotMesa snap,
    String meuCharId,
    List<TokenNoMapa> alvosAfetados,
  ) async {
    final fichaCubit = context.read<FichaCubit>();
    final sessaoCubit = context.read<SessaoJogadorCubit>();
    final personagem = fichaCubit.personagem;
    final heroiCombatente = Combatente.doPersonagem(personagem);

    final todosCombatentes = <Combatente>[
      heroiCombatente,
      for (final t in snap.tokensVisiveis)
        if (t.id != meuCharId)
          CombatenteMonstro.doMonstro(
            Monstro(
              id: t.id,
              nome: t.nome,
              nd: '1',
              pvMax: math.max(1, t.pvMax),
              defesa: t.defesa,
              iniciativa: t.iniciativa ?? 10,
            ),
            time: t.ehHeroi ? TimeCombatente.heroi : TimeCombatente.inimigo,
          ).copyWith(pvAtual: t.pvAtual),
    ];

    final posicoes = <String, Posicao2D>{
      for (final t in snap.tokensVisiveis) t.id: t.posicao,
    };

    await ArenaMagiaSheet.exibir(
      context,
      heroi: heroiCombatente,
      todos: todosCombatentes,
      mapaLan: GridMapa(
        largura: snap.largura,
        altura: snap.altura,
        terrenos: snap.terrenos,
      ),
      posicoesLan: posicoes,
      alvosIniciaisIds: alvosAfetados.map((t) => t.id).toList(),
      magiaInicial: _magiaSelecionada,
      tituloSheet: 'Grimório LAN (Combate)',
      onExecutarPersonalizado: (pedido) async {
        final ok = await fichaCubit.tentarAtivarComPM(
          pedido.custoPm,
          nomeAcao: pedido.magia.nome,
        );
        if (!ok || !mounted) return;

        final execNorm =
            (pedido.execucaoEfetiva ?? pedido.magia.execucao.tipo).toLowerCase();
        final ehAcaoMovimento = execNorm.contains('movimento');
        final ehAcaoLivreOuReacao =
            execNorm.contains('livre') || execNorm.contains('rea');
        final alcanceMax = SeletorAlvoMagiaService.alcanceMetros(
          pedido.magia.alcance.tipo,
        );

        switch (pedido.modo) {
          case ModoAplicacaoMagia.efeitoStat:
            final resumoMods = pedido.modificadores
                .map((m) => m.rotuloCurto)
                .join(', ');
            final ehBuff = pedido.modificadores.isEmpty ||
                pedido.modificadores.any((m) => m.valor >= 0);

            // Se o efeito afeta o próprio jogador, aplica EfeitoTemporario na ficha local (atualiza DEF/RD/Perícias e sincroniza na LAN!)
            if (pedido.alvosIds.contains(meuCharId)) {
              int modDef = 0;
              int modRd = 0;
              int modPer = 0;
              for (final m in pedido.modificadores) {
                if (m.alvo == AlvoStatEfeito.defesa) modDef += m.valor;
                if (m.alvo == AlvoStatEfeito.rd) modRd += m.valor;
                if (m.alvo == AlvoStatEfeito.pericia) modPer += m.valor;
              }
              await fichaCubit.adicionarEfeitoTemporario(
                EfeitoTemporario(
                  id: 'mag_lan_${DateTime.now().microsecondsSinceEpoch}',
                  nome: pedido.magia.nome,
                  tipo: pedido.condicao != null
                      ? TipoEfeitoTemporario.condicao
                      : (ehBuff
                            ? TipoEfeitoTemporario.buff
                            : TipoEfeitoTemporario.debuff),
                  descricao: [
                    if (resumoMods.isNotEmpty) resumoMods,
                    if (pedido.condicao != null) 'Condição: ${pedido.condicao}',
                  ].join(' • '),
                  modDefesa: modDef,
                  modRd: modRd,
                  modPericias: modPer,
                  duracao: DuracaoEfeito.fromString(pedido.duracaoTag),
                  rodadasRestantes: pedido.duracaoTag == 'rodadas'
                      ? pedido.duracaoRodadas
                      : null,
                ),
              );
            }

            await sessaoCubit.enviarLancamentoMagiaLan(
              magiaNome: pedido.magia.nome,
              custoPm: pedido.custoPm,
              expressaoDados: '0',
              valorRolado: 0,
              ehCura: false,
              alvosIds: pedido.alvosIds,
              ehAcaoMovimento: ehAcaoMovimento,
              ehAcaoLivreOuReacao: ehAcaoLivreOuReacao,
              alcanceMetros: alcanceMax.isFinite ? alcanceMax : null,
              modoAplicacao: 'efeito',
              resumoEfeito: resumoMods.isNotEmpty ? resumoMods : pedido.nota,
              ehBuff: ehBuff,
              condicao: pedido.condicao,
              duracaoRodadas: pedido.duracaoTag == 'rodadas'
                  ? pedido.duracaoRodadas
                  : null,
              duracaoTipo: pedido.duracaoTag,
              cdMagia: pedido.cdMagia,
              resistenciaTipo: pedido.magia.resistencia?.tipoTeste,
              resistenciaEfeito: pedido.magia.resistencia?.resultadoSucesso,
            );
            break;

          case ModoAplicacaoMagia.danoOuCura:
            final temResistencia = pedido.magia.resistencia != null;
            final aplicarAuto = pedido.ehCura || !temResistencia;
            await sessaoCubit.enviarLancamentoMagiaLan(
              magiaNome: pedido.magia.nome,
              custoPm: pedido.custoPm,
              expressaoDados: pedido.expressaoDados,
              valorRolado: pedido.valorRolado ?? 0,
              ehCura: pedido.ehCura,
              alvosIds: pedido.alvosIds,
              rotuloArea: pedido.rotuloArea,
              ehAcaoMovimento: ehAcaoMovimento,
              ehAcaoLivreOuReacao: ehAcaoLivreOuReacao,
              aplicarAutomatico: aplicarAuto,
              alcanceMetros: alcanceMax.isFinite ? alcanceMax : null,
              pontoAlvoX: pedido.pontoAlvo?.x,
              pontoAlvoY: pedido.pontoAlvo?.y,
              cdMagia: pedido.cdMagia,
              resistenciaTipo: pedido.magia.resistencia?.tipoTeste,
              resistenciaEfeito: pedido.magia.resistencia?.resultadoSucesso,
            );
            break;

          case ModoAplicacaoMagia.invocacaoOuArea:
            await sessaoCubit.enviarLancamentoMagiaLan(
              magiaNome: pedido.magia.nome,
              custoPm: pedido.custoPm,
              expressaoDados: '0',
              valorRolado: 0,
              ehCura: false,
              alvosIds: const [],
              ehAcaoMovimento: ehAcaoMovimento,
              alcanceMetros: alcanceMax.isFinite ? alcanceMax : null,
              pontoAlvoX: pedido.pontoAlvo?.x,
              pontoAlvoY: pedido.pontoAlvo?.y,
              modoAplicacao: 'invocacao',
              nomeInvocacao: pedido.nomeInvocacao,
              pvInvocacao: pedido.invocacaoSpec?.pvMax,
              defesaInvocacao: pedido.invocacaoSpec?.defesa,
              tamanhoInvocacao: pedido.invocacaoSpec?.tamanhoQuadrados,
            );
            break;

          case ModoAplicacaoMagia.utilidadeLog:
            await sessaoCubit.enviarLancamentoMagiaLan(
              magiaNome: pedido.magia.nome,
              custoPm: pedido.custoPm,
              expressaoDados: '0',
              valorRolado: 0,
              ehCura: false,
              alvosIds: pedido.alvosIds,
              ehAcaoMovimento: ehAcaoMovimento,
              ehAcaoLivreOuReacao: ehAcaoLivreOuReacao,
              modoAplicacao: 'utilidade',
              resumoEfeito: pedido.nota,
            );
            break;
        }

        await sessaoCubit.sincronizarPersonagemAtual(fichaCubit.state);
      },
    );
  }

  void _aoTocarGrade(
    Offset localPosition,
    double cellSize,
    SnapshotMesa snap,
    String meuCharId,
    Set<Posicao2D> alcancaveis,
  ) {
    final x = (localPosition.dx / cellSize).floor();
    final y = (localPosition.dy / cellSize).floor();
    if (x < 0 || x >= snap.largura || y < 0 || y >= snap.altura) return;
    final pos = Posicao2D(x, y);

    if (_modoMagiaAtivo) {
      final usaVertice =
          _tipoAreaEscolhida == TipoArea.esfera ||
          _tipoAreaEscolhida == TipoArea.cilindro;
      setState(() {
        _pontoAlvoArea = pos;
        if (usaVertice) {
          _verticeAlvoArea = VerticeGrid(
            (localPosition.dx / cellSize)
                .round()
                .clamp(1, math.max(1, snap.largura - 1)),
            (localPosition.dy / cellSize)
                .round()
                .clamp(1, math.max(1, snap.altura - 1)),
          );
        }
      });
      _sincronizarAreaNaLan(snap, meuCharId);
      return;
    }

    if (_tokenSelecionadoId != meuCharId) return;
    if (!snap.celulasReveladas.contains(pos)) return;
    final terreno = snap.terrenos[pos] ?? TipoTerreno.normal;
    if (terreno == TipoTerreno.obstaculo) return;
    if (alcancaveis.isNotEmpty && !alcancaveis.contains(pos)) return;

    context.read<SessaoJogadorCubit>().moverMeuToken(pos);
    setState(() => _tokenSelecionadoId = null);
  }

  @override
  Widget build(BuildContext context) {
    final personagem = context.select(
      (FichaCubit c) => (
        id: c.personagem.id,
        nome: c.personagem.nome,
        deslocamento: c.personagem.deslocamentoEfetivoMetros.toDouble(),
        pvAtual: c.personagem.pvAtual,
        pvTotal: c.personagem.pvTotal,
        pmAtual: c.personagem.pmAtual,
        pmTotal: c.personagem.pmTotal,
        defesa: c.personagem.defesaFinal,
        magiasIds: c.personagem.magiasConhecidas,
        iniciativa: c.personagem.getValorPericia('INICIATIVA'),
        armasCount: c.personagem.armasEfetivas.length,
      ),
    );
    final meuCharId = personagem.id;

    return BlocConsumer<SessaoJogadorCubit, SessaoJogadorState>(
      listenWhen: (prev, curr) {
        if (widget.compacto) return false;
        final novoId = curr.ultimoSnapshot?.ultimoRelatorioCombate?.id;
        return novoId != null && novoId != _ultimoRelatorioExibidoId;
      },
      listener: (context, state) {
        final relatorio = state.ultimoSnapshot?.ultimoRelatorioCombate;
        if (relatorio == null || relatorio.id == _ultimoRelatorioExibidoId) {
          return;
        }
        _ultimoRelatorioExibidoId = relatorio.id;
        exibirRelatorioCombateLan(context, relatorio, meuCharId: meuCharId);
      },
      buildWhen: (prev, curr) =>
          prev.estaConectado != curr.estaConectado ||
          prev.ultimoSnapshot != curr.ultimoSnapshot,
      builder: (context, state) {
        final snap = state.ultimoSnapshot;
        if (!state.estaConectado || snap == null) {
          return const Center(
            child: Text(
              'Aguardando mapa ativo da sessão...',
              style: TextStyle(color: Colors.white70),
            ),
          );
        }

        final meuToken = snap.tokensVisiveis
            .where((t) => t.id == meuCharId)
            .firstOrNull;
        final aguardandoMinhaIniciativa =
            !widget.compacto &&
            snap.aguardandoIniciativaJogadores &&
            meuToken != null &&
            meuToken.iniciativa == null;
        if (aguardandoMinhaIniciativa) {
          return _buildTelaIniciativaJogador(
            context,
            snap: snap,
            nomePersonagem: personagem.nome,
            meuToken: meuToken,
            modIniciativa: personagem.iniciativa,
          );
        }

        final movendoProprio =
            !_modoMagiaAtivo && _tokenSelecionadoId == meuCharId;
        final alcance = _obterAlcanceMemoizado(
          snap,
          meuCharId,
          personagem.deslocamento,
        );
        final previewMagia = _calcularPreviewAreaLocal(snap, meuCharId);

        return Container(
          color: const Color(0xFF0F172A),
          child: Column(
            children: [
              if (!widget.compacto) _buildBarraIniciativaTopo(snap),
              if (!widget.compacto)
                _buildHudTopoVtt(
                  context,
                  snap,
                  meuCharId,
                  pvAtual: personagem.pvAtual,
                  pvTotal: personagem.pvTotal,
                  pmAtual: personagem.pmAtual,
                  pmTotal: personagem.pmTotal,
                  defesa: personagem.defesa,
                ),
              if (snap.aguardandoIniciativaJogadores)
                _buildBannerIniciativaJogador(
                  context,
                  snap,
                  meuCharId,
                  personagem.iniciativa,
                ),
              if (movendoProprio)
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: widget.compacto ? 4 : 6,
                  ),
                  color: const Color(0xFF1E3A8A),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Toque em uma célula revelada para mover seu personagem.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: widget.compacto ? 11 : 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        'Alcance: ${personagem.deslocamento.toStringAsFixed(1)}m (${(personagem.deslocamento / 1.5).floor()}□) • Difícil = 3m/□',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.cyanAccent,
                          fontSize: widget.compacto ? 10 : 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.all(widget.compacto ? 0 : 8),
                  child: DecoratedBox(
                    decoration: widget.compacto
                        ? const BoxDecoration()
                        : BoxDecoration(
                            color: const Color(0xFF131C2E),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white12),
                          ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(
                        widget.compacto ? 0 : 11,
                      ),
                      child: InteractiveViewer(
                        minScale: widget.compacto ? 0.35 : 0.5,
                        maxScale: 3.0,
                        boundaryMargin: EdgeInsets.all(
                          widget.compacto ? 24 : 64,
                        ),
                        child: Center(
                          child: _buildGrid(
                            snap,
                            meuCharId,
                            movendoProprio ? alcance.destinos : const {},
                            movendoProprio ? alcance.custos : const {},
                            movendoProprio ? alcance.avaliacoes : const {},
                            previewMagia.celulasArea,
                            previewMagia.centroVertice,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (!widget.compacto && _abaAtiva == _AbaHotbarVtt.magias)
                _buildPainelMagiaLan(
                  snap,
                  meuCharId,
                  personagem.pmAtual,
                  personagem.magiasIds,
                  previewMagia.tokensAfetados,
                )
              else if (!widget.compacto && _abaAtiva == _AbaHotbarVtt.ataques)
                _buildPainelAtaquesVtt(context, snap, meuCharId)
              else if (!widget.compacto && _abaAtiva == _AbaHotbarVtt.testes)
                _buildPainelTestesVtt(context)
              else ...[
                _buildBarraTokenSelecionado(
                  snap,
                  meuCharId,
                  personagem.deslocamento,
                ),
                if (!widget.compacto)
                  _buildFaixaLogCombateVtt(context, snap.logCombateRecente),
              ],
              if (!widget.compacto)
                _buildHotbarVtt(
                  snap,
                  meuCharId,
                  movendoProprio: movendoProprio,
                  armasCount: personagem.armasCount,
                ),
            ],
          ),
        );
      },
    );
  }

  /// Barra horizontal no topo no estilo Arena exibindo a ordem de turnos em sequência
  /// (`Let [21] → Bandido [14] → John [8]`).
  Widget _buildBarraIniciativaTopo(SnapshotMesa snap) {
    final fila =
        snap.tokensVisiveis
            .where(
              (t) =>
                  t.iniciativa != null &&
                  (t.ehHeroi || snap.celulasReveladas.contains(t.posicao)),
            )
            .toList()
          ..sort((a, b) => (b.iniciativa ?? 0).compareTo(a.iniciativa ?? 0));
    if (fila.isEmpty) return const SizedBox.shrink();

    return Container(
      key: const Key('barra_iniciativa_topo_vtt'),
      height: 44,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      color: const Color(0xFF1E293B),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: fila.length,
        separatorBuilder: (_, _) => const Padding(
          padding: EdgeInsets.symmetric(horizontal: 3),
          child: Icon(
            Icons.arrow_forward_rounded,
            size: 13,
            color: Colors.white38,
          ),
        ),
        itemBuilder: (context, index) {
          final tok = fila[index];
          final ehAtivo = tok.id == snap.tokenTurnoAtualId;
          return Chip(
            padding: EdgeInsets.zero,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            side: BorderSide(
              color: ehAtivo
                  ? Colors.amberAccent
                  : (tok.ehHeroi ? Colors.blue.shade400 : Colors.red.shade400),
              width: ehAtivo ? 1.5 : 1,
            ),
            backgroundColor: ehAtivo
                ? Colors.amber
                : (tok.ehHeroi
                      ? const Color(0xFF1E3A8A)
                      : const Color(0xFF7F1D1D)),
            label: Text(
              '${tok.nome} [${tok.iniciativa}]',
              style: TextStyle(
                color: ehAtivo ? Colors.black : Colors.white,
                fontWeight: ehAtivo ? FontWeight.w900 : FontWeight.w600,
                fontSize: 11,
              ),
            ),
          );
        },
      ),
    );
  }

  /// Tela dedicada de Rolagem de Iniciativa estilo Arena (D20 animado + opção de dado físico).
  Widget _buildTelaIniciativaJogador(
    BuildContext context, {
    required SnapshotMesa snap,
    required String nomePersonagem,
    required TokenNoMapa meuToken,
    required int modIniciativa,
  }) {
    final surpreendido = meuToken.condicoes.any(
      (c) => c.toLowerCase() == 'surpreendido',
    );
    final modTexto = modIniciativa >= 0 ? '+$modIniciativa' : '$modIniciativa';
    final jaRolados = snap.tokensVisiveis
        .where(
          (t) =>
              t.iniciativa != null &&
              (t.ehHeroi || snap.celulasReveladas.contains(t.posicao)),
        )
        .toList()
      ..sort((a, b) => (b.iniciativa ?? 0).compareTo(a.iniciativa ?? 0));

    Future<void> enviarManual() async {
      final valor = int.tryParse(_iniciativaManualCtrl.text.trim());
      if (valor == null) return;
      _iniciativaManualCtrl.clear();
      await context.read<SessaoJogadorCubit>().enviarMinhaIniciativa(
        totalManual: valor,
      );
    }

    return Container(
      key: const Key('tela_iniciativa_jogador_lan'),
      color: const Color(0xFF0F172A),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.casino_rounded, color: Colors.amber, size: 26),
                    SizedBox(width: 8),
                    Text(
                      'Rolagem de Iniciativa',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  surpreendido
                      ? '⚠️ Você está Surpreendido (perde a 1ª rodada).'
                      : 'Descubra quem age primeiro no combate tático.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: surpreendido ? Colors.orangeAccent : Colors.white60,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 20),
                D20Dice(
                  valorFinal: _d20IniciativaRolado ?? 20,
                  rolando: _rolandoIniciativa,
                  size: 136,
                  onRolagemConcluida: () async {
                    final total = _totalIniciativaRolado;
                    if (!mounted) return;
                    setState(() => _rolandoIniciativa = false);
                    if (total != null) {
                      await context
                          .read<SessaoJogadorCubit>()
                          .enviarMinhaIniciativa(totalManual: total);
                    }
                  },
                ),
                const SizedBox(height: 18),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Column(
                    children: [
                      Text(
                        'Iniciativa de $nomePersonagem',
                        style: const TextStyle(
                          color: Colors.amberAccent,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _totalIniciativaRolado != null
                            ? '$_totalIniciativaRolado'
                            : '1d20 $modTexto',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      if (_d20IniciativaRolado != null &&
                          _totalIniciativaRolado != null) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F172A),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'd20 ($_d20IniciativaRolado) + Iniciativa ($modTexto) = $_totalIniciativaRolado',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (jaRolados.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF162033),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final tok in jaRolados)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: tok.ehHeroi
                                  ? const Color(0xFF1E3A8A)
                                  : const Color(0xFF7F1D1D),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.white24),
                            ),
                            child: Text(
                              '${tok.nome} (Inic. ${tok.iniciativa})',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton.icon(
                    key: const Key('btn_jogador_rolar_iniciativa_lan'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFE53935),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.casino_rounded, size: 20),
                    label: Text(
                      _rolandoIniciativa
                          ? 'Rolando D20...'
                          : 'Rolar Iniciativa (1d20 $modTexto)',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    onPressed: _rolandoIniciativa
                        ? null
                        : () {
                            final d20 = 1 + math.Random().nextInt(20);
                            setState(() {
                              _d20IniciativaRolado = d20;
                              _totalIniciativaRolado = d20 + modIniciativa;
                              _rolandoIniciativa = true;
                            });
                          },
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('campo_iniciativa_manual_lan'),
                        controller: _iniciativaManualCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          signed: true,
                        ),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: 'Dado real? Digite sua iniciativa total',
                          labelStyle: const TextStyle(
                            color: Colors.white60,
                            fontSize: 12,
                          ),
                          filled: true,
                          fillColor: const Color(0xFF1E293B),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(color: Colors.white24),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(color: Colors.white24),
                          ),
                        ),
                        onSubmitted: (_) => enviarManual(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: const Key('btn_enviar_iniciativa_manual_lan'),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF334155),
                        foregroundColor: Colors.amberAccent,
                        minimumSize: const Size(76, 46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: enviarManual,
                      child: const Text(
                        'Enviar',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBannerIniciativaJogador(
    BuildContext context,
    SnapshotMesa snap,
    String meuCharId,
    int modIniciativa,
  ) {
    final meuToken = snap.tokensVisiveis
        .where((t) => t.id == meuCharId)
        .firstOrNull;
    if (meuToken == null) return const SizedBox.shrink();

    final jaRolou = meuToken.iniciativa != null;
    final surpreendido = meuToken.condicoes.any(
      (c) => c.toLowerCase() == 'surpreendido',
    );
    final modTexto = modIniciativa >= 0 ? '+$modIniciativa' : '$modIniciativa';

    return Container(
      key: const Key('banner_iniciativa_jogador_lan'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: const Color(0xFF451A03),
      child: Row(
        children: [
          const Icon(Icons.casino_outlined, color: Colors.amberAccent, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              jaRolou
                  ? 'Iniciativa enviada: ${meuToken.iniciativa}${surpreendido ? " • Surpreendido (perde 1ª rodada)" : " • Aguardando os demais..."}'
                  : 'Combate iniciado!${surpreendido ? " Você está Surpreendido (perde 1ª rodada)." : " Role sua iniciativa."}',
              style: const TextStyle(
                color: Colors.amberAccent,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          if (!jaRolou) ...[
            const SizedBox(width: 8),
            FilledButton.icon(
              key: const Key('btn_jogador_rolar_iniciativa_lan'),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.amber,
                foregroundColor: Colors.black,
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.casino, size: 15),
              label: Text(
                'Rolar ($modTexto)',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
              onPressed: () =>
                  context.read<SessaoJogadorCubit>().enviarMinhaIniciativa(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHudTopoVtt(
    BuildContext context,
    SnapshotMesa snap,
    String meuCharId, {
    required int pvAtual,
    required int pvTotal,
    required int pmAtual,
    required int pmTotal,
    required int defesa,
  }) {
    final meuToken = snap.tokensVisiveis
        .where((t) => t.id == meuCharId)
        .firstOrNull;
    final tokenTurno = snap.tokenTurnoAtualId == null
        ? null
        : snap.tokensVisiveis
              .where((t) => t.id == snap.tokenTurnoAtualId)
              .firstOrNull;
    final ehMinhaVez =
        snap.tokenTurnoAtualId != null && snap.tokenTurnoAtualId == meuCharId;

    return Container(
      key: const Key('hud_topo_vtt_jogador'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: const BoxDecoration(
        color: Color(0xFF111827),
        border: Border(bottom: BorderSide(color: Colors.white12)),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _pilulaHudVtt(
            'HERÓI',
            corFundo: const Color(0xFF2563EB),
            corTexto: Colors.white,
          ),
          if (ehMinhaVez)
            _pilulaHudVtt(
              '★ SUA VEZ',
              corFundo: const Color(0xFF14532D),
              corTexto: const Color(0xFF86EFAC),
            )
          else if (tokenTurno != null)
            _pilulaHudVtt(
              '👉 Turno: ${tokenTurno.nome}',
              corFundo: const Color(0xFF451A03),
              corTexto: Colors.amberAccent,
            ),
          _pilulaHudVtt(
            'PV $pvAtual/$pvTotal',
            corFundo: const Color(0xFF7F1D1D),
            corTexto: const Color(0xFFFECACA),
          ),
          _pilulaHudVtt(
            'PM $pmAtual/$pmTotal',
            corFundo: const Color(0xFF1E3A8A),
            corTexto: const Color(0xFFBFDBFE),
          ),
          _pilulaHudVtt(
            'DEF $defesa',
            corFundo: const Color(0xFF334155),
            corTexto: Colors.white,
          ),
          if (ehMinhaVez) ...[
            _pilulaHudVtt(
              'Padrão [${snap.acoesPadraoRestantes}]',
              corFundo: snap.acoesPadraoRestantes > 0
                  ? const Color(0xFF9A3412)
                  : const Color(0xFF334155),
              corTexto: snap.acoesPadraoRestantes > 0
                  ? Colors.amberAccent
                  : Colors.white54,
            ),
            _pilulaHudVtt(
              'Mov [${snap.acoesMovimentoRestantes}]',
              corFundo: snap.acoesMovimentoRestantes > 0
                  ? const Color(0xFF075985)
                  : const Color(0xFF334155),
              corTexto: snap.acoesMovimentoRestantes > 0
                  ? Colors.cyanAccent
                  : Colors.white54,
            ),
            InkWell(
              key: const Key('btn_vtt_passar_turno'),
              borderRadius: BorderRadius.circular(8),
              onTap: () =>
                  context.read<SessaoJogadorCubit>().passarMeuTurno(),
              child: _pilulaHudVtt(
                'Passar ⏭',
                corFundo: const Color(0xFF15803D),
                corTexto: Colors.white,
              ),
            ),
          ],
          if (meuToken != null)
            for (final cond in meuToken.condicoes)
              _pilulaHudVtt(
                cond,
                corFundo: const Color(0xFF581C87),
                corTexto: const Color(0xFFE9D5FF),
              ),
        ],
      ),
    );
  }

  Widget _buildFaixaLogCombateVtt(BuildContext context, List<String> logs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
      child: InkWell(
        key: const Key('faixa_log_combate_vtt'),
        borderRadius: BorderRadius.circular(8),
        onTap: () {
          showModalBottomSheet<void>(
            context: context,
            backgroundColor: const Color(0xFF0F172A),
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
            ),
            builder: (_) => SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Histórico de Combate da Mesa',
                      style: TextStyle(
                        color: Colors.amberAccent,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 280,
                      child: ArenaTerminalLog(logs: logs, expanded: true),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.only(left: 2, bottom: 3),
              child: Row(
                children: [
                  Icon(
                    Icons.terminal_rounded,
                    size: 12,
                    color: Colors.amberAccent,
                  ),
                  SizedBox(width: 4),
                  Text(
                    'Histórico de Combate',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Spacer(),
                  Text(
                    'Toque para expandir',
                    style: TextStyle(color: Colors.white38, fontSize: 10),
                  ),
                ],
              ),
            ),
            ArenaTerminalLog(logs: logs, height: 74),
          ],
        ),
      ),
    );
  }

  Widget _pilulaHudVtt(
    String texto, {
    required Color corFundo,
    required Color corTexto,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: corFundo,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        texto,
        style: TextStyle(
          color: corTexto,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _buildHotbarVtt(
    SnapshotMesa snap,
    String meuCharId, {
    required bool movendoProprio,
    required int armasCount,
  }) {
    void alternarAba(_AbaHotbarVtt aba) {
      final estavaEmMagia = _abaAtiva == _AbaHotbarVtt.magias;
      setState(() {
        _abaAtiva = _abaAtiva == aba ? _AbaHotbarVtt.nenhuma : aba;
        if (_abaAtiva == _AbaHotbarVtt.magias) {
          _tokenSelecionadoId = null;
        }
      });
      if (estavaEmMagia || _abaAtiva == _AbaHotbarVtt.magias) {
        _sincronizarAreaNaLan(snap, meuCharId);
      }
    }

    return Container(
      key: const Key('hotbar_vtt_jogador'),
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      decoration: const BoxDecoration(
        color: Color(0xFF1E293B),
        border: Border(top: BorderSide(color: Colors.white12)),
      ),
      child: Row(
        children: [
          _botaoHotbarVtt(
            key: const Key('btn_vtt_ataques_jogador'),
            icone: Icons.sports_martial_arts_rounded,
            rotulo: armasCount > 0 ? 'Atacar ($armasCount)' : 'Atacar',
            ativo: _abaAtiva == _AbaHotbarVtt.ataques,
            corBase: const Color(0xFFB91C1C),
            onTap: () => alternarAba(_AbaHotbarVtt.ataques),
          ),
          const SizedBox(width: 6),
          _botaoHotbarVtt(
            key: const Key('btn_toggle_modo_magia_lan_jogador'),
            icone: _modoMagiaAtivo ? Icons.close : Icons.auto_awesome,
            rotulo: 'Magias',
            ativo: _abaAtiva == _AbaHotbarVtt.magias,
            corBase: const Color(0xFF4F46E5),
            onTap: () => alternarAba(_AbaHotbarVtt.magias),
          ),
          const SizedBox(width: 6),
          _botaoHotbarVtt(
            key: const Key('btn_vtt_mover_jogador'),
            icone: Icons.directions_walk_rounded,
            rotulo: 'Mover',
            ativo: movendoProprio,
            corBase: const Color(0xFF0284C7),
            onTap: () {
              final estavaEmMagia = _abaAtiva == _AbaHotbarVtt.magias;
              setState(() {
                _abaAtiva = _AbaHotbarVtt.nenhuma;
                _tokenSelecionadoId = movendoProprio ? null : meuCharId;
              });
              if (estavaEmMagia) _sincronizarAreaNaLan(snap, meuCharId);
            },
          ),
          const SizedBox(width: 6),
          _botaoHotbarVtt(
            key: const Key('btn_vtt_testes_jogador'),
            icone: Icons.casino_outlined,
            rotulo: 'Testes',
            ativo: _abaAtiva == _AbaHotbarVtt.testes,
            corBase: const Color(0xFFD97706),
            onTap: () => alternarAba(_AbaHotbarVtt.testes),
          ),
          Builder(
            builder: (ctx) {
              final p = ctx.watch<FichaCubit>().personagem;
              final reacoes = MotorReacaoService.opcoesParaHeroi(
                p,
                pmAtual: p.pmAtual,
              );
              if (reacoes.isEmpty) return const SizedBox.shrink();
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(width: 6),
                  Material(
                    color: const Color(0xFF0D9488),
                    borderRadius: BorderRadius.circular(20),
                    child: InkWell(
                      key: const Key('btn_vtt_reagir_jogador'),
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => _abrirModalReacaoDefensivaLan(ctx, reacoes),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 9,
                          horizontal: 10,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.tealAccent.shade100),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.shield_outlined,
                              size: 15,
                              color: Colors.white,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Reagir',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  /// Modal de Reação Defensiva rápida na LAN (disponível mesmo fora do turno).
  /// Permite gastar PM da ficha, abater/reembolsar dano recebido (RD ou metade) e notificar o Mestre.
  Future<void> _abrirModalReacaoDefensivaLan(
    BuildContext context,
    List<OpcaoReacaoDefensiva> opcoes,
  ) async {
    final fichaCubit = context.read<FichaCubit>();
    final sessaoCubit = context.read<SessaoJogadorCubit>();
    int danoRecebido = 0;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1E293B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.shield_outlined,
                      color: Color(0xFF2DD4BF),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Reação Defensiva (Fora do Turno)',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      'PM: ${fichaCubit.personagem.pmAtual}',
                      style: const TextStyle(
                        color: Colors.lightBlueAccent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Reações em T20 são infinitas enquanto houver PM e não consomem ações do seu turno.',
                  style: TextStyle(color: Colors.white60, fontSize: 11.5),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Dano p/ abater (opcional):',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(
                          Icons.remove_circle_outline,
                          color: Colors.white70,
                          size: 18,
                        ),
                        onPressed: danoRecebido > 0
                            ? () => setModalState(() => danoRecebido--)
                            : null,
                      ),
                      Text(
                        '$danoRecebido',
                        style: const TextStyle(
                          color: Colors.amberAccent,
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(
                          Icons.add_circle_outline,
                          color: Colors.white70,
                          size: 18,
                        ),
                        onPressed: () => setModalState(() => danoRecebido++),
                      ),
                      TextButton(
                        key: const Key('btn_reacao_lan_dano_mais5'),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => setModalState(() => danoRecebido += 5),
                        child: const Text(
                          '+5',
                          style: TextStyle(color: Colors.amberAccent),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                for (final op in opcoes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: FilledButton(
                      key: Key('btn_reacao_lan_${op.id}'),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF0F766E),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        final ok = await fichaCubit.tentarAtivarComPM(
                          op.custoPm,
                          nomeAcao: op.nome,
                        );
                        if (!ok || !mounted) return;
                        int pvReembolsado = 0;
                        if (danoRecebido > 0) {
                          if (op.tipo == TipoEfeitoReacao.metadeDano) {
                            pvReembolsado =
                                danoRecebido - (danoRecebido ~/ 2);
                          } else if (op.tipo ==
                              TipoEfeitoReacao.reducaoDanoFixa) {
                            pvReembolsado =
                                math.min(danoRecebido, op.valor);
                          } else if (op.tipo == TipoEfeitoReacao.evitarTotal ||
                              op.tipo == TipoEfeitoReacao.bonusDefesa ||
                              op.tipo == TipoEfeitoReacao.apararOposto) {
                            pvReembolsado = danoRecebido;
                          }
                        }
                        if (pvReembolsado > 0) {
                          await fichaCubit.curarPV(pvReembolsado);
                        }
                        await sessaoCubit.enviarReacaoDefensivaLan(
                          nomeReacao: op.nome,
                          custoPm: op.custoPm,
                          pvReembolsado: pvReembolsado,
                          aplicarCaido: op.aplicaCaido,
                          resumo: op.resumo,
                        );
                        await sessaoCubit.sincronizarPersonagemAtual(
                          fichaCubit.state,
                        );
                      },
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${op.nome} (${op.custoPm} PM)',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                  ),
                                ),
                                Text(
                                  op.resumo,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Colors.white70,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.bolt_rounded, size: 18),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _botaoHotbarVtt({
    required Key key,
    required IconData icone,
    required String rotulo,
    required bool ativo,
    required Color corBase,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Material(
        color: ativo ? corBase : corBase.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: ativo ? Colors.white70 : corBase.withValues(alpha: 0.7),
                width: ativo ? 1.5 : 1,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icone, size: 15, color: Colors.white),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    rotulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPainelAtaquesVtt(
    BuildContext context,
    SnapshotMesa snap,
    String meuCharId,
  ) {
    final personagem = context.read<FichaCubit>().personagem;
    final meuToken = snap.tokensVisiveis
        .where((t) => t.id == meuCharId)
        .firstOrNull;
    final inimigosVisiveis = snap.tokensVisiveis
        .where(
          (t) =>
              t.id != meuCharId &&
              !t.ehHeroi &&
              snap.celulasReveladas.contains(t.posicao),
        )
        .toList();
    final alvoSelecionado =
        (_tokenSelecionadoId != null && _tokenSelecionadoId != meuCharId)
        ? snap.tokensVisiveis
              .where((t) => t.id == _tokenSelecionadoId)
              .firstOrNull
        : null;
    final emCombate = snap.tokenTurnoAtualId != null;
    final ehMinhaVez = !emCombate || snap.tokenTurnoAtualId == meuCharId;
    final podeAgirPadrao = !emCombate || (ehMinhaVez && snap.acoesPadraoRestantes > 0);
    final podeAtacar = podeAgirPadrao && alvoSelecionado != null;
    final motivoBloqueio = !ehMinhaVez
        ? 'Aguarde seu turno para atacar.'
        : (emCombate && snap.acoesPadraoRestantes <= 0)
        ? 'Ação Padrão já utilizada neste turno.'
        : alvoSelecionado == null
        ? 'Selecione um alvo na tela para atacar.'
        : null;

    return Container(
      key: const Key('painel_ataques_vtt_jogador'),
      constraints: const BoxConstraints(maxHeight: 250),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: const BoxDecoration(
        color: Color(0xFF1E293B),
        border: Border(top: BorderSide(color: Colors.white24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (motivoBloqueio != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '⏳ $motivoBloqueio',
                style: const TextStyle(
                  color: Colors.orangeAccent,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          if (inimigosVisiveis.isNotEmpty) ...[
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'Alvo:',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                for (final ini in inimigosVisiveis)
                  _chipEscuroVtt(
                    key: Key('chip_vtt_alvo_${ini.id}'),
                    texto: meuToken != null
                        ? '${ini.nome} (${meuToken.posicao.distanciaMetrosAreas(ini.posicao, tamanhoEsta: meuToken.tamanhoQuadrados, tamanhoOutra: ini.tamanhoQuadrados).toStringAsFixed(1)}m)'
                        : ini.nome,
                    selecionado: alvoSelecionado?.id == ini.id,
                    corSelecionada: const Color(0xFFB91C1C),
                    onSelected: (_) => setState(() {
                      _tokenSelecionadoId =
                          _tokenSelecionadoId == ini.id ? null : ini.id;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 6),
          ] else
            Row(
              children: [
                const Icon(
                  Icons.gps_fixed_rounded,
                  size: 14,
                  color: Colors.amberAccent,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    alvoSelecionado != null
                        ? 'Alvo selecionado: ${alvoSelecionado.nome}'
                        : 'Toque em um inimigo no mapa para mirar',
                    style: const TextStyle(
                      color: Colors.amberAccent,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          if (personagem.armasEfetivas.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Nenhuma arma equipada na ficha. Adicione armas na aba Inventário.',
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: personagem.armasEfetivas.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (ctx, i) {
                  final arma = personagem.armasEfetivas[i];
                  final distAlvoMetros =
                      (meuToken != null && alvoSelecionado != null)
                      ? meuToken.posicao.distanciaMetrosAreas(
                          alvoSelecionado.posicao,
                          tamanhoEsta: meuToken.tamanhoQuadrados,
                          tamanhoOutra: alvoSelecionado.tamanhoQuadrados,
                        )
                      : null;
                  final foraDeAlcanceArma =
                      distAlvoMetros != null &&
                      distAlvoMetros > arma.alcanceMetros + 0.001;
                  final opcoesPoderesArma =
                      MotorAtaqueGenericoService.opcoesPara(personagem, arma);
                  final poderesAtivosArma = opcoesPoderesArma
                      .where((o) => _poderesAtaqueLanIds.contains(o.id))
                      .toList();
                  final ehAtaqueAdicional =
                      _ataqueAdicionalLan ||
                      poderesAtivosArma.any((o) => o.ataqueAdicional);
                  final custoPmAtaque = poderesAtivosArma.fold<int>(
                    0,
                    (acc, o) => acc + o.custoPm,
                  );
                  final temPmParaAtaque = personagem.pmAtual >= custoPmAtaque;
                  final bonusAtqPoderes = poderesAtivosArma.fold<int>(
                    0,
                    (acc, o) => acc + o.bonusAtaque,
                  );
                  final bonusDanoPoderes = poderesAtivosArma.fold<int>(
                    0,
                    (acc, o) => acc + o.bonusDano,
                  );
                  final dadosExtrasPoderes = poderesAtivosArma
                      .map((o) => o.dadoExtra)
                      .whereType<String>()
                      .where((d) => d.isNotEmpty)
                      .join(' + ');
                  final substAttr =
                      MotorAtaqueGenericoService.calcularSubstituicaoAtributo(
                        personagem,
                        arma,
                      );
                  final podeAtacarComArma =
                      (podeAtacar || (alvoSelecionado != null && ehAtaqueAdicional)) &&
                      !foraDeAlcanceArma &&
                      temPmParaAtaque;
                  final prev = CalculoFichaService.prepararPreviewAtaqueArma(
                    personagem,
                    arma,
                  );
                  final bonusAtqTotal =
                      prev.bonusAtaqueFinal +
                      substAttr.deltaAtaque +
                      bonusAtqPoderes;
                  final bonusDanoTotal =
                      prev.bonusDanoAtributo +
                      substAttr.deltaDano +
                      bonusDanoPoderes;
                  final modAtq = bonusAtqTotal >= 0
                      ? '+$bonusAtqTotal'
                      : '$bonusAtqTotal';
                  final alvoTemDefesaVisivel =
                      alvoSelecionado != null &&
                      !alvoSelecionado.statsOcultos &&
                      alvoSelecionado.ehHeroi &&
                      alvoSelecionado.defesa > 0;
                  final avaliacao = alvoTemDefesaVisivel
                      ? CalculadoraTaticaT20.calcularAvaliacaoAtaque(
                          arma: arma,
                          modAtaqueTotal: prev.bonusAtaqueFinal,
                          modDanoTotal: prev.bonusDanoAtributo,
                          defesaAlvo: alvoSelecionado.defesa,
                        )
                      : null;
                  final corProb = avaliacao == null
                      ? Colors.white70
                      : avaliacao.probabilidadeAcerto >= 0.60
                      ? const Color(0xFF69F0AE)
                      : avaliacao.probabilidadeAcerto >= 0.35
                      ? Colors.amberAccent
                      : Colors.redAccent;
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    arma.nome,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12.5,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    'Atq $modAtq • ${arma.danoEfetivo}${bonusDanoTotal != 0 ? (bonusDanoTotal > 0 ? "+$bonusDanoTotal" : "$bonusDanoTotal") : ""}${dadosExtrasPoderes.isNotEmpty ? " + $dadosExtrasPoderes" : ""} (${prev.criticoFormatado}) • ${arma.alcance}',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 11,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (foraDeAlcanceArma)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        '⚠️ Fora de alcance (${distAlvoMetros.toStringAsFixed(1)}m > ${arma.alcanceMetros.toStringAsFixed(1)}m)',
                                        key: Key('aviso_vtt_fora_alcance_${arma.key}_$i'),
                                        style: const TextStyle(
                                          color: Colors.redAccent,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    )
                                  else if (avaliacao != null && alvoSelecionado != null)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        '🎯 ${avaliacao.probabilidadePercentualFormatada} acerto • E[dano] ${avaliacao.danoEsperadoFormatado} (vs DEF ${alvoSelecionado.defesa})',
                                        style: TextStyle(
                                          color: corProb,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    )
                                  else if (alvoSelecionado != null)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        '🎯 Alvo: ${alvoSelecionado.nome} • ${alvoSelecionado.estadoSaudeEfetivo.rotulo}',
                                        style: const TextStyle(
                                          color: Colors.amberAccent,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (arma.exigeRecarga &&
                                _armasDescarregadasLan.contains(arma.key))
                              FilledButton.icon(
                                key: Key('btn_vtt_recarregar_${arma.key}'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFFD97706),
                                  foregroundColor: Colors.white,
                                  visualDensity: VisualDensity.compact,
                                ),
                                icon: const Icon(Icons.refresh_rounded, size: 14),
                                label: Text(
                                  'Recarregar (${arma.acaoRecarga.label})',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                onPressed: () {
                                  final precisaPadrao =
                                      arma.acaoRecarga == TipoAcao.padrao;
                                  final temAcaoRecarga = !emCombate ||
                                      (ehMinhaVez &&
                                          (precisaPadrao
                                              ? snap.acoesPadraoRestantes > 0
                                              : (snap.acoesMovimentoRestantes >
                                                      0 ||
                                                  snap.acoesPadraoRestantes >
                                                      0)));
                                  if (!temAcaoRecarga) return;
                                  setState(() {
                                    _armasDescarregadasLan.remove(arma.key);
                                  });
                                },
                              )
                            else
                            FilledButton.icon(
                              key: Key('btn_vtt_atacar_${arma.key}_$i'),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFB91C1C),
                                foregroundColor: Colors.white,
                                visualDensity: VisualDensity.compact,
                              ),
                              icon: const Icon(Icons.casino, size: 14),
                              label: Text(
                                custoPmAtaque > 0
                                    ? 'Atacar ($custoPmAtaque PM)'
                                    : (ehAtaqueAdicional ? 'Extra' : 'Atacar'),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              onPressed: !podeAtacarComArma
                                  ? null
                                  : () async {
                                      if (foraDeAlcanceArma) return;
                                      final fichaCubit = context.read<FichaCubit>();
                                      final sessaoCubit = context.read<SessaoJogadorCubit>();
                                      final tipoMunArma = arma.tipoMunicaoAssociada;
                                      if (tipoMunArma != null &&
                                          fichaCubit.personagem.municoes
                                              .any((m) => m.tipo == tipoMunArma)) {
                                        final consumiuMun = await fichaCubit
                                            .consumirMunicaoArma(arma);
                                        if (!consumiuMun || !mounted) return;
                                      }
                                      if (custoPmAtaque > 0) {
                                        final pagou = await fichaCubit.tentarAtivarComPM(
                                          custoPmAtaque,
                                          nomeAcao: arma.nome,
                                        );
                                        if (!pagou || !mounted) return;
                                      }
                                      final hooks = fichaCubit.iniciarRolagemComArma(arma);
                                      final atq = _roller.rolarD20(
                                        modificador: bonusAtqTotal + hooks.ataque,
                                        nomeModificador: arma.nome,
                                      );
                                      final critico = atq.d20 >= prev.margemAmeaca;
                                      final dano = _roller.rolarDano(
                                        expressaoDano: arma.danoEfetivo,
                                        bonusExtra: bonusDanoTotal + hooks.dano,
                                        dadoExtra: dadosExtrasPoderes.isEmpty
                                            ? null
                                            : dadosExtrasPoderes,
                                        ehCritico: critico,
                                        multiplicadorCritico:
                                            prev.multiplicadorCritico,
                                      );
                                      await sessaoCubit.enviarAtaqueArmaLan(
                                        armaNome: arma.nome,
                                        d20: atq.d20,
                                        totalAtaque: atq.total,
                                        critico: critico,
                                        expressaoDano:
                                            '${arma.danoEfetivo}${(bonusDanoTotal + hooks.dano) != 0 ? ((bonusDanoTotal + hooks.dano) > 0 ? "+${bonusDanoTotal + hooks.dano}" : "${bonusDanoTotal + hooks.dano}") : ""}${dadosExtrasPoderes.isNotEmpty ? " + $dadosExtrasPoderes" : ""}',
                                        valorDano: dano.total,
                                        valorDanoNormal: dano.totalSemCritico,
                                        alvosIds: [alvoSelecionado.id],
                                        ehCorpoACorpo: arma.ehCorpoACorpo,
                                        tipoDano: arma.tipoDano.name,
                                        alcanceArma: arma.alcance,
                                        alcanceMetros: arma.alcanceMetros,
                                        ehAtaqueAdicional: ehAtaqueAdicional,
                                        custoPm: custoPmAtaque,
                                      );
                                      if (arma.exigeRecarga && mounted) {
                                        setState(() {
                                          _armasDescarregadasLan.add(arma.key);
                                        });
                                      }
                                      if (custoPmAtaque > 0) {
                                        await sessaoCubit.sincronizarPersonagemAtual(
                                          fichaCubit.state,
                                        );
                                      }
                                    },
                            ),
                          ],
                        ),
                        if (opcoesPoderesArma.isNotEmpty || !podeAtacar) ...[
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              for (final op in opcoesPoderesArma)
                                FilterChip(
                                  key: Key('chip_lan_poder_${op.id}_$i'),
                                  label: Text(
                                    op.custoPm > 0
                                        ? '${op.nome} (${op.custoPm} PM)'
                                        : op.nome,
                                    style: TextStyle(
                                      color: _poderesAtaqueLanIds.contains(op.id)
                                          ? Colors.white
                                          : const Color(0xFFCBD5E1),
                                      fontSize: 10.5,
                                    ),
                                  ),
                                  selected: _poderesAtaqueLanIds.contains(op.id),
                                  selectedColor: op.ataqueAdicional
                                      ? const Color(0xFF0369A1)
                                      : const Color(0xFF7E22CE),
                                  backgroundColor: const Color(0xFF1E293B),
                                  checkmarkColor: Colors.white,
                                  visualDensity: VisualDensity.compact,
                                  onSelected: (sel) {
                                    setState(() {
                                      if (sel) {
                                        _poderesAtaqueLanIds.add(op.id);
                                      } else {
                                        _poderesAtaqueLanIds.remove(op.id);
                                      }
                                    });
                                  },
                                ),
                              if (!podeAtacar)
                                FilterChip(
                                  key: Key('chip_lan_ataque_extra_$i'),
                                  label: Text(
                                    'Ataque Extra (sem Ação Padrão)',
                                    style: TextStyle(
                                      color: _ataqueAdicionalLan
                                          ? Colors.white
                                          : const Color(0xFFCBD5E1),
                                      fontSize: 10.5,
                                    ),
                                  ),
                                  selected: _ataqueAdicionalLan,
                                  selectedColor: const Color(0xFF047857),
                                  backgroundColor: const Color(0xFF1E293B),
                                  checkmarkColor: Colors.white,
                                  visualDensity: VisualDensity.compact,
                                  onSelected: (sel) =>
                                      setState(() => _ataqueAdicionalLan = sel),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPainelTestesVtt(BuildContext context) {
    final personagem = context.read<FichaCubit>().personagem;
    const periciasCombate = <({String key, String rotulo})>[
      (key: 'INICIATIVA', rotulo: 'Iniciativa'),
      (key: 'PERCEPCAO', rotulo: 'Percepção'),
      (key: 'FORTITUDE', rotulo: 'Fortitude'),
      (key: 'REFLEXOS', rotulo: 'Reflexos'),
      (key: 'VONTADE', rotulo: 'Vontade'),
      (key: 'ACROBACIA', rotulo: 'Acrobacia'),
      (key: 'ATLETISMO', rotulo: 'Atletismo'),
      (key: 'FURTIVIDADE', rotulo: 'Furtividade'),
    ];

    return Container(
      key: const Key('painel_testes_vtt_jogador'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: const BoxDecoration(
        color: Color(0xFF1E293B),
        border: Border(top: BorderSide(color: Colors.white24)),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final item in periciasCombate)
            Builder(
              builder: (ctx) {
                final mod = personagem.getValorPericia(item.key);
                final modTxt = mod >= 0 ? '+$mod' : '$mod';
                return ActionChip(
                  key: Key('chip_vtt_teste_${item.key}'),
                  backgroundColor: const Color(0xFF0F172A),
                  side: const BorderSide(color: Colors.white24),
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    '${item.rotulo} $modTxt',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onPressed: () => mostrarDialogoRolagemPericia(
                    ctx,
                    personagem: personagem,
                    periciaKey: item.key,
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _chipEscuroVtt({
    Key? key,
    required String texto,
    required bool selecionado,
    required Color corSelecionada,
    required ValueChanged<bool> onSelected,
  }) {
    return ChoiceChip(
      key: key,
      label: Text(
        texto,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: selecionado ? Colors.white : const Color(0xFFE2E8F0),
        ),
      ),
      selected: selecionado,
      backgroundColor: const Color(0xFF0F172A),
      selectedColor: corSelecionada,
      checkmarkColor: Colors.white,
      side: BorderSide(color: selecionado ? corSelecionada : Colors.white24),
      visualDensity: VisualDensity.compact,
      onSelected: onSelected,
    );
  }

  Widget _buildStepperCompactoVtt({
    required String rotulo,
    required String valorTexto,
    required Color corTexto,
    required VoidCallback? onMinus,
    required VoidCallback onPlus,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            rotulo,
            style: TextStyle(
              color: corTexto,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          IconButton(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
            icon: const Icon(
              Icons.remove_circle_outline,
              size: 16,
              color: Colors.white70,
            ),
            onPressed: onMinus,
          ),
          Text(
            valorTexto,
            style: TextStyle(
              color: corTexto,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
          IconButton(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
            icon: const Icon(
              Icons.add_circle_outline,
              size: 16,
              color: Colors.white70,
            ),
            onPressed: onPlus,
          ),
        ],
      ),
    );
  }

  Widget _badgeMetaMagiaVtt(String rotulo, String valor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.white12),
      ),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(fontSize: 10.5),
          children: [
            TextSpan(
              text: '$rotulo: ',
              style: const TextStyle(color: Colors.white54),
            ),
            TextSpan(
              text: valor,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPainelMagiaLan(
    SnapshotMesa snap,
    String meuCharId,
    int pmAtual,
    List<String> magiasIds,
    List<TokenNoMapa> alvosAfetados,
  ) {
    final personagem = context.read<FichaCubit>().personagem;
    final attrChave = personagem.atributoChaveMagiaPrincipal ?? 'INT';
    final cdMagia =
        10 +
        (personagem.nivelPersonagem ~/ 2) +
        personagem.getValorFinal(attrChave) +
        personagem.outrosBonusCDMagia;
    final magiasConhecidas = magiasIds
        .map((id) => BancoDeMagias.getById(id))
        .where((m) => m.id != 'UNKNOWN')
        .toList();
    const formas = <({TipoArea? tipo, String rotulo})>[
      (tipo: null, rotulo: 'Alvo Único'),
      (tipo: TipoArea.cone, rotulo: 'Cone'),
      (tipo: TipoArea.esfera, rotulo: 'Esfera (◎)'),
      (tipo: TipoArea.cilindro, rotulo: 'Cilindro'),
      (tipo: TipoArea.cubo, rotulo: 'Cubo/Quad.'),
      (tipo: TipoArea.linha, rotulo: 'Linha'),
    ];
    const tamanhos = <double>[1.5, 3.0, 4.5, 6.0, 9.0, 12.0, 15.0];
    final magia = _magiaSelecionada;
    final custoBase = magia != null ? _custoBaseMagia(magia) : 1;
    final qtdQuad = (_tamanhoAreaMetros / kMetrosPorQuadradoT20).round();
    final tamFmt = _tamanhoAreaMetros == _tamanhoAreaMetros.roundToDouble()
        ? '${_tamanhoAreaMetros.toInt()}m'
        : '${_tamanhoAreaMetros.toStringAsFixed(1).replaceAll('.', ',')}m';
    final resumoArea = _tipoAreaEscolhida == null
        ? 'Alvo Único'
        : '${_tipoAreaEscolhida!.name[0].toUpperCase()}${_tipoAreaEscolhida!.name.substring(1)} $tamFmt (${qtdQuad}q)';

    return Container(
      key: const Key('painel_magia_lan_jogador'),
      constraints: const BoxConstraints(maxHeight: 360),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: const BoxDecoration(
        color: Color(0xFF1E293B),
        border: Border(top: BorderSide(color: Colors.white24)),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('btn_abrir_grimorio_completo_lan'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF4F46E5),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
                icon: const Icon(Icons.auto_awesome, size: 18),
                label: const Text(
                  'Abrir Grimório Completo (Buff, Dano, Cura, Invocar, Só PM)',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                ),
                onPressed: () =>
                    _abrirGrimorioCompletoLan(snap, meuCharId, alvosAfetados),
              ),
            ),
            const SizedBox(height: 8),
            if (magiasConhecidas.isNotEmpty) ...[
              DropdownButton<Magia?>(
                isExpanded: true,
                dropdownColor: const Color(0xFF0F172A),
                value: magia,
                hint: const Text(
                  'Selecionar magia conhecida da ficha (ou configurar livre)...',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
                items: [
                  const DropdownMenuItem<Magia?>(
                    value: null,
                    child: Text(
                      '⚙️ Área / Rolagem Livre',
                      style: TextStyle(color: Colors.amberAccent, fontSize: 12),
                    ),
                  ),
                  ...magiasConhecidas.map((m) {
                    return DropdownMenuItem<Magia?>(
                      value: m,
                      child: Text(
                        '${m.nome} (${m.circulo}º • ${m.efeito.descricao ?? m.alcance.tipo})',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                    );
                  }),
                ],
                onChanged: (m) => _selecionarMagiaLan(m, snap, meuCharId),
              ),
            ],
            if (magia != null) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  CircleAvatar(
                    radius: 15,
                    backgroundColor: const Color(0xFF4F46E5),
                    child: Text(
                      '${magia.circulo}º',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          magia.nome,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${magia.escola} • Base: $custoBase PM • Usando: $_pmEscolhido PM (CD $cdMagia)',
                          style: const TextStyle(
                            color: Colors.amberAccent,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 5,
                runSpacing: 4,
                children: [
                  _badgeMetaMagiaVtt('Execução', magia.execucao.tipo),
                  _badgeMetaMagiaVtt(
                    'Alcance',
                    magia.alcance.detalhes != null &&
                            magia.alcance.detalhes!.isNotEmpty
                        ? '${magia.alcance.tipo} (${magia.alcance.detalhes})'
                        : magia.alcance.tipo,
                  ),
                  _badgeMetaMagiaVtt(
                    'Área / Efeito',
                    magia.efeito.descricao ?? magia.efeito.tipo,
                  ),
                  _badgeMetaMagiaVtt('Duração', magia.duracao.tipo),
                  _badgeMetaMagiaVtt(
                    'Resistência',
                    magia.resistencia == null
                        ? 'Nenhuma'
                        : '${magia.resistencia!.tipoTeste ?? ""} (${magia.resistencia!.resultadoSucesso})'
                              .trim(),
                  ),
                ],
              ),
              if (magia.descricao.isNotEmpty ||
                  magia.aprimoramentos.isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 96),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (magia.descricao.isNotEmpty)
                          Text(
                            magia.descricao,
                            style: const TextStyle(
                              color: Color(0xFFCBD5E1),
                              fontSize: 11.5,
                              height: 1.35,
                            ),
                          ),
                        if (magia.aprimoramentos.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          const Text(
                            'Aprimoramentos:',
                            style: TextStyle(
                              color: Colors.amberAccent,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          for (final apr in magia.aprimoramentos)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Text(
                                '${apr.isTruque ? "Truque" : "+${apr.custoAdicionalPM} PM"}: ${apr.descricao}',
                                style: const TextStyle(
                                  color: Color(0xFFFDE68A),
                                  fontSize: 11,
                                  height: 1.3,
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ],
            const SizedBox(height: 8),
            // Card de PM estilo Arena
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.bolt_rounded, color: Colors.amber, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'PM a utilizar no lançamento',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Base: $custoBase PM • Disponível: $pmAtual PM',
                          style: TextStyle(
                            color: pmAtual >= _pmEscolhido
                                ? Colors.white60
                                : Colors.redAccent,
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _buildStepperCompactoVtt(
                    rotulo: '',
                    valorTexto: '$_pmEscolhido PM',
                    corTexto: Colors.amberAccent,
                    onMinus: _pmEscolhido > 1
                        ? () => setState(() => _pmEscolhido--)
                        : null,
                    onPlus: () => setState(() => _pmEscolhido++),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            // Card de Alcance e Área de Efeito estilo Arena
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.grid_on_rounded,
                        color: Colors.amber,
                        size: 14,
                      ),
                      const SizedBox(width: 5),
                      const Expanded(
                        child: Text(
                          'Alcance e Área de Efeito (T20)',
                          style: TextStyle(
                            color: Colors.amberAccent,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        resumoArea,
                        style: const TextStyle(
                          color: Colors.cyanAccent,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final f in formas)
                        _chipEscuroVtt(
                          key: Key('chip_lan_forma_${f.tipo?.name ?? "alvo"}'),
                          texto: f.rotulo,
                          selecionado: _tipoAreaEscolhida == f.tipo,
                          corSelecionada: Colors.amber.shade800,
                          onSelected: (_) {
                            setState(() => _tipoAreaEscolhida = f.tipo);
                            _sincronizarAreaNaLan(snap, meuCharId);
                          },
                        ),
                    ],
                  ),
                  if (_tipoAreaEscolhida != null) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final m in tamanhos)
                          _chipEscuroVtt(
                            key: Key(
                              'chip_lan_tam_${m == m.roundToDouble() ? "${m.toInt()}m" : "${m}m"}',
                            ),
                            texto: m == m.roundToDouble()
                                ? '${m.toInt()}m'
                                : '${m.toStringAsFixed(1).replaceAll('.', ',')}m',
                            selecionado: (_tamanhoAreaMetros - m).abs() < 0.01,
                            corSelecionada: Colors.indigo,
                            onSelected: (_) {
                              setState(() => _tamanhoAreaMetros = m);
                              _sincronizarAreaNaLan(snap, meuCharId);
                            },
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            // Dados de Dano / Cura & Modificador
            Wrap(
              spacing: 4,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final faces in [2, 4, 6, 8, 10, 12, 20, 100])
                  _chipEscuroVtt(
                    key: Key('chip_lan_dado_d$faces'),
                    texto: 'd$faces',
                    selecionado: _tipoDado == faces,
                    corSelecionada: Colors.indigo,
                    onSelected: (_) => setState(() => _tipoDado = faces),
                  ),
                _chipEscuroVtt(
                  texto: _ehCuraMagia ? '💚 Cura' : '💥 Dano',
                  selecionado: true,
                  corSelecionada: _ehCuraMagia
                      ? Colors.green.shade800
                      : Colors.red.shade900,
                  onSelected: (_) =>
                      setState(() => _ehCuraMagia = !_ehCuraMagia),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _buildStepperCompactoVtt(
                  rotulo: 'Dados:',
                  valorTexto: '$_qtdDados',
                  corTexto: Colors.white,
                  onMinus: _qtdDados > 1
                      ? () => setState(() => _qtdDados--)
                      : null,
                  onPlus: () => setState(() => _qtdDados++),
                ),
                _buildStepperCompactoVtt(
                  rotulo: 'Mod:',
                  valorTexto: _modificadorDano >= 0
                      ? '+$_modificadorDano'
                      : '$_modificadorDano',
                  corTexto: Colors.cyanAccent,
                  onMinus: () => setState(() => _modificadorDano--),
                  onPlus: () => setState(() => _modificadorDano++),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Builder(
              builder: (_) {
                final emCombate = snap.tokenTurnoAtualId != null;
                final ehMinhaVez =
                    !emCombate || snap.tokenTurnoAtualId == meuCharId;
                final ehAcaoMov =
                    magia?.execucao.tipo.toLowerCase().contains('movimento') ??
                    false;
                final temAcao = !emCombate ||
                    (ehMinhaVez &&
                        (ehAcaoMov
                            ? (snap.acoesMovimentoRestantes > 0 ||
                                  snap.acoesPadraoRestantes > 0)
                            : snap.acoesPadraoRestantes > 0));
                final alcanceMagiaMax = magia != null
                    ? SeletorAlvoMagiaService.alcanceMetros(magia.alcance.tipo)
                    : double.infinity;
                final distMagia = _distanciaAlvoMagiaLan(
                  snap,
                  meuCharId,
                  alvosAfetados,
                );
                final foraDeAlcanceMagia =
                    distMagia != null &&
                    alcanceMagiaMax.isFinite &&
                    distMagia > alcanceMagiaMax + 0.001;
                final podeLancar =
                    pmAtual >= _pmEscolhido && temAcao && !foraDeAlcanceMagia;

                return Row(
                  children: [
                    Expanded(
                      child: Text(
                        !ehMinhaVez
                            ? '⏳ Aguarde seu turno para lançar.'
                            : !temAcao
                            ? '⏳ Sem ação disponível neste turno.'
                            : foraDeAlcanceMagia
                            ? '⚠️ Fora do alcance (${distMagia.toStringAsFixed(1)}m > ${alcanceMagiaMax.toStringAsFixed(1)}m).'
                            : alvosAfetados.isEmpty
                            ? 'Toque no mapa para mirar a área (0 alvos atingidos)'
                            : '🎯 Atingidos (${alvosAfetados.length}): ${alvosAfetados.map((t) => t.nome).join(", ")}',
                        style: TextStyle(
                          color: foraDeAlcanceMagia
                              ? Colors.redAccent
                              : !temAcao
                              ? Colors.orangeAccent
                              : Colors.amberAccent,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      key: const Key('btn_lancar_magia_lan_jogador'),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF4F46E5),
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.auto_awesome, size: 15),
                      label: Text(
                        'Lançar ($_expressaoDadosFormatada • $_pmEscolhido PM)',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onPressed: podeLancar
                          ? () => _rolarELancarMagiaNaLan(
                              snap,
                              meuCharId,
                              alvosAfetados,
                            )
                          : null,
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGrid(
    SnapshotMesa snap,
    String meuCharId,
    Set<Posicao2D> alcancaveis,
    Map<Posicao2D, double> custos,
    Map<Posicao2D, AvaliacaoPosicaoGrid> avaliacoesTaticas,
    Set<Posicao2D> celulasAreaLocal,
    VerticeGrid? centroVerticeLocal,
  ) {
    final largura = math.max(1, snap.largura);
    final altura = math.max(1, snap.altura);

    return AspectRatio(
      aspectRatio: largura / altura,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final larguraPx = constraints.maxWidth;
          final alturaPx = constraints.maxHeight;
          final cellSize = larguraPx / largura;

          return Container(
            decoration: BoxDecoration(
              color: _corFundoMapa(snap.presetFundo),
            ),
            foregroundDecoration: BoxDecoration(
              border: Border.all(color: Colors.white24),
            ),
            child: Stack(
              children: [
                // Grade, Terrenos, Alcance, Áreas de Efeito e Fog of War em um único CustomPaint + RepaintBoundary
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (details) => _aoTocarGrade(
                      details.localPosition,
                      cellSize,
                      snap,
                      meuCharId,
                      alcancaveis,
                    ),
                    child: RepaintBoundary(
                      child: CustomPaint(
                        key: const ValueKey('mapa_jogador_grid_canvas'),
                        size: Size(larguraPx, alturaPx),
                        painter: MapaJogadorGridPainter(
                          snapshot: snap,
                          celulasAlcancaveis: alcancaveis,
                          custosMovimento: custos,
                          avaliacoesTaticas: avaliacoesTaticas,
                          celulasAreaLocal: celulasAreaLocal,
                          centroVerticeLocal: centroVerticeLocal,
                          compacto: widget.compacto,
                        ),
                      ),
                    ),
                  ),
                ),
                // Tokens visíveis ao jogador
                for (final tok in snap.tokensVisiveis)
                  if (tok.ehHeroi || snap.celulasReveladas.contains(tok.posicao))
                    Positioned(
                      left: tok.posicao.x * cellSize,
                      top: tok.posicao.y * cellSize,
                      width: tok.tamanhoQuadrados * cellSize,
                      height: tok.tamanhoQuadrados * cellSize,
                      child: GestureDetector(
                        onTap: () {
                          if (_modoMagiaAtivo) {
                            setState(() {
                              _pontoAlvoArea = tok.posicao;
                              _verticeAlvoArea = VerticeGrid(
                                tok.posicao.x.clamp(
                                  1,
                                  math.max(1, snap.largura - 1),
                                ),
                                tok.posicao.y.clamp(
                                  1,
                                  math.max(1, snap.altura - 1),
                                ),
                              );
                            });
                            _sincronizarAreaNaLan(snap, meuCharId);
                          } else {
                            setState(() {
                              _tokenSelecionadoId =
                                  _tokenSelecionadoId == tok.id ? null : tok.id;
                            });
                          }
                        },
                        child: _buildToken(
                          tok,
                          ehMeu: tok.id == meuCharId,
                          ehTurno: tok.id == snap.tokenTurnoAtualId,
                          selecionado: tok.id == _tokenSelecionadoId,
                        ),
                      ),
                    ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildToken(
    TokenNoMapa tok, {
    required bool ehMeu,
    required bool ehTurno,
    required bool selecionado,
  }) {
    final corBorda = ehTurno
        ? Colors.greenAccent
        : (ehMeu
              ? const Color(0xFFFBBF24)
              : (tok.ehHeroi ? Colors.lightBlueAccent : Colors.redAccent));

    return Container(
      margin: EdgeInsets.all(widget.compacto ? 1.5 : 2),
      decoration: BoxDecoration(
        color: tok.ehHeroi ? const Color(0xFF1E3A8A) : const Color(0xFF7F1D1D),
        shape: BoxShape.circle,
        border: Border.all(
          color: corBorda,
          width: selecionado || ehTurno
              ? (widget.compacto ? 2.5 : 3)
              : (widget.compacto ? 1.5 : 2),
        ),
      ),
      child: LayoutBuilder(
        builder: (_, constraints) {
          final dim = math
              .min(constraints.maxWidth, constraints.maxHeight)
              .clamp(14.0, 200.0);
          return Center(
            child: TokenAvatarWidget(
              nome: tok.nome,
              retrato: tok.retrato,
              iconeRaca: tok.iconeRaca,
              size: dim,
              fontSize: widget.compacto ? 10 : 13,
              duasIniciais: false,
            ),
          );
        },
      ),
    );
  }

  Widget _buildBarraTokenSelecionado(
    SnapshotMesa snap,
    String meuCharId,
    double meuDeslocamentoFicha,
  ) {
    final tok = snap.tokensVisiveis
        .where((t) => t.id == _tokenSelecionadoId)
        .firstOrNull;
    if (tok == null) return const SizedBox.shrink();

    final mostrarPv = (tok.id == meuCharId || tok.ehHeroi) && !tok.statsOcultos;
    final desl = tok.id == meuCharId
        ? meuDeslocamentoFicha
        : tok.deslocamentoMetros;
    final texto = mostrarPv
        ? '${tok.nome} • PV ${tok.pvAtual}/${tok.pvMax} • PM ${tok.pmAtual}/${tok.pmMax} • Desl ${desl.toStringAsFixed(1)}m${tok.condicoes.isNotEmpty ? ' • ${tok.condicoes.join(", ")}' : ''}'
        : '${tok.nome} • ${tok.estadoSaudeEfetivo.rotulo} • Desl ${desl.toStringAsFixed(1)}m${tok.condicoes.isNotEmpty ? ' • Condições: ${tok.condicoes.join(", ")}' : ''}';

    final conteudo = Text(
      texto,
      style: TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w600,
        fontSize: widget.compacto ? 11.5 : 13,
      ),
    );

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: 12,
        vertical: widget.compacto ? 6 : 12,
      ),
      color: const Color(0xFF1E293B),
      child: widget.compacto
          ? conteudo
          : SafeArea(top: false, child: conteudo),
    );
  }
}

/// Painter de alta performance para o grid tático do Jogador.
/// Renderiza terrenos, alcance de movimento, áreas de efeito T20 (com ◎), Fog of War e linhas da grade em um único Canvas.
class MapaJogadorGridPainter extends CustomPainter {
  final SnapshotMesa snapshot;
  final Set<Posicao2D> celulasAlcancaveis;
  final Map<Posicao2D, double> custosMovimento;
  final Map<Posicao2D, AvaliacaoPosicaoGrid> avaliacoesTaticas;
  final Set<Posicao2D> celulasAreaLocal;
  final VerticeGrid? centroVerticeLocal;
  final bool compacto;

  static final Paint _obstaculoFill = Paint()
    ..color = Colors.black.withValues(alpha: 0.72)
    ..style = PaintingStyle.fill;
  static final Paint _obstaculoMark = Paint()
    ..color = Colors.white38
    ..strokeWidth = 1.4
    ..style = PaintingStyle.stroke;
  static final Paint _dificilFill = Paint()
    ..color = const Color(0xFFD97706).withValues(alpha: 0.35)
    ..style = PaintingStyle.fill;
  static final Paint _dificilMark = Paint()
    ..color = Colors.amberAccent
    ..strokeWidth = 1.3
    ..style = PaintingStyle.stroke;
  static final Paint _alcanceFill = Paint()
    ..color = const Color(0xFF38BDF8).withValues(alpha: 0.35)
    ..style = PaintingStyle.fill;
  static final Paint _alcanceFlancoFill = Paint()
    ..color = const Color(0xFFD97706).withValues(alpha: 0.38)
    ..style = PaintingStyle.fill;
  static final Paint _alcanceCoberturaFill = Paint()
    ..color = const Color(0xFF0284C7).withValues(alpha: 0.36)
    ..style = PaintingStyle.fill;
  static final Paint _alcanceAdjacenteFill = Paint()
    ..color = const Color(0xFFB91C1C).withValues(alpha: 0.34)
    ..style = PaintingStyle.fill;
  static final Paint _alcanceSeguraFill = Paint()
    ..color = const Color(0xFF059669).withValues(alpha: 0.35)
    ..style = PaintingStyle.fill;
  static final Paint _alcanceBorder = Paint()
    ..color = Colors.cyanAccent
    ..strokeWidth = 1.4
    ..style = PaintingStyle.stroke;
  static final Paint _alcanceFlancoBorder = Paint()
    ..color = const Color(0xFFFBBF24)
    ..strokeWidth = 1.6
    ..style = PaintingStyle.stroke;
  static final Paint _alcanceCoberturaBorder = Paint()
    ..color = const Color(0xFF38BDF8)
    ..strokeWidth = 1.5
    ..style = PaintingStyle.stroke;
  static final Paint _alcanceAdjacenteBorder = Paint()
    ..color = const Color(0xFFF87171)
    ..strokeWidth = 1.5
    ..style = PaintingStyle.stroke;
  static final Paint _alcanceSeguraBorder = Paint()
    ..color = const Color(0xFF34D399)
    ..strokeWidth = 1.5
    ..style = PaintingStyle.stroke;

  Paint _fillTaticoPara(Posicao2D pos) {
    final av = avaliacoesTaticas[pos];
    if (av == null) return _alcanceFill;
    return switch (av.vantagemPrincipal) {
      VantagemTaticaPosicao.flanco => _alcanceFlancoFill,
      VantagemTaticaPosicao.cobertura => _alcanceCoberturaFill,
      VantagemTaticaPosicao.alcanceCorpoACorpo => _alcanceAdjacenteFill,
      VantagemTaticaPosicao.seguraKiting => _alcanceSeguraFill,
      VantagemTaticaPosicao.nenhuma => _alcanceFill,
    };
  }

  Paint _borderTaticoPara(Posicao2D pos) {
    final av = avaliacoesTaticas[pos];
    if (av == null) return _alcanceBorder;
    return switch (av.vantagemPrincipal) {
      VantagemTaticaPosicao.flanco => _alcanceFlancoBorder,
      VantagemTaticaPosicao.cobertura => _alcanceCoberturaBorder,
      VantagemTaticaPosicao.alcanceCorpoACorpo => _alcanceAdjacenteBorder,
      VantagemTaticaPosicao.seguraKiting => _alcanceSeguraBorder,
      VantagemTaticaPosicao.nenhuma => _alcanceBorder,
    };
  }
  static final Paint _areaSincFill = Paint()
    ..color = const Color(0xFFF59E0B).withValues(alpha: 0.40)
    ..style = PaintingStyle.fill;
  static final Paint _areaSincBorder = Paint()
    ..color = Colors.amberAccent
    ..strokeWidth = 1.4
    ..style = PaintingStyle.stroke;
  static final Paint _areaLocalFill = Paint()
    ..color = const Color(0xFFEC4899).withValues(alpha: 0.44)
    ..style = PaintingStyle.fill;
  static final Paint _areaLocalBorder = Paint()
    ..color = Colors.pinkAccent
    ..strokeWidth = 1.6
    ..style = PaintingStyle.stroke;
  static final Paint _centroVerticeBg = Paint()
    ..color = const Color(0xFF0F172A)
    ..style = PaintingStyle.fill;
  static final Paint _centroVerticeOuter = Paint()
    ..color = Colors.white
    ..strokeWidth = 1.8
    ..style = PaintingStyle.stroke;
  static final Paint _centroVerticeInner = Paint()
    ..color = Colors.amberAccent
    ..strokeWidth = 1.4
    ..style = PaintingStyle.stroke;
  static final Paint _fogPaint = Paint()
    ..color = Colors.black.withValues(alpha: 0.78)
    ..style = PaintingStyle.fill;
  static final Paint _perigoFill = Paint()
    ..color = const Color(0xFFDC2626).withValues(alpha: 0.34)
    ..style = PaintingStyle.fill;
  static final Paint _perigoMark = Paint()
    ..color = Colors.amberAccent.withValues(alpha: 0.95)
    ..strokeWidth = 1.6
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;
  static final Paint _pillBgPaint = Paint()
    ..color = Colors.black87
    ..style = PaintingStyle.fill;
  static final Paint _gridPaint = Paint()
    ..strokeWidth = 0.5
    ..style = PaintingStyle.stroke;

  static final Map<String, TextPainter> _custoTextCache = {};

  const MapaJogadorGridPainter({
    required this.snapshot,
    required this.celulasAlcancaveis,
    required this.custosMovimento,
    this.avaliacoesTaticas = const {},
    this.celulasAreaLocal = const {},
    this.centroVerticeLocal,
    required this.compacto,
  });

  TextPainter _obterTextPainterCusto(double custo, bool compacto) {
    final label = '${custo.toStringAsFixed(1)}m';
    final cacheKey = '${compacto ? "c" : "n"}_$label';
    return _custoTextCache.putIfAbsent(cacheKey, () {
      return TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: Colors.cyanAccent,
            fontSize: compacto ? 6.5 : 8,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
    });
  }

  bool _dentroLimites(Posicao2D pos, int largura, int altura) =>
      pos.x >= 0 && pos.x < largura && pos.y >= 0 && pos.y < altura;

  @override
  void paint(Canvas canvas, Size size) {
    final largura = snapshot.largura;
    final altura = snapshot.altura;
    if (largura <= 0 || altura <= 0) return;

    final cellW = size.width / largura;
    final cellH = size.height / altura;
    final reveladas = snapshot.celulasReveladas;

    // 0. Cores customizadas de blocos revelados
    if (snapshot.coresCelulas.isNotEmpty) {
      final corPaint = Paint()..style = PaintingStyle.fill;
      for (final entry in snapshot.coresCelulas.entries) {
        final pos = entry.key;
        if (!_dentroLimites(pos, largura, altura) || !reveladas.contains(pos)) {
          continue;
        }
        corPaint.color = Color(entry.value).withValues(alpha: 0.72);
        canvas.drawRect(
          Rect.fromLTWH(pos.x * cellW, pos.y * cellH, cellW, cellH),
          corPaint,
        );
      }
    }

    // 1. Terrenos revelados
    if (snapshot.terrenos.isNotEmpty) {
      final minDim = math.min(cellW, cellH);
      for (final entry in snapshot.terrenos.entries) {
        final pos = entry.key;
        if (!_dentroLimites(pos, largura, altura) || !reveladas.contains(pos)) {
          continue;
        }
        final rect = Rect.fromLTWH(pos.x * cellW, pos.y * cellH, cellW, cellH);
        if (entry.value == TipoTerreno.obstaculo) {
          canvas.drawRect(rect, _obstaculoFill);
          final pad = minDim * 0.28;
          canvas.drawLine(
            Offset(rect.left + pad, rect.top + pad),
            Offset(rect.right - pad, rect.bottom - pad),
            _obstaculoMark,
          );
          canvas.drawLine(
            Offset(rect.right - pad, rect.top + pad),
            Offset(rect.left + pad, rect.bottom - pad),
            _obstaculoMark,
          );
        } else if (entry.value == TipoTerreno.dificil) {
          canvas.drawRect(rect, _dificilFill);
          final iconSize = minDim * 0.24;
          final topRight = Offset(rect.right - 2, rect.top + 2);
          final path = Path()
            ..moveTo(topRight.dx - iconSize, topRight.dy + iconSize)
            ..lineTo(topRight.dx - iconSize * 0.5, topRight.dy)
            ..lineTo(topRight.dx, topRight.dy + iconSize)
            ..close();
          canvas.drawPath(path, _dificilMark);
        } else if (entry.value == TipoTerreno.perigo) {
          canvas.drawRect(rect, _perigoFill);
          final cx = rect.center.dx;
          final topY = rect.top + minDim * 0.24;
          final midY = rect.top + minDim * 0.58;
          final dotY = rect.top + minDim * 0.74;
          canvas.drawLine(Offset(cx, topY), Offset(cx, midY), _perigoMark);
          canvas.drawCircle(
            Offset(cx, dotY),
            math.max(1.2, minDim * 0.045),
            _perigoMark..style = PaintingStyle.fill,
          );
          _perigoMark.style = PaintingStyle.stroke;
        }
      }
    }

    // 2. Preenchimento das células alcançáveis reveladas
    if (celulasAlcancaveis.isNotEmpty) {
      for (final pos in celulasAlcancaveis) {
        if (!_dentroLimites(pos, largura, altura) || !reveladas.contains(pos)) {
          continue;
        }
        canvas.drawRect(
          Rect.fromLTWH(pos.x * cellW, pos.y * cellH, cellW, cellH),
          _fillTaticoPara(pos),
        );
      }
    }

    // 2b. Áreas de Efeito sincronizadas pela LAN + preview local do jogador
    if (snapshot.areasEfeitoVisiveis.isNotEmpty) {
      for (final area in snapshot.areasEfeitoVisiveis) {
        for (final pos in area.celulasAfetadas) {
          if (!_dentroLimites(pos, largura, altura) ||
              !reveladas.contains(pos)) {
            continue;
          }
          final rect = Rect.fromLTWH(
            pos.x * cellW,
            pos.y * cellH,
            cellW,
            cellH,
          );
          canvas.drawRect(rect, _areaSincFill);
          canvas.drawRect(rect, _areaSincBorder);
        }
      }
    }
    if (celulasAreaLocal.isNotEmpty) {
      for (final pos in celulasAreaLocal) {
        if (!_dentroLimites(pos, largura, altura) || !reveladas.contains(pos)) {
          continue;
        }
        final rect = Rect.fromLTWH(pos.x * cellW, pos.y * cellH, cellW, cellH);
        canvas.drawRect(rect, _areaLocalFill);
        canvas.drawRect(rect, _areaLocalBorder);
      }
    }

    // 3. Fog of War nas células não reveladas
    if (reveladas.length < largura * altura) {
      for (int y = 0; y < altura; y++) {
        for (int x = 0; x < largura; x++) {
          if (reveladas.contains(Posicao2D(x, y))) continue;
          canvas.drawRect(
            Rect.fromLTWH(x * cellW, y * cellH, cellW, cellH),
            _fogPaint,
          );
        }
      }
    }

    // 4. Linhas do grid
    if (snapshot.gridVisivel) {
      _gridPaint.color = Colors.white.withValues(
        alpha: snapshot.opacidadeGrid * 0.45,
      );
      for (int x = 0; x <= largura; x++) {
        final dx = x * cellW;
        canvas.drawLine(Offset(dx, 0), Offset(dx, size.height), _gridPaint);
      }
      for (int y = 0; y <= altura; y++) {
        final dy = y * cellH;
        canvas.drawLine(Offset(0, dy), Offset(size.width, dy), _gridPaint);
      }
    }

    // 5. Bordas de alcance e badges de custo em metros
    if (celulasAlcancaveis.isNotEmpty) {
      for (final pos in celulasAlcancaveis) {
        if (!_dentroLimites(pos, largura, altura) || !reveladas.contains(pos)) {
          continue;
        }
        final rect = Rect.fromLTWH(pos.x * cellW, pos.y * cellH, cellW, cellH);
        canvas.drawRect(rect, _borderTaticoPara(pos));

        final custo = custosMovimento[pos];
        if (custo != null) {
          final tp = _obterTextPainterCusto(custo, compacto);
          final bgWidth = tp.width + 4;
          final bgHeight = tp.height + 1;
          if (bgWidth <= cellW && bgHeight <= cellH) {
            final bgRect = RRect.fromRectAndRadius(
              Rect.fromLTWH(
                rect.right - bgWidth - 1,
                rect.bottom - bgHeight - 1,
                bgWidth,
                bgHeight,
              ),
              const Radius.circular(3),
            );
            canvas.drawRRect(bgRect, _pillBgPaint);
            tp.paint(canvas, Offset(bgRect.left + 2, bgRect.top + 0.5));
          }
        }
      }
    }

    // 6. Círculo duplo ◎ nas interseções de 4 quadrados (Esfera/Cilindro)
    for (final area in snapshot.areasEfeitoVisiveis) {
      final v = area.centroVertice;
      if (v == null) continue;
      final center = Offset(v.vx * cellW, v.vy * cellH);
      canvas.drawCircle(center, 6.0, _centroVerticeBg);
      canvas.drawCircle(center, 6.0, _centroVerticeOuter);
      canvas.drawCircle(center, 3.5, _centroVerticeInner);
    }
    if (centroVerticeLocal != null) {
      final center = Offset(
        centroVerticeLocal!.vx * cellW,
        centroVerticeLocal!.vy * cellH,
      );
      canvas.drawCircle(center, 6.5, _centroVerticeBg);
      canvas.drawCircle(center, 6.5, _centroVerticeOuter);
      canvas.drawCircle(center, 3.8, _centroVerticeInner);
    }
  }

  @override
  bool shouldRepaint(covariant MapaJogadorGridPainter oldDelegate) {
    return oldDelegate.compacto != compacto ||
        oldDelegate.snapshot.largura != snapshot.largura ||
        oldDelegate.snapshot.altura != snapshot.altura ||
        oldDelegate.snapshot.gridVisivel != snapshot.gridVisivel ||
        oldDelegate.snapshot.opacidadeGrid != snapshot.opacidadeGrid ||
        oldDelegate.centroVerticeLocal != centroVerticeLocal ||
        (!identical(oldDelegate.celulasAreaLocal, celulasAreaLocal) &&
            !setEquals(oldDelegate.celulasAreaLocal, celulasAreaLocal)) ||
        (!identical(
              oldDelegate.snapshot.areasEfeitoVisiveis,
              snapshot.areasEfeitoVisiveis,
            ) &&
            !listEquals(
              oldDelegate.snapshot.areasEfeitoVisiveis,
              snapshot.areasEfeitoVisiveis,
            )) ||
        (!identical(oldDelegate.snapshot.terrenos, snapshot.terrenos) &&
            !mapEquals(oldDelegate.snapshot.terrenos, snapshot.terrenos)) ||
        (!identical(
              oldDelegate.snapshot.celulasReveladas,
              snapshot.celulasReveladas,
            ) &&
            !setEquals(
              oldDelegate.snapshot.celulasReveladas,
              snapshot.celulasReveladas,
            )) ||
        (!identical(oldDelegate.celulasAlcancaveis, celulasAlcancaveis) &&
            !setEquals(oldDelegate.celulasAlcancaveis, celulasAlcancaveis)) ||
        (!identical(oldDelegate.custosMovimento, custosMovimento) &&
            !mapEquals(oldDelegate.custosMovimento, custosMovimento)) ||
        (!identical(oldDelegate.avaliacoesTaticas, avaliacoesTaticas) &&
            !mapEquals(oldDelegate.avaliacoesTaticas, avaliacoesTaticas));
  }
}
