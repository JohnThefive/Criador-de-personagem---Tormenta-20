import 'dart:convert';

import 'package:equatable/equatable.dart';

enum DificuldadeEncontro {
  facil('Fácil', -1.0),
  medio('Médio', 0.0),
  dificil('Difícil', 1.0),
  chefe('Chefe', 2.0);

  final String rotulo;
  final double deltaNd;

  const DificuldadeEncontro(this.rotulo, this.deltaNd);
}

enum TipoRascunhoNarrativo {
  cena('Cena / Ambientação'),
  handout('Handout / Carta'),
  npc('Gancho de NPC'),
  checklist('Checklist de Sessão');

  final String rotulo;

  const TipoRascunhoNarrativo(this.rotulo);
}

/// Resumo compacto de uma criatura do bestiário pré-filtrada para o Co-Mestre (RF-IA3).
class CandidatoAmeacaBestiario extends Equatable {
  final String id;
  final String nome;
  final String ndTexto;
  final double ndNumerico;
  final String regiao;
  final String papel;
  final String tipoCriatura;

  const CandidatoAmeacaBestiario({
    required this.id,
    required this.nome,
    required this.ndTexto,
    required this.ndNumerico,
    required this.regiao,
    required this.papel,
    required this.tipoCriatura,
  });

  @override
  List<Object?> get props => [
    id,
    nome,
    ndTexto,
    ndNumerico,
    regiao,
    papel,
    tipoCriatura,
  ];
}

/// Contexto exclusivo do Mestre para geração de encontro por orçamento de ND (RF-IA3).
class ContextoEncontroCoMestre extends Equatable {
  final String sessaoId;
  final int qtdJogadores;
  final double nivelMedioGrupo;
  final int? pvMedioGrupo;
  final int? defesaMediaGrupo;
  final DificuldadeEncontro dificuldade;
  final String? regiaoFiltro;
  final String tema;
  final List<CandidatoAmeacaBestiario> candidatosBestiario;

  const ContextoEncontroCoMestre({
    required this.sessaoId,
    required this.qtdJogadores,
    required this.nivelMedioGrupo,
    this.pvMedioGrupo,
    this.defesaMediaGrupo,
    this.dificuldade = DificuldadeEncontro.medio,
    this.regiaoFiltro,
    required this.tema,
    required this.candidatosBestiario,
  });

  String calcularStateHash() {
    final idsOrd = candidatosBestiario.map((c) => c.id).toList()..sort();
    final payload = jsonEncode({
      'sessaoId': sessaoId,
      'jogadores': qtdJogadores,
      'nivel': nivelMedioGrupo,
      'dif': dificuldade.name,
      'regiao': regiaoFiltro,
      'ids': idsOrd,
    });
    return _fnv1a64Hex('comestre_enc_', utf8.encode(payload));
  }

  @override
  List<Object?> get props => [
    sessaoId,
    qtdJogadores,
    nivelMedioGrupo,
    pvMedioGrupo,
    defesaMediaGrupo,
    dificuldade,
    regiaoFiltro,
    tema,
    candidatosBestiario,
  ];
}

class ItemEncontroSugerido extends Equatable {
  final String ameacaId;
  final String nome;
  final String ndTexto;
  final double ndNumerico;
  final int quantidade;
  final String? papelTatico;

  const ItemEncontroSugerido({
    required this.ameacaId,
    required this.nome,
    required this.ndTexto,
    required this.ndNumerico,
    required this.quantidade,
    this.papelTatico,
  });

  ItemEncontroSugerido copyWith({int? quantidade}) => ItemEncontroSugerido(
    ameacaId: ameacaId,
    nome: nome,
    ndTexto: ndTexto,
    ndNumerico: ndNumerico,
    quantidade: quantidade ?? this.quantidade,
    papelTatico: papelTatico,
  );

  @override
  List<Object?> get props => [
    ameacaId,
    nome,
    ndTexto,
    ndNumerico,
    quantidade,
    papelTatico,
  ];
}

class SugestaoEncontroCoMestre extends Equatable {
  final double ndAlvo;
  final double ndEfetivoCalculado;
  final String ambientacao;
  final String? dicaConducao;
  final String? perigoAmbiental;
  final String? tesouroSugerido;
  final List<ItemEncontroSugerido> itens;

  const SugestaoEncontroCoMestre({
    required this.ndAlvo,
    required this.ndEfetivoCalculado,
    required this.ambientacao,
    this.dicaConducao,
    this.perigoAmbiental,
    this.tesouroSugerido,
    required this.itens,
  });

  @override
  List<Object?> get props => [
    ndAlvo,
    ndEfetivoCalculado,
    ambientacao,
    dicaConducao,
    perigoAmbiental,
    tesouroSugerido,
    itens,
  ];
}

/// Contexto exclusivo do Mestre para rascunhos de notas/handouts privados (RF-IA4).
class ContextoNotaCoMestre extends Equatable {
  final String sessaoId;
  final String aventuraNome;
  final String resumoGrupo;
  final TipoRascunhoNarrativo tipo;
  final String tema;

  const ContextoNotaCoMestre({
    required this.sessaoId,
    required this.aventuraNome,
    required this.resumoGrupo,
    required this.tipo,
    required this.tema,
  });

  String calcularStateHash() {
    final payload = jsonEncode({
      'sessaoId': sessaoId,
      'aventura': aventuraNome,
      'tipo': tipo.name,
    });
    return _fnv1a64Hex('comestre_nota_', utf8.encode(payload));
  }

  @override
  List<Object?> get props => [
    sessaoId,
    aventuraNome,
    resumoGrupo,
    tipo,
    tema,
  ];
}

/// Rascunho gerado pelo Co-Mestre (RF-IA4). Invariante I5: sempre nasce `somenteMestre = true`.
class RascunhoNarrativoMestre extends Equatable {
  final TipoRascunhoNarrativo tipo;
  final String titulo;
  final String conteudo;
  final List<String> itensChecklist;
  final bool somenteMestre;

  const RascunhoNarrativoMestre({
    required this.tipo,
    required this.titulo,
    required this.conteudo,
    this.itensChecklist = const [],
  }) : somenteMestre = true;

  @override
  List<Object?> get props => [
    tipo,
    titulo,
    conteudo,
    itensChecklist,
    somenteMestre,
  ];
}

String _fnv1a64Hex(String prefixo, List<int> bytes) {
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
  return '$prefixo${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}';
}
