import 'dart:collection';
import 'package:flutter/foundation.dart';
import '../../../core/database/compendium_database.dart';
import '../../../core/database/json_parse_helpers.dart';
import '../../entities/personagem/divindade.dart';
import '../../entities/personagem/poder.dart';

/// Serviço de divindades do Panteão e poderes concedidos carregado do SQLite.
class BancoDeDivindades {
  static List<Divindade> _dados = [];
  static final Map<String, Divindade> _indexPorId = {};
  static final Map<String, Divindade> _indexPorNome = {};
  static Map<String, Poder> _catalogoPoderes = {};

  static const Map<String, String> _classePluralParaId = {
    'arcanistas': 'arcanista',
    'barbaros': 'barbaro',
    'bárbaros': 'barbaro',
    'bardos': 'bardo',
    'bucaneiros': 'bucaneiro',
    'cacadores': 'cacador',
    'caçadores': 'cacador',
    'cavaleiros': 'cavaleiro',
    'clerigos': 'clerigo',
    'clérigos': 'clerigo',
    'druidas': 'druida',
    'guerreiros': 'guerreiro',
    'inventores': 'inventor',
    'ladinos': 'ladino',
    'lutadores': 'lutador',
    'nobres': 'nobre',
    'paladinos': 'paladino',
  };

  static const Map<String, String> _racaPluralParaId = {
    'aggelus': 'aggelus',
    'anões': 'anao',
    'anoes': 'anao',
    'dahllan': 'dahllan',
    'duyshidakk': 'goblin',
    'elfos': 'elfo',
    'goblins': 'goblin',
    'golens': 'golem',
    'humanos': 'humano',
    'hynne': 'hynne',
    'kliren': 'kliren',
    'lefou': 'lefou',
    'medusas': 'medusa',
    'minotauros': 'minotauro',
    'osteon': 'osteon',
    'qareen': 'qareen',
    'sereias': 'sereia_tritao',
    'tritões': 'sereia_tritao',
    'tritoes': 'sereia_tritao',
    'sílfides': 'silfide',
    'silfides': 'silfide',
    'sulfure': 'sulfure',
    'trogs': 'trog',
  };

  static void _reconstruirIndex() {
    _indexPorId.clear();
    _indexPorNome.clear();
    for (final d in _dados) {
      final idLower = d.id.trim().toLowerCase();
      _indexPorId[idLower] = d;
      _indexPorId[idLower.replaceAll('_', '-')] = d;
      _indexPorId[idLower.replaceAll('-', '_')] = d;
      _indexPorNome[d.nome.trim().toLowerCase()] = d;
    }
  }

  static CanalizacaoOpcao _parseCanalizacao(String raw) {
    final s = raw.trim().toLowerCase();
    if (s.contains('negativa')) return CanalizacaoOpcao.apenasNegativa;
    if (s.contains('qualquer')) return CanalizacaoOpcao.qualquer;
    return CanalizacaoOpcao.apenasPositiva;
  }

