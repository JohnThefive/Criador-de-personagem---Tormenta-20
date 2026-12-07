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

  static String _normalizarTexto(String raw) {
    const com = 'áàâãäéèêëíìîïóòôõöúùûüç';
    const sem = 'aaaaaeeeeiiiiooooouuuuc';
    var s = raw.trim().toLowerCase();
    for (var i = 0; i < com.length; i++) {
      s = s.replaceAll(com[i], sem[i]);
    }
    return s;
  }

  static const Set<String> _tiposDanoImunidade = {
    'acido',
    'eletricidade',
    'fogo',
    'frio',
    'luz',
    'trevas',
    'veneno',
    'essencia',
    'impacto',
    'corte',
    'perfuracao',
  };

  static String _inferirAlcanceAtaque(String nomeAtaque) {
    final n = _normalizarTexto(nomeAtaque);
    if (n.contains('a distancia') || n.contains('flechas')) {
      if (n.contains('arco') ||
          n.contains('besta') ||
          n.contains('mosquete') ||
          n.contains('azagaia') ||
          n.contains('funda')) {
        return 'Médio';
      }
      return 'Curto';
    }
    if (n.contains('chicote') || n.contains('correntes de espinhos')) {
      return 'Corpo a corpo (4,5m)';
    }
    if (n.contains('alabarda') || n.contains('pique')) {
      return 'Corpo a corpo (3m)';
    }
    return 'Corpo a corpo';
  }

  static String? _extrairRecarga(Map<String, dynamic> p) {
    final direto = p['recarga']?.toString().trim();
    if (direto != null && direto.isNotEmpty) return direto;
    final desc = (p['descricao'] ?? '').toString();
    final m = RegExp(r'recarga\s*\(([^)]+)\)', caseSensitive: false).firstMatch(desc);
    return m?.group(1)?.trim();
  }

  static RecursoExtraivelMonstro? _extrairRecursoTesouro(String tesouro) {
    final m = RegExp(
      r'([^.;]+?)\s*\(CD\s*(\d+)\s*para\s*extrair[^)]*\)',
      caseSensitive: false,
    ).firstMatch(tesouro);
    if (m == null) return null;
    final nome = m.group(1)!.replaceFirst(RegExp(r'^.*?\be\s+', caseSensitive: false), '').trim();
    final cd = int.tryParse(m.group(2)!) ?? 15;
    if (nome.isEmpty) return null;
    return RecursoExtraivelMonstro(
      nome: nome,
      pericia: 'sobrevivencia',
      cdBase: cd,
    );
  }

  static AmeacaResumo _resumoFromRow(Map<String, Object?> row) {
    return AmeacaResumo(
      id: (row['id'] ?? '').toString().trim(),
      nome: (row['name'] ?? '').toString().trim(),
      nd: _formatNd(row['nd']),
      regiao: (row['grupo'] ?? 'geral').toString().trim(),
      papel: PapelMonstro.fromString(row['papel']?.toString()),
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
      final nomeBase = (a['nome'] ?? 'Ataque').toString().trim();
      final qtd = JsonParseHelpers.toInt(a['quantidade']) ?? 1;
      final nomeFormatado =
          (qtd > 1 && !nomeBase.toLowerCase().contains('x$qtd') && !nomeBase.toLowerCase().contains('${qtd}x'))
              ? '$nomeBase (x$qtd)'
              : nomeBase;
      final alcance = (a['alcance']?.toString().trim().isNotEmpty ?? false)
          ? a['alcance'].toString().trim()
          : _inferirAlcanceAtaque(nomeBase);
      ataques.add(
        AtaqueMonstro(
          nome: nomeFormatado,
          bonusAtaque: JsonParseHelpers.toInt(a['bonus']) ?? 0,
          dano: danoExpr,
          parcelasExtras: parcelas.skip(1).toList(),
          margemAmeaca: margem,
          multiplicadorCritico: mult,
          tipoDano: TipoDanoArma.fromString(tipoDanoStr),
          tipoDanoBruto: tipoDanoStr,
          alcance: alcance,
          descricaoEfeito: a['efeito']?.toString(),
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
            recarga: _extrairRecarga(p),
            cdResistencia: JsonParseHelpers.toInt(p['cd']),
            resistenciaTipo: p['salvaguarda']?.toString(),
            descricao: (p['descricao'] ?? '').toString(),
          ),
        )
        .toList();

    final habilidadesDefensivas = <String>[];
    final rdMap = <String, int>{};
    final resMap = JsonParseHelpers.decodeIntMap(row['resistencias']);
    resMap.forEach((k, v) {
      if (_normalizarTexto(k) == 'magia') {
        habilidadesDefensivas.add('Resistência a Magia +$v');
      } else {
        rdMap[k] = v;
      }
    });

    final rdRaw = row['reducao_de_dano'];
    final rdVal = JsonParseHelpers.toInt(rdRaw);
    if (rdVal != null && rdVal > 0) {
      rdMap['geral'] = rdVal;
    } else if (rdRaw != null) {
      final rdText = rdRaw.toString().replaceAll('"', '').trim();
      final mRd = RegExp(r'^(\d+)').firstMatch(rdText);
      if (mRd != null) {
        final v = int.tryParse(mRd.group(1)!);
        if (v != null && v > 0) rdMap['geral'] = v;
        if (rdText.contains('/')) {
          habilidadesDefensivas.add('RD $rdText');
        }
      }
    }

    final rmVal = JsonParseHelpers.toInt(row['resistencia_a_magia']);
    if (rmVal != null && rmVal > 0) {
      habilidadesDefensivas.add('Resistência a Magia +$rmVal');
    }

    final curaRaw = row['cura_acelerada'];
    if (curaRaw != null) {
      final curaInt = JsonParseHelpers.toInt(curaRaw);
      if (curaInt != null && curaInt > 0) {
        habilidadesDefensivas.add('Cura Acelerada $curaInt');
      } else {
        final curaMap = JsonParseHelpers.decodeMap(curaRaw);
        if (curaMap.isNotEmpty) {
          final v = curaMap['valor'];
          final exc = curaMap['exceto'];
          habilidadesDefensivas.add(
            exc != null ? 'Cura Acelerada $v (exceto $exc)' : 'Cura Acelerada $v',
          );
        } else {
          final txt = curaRaw.toString().replaceAll('"', '').trim();
          if (txt.isNotEmpty) {
            habilidadesDefensivas.add('Cura Acelerada $txt');
          }
        }
      }
    }

    final imunidadesRaw = JsonParseHelpers.decodeStringList(row['imunidades']);
    final imunidadesDano = <String>[];
    final imunidadesEfeitos = <String>[];
    for (final im in imunidadesRaw) {
      final n = _normalizarTexto(im);
      if (_tiposDanoImunidade.contains(n)) {
        imunidadesDano.add(im);
        if (n == 'veneno') {
          imunidadesEfeitos.add(im);
        }
      } else {
        imunidadesEfeitos.add(im);
      }
    }

    final tesouroStr = (row['tesouro'] ?? 'padrao').toString();

    return Monstro(
      id: id,
      nome: (row['name'] ?? id).toString().trim(),
      nd: _formatNd(row['nd']),
      regiao: (row['grupo'] ?? 'geral').toString().trim(),
      papel: PapelMonstro.fromString(row['papel']?.toString()),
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
      imunidadesEfeitos: imunidadesEfeitos,
      imunidadesDano: imunidadesDano,
      vulnerabilidadesDano: JsonParseHelpers.decodeStringList(
        row['vulnerabilidades'],
      ),
      habilidadesDefensivas: habilidadesDefensivas,
      modForca: JsonParseHelpers.toInt(row['for']) ?? 0,
      modDestreza: JsonParseHelpers.toInt(row['des']) ?? 0,
      modConstituicao: JsonParseHelpers.toInt(row['con']) ?? 0,
      modInteligencia: JsonParseHelpers.toInt(row['int']),
      modSabedoria: JsonParseHelpers.toInt(row['sab']),
      modCarisma: JsonParseHelpers.toInt(row['car']),
      forcaNula: row['for'] == null,
      destrezaNula: row['des'] == null,
      constituicaoNula: row['con'] == null,
      pericias: pericias,
      ataques: ataques,
      habilidades: habilidades,
      equipamento: JsonParseHelpers.decodeStringList(row['equipamento']),
      tesouro: tesouroStr,
      recursoExtraivel: _extrairRecursoTesouro(tesouroStr),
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

  static bool _correspondeBusca(
    String buscaNorm, {
    required String nome,
    required String id,
    required String nd,
    required String tipoCriatura,
    required String regiao,
    required PapelMonstro papel,
  }) {
    if (_normalizarTexto(nome).contains(buscaNorm)) return true;
    if (_normalizarTexto(id).contains(buscaNorm)) return true;
    if (_normalizarTexto(tipoCriatura).contains(buscaNorm)) return true;
    if (_normalizarTexto(papel.label).contains(buscaNorm) ||
        papel.name.contains(buscaNorm)) {
      return true;
    }
    if (_normalizarTexto(regiao).contains(buscaNorm) ||
        _normalizarTexto(regiao.replaceAll('_', ' ')).contains(buscaNorm)) {
      return true;
    }
    final ndLow = nd.trim().toLowerCase();
    if (ndLow == buscaNorm || 'nd $ndLow'.contains(buscaNorm)) return true;
    return false;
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
    final tipoNorm = tipo != null ? _normalizarTexto(tipo) : null;
    final buscaNorm = busca != null ? _normalizarTexto(busca) : null;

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
              _normalizarTexto(r.tipoCriatura) != tipoNorm) {
            return false;
          }
          if (buscaNorm != null &&
              buscaNorm.isNotEmpty &&
              !_correspondeBusca(
                buscaNorm,
                nome: r.nome,
                id: r.id,
                nd: r.nd,
                tipoCriatura: r.tipoCriatura,
                regiao: r.regiao,
                papel: r.papel,
              )) {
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
    final tipoNorm = tipo != null ? _normalizarTexto(tipo) : null;
    final buscaNorm = busca != null ? _normalizarTexto(busca) : null;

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
              _normalizarTexto(m.tipoCriatura) != tipoNorm) {
            return false;
          }
          if (buscaNorm != null &&
              buscaNorm.isNotEmpty &&
              !_correspondeBusca(
                buscaNorm,
                nome: m.nome,
                id: m.id,
                nd: m.nd,
                tipoCriatura: m.tipoCriatura,
                regiao: m.regiao,
                papel: m.papel,
              )) {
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
