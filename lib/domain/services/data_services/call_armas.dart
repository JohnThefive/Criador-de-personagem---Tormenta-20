import 'dart:collection';
import 'package:flutter/foundation.dart';
import '../../../core/database/compendium_database.dart';
import '../../../core/database/json_parse_helpers.dart';
import '../../entities/equipamento/arma.dart';

class BancoDeArmas {
  static List<Arma> _dados = [];
  static final Map<String, Arma> _indexPorChave = {};

  static void _reconstruirIndex() {
    _indexPorChave.clear();
    for (final a in _dados) {
      _indexPorChave[a.key.trim().toUpperCase()] = a;
    }
  }

  static ProficienciaArma _parseProficiencia(String raw) {
    final s = raw.trim().toLowerCase();
    if (s.startsWith('marcia')) return ProficienciaArma.marcial;
    if (s.startsWith('exotic') || s.startsWith('exótic')) {
      return ProficienciaArma.exotica;
    }
    if (s.contains('fogo')) return ProficienciaArma.fogo;
    return ProficienciaArma.simples;
  }

  static ({int margem, int mult}) _parseCritico(String? raw) {
    if (raw == null || raw.trim().isEmpty) return (margem: 20, mult: 2);
    var margem = 20;
    var mult = 2;
    for (final part in raw.toLowerCase().split('/')) {
      final p = part.trim();
      if (p.startsWith('x')) {
        mult = int.tryParse(p.substring(1)) ?? mult;
      } else {
        final v = int.tryParse(p);
        if (v != null && v >= 10 && v <= 20) margem = v;
      }
    }
    return (margem: margem, mult: mult);
  }

  static Future<void> carregar() async {
    try {
      final rows = await CompendiumDatabase.queryByBooks(
        'armas',
        orderBy: 'name ASC',
      );

      const armasLevesT20 = {
        'adaga',
        'espada_curta',
        'foice',
        'machadinha',
        'manopla',
      };

      _dados = rows.map((row) {
        final id = (row['id'] ?? '').toString().trim();
        final idLow = id.toLowerCase();
        final crit = _parseCritico(row['critical']?.toString());
        final range = row['range']?.toString().trim();
        final props = JsonParseHelpers.decodeList(row['properties']);
        final propText = props.map((e) => e.toString().toLowerCase()).join(' ');

        final propriedades = <String>[];
        double? alcanceAtaqueMetros;
        for (final item in props) {
          if (item is String && item.trim().isNotEmpty) {
            final norm = item.trim().toLowerCase();
            if (!propriedades.contains(norm)) propriedades.add(norm);
          } else if (item is Map) {
            if (item['usa_destreza_ataque'] == true &&
                !propriedades.contains('agil')) {
              propriedades.add('agil');
            }
            if (item['alcance_ataque'] != null) {
              alcanceAtaqueMetros = JsonParseHelpers.toDouble(
                item['alcance_ataque'],
              );
            }
            if (item['recarregar'] != null) {
              final tagRecarga = 'recarregar:${item['recarregar']}'.toLowerCase();
              if (!propriedades.contains(tagRecarga)) {
                propriedades.add(tagRecarga);
              }
            }
          }
        }

        final PropositoArma proposito;
        if (propText.contains('arremess') || idLow == 'azagaia' || idLow == 'rede') {
          proposito = PropositoArma.arremesso;
        } else if (range != null &&
            range.isNotEmpty &&
            !range.toLowerCase().contains('corpo')) {
          proposito = PropositoArma.disparo;
        } else {
          proposito = PropositoArma.corpoACorpo;
        }

        final weight = JsonParseHelpers.toDouble(row['weight']) ?? 1.0;
        final EmpunhaduraArma empunhadura;
        if (propText.contains('duas_maos') ||
            propText.contains('duas mãos') ||
            weight >= 2.0) {
          empunhadura = EmpunhaduraArma.duasMaos;
        } else if (armasLevesT20.contains(idLow) ||
            propText.contains('leve') ||
            weight <= 0.5) {
          empunhadura = EmpunhaduraArma.leve;
        } else {
          empunhadura = EmpunhaduraArma.umaMao;
        }

        final String alcanceFinal;
        if (range != null && range.isNotEmpty) {
          alcanceFinal = range;
        } else if (alcanceAtaqueMetros != null) {
          final fmt = alcanceAtaqueMetros == alcanceAtaqueMetros.roundToDouble()
              ? alcanceAtaqueMetros.round().toString()
              : alcanceAtaqueMetros.toString().replaceAll('.', ',');
          alcanceFinal = 'Corpo a corpo (${fmt}m)';
        } else if (propriedades.contains('alongada')) {
          alcanceFinal = 'Corpo a corpo (3m)';
        } else {
          alcanceFinal = 'Corpo a corpo';
        }

        final rawDamage = row['damage']?.toString().trim();
        final danoFinal = (rawDamage == null || rawDamage.isEmpty)
            ? (propText.contains('nao_causa_dano') ? '0d0' : '1d4')
            : rawDamage;

        return Arma(
          key: id.toUpperCase(),
          nome: (row['name'] ?? id).toString(),
          descricao: (row['description'] ?? '').toString(),
          precoTibar: JsonParseHelpers.toInt(row['price']) ?? 0,
          proficiencia: _parseProficiencia((row['category'] ?? 'simples').toString()),
          proposito: proposito,
          empunhadura: empunhadura,
          dano: danoFinal,
          margemAmeaca: crit.margem,
          multiplicadorCritico: crit.mult,
          tipoDano: TipoDanoArma.fromString((row['damage_type'] ?? 'corte').toString()),
          alcance: alcanceFinal,
          propriedades: propriedades,
          espacos: weight.ceil().clamp(1, 10),
        );
      }).toList();

      _reconstruirIndex();
    } catch (e, stack) {
      debugPrint('Erro ao carregar armas do SQLite: $e\n$stack');
      assert(false, 'Erro ao carregar armas do SQLite: $e');
    }
  }

  @visibleForTesting
  static void carregarParaTestes(List<Arma> armas) {
    _dados = List.from(armas);
    _reconstruirIndex();
  }

  static List<Arma> get todas => UnmodifiableListView(_dados);

  static List<Arma> armasPorProficiencia(ProficienciaArma prof) =>
      _dados.where((a) => a.proficiencia == prof).toList();

  static List<Arma> armasSimples() =>
      armasPorProficiencia(ProficienciaArma.simples);

  static List<Arma> armasMarciais() =>
      armasPorProficiencia(ProficienciaArma.marcial);

  static Arma? getByKey(String key) => _indexPorChave[key.trim().toUpperCase()];
}
