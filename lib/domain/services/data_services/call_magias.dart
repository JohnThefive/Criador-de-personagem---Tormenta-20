import 'dart:collection';
import 'package:flutter/foundation.dart';
import '../../../core/database/compendium_database.dart';
import '../../../core/database/json_parse_helpers.dart';
import '../../entities/magia/magia.dart';
import '../combate_services/classificador_magia_combate.dart';

class BancoDeMagias {
  static final List<Magia> _todas = [];
  static final Map<String, Magia> _indexPorId = {};

  static const Map<String, String> _escolaMap = {
    'abjur': 'abjuracao',
    'adiv': 'adivinhacao',
    'conv': 'convocacao',
    'encan': 'encantamento',
    'evoc': 'evocacao',
    'ilus': 'ilusao',
    'necro': 'necromancia',
    'trans': 'transmutacao',
  };

  static List<Magia> get todas => UnmodifiableListView(_todas);

  static void _reconstruirIndex() {
    _indexPorId.clear();
    for (final m in _todas) {
      _indexPorId[m.id] = m;
      _indexPorId[m.id.toLowerCase()] = m;
      _indexPorId[m.id.toUpperCase()] = m;
    }
  }

  static String _normSemAcento(String raw) {
    const com = 'áàâãäéèêëíìîïóòôõöúùûüç';
    const sem = 'aaaaaeeeeiiiiooooouuuuc';
    var s = raw.trim().toLowerCase();
    for (var i = 0; i < com.length; i++) {
      s = s.replaceAll(com[i], sem[i]);
    }
    return s;
  }

  static String _normalizarAlcance(String raw) {
    final n = _normSemAcento(raw);
    if (n.isEmpty) return 'pessoal';
    if (n.startsWith('pessoal')) return 'pessoal';
    if (n.startsWith('toque')) return 'toque';
    if (n.startsWith('curto')) return 'curto';
    if (n.startsWith('medio')) return 'medio';
    if (n.startsWith('longo')) return 'longo';
    if (n.startsWith('ilimitado')) return 'ilimitado';
    return n;
  }

  static double? _extrairMetrosArea(Object? raw) {
    if (raw == null) return null;
    final direto = JsonParseHelpers.toDouble(raw);
    if (direto != null && direto > 0) return direto;
    final s = _normSemAcento(raw.toString());
    if (s.isEmpty) return null;
    final mMetros = RegExp(r'(\d+(?:[.,]\d+)?)\s*m').firstMatch(s);
    if (mMetros != null) {
      return double.tryParse(mMetros.group(1)!.replaceAll(',', '.'));
    }
    final mDim = RegExp(r'x(\d+(?:[.,]\d+)?)').firstMatch(s);
    if (mDim != null) {
      return double.tryParse(mDim.group(1)!.replaceAll(',', '.'));
    }
    return null;
  }

  static const Set<String> _formasGeometricas = {
    'esfera',
    'circulo',
    'cilindro',
    'cubo',
    'cubos',
    'quadrado',
    'cone',
    'linha',
    'nuvem',
    'disco',
  };

