import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../domain/entities/combate/combatente.dart';
import '../../../../domain/entities/combate/tipo_dano.dart';
import '../../../../domain/entities/combate/efeito_ativo_combate.dart';
import '../../../../domain/entities/equipamento/arma.dart';
import '../../../../domain/services/combate_services/arena_stats_collector.dart';
import '../../../../domain/services/combate_services/calcular_stats_combatente.dart';
import '../../../../domain/services/combate_services/calculadora_tatica_t20.dart';
import '../../../../domain/services/combate_services/dice_roll_service.dart';
import '../../../controllers/combate_controller/combate_cubit.dart';
import '../../../widgets/app_safe_scaffold.dart';
import 'd20_dice.dart';
import 'roll_result_view.dart';

/// Modal bottom sheet para resolução de Ataques no Modo Arena usando o Sistema de Honestidade.
///
/// Apresenta:
/// 1. Modificadores base calculados (Luta/Pontaria da arma).
/// 2. Checkboxes de circunstância (Flanco +2, Vantagem/Desvantagem, Buffs Ativos).
/// 3. Modificador numérico livre e dados extras (+1d6).
/// 4. Animação rápida de D20 icosaedro 3D (~1.0s).
/// 5. Apresentação BG3 do resultado do teste e comparação contra Defesa.
/// 6. Rolagem de dano com multiplicador crítico T20 (apenas dados da arma multiplicam).
/// 7. Confirmação do dano aplicado e encerramento da ação.
class ArenaAtaqueSheet extends StatefulWidget {
  final Combatente heroi;
  final Arma arma;
  final List<Combatente> inimigos;
  final List<EfeitoAtivoCombate> efeitosAtivos;
  final CombateCubit cubit;
  final ArenaStatsCollector stats;
  final DiceRollService? diceService;

  const ArenaAtaqueSheet({
    super.key,
    required this.heroi,
    required this.arma,
    required this.inimigos,
    required this.efeitosAtivos,
    required this.cubit,
    required this.stats,
    this.diceService,
  });

  static Future<void> exibir(
    BuildContext context, {
    required Combatente heroi,
    required Arma arma,
    required List<Combatente> inimigos,
    required List<EfeitoAtivoCombate> efeitosAtivos,
    required CombateCubit cubit,
    required ArenaStatsCollector stats,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1E293B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => ArenaAtaqueSheet(
        heroi: heroi,
        arma: arma,
        inimigos: inimigos,
        efeitosAtivos: efeitosAtivos,
        cubit: cubit,
        stats: stats,
      ),
    );
  }

  @override
  State<ArenaAtaqueSheet> createState() => _ArenaAtaqueSheetState();
}

class _ArenaAtaqueSheetState extends State<ArenaAtaqueSheet> {
  late final DiceRollService _diceService;

  late Combatente _alvo;
  bool _flanco = false;
  TipoVantagem _vantagem = TipoVantagem.normal;
  bool _aplicarBuffs = true;
  int _camuflagemPercent = 0; // 0 = nenhuma, 20 = leve, 50 = total
  int _bonusManualAtaque = 0;
  int _bonusManualDano = 0;
  String? _dadoExtra;

  // Estado da Rolagem de Ataque
  bool _rolandoAtaque = false;
  ResultadoD20? _resultadoAtaque;
  bool _ataqueConcluido = false;
  bool _acertou = false;
  bool _ehCritico = false;
  bool _falhouPorCamuflagem = false;
  int? _d100Camuflagem;

  // Estado da Rolagem de Dano
  ResultadoDano? _resultadoDano;

  @override
  void initState() {
    super.initState();
    _diceService = widget.diceService ?? DiceRollService();
    final vivos = widget.inimigos.where((c) => c.pvAtual > 0).toList();
    _alvo = vivos.isNotEmpty ? vivos.first : widget.inimigos.first;
  }

