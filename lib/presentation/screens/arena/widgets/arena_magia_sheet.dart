import 'dart:math';
import 'package:flutter/material.dart';
import '../../../../domain/entities/combate/combatente.dart';
import '../../../../domain/entities/combate/efeito_ativo_combate.dart';
import '../../../../domain/entities/combate/grid_tatico.dart';
import '../../../../domain/entities/habilidades/modelos_habilidade_duracao.dart';
import '../../../../domain/entities/magia/magia.dart';
import '../../../../domain/services/combate_services/arena_stats_collector.dart';
import '../../../../domain/services/combate_services/classificador_magia_combate.dart';
import '../../../../domain/services/combate_services/dice_roll_service.dart';
import '../../../../domain/services/combate_services/resolver_magia_service.dart';
import '../../../../domain/services/combate_services/seletor_alvo_magia_service.dart';
import '../../../../domain/services/data_services/call_magias.dart';
import '../../../../domain/services/ficha_services/calculo_ficha_service.dart';
import '../../../controllers/combate_controller/combate_cubit.dart';
import '../../ficha/widgets/ficha_tokens.dart';

/// Payload genérico emitido quando o sheet de magias opera fora da Arena (ex: Modo LAN).
class PedidoMagiaCombate {
  final Magia magia;
  final ModoAplicacaoMagia modo;
  final int custoPm;
  final List<String> alvosIds;
  final bool ehCura;
  final String expressaoDados;
  final int? valorRolado;
  final String? resumoRolagem;
  final List<ModificadorStatEfeito> modificadores;
  final String? condicao;
  final TipoDuracao duracaoTipo;
  final int duracaoRodadas;
  final String duracaoTag; // 'cena' | 'dia' | 'sustentada' | 'rodadas' | 'permanente'
  final String? nota;
  final String? nomeInvocacao;
  final InvocacaoSpec? invocacaoSpec;
  final int cdMagia;
  final String? execucaoEfetiva;
  final TipoArea? tipoArea;
  final double tamanhoAreaMetros;
  final String? rotuloArea;
  final Posicao2D? pontoAlvo;

  const PedidoMagiaCombate({
    required this.magia,
    required this.modo,
    required this.custoPm,
    required this.alvosIds,
    this.ehCura = false,
    this.expressaoDados = '2d6',
    this.valorRolado,
    this.resumoRolagem,
    this.modificadores = const [],
    this.condicao,
    this.duracaoTipo = TipoDuracao.cena,
    this.duracaoRodadas = 10,
    this.duracaoTag = 'cena',
    this.nota,
    this.nomeInvocacao,
    this.invocacaoSpec,
    this.cdMagia = 12,
    this.execucaoEfetiva,
    this.tipoArea,
    this.tamanhoAreaMetros = 6.0,
    this.rotuloArea,
    this.pontoAlvo,
  });
}

/// Modal unificado para lançamento genérico de magias em combate (Arena e LAN).
///
/// Filosofia T20 / Honestidade:
/// - O jogador lê a descrição, escolhe aprimoramentos e aplica o efeito fiel às regras:
///   1) Efeito / Buff / Debuff em qualquer estatística (Defesa, Atributos, Resistências, Atq/Dano, RD, Desl, CD, Condições) em si mesmo ou alvos.
///   2) Dano ou Cura (PV) configurável (`d2..d100`, quantidade, modificador, Total ou Metade).
///   3) Invocação / Área Persistente (ex: Conjurar Monstro).
///   4) Utilidade / Só PM (gasta PM + registra no log sem obrigar dados artificiais).
class ArenaMagiaSheet extends StatefulWidget {
  static const List<int> tiposDadosSuportados = [2, 4, 6, 8, 10, 12, 20, 100];
  static const List<double> tamanhosAreaMetrosSuportados = [
    1.5,
    3.0,
    4.5,
    6.0,
    9.0,
    12.0,
    15.0,
  ];

  final Combatente heroi;
  final List<Combatente> todos;
  final CombateCubit? cubit;
  final ArenaStatsCollector? stats;
  final DiceRollService? diceRollService;
  final List<Magia>? magiasConhecidasOverride;

  /// Callback opcional para executar a magia no Modo LAN (paridade com Arena).
  final Future<void> Function(PedidoMagiaCombate pedido)? onExecutarPersonalizado;

  /// Mapa/posições opcionais quando usado fora da Arena (LAN).
  final GridMapa? mapaLan;
  final Map<String, Posicao2D>? posicoesLan;
  final List<String>? alvosIniciaisIds;
  final Magia? magiaInicial;
  final String tituloSheet;

  const ArenaMagiaSheet({
    super.key,
    required this.heroi,
    required this.todos,
    this.cubit,
    this.stats,
    this.diceRollService,
    this.magiasConhecidasOverride,
    this.onExecutarPersonalizado,
    this.mapaLan,
    this.posicoesLan,
    this.alvosIniciaisIds,
    this.magiaInicial,
    this.tituloSheet = 'Grimório de Magias',
  });

  static Future<void> exibir(
    BuildContext context, {
    required Combatente heroi,
    required List<Combatente> todos,
    CombateCubit? cubit,
    ArenaStatsCollector? stats,
    DiceRollService? diceRollService,
    List<Magia>? magiasConhecidasOverride,
    Future<void> Function(PedidoMagiaCombate pedido)? onExecutarPersonalizado,
    GridMapa? mapaLan,
    Map<String, Posicao2D>? posicoesLan,
    List<String>? alvosIniciaisIds,
    Magia? magiaInicial,
    String tituloSheet = 'Grimório de Magias',
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFF0F172A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => ArenaMagiaSheet(
        heroi: heroi,
        todos: todos,
        cubit: cubit,
        stats: stats,
        diceRollService: diceRollService,
        magiasConhecidasOverride: magiasConhecidasOverride,
        onExecutarPersonalizado: onExecutarPersonalizado,
        mapaLan: mapaLan,
        posicoesLan: posicoesLan,
        alvosIniciaisIds: alvosIniciaisIds,
        magiaInicial: magiaInicial,
        tituloSheet: tituloSheet,
      ),
    );
  }

  @override
  State<ArenaMagiaSheet> createState() => _ArenaMagiaSheetState();
}

class _ArenaMagiaSheetState extends State<ArenaMagiaSheet> {
  static final RegExp _regexDadoDescricao = RegExp(
    r'(\d+)\s*d\s*(2|4|6|8|10|12|20|100)(?:\s*([+-])\s*(\d+))?\b',
    caseSensitive: false,
  );

  static const List<AlvoStatEfeito> _statsOrdenados = [
    AlvoStatEfeito.defesa,
    AlvoStatEfeito.ataque,
    AlvoStatEfeito.dano,
    AlvoStatEfeito.rd,
    AlvoStatEfeito.deslocamento,
    AlvoStatEfeito.cd,
    AlvoStatEfeito.forca,
    AlvoStatEfeito.destreza,
    AlvoStatEfeito.constituicao,
    AlvoStatEfeito.inteligencia,
    AlvoStatEfeito.sabedoria,
    AlvoStatEfeito.carisma,
    AlvoStatEfeito.fortitude,
    AlvoStatEfeito.reflexos,
    AlvoStatEfeito.vontade,
    AlvoStatEfeito.luta,
    AlvoStatEfeito.pontaria,
    AlvoStatEfeito.pericia,
  ];

  late final DiceRollService _roller;
  final TextEditingController _buscaCtrl = TextEditingController();
  final TextEditingController _notaUtilCtrl = TextEditingController();
  final TextEditingController _nomeInvocacaoCtrl = TextEditingController();

  Magia? _magiaSelecionada;
  ModoAplicacaoMagia _modoAtivo = ModoAplicacaoMagia.danoOuCura;

  // Alvos selecionados (suporta si mesmo, aliados, inimigos e múltiplos alvos)
  Set<String> _alvosSelecionadosIds = {};
  bool _mostrarSeletorAlvoPessoal = false;
  bool _mostrarAreaGrid = false;
  bool _descricaoExpandida = false;

  // Configuração de Área de Efeito e Ponto de Mira no Grid
  TipoArea? _tipoAreaEscolhida; // null = Alvo Único
  double _tamanhoAreaMetros = 6.0;
  Posicao2D? _pontoAlvoGrid;
  VerticeGrid? _verticeAlvoGrid;
  PreviewMagiaCombate? _previewAtual;

  // PM, Dados e Dano/Cura
  int _pmEscolhido = 1;
  bool _ehCura = false;
  int _qtdDados = 2;
  int _tipoDado = 6;
  int _modificadorDano = 0;

  // Efeito / Buff / Debuff genérico (qualquer stat + condição + duração)
  List<ModificadorStatEfeito> _modificadoresEfeito = [];
  AlvoStatEfeito _statNovoSelecionado = AlvoStatEfeito.defesa;
  String? _condicaoSelecionada;
  TipoDuracao _duracaoTipo = TipoDuracao.cena;
  UnidadeDuracao _unidadeDuracao = UnidadeDuracao.outra;
  int _duracaoRodadas = 10;

  String get _duracaoTagAtual {
    if (_duracaoTipo == TipoDuracao.definida &&
        _unidadeDuracao == UnidadeDuracao.dia) {
      return 'dia';
    }
    if (_duracaoTipo == TipoDuracao.definida) return 'rodadas';
    if (_duracaoTipo == TipoDuracao.sustentada) return 'sustentada';
    if (_duracaoTipo == TipoDuracao.permanente) return 'permanente';
    return 'cena';
  }

  // Seleção declarativa de aprimoramentos
  Map<String, int> _aprimoramentosSelecionados = {};
  bool _executando = false;

  GridMapa get _mapaAtual =>
      widget.cubit?.state.mapaGrid ??
      widget.mapaLan ??
      const GridMapa(largura: 10, altura: 8);

  Map<String, Posicao2D> get _posicoesAtuais =>
      widget.cubit?.state.posicoesCombatentes ?? widget.posicoesLan ?? const {};