  static Magia _fromSqliteRow(Map<String, Object?> row) {
    final id = (row['id'] ?? '').toString().trim();
    final schoolRaw = (row['school'] ?? 'universal').toString().trim().toLowerCase();
    final escola = _escolaMap[schoolRaw] ?? schoolRaw;
    final circulo = JsonParseHelpers.toInt(row['circle']) ?? 1;

    final execTipo = _normSemAcento((row['execution'] ?? 'padrao').toString());
    final rawRange = (row['range'] ?? 'pessoal').toString().trim();
    final alcanceTipo = _normalizarAlcance(rawRange);
    final duracaoTipo = _normSemAcento((row['duration'] ?? 'instantanea').toString());

    final areaEffect = row['area_effect']?.toString();
    final areaDetails = row['area_effect_details']?.toString();
    final rawEffectShape = row['effect_shape']?.toString().trim();
    final targetType = row['target_type']?.toString().trim();
    final rawEffect = row['effect']?.toString().trim();
    final targetNorm = _normSemAcento(targetType ?? '');
    final effectShape = (rawEffectShape != null && rawEffectShape.isNotEmpty)
        ? rawEffectShape
        : (_formasGeometricas.contains(targetNorm) ? targetNorm : null);

    var effectSize =
        _extrairMetrosArea(row['effect_size']) ??
        _extrairMetrosArea(rawEffect) ??
        _extrairMetrosArea(areaDetails);
    if (effectSize == null && effectShape != null) {
      final shapeNorm = _normSemAcento(effectShape);
      if (shapeNorm == 'cone') {
        effectSize = _extrairMetrosArea(rawRange) ?? 6.0;
      } else if (shapeNorm == 'linha') {
        effectSize = switch (alcanceTipo) {
          'curto' => 9.0,
          'medio' => 30.0,
          'longo' => 90.0,
          _ => _extrairMetrosArea(rawRange) ?? 9.0,
        };
      }
    }

    final effectDesc = [
      if (areaEffect != null && areaEffect.isNotEmpty) areaEffect,
      if (areaDetails != null && areaDetails.isNotEmpty) areaDetails,
      if (effectShape != null && effectShape.isNotEmpty)
        effectSize != null ? '$effectShape de ${effectSize}m' : effectShape,
      if (rawEffect != null && rawEffect.isNotEmpty) rawEffect,
      if (targetType != null && targetType.isNotEmpty) targetType,
    ].join(' — ');

    final isArea =
        (areaEffect != null && areaEffect.isNotEmpty) ||
        (effectShape != null && effectShape.isNotEmpty) ||
        _normSemAcento(rawEffect ?? '').startsWith('area') ||
        targetNorm == 'area';

    final rawResSkill = row['resistence_skill']?.toString();
    final resSkill = rawResSkill == null
        ? null
        : (_normSemAcento(rawResSkill) == 'reflaxos'
            ? 'reflexos'
            : rawResSkill);
    final resEffect = row['resistence_effect']?.toString();
    ResistenciaMagia? resistencia;
    if ((resSkill != null && resSkill.isNotEmpty) ||
        (resEffect != null && resEffect.isNotEmpty)) {
      final normEff = _normSemAcento(resEffect ?? '');
      final resultado = normEff.contains('metade')
          ? 'reduz_metade'
          : (normEff.contains('anula') || normEff.contains('evita'))
              ? 'evita'
              : (resEffect ?? 'nenhuma');
      resistencia = ResistenciaMagia(
        tipoTeste: resSkill,
        resultadoSucesso: resultado,
      );
    }

    final enhRaw = JsonParseHelpers.decodeMapList(row['enhancements']);
    final aprimoramentos = <AprimoramentoMagia>[];
    for (var i = 0; i < enhRaw.length; i++) {
      final e = enhRaw[i];
      final descApr = (e['description'] ?? '').toString();
      final custoApr = JsonParseHelpers.toInt(e['cost']) ?? 0;
      final tipoAprim = (e['type'] ?? '').toString().toLowerCase();
      final extraMap = e['extra_details'] is Map
          ? Map<String, dynamic>.from(e['extra_details'] as Map)
          : null;
      final parsed = ClassificadorMagiaCombate.analisarAprimoramento(
        descricao: descApr,
        custoPm: custoApr,
        tipo: tipoAprim,
        preRequisito: e['requirement']?.toString(),
        extraDetails: extraMap,
      );
      aprimoramentos.add(
        AprimoramentoMagia(
          id: '${id}_aprim_$i',
          descricao: descApr,
          custoAdicionalPM: custoApr,
          preRequisitos: e['requirement']?.toString(),
          isTruque: parsed.isTruque,
          maxAplicacoes: parsed.maxAplicacoes,
          circuloMinimo: parsed.circuloMinimo,
          operacoes: parsed.operacoes,
        ),
      );
    }

    final nomeStr = (row['name'] ?? id).toString();
    final descStr = (row['description'] ?? '').toString();
    final matchFormula = RegExp(
      r'(\d+d\d+(?:\s*[+-]\s*\d+)?)',
      caseSensitive: false,
    ).firstMatch(descStr);
    final formulaBase = matchFormula?.group(1)?.replaceAll(' ', '');
    final ehCuraBase =
        nomeStr.toLowerCase().contains('curar') ||
        descStr.toLowerCase().contains('cura ') ||
        descStr.toLowerCase().contains('pontos de vida temporários');
    final modsBase = ClassificadorMagiaCombate.extrairModificadoresDaDescricao(
      descStr,
    );
    final invocacaoBase = ClassificadorMagiaCombate.invocacaoPadraoParaMagia(
      id,
      nomeStr,
    );

    return Magia(
      id: id,
      nome: nomeStr,
      tipo: (row['type'] ?? 'arcana').toString().trim().toLowerCase(),
      circulo: circulo,
      escola: escola,
      execucao: ExecucaoMagia(
        tipo: execTipo.isEmpty ? 'padrao' : execTipo,
        detalhes: row['execution_details']?.toString(),
      ),
      alcance: AlcanceMagia(
        tipo: alcanceTipo.isEmpty ? 'pessoal' : alcanceTipo,
        detalhes: rawRange != alcanceTipo && rawRange.isNotEmpty ? rawRange : null,
      ),
      efeito: EfeitoMagia(
        tipo: isArea ? 'area' : 'alvo',
        descricao: effectDesc.isEmpty ? null : effectDesc,
        formaArea: effectShape,
        tamanhoMetros: effectSize,
      ),
      duracao: DuracaoMagia(
        tipo: duracaoTipo.isEmpty ? 'instantanea' : duracaoTipo,
        detalhes: row['duration_details']?.toString(),
      ),
      resistencia: resistencia,
      descricao: descStr,
      aprimoramentos: aprimoramentos,
      formulaBase: formulaBase,
      ehCuraBase: ehCuraBase,
      modificadoresBase: modsBase,
      invocacaoBase: invocacaoBase,
    );
  }

