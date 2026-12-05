import 'dart:collection';
import 'package:flutter/foundation.dart';
import '../../../core/database/compendium_database.dart';
import '../../../core/database/json_parse_helpers.dart';
import '../../entities/personagem/origem.dart';
import '../../entities/personagem/poder.dart';
import 'call_pericias.dart';
import 'call_poderes.dart';

class BancoDeOrigens {
  static List<Origem> _dados = [];
  static final Map<String, Origem> _indexPorId = {};
  static final Map<String, Origem> _indexPorNome = {};
  static Map<String, Poder> _catalogoHabilidadesUnicas = {};

  static String _norm(String raw) {
    const com = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
    const sem = 'aaaaaeeeeiiiiooooouuuucn';
    var s = raw.trim().toLowerCase();
    for (var i = 0; i < com.length; i++) {
      s = s.replaceAll(com[i], sem[i]);
    }
    return s;
  }

  static void _reconstruirIndex() {
    _indexPorId.clear();
    _indexPorNome.clear();
    for (final o in _dados) {
      final idLower = o.id.trim().toLowerCase();
      _indexPorId[idLower] = o;
      _indexPorNome[o.nome.trim().toLowerCase()] = o;
      if (idLower == 'assistente_de_laboratorio') {
        _indexPorId['assistente_de_alquimista'] = o;
      }
      if (idLower == 'amigo_dos_animais') {
        _indexPorId['amigo_animais'] = o;
      }
    }
  }

  static String _resolverPericiaKey(String nomeBruto) {
    final alvo = _norm(nomeBruto);
    for (final p in BancoDePericias.todas) {
      if (_norm(p.label) == alvo || p.key.toLowerCase() == alvo) {
        return p.key;
      }
    }
    final semParen = alvo.split('(').first.trim();
    for (final p in BancoDePericias.todas) {
      if (_norm(p.label) == semParen || p.key.toLowerCase() == semParen) {
        return p.key;
      }
    }
    return alvo.replaceAll(RegExp(r'[^a-z0-9]+'), '_').toUpperCase();
  }

