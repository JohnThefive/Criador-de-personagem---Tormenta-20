import '../combate/efeito_ativo_combate.dart';
import '../habilidades/modelos_habilidade_duracao.dart';

/// Modo de alvo estruturado de uma magia (pode ser alterado por aprimoramentos).
enum ModoAlvoMagia {
  pessoal,
  criatura,
  multiplasCriaturas,
  ponto,
  area,
  nenhum;

  static ModoAlvoMagia? fromString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final n = raw.trim().toLowerCase();
    for (final v in ModoAlvoMagia.values) {
      if (v.name.toLowerCase() == n) return v;
    }
    if (n == 'alvo') return ModoAlvoMagia.criatura;
    if (n == 'área') return ModoAlvoMagia.area;
    return null;
  }

  String get rotulo => switch (this) {
        ModoAlvoMagia.pessoal => 'Pessoal',
        ModoAlvoMagia.criatura => '1 criatura',
        ModoAlvoMagia.multiplasCriaturas => 'Múltiplas criaturas',
        ModoAlvoMagia.ponto => 'Ponto no alcance',
        ModoAlvoMagia.area => 'Área',
        ModoAlvoMagia.nenhum => 'Nenhum',
      };
}

/// Tipo de operação declarativa de um aprimoramento sobre os campos da magia.
/// Ordem explícita de aplicação na resolução:
/// Fase 1 (Estrutural): substituirModoAlvo, substituirAlcance, substituirDuracao, substituirExecucao, ativarVariante
/// Fase 2 (Aditiva): somarDados, somarBonus, alterarAreaMetros, adicionarModificador
/// Fase 3 (Multiplicativa): multiplicarTotal
enum TipoOperacaoAprimoramento {
  substituirModoAlvo,
  substituirAlcance,
  substituirDuracao,
  substituirExecucao,
  ativarVariante,
  somarDados,
  somarBonus,
  alterarAreaMetros,
  adicionarModificador,
  alterarInvocacao,
  criarAreaMovel,
  multiplicarTotal;

  int get fase => switch (this) {
        TipoOperacaoAprimoramento.substituirModoAlvo ||
        TipoOperacaoAprimoramento.substituirAlcance ||
        TipoOperacaoAprimoramento.substituirDuracao ||
        TipoOperacaoAprimoramento.substituirExecucao ||
        TipoOperacaoAprimoramento.ativarVariante => 1,
        TipoOperacaoAprimoramento.somarDados ||
        TipoOperacaoAprimoramento.somarBonus ||
        TipoOperacaoAprimoramento.alterarAreaMetros ||
        TipoOperacaoAprimoramento.adicionarModificador ||
        TipoOperacaoAprimoramento.alterarInvocacao ||
        TipoOperacaoAprimoramento.criarAreaMovel => 2,
        TipoOperacaoAprimoramento.multiplicarTotal => 3,
      };
}

/// Definição declarativa de entidade criada por magia (ex.: Conjurar Monstro).
class InvocacaoSpec {
  final String nome;
  final int pvMax;
  final int defesa;
  final double deslocamentoMetros;
  final int bonusAtaque;
  final String dano;
  final int tamanhoQuadrados;

  const InvocacaoSpec({
    required this.nome,
    required this.pvMax,
    required this.defesa,
    this.deslocamentoMetros = 9.0,
    required this.bonusAtaque,
    required this.dano,
    this.tamanhoQuadrados = 1,
  });

  InvocacaoSpec copyWith({
    String? nome,
    int? pvMax,
    int? defesa,
    double? deslocamentoMetros,
    int? bonusAtaque,
    String? dano,
    int? tamanhoQuadrados,
  }) {
    return InvocacaoSpec(
      nome: nome ?? this.nome,
      pvMax: pvMax ?? this.pvMax,
      defesa: defesa ?? this.defesa,
      deslocamentoMetros: deslocamentoMetros ?? this.deslocamentoMetros,
      bonusAtaque: bonusAtaque ?? this.bonusAtaque,
      dano: dano ?? this.dano,
      tamanhoQuadrados: tamanhoQuadrados ?? this.tamanhoQuadrados,
    );
  }

