import 'dart:collection';
import 'package:flutter/foundation.dart';
import '../../../core/database/compendium_database.dart';
import '../../../core/database/json_parse_helpers.dart';
import '../../entities/personagem/pericias.dart';

class BancoDePericias {
  static List<Pericia> _todas = [];
  static final Map<String, Pericia> _indexPorKey = {};

  static const Set<String> _exigemFerramenta = {'CURA', 'LADINAGEM', 'OFICIO'};

  static const List<
    ({String key, String label, String descricao, String acoes})
  >
  _oficiosEspecializados = [
    (
      key: 'OFICIO_ALQUIMISTA',
      label: 'Ofício (Alquimista)',
      descricao:
          'Permite fabricar preparados alquímicos, catalisadores, venenos e poções mágicas (com o poder Poções). Exige instrumentos de alquimista (sem eles, –5 no teste).',
      acoes: 'Fabricar Alquímicos, Identificar Poções, Sustento.',
    ),
    (
      key: 'OFICIO_ARMEIRO',
      label: 'Ofício (Armeiro)',
      descricao:
          'Permite forjar, consertar e aprimorar armas, armaduras e escudos, inclusive itens superiores com melhorias. Exige instrumentos de armeiro (sem eles, –5 no teste).',
      acoes: 'Fabricar Armas/Armaduras, Consertar, Sustento.',
    ),
    (
      key: 'OFICIO_ARTESANATO',
      label: 'Ofício (Artesanato)',
      descricao:
          'Permite criar e reparar equipamentos de aventura, ferramentas, itens esotéricos, instrumentos musicais e veículos. Exige instrumentos de artesão (sem eles, –5 no teste).',
      acoes: 'Fabricar Equipamentos/Esotéricos, Reparar, Sustento.',
    ),
    (
      key: 'OFICIO_COZINHEIRO',
      label: 'Ofício (Culinária)',
      descricao:
          'Permite preparar pratos especiais que concedem benefícios temporários (como PV/PM temporários ou bônus em testes) ao grupo durante o descanso. Exige utensílios de cozinha (sem eles, –5 no teste).',
      acoes: 'Preparar Pratos Especiais, Sustento.',
    ),
    (
      key: 'OFICIO_ENGENHOQUEIRO',
      label: 'Ofício (Engenhoqueiro)',
      descricao:
          'Permite fabricar, operar e reparar engenhocas — dispositivos mecânicos capazes de simular efeitos de magias sem gastar PM (usado pelo poder Engenhoqueiro). Exige ferramentas de engenhoqueiro (sem eles, –5 no teste).',
      acoes: 'Fabricar Engenhocas, Ativar Engenhoca, Reparar.',
    ),
    (
      key: 'OFICIO_ESCRIBA',
      label: 'Ofício (Escriba)',
      descricao:
          'Permite redigir documentos oficiais, copiar textos e escrever pergaminhos mágicos (com o poder Escrever Pergaminho), além de auxiliar em registros e pesquisa. Exige pena, tinta e pergaminho (sem eles, –5 no teste).',
      acoes: 'Escrever Pergaminhos, Copiar Documentos, Sustento.',
    ),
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
            descricao: esp.descricao,
            acoesExecutadas: esp.acoes,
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
