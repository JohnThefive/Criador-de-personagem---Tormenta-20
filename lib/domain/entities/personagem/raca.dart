import 'package:flutter/widgets.dart';
import '../../../helpers/icone_rpg_helper.dart';

class Raca {
  final String id;
  final String nome;

  // Campos visuais e lore
  final String descricaoRaca;
  final String icone; // Chave do ícone serializável (ex: "axe", "clover")

  // Mapa de modificadores fixos. Ex: {'CON': 2, 'SAB': 1, 'DES': -1} para Anão
  final Map<String, int> modificadores;

  // Map de habilidades - "Nome: descrição"
  // Ex: {"Visão no Escuro": "Você enxerga no escuro a até 15m..."}
  final Map<String, String> habilidadesRaca;

  // Flags para raças que modificam muitos atributos e habilidades complexas
  final bool ehFlexivel;

  // Raças que possuem penalidades complexas
  final List<String> atributosBloqueados;

  // Tamanho padrão da raça no T20 JdA ('Minúsculo', 'Pequeno', 'Médio')
  final String tamanhoPadrao;

  const Raca({
    required this.id,
    required this.nome,
    required this.descricaoRaca,
    required this.icone,
    required this.modificadores,
    this.habilidadesRaca = const {},
    this.ehFlexivel = false,
    this.atributosBloqueados = const [],
    this.tamanhoPadrao = 'Médio',
  });

  /// Getter que resolve a chave de texto para o IconData vetorial correspondente
  IconData get iconeRaca => IconeRpgHelper.obterIcone(icone);

  static String normalizarNome(String id, String nomeRaw) {
    final lower = id.trim().toLowerCase();
    final nomeLower = nomeRaw.trim().toLowerCase();
    if (lower == 'aggelus' || nomeLower == 'aggelus') {
      return 'Suraggel (Aggelus)';
    }
    if (lower == 'sulfure' || nomeLower == 'sulfure') {
      return 'Suraggel (Sulfure)';
    }
    return nomeRaw;
  }

  factory Raca.fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String? ?? '';
    return Raca(
      id: id,
      nome: normalizarNome(id, json['nome'] as String? ?? ''),
      descricaoRaca: json['descricaoRaca'] as String? ?? '',
      icone: json['icone'] as String? ?? 'player',
      modificadores:
          (json['modificadores'] as Map<String, dynamic>?)?.map(
            (k, v) => MapEntry(k, (v as num).toInt()),
          ) ??
          {},
      habilidadesRaca:
          (json['habilidadesRaca'] as Map<String, dynamic>?)?.map(
            (k, v) => MapEntry(k, v.toString()),
          ) ??
          {},
      ehFlexivel: json['ehFlexivel'] as bool? ?? false,
      atributosBloqueados:
          (json['atributosBloqueados'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      tamanhoPadrao: json['tamanhoPadrao'] as String? ?? 'Médio',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'nome': nome,
    'descricaoRaca': descricaoRaca,
    'icone': icone,
    'modificadores': modificadores,
    'habilidadesRaca': habilidadesRaca,
    'ehFlexivel': ehFlexivel,
    'atributosBloqueados': atributosBloqueados,
    'tamanhoPadrao': tamanhoPadrao,
  };
}
