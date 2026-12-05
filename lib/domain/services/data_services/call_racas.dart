import 'dart:collection';
import 'package:flutter/foundation.dart';
import '../../../core/database/compendium_database.dart';
import '../../../core/database/json_parse_helpers.dart';
import '../../entities/personagem/raca.dart';

class BancoDeRacas {
  static List<Raca> _dados = [];
  static final Map<String, Raca> _indexPorId = {};
  static final Map<String, Raca> _indexPorNome = {};

  static const Map<String, String> _attrMap = {
    'forca': 'FOR',
    'for': 'FOR',
    'destreza': 'DES',
    'des': 'DES',
    'constituicao': 'CON',
    'con': 'CON',
    'inteligencia': 'INT',
    'int': 'INT',
    'sabedoria': 'SAB',
    'sab': 'SAB',
    'carisma': 'CAR',
    'car': 'CAR',
  };

  static const Map<String, String> _iconesPorRaca = {
    'humano': 'racas/humano',
    'anao': 'racas/anao',
    'dahllan': 'racas/dahllan',
    'elfo': 'racas/elfo',
    'goblin': 'racas/goblin',
    'lefou': 'racas/lefou',
    'minotauro': 'racas/minotauro',
    'qareen': 'racas/qareen',
    'golem': 'racas/golem',
    'hynne': 'racas/hynne',
    'kliren': 'racas/kliren',
    'medusa': 'racas/medusa',
    'osteon': 'racas/osteon',
    'sereia_tritao': 'racas/sereia_tritao',
    'silfide': 'racas/silfide',
    'aggelus': 'racas/suraggel_aggelus',
    'sulfure': 'racas/suraggel_sulfure',
    'trog': 'racas/trog',
  };

  static const Set<String> _racasFlexiveis = {
    'humano',
    'lefou',
    'osteon',
    'sereia_tritao',
  };

  static const Map<String, List<String>> _atributosBloqueadosPorRaca = {
    'lefou': ['CAR'],
    'osteon': ['CON'],
  };

  static void _reconstruirIndex() {
    _indexPorId.clear();
    _indexPorNome.clear();
    for (final r in _dados) {
      final idLower = r.id.trim().toLowerCase();
      _indexPorId[idLower] = r;
      _indexPorNome[r.nome.trim().toLowerCase()] = r;
      if (idLower == 'aggelus') _indexPorId['suraggel_aggelus'] = r;
      if (idLower == 'sulfure') _indexPorId['suraggel_sulfure'] = r;
    }
  }

  /// Carrega o catálogo de raças a partir da tabela `racas` + `poderes` do SQLite.
  static Future<void> carregar() async {
    try {
      final rows = await CompendiumDatabase.queryByBooks(
        'racas',
        orderBy: 'name ASC',
      );
      final poderRows = await CompendiumDatabase.queryByBooks(
        'poderes',
        extraWhere: "type = 'habilidade_de_raca'",
      );

      final habsPorId = <String, ({String nome, String desc})>{};
      for (final p in poderRows) {
        final pid = (p['id'] ?? '').toString().trim().toLowerCase();
        if (pid.isEmpty) continue;
        habsPorId[pid] = (
          nome: (p['name'] ?? pid).toString(),
          desc: (p['description'] ?? '').toString(),
        );
      }

      _dados = rows.map((row) {
        final id = (row['id'] ?? '').toString().trim().toLowerCase();
        final rawBonuses = JsonParseHelpers.decodeIntMap(
          row['attribute_bonuses'],
        );
        final mods = <String, int>{};
        rawBonuses.forEach((k, v) {
          final sigla = _attrMap[k.trim().toLowerCase()];
          if (sigla != null) mods[sigla] = v;
        });

        final habIds = JsonParseHelpers.decodeStringList(
          row['racial_abilities'],
        );
        final habsMap = <String, String>{};
        for (final hid in habIds) {
          final resolved = habsPorId[hid.trim().toLowerCase()];
          if (resolved != null) {
            habsMap[resolved.nome] = resolved.desc;
          } else {
            habsMap[hid] = '';
          }
        }

        final ehFlexivel =
            row['chosen_attribute_bonus'] != null ||
            _racasFlexiveis.contains(id);

        final sizeRaw = (row['size'] ?? 'médio').toString().trim().toLowerCase();
        final tamanhoPadrao = switch (sizeRaw) {
          'minúsculo' || 'minusculo' => 'Minúsculo',
          'pequeno' => 'Pequeno',
          'grande' => 'Grande',
          _ => 'Médio',
        };

        return Raca(
          id: id,
          nome: Raca.normalizarNome(id, (row['name'] ?? id).toString()),
          descricaoRaca: (row['description'] ?? '').toString(),
          icone: _iconesPorRaca[id] ?? 'player',
          modificadores: mods,
          habilidadesRaca: habsMap,
          ehFlexivel: ehFlexivel,
          atributosBloqueados: _atributosBloqueadosPorRaca[id] ?? const [],
          tamanhoPadrao: tamanhoPadrao,
        );
      }).toList();

      _reconstruirIndex();
    } catch (e, stack) {
      debugPrint('Erro ao carregar racas do SQLite: $e\n$stack');
      assert(false, 'Erro ao carregar racas do SQLite: $e');
    }
  }

  @visibleForTesting
  static void carregarParaTestes(List<Raca> racas) {
    _dados = List.from(racas);
    _reconstruirIndex();
  }

  static List<Raca> get todas => UnmodifiableListView(_dados);
  static bool get estaCarregado => _dados.isNotEmpty;

  static Raca? getById(String id) => _indexPorId[id.trim().toLowerCase()];
  static Raca? getByNome(String nome) =>
      _indexPorNome[nome.trim().toLowerCase()];
}
