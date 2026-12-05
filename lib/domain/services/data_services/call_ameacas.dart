import 'dart:collection';
import 'package:flutter/foundation.dart';
import '../../../core/database/compendium_database.dart';
import '../../../core/database/json_parse_helpers.dart';
import '../../entities/combate/monstro.dart';
import '../../entities/equipamento/arma.dart';

/// Banco de dados de ameaças de Tormenta 20 (t20_eja) carregado do SQLite,
/// mantendo índice leve, lazy-loading por grupo/região e mesclagem de ameaças customizadas.
class BancoDeAmeacas {
  static final List<AmeacaResumo> _resumosBase = [];
  static final List<Monstro> _criaturasBase = [];
  static final Map<String, Monstro> _customizadasPorId = {};

  static final Map<String, AmeacaResumo> _resumoIndexPorId = {};
  static final Map<String, Monstro> _indexPorId = {};
  static final Set<String> _regioesCarregadas = {};
  static final Map<String, Future<void>> _carregandoRegioes = {};
  static final Set<String> _regioesDisponiveis = {};

  static bool get indiceCarregado => _resumosBase.isNotEmpty;

  static List<Monstro> get customizadas =>
      UnmodifiableListView(_customizadasPorId.values.toList(growable: false));

  static List<AmeacaResumo> get resumos {
    if (_customizadasPorId.isEmpty) {
      return UnmodifiableListView(_resumosBase);
    }
    final combinados = <String, AmeacaResumo>{
      for (final r in _resumosBase) r.id.toLowerCase(): r,
    };
    for (final c in _customizadasPorId.values) {
      combinados[c.id.toLowerCase()] = AmeacaResumo.fromMonstro(c);
    }
    return UnmodifiableListView(combinados.values.toList(growable: false));
  }

  static List<Monstro> get carregadas {
    if (_customizadasPorId.isEmpty) {
      return UnmodifiableListView(_criaturasBase);
    }
    final combinadas = <String, Monstro>{
      for (final m in _criaturasBase) m.id.toLowerCase(): m,
    };
    for (final c in _customizadasPorId.values) {
      combinadas[c.id.toLowerCase()] = c;
    }
    return UnmodifiableListView(combinadas.values.toList(growable: false));
  }

  static List<String> get regioes {
    final todas = <String>{
      ..._regioesDisponiveis,
      for (final c in _customizadasPorId.values)
        if (c.regiao.trim().isNotEmpty) c.regiao.trim(),
    }.toList()..sort();
    return UnmodifiableListView(todas);
  }

  static bool regiaoCarregada(String regiao) =>
      _regioesCarregadas.contains(regiao.trim().toLowerCase());

  static String _formatNd(Object? raw) {
    final d = JsonParseHelpers.toDouble(raw);
    if (d == null) return (raw ?? '1').toString();
    if ((d - 0.25).abs() < 0.01) return '1/4';
    if ((d - 0.5).abs() < 0.01) return '1/2';
    if (d == d.roundToDouble()) return d.round().toString();
    return d.toString();
  }

  static String _capitalizar(String s) {
    final t = s.trim();
    if (t.isEmpty) return t;
    return '${t[0].toUpperCase()}${t.substring(1)}';
  }

  static AmeacaResumo _resumoFromRow(Map<String, Object?> row) {
    return AmeacaResumo(
      id: (row['id'] ?? '').toString().trim(),
      nome: (row['name'] ?? '').toString().trim(),
      nd: _formatNd(row['nd']),
      regiao: (row['grupo'] ?? 'geral').toString().trim(),
      papel: PapelMonstro.padrao,
      tipoCriatura: _capitalizar((row['tipo'] ?? 'Monstro').toString()),
    );
  }

