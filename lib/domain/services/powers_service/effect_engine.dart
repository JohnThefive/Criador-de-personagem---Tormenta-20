import 'dart:math';

import '../../entities/habilidades_complexas/linhagem_arcanista.dart';
import '../../entities/personagem/personagem.dart';
import '../../entities/personagem/poder.dart';
import '../data_services/call_poderes.dart';
import '../ficha_services/calculo_ficha_service.dart';

/// Ação ativável (toggle) de combate gerada por um Hook (ex.: Ataque Poderoso, Combate Defensivo, Fúria).
class CombatToggleAction {
  final String id;
  final String nome;
  final String descricaoCurta;
  final int pmCost;
  final String action;
  final int attackBonus;
  final int damageBonus;
  final int defenseBonus;
  final bool apenasCorpoACorpo;
  final bool porAtaque;
  final bool ativo;

  const CombatToggleAction({
    required this.id,
    required this.nome,
    required this.descricaoCurta,
    this.pmCost = 0,
    this.action = 'livre',
    this.attackBonus = 0,
    this.damageBonus = 0,
    this.defenseBonus = 0,
    this.apenasCorpoACorpo = false,
    this.porAtaque = false,
    this.ativo = false,
  });
}

/// Classificação transparente de cada poder avaliado nas 3 camadas de Hooks.
class PoderAvaliado {
  final Poder poder;
  final HookTier tier;
  final int? pmManualCost;
  final CombatToggleAction? toggleCombate;

  const PoderAvaliado({
    required this.poder,
    required this.tier,
    this.pmManualCost,
    this.toggleCombate,
  });

  bool get ehAutomatico => tier != HookTier.manualOnly;
  bool get ehPmActionManual => pmManualCost != null && pmManualCost! > 0;
}

/// Saída padronizada de todos os Hooks avaliados para a Ficha, Arena e LAN.
class HookEvaluationResult {
  final Map<String, List<ParcelaCalculo>> bonusStats;
  final Map<String, List<ParcelaCalculo>> bonusPericias;
  final Map<String, List<ParcelaCalculo>> bonusRdTipada;
  final Set<String> periciasTreinadasPorHook;
  final List<CombatToggleAction> togglesCombate;
  final List<PoderAvaliado> poderesAvaliados;

  const HookEvaluationResult({
    required this.bonusStats,
    required this.bonusPericias,
    required this.bonusRdTipada,
    required this.periciasTreinadasPorHook,
    required this.togglesCombate,
    required this.poderesAvaliados,
  });

  int somaStat(String target) =>
      (bonusStats[target] ?? const []).fold(0, (acc, p) => acc + p.valor);

  int somaPericia(String periciaKey) =>
      (bonusPericias[periciaKey.trim().toUpperCase()] ?? const [])
          .fold(0, (acc, p) => acc + p.valor);
}

class _HookAccumulator {
  final Map<String, List<ParcelaCalculo>> bonusStats = {};
  final Map<String, List<ParcelaCalculo>> bonusPericias = {};
  final Map<String, List<ParcelaCalculo>> bonusRdTipada = {};
  final Set<String> periciasTreinadasPorHook = {};
  final List<CombatToggleAction> togglesCombate = [];
  final List<PoderAvaliado> poderesAvaliados = [];

  void addStat(String target, ParcelaCalculo parcela) {
    (bonusStats[target] ??= []).add(parcela);
  }

  void addPericia(String skillKey, ParcelaCalculo parcela) {
    (bonusPericias[skillKey.trim().toUpperCase()] ??= []).add(parcela);
  }

  void addRdTipada(String tipo, ParcelaCalculo parcela) {
    (bonusRdTipada[tipo.trim().toLowerCase()] ??= []).add(parcela);
  }
}

typedef _CustomHookHandler = void Function(
  Personagem p,
  Poder poder,
  Map<String, dynamic> params,
  _HookAccumulator acc,
);

/// Motor de Hooks em 3 camadas (portado e adaptado do Sábio de Arton):
/// 1. `declarative`: bônus passivos e toggles compilados no SQLite (`stat_bonus`, `skill_bonus`, `combat_toggle`)
/// 2. `custom_handler`: handlers Dart isolados para regras com exceções/escalonamento
/// 3. `manual_only` / `pm_action_manual`: transparência total sem cálculos fictícios
class EffectEngine {
  const EffectEngine();

