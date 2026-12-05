import 'dart:collection';
import 'package:flutter/foundation.dart';
import '../../../core/database/compendium_database.dart';
import '../../entities/habilidades_complexas/golpe_pessoal.dart';

class BancoDeEfeitosGolpePessoal {
  static List<EfeitoGolpePessoal> _dados = [];
  static final Map<String, EfeitoGolpePessoal> _indexPorChave = {};

  static void _reconstruirIndex() {
    _indexPorChave.clear();
    for (final e in _dados) {
      _indexPorChave[e.key.trim().toUpperCase()] = e;
    }
  }

  static Future<void> carregar() async {
    try {
      final decoded = await CompendiumDatabase.loadSubsistemaJson(
        'efeitos_golpe_pessoal',
      );
      if (decoded is List) {
        _dados = decoded
            .map(
              (item) => EfeitoGolpePessoal.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList();
        _reconstruirIndex();
      }
    } catch (e, stack) {
      debugPrint('Erro ao carregar efeitos_golpe_pessoal do SQLite: $e\n$stack');
      assert(false, 'Erro ao carregar efeitos_golpe_pessoal do SQLite: $e');
    }
  }

  static List<EfeitoGolpePessoal> get todos => UnmodifiableListView(_dados);

  @visibleForTesting
  static void carregarParaTestes(List<EfeitoGolpePessoal> efeitos) {
    _dados = List.from(efeitos);
    _reconstruirIndex();
  }

  static EfeitoGolpePessoal? getByKey(String key) {
    return _indexPorChave[key.trim().toUpperCase()];
  }

  static List<EfeitoGolpePessoal> get vantagens =>
      todos.where((e) => e.ehVantagem).toList();

  static List<EfeitoGolpePessoal> get desvantagens =>
      todos.where((e) => e.ehDesvantagem).toList();
}
