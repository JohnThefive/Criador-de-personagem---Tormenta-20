import 'dart:collection';
import 'package:flutter/foundation.dart';
import '../../../core/database/compendium_database.dart';
import '../../../core/database/json_parse_helpers.dart';
import '../../entities/magia/magia.dart';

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

  static Magia _fromSqliteRow(Map<String, Object?> row) {
    final id = (row['id'] ?? '').toString().trim();
    final schoolRaw = (row['school'] ?? 'universal').toString().trim().toLowerCase();
    final escola = _escolaMap[schoolRaw] ?? schoolRaw;
    final circulo = JsonParseHelpers.toInt(row['circle']) ?? 1;

    final execTipo = _normSemAcento((row['execution'] ?? 'padrao').toString());
    final alcanceTipo = _normSemAcento((row['range'] ?? 'pessoal').toString());
    final duracaoTipo = _normSemAcento((row['duration'] ?? 'instantanea').toString());

    final areaEffect = row['area_effect']?.toString();
    final areaDetails = row['area_effect_details']?.toString();
    final effectShape = row['effect_shape']?.toString();
    final effectSize = JsonParseHelpers.toDouble(row['effect_size']);
    final targetType = row['target_type']?.toString();
    final effectDesc = [
      if (areaEffect != null && areaEffect.isNotEmpty) areaEffect,
      if (areaDetails != null && areaDetails.isNotEmpty) areaDetails,
      if (effectShape != null && effectShape.isNotEmpty)
        effectSize != null ? '$effectShape de ${effectSize}m' : effectShape,
      if (row['effect'] != null && row['effect'].toString().isNotEmpty)
        row['effect'].toString(),
      if (targetType != null && targetType.isNotEmpty) targetType,
    ].join(' — ');

    final isArea = (areaEffect != null && areaEffect.isNotEmpty) ||
        (effectShape != null && effectShape.isNotEmpty);

    final resSkill = row['resistence_skill']?.toString();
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
      final tipoAprim = (e['type'] ?? '').toString().toLowerCase();
      aprimoramentos.add(
        AprimoramentoMagia(
          id: '${id}_aprim_$i',
          descricao: (e['description'] ?? '').toString(),
          custoAdicionalPM: JsonParseHelpers.toInt(e['cost']) ?? 0,
          preRequisitos: e['requirement']?.toString(),
          isTruque: tipoAprim == 'truque',
        ),
      );
    }

    return Magia(
      id: id,
      nome: (row['name'] ?? id).toString(),
      tipo: (row['type'] ?? 'arcana').toString().trim().toLowerCase(),
      circulo: circulo,
      escola: escola,
      execucao: ExecucaoMagia(
        tipo: execTipo.isEmpty ? 'padrao' : execTipo,
        detalhes: row['execution_details']?.toString(),
      ),
      alcance: AlcanceMagia(
        tipo: alcanceTipo.isEmpty ? 'pessoal' : alcanceTipo,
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
      descricao: (row['description'] ?? '').toString(),
      aprimoramentos: aprimoramentos,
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
