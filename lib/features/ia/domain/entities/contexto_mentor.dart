import 'dart:convert';

import 'package:equatable/equatable.dart';

/// Poder já validado pelo motor de regras (`PoderValidadorService`) como legal
/// para escolha no nível atual.
class CandidatoPoderLegal extends Equatable {
  final String key;
  final String nome;
  final String categoria;
  final String resumoCurto;

  const CandidatoPoderLegal({
    required this.key,
    required this.nome,
    required this.categoria,
    required this.resumoCurto,
  });

  @override
  List<Object?> get props => [key, nome, categoria, resumoCurto];
}

/// Contexto mínimo e puramente do jogador para sugestão de poderes no Level Up (RF-IA1).
class ContextoMentorLevelUp extends Equatable {
  final String personagemId;
  final String classeId;
  final String classeNome;
  final int nivelClasse;
  final int nivelTotal;
  final String racaNome;
  final String? caminhoNome;
  final Map<String, int> atributos;
  final List<String> poderesPossuidos;
  final List<String> magiasPossuidas;
  final int poderesPendentes;
  final String objetivo;
  final List<CandidatoPoderLegal> candidatosLegais;

  const ContextoMentorLevelUp({
    required this.personagemId,
    required this.classeId,
    required this.classeNome,
    required this.nivelClasse,
    required this.nivelTotal,
    required this.racaNome,
    this.caminhoNome,
    required this.atributos,
    required this.poderesPossuidos,
    this.magiasPossuidas = const [],
    required this.poderesPendentes,
    required this.objetivo,
    required this.candidatosLegais,
  });

  /// Hash determinístico do estado de evolução da ficha para `PropostaAgente.baseStateHash`.
  String calcularStateHash() {
    final poderesOrd = List<String>.from(poderesPossuidos)..sort();
    final chavesLegais = candidatosLegais.map((c) => c.key).toList()..sort();
    final payload = jsonEncode({
      'id': personagemId,
      'classeId': classeId,
      'nvClasse': nivelClasse,
      'nvTotal': nivelTotal,
      'pendentes': poderesPendentes,
      'possuidos': poderesOrd,
      'legais': chavesLegais,
    });
    return _fnv1a64Hex(utf8.encode(payload));
  }

  static String _fnv1a64Hex(List<int> bytes) {
    int h1 = 0x811c9dc5;
    int h2 = 0x811c9dc5;
    for (int i = 0; i < bytes.length; i++) {
      final b = bytes[i];
      if (i.isEven) {
        h1 = ((h1 ^ b) * 0x01000193) & 0xFFFFFFFF;
      } else {
        h2 = ((h2 ^ b) * 0x01000193) & 0xFFFFFFFF;
      }
    }
    return 'mentor_${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}';
  }

  @override
  List<Object?> get props => [
    personagemId,
    classeId,
    classeNome,
    nivelClasse,
    nivelTotal,
    racaNome,
    caminhoNome,
    atributos,
    poderesPossuidos,
    magiasPossuidas,
    poderesPendentes,
    objetivo,
    candidatosLegais,
  ];
}

class SugestaoPoderMentor extends Equatable {
  final String poderKey;
  final String nome;
  final String motivo;
  final String? sinergia;

  const SugestaoPoderMentor({
    required this.poderKey,
    required this.nome,
    required this.motivo,
    this.sinergia,
  });

  @override
  List<Object?> get props => [poderKey, nome, motivo, sinergia];
}

class SugestaoBuildLevelUp extends Equatable {
  final String classeId;
  final String objetivo;
  final List<SugestaoPoderMentor> escolhas;

  const SugestaoBuildLevelUp({
    required this.classeId,
    required this.objetivo,
    required this.escolhas,
  });

  @override
  List<Object?> get props => [classeId, objetivo, escolhas];
}