  factory InvocacaoSpec.fromJson(Map<String, dynamic> json) {
    return InvocacaoSpec(
      nome: json['nome']?.toString() ?? 'Criatura Conjurada',
      pvMax: (json['pvMax'] as num?)?.toInt() ?? 20,
      defesa: (json['defesa'] as num?)?.toInt() ?? 15,
      deslocamentoMetros:
          (json['deslocamentoMetros'] as num?)?.toDouble() ?? 9.0,
      bonusAtaque: (json['bonusAtaque'] as num?)?.toInt() ??
          (json['ataqueBonus'] as num?)?.toInt() ??
          6,
      dano: json['dano']?.toString() ?? '1d8+2',
      tamanhoQuadrados: (json['tamanhoQuadrados'] as num?)?.toInt() ?? 1,
    );
  }
}

/// Operação declarativa executada pelo motor de resolução de magias.
class OperacaoAprimoramento {
  final TipoOperacaoAprimoramento tipo;
  final String? valorTexto;
  final double? valorNumerico;
  final ModificadorStatEfeito? modificador;
  final bool? ehCura;
  final String? tipoDano;
  final int deltaPvInvocacao;
  final int deltaDefesaInvocacao;
  final int deltaAtaqueInvocacao;
  final String? novaFormulaDanoInvocacao;
  final String? novoNomeInvocacao;
  final int prioridade;

  const OperacaoAprimoramento({
    required this.tipo,
    this.valorTexto,
    this.valorNumerico,
    this.modificador,
    this.ehCura,
    this.tipoDano,
    this.deltaPvInvocacao = 0,
    this.deltaDefesaInvocacao = 0,
    this.deltaAtaqueInvocacao = 0,
    this.novaFormulaDanoInvocacao,
    this.novoNomeInvocacao,
    this.prioridade = 0,
  });

  factory OperacaoAprimoramento.fromJson(Map<String, dynamic> json) {
    final tipoStr = json['tipo']?.toString() ?? 'somarBonus';
    final tipo = TipoOperacaoAprimoramento.values.firstWhere(
      (e) => e.name == tipoStr,
      orElse: () => TipoOperacaoAprimoramento.somarBonus,
    );
    ModificadorStatEfeito? mod;
    if (json['modificador'] is Map<String, dynamic>) {
      final m = json['modificador'] as Map<String, dynamic>;
      final alvoStr = m['alvo']?.toString() ?? 'defesa';
      final alvo = AlvoStatEfeito.values.firstWhere(
        (a) => a.name == alvoStr,
        orElse: () => AlvoStatEfeito.defesa,
      );
      mod = ModificadorStatEfeito(
        alvo: alvo,
        valor: (m['valor'] as num?)?.toInt() ?? 0,
        periciaChave: m['periciaChave']?.toString(),
      );
    }
    return OperacaoAprimoramento(
      tipo: tipo,
      valorTexto: json['valorTexto']?.toString() ?? json['valor']?.toString(),
      valorNumerico: (json['valorNumerico'] as num?)?.toDouble() ??
          (json['valor'] is num ? (json['valor'] as num).toDouble() : null),
      modificador: mod,
      ehCura: json['ehCura'] as bool?,
      tipoDano: json['tipoDano']?.toString(),
      deltaPvInvocacao: (json['deltaPv'] as num?)?.toInt() ?? 0,
      deltaDefesaInvocacao: (json['deltaDefesa'] as num?)?.toInt() ?? 0,
      deltaAtaqueInvocacao: (json['deltaAtaque'] as num?)?.toInt() ?? 0,
      novaFormulaDanoInvocacao: json['novaFormulaDano']?.toString(),
      novoNomeInvocacao: json['novoNome']?.toString(),
      prioridade: (json['prioridade'] as num?)?.toInt() ?? 0,
    );
  }
}

class ExecucaoMagia {
  final String tipo; // 'padrao', 'reacao', 'livre', etc.
  final String? detalhes;

  const ExecucaoMagia({required this.tipo, this.detalhes});