  static final Map<String, _CustomHookHandler> _customHandlers = {
    'poder_tormenta_escalavel': _handlePoderTormentaEscalavel,
    'linha_encouracado': _handleLinhaEncouracado,
    'deformidade_lefou': _handleDeformidadeLefou,
    'versatil_humano': _handleVersatilHumano,
    'memoria_postuma_osteon': _handleMemoriaPostumaOsteon,
    'ataque_especial': _handleAtaqueEspecial,
    'durao_guerreiro': _handleDuraoGuerreiro,
    'furia_barbaro': _handleFuriaBarbaro,
    'aumento_de_atributo': _handleNoOpCustom,
    'golpe_pessoal': _handleNoOpCustom,
    'forma_selvagem': _handleNoOpCustom,
    'engenhoqueiro': _handleNoOpCustom,
  };

  static const Map<String, ({HookTier tier, List<Map<String, dynamic>> hooks})>
      _fallbackHooksSemCatalogo = {
    'esquiva': (
      tier: HookTier.declarative,
      hooks: [
        {'hook': 'stat_bonus', 'target': 'defesa', 'value': 2},
        {'hook': 'skill_bonus', 'skills': ['reflexos'], 'value': 2},
      ],
    ),
    'vitalidade': (
      tier: HookTier.declarative,
      hooks: [
        {'hook': 'stat_bonus', 'target': 'pv_por_nivel', 'value': 1},
        {'hook': 'skill_bonus', 'skills': ['fortitude'], 'value': 2},
      ],
    ),
    'vontade_de_ferro': (
      tier: HookTier.declarative,
      hooks: [
        {'hook': 'stat_bonus', 'target': 'pm_cada_2_niveis', 'value': 1},
        {'hook': 'skill_bonus', 'skills': ['vontade'], 'value': 2},
      ],
    ),
    'atletico': (
      tier: HookTier.declarative,
      hooks: [
        {'hook': 'skill_bonus', 'skills': ['atletismo'], 'value': 2},
        {'hook': 'stat_bonus', 'target': 'deslocamento', 'value': 3},
      ],
    ),
    'investigador': (
      tier: HookTier.declarative,
      hooks: [
        {'hook': 'skill_bonus', 'skills': ['investigacao'], 'value': 2},
      ],
    ),
    'costas_largas': (
      tier: HookTier.declarative,
      hooks: [
        {'hook': 'stat_bonus', 'target': 'carga', 'value': 5},
      ],
    ),
    'estilo_de_arma_e_escudo': (
      tier: HookTier.declarative,
      hooks: [
        {
          'hook': 'stat_bonus',
          'target': 'defesa',
          'value': 2,
          'condition': 'escudo_equipado',
        },
      ],
    ),
    'encouracado': (
      tier: HookTier.customHandler,
      hooks: [
        {
          'hook': 'custom_handler',
          'handler': 'linha_encouracado',
          'params': {'role': 'base'},
        },
      ],
    ),
    'inexpugnavel': (
      tier: HookTier.customHandler,
      hooks: [
        {
          'hook': 'custom_handler',
          'handler': 'linha_encouracado',
          'params': {'role': 'inexpugnavel'},
        },
      ],
    ),
    'fanatico': (
      tier: HookTier.customHandler,
      hooks: [
        {
          'hook': 'custom_handler',
          'handler': 'linha_encouracado',
          'params': {'role': 'fanatico'},
        },
      ],
    ),
    'carapaca': (
      tier: HookTier.customHandler,
      hooks: [
        {
          'hook': 'custom_handler',
          'handler': 'poder_tormenta_escalavel',
          'params': {'target': 'defesa', 'base': 1, 'step_every_two_others': 1},
        },
      ],
    ),
    'antenas': (
      tier: HookTier.customHandler,
      hooks: [
        {
          'hook': 'custom_handler',
          'handler': 'poder_tormenta_escalavel',
          'params': {
            'skills': ['iniciativa', 'percepcao', 'vontade'],
            'base': 1,
            'step_every_two_others': 1,
          },
        },
      ],
    ),
    'articulacoes_flexiveis': (
      tier: HookTier.customHandler,
      hooks: [
        {
          'hook': 'custom_handler',
          'handler': 'poder_tormenta_escalavel',
          'params': {
            'skills': ['acrobacia', 'furtividade', 'reflexos'],
            'base': 1,
            'step_every_two_others': 1,
          },
        },
      ],
    ),
    'maos_membranosas': (
      tier: HookTier.customHandler,
      hooks: [
        {
          'hook': 'custom_handler',
          'handler': 'poder_tormenta_escalavel',
          'params': {
            'skills': ['atletismo', 'fortitude'],
            'base': 1,
            'step_every_two_others': 1,
          },
        },
      ],
    ),
    'olhos_vermelhos': (
      tier: HookTier.customHandler,
      hooks: [
        {
          'hook': 'custom_handler',
          'handler': 'poder_tormenta_escalavel',
          'params': {
            'skills': ['intimidacao'],
            'base': 1,
            'step_every_two_others': 1,
          },
        },
      ],
    ),
    // Poderes únicos de Origem (T20 JdA)
    'amigo_especial': (
      tier: HookTier.declarative,
      hooks: [
        {'hook': 'skill_bonus', 'skills': ['adestramento'], 'value': 5},
      ],
    ),
    'dom_artistico': (
      tier: HookTier.declarative,
      hooks: [
        {'hook': 'skill_bonus', 'skills': ['atuacao'], 'value': 2},
      ],
    ),
    'esse_cheiro': (
      tier: HookTier.declarative,
      hooks: [
        {'hook': 'skill_bonus', 'skills': ['fortitude'], 'value': 2},
      ],
    ),
    'coracao_heroico': (
      tier: HookTier.declarative,
      hooks: [
        {'hook': 'stat_bonus', 'target': 'pm_por_patamar', 'value': 3},
      ],
    ),
    // Poderes Concedidos com bônus passivos (T20 JdA)
    'astucia_da_serpente': (
      tier: HookTier.declarative,
      hooks: [
        {
          'hook': 'skill_bonus',
          'skills': ['enganacao', 'furtividade', 'intuicao'],
          'value': 2,
        },
      ],
    ),
    'compreender_os_ermos': (
      tier: HookTier.declarative,
      hooks: [
        {'hook': 'skill_bonus', 'skills': ['sobrevivencia'], 'value': 2},
      ],
    ),
    'escamas_draconicas': (
      tier: HookTier.declarative,
      hooks: [
        {'hook': 'stat_bonus', 'target': 'defesa', 'value': 2},
        {'hook': 'skill_bonus', 'skills': ['fortitude'], 'value': 2},
      ],
    ),
    'golpista_divino': (
      tier: HookTier.declarative,
      hooks: [
        {
          'hook': 'skill_bonus',
          'skills': ['enganacao', 'jogatina', 'ladinagem'],
          'value': 2,
        },
      ],
    ),
    'mente_analitica': (
      tier: HookTier.declarative,
      hooks: [
        {
          'hook': 'skill_bonus',
          'skills': ['intuicao', 'investigacao', 'vontade'],
          'value': 2,
        },
      ],
    ),
    'mente_vazia': (
      tier: HookTier.declarative,
      hooks: [
        {
          'hook': 'skill_bonus',
          'skills': ['iniciativa', 'percepcao', 'vontade'],
          'value': 2,
        },
      ],
    ),
    'talento_artistico': (
      tier: HookTier.declarative,
      hooks: [
        {
          'hook': 'skill_bonus',
          'skills': ['acrobacia', 'atuacao', 'diplomacia'],
          'value': 2,
        },
      ],
    ),
    'bencao_do_mana': (
      tier: HookTier.declarative,
      hooks: [
        {'hook': 'stat_bonus', 'target': 'pm_niveis_impares', 'value': 1},
      ],
    ),
  };