  int get _limitePmPorMagia {
    if (widget.heroi is CombatenteJogador) {
      final ficha = (widget.heroi as CombatenteJogador).ficha;
      final base = max(1, ficha.nivelPersonagem);
      final temMagiaIlimitada = ficha.poderesAtivos.any(
        (p) => p.nome.toLowerCase().contains('magia ilimitada'),
      );
      if (temMagiaIlimitada) {
        final attr = ficha.atributoChaveMagiaPrincipal ?? 'INT';
        return base + max(0, ficha.getValorFinal(attr));
      }
      return base;
    }
    return 20;
  }

  int get _circuloMaximoHeroi {
    if (widget.heroi is CombatenteJogador) {
      final nivel = (widget.heroi as CombatenteJogador).ficha.nivelPersonagem;
      if (nivel >= 17) return 5;
      if (nivel >= 13) return 4;
      if (nivel >= 9) return 3;
      if (nivel >= 5) return 2;
      return 1;
    }
    return 5;
  }

  /// Combina os aprimoramentos próprios da magia com poderes de metamagia que o
  /// personagem realmente aprendeu na ficha (ex: Magia Discreta, Acelerada, Ampliada, Pungente).
  List<AprimoramentoMagia> _aprimoramentosComPoderes(Magia magia) {
    final lista = List<AprimoramentoMagia>.from(magia.aprimoramentos);
    if (widget.heroi is! CombatenteJogador) return lista;
    final poderes = (widget.heroi as CombatenteJogador).ficha.poderesAtivos;
    final nomesLower = poderes.map((p) => p.nome.toLowerCase()).toList();

    void adicionarSeTiver(
      String termo,
      String id,
      int custoPm,
      String descricao, {
      List<OperacaoAprimoramento> ops = const [],
    }) {
      if (nomesLower.any((n) => n.contains(termo))) {
        lista.add(
          AprimoramentoMagia(
            id: 'poder_$id',
            descricao: descricao,
            custoAdicionalPM: custoPm,
            maxAplicacoes: 1,
            operacoes: ops,
          ),
        );
      }
    }

    adicionarSeTiver(
      'magia discreta',
      'magia_discreta',
      2,
      '[Poder] Magia Discreta: lança sem gesticular ou falar (ignora armadura/amordaçado).',
    );
    adicionarSeTiver(
      'magia acelerada',
      'magia_acelerada',
      4,
      '[Poder] Magia Acelerada: muda a execução para ação livre (1x/rodada).',
      ops: const [
        OperacaoAprimoramento(
          tipo: TipoOperacaoAprimoramento.substituirExecucao,
          valorTexto: 'livre',
        ),
      ],
    );
    adicionarSeTiver(
      'magia ampliada',
      'magia_ampliada',
      2,
      '[Poder] Magia Ampliada: aumenta o alcance em um passo (ou dobra a área).',
    );
    adicionarSeTiver(
      'magia pungente',
      'magia_pungente',
      1,
      '[Poder] Magia Pungente: +2 na CD para resistir a esta magia.',
    );

    return lista;
  }

  Magia _magiaComPoderes(Magia magia) {
    final aprs = _aprimoramentosComPoderes(magia);
    if (aprs.length == magia.aprimoramentos.length) return magia;
    return Magia(
      id: magia.id,
      nome: magia.nome,
      tipo: magia.tipo,
      circulo: magia.circulo,
      escola: magia.escola,
      execucao: magia.execucao,
      alcance: magia.alcance,
      efeito: magia.efeito,
      duracao: magia.duracao,
      resistencia: magia.resistencia,
      descricao: magia.descricao,
      aprimoramentos: aprs,
      formulaBase: magia.formulaBase,
      ehCuraBase: magia.ehCuraBase,
      tipoDanoBase: magia.tipoDanoBase,
      modificadoresBase: magia.modificadoresBase,
      invocacaoBase: magia.invocacaoBase,
    );
  }

  ResultadoResolucaoMagia? get _resolucaoAtual {
    final magia = _magiaSelecionada;
    if (magia == null) return null;
    final magiaEfetiva = _magiaComPoderes(magia);
    final nivelHeroi = widget.heroi is CombatenteJogador
        ? (widget.heroi as CombatenteJogador).ficha.nivelPersonagem
        : 20;
    return ResolverMagiaService.resolver(
      magia: magiaEfetiva,
      aprimoramentosSelecionados: _aprimoramentosSelecionados,
      conjurador: ContextoConjurador(
        conjuradorId: widget.heroi.id,
        conjuradorNome: widget.heroi.nome,
        pmAtual: widget.heroi.pmAtual,
        nivelPersonagem: nivelHeroi,
        circuloMaximoAcesso: _circuloMaximoHeroi,
        limitePmPorMagiaOverride: _limitePmPorMagia,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _roller = widget.diceRollService ?? DiceRollService();
    if (widget.alvosIniciaisIds != null &&
        widget.alvosIniciaisIds!.isNotEmpty) {
      _alvosSelecionadosIds = widget.alvosIniciaisIds!.toSet();
    } else {
      final inimigoVivo = widget.todos
          .where((c) => c.time != widget.heroi.time && !c.estaMorto)
          .firstOrNull;
      _alvosSelecionadosIds = {
        inimigoVivo?.id ?? widget.heroi.id,
      };
    }
    if (widget.magiaInicial != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _selecionarMagia(widget.magiaInicial!);
      });
    }
  }

  @override
  void dispose() {
    _buscaCtrl.dispose();
    _notaUtilCtrl.dispose();
    _nomeInvocacaoCtrl.dispose();
    widget.cubit?.limparPreviewMagia();
    super.dispose();
  }

  List<Magia> _obterMagiasDoHeroi() {
    if (widget.magiasConhecidasOverride != null) {
      return widget.magiasConhecidasOverride!;
    }
    if (widget.heroi is CombatenteJogador) {
      final ficha = (widget.heroi as CombatenteJogador).ficha;
      final conhecidas = ficha.magiasConhecidas;
      final todas = BancoDeMagias.todas;
      final res = todas
          .where(
            (m) =>
                conhecidas.contains(m.id) ||
                conhecidas.any(
                  (c) => c.toLowerCase() == m.nome.toLowerCase(),
                ),
          )
          .toList();
      res.sort((a, b) {
        final cmp = a.circulo.compareTo(b.circulo);
        return cmp != 0 ? cmp : a.nome.compareTo(b.nome);
      });
      return res;
    }
    return const [];
  }

  int _calcularCdMagia() {
    int base = 12;
    if (widget.heroi is CombatenteJogador) {
      final ficha = (widget.heroi as CombatenteJogador).ficha;
      base = CalculoFichaService.detalharCDMagia(ficha).cdTotal;
    }
    if ((_aprimoramentosSelecionados['poder_magia_pungente'] ?? 0) > 0) {
      base += 2;
    }
    return base;
  }

  int _custoBaseMagia(Magia magia) {
    if (widget.cubit != null) {
      return widget.cubit!.calcularCustoPmMagia(magia);
    }
    return ResolverMagiaService.custoBasePorCirculo(magia.circulo);
  }

  String get _expressaoDadosFormatada {
    final base = '${_qtdDados}d$_tipoDado';
    if (_modificadorDano > 0) return '$base+$_modificadorDano';
    if (_modificadorDano < 0) return '$base$_modificadorDano';
    return base;
  }

  String _formatarMetros(double m) {
    if (m == m.roundToDouble()) return '${m.round()}m';
    return '${m.toStringAsFixed(1).replaceAll('.', ',')}m';
  }

  String get _resumoAreaFormatado {
    final tipo = _tipoAreaEscolhida;
    if (tipo == null) return 'Alvo Único';
    final q = max(1, (_tamanhoAreaMetros / 1.5).round());
    final metrosTxt = _formatarMetros(_tamanhoAreaMetros);
    return switch (tipo) {
      TipoArea.cone => 'Cone $metrosTxt (${q}q)',
      TipoArea.esfera => 'Esfera/Círculo $metrosTxt (raio ${q}q)',
      TipoArea.cilindro => 'Cilindro $metrosTxt (raio ${q}q)',
      TipoArea.cubo || TipoArea.quadrado =>
        'Cubo / Quadrado $metrosTxt (${q}x$q = ${q * q}q)',
      TipoArea.linha => 'Linha $metrosTxt (${q}q)',
      TipoArea.outro => 'Área $metrosTxt',
    };
  }

  String _rotuloStatCompleto(AlvoStatEfeito alvo) => switch (alvo) {
    AlvoStatEfeito.defesa => 'Defesa',
    AlvoStatEfeito.ataque => 'Ataque',
    AlvoStatEfeito.dano => 'Dano',
    AlvoStatEfeito.rd => 'RD',
    AlvoStatEfeito.deslocamento => 'Deslocamento (m)',
    AlvoStatEfeito.cd => 'CD de Magia',
    AlvoStatEfeito.forca => 'Força (FOR)',
    AlvoStatEfeito.destreza => 'Destreza (DES)',
    AlvoStatEfeito.constituicao => 'Constituição (CON)',
    AlvoStatEfeito.inteligencia => 'Inteligência (INT)',
    AlvoStatEfeito.sabedoria => 'Sabedoria (SAB)',
    AlvoStatEfeito.carisma => 'Carisma (CAR)',
    AlvoStatEfeito.fortitude => 'Fortitude',
    AlvoStatEfeito.reflexos => 'Reflexos',
    AlvoStatEfeito.vontade => 'Vontade',
    AlvoStatEfeito.luta => 'Luta',
    AlvoStatEfeito.pontaria => 'Pontaria',
    AlvoStatEfeito.pericia => 'Perícias (Geral)',
  };