  static Future<void> carregar() async {
    try {
      final poderRows = await CompendiumDatabase.queryByBooks(
        'poderes',
        extraWhere: "type = 'poder_concedido'",
        orderBy: 'name ASC',
      );

      final mapaPoderes = <String, Poder>{};
      for (final row in poderRows) {
        final poder = Poder.fromSqliteRow(row);
        final k = poder.key.trim().toLowerCase();
        if (k.isEmpty) continue;
        mapaPoderes[k] = poder;
        mapaPoderes[k.replaceAll('-', '_')] = poder;
        mapaPoderes[k.replaceAll('_', '-')] = poder;
      }
      _catalogoPoderes = mapaPoderes;

      final deusRows = await CompendiumDatabase.queryByBooks(
        'divindades',
        orderBy: 'name ASC',
      );

      _dados = deusRows.map((row) {
        final rawId = (row['id'] ?? '').toString().trim().toLowerCase();
        final id = rawId == 'lin_wu'
            ? 'lin-wu'
            : (rawId == 'tanna_toh' ? 'tanna-toh' : rawId);
        final nome = (row['name'] ?? id).toString();
        final titulo = (row['title'] ?? '').toString();
        final crencasList = JsonParseHelpers.decodeStringList(
          row['beliefs_objectives'],
        );
        final crencas = crencasList.isNotEmpty
            ? crencasList.join(' • ')
            : (row['description'] ?? '').toString();

        final devotees = JsonParseHelpers.decodeMap(row['devotees']);
        final rawClasses = JsonParseHelpers.decodeStringList(
          devotees['classes'],
        );
        final rawRaces = JsonParseHelpers.decodeStringList(
          devotees['races'],
        );
        final classesPermitidas = <String>[];
        final aceitaQualquer =
            rawClasses.any((c) => c.trim().toLowerCase() == 'qualquer') ||
            rawRaces.any((r) => r.trim().toLowerCase() == 'qualquer');
        if (!aceitaQualquer) {
          for (final c in rawClasses) {
            final norm = c.trim().toLowerCase();
            final mapped = _classePluralParaId[norm];
            if (mapped != null && !classesPermitidas.contains(mapped)) {
              classesPermitidas.add(mapped);
            }
          }
          for (final r in rawRaces) {
            final norm = r.trim().toLowerCase();
            final mapped = _racaPluralParaId[norm];
            if (mapped != null && !classesPermitidas.contains(mapped)) {
              classesPermitidas.add(mapped);
            }
          }
        }

        final grantedIds = JsonParseHelpers.decodeStringList(
          row['granted_powers'],
        );
        final poderesConcedidos = <Poder>[];
        for (final pid in grantedIds) {
          final norm = pid.trim().toLowerCase();
          final p =
              mapaPoderes[norm] ??
              mapaPoderes[norm.replaceAll('-', '_')] ??
              mapaPoderes[norm.replaceAll('_', '-')];
          if (p != null) {
            poderesConcedidos.add(p);
          } else {
            poderesConcedidos.add(
              Poder(
                key: pid,
                nome: pid.replaceAll('_', ' '),
                descricao: 'Poder concedido divino de Tormenta 20.',
              ),
            );
          }
        }

        final obrigRaw = (row['obligations_restrictions'] ?? '').toString();
        final obrigacoes = obrigRaw.trim().isEmpty
            ? const <String>[]
            : [obrigRaw.trim()];

        final armaPref = (row['preferred_weapon'] ?? '').toString().trim();

        return Divindade(
          id: id,
          nome: nome,
          titulo: titulo,
          crencasObjetivos: crencas,
          simboloSagrado: (row['holy_symbol'] ?? '').toString(),
          canalizacaoPermitida: _parseCanalizacao(
            (row['energy'] ?? 'positiva').toString(),
          ),
          armaPreferidaId: armaPref.isEmpty ? 'Nenhuma' : armaPref,
          obrigacoesERestricoes: obrigacoes,
          classesPermitidas: classesPermitidas,
          poderesConcedidosIds: grantedIds,
          poderesConcedidos: poderesConcedidos,
        );
      }).toList();

      _reconstruirIndex();
    } catch (e, stack) {
      debugPrint('Erro ao carregar divindades do SQLite: $e\n$stack');
      assert(false, 'Erro ao carregar divindades do SQLite: $e');
    }
  }

  @visibleForTesting
  static void carregarParaTestes(
    List<Divindade> divindades, {
    Map<String, Poder>? catalogo,
  }) {
    _dados = List.from(divindades);
    if (catalogo != null) {
      _catalogoPoderes = Map.from(catalogo);
    }
    _reconstruirIndex();
  }

  static List<Divindade> get todas => UnmodifiableListView(_dados);
  static bool get estaCarregado => _dados.isNotEmpty;

  static Divindade? getById(String id) {
    final norm = id.trim().toLowerCase();
    if (norm == 'o_bem' || norm == 'o-bem') return Divindade.seguirOBem;
    if (norm == 'panteao' || norm == 'panteão') return Divindade.panteao;
    return _indexPorId[norm];
  }
  static Divindade? getByNome(String nome) =>
      _indexPorNome[nome.trim().toLowerCase()];

  static Poder? getPoderConcedido(String key) {
    final clean = key.trim().toLowerCase();
    return _catalogoPoderes[clean] ??
        _catalogoPoderes[clean.replaceAll('-', '_')] ??
        _catalogoPoderes[clean.replaceAll('_', '-')];
  }

  static List<Poder> get todosPoderesConcedidos {
    final Set<String> chavesVistas = {};
    final List<Poder> unicos = [];
    for (final poder in _catalogoPoderes.values) {
      if (chavesVistas.add(poder.key.toLowerCase())) {
        unicos.add(poder);
      }
    }
    return unicos;
  }
}