  /// Carrega habilidades únicas de origem e origens diretamente do SQLite.
  static Future<void> carregar() async {
    await BancoDePoderesGerais.carregar();
    if (BancoDePericias.todas.isEmpty) {
      await BancoDePericias.carregarPericias();
    }

    try {
      final habRows = await CompendiumDatabase.queryByBooks(
        'poderes',
        extraWhere: "type = 'habilidade_unica_origem'",
        orderBy: 'name ASC',
      );
      final mapaHabs = <String, Poder>{};
      final mapaHabsPorNome = <String, Poder>{};
      for (final row in habRows) {
        final poder = Poder.fromSqliteRow(row);
        mapaHabs[poder.key.trim().toLowerCase()] = poder;
        mapaHabsPorNome[_norm(poder.nome)] = poder;
      }
      _catalogoHabilidadesUnicas = mapaHabs;

      final origRows = await CompendiumDatabase.queryByBooks(
        'origens',
        orderBy: 'name ASC',
      );

      final listaCombate = BancoDePoderesGerais.poderesCombate;
      final listaTormenta = BancoDePoderesGerais.poderesTormenta;

      _dados = origRows.map((row) {
        final id = (row['id'] ?? '').toString().trim().toLowerCase();
        final nome = (row['name'] ?? id).toString();
        final desc = (row['description'] ?? '').toString();
        final itemsRaw = JsonParseHelpers.decodeList(row['items']);
        final itens = itemsRaw
            .map((it) {
              if (it is Map) return (it['text'] ?? '').toString().trim();
              return it.toString().trim();
            })
            .where((s) => s.isNotEmpty)
            .toList();

        final benefits = JsonParseHelpers.decodeMap(row['benefits']);
        final specialText = benefits['special']?.toString().trim();
        final rawSkills = JsonParseHelpers.decodeStringList(benefits['skills']);
        var periciasOpcoes = rawSkills
            .map(_resolverPericiaKey)
            .toSet()
            .toList();

        final uniqueId = (row['unique_power'] ?? '')
            .toString()
            .trim()
            .toLowerCase();
        final poderUnico =
            mapaHabs[uniqueId] ??
            const Poder(key: '', nome: '', descricao: '');

        final rawPowers = JsonParseHelpers.decodeStringList(benefits['powers']);
        var livreCombate = false;
        var livreTormenta = false;
        final geraisIds = <String>[];
        final geraisResolvidos = <Poder>[];
        final vistos = <String>{};

        void addPoder(Poder p) {
          final k = p.key.trim().toLowerCase();
          if (k.isNotEmpty && vistos.add(k)) {
            geraisResolvidos.add(p);
          }
        }

        if (id == 'amnesico') {
          // Amnésico: recebe Lembranças Graduais + 1 perícia e 1 poder geral à escolha (com o mestre)
          periciasOpcoes = BancoDePericias.todas.map((p) => p.key).toList();
          for (final p in BancoDePoderesGerais.todos) {
            addPoder(p);
          }
        }

        for (final pNome in rawPowers) {
          final normP = _norm(pNome);
          if (normP.contains('poder de combate')) {
            livreCombate = true;
            continue;
          }
          if (normP.contains('poder da tormenta')) {
            livreTormenta = true;
            continue;
          }
          if (poderUnico.key.isNotEmpty &&
              (normP == _norm(poderUnico.nome) || normP == poderUnico.key)) {
            continue;
          }
          final found =
              BancoDePoderesGerais.getByKey(pNome) ?? mapaHabsPorNome[normP];
          if (found != null) {
            geraisIds.add(found.key);
            addPoder(found);
          }
        }

        if (livreCombate) {
          for (final p in listaCombate) {
            addPoder(p);
          }
        }
        if (livreTormenta) {
          for (final p in listaTormenta) {
            addPoder(p);
          }
        }

        return Origem(
          id: id,
          nome: nome,
          descricao: desc,
          itensIniciais: itens,
          periciasOpcoes: periciasOpcoes,
          poderesGeraisOpcoesIds: geraisIds,
          poderUnicoId: poderUnico.key,
          escolhaLivrePoderCombate: livreCombate,
          escolhaLivrePoderTormenta: livreTormenta,
          qtdBeneficiosEscolha: id == 'amnesico' ? 3 : 2,
          beneficiosEspeciais:
              (specialText != null && specialText.isNotEmpty)
              ? specialText
              : null,
          poderesGeraisOpcoes: geraisResolvidos,
          poderUnico: poderUnico,
        );
      }).toList();

      _reconstruirIndex();
    } catch (e, stack) {
      debugPrint('Erro ao carregar origens do SQLite: $e\n$stack');
      assert(false, 'Erro ao carregar origens do SQLite: $e');
    }
  }

  @visibleForTesting
  static void carregarParaTestes(
    List<Origem> origens, {
    Map<String, Poder>? catalogoHabilidades,
  }) {
    _dados = List.from(origens);
    if (catalogoHabilidades != null) {
      _catalogoHabilidadesUnicas = Map.from(catalogoHabilidades);
    }
    _reconstruirIndex();
  }

  static List<Origem> get todas => UnmodifiableListView(_dados);
  static bool get estaCarregado => _dados.isNotEmpty;

  static Origem? getById(String id) => _indexPorId[id.trim().toLowerCase()];
  static Origem? getByNome(String nome) =>
      _indexPorNome[nome.trim().toLowerCase()];

  static Poder? getHabilidadeUnica(String key) {
    final norm = key.trim().toLowerCase();
    return _catalogoHabilidadesUnicas[norm] ??
        _catalogoHabilidadesUnicas[norm.replaceAll('-', '_')];
  }
}