  static bool _temHookEfetivo(List<Map<String, dynamic>> hooks) =>
      hooks.any((h) => (h['hook'] ?? '').toString() != 'manual_only');

  /// Resolve hooks do poder a partir da própria instância, do catálogo SQLite ou fallback Dart.
  static ({HookTier tier, List<Map<String, dynamic>> hooks}) resolverHooks(
    Poder poder,
  ) => _resolverHooks(poder);

  /// Resolve hooks do poder a partir da própria instância, do catálogo SQLite ou fallback Dart.
  static ({HookTier tier, List<Map<String, dynamic>> hooks}) _resolverHooks(
    Poder poder,
  ) {
    if (_temHookEfetivo(poder.hooks)) {
      return (tier: poder.hookTier, hooks: poder.hooks);
    }
    final doCatalogo = BancoDePoderes.getByKey(poder.key);
    if (doCatalogo != null && _temHookEfetivo(doCatalogo.hooks)) {
      return (tier: doCatalogo.hookTier, hooks: doCatalogo.hooks);
    }
    final fallback = _fallbackHooksSemCatalogo[poder.key.trim().toLowerCase()];
    if (fallback != null) return fallback;
    return (tier: poder.hookTier, hooks: poder.hooks);
  }

  static ({int ataque, int dano, Set<String> ativos}) prepararAtaque(Personagem p, {required bool corpoACorpo}) {
    final ativos = {...p.togglesCombateAtivos};
    var ataque = 0;
    var dano = 0;
    for (final hook in avaliar(p).togglesCombate) {
      if (!hook.ativo || (hook.apenasCorpoACorpo && !corpoACorpo)) continue;
      ataque += hook.attackBonus;
      dano += hook.damageBonus;
      if (hook.porAtaque) ativos.remove(hook.id);
    }
    return (ataque: ataque, dano: dano, ativos: ativos);
  }

