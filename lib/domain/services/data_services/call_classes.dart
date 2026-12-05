import 'dart:collection';
import 'package:flutter/foundation.dart';
import '../../../core/database/compendium_database.dart';
import '../../../core/database/json_parse_helpers.dart';
import '../../entities/personagem/classe.dart';
import '../../entities/personagem/proficiencias.dart';
import 'call_pericias.dart';
import 'call_poderes.dart';

class BancoDeClasses {
  static List<Classe> _dados = [];
  static final Map<String, Classe> _indexPorId = {};
  static final Map<String, Classe> _indexPorNome = {};

  static const Map<String, String> _iconesPorClasse = {
    'arcanista': 'crystal_ball',
    'barbaro': 'axe',
    'bardo': 'harp',
    'bucaneiro': 'saber-and-pistol',
    'cacador': 'bow_arrow',
    'cavaleiro': 'shield',
    'clerigo': 'sun',
    'druida': 'leaf',
    'guerreiro': 'crossed_swords',
    'inventor': 'gears',
    'ladino': 'dagger',
    'lutador': 'fist',
    'nobre': 'crown',
    'paladino': 'winged_sword',
  };

  static const Map<String, List<CaminhoDeClasse>> _caminhosOficiais = {
    'arcanista': [
      CaminhoDeClasse(
        nome: 'Bruxo',
        atributoChave: 'INT',
        descricao: 'Lança magias através de um foco arcano. Atributo-chave: Inteligência.',
        temFocoMagico: true,
        nivelLiberado: 1,
      ),
      CaminhoDeClasse(
        nome: 'Feiticeiro',
        atributoChave: 'CAR',
        descricao: 'Magia inata proveniente de uma linhagem sobrenatural. Atributo-chave: Carisma.',
        nivelLiberado: 1,
      ),
      CaminhoDeClasse(
        nome: 'Mago',
        atributoChave: 'INT',
        descricao: 'Estuda e prepara magias em um grimório. Atributo-chave: Inteligência.',
        nivelLiberado: 1,
      ),
    ],
    'cavaleiro': [
      CaminhoDeClasse(
        nome: 'Bastião',
        atributoChave: 'CON',
        descricao: 'Recebe redução de dano e especialização defensiva em armadura pesada.',
        nivelLiberado: 5,
      ),
      CaminhoDeClasse(
        nome: 'Montaria',
        atributoChave: 'CAR',
        descricao: 'Recebe um cavalo de guerra como parceiro montaria.',
        nivelLiberado: 5,
      ),
    ],
    'paladino': [
      CaminhoDeClasse(
        nome: 'Égide Sagrada',
        atributoChave: 'CAR',
        descricao: 'Recobre seu escudo de energia divina somando Carisma na Defesa sua e de aliados adjacentes.',
        nivelLiberado: 5,
      ),
      CaminhoDeClasse(
        nome: 'Montaria Sagrada',
        atributoChave: 'CAR',
        descricao: 'Pode invocar uma montaria divina fiel por 2 PM.',
        nivelLiberado: 5,
      ),
    ],
  };

  static String _norm(String raw) {
    const com = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
    const sem = 'aaaaaeeeeiiiiooooouuuucn';
    var s = raw.trim().toLowerCase();
    for (var i = 0; i < com.length; i++) {
      s = s.replaceAll(com[i], sem[i]);
    }
    return s;
  }