  StatsCombatenteResolvido get _statsAtacante => CalcularStatsCombatente.calcular(
    widget.heroi,
    _aplicarBuffs ? widget.efeitosAtivos : const [],
  );

  int _defesaEfetivaPara(Combatente c) {
    final statsC = CalcularStatsCombatente.calcular(c, widget.efeitosAtivos);
    int def = statsC.defesa;
    if (c.estaCaido) def += widget.arma.ehCorpoACorpo ? -5 : 5;
    if (c.estaCego) def -= 5;
    if (c.estaDesprevenido) def -= 5;
    return def;
  }

  int get _defesaAlvoEfetiva => _defesaEfetivaPara(_alvo);

  int get _chanceFalhaEfetiva {
    int chance = _camuflagemPercent;
    if (widget.heroi.estaCego) chance += 50;
    if (_alvo.estaInvisivel && _camuflagemPercent < 50) chance += 50;
    return min(75, chance);
  }

  int get _bonusBuffsAtaque => _aplicarBuffs ? _statsAtacante.bonusAtaque : 0;

  int get _bonusBuffsDano => _aplicarBuffs ? _statsAtacante.bonusDano : 0;

  int get _modBaseAtaque =>
      (widget.arma.ehCorpoACorpo
          ? _statsAtacante.modLuta
          : _statsAtacante.modPontaria) +
      widget.arma.bonusAtaqueMelhorias;

  int get _bonusForcaDano =>
      (widget.arma.somaForcaAoDano && !widget.heroi.temForcaNula)
      ? _statsAtacante.modForca
      : 0;

  int get _penalidadeCondicaoAtacante =>
      (widget.heroi.estaCaido ? -5 : 0) +
      (widget.cubit.state.ataqueNaoLetalAtivo ? -5 : 0);

  ({int ataque, int dano}) _hooks = (ataque: 0, dano: 0);

  int get _modificadorTotalAtaque =>
      _modBaseAtaque +
      _hooks.ataque +
      (_flanco && widget.arma.ehCorpoACorpo ? 2 : 0) +
      _bonusBuffsAtaque +
      _penalidadeCondicaoAtacante +
      _bonusManualAtaque;

  int get _modificadorTotalDano =>
      _bonusForcaDano +
      widget.arma.bonusDanoMelhorias +
      _hooks.dano +
      _bonusBuffsDano +
      _bonusManualDano;

  bool get _temAcaoPadrao => widget.cubit.state.acoesPadraoRestantes > 0;

  double? get _distanciaAlvoMetros {
    final posH = widget.cubit.state.posicoesCombatentes[widget.heroi.id];
    final posA = widget.cubit.state.posicoesCombatentes[_alvo.id];
    if (posH == null || posA == null) return null;
    return posH.distanciaMetrosAreas(
      posA,
      tamanhoEsta: widget.heroi.tamanhoQuadrados,
      tamanhoOutra: _alvo.tamanhoQuadrados,
    );
  }

  bool get _alvoDentroDoAlcance {
    final dist = _distanciaAlvoMetros;
    if (dist == null) return true;
    return dist <= widget.arma.alcanceMetros + 0.001;
  }

  bool get _podeRolarAtaque => _alvoDentroDoAlcance && _temAcaoPadrao;

  void _executarRolagemAtaque() {
    if (!_podeRolarAtaque) return;
    _hooks = widget.cubit.consumirHooksAtaque(widget.heroi.id, widget.arma);
    HapticFeedback.mediumImpact();
    setState(() {
      _rolandoAtaque = true;
      _ataqueConcluido = false;
      _falhouPorCamuflagem = false;
      _d100Camuflagem = null;
      _resultadoAtaque = _diceService.rolarD20(
        modificador: _modificadorTotalAtaque,
        nomeModificador: 'Modificadores',
        vantagem: _vantagem,
      );
    });
  }

