import 'dart:collection';
import 'package:flutter/foundation.dart';
import '../../../core/database/compendium_database.dart';
import '../../../core/database/json_parse_helpers.dart';

class ItemCatalogoT20 {
  final String id;
  final String nome;
  final String categoria;
  final double precoTibar;
  final num espacos;
  final String descricao;

  const ItemCatalogoT20({
    required this.id,
    required this.nome,
    required this.categoria,
    required this.precoTibar,
    required this.espacos,
    required this.descricao,
  });
}

/// Catálogo de itens gerais, alquímicos, vestuário, ferramentas, esotéricos,
/// alimentação, animais, veículos e serviços carregado da tabela `itens` do SQLite.
class BancoDeItens {
  static List<ItemCatalogoT20> _todos = [];

  static List<ItemCatalogoT20> get todos => UnmodifiableListView(_todos);
  static bool get estaCarregado => _todos.isNotEmpty;

  static Future<void> carregar() async {
    try {
      final rows = await CompendiumDatabase.queryByBooks(
        'itens',
        orderBy: 'name ASC',
      );
      _todos = rows.map((row) {
        final peso = JsonParseHelpers.toDouble(row['weight']) ?? 1.0;
        final preco = JsonParseHelpers.toDouble(row['price']) ?? 0.0;
        return ItemCatalogoT20(
          id: (row['id'] ?? '').toString().trim(),
          nome: (row['name'] ?? '').toString().trim(),
          categoria: (row['category'] ?? 'aventura').toString().trim().toLowerCase(),
          precoTibar: preco < 0 ? 0.0 : preco,
          espacos: peso % 1 == 0 ? peso.toInt() : peso,
          descricao: (row['description'] ?? '').toString().trim(),
        );
      }).where((i) => i.nome.isNotEmpty).toList();
    } catch (e, stack) {
      debugPrint('Erro ao carregar itens do SQLite: $e\n$stack');
      assert(false, 'Erro ao carregar itens do SQLite: $e');
    }
  }
}
