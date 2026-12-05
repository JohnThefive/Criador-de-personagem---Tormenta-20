import 'dart:collection';
import 'package:flutter/foundation.dart';
import '../../../core/database/compendium_database.dart';
import '../../../core/database/json_parse_helpers.dart';
import '../../entities/personagem/pericias.dart';

class BancoDePericias {
  static List<Pericia> _todas = [];
  static final Map<String, Pericia> _indexPorKey = {};

  static const Set<String> _exigemFerramenta = {'CURA', 'LADINAGEM', 'OFICIO'};

  static const List<({String key, String label})> _oficiosEspecializados = [
    (key: 'OFICIO_ALQUIMISTA', label: 'Ofício (Alquimista)'),
    (key: 'OFICIO_ARMEIRO', label: 'Ofício (Armeiro)'),
    (key: 'OFICIO_ARTESANATO', label: 'Ofício (Artesanato)'),
    (key: 'OFICIO_COZINHEIRO', label: 'Ofício (Culinária)'),
    (key: 'OFICIO_ENGENHOQUEIRO', label: 'Ofício (Engenhoqueiro)'),
    (key: 'OFICIO_ESCRIBA', label: 'Ofício (Escriba)'),
  ];

  static List<Pericia> get todas => UnmodifiableListView(_todas);

  static void _reconstruirIndex() {
    _indexPorKey.clear();
    for (final p in _todas) {
      _indexPorKey[p.key] = p;
      _indexPorKey[p.key.toUpperCase()] = p;
      _indexPorKey[p.key.toLowerCase()] = p;
    }
  }

  /// Injeção de dados em testes unitários
  @visibleForTesting
  static void carregarParaTestes(List<Pericia> pericias) {
    _todas = List.from(pericias);
    _reconstruirIndex();
  }

  /// Carrega todas as perícias da tabela `pericias` do `tormenta20.sqlite3`.
  static Future<void> carregarPericias() async {
    try {
      final rows = await CompendiumDatabase.queryByBooks(
        'pericias',
        orderBy: 'name ASC',
      );

      final lista = <Pericia>[];
      Pericia? oficioBase;

      for (final row in rows) {
        final key = (row['id'] ?? '').toString().trim().toUpperCase();
        final uses = JsonParseHelpers.decodeMapList(row['uses']);
        final acoes = uses
            .map((u) => (u['name'] ?? '').toString().trim())
            .where((s) => s.isNotEmpty)
            .join(', ');

        final pericia = Pericia(
          key: key,
          label: (row['name'] ?? key).toString(),
          atributoChave: (row['atributo'] ?? 'INT').toString().toUpperCase(),
          somenteTreinada: JsonParseHelpers.toBool(row['trained_only']),
          penalidadeArmadura: JsonParseHelpers.toBool(row['armor_penalty']),
          descricao: (row['description'] ?? '').toString(),
          acoesExecutadas: acoes.isEmpty ? 'Uso geral da perícia.' : acoes,
          exigeFerramenta: _exigemFerramenta.contains(key),
        );
        lista.add(pericia);
        if (key == 'OFICIO') oficioBase = pericia;
      }

      for (final esp in _oficiosEspecializados) {
        lista.add(
          Pericia(
            key: esp.key,
            label: esp.label,
            atributoChave: oficioBase?.atributoChave ?? 'INT',
            somenteTreinada: true,
            penalidadeArmadura: false,
            descricao:
                oficioBase?.descricao ??
                'Você é treinado em uma profissão ou arte específica.',
            acoesExecutadas:
                oficioBase?.acoesExecutadas ?? 'Fabricar, Sustento.',
            exigeFerramenta: true,
          ),
        );
      }

      _todas = lista;
      _reconstruirIndex();
    } catch (e, stack) {
      debugPrint('Erro ao carregar pericias do SQLite: $e\n$stack');
      assert(false, 'Erro ao carregar pericias do SQLite: $e');
    }
  }

  static Pericia getByKey(String key) {
    final p =
        _indexPorKey[key] ??
        _indexPorKey[key.toUpperCase()] ??
        _indexPorKey[key.toLowerCase()];
    if (p != null) return p;

    return const Pericia(
      key: 'UNKNOWN',
      label: 'Desconhecida',
      atributoChave: 'INT',
      somenteTreinada: false,
      penalidadeArmadura: false,
      descricao: 'Perícia não encontrada.',
      acoesExecutadas: 'Nenhuma',
    );
  }
}