  void _recalcularESincronizarPreview() {
    final magia = _magiaSelecionada;
    final cubit = widget.cubit;
    if (magia == null || cubit == null) return;

    // Magia pessoal sem área não precisa projetar área ou linha de efeito contra inimigos
    final alcanceLower = magia.alcance.tipo.toLowerCase();
    if (alcanceLower.contains('pessoal') && _tipoAreaEscolhida == null) {
      _previewAtual = null;
      cubit.limparPreviewMagia();
      return;
    }

    final posHeroi =
        _posicoesAtuais[widget.heroi.id] ?? const Posicao2D(0, 0);
    final pontoAlvo = _pontoAlvoGrid ?? posHeroi;
    final usaVertice =
        _tipoAreaEscolhida == TipoArea.esfera ||
        _tipoAreaEscolhida == TipoArea.cilindro;

    final preview = cubit.calcularPreviewMagia(
      magia: magia,
      tipoAreaOverride: _tipoAreaEscolhida,
      tamanhoMetrosOverride: _tamanhoAreaMetros,
      pontoAlvo: pontoAlvo,
      verticeAlvo: usaVertice ? _verticeAlvoGrid : null,
    );
    _previewAtual = preview;
    cubit.atualizarPreviewMagia(
      celulasAlcance: preview.celulasAlcance,
      celulasArea: preview.celulasArea,
      centroVertice: preview.centroVertice,
    );
  }

  void _selecionarMagia(Magia magia) {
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
    final double metrosPadrao = areaPadrao?.tamanhoMetros ?? 6.0;
    final double metrosNormalizado =
        ArenaMagiaSheet.tamanhosAreaMetrosSuportados.contains(metrosPadrao)
        ? metrosPadrao
        : 6.0;

    final nivelHeroi = widget.heroi is CombatenteJogador
        ? (widget.heroi as CombatenteJogador).ficha.nivelPersonagem
        : 20;
    final resBase = ResolverMagiaService.resolver(
      magia: magia,
      aprimoramentosSelecionados: const {},
      conjurador: ContextoConjurador(
        conjuradorId: widget.heroi.id,
        conjuradorNome: widget.heroi.nome,
        pmAtual: widget.heroi.pmAtual,
        nivelPersonagem: nivelHeroi,
        circuloMaximoAcesso: _circuloMaximoHeroi,
        limitePmPorMagiaOverride: _limitePmPorMagia,
      ),
    );

    final sugestao = ClassificadorMagiaCombate.analisar(
      magia,
      resolucao: resBase.conjuracao,
      tipoAreaDetectada: areaPadrao?.tipo,
    );

    // Escolha inteligente do alvo inicial respeitando o alcance da magia
    final alcanceMetros = SeletorAlvoMagiaService.alcanceMetros(
      magia.alcance.tipo,
    );
    final posHeroi = _posicoesAtuais[widget.heroi.id];
    bool dentroDoAlcance(Combatente c) {
      if (!alcanceMetros.isFinite || posHeroi == null) return true;
      final posC = _posicoesAtuais[c.id];
      if (posC == null) return true;
      return posHeroi.distanciaMetrosAreas(
            posC,
            tamanhoEsta: widget.heroi.tamanhoQuadrados,
            tamanhoOutra: c.tamanhoQuadrados,
          ) <=
          alcanceMetros + 0.001;
    }

    final inimigoVivo = widget.todos
        .where((c) => c.time != widget.heroi.time && !c.estaMorto && dentroDoAlcance(c))
        .firstOrNull ??
        widget.todos
            .where((c) => c.time != widget.heroi.time && !c.estaMorto)
            .firstOrNull;
    final Set<String> alvosPadrao;
    if (sugestao.ehPessoalSemArea) {
      alvosPadrao = {widget.heroi.id};
    } else if (sugestao.ehCura ||
        (sugestao.modoInicial == ModoAplicacaoMagia.efeitoStat &&
            sugestao.modificadoresSugeridos.any((m) => m.valor > 0))) {
      alvosPadrao = {widget.heroi.id};
    } else if (widget.alvosIniciaisIds != null &&
        widget.alvosIniciaisIds!.isNotEmpty) {
      alvosPadrao = widget.alvosIniciaisIds!.toSet();
    } else {
      alvosPadrao = {inimigoVivo?.id ?? widget.heroi.id};
    }

    final primeiroAlvoId = alvosPadrao.firstOrNull;
    final posAlvoInicial =
        (primeiroAlvoId != null ? _posicoesAtuais[primeiroAlvoId] : null) ??
        _posicoesAtuais[widget.heroi.id] ??
        const Posicao2D(0, 0);
    final mapa = _mapaAtual;

    final invSpecInicial =
        resBase.conjuracao.invocacaoResolvida ??
        ClassificadorMagiaCombate.invocacaoPadraoParaMagia(
          magia.id,
          magia.nome,
        );
    _nomeInvocacaoCtrl.text =
        invSpecInicial?.nome ??
        (magia.nome.toLowerCase().contains('monstro')
            ? 'Monstro Conjurado (Pequeno)'
            : 'Criatura (${magia.nome})');
    _notaUtilCtrl.clear();

    setState(() {
      _magiaSelecionada = magia;
      _aprimoramentosSelecionados = {};
      _modoAtivo = sugestao.modoInicial;
      _ehCura = sugestao.ehCura;
      _pmEscolhido = max(1, custoBase);
      _qtdDados = qtdSugerida;
      _tipoDado = ArenaMagiaSheet.tiposDadosSuportados.contains(faceSugerida)
          ? faceSugerida
          : 6;
      _modificadorDano = modSugerido;
      _tipoAreaEscolhida = areaPadrao?.tipo;
      _tamanhoAreaMetros = metrosNormalizado;
      _alvosSelecionadosIds = alvosPadrao;
      _mostrarSeletorAlvoPessoal = false;
      _mostrarAreaGrid = areaPadrao != null;
      _descricaoExpandida = false;

      _modificadoresEfeito = List<ModificadorStatEfeito>.from(
        sugestao.modificadoresSugeridos,
      );
      _condicaoSelecionada = sugestao.condicaoSugerida;
      _duracaoTipo = sugestao.duracaoTipo;
      _unidadeDuracao = sugestao.unidadeDuracao;
      _duracaoRodadas = sugestao.duracaoRodadas;

      _pontoAlvoGrid = posAlvoInicial;
      _verticeAlvoGrid = VerticeGrid(
        posAlvoInicial.x.clamp(1, max(1, mapa.largura - 1)),
        posAlvoInicial.y.clamp(1, max(1, mapa.altura - 1)),
      );
      _recalcularESincronizarPreview();
    });
  }

  void _alterarAprimoramento(AprimoramentoMagia ap, int delta) {
    final atual = _aprimoramentosSelecionados[ap.id] ?? 0;
    final novoQtd = atual + delta;
    if (novoQtd < 0) return;
    if (delta > 0 && ap.maxAplicacoes != null && novoQtd > ap.maxAplicacoes!) {
      return;
    }

    final proximoMapa = Map<String, int>.from(_aprimoramentosSelecionados);
    if (novoQtd == 0) {
      proximoMapa.remove(ap.id);
    } else {
      proximoMapa[ap.id] = novoQtd;
    }

    final magia = _magiaComPoderes(_magiaSelecionada!);
    final nivelHeroi = widget.heroi is CombatenteJogador
        ? (widget.heroi as CombatenteJogador).ficha.nivelPersonagem
        : 20;
    final res = ResolverMagiaService.resolver(
      magia: magia,
      aprimoramentosSelecionados: proximoMapa,
      conjurador: ContextoConjurador(
        conjuradorId: widget.heroi.id,
        conjuradorNome: widget.heroi.nome,
        pmAtual: widget.heroi.pmAtual,
        nivelPersonagem: nivelHeroi,
        circuloMaximoAcesso: _circuloMaximoHeroi,
        limitePmPorMagiaOverride: _limitePmPorMagia,
      ),
    );

    setState(() {
      _aprimoramentosSelecionados = proximoMapa;
      _pmEscolhido = max(0, res.conjuracao.custoPmTotal);
      final formula = res.conjuracao.formulaResultado;
      if (formula != null) {
        final match = _regexDadoDescricao.firstMatch(formula);
        if (match != null) {
          _qtdDados = (int.tryParse(match.group(1)!) ?? _qtdDados).clamp(1, 30);
          final face = int.tryParse(match.group(2)!) ?? _tipoDado;
          if (ArenaMagiaSheet.tiposDadosSuportados.contains(face)) {
            _tipoDado = face;
          }
          if (match.group(3) != null && match.group(4) != null) {
            final sinal = match.group(3) == '-' ? -1 : 1;
            _modificadorDano =
                (sinal * (int.tryParse(match.group(4)!) ?? 0)).clamp(-50, 99);
          } else {
            _modificadorDano = 0;
          }
        }
      }
      if (res.conjuracao.modificadores.isNotEmpty) {
        _modificadoresEfeito = List<ModificadorStatEfeito>.from(
          res.conjuracao.modificadores,
        );
      }
      if (res.conjuracao.invocacaoResolvida != null) {
        _nomeInvocacaoCtrl.text = res.conjuracao.invocacaoResolvida!.nome;
      }
      _recalcularESincronizarPreview();
    });
  }

  void _adicionarOuIncrementarStat(AlvoStatEfeito stat, int delta) {
    setState(() {
      final idx = _modificadoresEfeito.indexWhere((m) => m.alvo == stat);
      if (idx == -1) {
        _modificadoresEfeito.add(
          ModificadorStatEfeito(alvo: stat, valor: delta == 0 ? 1 : delta),
        );
      } else {
        final novo = _modificadoresEfeito[idx].valor + delta;
        if (novo == 0) {
          _modificadoresEfeito.removeAt(idx);
        } else {
          _modificadoresEfeito[idx] = ModificadorStatEfeito(
            alvo: stat,
            valor: novo.clamp(-30, 50),
          );
        }
      }
    });
  }

  List<Combatente> _alvosEfetivosParaExecucao() {
    if (_tipoAreaEscolhida != null && _previewAtual != null) {
      return _previewAtual!.alvosAfetados;
    }
    return widget.todos
        .where((c) => _alvosSelecionadosIds.contains(c.id))
        .toList();
  }

