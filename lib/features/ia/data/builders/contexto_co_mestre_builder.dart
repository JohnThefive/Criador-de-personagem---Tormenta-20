import '../../../../domain/entities/combate/monstro.dart';
import '../../../../domain/entities/mestre/modelos_mestre.dart';
import '../../../../domain/services/data_services/call_ameacas.dart';
import '../../../../presentation/controllers/mestre_controller/mestre_state.dart';
import '../../domain/entities/contexto_co_mestre.dart';
import '../../domain/entities/erro_agente.dart';
import '../../domain/services/co_mestre_service.dart';

/// Constrói contextos exclusivos do Co-Mestre (RF-IA3 e RF-IA4) a partir de
/// [MestreState] + [BancoDeAmeacas], exigindo estritamente [VisaoMestre] (I5).
class ContextoCoMestreBuilder {
  ContextoCoMestreBuilder._();

  static const int limiteCandidatosPadrao = 35;

  static void _exigirVisaoMestre(MestreState state) {
    if (state.papelVisualizacao is! VisaoMestre) {
      throw const ErroAgente(
        tipo: TipoErroAgente.acessoNegadoPapel,
        mensagemUsuario:
            'O Co-Mestre só pode ser utilizado na Visão do Mestre.',
      );
    }
  }

  /// Extrai um resumo compacto do grupo a partir do elenco da sessão (ou tokens
  /// heróis do mapa como fallback).
  static ({
    int qtdJogadores,
    double nivelMedio,
    int? pvMedio,
    int? defesaMedia,
    String descricao,
  })
  extrairResumoGrupo(MestreState state) {
    final elenco = state.sessaoAtual?.elenco ?? const <ElencoSessaoEntry>[];
    if (elenco.isNotEmpty) {
      final niveis = elenco.map((e) => _parseNivelResumo(e.classeResumo)).toList();
      final nivelMedio = niveis.reduce((a, b) => a + b) / niveis.length;
      final pvMedio =
          (elenco.fold<int>(0, (s, e) => s + e.pvMax) / elenco.length).round();
      final defMedia =
          (elenco.fold<int>(0, (s, e) => s + e.defesa) / elenco.length).round();
      final nomes = elenco
          .take(6)
          .map((e) => '${e.nomePersonagem} (${e.classeResumo})')
          .join(', ');
      return (
        qtdJogadores: elenco.length,
        nivelMedio: nivelMedio,
        pvMedio: pvMedio,
        defesaMedia: defMedia,
        descricao: '${elenco.length} jogador(es), Nv. médio ${nivelMedio.toStringAsFixed(1)}: $nomes',
      );
    }

    final heroisMapa =
        state.mapaAtual?.tokens.where((t) => t.ehHeroi).toList() ?? const [];
    if (heroisMapa.isNotEmpty) {
      final pvMedio =
          (heroisMapa.fold<int>(0, (s, t) => s + t.pvMax) / heroisMapa.length)
              .round();
      final defMedia =
          (heroisMapa.fold<int>(0, (s, t) => s + t.defesa) / heroisMapa.length)
              .round();
      return (
        qtdJogadores: heroisMapa.length,
        nivelMedio: 1.0,
        pvMedio: pvMedio,
        defesaMedia: defMedia,
        descricao: '${heroisMapa.length} herói(s) no mapa (PV médio $pvMedio, Defesa $defMedia)',
      );
    }

    return (
      qtdJogadores: 4,
      nivelMedio: 1.0,
      pvMedio: null,
      defesaMedia: null,
      descricao: 'Grupo padrão (4 jogadores, nível 1)',
    );
  }

  /// RF-IA3: disponibiliza o pool de ameaças do [BancoDeAmeacas] para busca via
  /// *function calling* (sem corte fixo de 35 quando [maxCandidatos] é omitido).
  static ContextoEncontroCoMestre deEncontro(
    MestreState state, {
    DificuldadeEncontro dificuldade = DificuldadeEncontro.medio,
    String? regiaoFiltro,
    String tema = '',
    int? qtdJogadoresOverride,
    double? nivelMedioOverride,
    int? maxCandidatos,
  }) {
    _exigirVisaoMestre(state);

    final resumo = extrairResumoGrupo(state);
    final qtdJogadores = (qtdJogadoresOverride ?? resumo.qtdJogadores).clamp(1, 10);
    final nivelMedio = (nivelMedioOverride ?? resumo.nivelMedio).clamp(1.0, 20.0);

    final ndAlvo = CalculadoraNdT20.calcularNdAlvo(
      qtdJogadores: qtdJogadores,
      nivelMedioGrupo: nivelMedio,
      dificuldade: dificuldade,
    );

    final regiaoNorm = regiaoFiltro?.trim().toLowerCase();
    var pool = BancoDeAmeacas.resumos;
    if (regiaoNorm != null && regiaoNorm.isNotEmpty) {
      final daRegiao = pool
          .where((r) => r.regiao.trim().toLowerCase() == regiaoNorm)
          .toList();
      if (daRegiao.isNotEmpty) pool = daRegiao;
    }

    final ndMin = (ndAlvo - 5.0).clamp(0.25, 20.0);
    final ndMax = (ndAlvo + 2.0).clamp(0.5, 20.0);
    var filtrados = pool
        .where((r) => r.ndNumerico >= ndMin && r.ndNumerico <= ndMax)
        .toList();
    if (filtrados.isEmpty) {
      filtrados = List<AmeacaResumo>.from(pool);
    }

    final termos = _extrairTermos(tema);
    final pontuados = filtrados.map((r) {
      final distNd = (r.ndNumerico - ndAlvo).abs();
      var score = 20.0 - distNd * 4.0;
      if (termos.isNotEmpty) {
        final texto = _normalizar('${r.nome} ${r.tipoCriatura} ${r.regiao} ${r.papel.name}');
        for (final t in termos) {
          if (texto.contains(t)) score += 15.0;
        }
      }
      return (resumo: r, score: score);
    }).toList();

    pontuados.sort((a, b) {
      final cmp = b.score.compareTo(a.score);
      return cmp != 0 ? cmp : a.resumo.nome.compareTo(b.resumo.nome);
    });

    final candidatos = (maxCandidatos != null
            ? pontuados.take(maxCandidatos)
            : pontuados)
        .map(
          (e) => CandidatoAmeacaBestiario(
            id: e.resumo.id,
            nome: e.resumo.nome,
            ndTexto: e.resumo.nd,
            ndNumerico: e.resumo.ndNumerico,
            regiao: e.resumo.regiao,
            papel: e.resumo.papel.name,
            tipoCriatura: e.resumo.tipoCriatura,
          ),
        )
        .toList(growable: false);

    return ContextoEncontroCoMestre(
      sessaoId: state.sessaoAtual?.id ?? 'sessao_avulsa',
      qtdJogadores: qtdJogadores,
      nivelMedioGrupo: nivelMedio,
      pvMedioGrupo: resumo.pvMedio,
      defesaMediaGrupo: resumo.defesaMedia,
      dificuldade: dificuldade,
      regiaoFiltro: (regiaoNorm == null || regiaoNorm.isEmpty) ? null : regiaoFiltro,
      tema: tema,
      candidatosBestiario: candidatos,
    );
  }