  static Monstro _monstroFromRow(Map<String, Object?> row) {
    final id = (row['id'] ?? '').toString().trim();
    final salv = JsonParseHelpers.decodeMap(row['salvaguardas']);
    final deslMapRaw = JsonParseHelpers.decodeMap(row['deslocamento']);
    final deslocamentos = <String, double>{};
    deslMapRaw.forEach((k, v) {
      final d = JsonParseHelpers.toDouble(v);
      if (d != null) deslocamentos[k] = d;
    });
    final deslPrincipal =
        deslocamentos['terrestre'] ??
        (deslocamentos.isNotEmpty ? deslocamentos.values.first : 9.0);

    final pericias = JsonParseHelpers.decodeIntMap(row['pericias']);

    final ataquesRaw = JsonParseHelpers.decodeMapList(row['ataques']);
    final ataques = <AtaqueMonstro>[];
    for (final a in ataquesRaw) {
      final danoList = JsonParseHelpers.decodeMapList(a['dano']);
      final parcelas = danoList.map((parte) {
        final dados = JsonParseHelpers.decodeMapList(parte['dados']);
        final bonus = JsonParseHelpers.toInt(parte['bonus']) ?? 0;
        final base = dados
            .map((d) => '${d['quantidade'] ?? 1}d${d['faces'] ?? 6}')
            .join('+');
        final modificador = bonus == 0
            ? ''
            : (bonus > 0 ? '+$bonus' : '$bonus');
        final dano = base.isEmpty ? '$bonus' : '$base$modificador';
        return (dano: dano, tipo: (parte['tipo'] ?? 'corte').toString());
      }).toList();
      final danoExpr = parcelas.firstOrNull?.dano ?? '1d6';
      final tipoDanoStr = parcelas.firstOrNull?.tipo ?? 'corte';
      var margem = 20;
      var mult = 2;
      final critRaw = a['critico']?.toString() ?? '';
      for (final part in critRaw.toLowerCase().split('/')) {
        final p = part.trim();
        if (p.startsWith('x')) {
          mult = int.tryParse(p.substring(1)) ?? mult;
        } else {
          final v = int.tryParse(p);
          if (v != null && v >= 10 && v <= 20) margem = v;
        }
      }
      ataques.add(
        AtaqueMonstro(
          nome: (a['nome'] ?? 'Ataque').toString(),
          bonusAtaque: JsonParseHelpers.toInt(a['bonus']) ?? 0,
          dano: danoExpr,
          parcelasExtras: parcelas.skip(1).toList(),
          margemAmeaca: margem,
          multiplicadorCritico: mult,
          tipoDano: TipoDanoArma.fromString(tipoDanoStr),
          tipoDanoBruto: tipoDanoStr,
        ),
      );
    }

    final podRaw = JsonParseHelpers.decodeMapList(row['poderes_especiais']);
    final habilidades = podRaw
        .map(
          (p) => HabilidadeMonstro(
            nome: (p['nome'] ?? 'Habilidade').toString(),
            acao: (p['acao'] ?? 'passiva').toString(),
            custoPm: JsonParseHelpers.toInt(p['custo_pm'] ?? p['custoPm']) ?? 0,
            cdResistencia: JsonParseHelpers.toInt(p['cd']),
            resistenciaTipo: p['salvaguarda']?.toString(),
            descricao: (p['descricao'] ?? '').toString(),
          ),
        )
        .toList();

    final rdVal = JsonParseHelpers.toInt(row['reducao_de_dano']);
    final rdMap = {
      ...JsonParseHelpers.decodeIntMap(row['resistencias']),
      if (rdVal != null && rdVal > 0) 'geral': rdVal,
    };

    return Monstro(
      id: id,
      nome: (row['name'] ?? id).toString().trim(),
      nd: _formatNd(row['nd']),
      regiao: (row['grupo'] ?? 'geral').toString().trim(),
      papel: PapelMonstro.padrao,
      tipoCriatura: _capitalizar((row['tipo'] ?? 'Monstro').toString()),
      subtipo: row['subtipo']?.toString(),
      tamanho: _capitalizar((row['tamanho'] ?? 'Médio').toString()),
      pvMax: JsonParseHelpers.toInt(row['pv']) ?? 10,
      pmMax: JsonParseHelpers.toInt(row['pm']) ?? 0,
      defesa: JsonParseHelpers.toInt(row['defesa']) ?? 10,
      deslocamentoMetros: deslPrincipal,
      deslocamentos: deslocamentos,
      iniciativa: JsonParseHelpers.toInt(row['iniciativa']) ?? 0,
      percepcao: JsonParseHelpers.toInt(row['percepcao']) ?? 0,
      sentidos: JsonParseHelpers.decodeStringList(row['visao']),
      fortitude: JsonParseHelpers.toInt(salv['fort']) ?? 0,
      reflexos: JsonParseHelpers.toInt(salv['ref']) ?? 0,
      vontade: JsonParseHelpers.toInt(salv['von']) ?? 0,
      rd: rdMap,
      imunidadesDano: JsonParseHelpers.decodeStringList(row['imunidades']),
      vulnerabilidadesDano: JsonParseHelpers.decodeStringList(
        row['vulnerabilidades'],
      ),
      modForca: JsonParseHelpers.toInt(row['for']) ?? 0,
      modDestreza: JsonParseHelpers.toInt(row['des']) ?? 0,
      modConstituicao: JsonParseHelpers.toInt(row['con']) ?? 0,
      modInteligencia: JsonParseHelpers.toInt(row['int']),
      modSabedoria: JsonParseHelpers.toInt(row['sab']),
      modCarisma: JsonParseHelpers.toInt(row['car']),
      pericias: pericias,
      ataques: ataques,
      habilidades: habilidades,
      equipamento: JsonParseHelpers.decodeStringList(row['equipamento']),
      tesouro: (row['tesouro'] ?? 'padrao').toString(),
    );
  }