  // ==================== AÇÕES DE EXECUÇÃO (ARENA + LAN) ====================

  Future<void> _executarDanoOuCura({bool ehMetade = false}) async {
    if (_executando) return;
    final magia = _magiaSelecionada!;
    final rolagem = _roller.rolarDano(expressaoDano: _expressaoDadosFormatada);
    final valorTotal = rolagem.total;
    final valorAplicado = ehMetade ? (valorTotal / 2).floor() : valorTotal;
    final resumoRolagem = ehMetade
        ? '${rolagem.decomposicao} (Metade: $valorAplicado)'
        : rolagem.decomposicao;

    final ehEmArea = _tipoAreaEscolhida != null;
    final alvos = _alvosEfetivosParaExecucao();

    if (widget.onExecutarPersonalizado != null) {
      setState(() => _executando = true);
      try {
        await widget.onExecutarPersonalizado!(
          PedidoMagiaCombate(
            magia: magia,
            modo: ModoAplicacaoMagia.danoOuCura,
            custoPm: _pmEscolhido,
            alvosIds: alvos.map((a) => a.id).toList(),
            ehCura: _ehCura,
            expressaoDados: _expressaoDadosFormatada,
            valorRolado: valorAplicado,
            resumoRolagem: resumoRolagem,
            cdMagia: _calcularCdMagia(),
            execucaoEfetiva: _resolucaoAtual?.conjuracao.execucao ?? magia.execucao.tipo,
            tipoArea: _tipoAreaEscolhida,
            tamanhoAreaMetros: _tamanhoAreaMetros,
            rotuloArea: ehEmArea ? _resumoAreaFormatado : 'Alvo Único',
            pontoAlvo: _pontoAlvoGrid,
          ),
        );
        if (mounted) Navigator.pop(context);
      } finally {
        if (mounted) setState(() => _executando = false);
      }
      return;
    }

    widget.stats?.registrarMagia(
      custoPm: _pmEscolhido,
      dano: _ehCura ? 0 : valorAplicado * max(1, alvos.length),
    );
    Navigator.pop(context);
    widget.cubit?.lancarMagia(
      magia: magia,
      alvo: ehEmArea ? null : (alvos.isNotEmpty ? alvos.first : null),
      alvosAfetados: (ehEmArea || alvos.length > 1) ? alvos : null,
      valorDanoOuCura: valorAplicado,
      ehCura: _ehCura,
      custoPmOverride: _pmEscolhido,
      resumoRolagem: resumoRolagem,
      resumoArea: ehEmArea ? _resumoAreaFormatado : null,
      cdMagiaOverride: _calcularCdMagia(),
      ignorarTesteResistencia: ehMetade,
      execucaoOverride: _resolucaoAtual?.conjuracao.execucao ?? magia.execucao.tipo,
    );
  }

  Future<void> _executarEfeitoBuff() async {
    if (_executando) return;
    final magia = _magiaSelecionada!;
    final alvos = _alvosEfetivosParaExecucao();
    final alvosFinais = alvos.isEmpty ? [widget.heroi] : alvos;

    if (widget.onExecutarPersonalizado != null) {
      setState(() => _executando = true);
      try {
        await widget.onExecutarPersonalizado!(
          PedidoMagiaCombate(
            magia: magia,
            modo: ModoAplicacaoMagia.efeitoStat,
            custoPm: _pmEscolhido,
            alvosIds: alvosFinais.map((a) => a.id).toList(),
            modificadores: List<ModificadorStatEfeito>.from(
              _modificadoresEfeito,
            ),
            condicao: _condicaoSelecionada,
            duracaoTipo: _duracaoTipo,
            duracaoRodadas: _duracaoRodadas,
            duracaoTag: _duracaoTagAtual,
            cdMagia: _calcularCdMagia(),
            execucaoEfetiva: _resolucaoAtual?.conjuracao.execucao ?? magia.execucao.tipo,
          ),
        );
        if (mounted) Navigator.pop(context);
      } finally {
        if (mounted) setState(() => _executando = false);
      }
      return;
    }

    final agora = DateTime.now().millisecondsSinceEpoch;
    final res = _resolucaoAtual;
    final unidade = _duracaoTipo == TipoDuracao.definida
        ? (_unidadeDuracao == UnidadeDuracao.dia
              ? UnidadeDuracao.dia
              : UnidadeDuracao.rodada)
        : UnidadeDuracao.outra;
    final rodadas = (_duracaoTipo == TipoDuracao.definida &&
            unidade == UnidadeDuracao.rodada)
        ? _duracaoRodadas
        : (unidade == UnidadeDuracao.dia ? 1 : 0);
    final resumoMods = _modificadoresEfeito.map((m) => m.rotuloCurto).join(', ');
    final descEfeito = [
      if (resumoMods.isNotEmpty) resumoMods,
      if (_condicaoSelecionada != null) 'Condição: $_condicaoSelecionada',
      if (resumoMods.isEmpty && _condicaoSelecionada == null) magia.descricao,
    ].join(' • ');

    final efeitos = <EfeitoAtivoCombate>[
      for (int i = 0; i < alvosFinais.length; i++)
        EfeitoAtivoCombate(
          id: '${magia.id}_${agora}_$i',
          nome: magia.nome,
          descricaoEfeito: descEfeito,
          combatenteId: alvosFinais[i].id,
          conjuradorId: widget.heroi.id,
          duracaoTipo: _duracaoTipo,
          unidadeDuracao: unidade,
          rodadasRestantes: rodadas,
          origem: 'Magia (${magia.nome})',
          modificadores: List<ModificadorStatEfeito>.unmodifiable(
            _modificadoresEfeito,
          ),
          conjuracaoSnapshot: res?.conjuracao,
        ),
    ];

    widget.stats?.registrarMagia(custoPm: _pmEscolhido);
    widget.cubit?.adicionarEfeitosAtivosMultiplos(
      efeitos,
      custoPm: _pmEscolhido,
      conjuradorId: widget.heroi.id,
      condicaoAplicar: _condicaoSelecionada,
      resistencia: magia.resistencia,
      cdMagia: _calcularCdMagia(),
    );
    Navigator.pop(context);
  }

  InvocacaoSpec _resolverInvocacaoEfetiva(Magia magia) {
    final res = _resolucaoAtual;
    final base = res?.conjuracao.invocacaoResolvida ??
        magia.invocacaoBase ??
        ClassificadorMagiaCombate.invocacaoPadraoParaMagia(
          magia.id,
          magia.nome,
        ) ??
        const InvocacaoSpec(
          nome: 'Criatura Conjurada',
          pvMax: 20,
          defesa: 14,
          bonusAtaque: 6,
          dano: '1d8+3',
          deslocamentoMetros: 9.0,
        );
    final nomeEditado = _nomeInvocacaoCtrl.text.trim();
    return nomeEditado.isEmpty ? base : base.copyWith(nome: nomeEditado);
  }

  Future<void> _executarInvocacao() async {
    if (_executando) return;
    final magia = _magiaSelecionada!;
    final spec = _resolverInvocacaoEfetiva(magia);

    if (widget.onExecutarPersonalizado != null) {
      setState(() => _executando = true);
      try {
        await widget.onExecutarPersonalizado!(
          PedidoMagiaCombate(
            magia: magia,
            modo: ModoAplicacaoMagia.invocacaoOuArea,
            custoPm: _pmEscolhido,
            alvosIds: const [],
            nomeInvocacao: spec.nome,
            invocacaoSpec: spec,
            pontoAlvo: _pontoAlvoGrid,
          ),
        );
        if (mounted) Navigator.pop(context);
      } finally {
        if (mounted) setState(() => _executando = false);
      }
      return;
    }

    final cubit = widget.cubit;
    if (cubit == null) return;
    final res = _resolucaoAtual;
    final posHeroi = _posicoesAtuais[widget.heroi.id] ?? const Posicao2D(1, 3);
    final ponto = _pontoAlvoGrid ??
        Posicao2D(
          (posHeroi.x + 1).clamp(0, max(0, _mapaAtual.largura - 1)),
          posHeroi.y,
        );

    final conjuracaoFinal = ConjuracaoResolvida(
      magiaId: magia.id,
      magiaNome: magia.nome,
      conjuradorId: widget.heroi.id,
      circulo: magia.circulo,
      custoPmBase: _custoBaseMagia(magia),
      custoPmTotal: _pmEscolhido,
      aprimoramentosAplicados: res?.conjuracao.aprimoramentosAplicados ?? const [],
      execucao: res?.conjuracao.execucao ?? magia.execucao.tipo,
      alcance: res?.conjuracao.alcance ?? magia.alcance.tipo,
      modoAlvo: ModoAlvoMagia.ponto,
      duracao: res?.conjuracao.duracao ?? magia.duracao.tipo,
      ehCura: false,
      modificadores: const [],
      invocacaoResolvida: spec,
      diffsVsBase: res?.conjuracao.diffsVsBase ?? const [],
    );

    final ok = cubit.conjurarEntidade(
      conjuracao: conjuracaoFinal,
      ponto: ponto,
      ajustarPontoProximoSeOcupado: true,
    );
    if (!ok) {
      cubit.lancarMagia(
        magia: magia,
        custoPmOverride: _pmEscolhido,
        resumoRolagem: 'Invocação: ${spec.nome} (PV ${spec.pvMax} • Def ${spec.defesa})',
      );
    }
    widget.stats?.registrarMagia(custoPm: _pmEscolhido);
    Navigator.pop(context);
  }