  /// Carrega a ficha completa da ameaça no SQLite/cache e devolve um resumo
  /// estruturado (PV, Defesa, ataques, habilidades e tesouro) para `detalhar_ameaca`.
  static Future<Map<String, Object?>?> detalharAmeacaPorId(String id) async {
    final m = await BancoDeAmeacas.getByIdAsync(id);
    if (m == null) return null;

    String compactar(String s, int max) {
      final limpo = s.replaceAll(RegExp(r'\s+'), ' ').trim();
      return limpo.length <= max ? limpo : '${limpo.substring(0, max - 1)}…';
    }

    return {
      'id': m.id,
      'nome': m.nome,
      'nd': m.nd,
      'papel': m.papel.label,
      'tipo': m.tipoCriatura,
      'tamanho': m.tamanho,
      if (m.regiao.trim().isNotEmpty) 'regiao': m.regiao,
      'pv': m.pvMax,
      if (m.pmMax > 0) 'pm': m.pmMax,
      'defesa': m.defesa,
      'deslocamentoMetros': m.deslocamentoMetros,
      'iniciativa': m.iniciativa,
      'resistencias': {
        'fortitude': m.fortitude,
        'reflexos': m.reflexos,
        'vontade': m.vontade,
      },
      if (m.rd.isNotEmpty) 'rd': m.rd,
      if (m.imunidadesDano.isNotEmpty) 'imunidadesDano': m.imunidadesDano,
      if (m.vulnerabilidadesDano.isNotEmpty)
        'vulnerabilidadesDano': m.vulnerabilidadesDano,
      'ataques': m.ataques
          .take(5)
          .map(
            (a) => {
              'nome': a.nome,
              'bonusAtaque': a.bonusAtaque,
              'dano': a.dano,
              'alcance': a.alcance,
              if (a.descricaoEfeito != null && a.descricaoEfeito!.trim().isNotEmpty)
                'efeito': compactar(a.descricaoEfeito!, 120),
            },
          )
          .toList(growable: false),
      'habilidades': m.habilidades
          .take(6)
          .map(
            (h) => {
              'nome': h.nome,
              'acao': h.acao,
              if (h.custoPm > 0) 'custoPm': h.custoPm,
              'descricao': compactar(h.descricao, 180),
            },
          )
          .toList(growable: false),
      if (m.tesouro.trim().isNotEmpty) 'tesouro': compactar(m.tesouro, 120),
    };
  }

  /// RF-IA4: monta contexto para rascunhos privados (`SomenteMestre`).
  static ContextoNotaCoMestre deNota(
    MestreState state, {
    required TipoRascunhoNarrativo tipo,
    required String tema,
  }) {
    _exigirVisaoMestre(state);
    final resumo = extrairResumoGrupo(state);
    return ContextoNotaCoMestre(
      sessaoId: state.sessaoAtual?.id ?? 'sessao_avulsa',
      aventuraNome:
          state.aventuraAtual?.nome ??
          state.campanhaAtual?.nome ??
          'Campanha T20',
      resumoGrupo: resumo.descricao,
      tipo: tipo,
      tema: tema,
    );
  }

  static double _parseNivelResumo(String classeResumo) {
    final matches = RegExp(
      r'(?:nv\.?|n[ií]vel)\s*(\d+)',
      caseSensitive: false,
    ).allMatches(classeResumo);
    if (matches.isEmpty) return 1.0;
    var soma = 0;
    for (final m in matches) {
      soma += int.tryParse(m.group(1) ?? '') ?? 0;
    }
    return soma > 0 ? soma.toDouble() : 1.0;
  }

  static List<String> _extrairTermos(String texto) {
    return _normalizar(texto)
        .split(RegExp(r'[^a-z0-9]+'))
        .where((t) => t.length >= 3)
        .toSet()
        .toList();
  }

  static String _normalizar(String s) {
    return s
        .toLowerCase()
        .replaceAll(RegExp(r'[áàâã]'), 'a')
        .replaceAll(RegExp(r'[éê]'), 'e')
        .replaceAll(RegExp(r'[íî]'), 'i')
        .replaceAll(RegExp(r'[óòôõ]'), 'o')
        .replaceAll(RegExp(r'[úû]'), 'u')
        .replaceAll('ç', 'c');
  }
}