  void _aoConcluirAnimacaoD20() {
    if (!mounted || _resultadoAtaque == null) return;

    final chanceFalha = _chanceFalhaEfetiva;
    int? d100;
    bool falhouCamuflagem = false;
    if (chanceFalha > 0) {
      d100 = _diceService.rolarD100();
      falhouCamuflagem = d100 <= chanceFalha;
    }

    final d20 = _resultadoAtaque!.d20;
    final total = _resultadoAtaque!.total;
    final margemAmeaca = widget.arma.margemAmeacaEfetiva;
    final defesaAlvo = _defesaAlvoEfetiva;

    final ehVinteNat = _resultadoAtaque!.ehVinteNatural;
    final ehUmNat = _resultadoAtaque!.ehUmNatural;
    final acertou =
        !falhouCamuflagem && !ehUmNat && (ehVinteNat || total >= defesaAlvo);
    final ehCritico =
        acertou && (ehVinteNat || d20 >= margemAmeaca) && !_alvo.imuneACritico;

    setState(() {
      _rolandoAtaque = false;
      _ataqueConcluido = true;
      _acertou = acertou;
      _ehCritico = ehCritico;
      _falhouPorCamuflagem = falhouCamuflagem;
      _d100Camuflagem = d100;
    });

    if (ehCritico) {
      HapticFeedback.heavyImpact();
    } else if (acertou) {
      HapticFeedback.lightImpact();
    }
  }

  void _executarRolagemDano() {
    HapticFeedback.mediumImpact();
    final res = _diceService.rolarDano(
      expressaoDano: widget.arma.danoEfetivo,
      bonusExtra: _modificadorTotalDano,
      dadoExtra: _dadoExtra,
      ehCritico: _ehCritico,
      multiplicadorCritico: widget.arma.multiplicadorCriticoEfetivo,
    );

    setState(() {
      _resultadoDano = res;
    });
  }

