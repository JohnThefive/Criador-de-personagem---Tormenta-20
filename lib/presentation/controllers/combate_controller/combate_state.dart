import 'package:equatable/equatable.dart';
import '../../../domain/entities/combate/area_persistente_combate.dart';
import '../../../domain/entities/combate/combatente.dart';
import '../../../domain/entities/combate/efeito_ativo_combate.dart';
import '../../../domain/entities/combate/grid_tatico.dart';
import '../../../domain/entities/combate/resultado_ataque.dart';
import '../../../domain/entities/habilidades/modelos_habilidade_duracao.dart';
import '../../../domain/services/combate_services/combate_engine.dart';
import '../../../domain/services/combate_services/motor_reacao_service.dart';

/// Janela de reação defensiva pausada aguardando escolha de 1 toque do jogador na Arena.
class ReacaoPendenteCombate extends Equatable {
  final String atacanteId;
  final String atacanteNome;
  final String defensorId;
  final String defensorNome;
  final String armaNome;
  final int totalAtaque;
  final int defesaAlvo;
  final int danoBruto;
  final int rdExtraDefensor;
  final bool ehCorpoACorpo;
  final ResultadoAtaque resultadoAtaque;
  final List<OpcaoReacaoDefensiva> opcoes;
  final bool avancarTurnoAposResolver;

  const ReacaoPendenteCombate({
    required this.atacanteId,
    required this.atacanteNome,
    required this.defensorId,
    required this.defensorNome,
    required this.armaNome,
    required this.totalAtaque,
    required this.defesaAlvo,
    required this.danoBruto,
    required this.rdExtraDefensor,
    required this.ehCorpoACorpo,
    required this.resultadoAtaque,
    required this.opcoes,
    this.avancarTurnoAposResolver = false,
  });

  @override
  List<Object?> get props => [
        atacanteId,
        defensorId,
        armaNome,
        totalAtaque,
        defesaAlvo,
        danoBruto,
        opcoes,
      ];
}

class CombateState extends Equatable {
  final List<Combatente> filaIniciativa;
  final int rodadaAtual;
  final int indiceTurnoAtual;
  final int acoesPadraoRestantes;
  final int acoesMovimentoRestantes;
  final double deslocamentoRestanteMetros;
  final bool mirouNesteTurno;
  final bool ataqueNaoLetalAtivo;
  final bool modoMovimentoAtivo;
  final GridMapa mapaGrid;
  final Map<String, Posicao2D> posicoesCombatentes;
  final Set<Posicao2D> celulasAlcancaveis;
  final Map<Posicao2D, double> custosMovimento;
  final StatusCombate statusCombate;
  final List<String> logCombate;
  final ResultadoAtaque? ultimoResultadoAtaque;
  final List<EfeitoAtivoCombate> efeitosAtivos;
  final Set<Posicao2D> celulasAlcanceMagia;
  final Set<Posicao2D> celulasAreaMagia;
  final VerticeGrid? centroAreaMagia;
  final List<AreaPersistenteCombate> areasPersistentes;
  final ReacaoPendenteCombate? reacaoPendente;
  /// Chaves `'${combatenteId}:${arma.key}'` de armas de disparo aguardando recarga (Seção 8.3).
  final Set<String> armasDescarregadas;

  const CombateState({
    this.filaIniciativa = const [],
    this.rodadaAtual = 1,
    this.indiceTurnoAtual = 0,
    this.acoesPadraoRestantes = 1,
    this.acoesMovimentoRestantes = 1,
    this.deslocamentoRestanteMetros = 9.0,
    this.mirouNesteTurno = false,
    this.ataqueNaoLetalAtivo = false,
    this.modoMovimentoAtivo = false,
    this.mapaGrid = const GridMapa(largura: 10, altura: 8),
    this.posicoesCombatentes = const {},
    this.celulasAlcancaveis = const {},
    this.custosMovimento = const {},
    this.statusCombate = StatusCombate.emAndamento,
    this.logCombate = const [],
    this.ultimoResultadoAtaque,
    this.efeitosAtivos = const [],
    this.celulasAlcanceMagia = const {},
    this.celulasAreaMagia = const {},
    this.centroAreaMagia,
    this.areasPersistentes = const [],
    this.reacaoPendente,
    this.armasDescarregadas = const {},
  });

  Combatente? get combatenteAtual =>
      filaIniciativa.isNotEmpty && indiceTurnoAtual < filaIniciativa.length
      ? filaIniciativa[indiceTurnoAtual]
      : null;

  Posicao2D? get posicaoCombatenteAtual =>
      combatenteAtual != null ? posicoesCombatentes[combatenteAtual!.id] : null;