  factory ExecucaoMagia.fromJson(Map<String, dynamic> json) {
    return ExecucaoMagia(
      tipo: json['tipo']?.toString() ?? 'padrao',
      detalhes: json['detalhes']?.toString(),
    );
  }
}

class AlcanceMagia {
  final String tipo; // 'pessoal', 'toque', 'curto', 'medio', 'longo'
  final String? detalhes;

  const AlcanceMagia({required this.tipo, this.detalhes});

  factory AlcanceMagia.fromJson(Map<String, dynamic> json) {
    return AlcanceMagia(
      tipo: json['tipo']?.toString() ?? 'pessoal',
      detalhes: json['detalhes']?.toString(),
    );
  }
}

class EfeitoMagia {
  static final RegExp _regexMetros = RegExp(
    r'(\d+(?:[.,]\d+)?)\s*m\b',
    caseSensitive: false,
  );

  final String tipo; // 'alvo', 'area', 'efeito'
  final String? descricao;
  final String? formaArea; // opcional: 'cone', 'esfera', 'cubo', 'quadrado', 'linha'
  final double? tamanhoMetros; // opcional: tamanho explícito em metros

  const EfeitoMagia({
    required this.tipo,
    this.descricao,
    this.formaArea,
    this.tamanhoMetros,
  });

  factory EfeitoMagia.fromJson(Map<String, dynamic> json) {
    return EfeitoMagia(
      tipo: json['tipo']?.toString() ?? 'alvo',
      descricao: json['descricao']?.toString(),
      formaArea: json['formaArea']?.toString(),
      tamanhoMetros: (json['tamanhoMetros'] as num?)?.toDouble(),
    );
  }

  /// Extrai a definição geométrica (`Area`) a partir dos campos estruturados
  /// ou interpretando automaticamente `descricao` (ex.: "cone de 6m",
  /// "esfera de 6m de raio", "Quadrado de 3m", "cubo com 6m de lado", "linha de 9m").
  /// Retorna `null` se a magia for de alvo único sem área geométrica.
  Area? extrairAreaPadrao({String? alcanceDetalhes}) {
    final textoFonte = [
      ?formaArea,
      ?descricao,
      ?alcanceDetalhes,
    ].join(' ').toLowerCase();

    TipoArea? tipoDetectado;
    if (formaArea != null) {
      final f = formaArea!.toLowerCase().trim();
      if (f.contains('cone')) {
        tipoDetectado = TipoArea.cone;
      } else if (f.contains('esfera') ||
          f.contains('circulo') ||
          f.contains('círculo') ||
          f.contains('raio') ||
          f.contains('cilindro')) {
        tipoDetectado = TipoArea.esfera;
      } else if (f.contains('cubo') || f.contains('quadrado')) {
        tipoDetectado = TipoArea.cubo;
      } else if (f.contains('linha')) {
        tipoDetectado = TipoArea.linha;
      }
    }

    if (tipoDetectado == null) {
      if (textoFonte.contains('cone')) {
        tipoDetectado = TipoArea.cone;
      } else if (textoFonte.contains('esfera') ||
          textoFonte.contains('cilindro') ||
          textoFonte.contains('círculo') ||
          textoFonte.contains('circulo') ||
          textoFonte.contains('domo') ||
          textoFonte.contains('nuvem') ||
          textoFonte.contains('explosão') ||
          textoFonte.contains('explosao') ||
          textoFonte.contains('de raio')) {
        tipoDetectado = TipoArea.esfera;
      } else if (textoFonte.contains('cubo') ||
          textoFonte.contains('quadrado')) {
        tipoDetectado = TipoArea.cubo;
      } else if (textoFonte.contains('linha')) {
        tipoDetectado = TipoArea.linha;
      } else if (tipo.toLowerCase() == 'area' || tipo.toLowerCase() == 'área') {
        tipoDetectado = TipoArea.esfera;
      }
    }

    if (tipoDetectado == null) return null;

    double? metros = tamanhoMetros;
    if (metros == null) {
      final match = _regexMetros.firstMatch(textoFonte);
      if (match != null) {
        final raw = match.group(1)!.replaceAll(',', '.');
        metros = double.tryParse(raw);
      }
    }

    metros ??= switch (tipoDetectado) {
      TipoArea.cone => 6.0,
      TipoArea.esfera || TipoArea.cilindro => 6.0,
      TipoArea.cubo || TipoArea.quadrado => 3.0,
      TipoArea.linha => 9.0,
      TipoArea.outro => 1.5,
    };

    final quadrados = (metros / kMetrosPorQuadradoT20).round().clamp(1, 40);
    return Area(
      tipo: tipoDetectado,
      tamanhoQuadrados: quadrados,
      alturaQuadrados: quadrados,
    );
  }
}

