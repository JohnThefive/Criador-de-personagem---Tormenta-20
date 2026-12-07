import 'dart:convert';

import 'package:equatable/equatable.dart';

/// Resumo de raça oficial do catálogo para consulta via *function calling*.
class CandidatoRacaCriacao extends Equatable {
  final String id;
  final String nome;
  final Map<String, int> modificadores;
  final bool ehFlexivel;
  final List<String> atributosBloqueados;
  final Map<String, String> habilidades;
  final String descricao;

  const CandidatoRacaCriacao({
    required this.id,
    required this.nome,
    required this.modificadores,
    this.ehFlexivel = false,
    this.atributosBloqueados = const [],
    this.habilidades = const {},
    this.descricao = '',
  });

  @override
  List<Object?> get props => [
    id,
    nome,
    modificadores,
    ehFlexivel,
    atributosBloqueados,
    habilidades,
    descricao,
  ];
}

/// Resumo de classe oficial do catálogo para consulta via *function calling*.
class CandidatoClasseCriacao extends Equatable {
  final String id;
  final String nome;
  final int pvInicial;
  final int pmInicial;
  final List<String> caminhos;
  final List<String> periciasFixas;
  final String descricao;
  final Map<String, String> habilidadesFixas;

  const CandidatoClasseCriacao({
    required this.id,
    required this.nome,
    required this.pvInicial,
    required this.pmInicial,
    this.caminhos = const [],
    this.periciasFixas = const [],
    this.descricao = '',
    this.habilidadesFixas = const {},
  });

  @override
  List<Object?> get props => [
    id,
    nome,
    pvInicial,
    pmInicial,
    caminhos,
    periciasFixas,
    descricao,
    habilidadesFixas,
  ];
}

/// Resumo de origem oficial do catálogo para consulta via *function calling*.
class CandidatoOrigemCriacao extends Equatable {
  final String id;
  final String nome;
  final List<String> pericias;
  final String poderUnicoNome;
  final String poderUnicoDescricao;
  final List<String> poderesGeraisNomes;
  final String descricao;

  const CandidatoOrigemCriacao({
    required this.id,
    required this.nome,
    this.pericias = const [],
    this.poderUnicoNome = '',
    this.poderUnicoDescricao = '',
    this.poderesGeraisNomes = const [],
    this.descricao = '',
  });

  @override
  List<Object?> get props => [
    id,
    nome,
    pericias,
    poderUnicoNome,
    poderUnicoDescricao,
    poderesGeraisNomes,
    descricao,
  ];
}

/// Resumo de divindade oficial do Panteão para consulta via *function calling*.
class CandidatoDivindadeCriacao extends Equatable {
  final String id;
  final String nome;
  final String titulo;
  final List<String> classesPermitidas;
  final List<({String nome, String descricao})> poderesConcedidos;
  final String obrigacoesResumo;

  const CandidatoDivindadeCriacao({
    required this.id,
    required this.nome,
    this.titulo = '',
    this.classesPermitidas = const [],
    this.poderesConcedidos = const [],
    this.obrigacoesResumo = '',
  });

  @override
  List<Object?> get props => [
    id,
    nome,
    titulo,
    classesPermitidas,
    poderesConcedidos,
    obrigacoesResumo,
  ];
}

/// Contexto completo dos catálogos de criação de personagem (Nível 1) para o Sábio.
class ContextoCriacaoHeroi extends Equatable {
  final String arquetipo;
  final String conceitoLivre;
  final List<CandidatoRacaCriacao> racas;
  final List<CandidatoClasseCriacao> classes;
  final List<CandidatoOrigemCriacao> origens;
  final List<CandidatoDivindadeCriacao> divindades;

  const ContextoCriacaoHeroi({
    this.arquetipo = '',
    required this.conceitoLivre,
    required this.racas,
    required this.classes,
    required this.origens,
    required this.divindades,
  });

  String calcularStateHash() {
    final payload = jsonEncode({
      'r': racas.length,
      'c': classes.length,
      'o': origens.length,
      'd': divindades.length,
    });
    int h1 = 0x811c9dc5;
    int h2 = 0x811c9dc5;
    final bytes = utf8.encode(payload);
    for (int i = 0; i < bytes.length; i++) {
      final b = bytes[i];
      if (i.isEven) {
        h1 = ((h1 ^ b) * 0x01000193) & 0xFFFFFFFF;
      } else {
        h2 = ((h2 ^ b) * 0x01000193) & 0xFFFFFFFF;
      }
    }
    return 'criacao_${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}';
  }

  @override
  List<Object?> get props => [
    arquetipo,
    conceitoLivre,
    racas,
    classes,
    origens,
    divindades,
  ];
}

/// Recomendação completa de criação de personagem (somente leitura — o jogador
/// lê, memoriza e segue manualmente pelas etapas do Wizard).
class PlanoCriacaoHeroi extends Equatable {
  final String racaId;
  final String racaNome;
  final String motivoRaca;
  final String classeId;
  final String classeNome;
  final String? caminhoSugerido;
  final String motivoClasse;
  final String? origemId;
  final String? origemNome;
  final String? motivoOrigem;
  final String? divindadeId;
  final String? divindadeNome;
  final String? poderConcedidoSugerido;
  final String? motivoDivindade;
  final List<String> atributosPrioritarios;
  final List<String> periciasSugeridas;
  final String dicaInicial;
  final String resumoConceito;

  const PlanoCriacaoHeroi({
    required this.racaId,
    required this.racaNome,
    required this.motivoRaca,
    required this.classeId,
    required this.classeNome,
    this.caminhoSugerido,
    required this.motivoClasse,
    this.origemId,
    this.origemNome,
    this.motivoOrigem,
    this.divindadeId,
    this.divindadeNome,
    this.poderConcedidoSugerido,
    this.motivoDivindade,
    this.atributosPrioritarios = const [],
    this.periciasSugeridas = const [],
    required this.dicaInicial,
    required this.resumoConceito,
  });

  @override
  List<Object?> get props => [
    racaId,
    racaNome,
    motivoRaca,
    classeId,
    classeNome,
    caminhoSugerido,
    motivoClasse,
    origemId,
    origemNome,
    motivoOrigem,
    divindadeId,
    divindadeNome,
    poderConcedidoSugerido,
    motivoDivindade,
    atributosPrioritarios,
    periciasSugeridas,
    dicaInicial,
    resumoConceito,
  ];
}