  static String _periciaKeyPorNome(String nome) {
    final alvo = _norm(nome);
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

  static void _reconstruirIndex() {
    _indexPorId.clear();
    _indexPorNome.clear();
    for (final c in _dados) {
      _indexPorId[c.idClasse.trim().toLowerCase()] = c;
      _indexPorNome[c.nome.trim().toLowerCase()] = c;
    }
  }

  static Future<void> carregar() async {
    if (BancoDePericias.todas.isEmpty) {
      await BancoDePericias.carregarPericias();
    }
    if (BancoDePoderes.catalogoCompletoPorId.isEmpty) {
      await BancoDePoderes.carregar();
    }

    try {
      final rows = await CompendiumDatabase.queryByBooks(
        'classes',
        orderBy: 'name ASC',
      );

      _dados = rows.map((row) {
        final id = (row['id'] ?? '').toString().trim().toLowerCase();
        final nome = (row['name'] ?? id).toString();
        final hp = JsonParseHelpers.decodeMap(row['hit_points']);
        final mp = JsonParseHelpers.decodeMap(row['mana_points']);
        final skills = JsonParseHelpers.decodeMap(row['skills']);
        final profsMap = JsonParseHelpers.decodeMap(row['proficiencies']);
        final progRaw = JsonParseHelpers.decodeMapList(row['progression']);

        // Proficiências: todas as classes começam com armas simples e (exceto arcanista) armaduras leves
        final profs = <TipoProficiencia>{TipoProficiencia.armasSimples};
        if (id != 'arcanista') {
          profs.add(TipoProficiencia.armadurasLeves);
        }
        final weapons = JsonParseHelpers.decodeStringList(profsMap['weapons']);
        for (final w in weapons) {
          final lw = w.toLowerCase();
          if (lw.contains('marcia')) profs.add(TipoProficiencia.armasMarciais);
        }
        final armors = JsonParseHelpers.decodeStringList(profsMap['armors']);
        for (final a in armors) {
          final la = a.toLowerCase();
          if (la.contains('pesad')) {
            profs.add(TipoProficiencia.armadurasPesadas);
            profs.add(TipoProficiencia.armadurasLeves);
          } else if (la.contains('leve')) {
            profs.add(TipoProficiencia.armadurasLeves);
          }
        }
        if (JsonParseHelpers.toBool(profsMap['shields'])) {
          profs.add(TipoProficiencia.escudos);
        }

        // Perícias obrigatórias, exclusivas ("ou") e lista de escolha
        final periciasFixas = <String>[];
        final periciasExclusivas = <List<String>>[];
        final mandatory = JsonParseHelpers.decodeList(skills['mandatory']);
        for (final item in mandatory) {
          if (item is Map) {
            if (item['choose_one'] is List) {
              final grupo = (item['choose_one'] as List)
                  .whereType<Map>()
                  .map((m) => _periciaKeyPorNome((m['name'] ?? '').toString()))
                  .toList();
              if (grupo.isNotEmpty) periciasExclusivas.add(grupo);
            } else if (item['name'] is String) {
              periciasFixas.add(_periciaKeyPorNome(item['name'] as String));
            }
          }
        }
        final qtdEscolha = JsonParseHelpers.toInt(skills['choose_amount']) ?? 2;
        final chooseFrom = JsonParseHelpers.decodeList(skills['choose_from']);
        final periciasOpcoes = chooseFrom
            .whereType<Map>()
            .map((m) => _periciaKeyPorNome((m['name'] ?? '').toString()))
            .toSet()
            .toList();

        // Progressão e habilidades fixas resolvidas pela tabela `poderes`
        final tabelaProg = <int, List<String>>{};
        final habilidadesFixas = <String, String>{};
        for (final lvlMap in progRaw) {
          final nivel = JsonParseHelpers.toInt(lvlMap['level']);
          if (nivel == null) continue;
          final absIds = JsonParseHelpers.decodeStringList(lvlMap['abilities']);
          final nomesNivel = <String>[];
          for (final aid in absIds) {
            final poder = BancoDePoderes.getByKey(aid);
            final rotulo = poder?.nome ?? aid.replaceAll('_', ' ');
            nomesNivel.add(rotulo);
            if (poder != null && !habilidadesFixas.containsKey(poder.nome)) {
              habilidadesFixas[poder.nome] = poder.descricao;
            }
          }
          tabelaProg[nivel] = nomesNivel;
        }

        final pmNivel = JsonParseHelpers.toInt(mp['per_level']) ?? 3;
        return Classe(
          idClasse: id,
          nome: nome,
          pvInicial: JsonParseHelpers.toInt(hp['initial']) ?? 12,
          pvPorNivel: JsonParseHelpers.toInt(hp['per_level']) ?? 3,
          pmInicial: JsonParseHelpers.toInt(mp['initial']) ?? pmNivel,
          pmPorNivel: pmNivel,
          proficiencias: profs.toList(),
          periciasFixas: periciasFixas,
          periciasEscolhaExclusiva: periciasExclusivas,
          periciasOpcoes: periciasOpcoes,
          qtdPericiasEscolha: qtdEscolha,
          icone: _iconesPorClasse[id] ?? 'player',
          descricaoclasse:
              'Classe básica de Tormenta20 (Edição Jogo do Ano): $nome.',
          caminhosDisponiveis: _caminhosOficiais[id] ?? const [],
          tabelaDeProgressao: tabelaProg,
          habilidadesFixas: habilidadesFixas,
        );
      }).toList();

      _reconstruirIndex();
    } catch (e, stack) {
      debugPrint('Erro ao carregar classes do SQLite: $e\n$stack');
      assert(false, 'Erro ao carregar classes do SQLite: $e');
    }
  }

  @visibleForTesting
  static void carregarParaTestes(List<Classe> classes) {
    _dados = List.from(classes);
    _reconstruirIndex();
  }

  static List<Classe> get todas => UnmodifiableListView(_dados);
  static bool get estaCarregado => _dados.isNotEmpty;

  static Classe? getById(String idClasse) =>
      _indexPorId[idClasse.trim().toLowerCase()];

  static Classe? getByNome(String nome) =>
      _indexPorNome[nome.trim().toLowerCase()];
}