  Future<void> _executarUtilidadeLog() async {
    if (_executando) return;
    final magia = _magiaSelecionada!;
    final nota = _notaUtilCtrl.text.trim();
    final alvos = _alvosEfetivosParaExecucao();

    if (widget.onExecutarPersonalizado != null) {
      setState(() => _executando = true);
      try {
        await widget.onExecutarPersonalizado!(
          PedidoMagiaCombate(
            magia: magia,
            modo: ModoAplicacaoMagia.utilidadeLog,
            custoPm: _pmEscolhido,
            alvosIds: alvos.map((a) => a.id).toList(),
            nota: nota.isEmpty ? null : nota,
            execucaoEfetiva: _resolucaoAtual?.conjuracao.execucao ?? magia.execucao.tipo,
          ),
        );
        if (mounted) Navigator.pop(context);
      } finally {
        if (mounted) setState(() => _executando = false);
      }
      return;
    }

    widget.stats?.registrarMagia(custoPm: _pmEscolhido);
    Navigator.pop(context);
    widget.cubit?.lancarMagia(
      magia: magia,
      alvo: alvos.isNotEmpty ? alvos.first : null,
      custoPmOverride: _pmEscolhido,
      resumoRolagem: nota.isNotEmpty ? nota : null,
      execucaoOverride: _resolucaoAtual?.conjuracao.execucao ?? magia.execucao.tipo,
    );
  }

  // ==================== BUILD PRINCIPAL ====================

  @override
  Widget build(BuildContext context) {
    final magias = _obterMagiasDoHeroi();

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.55,
      maxChildSize: 0.96,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // Cabeçalho fixo compacto
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 8),
              child: Row(
                children: [
                  if (_magiaSelecionada != null)
                    IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white70),
                      tooltip: 'Voltar para a Lista de Magias',
                      onPressed: () {
                        widget.cubit?.limparPreviewMagia();
                        setState(() {
                          _magiaSelecionada = null;
                          _previewAtual = null;
                        });
                      },
                    )
                  else
                    const Icon(
                      Icons.auto_awesome,
                      color: Color(0xFF818CF8),
                      size: 20,
                    ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _magiaSelecionada?.nome ?? widget.tituloSheet,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          _magiaSelecionada != null
                              ? '${_magiaSelecionada!.circulo}º Círculo • ${FichaTokens.formatarEscolaMagia(_magiaSelecionada!.escola)} • CD ${_calcularCdMagia()}'
                              : 'PM disponível: ${widget.heroi.pmAtual}/${widget.heroi.pmMax} • CD ${_calcularCdMagia()}',
                          style: const TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 11.5,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E3A8A).withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: const Color(0xFF60A5FA).withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      '${widget.heroi.pmAtual} PM',
                      style: const TextStyle(
                        color: Color(0xFF93C5FD),
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white54),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(color: Colors.white12, height: 1),

            // Conteúdo rolável
            Expanded(
              child: _magiaSelecionada == null
                  ? _buildListaMagias(magias, scrollController)
                  : _buildDetalheMagia(scrollController),
            ),