  static HookEvaluationResult avaliar(Personagem p) {
    final acc = _HookAccumulator();
    final poderes = p.poderesAtivos;

    for (final poder in poderes) {
      final resolvido = _resolverHooks(poder);
      int? pmManualCost;
      CombatToggleAction? toggleDoPoder;

      for (final hook in resolvido.hooks) {
        final tipo = (hook['hook'] ?? '').toString();
        switch (tipo) {
          case 'stat_bonus':
            _applyStatBonus(p, poder, hook, acc);
          case 'skill_bonus':
            _applySkillBonus(poder, hook, acc);
          case 'combat_toggle':
            toggleDoPoder = _applyCombatToggle(p, poder, hook, acc);
          case 'custom_handler':
            final handlerName = (hook['handler'] ?? '').toString();
            final params = hook['params'] is Map
                ? Map<String, dynamic>.from(hook['params'] as Map)
                : const <String, dynamic>{};
            final handler = _customHandlers[handlerName];
            if (handler != null) {
              final beforeToggles = acc.togglesCombate.length;
              handler(p, poder, params, acc);
              if (acc.togglesCombate.length > beforeToggles) {
                toggleDoPoder = acc.togglesCombate.last;
              }
            }
          case 'pm_action_manual':
            pmManualCost = (hook['pmCost'] ?? hook['pm_cost'] as num?)?.toInt();
          case 'manual_only':
          default:
            break;
        }
      }

      // Passivos nativos de escolhas de hooks (ex.: Híbrido, Conhecimento Enciclopédico, Resistência Elemental)
      _aplicarHooksDeEscolha(p, poder, acc);

      acc.poderesAvaliados.add(
        PoderAvaliado(
          poder: poder,
          tier: resolvido.tier,
          pmManualCost: pmManualCost,
          toggleCombate: toggleDoPoder,
        ),
      );
    }

    // Habilidades passivas automáticas de 1º nível das classes do personagem (Rastreador, Insolência, Autoconfiança, Linhagem Dracônica)
    _aplicarPassivosAutomaticosDeClasse(p, acc);

    return HookEvaluationResult(
      bonusStats: acc.bonusStats,
      bonusPericias: acc.bonusPericias,
      bonusRdTipada: acc.bonusRdTipada,
      periciasTreinadasPorHook: acc.periciasTreinadasPorHook,
      togglesCombate: acc.togglesCombate,
      poderesAvaliados: acc.poderesAvaliados,
    );
  }

  static bool _condicaoAtendida(Personagem p, String? condicao) {
    if (condicao == null || condicao.isEmpty) return true;
    switch (condicao) {
      case 'escudo_equipado':
        return p.escudoEquipado != null;
      case 'armadura_pesada':
        return p.usaArmaduraPesada;
      default:
        return true;
    }
  }

