import 'dart:collection';
import 'package:flutter/foundation.dart';
import '../../../core/database/compendium_database.dart';
import '../../entities/personagem/poder.dart';

/// Normaliza texto removendo acentos para busca tolerante por nome/ID.
String _normalizarChavePoder(String raw) {
  const comAcento = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const semAcento = 'aaaaaeeeeiiiiooooouuuucn';
  var s = raw.trim().toLowerCase();
  for (var i = 0; i < comAcento.length; i++) {
    s = s.replaceAll(comAcento[i], semAcento[i]);
  }
  return s;
}

/// Serviço centralizado para carregamento e busca de Poderes Gerais
/// (Combate, Destino, Magia e Tormenta) a partir da tabela `poderes` do SQLite.
class BancoDePoderesGerais {
  static List<Poder> _combate = [];
  static List<Poder> _destino = [];
  static List<Poder> _magia = [];
  static List<Poder> _tormenta = [];
  static final Map<String, Poder> _indexPorChave = {};
  static final Map<String, Poder> _indexPorNome = {};
  static bool _carregado = false;

  static void _reconstruirIndex() {
    _indexPorChave.clear();
    _indexPorNome.clear();
    for (final p in [..._combate, ..._destino, ..._magia, ..._tormenta]) {
      final k = p.key.trim().toLowerCase();
      if (k.isEmpty) continue;
      _indexPorChave[k] = p;
      _indexPorChave[k.replaceAll('-', '_')] = p;
      _indexPorChave[k.replaceAll('_', '-')] = p;
      _indexPorNome[_normalizarChavePoder(p.nome)] = p;
    }
  }

  static Future<void> carregar({bool forcar = false}) async {
    if (_carregado && !forcar && _indexPorChave.isNotEmpty) return;

    try {
      final rows = await CompendiumDatabase.queryByBooks(
        'poderes',
        extraWhere:
            "type IN ('poder_combate', 'poder_destino', 'poder_magia', 'poder_tormenta')",
        orderBy: 'name ASC',
      );

      final combate = <Poder>[];
      final destino = <Poder>[];
      final magia = <Poder>[];
      final tormenta = <Poder>[];

      for (final row in rows) {
        final poder = Poder.fromSqliteRow(row);
        switch (row['type']?.toString()) {
          case 'poder_combate':
            combate.add(poder);
          case 'poder_destino':
            destino.add(poder);
          case 'poder_magia':
            magia.add(poder);
          case 'poder_tormenta':
            tormenta.add(poder);
        }
      }

      _combate = combate;
      _destino = destino;
      _magia = magia;
      _tormenta = tormenta;
      _reconstruirIndex();
      _carregado = true;
    } catch (e, stack) {
      debugPrint('Erro ao carregar poderes gerais do SQLite: $e\n$stack');
      assert(false, 'Erro ao carregar poderes gerais do SQLite: $e');
    }
  }

  @visibleForTesting
  static void carregarParaTestes({
    List<Poder> combate = const [],
    List<Poder> destino = const [],
    List<Poder> magia = const [],
    List<Poder> tormenta = const [],
  }) {
    _combate = List.from(combate);
    _destino = List.from(destino);
    _magia = List.from(magia);
    _tormenta = List.from(tormenta);
    _reconstruirIndex();
    _carregado = true;
  }

  static List<Poder> get poderesCombate => UnmodifiableListView(_combate);
  static List<Poder> get poderesDestino => UnmodifiableListView(_destino);
  static List<Poder> get poderesMagia => UnmodifiableListView(_magia);
  static List<Poder> get poderesTormenta => UnmodifiableListView(_tormenta);

  static List<Poder> get todos =>
      List.unmodifiable([..._combate, ..._destino, ..._magia, ..._tormenta]);

  static bool get estaCarregado => _carregado;

  static Poder? getByKey(String key) {
    final clean = key.trim().toLowerCase();
    return _indexPorChave[clean] ??
        _indexPorChave[clean.replaceAll('-', '_')] ??
        _indexPorChave[clean.replaceAll('_', '-')] ??
        _indexPorNome[_normalizarChavePoder(key)];
  }

