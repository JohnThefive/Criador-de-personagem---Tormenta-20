import 'dart:math';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../controllers/ficha_controller/ficha_cubit.dart';

import 'package:flutter/material.dart';
import '../../../../domain/entities/equipamento/arma.dart';
import '../../../../domain/entities/personagem/personagem.dart';
import '../../../../domain/services/ficha_services/calculo_ficha_service.dart';
import 'ficha_tokens.dart';

int _nivelClasseRolagem(Personagem p, String classeId) {
  final alvo = classeId.trim().toLowerCase();
  for (final c in p.classes) {
    if (c.classeDefinicao.idClasse.trim().toLowerCase() == alvo) return c.nivel;
  }
  return 0;
}

bool _temSorteDeNimb(Personagem p) {
  bool bate(String s) {
    final norm = s.trim().toLowerCase();
    return norm == 'sorte_de_nimb' || norm.contains('sorte de nimb');
  }

  for (final pd in p.poderesGerais) {
    if (bate(pd.key) || bate(pd.nome)) return true;
  }
  for (final c in p.classes) {
    for (final pd in c.poderesEscolhidos) {
      if (bate(pd.key) || bate(pd.nome)) return true;
    }
  }
  return false;
}

/// Abre o diálogo interativo de Ataque + Dano em 2 etapas com autonomia do jogador:
/// 1) Escolhe dados/modificador e rola o Ataque (padrão 1d20 + Luta/Pontaria);
/// 2) Escolhe dados/modificador/crítico e rola o Dano da arma (ex: 1d8 + FOR).
Future<void> mostrarDialogoAtaqueArma(
  BuildContext context, {
  required Personagem personagem,
  required Arma arma,
  int bonusAtaqueInicial = 0,
  int bonusDanoInicial = 0,
}) {
  final cubit = context.read<FichaCubit?>();
  return showDialog<void>(
    context: context,
    builder: (_) => _DialogoAtaqueArma(
      cubit: cubit,
      personagem: personagem,
      arma: arma,
      bonusAtaqueInicial: bonusAtaqueInicial,
      bonusDanoInicial: bonusDanoInicial,
    ),
  );
}

class _DialogoAtaqueArma extends StatefulWidget {
  final FichaCubit? cubit;
  final Personagem personagem;
  final Arma arma;
  final int bonusAtaqueInicial;
  final int bonusDanoInicial;

  const _DialogoAtaqueArma({
    required this.cubit,
    required this.personagem,
    required this.arma,
    this.bonusAtaqueInicial = 0,
    this.bonusDanoInicial = 0,
  });

  @override
  State<_DialogoAtaqueArma> createState() => _DialogoAtaqueArmaState();
}

class _DialogoAtaqueArmaState extends State<_DialogoAtaqueArma> {
  static final _rng = Random();
  static const _dadosDisponiveis = [4, 6, 8, 10, 12, 20];
  static final _regexDano = RegExp(r'^(\d+)d(\d+)([+-]\d+)?$');

  int _etapa = 0; // 0 = Ataque, 1 = Dano

  // Configuração da etapa de Ataque
  int _qtdAtaque = 1;
  int _dadoAtaque = 20;
  int _modExtraAtaque = 0;
  List<int>? _ultimosDadosAtaque;

  // Configuração da etapa de Dano
  late int _qtdDanoBase;
  late int _qtdDano;
  late int _dadoDano;
  late int _modFixoDano;
  int _modExtraDano = 0;
  bool _criticoAtivo = false;
  List<int>? _ultimosDadosDano;
  bool _panacheUsadoNesteAtaque = false;

  late final String _periciaAtaqueKey;
  late final ComposicaoPericia _compAtaque;

  @override
  void initState() {
    super.initState();
    final usaDes =
        widget.arma.proposito == PropositoArma.disparo ||
        widget.arma.empunhadura == EmpunhaduraArma.leve;
    _periciaAtaqueKey = usaDes ? 'PONTARIA' : 'LUTA';
    _compAtaque = CalculoFichaService.detalharPericia(
      widget.personagem,
      _periciaAtaqueKey,
    );

    final limpo = widget.arma.dano.replaceAll(' ', '').toLowerCase();
    final match = _regexDano.firstMatch(limpo);
    _qtdDanoBase = int.tryParse(match?.group(1) ?? '') ?? 1;
    _dadoDano = int.tryParse(match?.group(2) ?? '') ?? 8;
    final bonusTexto = int.tryParse(match?.group(3) ?? '') ?? 0;
    final bonusForca = widget.arma.proposito == PropositoArma.disparo
        ? 0
        : widget.personagem.getValorFinal('FOR');
    _qtdDano = _qtdDanoBase;
    _modFixoDano = bonusForca + bonusTexto;
    _modExtraAtaque = widget.bonusAtaqueInicial;
    _modExtraDano = widget.bonusDanoInicial;
  }