  bool get temAcaoPadrao => acoesPadraoRestantes > 0;
  bool get temAcaoMovimento =>
      acoesMovimentoRestantes > 0 || acoesPadraoRestantes > 0;
  bool get combateIniciado => filaIniciativa.isNotEmpty;
  bool get combateTerminado => statusCombate != StatusCombate.emAndamento;

  CombateState copyWith({
    List<Combatente>? filaIniciativa,
    int? rodadaAtual,
    int? indiceTurnoAtual,
    int? acoesPadraoRestantes,
    int? acoesMovimentoRestantes,
    double? deslocamentoRestanteMetros,
    bool? mirouNesteTurno,
    bool? ataqueNaoLetalAtivo,
    bool? modoMovimentoAtivo,
    GridMapa? mapaGrid,
    Map<String, Posicao2D>? posicoesCombatentes,
    Set<Posicao2D>? celulasAlcancaveis,
    Map<Posicao2D, double>? custosMovimento,
    StatusCombate? statusCombate,
    List<String>? logCombate,
    ResultadoAtaque? ultimoResultadoAtaque,
    bool limparUltimoAtaque = false,
    List<EfeitoAtivoCombate>? efeitosAtivos,
    Set<Posicao2D>? celulasAlcanceMagia,
    Set<Posicao2D>? celulasAreaMagia,
    VerticeGrid? centroAreaMagia,
    bool limparCentroAreaMagia = false,
    List<AreaPersistenteCombate>? areasPersistentes,
    ReacaoPendenteCombate? reacaoPendente,
    bool limparReacaoPendente = false,
    Set<String>? armasDescarregadas,
  }) {
    return CombateState(
      filaIniciativa: filaIniciativa ?? this.filaIniciativa,
      rodadaAtual: rodadaAtual ?? this.rodadaAtual,
      indiceTurnoAtual: indiceTurnoAtual ?? this.indiceTurnoAtual,
      acoesPadraoRestantes: acoesPadraoRestantes ?? this.acoesPadraoRestantes,
      acoesMovimentoRestantes:
          acoesMovimentoRestantes ?? this.acoesMovimentoRestantes,
      deslocamentoRestanteMetros:
          deslocamentoRestanteMetros ?? this.deslocamentoRestanteMetros,
      mirouNesteTurno: mirouNesteTurno ?? this.mirouNesteTurno,
      ataqueNaoLetalAtivo: ataqueNaoLetalAtivo ?? this.ataqueNaoLetalAtivo,
      modoMovimentoAtivo: modoMovimentoAtivo ?? this.modoMovimentoAtivo,
      mapaGrid: mapaGrid ?? this.mapaGrid,
      posicoesCombatentes: posicoesCombatentes ?? this.posicoesCombatentes,
      celulasAlcancaveis: celulasAlcancaveis ?? this.celulasAlcancaveis,
      custosMovimento: custosMovimento ?? this.custosMovimento,
      statusCombate: statusCombate ?? this.statusCombate,
      logCombate: logCombate ?? this.logCombate,
      ultimoResultadoAtaque: limparUltimoAtaque
          ? null
          : (ultimoResultadoAtaque ?? this.ultimoResultadoAtaque),
      efeitosAtivos: efeitosAtivos ?? this.efeitosAtivos,
      celulasAlcanceMagia: celulasAlcanceMagia ?? this.celulasAlcanceMagia,
      celulasAreaMagia: celulasAreaMagia ?? this.celulasAreaMagia,
      centroAreaMagia: limparCentroAreaMagia
          ? null
          : (centroAreaMagia ?? this.centroAreaMagia),
      areasPersistentes: areasPersistentes ?? this.areasPersistentes,
      reacaoPendente: limparReacaoPendente
          ? null
          : (reacaoPendente ?? this.reacaoPendente),
      armasDescarregadas: armasDescarregadas ?? this.armasDescarregadas,
    );
  }

  @override
  List<Object?> get props => [
    filaIniciativa,
    rodadaAtual,
    indiceTurnoAtual,
    acoesPadraoRestantes,
    acoesMovimentoRestantes,
    deslocamentoRestanteMetros,
    mirouNesteTurno,
    ataqueNaoLetalAtivo,
    modoMovimentoAtivo,
    mapaGrid,
    posicoesCombatentes,
    celulasAlcancaveis,
    custosMovimento,
    statusCombate,
    logCombate,
    ultimoResultadoAtaque,
    efeitosAtivos,
    celulasAlcanceMagia,
    celulasAreaMagia,
    centroAreaMagia,
    areasPersistentes,
    reacaoPendente,
    armasDescarregadas,
  ];
}