  static void _indexarResumo(AmeacaResumo resumo) {
    _resumoIndexPorId[resumo.id] = resumo;
    _resumoIndexPorId[resumo.id.toLowerCase()] = resumo;
    _resumoIndexPorId[resumo.id.toUpperCase()] = resumo;
  }

  static void _indexarMonstro(Monstro monstro) {
    _indexPorId[monstro.id] = monstro;
    _indexPorId[monstro.id.toLowerCase()] = monstro;
    _indexPorId[monstro.id.toUpperCase()] = monstro;
  }

  static void _reconstruirIndices() {
    _resumoIndexPorId.clear();
    _indexPorId.clear();

    for (final r in _resumosBase) {
      _indexarResumo(r);
    }
    for (final m in _criaturasBase) {
      _indexarMonstro(m);
    }
    for (final c in _customizadasPorId.values) {
      _indexarMonstro(c);
      _indexarResumo(AmeacaResumo.fromMonstro(c));
    }
  }

  static Future<void> carregar() async {
    _resumosBase.clear();
    _criaturasBase.clear();
    _regioesCarregadas.clear();
    _carregandoRegioes.clear();
    _regioesDisponiveis.clear();

    try {
      final rows = await CompendiumDatabase.queryByBooks(
        'ameacas',
        orderBy: 'nd ASC, name ASC',
      );
      for (final row in rows) {
        final resumo = _resumoFromRow(row);
        _resumosBase.add(resumo);
        if (resumo.regiao.isNotEmpty) {
          _regioesDisponiveis.add(resumo.regiao);
        }
      }
    } catch (e, stack) {
      debugPrint('Erro ao carregar ameaças do SQLite: $e\n$stack');
      assert(false, 'Erro ao carregar ameaças do SQLite: $e');
    }

    _reconstruirIndices();
  }

  static Future<void> carregarRegiao(String regiao) {
    final key = regiao.trim().toLowerCase();
    if (key.isEmpty || _regioesCarregadas.contains(key)) {
      return Future.value();
    }
    return _carregandoRegioes.putIfAbsent(key, () async {
      try {
        final rows = await CompendiumDatabase.queryByBooks(
          'ameacas',
          extraWhere: 'LOWER(grupo) = ?',
          extraArgs: [key],
          orderBy: 'nd ASC, name ASC',
        );
        final idsExistentes = _criaturasBase.map((m) => m.id).toSet();
        for (final row in rows) {
          final m = _monstroFromRow(row);
          if (idsExistentes.add(m.id)) {
            _criaturasBase.add(m);
          }
        }
        _regioesCarregadas.add(key);
        _regioesDisponiveis.add(key);
        _reconstruirIndices();
      } catch (e, stack) {
        debugPrint('Erro ao carregar grupo de ameaças "$key": $e\n$stack');
      } finally {
        _carregandoRegioes.remove(key);
      }
    });
  }