class DuracaoMagia {
  final String tipo; // 'instantanea', 'cena', 'sustentada', 'dia'
  final String? detalhes;

  const DuracaoMagia({required this.tipo, this.detalhes});

  factory DuracaoMagia.fromJson(Map<String, dynamic> json) {
    return DuracaoMagia(
      tipo: json['tipo']?.toString() ?? 'instantanea',
      detalhes: json['detalhes']?.toString(),
    );
  }
}

class ResistenciaMagia {
  final String? tipoTeste; // 'Vontade', 'Reflexos', 'Fortitude'
  final String resultadoSucesso; // 'nenhuma', 'reduz_metade', 'evita'

  const ResistenciaMagia({this.tipoTeste, required this.resultadoSucesso});

  factory ResistenciaMagia.fromJson(Map<String, dynamic> json) {
    return ResistenciaMagia(
      tipoTeste: json['tipoTeste']?.toString(),
      resultadoSucesso: json['resultadoSucesso']?.toString() ?? 'nenhuma',
    );
  }
}

class AprimoramentoMagia {
  final String id;
  final String descricao;
  final int custoAdicionalPM;
  final String? preRequisitos;
  final bool isTruque;
  final int? maxAplicacoes;
  final int? circuloMinimo;
  final List<String> incompativeisIds;
  final List<String> requerAprimoramentoIds;
  final List<OperacaoAprimoramento> operacoes;

  const AprimoramentoMagia({
    required this.id,
    required this.descricao,
    required this.custoAdicionalPM,
    this.preRequisitos,
    this.isTruque = false,
    this.maxAplicacoes = 1,
    this.circuloMinimo,
    this.incompativeisIds = const [],
    this.requerAprimoramentoIds = const [],
    this.operacoes = const [],
  });

