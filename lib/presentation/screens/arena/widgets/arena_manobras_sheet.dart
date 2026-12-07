import 'package:flutter/material.dart';
import '../../../../domain/entities/combate/combatente.dart';
import '../../../../domain/entities/equipamento/arma.dart';
import '../../../controllers/combate_controller/combate_cubit.dart';
import '../../../controllers/combate_controller/combate_state.dart';
import '../../../widgets/app_safe_scaffold.dart';

/// Modal Tático de Manobras de Batalha (Tormenta 20 JdA — R61, R63, R76).
class ArenaManobrasSheet extends StatefulWidget {
  final Combatente heroi;
  final List<Combatente> inimigos;
  final CombateCubit cubit;
  final CombateState state;

  const ArenaManobrasSheet({
    super.key,
    required this.heroi,
    required this.inimigos,
    required this.cubit,
    required this.state,
  });

  static void exibir(
    BuildContext context, {
    required Combatente heroi,
    required List<Combatente> inimigos,
    required CombateCubit cubit,
    required CombateState state,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1E293B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => ArenaManobrasSheet(
        heroi: heroi,
        inimigos: inimigos,
        cubit: cubit,
        state: state,
      ),
    );
  }

  @override
  State<ArenaManobrasSheet> createState() => _ArenaManobrasSheetState();
}

enum TipoManobraSelecionada {
  fintar,
  derrubar,
  agarrar,
  empurrar,
  atropelar,
  investida,
  quebrar,
}

class _ArenaManobrasSheetState extends State<ArenaManobrasSheet> {
  TipoManobraSelecionada _manobraSelecionada = TipoManobraSelecionada.fintar;
  late Combatente _alvoSelecionado;
  Arma? _armaSelecionada;
  String _tipoItemQuebrar = 'Arma';

  List<Arma> get _armasCorpoACorpo =>
      widget.heroi.armas.where((a) => a.ehCorpoACorpo).toList();

  @override
  void initState() {
    super.initState();
    final vivos = widget.inimigos.where((i) => i.pvAtual > 0).toList();
    _alvoSelecionado = vivos.isNotEmpty ? vivos.first : widget.inimigos.first;
    _armaSelecionada = _armasCorpoACorpo.isNotEmpty
        ? _armasCorpoACorpo.first
        : (widget.heroi.armas.isNotEmpty ? widget.heroi.armas.first : null);
  }

  double? _distanciaPara(Combatente alvo) {
    final posH = widget.state.posicoesCombatentes[widget.heroi.id];
    final posA = widget.state.posicoesCombatentes[alvo.id];
    if (posH == null || posA == null) return null;
    return posH.distanciaMetrosAreas(
      posA,
      tamanhoEsta: widget.heroi.tamanhoQuadrados,
      tamanhoOutra: alvo.tamanhoQuadrados,
    );
  }