  static void _applyStatBonus(
    Personagem p,
    Poder poder,
    Map<String, dynamic> data,
    _HookAccumulator acc,
  ) {
    final target = data['target']?.toString();
    final value = (data['value'] as num?)?.toInt();
    final condicao = data['condition']?.toString();
    if (target == null || value == null || value == 0) return;
    if (!_condicaoAtendida(p, condicao)) return;

    final nivel = max(1, p.nivelPersonagem);
    if (target == 'pv_por_nivel') {
      acc.addStat('pv', ParcelaCalculo(rotulo: poder.nome, valor: value * nivel));
    } else if (target == 'pm_cada_2_niveis') {
      acc.addStat(
        'pm',
        ParcelaCalculo(rotulo: poder.nome, valor: value * (nivel ~/ 2)),
      );
    } else if (target == 'pm_por_nivel') {
      acc.addStat('pm', ParcelaCalculo(rotulo: poder.nome, valor: value * nivel));
    } else if (target == 'pm_niveis_impares') {
      final impares = (nivel + 1) ~/ 2;
      acc.addStat('pm', ParcelaCalculo(rotulo: poder.nome, valor: value * impares));
    } else if (target == 'pm_por_patamar') {
      final patamares = 1 +
          (nivel >= 5 ? 1 : 0) +
          (nivel >= 11 ? 1 : 0) +
          (nivel >= 17 ? 1 : 0);
      acc.addStat(
        'pm',
        ParcelaCalculo(rotulo: poder.nome, valor: value * patamares),
      );
    } else {
      acc.addStat(target, ParcelaCalculo(rotulo: poder.nome, valor: value));
    }
  }

  static void _applySkillBonus(
    Poder poder,
    Map<String, dynamic> data,
    _HookAccumulator acc,
  ) {
    final skills = (data['skills'] as List?) ?? const [];
    final value = (data['value'] as num?)?.toInt();
    if (value == null || value == 0) return;
    for (final s in skills) {
      acc.addPericia(
        s.toString(),
        ParcelaCalculo(rotulo: poder.nome, valor: value),
      );
    }
  }

  static CombatToggleAction _applyCombatToggle(
    Personagem p,
    Poder poder,
    Map<String, dynamic> data,
    _HookAccumulator acc,
  ) {
    final atk = (data['attackBonus'] as num?)?.toInt() ?? 0;
    final dmg = (data['damageBonus'] as num?)?.toInt() ?? 0;
    final def = (data['defenseBonus'] as num?)?.toInt() ?? 0;
    final pmCost = (data['pmCost'] as num?)?.toInt() ?? 0;
    final ativo = p.togglesCombateAtivos.contains(poder.key.toLowerCase());

    final partes = <String>[];
    if (atk != 0) partes.add('${atk > 0 ? '+' : ''}$atk Ataque');
    if (dmg != 0) partes.add('${dmg > 0 ? '+' : ''}$dmg Dano');
    if (def != 0) partes.add('${def > 0 ? '+' : ''}$def Defesa');

    final toggle = CombatToggleAction(
      id: poder.key.toLowerCase(),
      nome: poder.nome,
      descricaoCurta: partes.join(' • '),
      pmCost: pmCost,
      action: (data['action'] ?? 'livre').toString(),
      apenasCorpoACorpo: data['condition'] == 'corpo_a_corpo',
      porAtaque: data['duration'] == 'ataque',
      attackBonus: atk,
      damageBonus: dmg,
      defenseBonus: def,
      ativo: ativo,
    );
    acc.togglesCombate.add(toggle);
    if (ativo && def != 0) {
      acc.addStat('defesa', ParcelaCalculo(rotulo: poder.nome, valor: def));
    }
    return toggle;
  }

  static void _handlePoderTormentaEscalavel(
    Personagem p,
    Poder poder,
    Map<String, dynamic> params,
    _HookAccumulator acc,
  ) {
    final totalTormenta = p.totalPoderesTormenta;
    final outros = max(0, totalTormenta - 1);
    final base = (params['base'] as num?)?.toInt() ?? 1;
    final step = (params['step_every_two_others'] as num?)?.toInt() ?? 1;
    final valor = base + (outros ~/ 2) * step;

    final target = params['target']?.toString();
    if (target != null && target.isNotEmpty) {
      acc.addStat(target, ParcelaCalculo(rotulo: poder.nome, valor: valor));
    }
    final skills = (params['skills'] as List?) ?? const [];
    for (final s in skills) {
      acc.addPericia(
        s.toString(),
        ParcelaCalculo(rotulo: poder.nome, valor: valor),
      );
    }
  }

