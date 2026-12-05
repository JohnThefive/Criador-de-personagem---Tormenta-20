import 'dart:collection';
import 'package:flutter/foundation.dart';
import '../../../core/database/compendium_database.dart';
import '../../../core/database/json_parse_helpers.dart';
import '../../entities/equipamento/protecao.dart';

class BancoDeArmaduras {
  static List<Protecao> _dados = [];
  static final Map<String, Protecao> _indexPorChave = {};

  static void _reconstruirIndex() {
    _indexPorChave.clear();
    for (final p in _dados) {
      final k = p.key.trim().toUpperCase();
      _indexPorChave[k] = p;
      if (k == 'ARMADURA_DE_COURO') {
        _indexPorChave['ARMADURA_COURO'] = p;
      }
    }
  }

  static Future<void> carregar() async {
    try {
      final armRows = await CompendiumDatabase.queryByBooks(
        'armaduras',
        orderBy: 'name ASC',
      );
      final escRows = await CompendiumDatabase.queryByBooks(
        'escudos',
        orderBy: 'name ASC',
      );

      final lista = <Protecao>[];

      for (final row in armRows) {
        final id = (row['id'] ?? '').toString().trim();
        final cat = (row['category'] ?? 'leve').toString().trim().toLowerCase();
        lista.add(
          Protecao(
            key: id.toUpperCase(),
            nome: (row['name'] ?? id).toString(),
            descricao: (row['description'] ?? '').toString(),
            precoEmTibares: JsonParseHelpers.toInt(row['price']) ?? 0,
            bonusDefesa: JsonParseHelpers.toInt(row['defense_bonus']) ?? 0,
            penalidadeArmadura:
                JsonParseHelpers.toInt(row['armor_penalty']) ?? 0,
            espacos: (JsonParseHelpers.toDouble(row['weight']) ?? 2.0)
                .ceil()
                .clamp(1, 10),
            tipo: cat == 'pesada'
                ? TipoProtecao.armaduraPesada
                : TipoProtecao.armaduraLeve,
          ),
        );
      }

      for (final row in escRows) {
        final id = (row['id'] ?? '').toString().trim();
        final isPesado = id.toLowerCase().contains('pesado');
        lista.add(
          Protecao(
            key: id.toUpperCase(),
            nome: (row['name'] ?? id).toString(),
            descricao: (row['description'] ?? '').toString(),
            precoEmTibares: JsonParseHelpers.toInt(row['price']) ?? 0,
            bonusDefesa: JsonParseHelpers.toInt(row['defense_bonus']) ?? 0,
            penalidadeArmadura:
                JsonParseHelpers.toInt(row['armor_penalty']) ?? 0,
            espacos: (JsonParseHelpers.toDouble(row['weight']) ?? 1.0)
                .ceil()
                .clamp(1, 10),
            tipo: isPesado
                ? TipoProtecao.escudoPesado
                : TipoProtecao.escudoLeve,
            danoAtaque: isPesado ? '1d6' : '1d4',
          ),
        );
      }

      _dados = lista;
      _reconstruirIndex();
    } catch (e, stack) {
      debugPrint('Erro ao carregar armaduras/escudos do SQLite: $e\n$stack');
      assert(false, 'Erro ao carregar armaduras/escudos do SQLite: $e');
    }
  }

  @visibleForTesting
  static void carregarParaTestes(List<Protecao> protecoes) {
    _dados = List.from(protecoes);
    _reconstruirIndex();
  }

  static List<Protecao> get todas => UnmodifiableListView(_dados);

  static List<Protecao> armadurasPorTipo(TipoProtecao tipo) =>
      _dados.where((p) => p.tipo == tipo).toList();

  static List<Protecao> armadurasLeves() =>
      armadurasPorTipo(TipoProtecao.armaduraLeve);

  static List<Protecao> armadurasPesadas() =>
      armadurasPorTipo(TipoProtecao.armaduraPesada);

  static List<Protecao> escudos() => _dados.where((p) => p.ehEscudo).toList();

  static Protecao? getByKey(String key) =>
      _indexPorChave[key.trim().toUpperCase()];
}