  String? _motivoBloqueio() {
    final dist = _distanciaPara(_alvoSelecionado);
    switch (_manobraSelecionada) {
      case TipoManobraSelecionada.fintar:
        if (widget.state.acoesPadraoRestantes <= 0) {
          return 'Requer 1 Ação Padrão';
        }
        if (dist != null && dist > 9.0 + 0.001) {
          return 'Fora de alcance (${dist.toStringAsFixed(1)}m > 9,0m)';
        }
        return null;
      case TipoManobraSelecionada.derrubar:
      case TipoManobraSelecionada.agarrar:
      case TipoManobraSelecionada.empurrar:
      case TipoManobraSelecionada.quebrar:
        if (widget.state.acoesPadraoRestantes <= 0) {
          return 'Requer 1 Ação Padrão';
        }
        if (dist != null && dist > 1.5 + 0.001) {
          return 'Exige alcance corpo a corpo (${dist.toStringAsFixed(1)}m > 1,5m)';
        }
        if (_manobraSelecionada == TipoManobraSelecionada.quebrar &&
            _armaSelecionada == null) {
          return 'Sem arma equipada';
        }
        return null;
      case TipoManobraSelecionada.atropelar:
        if (widget.heroi.estaCaido || widget.heroi.estaAgarrado) {
          return 'Não pode Atropelar caído ou agarrado';
        }
        if (widget.state.acoesMovimentoRestantes <= 0 &&
            widget.state.acoesPadraoRestantes <= 0) {
          return 'Requer Ação de Movimento ou Padrão';
        }
        return null;
      case TipoManobraSelecionada.investida:
        if (widget.heroi.estaCaido ||
            widget.heroi.estaAgarrado ||
            widget.heroi.estaLento) {
          return 'Não pode fazer Investida caído, agarrado ou lento';
        }
        if (widget.state.acoesPadraoRestantes <= 0 ||
            widget.state.acoesMovimentoRestantes <= 0) {
          return 'Requer Ação Completa (Padrão + Movimento)';
        }
        if (_armasCorpoACorpo.isEmpty) {
          return 'Investida exige arma corpo a corpo';
        }
        if (dist != null && dist < 3.0) {
          return 'Distância mínima de 3,0m (${dist.toStringAsFixed(1)}m)';
        }
        final maxInv = widget.heroi.deslocamentoEfetivoTurnoMetros * 2;
        if (dist != null && dist > maxInv + 0.001) {
          return 'Alvo muito distante (${dist.toStringAsFixed(1)}m > ${maxInv.toStringAsFixed(1)}m)';
        }
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final vivos = widget.inimigos.where((i) => i.pvAtual > 0).toList();
    final bloqueio = _motivoBloqueio();

    return AppBottomSheetContainer(
      scrollable: true,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const CircleAvatar(
                backgroundColor: Color(0xFFD97706),
                child: Icon(
                  Icons.sports_martial_arts,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Manobras de Batalha (T20)',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Regras de alcance, ação e duração por turno',
                      style: TextStyle(color: Colors.amberAccent, fontSize: 11),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white70),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const Divider(color: Colors.white24, height: 18),

          // Ação rápida de recuperação se o herói estiver Caído ou Agarrado
          if (widget.heroi.estaCaido || widget.heroi.estaAgarrado) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF78350F).withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.amberAccent),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber, color: Colors.amberAccent, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.heroi.estaCaido
                          ? 'Você está CAÍDO (gaste 1 Movimento para levantar)'
                          : 'Você está AGARRADO (gaste 1 Padrão para se soltar)',
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                  FilledButton(
                    key: const Key('btn_levantar_ou_soltar_manobra'),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.amber.shade700,
                      foregroundColor: Colors.black,
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () {
                      Navigator.pop(context);
                      widget.cubit.executarLevantarOuSoltar();
                    },
                    child: Text(
                      widget.heroi.estaCaido ? 'Levantar' : 'Soltar',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Seletor das 7 Manobras T20
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _buildOpcaoManobra(TipoManobraSelecionada.fintar, 'Fintar', Icons.visibility_off, Colors.purpleAccent),
              _buildOpcaoManobra(TipoManobraSelecionada.derrubar, 'Derrubar', Icons.arrow_downward, Colors.orangeAccent),
              _buildOpcaoManobra(TipoManobraSelecionada.agarrar, 'Agarrar', Icons.pan_tool, Colors.pinkAccent),
              _buildOpcaoManobra(TipoManobraSelecionada.empurrar, 'Empurrar', Icons.open_with, Colors.lightBlueAccent),
              _buildOpcaoManobra(TipoManobraSelecionada.atropelar, 'Atropelar', Icons.directions_run, Colors.deepOrangeAccent),
              _buildOpcaoManobra(TipoManobraSelecionada.investida, 'Investida', Icons.bolt, Colors.redAccent),
              _buildOpcaoManobra(TipoManobraSelecionada.quebrar, 'Quebrar', Icons.gavel, Colors.tealAccent),
            ],
          ),
          const SizedBox(height: 12),

          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white12),
            ),
            child: _buildDescricaoRegra(),
          ),
          const SizedBox(height: 12),

          // Seletor de Alvo com distância em metros
          const Text(
            'Alvo:',
            style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          DropdownButtonFormField<Combatente>(
            initialValue: vivos.contains(_alvoSelecionado)
                ? _alvoSelecionado
                : vivos.firstOrNull,
            dropdownColor: const Color(0xFF1E293B),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: const Color(0xFF0F172A),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Colors.white24),
              ),
            ),
            style: const TextStyle(color: Colors.white, fontSize: 13),
            items: vivos.map((inimigo) {
              final d = _distanciaPara(inimigo);
              final distTxt = d != null ? ' • ${d.toStringAsFixed(1)}m' : '';
              final status = inimigo.condicoesAtivas.isNotEmpty
                  ? ' [${inimigo.condicoesAtivas.map((c) => c.name).join(', ')}]'
                  : '';
              return DropdownMenuItem<Combatente>(
                value: inimigo,
                child: Text('${inimigo.nome}$distTxt (PV ${inimigo.pvAtual}/${inimigo.pvMax})$status'),
              );
            }).toList(),
            onChanged: (novo) {
              if (novo != null) setState(() => _alvoSelecionado = novo);
            },
          ),

          // Seletor de Arma corpo a corpo para Investida / Quebrar
          if ((_manobraSelecionada == TipoManobraSelecionada.investida ||
                  _manobraSelecionada == TipoManobraSelecionada.quebrar) &&
              _armasCorpoACorpo.length > 1) ...[
            const SizedBox(height: 10),
            const Text(
              'Arma Corpo a Corpo:',
              style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            DropdownButtonFormField<Arma>(
              initialValue: _armasCorpoACorpo.contains(_armaSelecionada)
                  ? _armaSelecionada
                  : _armasCorpoACorpo.first,
              dropdownColor: const Color(0xFF1E293B),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: const Color(0xFF0F172A),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: Colors.white24),
                ),
              ),
              style: const TextStyle(color: Colors.white, fontSize: 13),
              items: _armasCorpoACorpo
                  .map((a) => DropdownMenuItem(value: a, child: Text('${a.nome} (${a.dano})')))
                  .toList(),
              onChanged: (a) => setState(() => _armaSelecionada = a),
            ),
          ],

          if (_manobraSelecionada == TipoManobraSelecionada.quebrar) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: const Text('Arma (RD 5, PV 10)'),
                    selected: _tipoItemQuebrar == 'Arma',
                    selectedColor: Colors.teal,
                    onSelected: (sel) {
                      if (sel) setState(() => _tipoItemQuebrar = 'Arma');
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ChoiceChip(
                    label: const Text('Escudo (RD 5, PV 15)'),
                    selected: _tipoItemQuebrar == 'Escudo',
                    selectedColor: Colors.teal,
                    onSelected: (sel) {
                      if (sel) setState(() => _tipoItemQuebrar = 'Escudo');
                    },
                  ),
                ),
              ],
            ),
          ],

          const SizedBox(height: 16),

          ElevatedButton.icon(
            icon: const Icon(Icons.play_arrow),
            label: Text(bloqueio ?? _rotuloBotaoExecutar()),
            style: ElevatedButton.styleFrom(
              backgroundColor:
                  bloqueio != null ? Colors.grey.shade700 : _corBotaoExecutar(),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: bloqueio == null ? () => _executarManobra(context) : null,
          ),
        ],
      ),
    );
  }

  Widget _buildOpcaoManobra(
    TipoManobraSelecionada tipo,
    String titulo,
    IconData icone,
    Color cor,
  ) {
    final sel = _manobraSelecionada == tipo;
    return ChoiceChip(
      key: Key('chip_manobra_${tipo.name}'),
      avatar: Icon(icone, size: 15, color: sel ? Colors.white : cor),
      label: Text(titulo),
      selected: sel,
      selectedColor: cor.withValues(alpha: 0.8),
      backgroundColor: const Color(0xFF0F172A),
      labelStyle: TextStyle(
        color: sel ? Colors.white : Colors.white70,
        fontWeight: sel ? FontWeight.bold : FontWeight.normal,
        fontSize: 11.5,
      ),
      visualDensity: VisualDensity.compact,
      onSelected: (v) {
        if (v) setState(() => _manobraSelecionada = tipo);
      },
    );
  }

  Widget _buildDescricaoRegra() => switch (_manobraSelecionada) {
    TipoManobraSelecionada.fintar => const Text(
      '🎭 Fintar (Ação Padrão • 9m): Enganação vs Reflexos. Sucesso: alvo Desprevenido (-5 Def) contra seu próximo ataque até o fim do seu próximo turno.',
      style: TextStyle(color: Colors.white70, fontSize: 11.5),
    ),
    TipoManobraSelecionada.derrubar => const Text(
      '⬇️ Derrubar (Ação Padrão • 1,5m): Luta vs Luta. Sucesso: alvo fica CAÍDO (-5 Def corpo a corpo; gasta Ação de Movimento para levantar).',
      style: TextStyle(color: Colors.white70, fontSize: 11.5),
    ),
    TipoManobraSelecionada.agarrar => const Text(
      '🤼 Agarrar (Ação Padrão • 1,5m): Luta vs Luta. Sucesso: ambos ficam AGARRADOS (desl. 0m) e alvo Desprevenido até se soltarem.',
      style: TextStyle(color: Colors.white70, fontSize: 11.5),
    ),
    TipoManobraSelecionada.empurrar => const Text(
      '💨 Empurrar (Ação Padrão • 1,5m): Luta vs Luta. Sucesso: empurra o alvo 1,5m (+1,5m a cada 5 pontos de diferença).',
      style: TextStyle(color: Colors.white70, fontSize: 11.5),
    ),
    TipoManobraSelecionada.atropelar => const Text(
      '🏃 Atropelar (Movimento/Padrão): Luta vs Luta durante o avanço. Sucesso: alvo fica CAÍDO.',
      style: TextStyle(color: Colors.white70, fontSize: 11.5),
    ),
    TipoManobraSelecionada.investida => const Text(
      '⚡ Investida (Ação Completa • 3m até 2x desl.): linha reta livre + ataque corpo a corpo com +2 Atq e -2 Defesa até o início do seu próximo turno.',
      style: TextStyle(color: Colors.white70, fontSize: 11.5),
    ),
    TipoManobraSelecionada.quebrar => const Text(
      '🔨 Quebrar (Ação Padrão • 1,5m): golpeia arma ou escudo do oponente (superando RD para reduzir PV do item).',
      style: TextStyle(color: Colors.white70, fontSize: 11.5),
    ),
  };

  String _rotuloBotaoExecutar() => switch (_manobraSelecionada) {
    TipoManobraSelecionada.fintar => 'Executar Fintar',
    TipoManobraSelecionada.derrubar => 'Executar Derrubar',
    TipoManobraSelecionada.agarrar => 'Executar Agarrar',
    TipoManobraSelecionada.empurrar => 'Executar Empurrar',
    TipoManobraSelecionada.atropelar => 'Executar Atropelar',
    TipoManobraSelecionada.investida => 'Desferir Investida (+2 Atq / -2 Def)',
    TipoManobraSelecionada.quebrar => 'Executar Quebrar ($_tipoItemQuebrar)',
  };

  Color _corBotaoExecutar() => switch (_manobraSelecionada) {
    TipoManobraSelecionada.fintar => Colors.purple.shade700,
    TipoManobraSelecionada.derrubar => Colors.orange.shade800,
    TipoManobraSelecionada.agarrar => Colors.pink.shade700,
    TipoManobraSelecionada.empurrar => Colors.lightBlue.shade700,
    TipoManobraSelecionada.atropelar => Colors.deepOrange.shade700,
    TipoManobraSelecionada.investida => const Color(0xFFC62828),
    TipoManobraSelecionada.quebrar => Colors.teal.shade700,
  };

  void _executarManobra(BuildContext context) {
    Navigator.pop(context);
    switch (_manobraSelecionada) {
      case TipoManobraSelecionada.fintar:
        widget.cubit.executarFintar(defensor: _alvoSelecionado);
        break;
      case TipoManobraSelecionada.derrubar:
        widget.cubit.executarManobraOposta(defensor: _alvoSelecionado, tipo: 'derrubar');
        break;
      case TipoManobraSelecionada.agarrar:
        widget.cubit.executarManobraOposta(defensor: _alvoSelecionado, tipo: 'agarrar');
        break;
      case TipoManobraSelecionada.empurrar:
        widget.cubit.executarManobraOposta(defensor: _alvoSelecionado, tipo: 'empurrar');
        break;
      case TipoManobraSelecionada.atropelar:
        widget.cubit.executarAtropelar(defensor: _alvoSelecionado);
        break;
      case TipoManobraSelecionada.investida:
        final arma = _armasCorpoACorpo.contains(_armaSelecionada)
            ? _armaSelecionada!
            : _armasCorpoACorpo.first;
        widget.cubit.executarInvestida(defensor: _alvoSelecionado, arma: arma);
        break;
      case TipoManobraSelecionada.quebrar:
        final arma = _armaSelecionada ?? widget.heroi.armas.first;
        final ehArma = _tipoItemQuebrar == 'Arma';
        widget.cubit.executarManobraQuebrar(
          defensor: _alvoSelecionado,
          armaAtacante: arma,
          nomeItem: ehArma ? 'Arma' : 'Escudo',
          defesaItem: ehArma ? 12 : 14,
          pvItem: ehArma ? 10 : 15,
          rdItem: 5,
        );
        break;
    }
  }
}