  factory AprimoramentoMagia.fromJson(Map<String, dynamic> json) {
    return AprimoramentoMagia(
      id: json['id']?.toString() ?? '',
      descricao: json['descricao']?.toString() ?? '',
      custoAdicionalPM: (json['custoAdicionalPM'] as num?)?.toInt() ?? 0,
      preRequisitos: json['preRequisitos']?.toString(),
      isTruque: json['isTruque'] as bool? ?? false,
      maxAplicacoes: json.containsKey('maxAplicacoes')
          ? (json['maxAplicacoes'] as num?)?.toInt()
          : 1,
      circuloMinimo: (json['circuloMinimo'] as num?)?.toInt(),
      incompativeisIds: (json['incompativeisIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList(growable: false) ??
          const [],
      requerAprimoramentoIds: (json['requerAprimoramentoIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList(growable: false) ??
          const [],
      operacoes: (json['operacoes'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(OperacaoAprimoramento.fromJson)
              .toList(growable: false) ??
          const [],
    );
  }
}

class Magia {
  final String id;
  final String nome;
  final String tipo; // 'arcana', 'divina' ou 'universal'
  final int circulo; // 1 a 5
  final String escola; // ex: 'abjuracao', 'evocacao'
  final ExecucaoMagia execucao;
  final AlcanceMagia alcance;
  final EfeitoMagia efeito;
  final DuracaoMagia duracao;
  final ResistenciaMagia? resistencia;
  final String descricao;
  final List<AprimoramentoMagia> aprimoramentos;
  final ModoAlvoMagia? modoAlvoPadrao;
  final String? formulaBase;
  final bool ehCuraBase;
  final String? tipoDanoBase;
  final List<ModificadorStatEfeito> modificadoresBase;
  final InvocacaoSpec? invocacaoBase;

  const Magia({
    required this.id,
    required this.nome,
    required this.tipo,
    required this.circulo,
    required this.escola,
    required this.execucao,
    required this.alcance,
    required this.efeito,
    required this.duracao,
    this.resistencia,
    required this.descricao,
    required this.aprimoramentos,
    this.modoAlvoPadrao,
    this.formulaBase,
    this.ehCuraBase = false,
    this.tipoDanoBase,
    this.modificadoresBase = const [],
    this.invocacaoBase,
  });

  /// Modo de alvo efetivo da magia (declarado ou inferido do alcance/efeito).
  ModoAlvoMagia get modoAlvoInferido {
    if (modoAlvoPadrao != null) return modoAlvoPadrao!;
    if (alcance.tipo.toLowerCase() == 'pessoal') return ModoAlvoMagia.pessoal;
    if (efeito.tipo.toLowerCase() == 'area' ||
        efeito.tipo.toLowerCase() == 'área' ||
        efeito.formaArea != null) {
      return ModoAlvoMagia.area;
    }
    return ModoAlvoMagia.criatura;
  }

  factory Magia.fromJson(Map<String, dynamic> json) {
    return Magia(
      id: json['id']?.toString() ?? '',
      nome: json['nome']?.toString() ?? '',
      tipo: json['tipo']?.toString() ?? 'arcana',
      circulo: (json['circulo'] as num?)?.toInt() ?? 1,
      escola: json['escola']?.toString() ?? 'universal',
      execucao: json['execucao'] is Map<String, dynamic>
          ? ExecucaoMagia.fromJson(json['execucao'] as Map<String, dynamic>)
          : const ExecucaoMagia(tipo: 'padrao'),
      alcance: json['alcance'] is Map<String, dynamic>
          ? AlcanceMagia.fromJson(json['alcance'] as Map<String, dynamic>)
          : const AlcanceMagia(tipo: 'pessoal'),
      efeito: json['efeito'] is Map<String, dynamic>
          ? EfeitoMagia.fromJson(json['efeito'] as Map<String, dynamic>)
          : const EfeitoMagia(tipo: 'alvo'),
      duracao: json['duracao'] is Map<String, dynamic>
          ? DuracaoMagia.fromJson(json['duracao'] as Map<String, dynamic>)
          : const DuracaoMagia(tipo: 'instantanea'),
      resistencia: json['resistencia'] is Map<String, dynamic>
          ? ResistenciaMagia.fromJson(
              json['resistencia'] as Map<String, dynamic>,
            )
          : null,
      descricao: json['descricao']?.toString() ?? '',
      aprimoramentos:
          (json['aprimoramentos'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(AprimoramentoMagia.fromJson)
              .toList() ??
          [],
      modoAlvoPadrao: ModoAlvoMagia.fromString(json['modoAlvoPadrao']?.toString()),
      formulaBase: json['formulaBase']?.toString(),
      ehCuraBase: json['ehCuraBase'] as bool? ?? false,
      tipoDanoBase: json['tipoDanoBase']?.toString(),
      modificadoresBase: (json['modificadoresBase'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map((m) {
                final alvoStr = m['alvo']?.toString() ?? 'defesa';
                final alvo = AlvoStatEfeito.values.firstWhere(
                  (a) => a.name == alvoStr,
                  orElse: () => AlvoStatEfeito.defesa,
                );
                return ModificadorStatEfeito(
                  alvo: alvo,
                  valor: (m['valor'] as num?)?.toInt() ?? 0,
                  periciaChave: m['periciaChave']?.toString(),
                );
              })
              .toList(growable: false) ??
          const [],
      invocacaoBase: json['invocacaoBase'] is Map<String, dynamic>
          ? InvocacaoSpec.fromJson(json['invocacaoBase'] as Map<String, dynamic>)
          : null,
    );
  }
}