  static void _handleLinhaEncouracado(
    Personagem p,
    Poder poder,
    Map<String, dynamic> params,
    _HookAccumulator acc,
  ) {
    if (!p.usaArmaduraPesada) return;
    final role = (params['role'] ?? 'base').toString();
    if (role == 'base' ||
        (role == 'inexpugnavel' && p.chavesPoderesAtivos.contains('encouracado')) ||
        (role == 'fanatico' && p.chavesPoderesAtivos.contains('encouracado'))) {
      acc.addStat('defesa', ParcelaCalculo(rotulo: poder.nome, valor: 2));
    }
  }

  static void _handleDeformidadeLefou(
    Personagem p,
    Poder poder,
    Map<String, dynamic> params,
    _HookAccumulator acc,
  ) {
    for (final k in p.periciasDeformidadeLefou) {
      acc.addPericia(k, ParcelaCalculo(rotulo: poder.nome, valor: 2));
    }
  }

  static void _handleVersatilHumano(
    Personagem p,
    Poder poder,
    Map<String, dynamic> params,
    _HookAccumulator acc,
  ) {
    for (final k in const ['versatil_pericia_1', 'versatil_pericia_2']) {
      final v = p.escolhasHooks[k]?.toString();
      if (v != null && v.isNotEmpty) {
        acc.periciasTreinadasPorHook.add(v.toUpperCase());
      }
    }
  }

  static void _handleMemoriaPostumaOsteon(
    Personagem p,
    Poder poder,
    Map<String, dynamic> params,
    _HookAccumulator acc,
  ) {
    final v = p.escolhasHooks['memoria_postuma_pericia']?.toString();
    if (v != null && v.isNotEmpty) {
      acc.periciasTreinadasPorHook.add(v.toUpperCase());
    }
  }

  static void _handleAtaqueEspecial(
    Personagem p,
    Poder poder,
    Map<String, dynamic> params,
    _HookAccumulator acc,
  ) {
    final nivelGuerreiro = p.classes
        .where((c) => c.classeDefinicao.idClasse.toLowerCase() == 'guerreiro')
        .fold<int>(0, (sum, c) => sum + c.nivel);
    final degraus = nivelGuerreiro >= 17
        ? 5
        : nivelGuerreiro >= 13
            ? 4
            : nivelGuerreiro >= 9
                ? 3
                : nivelGuerreiro >= 5
                    ? 2
                    : 1;
    acc.togglesCombate.add(
      CombatToggleAction(
        id: 'ataque_especial',
        nome: poder.nome,
        descricaoCurta: '+${degraus * 4} Ataque ou Dano ($degraus PM)',
        pmCost: degraus,
        action: 'livre',
        porAtaque: true,
        attackBonus: degraus * 4,
        ativo: p.togglesCombateAtivos.contains('ataque_especial'),
      ),
    );
  }

  static void _handleDuraoGuerreiro(
    Personagem p,
    Poder poder,
    Map<String, dynamic> params,
    _HookAccumulator acc,
  ) {
    acc.togglesCombate.add(
      CombatToggleAction(
        id: 'durao',
        nome: poder.nome,
        descricaoCurta: 'Reduz dano à metade (3 PM • Reação)',
        pmCost: 3,
        action: 'reacao',
        ativo: p.togglesCombateAtivos.contains('durao'),
      ),
    );
  }

  static void _handleFuriaBarbaro(
    Personagem p,
    Poder poder,
    Map<String, dynamic> params,
    _HookAccumulator acc,
  ) {
    final nivelBarbaro = p.classes
        .where((c) => c.classeDefinicao.idClasse.toLowerCase() == 'barbaro')
        .fold<int>(0, (sum, c) => sum + c.nivel);
    final bonus = nivelBarbaro >= 16
        ? 5
        : nivelBarbaro >= 11
            ? 4
            : nivelBarbaro >= 6
                ? 3
                : 2;
    acc.togglesCombate.add(
      CombatToggleAction(
        id: 'furia',
        nome: poder.nome,
        descricaoCurta: '+$bonus Ataque e Dano corpo a corpo (2 PM)',
        pmCost: 2,
        action: 'livre',
        apenasCorpoACorpo: true,
        attackBonus: bonus,
        damageBonus: bonus,
        ativo: p.togglesCombateAtivos.contains('furia'),
      ),
    );
  }

  static void _handleNoOpCustom(
    Personagem p,
    Poder poder,
    Map<String, dynamic> params,
    _HookAccumulator acc,
  ) {}