  static List<Poder> resolverOpcoesOrigem({
    required List<String> poderesGeraisOpcoesIds,
    required bool escolhaLivrePoderCombate,
    bool escolhaLivrePoderTormenta = false,
  }) {
    final List<Poder> resultado = [];
    final Set<String> vistos = {};

    for (final id in poderesGeraisOpcoesIds) {
      final p = getByKey(id);
      if (p != null && vistos.add(p.key.toLowerCase())) {
        resultado.add(p);
      }
    }

    if (escolhaLivrePoderCombate) {
      for (final p in _combate) {
        if (vistos.add(p.key.toLowerCase())) {
          resultado.add(p);
        }
      }
    }

    if (escolhaLivrePoderTormenta) {
      for (final p in _tormenta) {
        if (vistos.add(p.key.toLowerCase())) {
          resultado.add(p);
        }
      }
    }

    return resultado;
  }
}

class BancoDePoderes {
  // Mapa por idClasse em maiúsculo (ex: "ARCANISTA")
  static Map<String, List<Poder>> _dados = {};
  static final Map<String, Poder> _indexPorChave = {};
  static final Map<String, Poder> _todosPoderesCatalogo = {};
  static final Map<String, Set<String>> _classesDonasPorChave = {};

  static void _popularMapas(
    Map<String, List<Poder>> parsed, {
    Map<String, Poder> catalogoCompleto = const {},
  }) {
    _dados = {};
    _indexPorChave.clear();
    _classesDonasPorChave.clear();
    _todosPoderesCatalogo
      ..clear()
      ..addAll(catalogoCompleto);

    parsed.forEach((idUpper, poderes) {
      _dados[idUpper] = poderes;
      for (final poder in poderes) {
        _indexPorChave[poder.key] = poder;
        _indexPorChave[poder.key.toUpperCase()] = poder;
        _indexPorChave[poder.key.toLowerCase()] = poder;
        _classesDonasPorChave
            .putIfAbsent(poder.key.toUpperCase(), () => <String>{})
            .add(idUpper);
      }
    });
  }

  static Future<void> carregar() async {
    await BancoDePoderesGerais.carregar();
    try {
      final rows = await CompendiumDatabase.queryByBooks(
        'poderes',
        orderBy: 'name ASC',
      );

      final porClasse = <String, List<Poder>>{};
      final catalogoCompleto = <String, Poder>{};

      // Poderes excluídos da lista selecionável de classe:
      // - caminho_do_arcanista: característica fixa de 1º nível já escolhida na criação
      // - caminho_do_necromante: conteúdo fora do livro básico T20 Edição Jogo do Ano
      const poderesClasseExcluidos = {
        'caminho_do_arcanista',
        'caminho_do_necromante',
      };

      for (final row in rows) {
        final poder = Poder.fromSqliteRow(row);
        final keyLower = poder.key.trim().toLowerCase();
        if (keyLower.isNotEmpty) {
          catalogoCompleto[keyLower] = poder;
        }
        if (row['type']?.toString() == 'poder_classe' &&
            !poderesClasseExcluidos.contains(keyLower)) {
          final classId = (row['class_id'] ?? '').toString().trim();
          if (classId.isNotEmpty) {
            (porClasse[classId.toUpperCase()] ??= []).add(poder);
          }
        }
      }

      _popularMapas(porClasse, catalogoCompleto: catalogoCompleto);
    } catch (e, stack) {
      debugPrint('Erro ao carregar poderes de classe do SQLite: $e\n$stack');
      assert(false, 'Erro ao carregar poderes de classe do SQLite: $e');
    }
  }

  @visibleForTesting
  static void carregarParaTestes(Map<String, List<Poder>> dados) {
    final normalized = <String, List<Poder>>{};
    dados.forEach((idClasse, poderes) {
      normalized[idClasse.toUpperCase()] = List.from(poderes);
    });
    _popularMapas(normalized);
  }

  static List<Poder> poderesDaClasse(String idClasse) {
    return _dados[idClasse.toUpperCase()] ?? [];
  }

  static Map<String, List<Poder>> get todosPorClasse =>
      UnmodifiableMapView(_dados);

  static Map<String, Poder> get catalogoCompletoPorId =>
      UnmodifiableMapView(_todosPoderesCatalogo);

  static Set<String> obterClassesDonasDoPoder(String poderKey) {
    return _classesDonasPorChave[poderKey.toUpperCase()] ?? const {};
  }

  /// Busca um poder específico em O(1) pela chave (classe, geral, racial, origem ou concedido).
  static Poder? getByKey(String key) {
    final lower = key.trim().toLowerCase();
    return _indexPorChave[key] ??
        _indexPorChave[key.toUpperCase()] ??
        _indexPorChave[lower] ??
        BancoDePoderesGerais.getByKey(key) ??
        _todosPoderesCatalogo[lower];
  }
}
