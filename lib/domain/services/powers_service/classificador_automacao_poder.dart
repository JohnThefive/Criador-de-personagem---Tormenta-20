import '../../entities/personagem/poder.dart';
import 'effect_engine.dart';

/// Nível real de automação de um poder na ficha e no combate do app.
enum StatusAutomacaoPoder {
  automatico(
    rotulo: 'Auto na ficha',
    resumoInline: 'Já somado nos cálculos',
    explicacaoCurta:
        'Aplicado automaticamente nos cálculos da ficha (PV, PM, Defesa, perícias ou ataques).',
  ),
  ativavel(
    rotulo: 'Ativar na ficha',
    resumoInline: 'Botão pronto na ficha/ataque',
    explicacaoCurta:
        'Não é fixo: o app oferece um botão ou opção na ficha/ataque para você ligar quando usar.',
  ),
  manual(
    rotulo: 'Ajuste manual',
    resumoInline: 'Você aplica/edita na ficha',
    explicacaoCurta:
        'Lembrete de mesa: o app não altera a ficha sozinho — lembre-se deste poder e ajuste quando usar.',
  );

  final String rotulo;
  final String resumoInline;
  final String explicacaoCurta;

  const StatusAutomacaoPoder({
    required this.rotulo,
    required this.resumoInline,
    required this.explicacaoCurta,
  });
}

/// Classifica de forma determinística se um [Poder] é aplicado automaticamente,
/// ativável por botão/toggle pronto ou gerenciado manualmente pelo jogador.
class ClassificadorAutomacaoPoder {
  ClassificadorAutomacaoPoder._();

  /// Poderes explicitamente manuais (mesmo que tenham handler no-op no catálogo).
  static const Set<String> _chavesManuais = {
    'aumento_de_atributo',
  };

  /// Handlers `custom_handler` no-op no EffectEngine que não aplicam bônus passivo.
  static const Set<String> _handlersNoOp = {
    'aumento_de_atributo',
    'golpe_pessoal',
    'forma_selvagem',
    'engenhoqueiro',
  };

  /// Poderes tratados por botões/opções dedicadas na ficha, ataque, reação ou painel de classe.
  static const Set<String> _chavesAtivaveis = {
    'ataque_poderoso',
    'combate_defensivo',
    'furia',
    'frenesi',
    'golpe_poderoso',
    'golpe_divino',
    'vindicacao',
    'ataque_especial',
    'ataque_extra',
    'ataque_furtivo',
    'assassinar',
    'golpe_relampago',
    'trocacao',
    'golpe_imprudente',
    'marca_da_presa',
    'escaramuca',
    'bote',
    'audacia',
    'duelo',
    'investida_destruidora',
    'golpe_elemental',
    'engenhosidade',
    'durao',
    'rolamento_defensivo',
    'aparar',
    'bloqueio_com_escudo',
    'forca_dos_penhascos',
    'baluarte',
    'mira_apurada',
    'ponto_fraco',
    'cura_pelas_maos',
    'golpe_pessoal',
    'forma_selvagem',
    'engenhoqueiro',
    'inspiracao',
    'palavras_afiadas',
    'sorte_de_nimb',
    'evasao',
    'evasao_aprimorada',
  };

  /// Poderes passivos aplicados diretamente por CalculoFichaService / MotorModificadores / Ataque.
  static const Set<String> _chavesAutomaticas = {
    'acuidade_com_arma',
    'dom_da_esperanca',
    'totem_espiritual',
    'afinidade_com_a_tormenta',
    'carapaca_corrompida',
    'bolsoes_insanos',
    'critico_brutal',
    'ataque_preciso',
    'bravata_imprudente',
    'chifres',
    'mordida',
    'presas_primordiais',
    'dentes_afiados',
    'estilo_desarmado',
    'esgrima_magica',
    'armeiro',
    'balistica',
    'abencoar_arma',
    'especializacao_em_arma',
    'arqueiro',
    'esgrimista',
    'pistoleiro',
    'ajuste_de_mira',
    'vitalidade',
    'poder_magico',
    'esquiva',
    'estilo_de_arma_e_escudo',
    'bastiao',
    'briga',
  };

  static StatusAutomacaoPoder classificar(Poder poder) {
    final chave = _normalizarChave(poder.key);
    final nome = _normalizarChave(poder.nome);

    if (_ehChaveEm(chave, nome, _chavesManuais)) {
      return StatusAutomacaoPoder.manual;
    }

    final resolvido = EffectEngine.resolverHooks(poder);
    final temToggleHook = resolvido.hooks.any(
      (h) => (h['hook'] ?? '').toString() == 'combat_toggle',
    );
    if (temToggleHook ||
        _ehChaveEm(chave, nome, _chavesAtivaveis) ||
        chave.startsWith('julgamento_divino') ||
        nome.startsWith('julgamento_divino') ||
        chave.startsWith('missa_') ||
        nome.startsWith('missa_')) {
      return StatusAutomacaoPoder.ativavel;
    }

    final temHookPassivoEfetivo = resolvido.hooks.any((h) {
      final tipo = (h['hook'] ?? '').toString();
      if (tipo == 'stat_bonus' || tipo == 'skill_bonus') return true;
      if (tipo == 'custom_handler') {
        final handler = (h['handler'] ?? '').toString().trim().toLowerCase();
        return handler.isNotEmpty && !_handlersNoOp.contains(handler);
      }
      return false;
    });

    if (temHookPassivoEfetivo ||
        _ehChaveEm(chave, nome, _chavesAutomaticas)) {
      return StatusAutomacaoPoder.automatico;
    }

    return StatusAutomacaoPoder.manual;
  }

  static bool _ehChaveEm(String chave, String nome, Set<String> conjunto) =>
      conjunto.contains(chave) || conjunto.contains(nome);

  static String _normalizarChave(String raw) {
    return raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[áàâã]'), 'a')
        .replaceAll(RegExp(r'[éê]'), 'e')
        .replaceAll(RegExp(r'[íî]'), 'i')
        .replaceAll(RegExp(r'[óòôõ]'), 'o')
        .replaceAll(RegExp(r'[úû]'), 'u')
        .replaceAll('ç', 'c')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
  }
}