  static void _aplicarHooksDeEscolha(
    Personagem p,
    Poder poder,
    _HookAccumulator acc,
  ) {
    switch (poder.key.toLowerCase()) {
      case 'hibrido':
        final per = p.escolhasHooks['hibrido_pericia']?.toString();
        if (per != null && per.isNotEmpty) {
          acc.periciasTreinadasPorHook.add(per.toUpperCase());
        }
      case 'conhecimento_enciclopedico':
        for (final k in const [
          'conhecimento_enciclopedico_1',
          'conhecimento_enciclopedico_2',
        ]) {
          final per = p.escolhasHooks[k]?.toString();
          if (per != null && per.isNotEmpty) {
            acc.periciasTreinadasPorHook.add(per.toUpperCase());
          }
        }
      case 'resistencia_elemental':
        final elem = p.escolhasHooks['qareen_elemento']?.toString();
        if (elem != null && elem.isNotEmpty) {
          acc.addRdTipada(elem, ParcelaCalculo(rotulo: poder.nome, valor: 10));
        }
      case 'habitante_do_deserto':
        acc.addRdTipada('fogo', ParcelaCalculo(rotulo: poder.nome, valor: 10));
      case 'fulgor_solar':
        acc.addRdTipada('frio', ParcelaCalculo(rotulo: poder.nome, valor: 5));
        acc.addRdTipada('trevas', ParcelaCalculo(rotulo: poder.nome, valor: 5));
    }
  }