  static Future<void> carregarTodasRegioes() async {
    final pendentes = _regioesDisponiveis
        .where((r) => !_regioesCarregadas.contains(r.toLowerCase()))
        .toList();
    if (pendentes.isEmpty) return;
    await Future.wait(pendentes.map(carregarRegiao));
  }

  static AmeacaResumo? getResumoById(String id) {
    return _resumoIndexPorId[id] ??
        _resumoIndexPorId[id.toLowerCase()] ??
        _resumoIndexPorId[id.toUpperCase()];
  }

  static bool pertenceAoCatalogoPadrao(String id) {
    final key = id.trim().toLowerCase();
    if (key.isEmpty || _customizadasPorId.containsKey(key)) return false;
    return _resumoIndexPorId.containsKey(key) ||
        _criaturasBase.any((m) => m.id.toLowerCase() == key);
  }

  static Monstro? getById(String id) {
    return _indexPorId[id] ??
        _indexPorId[id.toLowerCase()] ??
        _indexPorId[id.toUpperCase()];
  }

  static Future<Monstro?> getByIdAsync(String id) async {
    final jaCarregada = getById(id);
    if (jaCarregada != null) return jaCarregada;

    final resumo = getResumoById(id);
    if (resumo == null || resumo.regiao.trim().isEmpty) return null;

    await carregarRegiao(resumo.regiao);
    return getById(id);
  }

  static List<AmeacaResumo> filtrarResumos({
    String? regiao,
    String? nd,
    PapelMonstro? papel,
    String? tipo,
    String? busca,
  }) {
    final regiaoNorm = regiao?.trim().toLowerCase();
    final ndNorm = nd?.trim().toLowerCase();
    final tipoNorm = tipo?.trim().toLowerCase();
    final buscaNorm = busca?.trim().toLowerCase();

    return resumos
        .where((r) {
          if (regiaoNorm != null &&
              regiaoNorm.isNotEmpty &&
              r.regiao.toLowerCase() != regiaoNorm) {
            return false;
          }
          if (ndNorm != null &&
              ndNorm.isNotEmpty &&
              AmeacaResumo.parseNdNumerico(r.nd) !=
                  AmeacaResumo.parseNdNumerico(ndNorm) &&
              r.nd.toLowerCase() != ndNorm) {
            return false;
          }
          if (papel != null && r.papel != papel) return false;
          if (tipoNorm != null &&
              tipoNorm.isNotEmpty &&
              r.tipoCriatura.toLowerCase() != tipoNorm) {
            return false;
          }
          if (buscaNorm != null &&
              buscaNorm.isNotEmpty &&
              !r.nome.toLowerCase().contains(buscaNorm) &&
              !r.id.toLowerCase().contains(buscaNorm)) {
            return false;
          }
          return true;
        })
        .toList(growable: false);
  }

  static List<Monstro> filtrarCarregadas({
    String? regiao,
    String? nd,
    PapelMonstro? papel,
    String? tipo,
    String? busca,
  }) {
    final regiaoNorm = regiao?.trim().toLowerCase();
    final ndNorm = nd?.trim().toLowerCase();
    final tipoNorm = tipo?.trim().toLowerCase();
    final buscaNorm = busca?.trim().toLowerCase();

    return carregadas
        .where((m) {
          if (regiaoNorm != null &&
              regiaoNorm.isNotEmpty &&
              m.regiao.toLowerCase() != regiaoNorm) {
            return false;
          }
          if (ndNorm != null &&
              ndNorm.isNotEmpty &&
              AmeacaResumo.parseNdNumerico(m.nd) !=
                  AmeacaResumo.parseNdNumerico(ndNorm) &&
              m.nd.toLowerCase() != ndNorm) {
            return false;
          }
          if (papel != null && m.papel != papel) return false;
          if (tipoNorm != null &&
              tipoNorm.isNotEmpty &&
              m.tipoCriatura.toLowerCase() != tipoNorm) {
            return false;
          }
          if (buscaNorm != null &&
              buscaNorm.isNotEmpty &&
              !m.nome.toLowerCase().contains(buscaNorm) &&
              !m.id.toLowerCase().contains(buscaNorm)) {
            return false;
          }
          return true;
        })
        .toList(growable: false);
  }