            // CTA fixo inferior quando uma magia está selecionada
            if (_magiaSelecionada != null) _buildBarraCtaFixa(),
          ],
        );
      },
    );
  }

  // ==================== LISTA DE MAGIAS ====================

  Widget _buildListaMagias(
    List<Magia> magias,
    ScrollController scrollController,
  ) {
    final filtro = _buscaCtrl.text.trim().toLowerCase();
    final filtradas = filtro.isEmpty
        ? magias
        : magias
              .where(
                (m) =>
                    m.nome.toLowerCase().contains(filtro) ||
                    m.escola.toLowerCase().contains(filtro),
              )
              .toList();

    if (magias.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Nenhuma magia conhecida cadastrada na ficha deste herói.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white54, fontSize: 14),
          ),
        ),
      );
    }

    return Column(
      children: [
        if (magias.length > 5)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: TextField(
              controller: _buscaCtrl,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Filtrar magia por nome ou escola...',
                hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                prefixIcon: const Icon(
                  Icons.search,
                  color: Colors.white38,
                  size: 18,
                ),
                filled: true,
                fillColor: const Color(0xFF1E293B),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        Expanded(
          child: ListView.separated(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
            itemCount: filtradas.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final m = filtradas[index];
              final custo = _custoBaseMagia(m);
              final podePagar = widget.heroi.pmAtual >= custo;
              final sug = ClassificadorMagiaCombate.analisar(m);
              final tagModo = switch (sug.modoInicial) {
                ModoAplicacaoMagia.danoOuCura =>
                  sug.ehCura ? 'Cura' : 'Dano',
                ModoAplicacaoMagia.efeitoStat => 'Buff/Efeito',
                ModoAplicacaoMagia.invocacaoOuArea => 'Invocação',
                ModoAplicacaoMagia.utilidadeLog => 'Utilidade',
              };
              final corTag = switch (sug.modoInicial) {
                ModoAplicacaoMagia.danoOuCura =>
                  sug.ehCura ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                ModoAplicacaoMagia.efeitoStat => const Color(0xFFA855F7),
                ModoAplicacaoMagia.invocacaoOuArea => const Color(0xFF38BDF8),
                ModoAplicacaoMagia.utilidadeLog => const Color(0xFF94A3B8),
              };

              return Material(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _selecionarMagia(m),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 17,
                          backgroundColor: const Color(0xFF4338CA),
                          child: Text(
                            '${m.circulo}º',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                m.nome,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${FichaTokens.formatarEscolaMagia(m.escola)} • ${FichaTokens.formatarAlcanceMagia(m.alcance.tipo)} • ${m.duracao.tipo}',
                                style: const TextStyle(
                                  color: Color(0xFF94A3B8),
                                  fontSize: 11.5,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: corTag.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                tagModo,
                                style: TextStyle(
                                  color: corTag,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '$custo PM',
                              style: TextStyle(
                                color: podePagar
                                    ? const Color(0xFF93C5FD)
                                    : const Color(0xFFF87171),
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ==================== DETALHE & APLICAÇÃO GENÉRICA ====================

  Widget _buildDetalheMagia(ScrollController scrollController) {
    final magia = _magiaSelecionada!;
    final res = _resolucaoAtual;
    final ehPessoalSemArea =
        magia.alcance.tipo.toLowerCase().contains('pessoal') &&
        _tipoAreaEscolhida == null;

    return SingleChildScrollView(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Metadados compactos
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _metaPill('Execução', FichaTokens.formatarExecucaoMagia(magia.execucao.tipo)),
              _metaPill('Alcance', FichaTokens.formatarAlcanceMagia(magia.alcance.tipo)),
              _metaPill('Duração', magia.duracao.tipo),
              if (magia.resistencia != null &&
                  magia.resistencia!.resultadoSucesso != 'nenhuma')
                _metaPill(
                  'Resistência',
                  '${magia.resistencia!.tipoTeste ?? "Teste"} (${magia.resistencia!.resultadoSucesso})',
                ),
            ],
          ),
          const SizedBox(height: 10),

          // 2. Regras, Descrição e Aprimoramentos
          _buildCardRegrasEAprimoramentos(magia, res),
          const SizedBox(height: 12),

          // 3. Custo em PM (compacto, sempre acessível)
          _buildBarraCustoPm(magia),
          const SizedBox(height: 12),

          // 4. Alvo / Área (inteligente: não polui quando é magia Pessoal!)
          _buildSecaoAlvoEArea(magia, ehPessoalSemArea),
          const SizedBox(height: 14),

          // 5. Seletor de Modo de Aplicação (4 abas limpas)
          _buildSeletorModoAplicacao(),
          const SizedBox(height: 12),

          // 6. Painel específico do modo escolhido
          switch (_modoAtivo) {
            ModoAplicacaoMagia.efeitoStat => _buildPainelEfeitoBuff(),
            ModoAplicacaoMagia.danoOuCura => _buildPainelDanoOuCura(),
            ModoAplicacaoMagia.invocacaoOuArea => _buildPainelInvocacao(),
            ModoAplicacaoMagia.utilidadeLog => _buildPainelUtilidade(),
          },
        ],
      ),
    );
  }

  Widget _metaPill(String label, String valor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white12),
      ),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(fontSize: 11.5),
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(color: Color(0xFF94A3B8)),
            ),
            TextSpan(
              text: valor,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCardRegrasEAprimoramentos(
    Magia magia,
    ResultadoResolucaoMagia? res,
  ) {
    final descLonga = magia.descricao.length > 260;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            magia.descricao,
            maxLines: (_descricaoExpandida || !descLonga) ? null : 5,
            overflow: (_descricaoExpandida || !descLonga)
                ? TextOverflow.visible
                : TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFFE2E8F0),
              fontSize: 13,
              height: 1.42,
            ),
          ),
          if (descLonga)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  minimumSize: const Size(0, 28),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () =>
                    setState(() => _descricaoExpandida = !_descricaoExpandida),
                child: Text(
                  _descricaoExpandida ? 'Mostrar menos' : 'Ler descrição completa',
                  style: const TextStyle(
                    color: Color(0xFF818CF8),
                    fontSize: 12,
                  ),
                ),
              ),
            ),
          if (_aprimoramentosComPoderes(magia).isNotEmpty) ...[
            const Divider(color: Colors.white12, height: 18),
            const Text(
              'Aprimoramentos:',
              style: TextStyle(
                color: Color(0xFFFBBF24),
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            ..._aprimoramentosComPoderes(magia).map((ap) {
              final qtd = _aprimoramentosSelecionados[ap.id] ?? 0;
              final prefixo = ap.isTruque
                  ? 'Truque (0 PM)'
                  : '+${ap.custoAdicionalPM} PM';
              final motivoBloqueio = res?.bloqueiosPorAprimoramento[ap.id];
              final bloqueadoPorLimite =
                  motivoBloqueio != null && motivoBloqueio.contains('limite de');
              final bloqueioRigido = motivoBloqueio != null && !bloqueadoPorLimite;
              final semPmNaReserva =
                  !ap.isTruque &&
                  (_pmEscolhido + ap.custoAdicionalPM) > widget.heroi.pmAtual;
              final podeAdicionar = !bloqueioRigido &&
                  !semPmNaReserva &&
                  (ap.maxAplicacoes == null || qtd < ap.maxAplicacoes!);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            '$prefixo: ${ap.descricao}',
                            style: TextStyle(
                              color: qtd > 0
                                  ? Colors.white
                                  : (podeAdicionar
                                        ? const Color(0xFFCBD5E1)
                                        : Colors.white38),
                              fontSize: 12,
                              height: 1.35,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _miniIconBtn(
                              key: Key('apr_rem_${ap.id}'),
                              icon: Icons.remove_circle_outline,
                              onTap: qtd > 0
                                  ? () => _alterarAprimoramento(ap, -1)
                                  : null,
                            ),
                            SizedBox(
                              width: 22,
                              child: Text(
                                '$qtd',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: qtd > 0
                                      ? const Color(0xFFFBBF24)
                                      : Colors.white54,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            _miniIconBtn(
                              key: Key('apr_add_${ap.id}'),
                              icon: Icons.add_circle_outline,
                              onTap: podeAdicionar
                                  ? () => _alterarAprimoramento(ap, 1)
                                  : null,
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (motivoBloqueio != null && qtd == 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          bloqueadoPorLimite
                              ? '⚠️ $motivoBloqueio (liberado no modo honestidade)'
                              : motivoBloqueio,
                          style: TextStyle(
                            color: bloqueadoPorLimite
                                ? const Color(0xFFFBBF24)
                                : const Color(0xFFF87171),
                            fontSize: 10.5,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }),
          ],
          if (res != null && res.conjuracao.diffsVsBase.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              key: const Key('card_previa_conjuracao_magia'),
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.45),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: res.conjuracao.diffsVsBase
                    .map(
                      (d) => Text(
                        d.textoFormatado,
                        style: const TextStyle(
                          color: Color(0xFFA5B4FC),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBarraCustoPm(Magia magia) {
    final insuficiente = _pmEscolhido > widget.heroi.pmAtual;
    final excedeLimite = _pmEscolhido > _limitePmPorMagia;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: (insuficiente || excedeLimite)
              ? const Color(0xFFEF4444)
              : const Color(0xFF3B82F6).withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.bolt, color: Color(0xFFFBBF24), size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Custo em PM',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  insuficiente
                      ? 'PM insuficiente (disponível: ${widget.heroi.pmAtual} PM)'
                      : excedeLimite
                          ? '⚠️ Acima do limite padrão T20 ($_limitePmPorMagia PM/magia) — permitido se tiver poder/item/regra da mesa'
                          : 'Base: ${_custoBaseMagia(magia)} PM • Limite T20: $_limitePmPorMagia PM • Disp: ${widget.heroi.pmAtual} PM',
                  style: TextStyle(
                    color: insuficiente
                        ? const Color(0xFFF87171)
                        : excedeLimite
                            ? const Color(0xFFFBBF24)
                            : const Color(0xFF94A3B8),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          _miniIconBtn(
            key: const Key('btn_diminuir_pm_magia'),
            icon: Icons.remove_circle_outline,
            onTap: _pmEscolhido > 0
                ? () => setState(() => _pmEscolhido--)
                : null,
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '$_pmEscolhido PM',
              style: const TextStyle(
                color: Color(0xFF93C5FD),
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          _miniIconBtn(
            key: const Key('btn_aumentar_pm_magia'),
            icon: Icons.add_circle_outline,
            onTap: () => setState(() => _pmEscolhido++),
          ),
        ],
      ),
    );
  }

  Widget _buildSecaoAlvoEArea(Magia magia, bool ehPessoalSemArea) {
    // Se a magia é Pessoal (ex: Armadura Arcana) e sem área, mostra um pill limpo em vez do grid!
    if (ehPessoalSemArea && !_mostrarSeletorAlvoPessoal) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: const Color(0xFF6366F1).withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          children: [
            const Icon(Icons.person_pin, color: Color(0xFF818CF8), size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Alvo: ${widget.heroi.nome} (Pessoal)',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                minimumSize: const Size(0, 28),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () =>
                  setState(() => _mostrarSeletorAlvoPessoal = true),
              child: const Text(
                'Alterar alvo/área',
                style: TextStyle(color: Color(0xFF93C5FD), fontSize: 11.5),
              ),
            ),
          ],
        ),
      );
    }

    final combatentesVivos = widget.todos.where((c) => !c.estaMorto).toList();
    final temGrid = widget.cubit != null;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.gps_fixed, color: Color(0xFF38BDF8), size: 16),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Alvos & Área',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (temGrid)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: Icon(
                    _mostrarAreaGrid ? Icons.grid_off : Icons.grid_on,
                    size: 14,
                    color: const Color(0xFFF59E0B),
                  ),
                  label: Text(
                    _mostrarAreaGrid ? 'Ocultar Área' : _resumoAreaFormatado,
                    style: const TextStyle(
                      color: Color(0xFFF59E0B),
                      fontSize: 11.5,
                    ),
                  ),
                  onPressed: () =>
                      setState(() => _mostrarAreaGrid = !_mostrarAreaGrid),
                ),
            ],
          ),
          const SizedBox(height: 8),

          // Chips de seleção de alvo respeitando Alcance da magia (ex: Toque 1,5m, Curto 9m, Médio 30m)
          if (_tipoAreaEscolhida == null)
            Builder(
              builder: (context) {
                final alcanceAtual =
                    _resolucaoAtual?.conjuracao.alcance ?? magia.alcance.tipo;
                final alcanceMax = SeletorAlvoMagiaService.alcanceMetros(
                  alcanceAtual,
                );
                final posHeroi = _posicoesAtuais[widget.heroi.id];
                return Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: combatentesVivos.map((c) {
                    final ehProprio = c.id == widget.heroi.id;
                    final posC = _posicoesAtuais[c.id];
                    final dist = (!ehProprio && posHeroi != null && posC != null)
                        ? posHeroi.distanciaMetrosAreas(
                            posC,
                            tamanhoEsta: widget.heroi.tamanhoQuadrados,
                            tamanhoOutra: c.tamanhoQuadrados,
                          )
                        : 0.0;
                    final foraAlcance =
                        !ehProprio &&
                        alcanceMax.isFinite &&
                        posHeroi != null &&
                        posC != null &&
                        dist > alcanceMax + 0.001;
                    final selecionado =
                        _alvosSelecionadosIds.contains(c.id) && !foraAlcance;
                    final ehAliado = c.time == widget.heroi.time;
                    final cor = ehProprio
                        ? const Color(0xFF6366F1)
                        : (ehAliado
                              ? const Color(0xFF10B981)
                              : const Color(0xFFEF4444));
                    final distTxt = (!ehProprio && posHeroi != null && posC != null)
                        ? ' (${_formatarMetros(dist)}${foraAlcance ? " • fora" : ""})'
                        : '';
                    final rotulo = ehProprio
                        ? '${c.nome} (Você)'
                        : '${c.nome}$distTxt';
                    return FilterChip(
                      key: Key('chip_alvo_magia_${c.id}'),
                      label: Text(
                        rotulo,
                        style: TextStyle(
                          color: foraAlcance
                              ? Colors.white30
                              : (selecionado
                                    ? Colors.white
                                    : const Color(0xFFCBD5E1)),
                          fontSize: 12,
                          fontWeight: selecionado
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                      selected: selecionado,
                      selectedColor: cor.withValues(alpha: 0.75),
                      backgroundColor: const Color(0xFF0F172A),
                      disabledColor: const Color(0xFF0F172A),
                      checkmarkColor: Colors.white,
                      side: BorderSide(
                        color: foraAlcance
                            ? Colors.white10
                            : (selecionado ? cor : Colors.white24),
                      ),
                      visualDensity: VisualDensity.compact,
                      onSelected: foraAlcance
                          ? null
                          : (v) {
                              setState(() {
                                if (v) {
                                  _alvosSelecionadosIds.add(c.id);
                                } else if (_alvosSelecionadosIds.length > 1) {
                                  _alvosSelecionadosIds.remove(c.id);
                                }
                              });
                            },
                    );
                  }).toList(),
                );
              },
            ),

          // Seção de Área de Efeito & Mini Grid (apenas quando ativado/detectado)
          if (_mostrarAreaGrid && temGrid) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Formato da Área:',
                  style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
                ),
                Text(
                  _resumoAreaFormatado,
                  style: const TextStyle(
                    color: Color(0xFF38BDF8),
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _chipFormaArea(null, 'Alvo Único'),
                _chipFormaArea(TipoArea.cone, 'Cone'),
                _chipFormaArea(TipoArea.esfera, 'Esfera'),
                _chipFormaArea(TipoArea.cilindro, 'Cilindro'),
                _chipFormaArea(TipoArea.cubo, 'Cubo / Quadrado'),
                _chipFormaArea(TipoArea.linha, 'Linha'),
              ],
            ),
            if (_tipoAreaEscolhida != null) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: ArenaMagiaSheet.tamanhosAreaMetrosSuportados.map((m) {
                  final sel = (_tamanhoAreaMetros - m).abs() < 0.01;
                  final mKey = m == m.roundToDouble()
                      ? '${m.round()}m'
                      : '${m.toStringAsFixed(1)}m';
                  return ChoiceChip(
                    key: Key('chip_tamanho_area_$mKey'),
                    label: Text(
                      _formatarMetros(m),
                      style: TextStyle(
                        color: sel ? Colors.white : const Color(0xFFCBD5E1),
                        fontSize: 11.5,
                      ),
                    ),
                    selected: sel,
                    selectedColor: const Color(0xFF4338CA),
                    backgroundColor: const Color(0xFF0F172A),
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) {
                      setState(() {
                        _tamanhoAreaMetros = m;
                        _recalcularESincronizarPreview();
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              _buildMiniGridPreview(),
            ],
          ],
        ],
      ),
    );
  }

  Widget _chipFormaArea(TipoArea? tipo, String label) {
    final sel = _tipoAreaEscolhida == tipo;
    return ChoiceChip(
      key: tipo != null ? Key('chip_forma_area_${tipo.name}') : null,
      label: Text(
        label,
        style: TextStyle(
          color: sel ? Colors.white : const Color(0xFFCBD5E1),
          fontSize: 11.5,
        ),
      ),
      selected: sel,
      selectedColor: const Color(0xFFD97706),
      backgroundColor: const Color(0xFF0F172A),
      visualDensity: VisualDensity.compact,
      onSelected: (_) {
        setState(() {
          _tipoAreaEscolhida = tipo;
          _recalcularESincronizarPreview();
        });
      },
    );
  }

  Widget _buildMiniGridPreview() {
    final mapa = _mapaAtual;
    final preview = _previewAtual;
    final posicoes = _posicoesAtuais;
    final alvosAfetados = preview?.alvosAfetados ?? const <Combatente>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final cell = (constraints.maxWidth / max(1, mapa.largura)).clamp(
              18.0,
              32.0,
            );
            final larguraPx = cell * mapa.largura;
            final alturaPx = cell * mapa.altura;
            return Center(
              child: GestureDetector(
                key: const Key('mini_grid_magia_preview'),
                onTapDown: (details) {
                  final gx = (details.localPosition.dx / cell)
                      .floor()
                      .clamp(0, mapa.largura - 1);
                  final gy = (details.localPosition.dy / cell)
                      .floor()
                      .clamp(0, mapa.altura - 1);
                  final vx = (details.localPosition.dx / cell)
                      .round()
                      .clamp(1, max(1, mapa.largura - 1))
                      .toInt();
                  final vy = (details.localPosition.dy / cell)
                      .round()
                      .clamp(1, max(1, mapa.altura - 1))
                      .toInt();
                  setState(() {
                    _pontoAlvoGrid = Posicao2D(gx, gy);
                    _verticeAlvoGrid = VerticeGrid(vx, vy);
                    _recalcularESincronizarPreview();
                  });
                },
                child: Container(
                  width: larguraPx,
                  height: alturaPx,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    border: Border.all(color: Colors.white24),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Stack(
                    children: [
                      for (int y = 0; y < mapa.altura; y++)
                        for (int x = 0; x < mapa.largura; x++)
                          Positioned(
                            left: x * cell,
                            top: y * cell,
                            width: cell,
                            height: cell,
                            child: Container(
                              decoration: BoxDecoration(
                                color: _corCelulaPreview(
                                  Posicao2D(x, y),
                                  mapa,
                                  preview,
                                ),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.08),
                                  width: 0.5,
                                ),
                              ),
                            ),
                          ),
                      for (final c in widget.todos)
                        if (posicoes[c.id] != null && !c.estaMorto)
                          Positioned(
                            left: posicoes[c.id]!.x * cell + 2,
                            top: posicoes[c.id]!.y * cell + 2,
                            width: cell - 4,
                            height: cell - 4,
                            child: Container(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: c.time == widget.heroi.time
                                    ? const Color(0xFF2563EB)
                                    : const Color(0xFFDC2626),
                                border: Border.all(
                                  color: Colors.white,
                                  width: 1.2,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                c.nome.isNotEmpty ? c.nome[0].toUpperCase() : '?',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: cell * 0.42,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 6),
        Text(
          alvosAfetados.isEmpty
              ? '${preview?.celulasArea.length ?? 0} quadrado(s) afetados • Toque na grade para mirar'
              : 'Atingidos (${alvosAfetados.length}): ${alvosAfetados.map((a) => a.nome).join(', ')}',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 11.5),
        ),
      ],
    );
  }

  Color _corCelulaPreview(
    Posicao2D pos,
    GridMapa mapa,
    PreviewMagiaCombate? preview,
  ) {
    if (mapa.obterTerreno(pos) == TipoTerreno.obstaculo) {
      return Colors.black87;
    }
    if (preview?.celulasArea.contains(pos) ?? false) {
      return const Color(0xFFF59E0B).withValues(alpha: 0.5);
    }
    if (preview?.celulasAlcance.contains(pos) ?? false) {
      return const Color(0xFF3B82F6).withValues(alpha: 0.14);
    }
    return Colors.transparent;
  }

  // ==================== SELETOR DE MODO (4 ABAS) ====================

  Widget _buildSeletorModoAplicacao() {
    Widget aba(ModoAplicacaoMagia modo, IconData icone, String label, Color cor) {
      final ativo = _modoAtivo == modo;
      return Expanded(
        child: GestureDetector(
          key: Key('tab_modo_magia_${modo.name}'),
          onTap: () => setState(() => _modoAtivo = modo),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
            decoration: BoxDecoration(
              color: ativo ? cor.withValues(alpha: 0.22) : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: ativo ? cor : Colors.transparent,
                width: 1.2,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icone, size: 17, color: ativo ? cor : Colors.white54),
                const SizedBox(height: 3),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: ativo ? Colors.white : Colors.white60,
                    fontSize: 11,
                    fontWeight: ativo ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        children: [
          aba(
            ModoAplicacaoMagia.efeitoStat,
            Icons.shield_outlined,
            'Buff/Efeito',
            const Color(0xFFA855F7),
          ),
          aba(
            ModoAplicacaoMagia.danoOuCura,
            Icons.casino_outlined,
            'Dano/Cura',
            const Color(0xFFEF4444),
          ),
          aba(
            ModoAplicacaoMagia.invocacaoOuArea,
            Icons.pets_outlined,
            'Invocar',
            const Color(0xFF38BDF8),
          ),
          aba(
            ModoAplicacaoMagia.utilidadeLog,
            Icons.auto_fix_high,
            'Só PM',
            const Color(0xFF10B981),
          ),
        ],
      ),
    );
  }

  // ==================== MODO 1: BUFF / DEBUFF / CONDIÇÃO ====================

  Widget _buildPainelEfeitoBuff() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFA855F7).withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Modificadores de Estatísticas (Buff / Debuff)',
            style: TextStyle(
              color: Color(0xFFD8B4FE),
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),

          // Modificadores já adicionados com stepper +/-
          if (_modificadoresEfeito.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                'Adicione abaixo qualquer bônus ou penalidade (ex: +4 Defesa, +2 Carisma, +2 Fortitude, -2 Ataque).',
                style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
              ),
            )
          else
            ..._modificadoresEfeito.map((mod) {
              final corValor = mod.valor >= 0
                  ? const Color(0xFF34D399)
                  : const Color(0xFFF87171);
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _rotuloStatCompleto(mod.alvo),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    _miniIconBtn(
                      key: Key('btn_mod_dec_${mod.alvo.name}'),
                      icon: Icons.remove_circle_outline,
                      onTap: () => _adicionarOuIncrementarStat(mod.alvo, -1),
                    ),
                    SizedBox(
                      width: 44,
                      child: Text(
                        mod.valor > 0 ? '+${mod.valor}' : '${mod.valor}',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: corValor,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    _miniIconBtn(
                      key: Key('btn_mod_inc_${mod.alvo.name}'),
                      icon: Icons.add_circle_outline,
                      onTap: () => _adicionarOuIncrementarStat(mod.alvo, 1),
                    ),
                    _miniIconBtn(
                      icon: Icons.close,
                      onTap: () => setState(
                        () => _modificadoresEfeito.removeWhere(
                          (m) => m.alvo == mod.alvo,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),

          // Linha para adicionar qualquer stat
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<AlvoStatEfeito>(
                  key: const Key('dropdown_stat_efeito_magia'),
                  initialValue: _statNovoSelecionado,
                  dropdownColor: const Color(0xFF0F172A),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: const Color(0xFF0F172A),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  items: _statsOrdenados
                      .map(
                        (s) => DropdownMenuItem(
                          value: s,
                          child: Text(_rotuloStatCompleto(s)),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _statNovoSelecionado = v);
                  },
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                key: const Key('btn_add_stat_positivo_magia'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF065F46),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(44, 36),
                ),
                onPressed: () =>
                    _adicionarOuIncrementarStat(_statNovoSelecionado, 1),
                child: const Text('+1'),
              ),
              const SizedBox(width: 6),
              FilledButton.tonal(
                key: const Key('btn_add_stat_negativo_magia'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF7F1D1D),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(44, 36),
                ),
                onPressed: () =>
                    _adicionarOuIncrementarStat(_statNovoSelecionado, -1),
                child: const Text('-1'),
              ),
            ],
          ),

          const Divider(color: Colors.white12, height: 20),

          // Condição opcional
          Row(
            children: [
              const Text(
                'Condição (opcional):',
                style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String?>(
                  key: const Key('dropdown_condicao_magia'),
                  initialValue: _condicaoSelecionada,
                  dropdownColor: const Color(0xFF0F172A),
                  style: const TextStyle(color: Colors.white, fontSize: 12.5),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: const Color(0xFF0F172A),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Nenhuma'),
                    ),
                    ...ClassificadorMagiaCombate.condicoesComunsT20.map(
                      (c) => DropdownMenuItem<String?>(
                        value: c,
                        child: Text(c),
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => _condicaoSelecionada = v),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Duração explícita (Cena, Dia, Sustentada, X rodadas — sem precisar chutar turnos!)
          const Text(
            'Duração:',
            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _chipDuracaoOpcao(
                selecionado: _duracaoTipo == TipoDuracao.cena,
                label: 'Cena',
                onTap: () => setState(() {
                  _duracaoTipo = TipoDuracao.cena;
                  _unidadeDuracao = UnidadeDuracao.outra;
                }),
              ),
              _chipDuracaoOpcao(
                selecionado: _duracaoTipo == TipoDuracao.definida &&
                    _unidadeDuracao == UnidadeDuracao.dia,
                label: 'Dia',
                onTap: () => setState(() {
                  _duracaoTipo = TipoDuracao.definida;
                  _unidadeDuracao = UnidadeDuracao.dia;
                }),
              ),
              _chipDuracaoOpcao(
                selecionado: _duracaoTipo == TipoDuracao.sustentada,
                label: 'Sustentada',
                onTap: () => setState(() {
                  _duracaoTipo = TipoDuracao.sustentada;
                  _unidadeDuracao = UnidadeDuracao.outra;
                }),
              ),
              _chipDuracaoOpcao(
                selecionado: _duracaoTipo == TipoDuracao.definida &&
                    _unidadeDuracao != UnidadeDuracao.dia,
                label: 'X Rodadas',
                onTap: () => setState(() {
                  _duracaoTipo = TipoDuracao.definida;
                  _unidadeDuracao = UnidadeDuracao.rodada;
                }),
              ),
            ],
          ),
          if (_duracaoTipo == TipoDuracao.definida &&
              _unidadeDuracao != UnidadeDuracao.dia) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Text(
                  'Rodadas:',
                  style: TextStyle(color: Colors.white70, fontSize: 12.5),
                ),
                const SizedBox(width: 8),
                _miniIconBtn(
                  icon: Icons.remove_circle_outline,
                  onTap: _duracaoRodadas > 1
                      ? () => setState(() => _duracaoRodadas--)
                      : null,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    '$_duracaoRodadas r',
                    style: const TextStyle(
                      color: Color(0xFF38BDF8),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                _miniIconBtn(
                  icon: Icons.add_circle_outline,
                  onTap: () => setState(() => _duracaoRodadas++),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _chipDuracaoOpcao({
    required bool selecionado,
    required String label,
    required VoidCallback onTap,
  }) {
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          color: selecionado ? Colors.white : const Color(0xFFCBD5E1),
          fontSize: 11.5,
        ),
      ),
      selected: selecionado,
      selectedColor: const Color(0xFF7E22CE),
      backgroundColor: const Color(0xFF0F172A),
      visualDensity: VisualDensity.compact,
      onSelected: (_) => onTap(),
    );
  }

  // ==================== MODO 2: DANO / CURA (PV) ====================

  Widget _buildPainelDanoOuCura() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: (_ehCura ? const Color(0xFF10B981) : const Color(0xFFEF4444))
              .withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Toggle Dano vs Cura (PV) + Preview da fórmula
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      key: const Key('chip_modo_dano_magia'),
                      label: const Text('💥 Dano', style: TextStyle(fontSize: 12)),
                      selected: !_ehCura,
                      selectedColor: const Color(0xFFB91C1C),
                      backgroundColor: const Color(0xFF0F172A),
                      labelStyle: const TextStyle(color: Colors.white),
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => setState(() => _ehCura = false),
                    ),
                    ChoiceChip(
                      key: const Key('chip_modo_cura_magia'),
                      label: const Text(
                        '💚 Cura (PV)',
                        style: TextStyle(fontSize: 12),
                      ),
                      selected: _ehCura,
                      selectedColor: const Color(0xFF047857),
                      backgroundColor: const Color(0xFF0F172A),
                      labelStyle: const TextStyle(color: Colors.white),
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => setState(() => _ehCura = true),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    '🎲 $_expressaoDadosFormatada',
                    style: const TextStyle(
                      color: Color(0xFF93C5FD),
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Tipo de Dado
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: ArenaMagiaSheet.tiposDadosSuportados.map((faces) {
              final sel = _tipoDado == faces;
              return ChoiceChip(
                key: Key('chip_dado_d$faces'),
                label: Text(
                  'd$faces',
                  style: TextStyle(
                    color: sel ? Colors.white : const Color(0xFFCBD5E1),
                    fontSize: 12,
                  ),
                ),
                selected: sel,
                selectedColor: const Color(0xFF4338CA),
                backgroundColor: const Color(0xFF0F172A),
                visualDensity: VisualDensity.compact,
                onSelected: (_) => setState(() => _tipoDado = faces),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),

          // Quantidade de dados e Modificador lado a lado
          Row(
            children: [
              Expanded(
                child: _buildStepperCard(
                  label: 'Dados',
                  valorTexto: '$_qtdDados',
                  decKey: const Key('btn_diminuir_qtd_dados_magia'),
                  incKey: const Key('btn_aumentar_qtd_dados_magia'),
                  onDec: _qtdDados > 1
                      ? () => setState(() => _qtdDados--)
                      : null,
                  onInc: _qtdDados < 30
                      ? () => setState(() => _qtdDados++)
                      : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildStepperCard(
                  label: 'Modificador',
                  valorTexto: _modificadorDano >= 0
                      ? '+$_modificadorDano'
                      : '$_modificadorDano',
                  decKey: const Key('btn_diminuir_mod_dano_magia'),
                  incKey: const Key('btn_aumentar_mod_dano_magia'),
                  onDec: _modificadorDano > -50
                      ? () => setState(() => _modificadorDano--)
                      : null,
                  onInc: _modificadorDano < 99
                      ? () => setState(() => _modificadorDano++)
                      : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStepperCard({
    required String label,
    required String valorTexto,
    required Key decKey,
    required Key incKey,
    required VoidCallback? onDec,
    required VoidCallback? onInc,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _miniIconBtn(
                key: decKey,
                icon: Icons.remove_circle_outline,
                onTap: onDec,
              ),
              Flexible(
                child: Text(
                  valorTexto,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              _miniIconBtn(
                key: incKey,
                icon: Icons.add_circle_outline,
                onTap: onInc,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==================== MODO 3: INVOCAÇÃO ====================

  Widget _buildPainelInvocacao() {
    final spec = _resolverInvocacaoEfetiva(_magiaSelecionada!);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF38BDF8).withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Invocar Criatura / Entidade Aliada',
            style: TextStyle(
              color: Color(0xFF7DD3FC),
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _metaPill('PV', '${spec.pvMax}'),
              _metaPill('Defesa', spec.defesa == 0 ? '0 (auto)' : '${spec.defesa}'),
              _metaPill('Desl.', _formatarMetros(spec.deslocamentoMetros)),
              if (spec.dano != '0') _metaPill('Ataque', '+${spec.bonusAtaque} (${spec.dano})'),
              _metaPill('Espaço', '${spec.tamanhoQuadrados}x${spec.tamanhoQuadrados}q'),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('campo_nome_invocacao_magia'),
            controller: _nomeInvocacaoCtrl,
            style: const TextStyle(color: Colors.white, fontSize: 13.5),
            decoration: InputDecoration(
              labelText: 'Nome do token invocado no mapa',
              labelStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
              filled: true,
              fillColor: const Color(0xFF0F172A),
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==================== MODO 4: UTILIDADE / SÓ PM ====================

  Widget _buildPainelUtilidade() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF10B981).withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Utilidade / Efeito Narrativo (Só PM + Log)',
            style: TextStyle(
              color: Color(0xFF6EE7B7),
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Ideal para magias sem rolagem de dano nem bônus numérico direto (ex: Invisibilidade, Voo, Dissipar Magia, Teletransporte). Gasta PM e registra no log.',
            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('campo_nota_utilidade_magia'),
            controller: _notaUtilCtrl,
            style: const TextStyle(color: Colors.white, fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Nota opcional para o log (ex: alvo invisível por 1 cena)',
              hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
              filled: true,
              fillColor: const Color(0xFF0F172A),
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==================== BARRA CTA FIXA INFERIOR ====================

  Widget _buildBarraCtaFixa() {
    final podePagar = widget.heroi.pmAtual >= _pmEscolhido && !_executando;

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: const BoxDecoration(
          color: Color(0xFF1E293B),
          border: Border(top: BorderSide(color: Colors.white12)),
        ),
        child: switch (_modoAtivo) {
          ModoAplicacaoMagia.efeitoStat => SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('btn_ativar_efeito_magia'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF7E22CE),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
              icon: const Icon(Icons.auto_awesome, size: 18),
              label: Text(
                'Aplicar Efeito ($_pmEscolhido PM)',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              onPressed: podePagar ? _executarEfeitoBuff : null,
            ),
          ),
          ModoAplicacaoMagia.danoOuCura => Row(
            children: [
              Expanded(
                flex: 3,
                child: FilledButton.icon(
                  key: const Key('btn_rolar_magia_total'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _ehCura
                        ? const Color(0xFF059669)
                        : const Color(0xFF4338CA),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  icon: Icon(
                    _ehCura ? Icons.favorite : Icons.bolt,
                    size: 18,
                  ),
                  label: Text(
                    _ehCura
                        ? 'Curar ($_pmEscolhido PM)'
                        : 'Lançar Magia ($_pmEscolhido PM)',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  onPressed: podePagar
                      ? () => _executarDanoOuCura(ehMetade: false)
                      : null,
                ),
              ),
              if (!_ehCura) ...[
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: OutlinedButton(
                    key: const Key('btn_rolar_magia_metade'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFFBBF24),
                      side: const BorderSide(color: Color(0xFFF59E0B)),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    onPressed: podePagar
                        ? () => _executarDanoOuCura(ehMetade: true)
                        : null,
                    child: Text(
                      'Metade ($_pmEscolhido PM)',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ],
          ),
          ModoAplicacaoMagia.invocacaoOuArea => SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('btn_conjurar_invocacao_magia'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
              icon: const Icon(Icons.pets, size: 18),
              label: Text(
                'Conjurar no Mapa ($_pmEscolhido PM)',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              onPressed: podePagar ? _executarInvocacao : null,
            ),
          ),
          ModoAplicacaoMagia.utilidadeLog => SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('btn_lancar_utilidade_magia'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF059669),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
              icon: const Icon(Icons.check_circle_outline, size: 18),
              label: Text(
                'Lançar Magia ($_pmEscolhido PM)',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              onPressed: podePagar ? _executarUtilidadeLog : null,
            ),
          ),
        },
      ),
    );
  }

  Widget _miniIconBtn({
    Key? key,
    required IconData icon,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      key: key,
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Icon(
          icon,
          size: 20,
          color: onTap != null ? Colors.white70 : Colors.white24,
        ),
      ),
    );
  }
}
