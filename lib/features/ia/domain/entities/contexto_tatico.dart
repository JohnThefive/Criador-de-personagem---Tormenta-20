import 'dart:convert';
import 'package:equatable/equatable.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/combate/tipo_acao.dart';
import 'package:t20_creator/domain/entities/habilidades/modelos_habilidade_duracao.dart';

/// Identifica onde o planner tático está sendo consultado (RF-IA5 vs. RF-IA6).
enum EscopoTatico {
  arenaSolo,
  mesaMestre,
}

/// Ataque candidato normalizado em Dart puro (independente de UI/Flutter).
class AtaqueTaticoCandidato extends Equatable {
  final String id;
  final String? armaKeyBase;
  final String nome;
  final int bonusAtaque;
  final String expressaoDano;
  final int bonusDanoFixo;
  final int bonusAtaquePoder;
  final int bonusDanoPoder;
  final bool ehAtaqueAdicional;
  final int margemAmeaca;
  final int multiplicadorCritico;
  final double alcanceMetros;
  final bool ehCorpoACorpo;
  final TipoAcao acao;
  final int custoPm;
  final String? descricaoEfeito;

  const AtaqueTaticoCandidato({
    required this.id,
    this.armaKeyBase,
    required this.nome,
    required this.bonusAtaque,
    required this.expressaoDano,
    this.bonusDanoFixo = 0,
    this.bonusAtaquePoder = 0,
    this.bonusDanoPoder = 0,
    this.ehAtaqueAdicional = false,
    this.margemAmeaca = 20,
    this.multiplicadorCritico = 2,
    this.alcanceMetros = 1.5,
    this.ehCorpoACorpo = true,
    this.acao = TipoAcao.padrao,
    this.custoPm = 0,
    this.descricaoEfeito,
  });

  @override
  List<Object?> get props => [
    id,
    armaKeyBase,
    nome,
    bonusAtaque,
    expressaoDano,
    bonusDanoFixo,
    bonusAtaquePoder,
    bonusDanoPoder,
    ehAtaqueAdicional,
    margemAmeaca,
    multiplicadorCritico,
    alcanceMetros,
    ehCorpoACorpo,
    acao,
    custoPm,
    descricaoEfeito,
  ];
}

/// Habilidade ou ação especial candidata normalizada em Dart puro.
class HabilidadeTaticaCandidata extends Equatable {
  final String id;
  final String? magiaId;
  final String nome;
  final TipoAcao acao;
  final int custoPm;
  final bool emRecarga;
  final TipoAcao? acaoRecarga;
  final double alcanceMetros;
  final bool ehAlcancePessoal;
  final TipoArea? tipoArea;
  final double? tamanhoAreaMetros;
  final String? expressaoDanoOuCura;
  final bool ehCura;
  final bool ehBuff;
  final bool jaAtiva;
  final int? cdResistencia;
  final String descricao;

  const HabilidadeTaticaCandidata({
    required this.id,
    this.magiaId,
    required this.nome,
    this.acao = TipoAcao.padrao,
    this.custoPm = 0,
    this.emRecarga = false,
    this.acaoRecarga,
    this.alcanceMetros = 9.0,
    this.ehAlcancePessoal = false,
    this.tipoArea,
    this.tamanhoAreaMetros,
    this.expressaoDanoOuCura,
    this.ehCura = false,
    this.ehBuff = false,
    this.jaAtiva = false,
    this.cdResistencia,
    this.descricao = '',
  });

  bool get ehEmArea => tipoArea != null && (tamanhoAreaMetros ?? 0) > 0;

  @override
  List<Object?> get props => [
    id,
    magiaId,
    nome,
    acao,
    custoPm,
    emRecarga,
    acaoRecarga,
    alcanceMetros,
    ehAlcancePessoal,
    tipoArea,
    tamanhoAreaMetros,
    expressaoDanoOuCura,
    ehCura,
    ehBuff,
    jaAtiva,
    cdResistencia,
    descricao,
  ];
}

/// Fotografia tática imutável de um combatente no turno atual.
class CombatenteTaticoSnapshot extends Equatable {
  final String id;
  final String nome;
  final bool ehAliadoDoAtor;
  final Posicao2D posicao;
  final int tamanhoQuadrados;
  final int pvAtual;
  final int pvMax;
  final int pmAtual;
  final int pmMax;
  final int defesa;
  final double deslocamentoMetros;
  final int nivelTotal;
  final List<String> condicoesAtivas;
  final List<AtaqueTaticoCandidato> ataques;
  final List<HabilidadeTaticaCandidata> habilidades;
  final List<String> reacoesDefensivasResumo;
  final int pmReservaReacaoSugerido;