  void _aceitarEAplicar() {
    final navigator = Navigator.of(context);

    final danoFinal = _resultadoDano?.total ?? 0;
    final defesaAlvo = _defesaAlvoEfetiva;
    final acaoDescricao = _acertou
        ? '⚔️ ${widget.heroi.nome} atacou ${_alvo.nome} com ${widget.arma.nome}: ACERTOU! (${_resultadoAtaque?.total ?? 0} vs Defesa $defesaAlvo) causando $danoFinal de dano${_ehCritico ? " [CRÍTICO]" : ""}.'
        : _falhouPorCamuflagem
        ? '🌫️ ${widget.heroi.nome} atacou ${_alvo.nome} com ${widget.arma.nome}: ERROU por chance de falha ($_chanceFalhaEfetiva%, d100: $_d100Camuflagem).'
        : '🛡️ ${widget.heroi.nome} atacou ${_alvo.nome} com ${widget.arma.nome}: ERROU (${_resultadoAtaque?.total ?? 0} vs Defesa $defesaAlvo).';

    widget.stats.registrarAtaque(
      acerto: _acertou,
      ehCritico: _ehCritico,
      dano: danoFinal,
    );

    widget.cubit.aplicarDanoManual(
      alvo: _alvo,
      dano: danoFinal,
      tipoDano: TipoDano.fromString(widget.arma.tipoDano.name),
      descricaoAcao: acaoDescricao,
      consomeAcaoPadrao: true,
    );

    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final vivos = widget.inimigos.where((c) => c.pvAtual > 0).toList();

    return AppBottomSheetContainer(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Cabeçalho da Arma
            Row(
              children: [
                Icon(
                  widget.arma.ehCorpoACorpo ? Icons.sports_kabaddi : Icons.gps_fixed,
                  color: Colors.amberAccent,
                  size: 26,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.arma.nome,
                        style: textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Dano: ${widget.arma.danoEfetivo} (${widget.arma.criticoFormatado}) • Base: 1d20+$_modBaseAtaque',
                        style: textTheme.bodySmall?.copyWith(color: Colors.white70),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white54),
                  tooltip: 'Fechar',
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const Divider(color: Colors.white24, height: 16),

            // 2. Seletor de Alvo
            Row(
              children: [
                const Icon(Icons.gps_fixed, size: 14, color: Colors.amberAccent),
                const SizedBox(width: 6),
                Text(
                  'Alvo:',
                  style: textTheme.labelLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            DropdownButton<Combatente>(
              isExpanded: true,
              dropdownColor: const Color(0xFF0F172A),
              value: _alvo,
              items: vivos.map((c) {
                final defEfetiva = _defesaEfetivaPara(c);
                return DropdownMenuItem(
                  value: c,
                  child: Text(
                    '${c.nome} (Defesa $defEfetiva • ${c.pvAtual}/${c.pvMax} PV)',
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                );
              }).toList(),
              onChanged: _ataqueConcluido
                  ? null
                  : (novo) {
                      if (novo != null) setState(() => _alvo = novo);
                    },
            ),
            const SizedBox(height: 12),

            // 3. Modificadores Circunstanciais (Sistema de Honestidade)
            Row(
              children: [
                const Icon(Icons.tune, size: 14, color: Colors.cyanAccent),
                const SizedBox(width: 6),
                Text(
                  'Modificadores e Circunstâncias:',
                  style: textTheme.labelLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                // Flanco (+2)
                FilterChip(
                  label: const Text('Flanco (+2)'),
                  selected: _flanco,
                  backgroundColor: const Color(0xFF0F172A),
                  selectedColor: const Color(0xFF78350F),
                  checkmarkColor: Colors.amberAccent,
                  side: BorderSide(
                    color: _flanco ? Colors.amberAccent : Colors.white24,
                    width: 1.2,
                  ),
                  labelStyle: TextStyle(
                    color: _flanco ? Colors.amberAccent : Colors.white,
                    fontWeight: _flanco ? FontWeight.bold : FontWeight.normal,
                    fontSize: 12,
                  ),
                  onSelected: _ataqueConcluido
                      ? null
                      : (val) => setState(() => _flanco = val),
                ),

                // Buffs Ativos
                if (widget.efeitosAtivos.isNotEmpty)
                  FilterChip(
                    label: Text('Buffs (+$_bonusBuffsAtaque Atq / +$_bonusBuffsDano Dano)'),
                    selected: _aplicarBuffs,
                    backgroundColor: const Color(0xFF0F172A),
                    selectedColor: const Color(0xFF581C87),
                    checkmarkColor: Colors.purpleAccent,
                    side: BorderSide(
                      color: _aplicarBuffs ? Colors.purpleAccent : Colors.white24,
                      width: 1.2,
                    ),
                    labelStyle: TextStyle(
                      color: _aplicarBuffs ? Colors.purpleAccent : Colors.white,
                      fontWeight: _aplicarBuffs ? FontWeight.bold : FontWeight.normal,
                      fontSize: 12,
                    ),
                    onSelected: _ataqueConcluido
                        ? null
                        : (val) => setState(() => _aplicarBuffs = val),
                  ),

                // Vantagem / Desvantagem
                ChoiceChip(
                  label: const Text('Normal'),
                  selected: _vantagem == TipoVantagem.normal,
                  backgroundColor: const Color(0xFF0F172A),
                  selectedColor: const Color(0xFF1E3A8A),
                  side: BorderSide(
                    color: _vantagem == TipoVantagem.normal
                        ? Colors.lightBlueAccent
                        : Colors.white24,
                    width: 1.2,
                  ),
                  labelStyle: TextStyle(
                    color: _vantagem == TipoVantagem.normal
                        ? Colors.lightBlueAccent
                        : Colors.white,
                    fontWeight: _vantagem == TipoVantagem.normal
                        ? FontWeight.bold
                        : FontWeight.normal,
                    fontSize: 12,
                  ),
                  onSelected: _ataqueConcluido
                      ? null
                      : (_) => setState(() => _vantagem = TipoVantagem.normal),
                ),
                ChoiceChip(
                  label: const Text('Vantagem'),
                  selected: _vantagem == TipoVantagem.vantagem,
                  backgroundColor: const Color(0xFF0F172A),
                  selectedColor: const Color(0xFF14532D),
                  side: BorderSide(
                    color: _vantagem == TipoVantagem.vantagem
                        ? Colors.greenAccent
                        : Colors.white24,
                    width: 1.2,
                  ),
                  labelStyle: TextStyle(
                    color: _vantagem == TipoVantagem.vantagem
                        ? Colors.greenAccent
                        : Colors.white,
                    fontWeight: _vantagem == TipoVantagem.vantagem
                        ? FontWeight.bold
                        : FontWeight.normal,
                    fontSize: 12,
                  ),
                  onSelected: _ataqueConcluido
                      ? null
                      : (_) => setState(() => _vantagem = TipoVantagem.vantagem),
                ),
                ChoiceChip(
                  label: const Text('Desvantagem'),
                  selected: _vantagem == TipoVantagem.desvantagem,
                  backgroundColor: const Color(0xFF0F172A),
                  selectedColor: const Color(0xFF7F1D1D),
                  side: BorderSide(
                    color: _vantagem == TipoVantagem.desvantagem
                        ? Colors.redAccent
                        : Colors.white24,
                    width: 1.2,
                  ),
                  labelStyle: TextStyle(
                    color: _vantagem == TipoVantagem.desvantagem
                        ? Colors.redAccent
                        : Colors.white,
                    fontWeight: _vantagem == TipoVantagem.desvantagem
                        ? FontWeight.bold
                        : FontWeight.normal,
                    fontSize: 12,
                  ),
                  onSelected: _ataqueConcluido
                      ? null
                      : (_) => setState(() => _vantagem = TipoVantagem.desvantagem),
                ),
                // Camuflagem (0% -> 20% Leve -> 50% Total)
                FilterChip(
                  key: const Key('chip_camuflagem_ataque'),
                  label: Text(
                    _camuflagemPercent == 0
                        ? 'Camuflagem'
                        : 'Camuflagem ($_camuflagemPercent%)',
                  ),
                  selected: _camuflagemPercent > 0,
                  backgroundColor: const Color(0xFF0F172A),
                  selectedColor: const Color(0xFF334155),
                  checkmarkColor: Colors.cyanAccent,
                  side: BorderSide(
                    color: _camuflagemPercent > 0 ? Colors.cyanAccent : Colors.white24,
                    width: 1.2,
                  ),
                  labelStyle: TextStyle(
                    color: _camuflagemPercent > 0 ? Colors.cyanAccent : Colors.white,
                    fontWeight: _camuflagemPercent > 0 ? FontWeight.bold : FontWeight.normal,
                    fontSize: 12,
                  ),
                  onSelected: _ataqueConcluido
                      ? null
                      : (_) => setState(() {
                          _camuflagemPercent = _camuflagemPercent == 0
                              ? 20
                              : (_camuflagemPercent == 20 ? 50 : 0);
                        }),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Modificador Numérico Livre e Dados Extras
            Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      const Text(
                        'Extra Atq: ',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline, size: 18, color: Colors.white70),
                        tooltip: 'Diminuir ataque',
                        onPressed: _ataqueConcluido ? null : () => setState(() => _bonusManualAtaque--),
                      ),
                      Text(
                        '${_bonusManualAtaque >= 0 ? "+" : ""}$_bonusManualAtaque',
                        style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.bold),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline, size: 18, color: Colors.white70),
                        tooltip: 'Aumentar ataque',
                        onPressed: _ataqueConcluido ? null : () => setState(() => _bonusManualAtaque++),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Row(
                    children: [
                      const Text(
                        'Extra Dano: ',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline, size: 18, color: Colors.white70),
                        tooltip: 'Diminuir dano',
                        onPressed: _ataqueConcluido ? null : () => setState(() => _bonusManualDano--),
                      ),
                      Text(
                        '${_bonusManualDano >= 0 ? "+" : ""}$_bonusManualDano',
                        style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline, size: 18, color: Colors.white70),
                        tooltip: 'Aumentar dano',
                        onPressed: _ataqueConcluido ? null : () => setState(() => _bonusManualDano++),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            // Diagnóstico Tático de Apoio à Decisão (sem emojis)
            _buildPainelAnaliseTatica(),

            // 4. Área de Rolagem do D20
            Center(
              child: Column(
                children: [
                  Semantics(
                    label: 'Dado D20 de ataque',
                    child: D20Dice(
                      valorFinal: _resultadoAtaque?.d20,
                      rolando: _rolandoAtaque,
                      size: 110,
                      duracao: const Duration(milliseconds: 1000),
                      onRolagemConcluida: _aoConcluirAnimacaoD20,
                    ),
                  ),
                  const SizedBox(height: 8),

                  if (_resultadoAtaque != null && _ataqueConcluido) ...[
                    RollResultView(
                      resultado: _resultadoAtaque!,
                      titulo: _acertou
                          ? (_ehCritico ? 'ACERTO CRÍTICO!' : 'ACERTOU O ATAQUE!')
                          : 'ERROU O ATAQUE',
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: _acertou
                            ? Colors.green.shade900.withValues(alpha: 0.5)
                            : Colors.red.shade900.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _acertou ? Colors.greenAccent : Colors.redAccent,
                        ),
                      ),
                      child: Text(
                        _falhouPorCamuflagem
                            ? 'Falha por Camuflagem/Cegueira ($_chanceFalhaEfetiva%, d100: $_d100Camuflagem)'
                            : 'Ataque: ${_resultadoAtaque!.total} vs Defesa: $_defesaAlvoEfetiva',
                        style: TextStyle(
                          color: _acertou ? Colors.greenAccent : Colors.redAccent,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 5. Botão de Rolar Ataque
            if (!_ataqueConcluido && !_temAcaoPadrao)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  '⚠️ Sem Ação Padrão disponível neste turno.',
                  key: Key('aviso_sem_acao_padrao_ataque'),
                  style: TextStyle(
                    color: Colors.redAccent,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            if (!_ataqueConcluido && !_alvoDentroDoAlcance)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  '⚠️ Alvo fora de alcance (${_distanciaAlvoMetros!.toStringAsFixed(1)}m > ${widget.arma.alcanceMetros.toStringAsFixed(1)}m) para ${widget.arma.nome} (${widget.arma.alcance}).',
                  key: const Key('aviso_alvo_fora_alcance_ataque'),
                  style: const TextStyle(
                    color: Colors.redAccent,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            if (!_ataqueConcluido)
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _podeRolarAtaque
                        ? const Color(0xFFC62828)
                        : Colors.grey.shade800,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.casino),
                  label: Text(
                    _rolandoAtaque
                        ? 'Rolando...'
                        : '⚔️ Rolar Ataque (1d20${_modificadorTotalAtaque >= 0 ? "+" : ""}$_modificadorTotalAtaque)',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  onPressed: (_rolandoAtaque || !_podeRolarAtaque)
                      ? null
                      : _executarRolagemAtaque,
                ),
              ),

            // 6. Seção pós-ataque: Dano se acertou, ou botão direto se errou
            if (_ataqueConcluido) ...[
              if (_acertou) ...[
                const Divider(color: Colors.white24, height: 20),
                Text(
                  '💥 Rolagem de Dano (${widget.arma.danoEfetivo}${_ehCritico ? " [CRÍTICO x${widget.arma.multiplicadorCriticoEfetivo}]" : ""}):',
                  style: textTheme.labelLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),

                if (_resultadoDano == null)
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.orange.shade800,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(Icons.flash_on),
                      label: Text(
                        _ehCritico ? '⚡ Rolar Dano Crítico!' : 'Rolar Dano',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      onPressed: _executarRolagemDano,
                    ),
                  )
                else ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.orangeAccent),
                    ),
                    child: Column(
                      children: [
                        Text(
                          'Total de Dano: ${_resultadoDano!.total}',
                          style: const TextStyle(
                            color: Colors.orangeAccent,
                            fontWeight: FontWeight.bold,
                            fontSize: 20,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _resultadoDano!.decomposicao,
                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green.shade700,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text(
                        'Aceitar Resultado e Aplicar Dano',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                      onPressed: _aceitarEAplicar,
                    ),
                  ),
                ],
              ] else ...[
                // QUANDO ERRA O ALVO: Vai DIRETO para Aceitar Resultado sem rolar dano
                const Divider(color: Colors.white24, height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF334155),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text(
                      'Aceitar Resultado (Errou o Ataque)',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    onPressed: _aceitarEAplicar,
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPainelAnaliseTatica() {
    final avaliacao = CalculadoraTaticaT20.calcularAvaliacaoAtaque(
      arma: widget.arma,
      modAtaqueTotal: _modificadorTotalAtaque,
      modDanoTotal: _modificadorTotalDano,
      defesaAlvo: _defesaAlvoEfetiva,
      temVantagem: _vantagem == TipoVantagem.vantagem,
      temDesvantagem: _vantagem == TipoVantagem.desvantagem,
    );

    final Color corProb;
    if (avaliacao.probabilidadeAcerto >= 0.65) {
      corProb = Colors.greenAccent;
    } else if (avaliacao.probabilidadeAcerto >= 0.45) {
      corProb = Colors.amberAccent;
    } else {
      corProb = Colors.orangeAccent;
    }

    return Container(
      margin: const EdgeInsets.only(top: 8, bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.analytics_outlined, size: 14, color: Colors.cyanAccent),
              const SizedBox(width: 6),
              const Text(
                'DIAGNÓSTICO TÁTICO',
                style: TextStyle(
                  color: Colors.cyanAccent,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                ),
              ),
              const Spacer(),
              Text(
                'vs Defesa $_defesaAlvoEfetiva',
                style: const TextStyle(color: Colors.white54, fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              // 1. Chance de Acerto
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Chance de Acerto', style: TextStyle(color: Colors.white60, fontSize: 10)),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(Icons.gps_fixed, size: 13, color: corProb),
                        const SizedBox(width: 4),
                        Text(
                          avaliacao.probabilidadePercentualFormatada,
                          style: TextStyle(color: corProb, fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Container(width: 1, height: 28, color: Colors.white12),
              const SizedBox(width: 10),
              // 2. Dano Médio
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Dano Médio', style: TextStyle(color: Colors.white60, fontSize: 10)),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(Icons.flash_on, size: 13, color: Colors.orangeAccent),
                        const SizedBox(width: 4),
                        Text(
                          '${avaliacao.danoMedioFormatado} PV',
                          style: const TextStyle(color: Colors.orangeAccent, fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Container(width: 1, height: 28, color: Colors.white12),
              const SizedBox(width: 10),
              // 3. Dano Esperado
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Dano Esperado', style: TextStyle(color: Colors.white60, fontSize: 10)),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(Icons.trending_up, size: 13, color: Colors.lightGreenAccent),
                        const SizedBox(width: 4),
                        Text(
                          avaliacao.danoEsperadoFormatado,
                          style: const TextStyle(color: Colors.lightGreenAccent, fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Margem Crítica: ${widget.arma.margemAmeacaEfetiva}-20 (x${widget.arma.multiplicadorCriticoEfetivo})${_alvo.imuneACritico ? " • Imune a crítico" : ""} • ${(avaliacao.probabilidadeCritico * 100).toStringAsFixed(0)}% de chance de crítico',
            style: const TextStyle(color: Colors.white38, fontSize: 10),
          ),
        ],
      ),
    );
  }
}