  ({int ataque, int dano}) _hooks = (ataque: 0, dano: 0);

  void _rolarAtaque() {
    _hooks = widget.cubit?.iniciarRolagemComArma(widget.arma) ?? (ataque: 0, dano: 0);
    _ultimosDadosDano = null;
    final rolados = List.generate(_qtdAtaque, (_) => _rng.nextInt(_dadoAtaque) + 1);
    final ameacouCritico =
        _dadoAtaque == 20 &&
        rolados.any((v) => v >= widget.arma.margemAmeaca);
    setState(() {
      _ultimosDadosAtaque = rolados;
      _panacheUsadoNesteAtaque = false;
      if (ameacouCritico) {
        _criticoAtivo = true;
        _qtdDano = _qtdDanoBase * widget.arma.multiplicadorCritico;
      }
    });
  }

  void _rolarDano() {
    final rolados = List.generate(_qtdDano, (_) => _rng.nextInt(_dadoDano) + 1);
    setState(() {
      _ultimosDadosDano = rolados;
    });
  }

  void _alternarCritico(bool ativo) {
    setState(() {
      _criticoAtivo = ativo;
      _qtdDano = ativo
          ? _qtdDanoBase * widget.arma.multiplicadorCritico
          : _qtdDanoBase;
      _ultimosDadosDano = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ehAtaque = _etapa == 0;
    final qtd = ehAtaque ? _qtdAtaque : _qtdDano;
    final dado = ehAtaque ? _dadoAtaque : _dadoDano;
    final modBase = ehAtaque ? _compAtaque.total + _hooks.ataque : _modFixoDano + _hooks.dano;
    final modExtra = ehAtaque ? _modExtraAtaque : _modExtraDano;
    final modTotal = modBase + modExtra;
    final rolados = ehAtaque ? _ultimosDadosAtaque : _ultimosDadosDano;
    final somaDados = rolados?.fold<int>(0, (a, b) => a + b);
    final totalFinal = somaDados != null ? somaDados + modTotal : null;
    final ameacouCritico =
        ehAtaque &&
        dado == 20 &&
        rolados != null &&
        rolados.any((v) => v >= widget.arma.margemAmeaca);
    final falhaCritica =
        ehAtaque && dado == 20 && rolados != null && rolados.every((v) => v == 1);

    final corTema = ehAtaque
        ? FichaTokens.brandPrimary(context)
        : const Color(0xFFB45309);

    return Dialog(
      backgroundColor: FichaTokens.card(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: corTema.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      ehAtaque
                          ? Icons.gps_fixed_rounded
                          : Icons.local_fire_department_rounded,
                      color: corTema,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.arma.nome,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: FichaTokens.textPrimary(context),
                          ),
                        ),
                        Text(
                          '${widget.arma.dano} (${widget.arma.criticoFormatado}) • ${widget.arma.tipoDano.label}',
                          style: TextStyle(
                            fontSize: 12,
                            color: FichaTokens.textSecondary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fechar',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Seletor de Etapa: 1. Ataque (d20) | 2. Dano
              SegmentedButton<int>(
                showSelectedIcon: false,
                segments: [
                  const ButtonSegment<int>(
                    value: 0,
                    label: Text('1. Ataque'),
                    icon: Icon(Icons.gps_fixed_rounded, size: 16),
                  ),
                  ButtonSegment<int>(
                    value: 1,
                    label: Text('2. Dano (${widget.arma.dano})'),
                    icon: const Icon(Icons.flash_on_rounded, size: 16),
                  ),
                ],
                selected: {_etapa},
                onSelectionChanged: (s) => setState(() => _etapa = s.first),
              ),
              const SizedBox(height: 12),

              // Controles de autonomia: Quantidade + Tipo de Dado + Modificador
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: FichaTokens.surface(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: FichaTokens.border(context)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Quantidade de dados',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: FichaTokens.textSecondary(context),
                            ),
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _BotaoAjusteSituacional(
                              rotulo: '−',
                              onTap: () => setState(() {
                                if (ehAtaque) {
                                  _qtdAtaque = (_qtdAtaque - 1).clamp(1, 20);
                                } else {
                                  _qtdDano = (_qtdDano - 1).clamp(1, 20);
                                }
                              }),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              child: Text(
                                '${qtd}d$dado',
                                key: const Key('ataque_formula_dado'),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  color: FichaTokens.textPrimary(context),
                                ),
                              ),
                            ),
                            _BotaoAjusteSituacional(
                              rotulo: '+',
                              onTap: () => setState(() {
                                if (ehAtaque) {
                                  _qtdAtaque = (_qtdAtaque + 1).clamp(1, 20);
                                } else {
                                  _qtdDano = (_qtdDano + 1).clamp(1, 20);
                                }
                              }),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _dadosDisponiveis.map((faces) {
                        return ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          selected: dado == faces,
                          label: Text('d$faces'),
                          onSelected: (_) => setState(() {
                            if (ehAtaque) {
                              _dadoAtaque = faces;
                              _ultimosDadosAtaque = null;
                            } else {
                              _dadoDano = faces;
                              _ultimosDadosDano = null;
                            }
                          }),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            ehAtaque
                                ? '${_compAtaque.pericia.label} (${modBase >= 0 ? "+$modBase" : "$modBase"}) + Extra'
                                : 'Bônus base (${modBase >= 0 ? "+$modBase" : "$modBase"}) + Extra',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: FichaTokens.textSecondary(context),
                            ),
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _BotaoAjusteSituacional(
                              rotulo: '-1',
                              onTap: () => setState(() {
                                if (ehAtaque) {
                                  _modExtraAtaque = (_modExtraAtaque - 1).clamp(
                                    -30,
                                    50,
                                  );
                                } else {
                                  _modExtraDano = (_modExtraDano - 1).clamp(
                                    -30,
                                    50,
                                  );
                                }
                              }),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              child: Text(
                                modTotal >= 0 ? '+$modTotal' : '$modTotal',
                                key: const Key('ataque_mod_total'),
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  color: corTema,
                                ),
                              ),
                            ),
                            _BotaoAjusteSituacional(
                              rotulo: '+1',
                              onTap: () => setState(() {
                                if (ehAtaque) {
                                  _modExtraAtaque = (_modExtraAtaque + 1).clamp(
                                    -30,
                                    50,
                                  );
                                } else {
                                  _modExtraDano = (_modExtraDano + 1).clamp(
                                    -30,
                                    50,
                                  );
                                }
                              }),
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (!ehAtaque) ...[
                      const SizedBox(height: 8),
                      FilterChip(
                        selected: _criticoAtivo,
                        avatar: const Icon(Icons.star_rounded, size: 16),
                        label: Text(
                          'Crítico (×${widget.arma.multiplicadorCritico} nos dados)',
                        ),
                        onSelected: _alternarCritico,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Área de resultado (só aparece depois que o jogador rolar!)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: rolados == null
                      ? FichaTokens.surface(context)
                      : corTema.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: rolados == null
                        ? FichaTokens.border(context)
                        : corTema.withValues(alpha: 0.5),
                    width: 1.5,
                  ),
                ),
                child: rolados == null
                    ? Column(
                        children: [
                          Icon(
                            Icons.casino_outlined,
                            size: 28,
                            color: FichaTokens.textSecondary(context),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Pronto para rolar ${qtd}d$dado ${modTotal >= 0 ? "+ $modTotal" : "- ${modTotal.abs()}"}',
                            key: const Key('ataque_aguardando_rolagem'),
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: FichaTokens.textSecondary(context),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        children: [
                          Text(
                            ehAtaque ? 'RESULTADO DO ATAQUE' : 'DANO TOTAL',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                              color: corTema,
                            ),
                          ),
                          Text(
                            '$totalFinal',
                            key: Key(
                              ehAtaque
                                  ? 'ataque_resultado_final'
                                  : 'dano_resultado_final',
                            ),
                            style: TextStyle(
                              fontSize: 38,
                              fontWeight: FontWeight.w900,
                              color: FichaTokens.textPrimary(context),
                              height: 1.1,
                            ),
                          ),
                          Text(
                            'Dados: [${rolados.join(", ")}] ($somaDados) ${modTotal >= 0 ? "+ $modTotal" : "- ${modTotal.abs()}"}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: FichaTokens.textSecondary(context),
                            ),
                          ),
                          if (ameacouCritico) ...[
                            const SizedBox(height: 6),
                            Text(
                              'AMEAÇA DE CRÍTICO (${widget.arma.criticoFormatado})!',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF047857),
                              ),
                            ),
                          ],
                          if (falhaCritica) ...[
                            const SizedBox(height: 6),
                            Text(
                              '1 NATURAL! FALHA AUTOMÁTICA!',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                                color: FichaTokens.brandPrimary(context),
                              ),
                            ),
                          ],
                        ],
                      ),
              ),
              const SizedBox(height: 14),

              // Botão principal de rolar iniciado pelo jogador
              FilledButton.icon(
                key: Key(ehAtaque ? 'btn_rolar_ataque' : 'btn_rolar_dano'),
                style: FilledButton.styleFrom(
                  backgroundColor: corTema,
                  minimumSize: const Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: ehAtaque ? _rolarAtaque : _rolarDano,
                icon: const Icon(Icons.casino_rounded),
                label: Text(
                  ehAtaque
                      ? (rolados == null ? 'Rolar Ataque' : 'Rolar Ataque de Novo')
                      : (rolados == null ? 'Rolar Dano' : 'Rolar Dano de Novo'),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              if (ehAtaque && rolados != null) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const Key('btn_ir_para_dano'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => setState(() => _etapa = 1),
                  icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                  label: Text('Acertou? Rolar Dano (${widget.arma.dano})'),
                ),
              ],
              // Gatilhos manuais de ataque (Panache / Sorte de Nimb)
              ..._buildGatilhosAtaque(context, ehAtaque, rolados != null),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildGatilhosAtaque(
    BuildContext context,
    bool ehAtaque,
    bool jaRolou,
  ) {
    final p = widget.cubit?.personagem ?? widget.personagem;
    final temPanache = _nivelClasseRolagem(p, 'bucaneiro') >= 5;
    final temSorteNimb = _temSorteDeNimb(p);
    if (!temPanache && !(ehAtaque && jaRolou && temSorteNimb)) {
      return const [];
    }
    final pmAtual = p.pmAtual;
    final descricoes = <String>[
      if (temPanache)
        'Panache (Bucaneiro Nv. 5): recupera 1 PM ao acertar um acerto crítico ou reduzir um inimigo a 0 PV.',
      if (ehAtaque && jaRolou && temSorteNimb)
        'Sorte de Nimb (Poder Concedido): gasta 2 PM para rolar novamente um teste recém-realizado.',
    ];
    return [
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'PODERES & GATILHOS DO ATAQUE',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
                color: Color(0xFF475569),
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (temPanache)
                  ActionChip(
                    key: const Key('btn_gatilho_panache'),
                    avatar: Icon(
                      _panacheUsadoNesteAtaque
                          ? Icons.check_circle_rounded
                          : Icons.bolt_rounded,
                      size: 16,
                      color: const Color(0xFF0F766E),
                    ),
                    label: Text(
                      _panacheUsadoNesteAtaque
                          ? 'Panache (+1 PM aplicado)'
                          : 'Panache (+1 PM • Crítico/Abate)',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: _panacheUsadoNesteAtaque
                        ? null
                        : () {
                            widget.cubit?.recuperarPM(1);
                            setState(() => _panacheUsadoNesteAtaque = true);
                          },
                  ),
                if (ehAtaque && jaRolou && temSorteNimb)
                  ActionChip(
                    key: const Key('btn_gatilho_sorte_nimb_ataque'),
                    avatar: const Icon(
                      Icons.casino_outlined,
                      size: 16,
                      color: Color(0xFF7C3AED),
                    ),
                    label: const Text(
                      'Sorte de Nimb (Rerrolar • -2 PM)',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: pmAtual >= 2
                        ? () {
                            widget.cubit?.gastarPM(2);
                            _rolarAtaque();
                          }
                        : null,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            for (final d in descricoes)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  '• $d',
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF64748B),
                    height: 1.25,
                  ),
                ),
              ),
          ],
        ),
      ),
    ];
  }
}