  const CombatenteTaticoSnapshot({
    required this.id,
    required this.nome,
    required this.ehAliadoDoAtor,
    required this.posicao,
    this.tamanhoQuadrados = 1,
    required this.pvAtual,
    required this.pvMax,
    this.pmAtual = 0,
    this.pmMax = 0,
    required this.defesa,
    this.deslocamentoMetros = 9.0,
    this.nivelTotal = 1,
    this.condicoesAtivas = const [],
    this.ataques = const [],
    this.habilidades = const [],
    this.reacoesDefensivasResumo = const [],
    this.pmReservaReacaoSugerido = 0,
  });

  bool get estaAtivo => pvAtual > 0;

  double get razaoPv => pvMax > 0 ? (pvAtual / pvMax).clamp(0.0, 1.0) : 0.0;

  bool get estaFerido => pvAtual > 0 && pvAtual < pvMax;

  @override
  List<Object?> get props => [
    id,
    nome,
    ehAliadoDoAtor,
    posicao,
    tamanhoQuadrados,
    pvAtual,
    pvMax,
    pmAtual,
    pmMax,
    defesa,
    deslocamentoMetros,
    nivelTotal,
    condicoesAtivas,
    ataques,
    habilidades,
    reacoesDefensivasResumo,
    pmReservaReacaoSugerido,
  ];
}

/// Entrada pura e determinística do `TaticoPlanner` (Arena Solo e Mesa do Mestre).
class ContextoTaticoTurno extends Equatable {
  final EscopoTatico escopo;
  final int rodada;
  final String atorId;
  final int acoesPadraoRestantes;
  final int acoesMovimentoRestantes;
  final double deslocamentoRestanteMetros;
  final bool mirouNesteTurno;
  final GridMapa mapa;
  final List<CombatenteTaticoSnapshot> combatentes;

  /// Células sob áreas persistentes ou perigos ativos que devem ser evitadas/penalizadas.
  final Set<Posicao2D> celulasZonaHostil;

  const ContextoTaticoTurno({
    required this.escopo,
    this.rodada = 1,
    required this.atorId,
    this.acoesPadraoRestantes = 1,
    this.acoesMovimentoRestantes = 1,
    this.deslocamentoRestanteMetros = 9.0,
    this.mirouNesteTurno = false,
    required this.mapa,
    required this.combatentes,
    this.celulasZonaHostil = const {},
  });

  CombatenteTaticoSnapshot? get ator {
    for (final c in combatentes) {
      if (c.id == atorId) return c;
    }
    return null;
  }

  /// Gera um hash determinístico canônico do estado tático para `PropostaAgente.baseStateHash`.
  /// Qualquer mudança de posição, PV, PM, ações, recarga, terreno ou área invalida propostas antigas.
  String calcularStateHash() {
    final terrenosOrdenados = mapa.terrenos.entries.toList()
      ..sort((a, b) {
        final cmpX = a.key.x.compareTo(b.key.x);
        return cmpX != 0 ? cmpX : a.key.y.compareTo(b.key.y);
      });

    final zonasOrdenadas = celulasZonaHostil.toList()
      ..sort((a, b) {
        final cmpX = a.x.compareTo(b.x);
        return cmpX != 0 ? cmpX : a.y.compareTo(b.y);
      });

    final combatentesOrdenados = List<CombatenteTaticoSnapshot>.from(combatentes)
      ..sort((a, b) => a.id.compareTo(b.id));

    final payloadCanonico = jsonEncode({
      'escopo': escopo.name,
      'rodada': rodada,
      'atorId': atorId,
      'padrao': acoesPadraoRestantes,
      'mov': acoesMovimentoRestantes,
      'desl': deslocamentoRestanteMetros,
      'mirou': mirouNesteTurno,
      'grid': [mapa.largura, mapa.altura],
      'terrenos': [
        for (final e in terrenosOrdenados) [e.key.x, e.key.y, e.value.name],
      ],
      'zonas': [
        for (final z in zonasOrdenadas) [z.x, z.y],
      ],
      'combatentes': [
        for (final c in combatentesOrdenados)
          {
            'id': c.id,
            'aliado': c.ehAliadoDoAtor,
            'pos': [c.posicao.x, c.posicao.y, c.tamanhoQuadrados],
            'pv': [c.pvAtual, c.pvMax],
            'pm': [c.pmAtual, c.pmMax],
            'def': c.defesa,
            'cond': [...c.condicoesAtivas]..sort(),
            'recargas': [
              for (final h in c.habilidades)
                if (h.emRecarga) h.id,
            ]..sort(),
          },
      ],
    });

    return _fnv1a64Hex(utf8.encode(payloadCanonico));
  }

