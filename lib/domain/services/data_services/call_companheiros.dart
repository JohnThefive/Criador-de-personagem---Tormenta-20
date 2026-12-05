import 'dart:collection';
import 'package:flutter/foundation.dart';
import '../../../core/database/compendium_database.dart';
import '../../entities/habilidades_complexas/companheiro_animal.dart';

class BancoDeCompanheiros {
  static List<TipoCompanheiroAnimal> _dados = [];
  static final Map<String, TipoCompanheiroAnimal> _indexPorChave = {};

  static void _reconstruirIndex() {
    _indexPorChave.clear();
    for (final c in _dados) {
      _indexPorChave[c.key.trim().toUpperCase()] = c;
    }
  }

  static Future<void> carregar() async {
    try {
      final decoded = await CompendiumDatabase.loadSubsistemaJson(
        'tipos_companheiro_animal',
      );
      if (decoded is Map) {
        final tipos = decoded['tipos'] as List? ?? const [];
        _dados = tipos
            .map(
              (item) => TipoCompanheiroAnimal.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList();
        _reconstruirIndex();
      }
    } catch (e, stack) {
      debugPrint(
        'Erro ao carregar tipos_companheiro_animal do SQLite: $e\n$stack',
      );
      assert(false, 'Erro ao carregar tipos_companheiro_animal do SQLite: $e');
    }
  }

  static List<TipoCompanheiroAnimal> get todos => UnmodifiableListView(_dados);

  @visibleForTesting
  static void carregarParaTestes(List<TipoCompanheiroAnimal> tipos) {
    _dados = List.from(tipos);
    _reconstruirIndex();
  }

  static TipoCompanheiroAnimal? getByKey(String key) {
    return _indexPorChave[key.trim().toUpperCase()];
  }
}