/// Abre o diálogo de rolagem inteligente de perícia em 1 toque,
/// já preenchido e rolado com todas as parcelas vindas do domínio.
Future<void> mostrarDialogoRolagemPericia(
  BuildContext context, {
  required Personagem personagem,
  required String periciaKey,
  FichaCubit? cubit,
}) {
  final cubitResolvido = cubit ?? context.read<FichaCubit?>();
  return showDialog<void>(
    context: context,
    builder: (_) => _DialogoRolagemInteligente(
      personagem: personagem,
      cubit: cubitResolvido,
      ehPericia: true,
      periciaKey: periciaKey,
      gerarRolagem: (modSituacional) => CalculoFichaService.rolarPericia(
        cubitResolvido?.personagem ?? personagem,
        periciaKey,
        modificadorSituacional: modSituacional,
      ),
    ),
  );
}

/// Abre o diálogo de rolagem em 1 toque para teste puro de Atributo (FOR, DES, etc.).
Future<void> mostrarDialogoRolagemAtributo(
  BuildContext context, {
  required Personagem personagem,
  required String siglaAtributo,
  FichaCubit? cubit,
}) {
  final cubitResolvido = cubit ?? context.read<FichaCubit?>();
  return showDialog<void>(
    context: context,
    builder: (_) => _DialogoRolagemInteligente(
      personagem: personagem,
      cubit: cubitResolvido,
      ehPericia: false,
      gerarRolagem: (modSituacional) => CalculoFichaService.rolarAtributo(
        cubitResolvido?.personagem ?? personagem,
        siglaAtributo,
        modificadorSituacional: modSituacional,
      ),
    ),
  );
}