  static String _fnv1a64Hex(List<int> bytes) {
    // 64-bit FNV-1a em dois blocos de 32 bits para compatibilidade total em VM/Web se necessário
    int h1 = 0x811c9dc5;
    int h2 = 0x811c9dc5;
    for (int i = 0; i < bytes.length; i++) {
      final b = bytes[i];
      if (i.isEven) {
        h1 ^= b;
        h1 = (h1 * 0x01000193) & 0xFFFFFFFF;
      } else {
        h2 ^= b;
        h2 = (h2 * 0x01000193) & 0xFFFFFFFF;
      }
    }
    return 'tatico_${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}';
  }

  @override
  List<Object?> get props => [
    escopo,
    rodada,
    atorId,
    acoesPadraoRestantes,
    acoesMovimentoRestantes,
    deslocamentoRestanteMetros,
    mirouNesteTurno,
    mapa,
    combatentes,
    celulasZonaHostil,
  ];
}

/// Tipo atômico de passo que a UI delegará ao Cubit manual ao clicar em "Aplicar".
enum TipoPassoTatico {
  mover,
  atacar,
  usarHabilidade,
  recarregarHabilidade,
  manobra,
  mirar,
  encerrarTurno,
}

/// Passo executável individual dentro de uma [AcaoTaticaSugerida].
class PassoAcaoTatica extends Equatable {
  final TipoPassoTatico tipo;
  final Posicao2D? destinoMovimento;
  final double? custoMovimentoMetros;
  final String? alvoId;
  final List<String> alvosAfetadosIds;
  final String? ataqueId;
  final String? armaKeyBase;
  final int bonusAtaqueExtra;
  final int bonusDanoExtra;
  final bool ehAtaqueAdicional;
  final String? habilidadeId;
  final String? magiaId;
  final String? manobraTipo; // 'levantar', 'soltar', 'fintar', 'investida'
  final Posicao2D? pontoArea;
  final VerticeGrid? verticeArea;
  final int custoPm;
  final String descricaoCurta;

  const PassoAcaoTatica({
    required this.tipo,
    this.destinoMovimento,
    this.custoMovimentoMetros,
    this.alvoId,
    this.alvosAfetadosIds = const [],
    this.ataqueId,
    this.armaKeyBase,
    this.bonusAtaqueExtra = 0,
    this.bonusDanoExtra = 0,
    this.ehAtaqueAdicional = false,
    this.habilidadeId,
    this.magiaId,
    this.manobraTipo,
    this.pontoArea,
    this.verticeArea,
    this.custoPm = 0,
    required this.descricaoCurta,
  });

  @override
  List<Object?> get props => [
    tipo,
    destinoMovimento,
    custoMovimentoMetros,
    alvoId,
    alvosAfetadosIds,
    ataqueId,
    armaKeyBase,
    bonusAtaqueExtra,
    bonusDanoExtra,
    ehAtaqueAdicional,
    habilidadeId,
    magiaId,
    manobraTipo,
    pontoArea,
    verticeArea,
    custoPm,
    descricaoCurta,
  ];
}

/// Uma opção tática completa de turno ranqueada pelo `TaticoPlanner`.
class AcaoTaticaSugerida extends Equatable {
  final String id;
  final String titulo;
  final String explicacao;
  final double pontuacao;
  final double danoEsperado;
  final double? chanceAcerto;
  final int custoPmTotal;
  final List<PassoAcaoTatica> passos;
  final List<String> tagsVantagem;

  const AcaoTaticaSugerida({
    required this.id,
    required this.titulo,
    required this.explicacao,
    required this.pontuacao,
    this.danoEsperado = 0.0,
    this.chanceAcerto,
    this.custoPmTotal = 0,
    required this.passos,
    this.tagsVantagem = const [],
  });

  @override
  List<Object?> get props => [
    id,
    titulo,
    explicacao,
    pontuacao,
    danoEsperado,
    chanceAcerto,
    custoPmTotal,
    passos,
    tagsVantagem,
  ];
}

/// Resultado consolidado do Agente Tático contendo até 3 opções ordenadas por utilidade.
class PlanoTaticoTurno extends Equatable {
  final String atorId;
  final String atorNome;
  final List<AcaoTaticaSugerida> opcoes;
  final int tempoCalculoMs;

  const PlanoTaticoTurno({
    required this.atorId,
    required this.atorNome,
    required this.opcoes,
    required this.tempoCalculoMs,
  });

  AcaoTaticaSugerida? get melhorOpcao => opcoes.isNotEmpty ? opcoes.first : null;

  @override
  List<Object?> get props => [atorId, atorNome, opcoes, tempoCalculoMs];
}