  static void mesclarCustomizadas(List<Monstro> customizadas) {
    _customizadasPorId.clear();
    for (final c in customizadas) {
      final marcada = c.customizado ? c : _marcarCustomizada(c);
      _customizadasPorId[marcada.id.toLowerCase()] = marcada;
    }
    _reconstruirIndices();
  }

  static void adicionarOuAtualizarCustomizada(Monstro monstro) {
    final marcada = monstro.customizado ? monstro : _marcarCustomizada(monstro);
    _customizadasPorId[marcada.id.toLowerCase()] = marcada;
    _reconstruirIndices();
  }

  static void removerCustomizada(String id) {
    _customizadasPorId.remove(id.toLowerCase());
    _reconstruirIndices();
  }

  static Monstro _marcarCustomizada(Monstro m) {
    return Monstro(
      id: m.id,
      nome: m.nome,
      nd: m.nd,
      regiao: m.regiao,
      papel: m.papel,
      tipoCriatura: m.tipoCriatura,
      subtipo: m.subtipo,
      tamanho: m.tamanho,
      pvMax: m.pvMax,
      pmMax: m.pmMax,
      defesa: m.defesa,
      deslocamentoMetros: m.deslocamentoMetros,
      deslocamentos: m.deslocamentos,
      iniciativa: m.iniciativa,
      percepcao: m.percepcao,
      sentidos: m.sentidos,
      fortitude: m.fortitude,
      reflexos: m.reflexos,
      vontade: m.vontade,
      rd: m.rd,
      imunidadesEfeitos: m.imunidadesEfeitos,
      imunidadesDano: m.imunidadesDano,
      vulnerabilidadesDano: m.vulnerabilidadesDano,
      habilidadesDefensivas: m.habilidadesDefensivas,
      modForca: m.modForca,
      modDestreza: m.modDestreza,
      modConstituicao: m.modConstituicao,
      modInteligencia: m.modInteligencia,
      modSabedoria: m.modSabedoria,
      modCarisma: m.modCarisma,
      forcaNula: m.forcaNula,
      destrezaNula: m.destrezaNula,
      constituicaoNula: m.constituicaoNula,
      pericias: m.pericias,
      ataques: m.ataques,
      habilidades: m.habilidades,
      equipamento: m.equipamento,
      tesouro: m.tesouro,
      recursoExtraivel: m.recursoExtraivel,
      customizado: true,
    );
  }

  @visibleForTesting
  static void carregarParaTestes({
    List<AmeacaResumo> resumos = const [],
    List<Monstro> monstros = const [],
    List<Monstro> customizadas = const [],
  }) {
    resetar();
    _criaturasBase.addAll(monstros);
    if (resumos.isNotEmpty) {
      _resumosBase.addAll(resumos);
    } else {
      _resumosBase.addAll(monstros.map(AmeacaResumo.fromMonstro));
    }
    for (final r in _resumosBase) {
      if (r.regiao.trim().isNotEmpty) {
        _regioesDisponiveis.add(r.regiao.trim());
      }
    }
    for (final m in monstros) {
      if (m.regiao.trim().isNotEmpty) {
        _regioesCarregadas.add(m.regiao.trim().toLowerCase());
        _regioesDisponiveis.add(m.regiao.trim());
      }
    }
    mesclarCustomizadas(customizadas);
  }

  @visibleForTesting
  static void resetar() {
    _resumosBase.clear();
    _criaturasBase.clear();
    _customizadasPorId.clear();
    _resumoIndexPorId.clear();
    _indexPorId.clear();
    _regioesCarregadas.clear();
    _carregandoRegioes.clear();
    _regioesDisponiveis.clear();
  }
}