  static Future<void> carregarMagias() async {
    _todas.clear();
    try {
      final rows = await CompendiumDatabase.queryByBooks(
        'magias',
        orderBy: 'circle ASC, name ASC',
      );
      _todas.addAll(rows.map(_fromSqliteRow));
      _reconstruirIndex();
    } catch (e, stack) {
      debugPrint('Erro ao carregar magias do SQLite: $e\n$stack');
      assert(false, 'Erro ao carregar magias do SQLite: $e');
    }
  }

  @visibleForTesting
  static void carregarParaTestes(List<Magia> magias) {
    _todas.clear();
    _todas.addAll(magias);
    _reconstruirIndex();
  }

  static List<Magia> filtrarPorClasseETipo({
    required String tipo,
    required int circuloMaximo,
  }) {
    return _todas
        .where(
          (m) =>
              (m.tipo == tipo || m.tipo == 'universal') &&
              m.circulo <= circuloMaximo,
        )
        .toList();
  }

  static Magia getById(String id) {
    final encontrada =
        _indexPorId[id] ??
        _indexPorId[id.toLowerCase()] ??
        _indexPorId[id.toUpperCase()];
    if (encontrada != null) return encontrada;

    return Magia(
      id: 'UNKNOWN',
      nome: 'Magia Desconhecida',
      tipo: 'arcana',
      circulo: 1,
      escola: 'desconhecida',
      execucao: const ExecucaoMagia(tipo: 'padrao'),
      alcance: const AlcanceMagia(tipo: 'pessoal'),
      efeito: const EfeitoMagia(tipo: 'alvo'),
      duracao: const DuracaoMagia(tipo: 'instantanea'),
      descricao: 'Magia não encontrada.',
      aprimoramentos: [],
    );
  }
}