class _DialogoRolagemInteligente extends StatefulWidget {
  final Personagem personagem;
  final FichaCubit? cubit;
  final bool ehPericia;
  final String? periciaKey;
  final ResultadoRolagemDado Function(int modSituacional) gerarRolagem;

  const _DialogoRolagemInteligente({
    required this.personagem,
    required this.gerarRolagem,
    this.cubit,
    this.ehPericia = false,
    this.periciaKey,
  });

  @override
  State<_DialogoRolagemInteligente> createState() =>
      _DialogoRolagemInteligenteState();
}

class _DialogoRolagemInteligenteState
    extends State<_DialogoRolagemInteligente> {
  int _modSituacional = 0;
  late ResultadoRolagemDado _resultado;
  final Set<String> _gatilhosAplicados = {};
  int _pmOrgulho = 1;

  Personagem get _p => widget.cubit?.personagem ?? widget.personagem;

  @override
  void initState() {
    super.initState();
    _resultado = widget.gerarRolagem(0);
  }

  void _rerrolar() {
    setState(() {
      _resultado = widget.gerarRolagem(_modSituacional);
    });
  }

  void _aplicarGatilhoManual({
    required String id,
    required int custoPm,
    required int bonus,
    VoidCallback? acaoExtra,
  }) {
    if (_gatilhosAplicados.contains(id)) return;
    if (custoPm > 0) {
      widget.cubit?.gastarPM(custoPm);
    }
    acaoExtra?.call();
    setState(() {
      _gatilhosAplicados.add(id);
    });
    if (bonus != 0) {
      _ajustarSituacional(_modSituacional + bonus);
    }
  }

  void _ajustarSituacional(int novoMod) {
    setState(() {
      _modSituacional = novoMod.clamp(-30, 30);
      _resultado = ResultadoRolagemDado(
        titulo: _resultado.titulo,
        subtitulo: _resultado.subtitulo,
        quantidadeDados: _resultado.quantidadeDados,
        facesDado: _resultado.facesDado,
        valoresDados: _resultado.valoresDados,
        parcelasFixas: _resultado.parcelasFixas,
        modificadorSituacional: _modSituacional,
        bloqueadaSemTreino: _resultado.bloqueadaSemTreino,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final critico = _resultado.ehCriticoNatural;
    final falha = _resultado.ehFalhaCriticaNatural;

    final corDestaque = critico
        ? const Color(0xFFB45309)
        : falha
        ? const Color(0xFFB71C1C)
        : const Color(0xFF1E293B);

    final corFundoDado = critico
        ? const Color(0xFFFEF3C7)
        : falha
        ? const Color(0xFFFEE2E2)
        : const Color(0xFFF8FAFC);

    final corBordaDado = critico
        ? const Color(0xFFF59E0B)
        : falha
        ? const Color(0xFFEF4444)
        : const Color(0xFFCBD5E1);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Cabeçalho da Rolagem
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD32F2F).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.casino_rounded,
                      color: Color(0xFFD32F2F),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _resultado.titulo,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        if (_resultado.subtitulo.isNotEmpty)
                          Text(
                            _resultado.subtitulo,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fechar',
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, color: Color(0xFF64748B)),
                  ),
                ],
              ),

              if (_resultado.bloqueadaSemTreino) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFF59E0B)),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.lock_outline_rounded,
                        size: 18,
                        color: Color(0xFFB45309),
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Perícia Somente Treinada: pelas regras de T20, exige treinamento para realizar testes.',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF92400E),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 16),

              // Bloco Principal: Dado Natural + Resultado Final
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: corFundoDado,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: corBordaDado, width: 2),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Column(
                      children: [
                        Text(
                          '${_resultado.quantidadeDados}d${_resultado.facesDado}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF64748B),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_resultado.somaDados}',
                          key: const Key('rolagem_valor_dado'),
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w900,
                            color: corDestaque,
                          ),
                        ),
                      ],
                    ),
                    Container(width: 1.5, height: 44, color: corBordaDado),
                    Column(
                      children: [
                        const Text(
                          'RESULTADO FINAL',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                            color: Color(0xFFD32F2F),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_resultado.totalFinal}',
                          key: const Key('rolagem_resultado_final'),
                          style: const TextStyle(
                            fontSize: 38,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              if (critico)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF10B981)),
                    ),
                    child: const Text(
                      '20 NATURAL! SUCESSO AUTOMÁTICO / CRÍTICO!',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFF047857),
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),

              if (falha)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFEF4444)),
                    ),
                    child: const Text(
                      '1 NATURAL! FALHA AUTOMÁTICA!',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFFB91C1C),
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),

              const SizedBox(height: 14),

              // Composição do Cálculo (parcela por parcela)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'COMPOSIÇÃO DO CÁLCULO',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                        color: Color(0xFF475569),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _buildChipParcela(
                          rotulo:
                              'Dado (${_resultado.quantidadeDados}d${_resultado.facesDado})',
                          valor: '${_resultado.somaDados}',
                          corFundo: Colors.white,
                          corTexto: const Color(0xFF0F172A),
                        ),
                        ..._resultado.parcelasFixas.map(
                          (p) => _buildChipParcela(
                            rotulo: p.rotulo,
                            valor: p.valorFormatado,
                            corFundo: p.ehPenalidade
                                ? const Color(0xFFFEF2F2)
                                : Colors.white,
                            corTexto: p.ehPenalidade
                                ? const Color(0xFFB91C1C)
                                : const Color(0xFF1E293B),
                          ),
                        ),
                        if (_modSituacional != 0)
                          _buildChipParcela(
                            rotulo: 'Situacional',
                            valor: _modSituacional > 0
                                ? '+$_modSituacional'
                                : '$_modSituacional',
                            corFundo: const Color(0xFFEFF6FF),
                            corTexto: const Color(0xFF1D4ED8),
                          ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),
              ..._buildGatilhosManuais(context),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  const Text(
                    'Mod. Situacional:',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF475569),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _BotaoAjusteSituacional(
                        rotulo: '-2',
                        onTap: () => _ajustarSituacional(_modSituacional - 2),
                      ),
                      const SizedBox(width: 4),
                      _BotaoAjusteSituacional(
                        rotulo: '-1',
                        onTap: () => _ajustarSituacional(_modSituacional - 1),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: InkWell(
                          onTap: () => _ajustarSituacional(0),
                          borderRadius: BorderRadius.circular(6),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 8,
                            ),
                            child: Text(
                              _modSituacional >= 0
                                  ? '+$_modSituacional'
                                  : '$_modSituacional',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                          ),
                        ),
                      ),
                      _BotaoAjusteSituacional(
                        rotulo: '+1',
                        onTap: () => _ajustarSituacional(_modSituacional + 1),
                      ),
                      const SizedBox(width: 4),
                      _BotaoAjusteSituacional(
                        rotulo: '+2',
                        onTap: () => _ajustarSituacional(_modSituacional + 2),
                      ),
                    ],
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // Botões de ação com alvos >= 48px
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        foregroundColor: const Color(0xFFD32F2F),
                        side: const BorderSide(color: Color(0xFFD32F2F)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _rerrolar,
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                      label: const Text(
                        'Rolar de Novo',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        backgroundColor: const Color(0xFFD32F2F),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text(
                        'Concluir',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildGatilhosManuais(BuildContext context) {
    final p = _p;
    final pmAtual = p.pmAtual;
    final nivBucaneiro = _nivelClasseRolagem(p, 'bucaneiro');
    final nivInventor = _nivelClasseRolagem(p, 'inventor');
    final nivNobre = _nivelClasseRolagem(p, 'nobre');
    final nivBardo = _nivelClasseRolagem(p, 'bardo');
    final nivLadino = _nivelClasseRolagem(p, 'ladino');
    final temSorteNimb = _temSorteDeNimb(p);

    final car = max(1, p.getValorFinal('CAR'));
    final intVal = max(1, p.getValorFinal('INT'));
    final periciaUpper = widget.periciaKey?.trim().toUpperCase() ?? '';
    final ehReflexos = widget.ehPericia && periciaUpper == 'REFLEXOS';
    final temEvasaoAprimorada = nivBucaneiro >= 10 || nivLadino >= 10;
    final temEvasao = nivBucaneiro >= 2 || nivLadino >= 2;

    final chips = <Widget>[];
    final descricoes = <String>[];

    if (widget.ehPericia && nivBucaneiro > 0) {
      final usado = _gatilhosAplicados.contains('audacia');
      descricoes.add(
        'Audácia (Bucaneiro Nv. 1): gasta 2 PM para somar seu Carisma (+$car) ao teste de perícia.',
      );
      chips.add(
        ActionChip(
          key: const Key('btn_gatilho_audacia'),
          avatar: Icon(
            usado ? Icons.check_circle_rounded : Icons.flash_on_rounded,
            size: 16,
            color: const Color(0xFF0F766E),
          ),
          label: Text(
            usado ? 'Audácia (+$car aplicada)' : 'Audácia (+$car • -2 PM)',
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
          ),
          onPressed: (!usado && pmAtual >= 2)
              ? () => _aplicarGatilhoManual(
                    id: 'audacia',
                    custoPm: 2,
                    bonus: car,
                  )
              : null,
        ),
      );
    }

    if (widget.ehPericia && nivInventor > 0) {
      final usado = _gatilhosAplicados.contains('engenhosidade');
      descricoes.add(
        'Engenhosidade (Inventor Nv. 1): gasta 2 PM para somar sua Inteligência (+$intVal) ao teste de perícia.',
      );
      chips.add(
        ActionChip(
          key: const Key('btn_gatilho_engenhosidade'),
          avatar: Icon(
            usado ? Icons.check_circle_rounded : Icons.lightbulb_outline_rounded,
            size: 16,
            color: const Color(0xFFB45309),
          ),
          label: Text(
            usado
                ? 'Engenhosidade (+$intVal aplicada)'
                : 'Engenhosidade (+$intVal • -2 PM)',
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
          ),
          onPressed: (!usado && pmAtual >= 2)
              ? () => _aplicarGatilhoManual(
                    id: 'engenhosidade',
                    custoPm: 2,
                    bonus: intVal,
                  )
              : null,
        ),
      );
    }

    if (widget.ehPericia && nivNobre > 0) {
      final usado = _gatilhosAplicados.contains('orgulho');
      final maxPmOrgulho = min(5, max(1, p.getValorFinal('CAR')));
      descricoes.add(
        'Orgulho (Nobre Nv. 1): gasta 1 a $maxPmOrgulho PM para receber +2 por PM no teste de perícia.',
      );
      final pmEscolhido = _pmOrgulho.clamp(1, maxPmOrgulho);
      final bonusOrgulho = pmEscolhido * 2;
      chips.add(
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          runSpacing: 4,
          children: [
            if (!usado && maxPmOrgulho > 1)
              InkWell(
                key: const Key('btn_orgulho_pm_menos'),
                borderRadius: BorderRadius.circular(14),
                onTap: pmEscolhido > 1
                    ? () => setState(() => _pmOrgulho = pmEscolhido - 1)
                    : null,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.remove_circle_outline,
                    size: 18,
                    color: pmEscolhido > 1
                        ? const Color(0xFF7C3AED)
                        : const Color(0xFFCBD5E1),
                  ),
                ),
              ),
            ActionChip(
              key: const Key('btn_gatilho_orgulho'),
              visualDensity: VisualDensity.compact,
              avatar: Icon(
                usado ? Icons.check_circle_rounded : Icons.workspace_premium_rounded,
                size: 16,
                color: const Color(0xFF7C3AED),
              ),
              label: Text(
                usado
                    ? 'Orgulho (+$bonusOrgulho)'
                    : 'Orgulho +$bonusOrgulho (-$pmEscolhido PM)',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onPressed: (!usado && pmAtual >= pmEscolhido)
                  ? () => _aplicarGatilhoManual(
                        id: 'orgulho',
                        custoPm: pmEscolhido,
                        bonus: bonusOrgulho,
                      )
                  : null,
            ),
            if (!usado && maxPmOrgulho > 1)
              InkWell(
                key: const Key('btn_orgulho_pm_mais'),
                borderRadius: BorderRadius.circular(14),
                onTap: pmEscolhido < maxPmOrgulho
                    ? () => setState(() => _pmOrgulho = pmEscolhido + 1)
                    : null,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.add_circle_outline,
                    size: 18,
                    color: pmEscolhido < maxPmOrgulho
                        ? const Color(0xFF7C3AED)
                        : const Color(0xFFCBD5E1),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    if (widget.ehPericia && nivBardo > 0) {
      final bonusInsp = 1 + ((nivBardo - 1) ~/ 4);
      descricoes.add(
        'Inspiração (Bardo Nv. 1): gasta 2 PM (ação padrão) para receber +$bonusInsp em testes de perícia na cena.',
      );
      final inspAtiva = p.togglesCombateAtivos.contains('inspiracao');
      final usadoAgora = _gatilhosAplicados.contains('inspiracao');
      if (inspAtiva || usadoAgora) {
        chips.add(
          Chip(
            key: const Key('badge_gatilho_inspiracao_ativa'),
            visualDensity: VisualDensity.compact,
            backgroundColor: const Color(0xFFECFDF5),
            side: const BorderSide(color: Color(0xFF10B981)),
            avatar: const Icon(
              Icons.music_note_rounded,
              size: 15,
              color: Color(0xFF047857),
            ),
            label: Text(
              'Inspiração (+$bonusInsp) ativa',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Color(0xFF047857),
              ),
            ),
          ),
        );
      } else {
        chips.add(
          ActionChip(
            key: const Key('btn_gatilho_inspiracao'),
            avatar: const Icon(
              Icons.music_note_rounded,
              size: 16,
              color: Color(0xFFDB2777),
            ),
            label: Text(
              'Ativar Inspiração (+$bonusInsp • -2 PM)',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            onPressed: pmAtual >= 2
                ? () => _aplicarGatilhoManual(
                      id: 'inspiracao',
                      custoPm: 0,
                      bonus: bonusInsp,
                      acaoExtra: () {
                        widget.cubit?.alternarToggleClasse(
                          'inspiracao',
                          custoPmAoAtivar: 2,
                          nomeAcao: 'Inspiração',
                        );
                      },
                    )
                : null,
          ),
        );
      }
    }

    if (temSorteNimb) {
      descricoes.add(
        'Sorte de Nimb (Poder Concedido): gasta 2 PM para rolar novamente o teste recém-realizado.',
      );
      chips.add(
        ActionChip(
          key: const Key('btn_gatilho_sorte_de_nimb'),
          avatar: const Icon(
            Icons.casino_outlined,
            size: 16,
            color: Color(0xFF7C3AED),
          ),
          label: const Text(
            'Sorte de Nimb (Rerrolar • -2 PM)',
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
          ),
          onPressed: pmAtual >= 2
              ? () {
                  widget.cubit?.gastarPM(2);
                  _rerrolar();
                }
              : null,
        ),
      );
    }

    if (ehReflexos && temEvasao) {
      final origemEvasao = nivBucaneiro >= 2 && nivLadino >= 2
          ? 'Bucaneiro/Ladino'
          : (nivBucaneiro >= 2 ? 'Bucaneiro' : 'Ladino');
      descricoes.add(
        temEvasaoAprimorada
            ? 'Evasão Aprimorada ($origemEvasao Nv. 10): sofre 0 de dano se passar em Reflexos e metade se falhar.'
            : 'Evasão ($origemEvasao Nv. 2): sofre 0 de dano em vez de metade ao passar em Reflexos.',
      );
      chips.add(
        Chip(
          key: const Key('badge_lembrete_evasao'),
          visualDensity: VisualDensity.compact,
          backgroundColor: const Color(0xFFEFF6FF),
          side: const BorderSide(color: Color(0xFF93C5FD)),
          label: Text(
            temEvasaoAprimorada
                ? 'Evasão Aprimorada: 0 dano no sucesso, ½ na falha'
                : 'Evasão: 0 dano ao passar em Reflexos',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Color(0xFF1D4ED8),
            ),
          ),
        ),
      );
    }

    if (chips.isEmpty) return const [];

    return [
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'PODERES & GATILHOS DA ROLAGEM',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
                color: Color(0xFF475569),
              ),
            ),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: chips),
            if (descricoes.isNotEmpty) ...[
              const SizedBox(height: 6),
              for (final d in descricoes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    '• $d',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF64748B),
                      height: 1.25,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 10),
    ];
  }

  Widget _buildChipParcela({
    required String rotulo,
    required String valor,
    required Color corFundo,
    required Color corTexto,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: corFundo,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$rotulo: ',
            style: const TextStyle(
              fontSize: 11.5,
              color: Color(0xFF64748B),
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            valor,
            style: TextStyle(
              fontSize: 12.5,
              color: corTexto,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _BotaoAjusteSituacional extends StatelessWidget {
  final String rotulo;
  final VoidCallback onTap;

  const _BotaoAjusteSituacional({required this.rotulo, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF1F5F9),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          child: Center(
            child: Text(
              rotulo,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: Color(0xFF334155),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