  static void _aplicarPassivosAutomaticosDeClasse(
    Personagem p,
    _HookAccumulator acc,
  ) {
    for (final c in p.classes) {
      if (c.nivel < 1) continue;
      final id = c.classeDefinicao.idClasse.trim().toLowerCase();

      // Caçador — Rastreador: +2 em Sobrevivência
      if (id == 'cacador' || id == 'caçador') {
        acc.addPericia(
          'SOBREVIVENCIA',
          const ParcelaCalculo(rotulo: 'Rastreador', valor: 2),
        );
      }

      // Bucaneiro — Insolência: soma CAR (positivo, limitado pelo nível de Bucaneiro) na Defesa sem armadura pesada
      if (id == 'bucaneiro' && !p.usaArmaduraPesada) {
        final modCar = p.getValorFinal('CAR');
        final bonus = min(c.nivel, max(0, modCar));
        if (bonus > 0) {
          acc.addStat(
            'defesa',
            ParcelaCalculo(rotulo: 'Insolência', valor: bonus),
          );
        }
      }

      // Nobre — Autoconfiança: usa CAR em vez de DES na Defesa (mesmo com armadura pesada)
      if (id == 'nobre') {
        final modCar = p.getValorFinal('CAR');
        final modDesAplicado = p.usaArmaduraPesada
            ? 0
            : p.getValorFinal('DES');
        if (modCar > modDesAplicado) {
          acc.addStat(
            'defesa',
            ParcelaCalculo(
              rotulo: 'Autoconfiança',
              valor: modCar - modDesAplicado,
            ),
          );
        }
      }

      // Feiticeiro — Linhagem Dracônica: RD 5 ao elemento escolhido
      final lin = c.linhagemEscolhida;
      if (lin is LinhagemDraconica) {
        acc.addRdTipada(
          lin.tipoDanoEscolhido.name,
          const ParcelaCalculo(rotulo: 'Herança Dracônica', valor: 5),
        );
      }

      // Lutador — Casca Grossa (Nv. 3+): soma CON (limitado pelo nível) na Defesa sem armadura pesada +1 a cada 4 níveis a partir do 7º
      if (id == 'lutador' && c.nivel >= 3 && !p.usaArmaduraPesada) {
        final modCon = p.getValorFinal('CON');
        final bonusCon = min(c.nivel, max(0, modCon));
        final bonusNivel = c.nivel >= 7 ? ((c.nivel - 3) ~/ 4) : 0;
        final totalCasca = bonusCon + bonusNivel;
        if (totalCasca > 0) {
          acc.addStat(
            'defesa',
            ParcelaCalculo(rotulo: 'Casca Grossa', valor: totalCasca),
          );
        }
      }

      // Bárbaro — Fúria (habilidade fixa de 1º nível): garante toggle de combate mesmo sem poder duplicado
      if (id == 'barbaro' && !acc.togglesCombate.any((t) => t.id == 'furia')) {
        final bonus = c.nivel >= 16
            ? 5
            : c.nivel >= 11
                ? 4
                : c.nivel >= 6
                    ? 3
                    : 2;
        acc.togglesCombate.add(
          CombatToggleAction(
            id: 'furia',
            nome: 'Fúria',
            descricaoCurta: '+$bonus Ataque e Dano corpo a corpo (2 PM)',
            pmCost: 2,
            action: 'livre',
            apenasCorpoACorpo: true,
            attackBonus: bonus,
            damageBonus: bonus,
            ativo: p.togglesCombateAtivos.contains('furia'),
          ),
        );
      }

      // Cavaleiro — Caminho Bastião (5º nível): RD 5 com armadura pesada; Baluarte e Duelo
      if (id == 'cavaleiro') {
        final caminhoHook =
            p.escolhasHooks['cavaleiro_caminho']?.toString().trim().toLowerCase() ??
            '';
        final ehBastiao =
            (c.caminhoEscolhido?.nome.trim().toLowerCase().contains('basti') ??
                false) ||
            caminhoHook.contains('basti');
        if (ehBastiao && c.nivel >= 5 && p.usaArmaduraPesada) {
          acc.addStat(
            'rd',
            const ParcelaCalculo(rotulo: 'Bastião (Cavaleiro)', valor: 5),
          );
        }
        if (p.togglesCombateAtivos.contains('baluarte')) {
          final bonusBaluarte = 2 + 2 * ((c.nivel - 1) ~/ 4);
          acc.addStat(
            'defesa',
            ParcelaCalculo(rotulo: 'Baluarte', valor: bonusBaluarte),
          );
          for (final res in const ['FORTITUDE', 'REFLEXOS', 'VONTADE']) {
            acc.addPericia(
              res,
              ParcelaCalculo(rotulo: 'Baluarte', valor: bonusBaluarte),
            );
          }
        }
        if (!acc.togglesCombate.any((t) => t.id == 'duelo')) {
          final bonusDuelo = 2 + ((c.nivel - 1) ~/ 5);
          acc.togglesCombate.add(
            CombatToggleAction(
              id: 'duelo',
              nome: 'Duelo',
              descricaoCurta: '+$bonusDuelo Ataque e Dano contra o alvo (2 PM)',
              pmCost: 2,
              action: 'livre',
              attackBonus: bonusDuelo,
              damageBonus: bonusDuelo,
              ativo: p.togglesCombateAtivos.contains('duelo'),
            ),
          );
        }
      }

      // Bardo — Inspiração (1º nível): +1 (+1 a cada 4 níveis) em testes de perícia enquanto ativa
      if (id == 'bardo') {
        final bonusInsp = 1 + ((c.nivel - 1) ~/ 4);
        if (p.togglesCombateAtivos.contains('inspiracao')) {
          acc.addStat(
            'todas_pericias',
            ParcelaCalculo(rotulo: 'Inspiração', valor: bonusInsp),
          );
        }
        if (!acc.togglesCombate.any((t) => t.id == 'inspiracao')) {
          acc.togglesCombate.add(
            CombatToggleAction(
              id: 'inspiracao',
              nome: 'Inspiração',
              descricaoCurta: '+$bonusInsp em testes de perícia (2 PM)',
              pmCost: 2,
              action: 'padrao',
              attackBonus: bonusInsp,
              ativo: p.togglesCombateAtivos.contains('inspiracao'),
            ),
          );
        }
      }

      // Paladino — Aura Sagrada (3º nível): +CAR em testes de resistência enquanto ativa
      if (id == 'paladino' && c.nivel >= 3) {
        final bonusAura = max(0, p.getValorFinal('CAR'));
        if (p.togglesCombateAtivos.contains('aura_sagrada') && bonusAura > 0) {
          for (final res in const ['FORTITUDE', 'REFLEXOS', 'VONTADE']) {
            acc.addPericia(
              res,
              ParcelaCalculo(rotulo: 'Aura Sagrada', valor: bonusAura),
            );
          }
        }
        if (!acc.togglesCombate.any((t) => t.id == 'aura_sagrada')) {
          acc.togglesCombate.add(
            CombatToggleAction(
              id: 'aura_sagrada',
              nome: 'Aura Sagrada',
              descricaoCurta: '+$bonusAura em Resistências na cena (1 PM)',
              pmCost: 1,
              action: 'livre',
              ativo: p.togglesCombateAtivos.contains('aura_sagrada'),
            ),
          );
        }
      }
    }
  }
}
