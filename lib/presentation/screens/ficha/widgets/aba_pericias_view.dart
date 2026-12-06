import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../domain/services/ficha_services/calculo_ficha_service.dart';
import '../../../controllers/ficha_controller/ficha_cubit.dart';
import '../../../controllers/ficha_controller/ficha_state.dart';
import '../../../widgets/app_safe_scaffold.dart';
import 'dialogo_rolagem_dado.dart';
import 'ficha_tokens.dart';

class AbaPericiasView extends StatefulWidget {
  const AbaPericiasView({super.key});

  @override
  State<AbaPericiasView> createState() => _AbaPericiasViewState();
}

class _AbaPericiasViewState extends State<AbaPericiasView> {
  final TextEditingController _buscaController = TextEditingController();
  bool _apenasTreinadas = false;
  String _termoBusca = '';

  @override
  void dispose() {
    _buscaController.dispose();
    super.dispose();
  }

  static const int _minOutrosPericia = -20;
  static const int _maxOutrosPericia = 30;

  Future<void> _abrirEditorOutrosPericia(
    BuildContext context,
    FichaCubit cubit,
    ComposicaoPericia comp,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _DialogEditorOutrosPericia(
        cubit: cubit,
        comp: comp,
        minValor: _minOutrosPericia,
        maxValor: _maxOutrosPericia,
      ),
    );
  }

  Future<void> _abrirDetalheEEdicaoPericia(
    BuildContext context,
    FichaCubit cubit,
    ComposicaoPericia comp,
  ) async {
    final motivoOutros = cubit.personagem.obterMotivoOutrosPericia(
      comp.pericia.key,
    );
    final notas = <String>[
      if (comp.bonusOutros != 0 && motivoOutros != null)
        'Motivo de Outros (${comp.bonusOutros > 0 ? "+${comp.bonusOutros}" : "${comp.bonusOutros}"}): $motivoOutros',
      if (comp.sofrePenalidadeArmadura)
        '🛡 Sofre penalidade de armadura/sobrecarga.',
    ];

    await FichaInfoSheet.mostrar(
      context,
      titulo: '${comp.pericia.label} (${comp.pericia.atributoChave})',
      valorFinal: comp.totalFormatado,
      resumo: comp.bloqueadaSemTreino
          ? 'Perícia marcada com ✱ exige treinamento para ser usada.'
          : 'Toque na linha da perícia para rolar 1d20 ${comp.totalFormatado}.',
      parcelas: comp.parcelas,
      notaRegra: notas.isEmpty ? null : notas.join('\n'),
      acaoExtra: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (!comp.ehTreinoFixoClasse)
            FilledButton.tonalIcon(
              onPressed: () {
                cubit.alternarTreinoPericia(comp.pericia.key);
                Navigator.pop(context);
              },
              icon: Icon(
                comp.ehTreinada
                    ? Icons.check_box_rounded
                    : Icons.check_box_outline_blank_rounded,
                size: 18,
              ),
              label: Text(
                comp.ehTreinada ? 'Remover Treino' : 'Marcar Treinada',
              ),
            ),
          FilledButton.tonalIcon(
            key: const Key('btn_editar_outros_pericia'),
            onPressed: () {
              Navigator.pop(context);
              _abrirEditorOutrosPericia(context, cubit, comp);
            },
            icon: const Icon(Icons.tune_rounded, size: 18),
            label: Text(
              'Buff / Debuff (${comp.bonusOutros >= 0 ? "+${comp.bonusOutros}" : "${comp.bonusOutros}"})',
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FichaCubit, FichaState>(
      buildWhen: (prev, curr) => prev.personagem != curr.personagem,
      builder: (context, state) {
        final cubit = context.read<FichaCubit>();
        final personagem = state.personagem;
        final penArmadura = personagem.penalidadeArmaduraTotal;
        final grupos = CalculoFichaService.agruparPericiasPorAtributo(
          personagem,
          apenasTreinadas: _apenasTreinadas,
          filtroBusca: _termoBusca,
          penalidadeArmaduraCustom: penArmadura,
        );

        final metadeNivel = (personagem.nivelPersonagem / 2).floor();
        final bonusTreino = personagem.bonusTreinamento;
        final gruposVisiveis = grupos
            .where((g) => g.pericias.isNotEmpty)
            .toList();

        return Column(
          children: [
            // Barra de busca + Filtro Treinadas
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _buscaController,
                      decoration: InputDecoration(
                        hintText: 'Buscar perícia...',
                        prefixIcon: const Icon(Icons.search, size: 20),
                        suffixIcon: _termoBusca.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () {
                                  _buscaController.clear();
                                  setState(() => _termoBusca = '');
                                },
                              )
                            : null,
                        filled: true,
                        fillColor: FichaTokens.card(context),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: FichaTokens.border(context),
                          ),
                        ),
                      ),
                      onChanged: (v) => setState(() => _termoBusca = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    label: const Text('Treinadas'),
                    selected: _apenasTreinadas,
                    selectedColor: FichaTokens.trainedSurface(context),
                    onSelected: (v) => setState(() => _apenasTreinadas = v),
                  ),
                ],
              ),
            ),

            // Acordeão explicando como as perícias são calculadas
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              child: Container(
                key: const Key('btn_info_formula_pericias'),
                decoration: BoxDecoration(
                  color: FichaTokens.card(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: FichaTokens.border(context)),
                ),
                child: Theme(
                  data: Theme.of(
                    context,
                  ).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    dense: true,
                    visualDensity: VisualDensity.compact,
                    tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                    childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    leading: Icon(
                      Icons.calculate_outlined,
                      size: 18,
                      color: FichaTokens.brandPrimary(context),
                    ),
                    title: Text(
                      'Como as perícias são calculadas?',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: FichaTokens.textPrimary(context),
                      ),
                    ),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Total = ½ Nível (+$metadeNivel) + Atributo + Treino (+$bonusTreino se treinada) + Outros − Pen. Armadura (${penArmadura > 0 ? "-$penArmadura" : "0"}).\n'
                          '• 1 toque na linha rola 1d20 + Total\n'
                          '• Toque em ⓘ na perícia para editar Treino/Outros\n'
                          '• ✱ Somente treinada  •  🛡 Sofre penalidade de armadura',
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.45,
                            color: FichaTokens.textSecondary(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Lista de perícias separadas por Atributo (igual à Ficha)
            Expanded(
              child: gruposVisiveis.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Nenhuma perícia encontrada para o filtro atual.',
                          style: TextStyle(
                            fontSize: 14,
                            color: FichaTokens.textSecondary(context),
                          ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: appListPaddingWithBottomInset(
                        context,
                        const EdgeInsets.fromLTRB(12, 2, 12, 24),
                      ),
                      itemCount: gruposVisiveis.length,
                      itemBuilder: (context, gIdx) {
                        final grupo = gruposVisiveis[gIdx];
                        final corAttr = FichaTokens.corAtributo(
                          context,
                          grupo.siglaAtributo,
                        );
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Cabeçalho do Atributo
                              Container(
                                margin: const EdgeInsets.only(bottom: 6),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: corAttr.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: corAttr.withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 4,
                                      height: 16,
                                      decoration: BoxDecoration(
                                        color: corAttr,
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '${grupo.nomeAtributo} (${grupo.siglaAtributo})',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: corAttr,
                                      ),
                                    ),
                                    const Spacer(),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: corAttr,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        grupo.valorAtributoFormatado,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w900,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              // Perícias deste atributo
                              ...grupo.pericias.map((comp) {
                                final keyPer = comp.pericia.key;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Material(
                                    key: Key('pericia_row_$keyPer'),
                                    color: FichaTokens.card(context),
                                    borderRadius: BorderRadius.circular(12),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () => mostrarDialogoRolagemPericia(
                                        context,
                                        personagem: personagem,
                                        periciaKey: keyPer,
                                      ),
                                      child: Container(
                                        constraints: const BoxConstraints(
                                          minHeight: 54,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          border: Border.all(
                                            color: comp.ehTreinada
                                                ? FichaTokens.trained(
                                                    context,
                                                  ).withValues(alpha: 0.45)
                                                : FichaTokens.border(context),
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            // Nome + Badges
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Row(
                                                    children: [
                                                      if (comp.ehTreinada)
                                                        Padding(
                                                          padding:
                                                              const EdgeInsets.only(
                                                                right: 6,
                                                              ),
                                                          child: Icon(
                                                            Icons
                                                                .check_circle_rounded,
                                                            size: 16,
                                                            color:
                                                                FichaTokens.trained(
                                                                  context,
                                                                ),
                                                          ),
                                                        ),
                                                      Flexible(
                                                        child: Text(
                                                          comp.pericia.label,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                            fontSize: 15,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color:
                                                                comp.bloqueadaSemTreino
                                                                ? FichaTokens
                                                                      .textSecondary(
                                                                        context,
                                                                      )
                                                                : FichaTokens
                                                                      .textPrimary(
                                                                        context,
                                                                      ),
                                                          ),
                                                        ),
                                                      ),
                                                      if (comp
                                                          .pericia
                                                          .somenteTreinada)
                                                        const Padding(
                                                          padding:
                                                              EdgeInsets.only(
                                                                left: 4,
                                                              ),
                                                          child: Text(
                                                            '✱',
                                                            style: TextStyle(
                                                              fontSize: 12,
                                                            ),
                                                          ),
                                                        ),
                                                      if (comp
                                                          .sofrePenalidadeArmadura)
                                                        const Padding(
                                                          padding:
                                                              EdgeInsets.only(
                                                                left: 4,
                                                              ),
                                                          child: Text(
                                                            '🛡',
                                                            style: TextStyle(
                                                              fontSize: 12,
                                                            ),
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                                  if (comp.bloqueadaSemTreino)
                                                    Text(
                                                      'Exige treinamento',
                                                      style: TextStyle(
                                                        fontSize: 11.5,
                                                        color:
                                                            FichaTokens.textSecondary(
                                                              context,
                                                            ),
                                                      ),
                                                    ),
                                                  if (comp.bonusOutros != 0)
                                                    Builder(
                                                      builder: (_) {
                                                        final motivo = personagem
                                                            .obterMotivoOutrosPericia(
                                                              keyPer,
                                                            );
                                                        final sinal =
                                                            comp.bonusOutros > 0
                                                            ? '+${comp.bonusOutros}'
                                                            : '${comp.bonusOutros}';
                                                        return Text(
                                                          motivo != null
                                                              ? 'Outros $sinal • $motivo'
                                                              : 'Outros $sinal',
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                            fontSize: 11,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color:
                                                                comp.bonusOutros >
                                                                    0
                                                                ? FichaTokens
                                                                      .trained(
                                                                        context,
                                                                      )
                                                                : const Color(
                                                                    0xFFB91C1C,
                                                                  ),
                                                          ),
                                                        );
                                                      },
                                                    ),
                                                ],
                                              ),
                                            ),

                                            // Total grande (alvo ≥ 48dp)
                                            Container(
                                              key: Key('pericia_total_$keyPer'),
                                              constraints: const BoxConstraints(
                                                minWidth: 54,
                                                minHeight: 40,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 6,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: comp.ehTreinada
                                                    ? FichaTokens.trainedSurface(
                                                        context,
                                                      )
                                                    : FichaTokens.surface(
                                                        context,
                                                      ),
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Text(
                                                    comp.totalFormatado,
                                                    style: TextStyle(
                                                      fontSize: 17,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      color: comp.ehTreinada
                                                          ? FichaTokens.trained(
                                                              context,
                                                            )
                                                          : FichaTokens
                                                                .textPrimary(
                                                                  context,
                                                                ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Icon(
                                                    Icons.casino_outlined,
                                                    size: 14,
                                                    color: corAttr,
                                                  ),
                                                ],
                                              ),
                                            ),

                                            // Botão ⓘ para ver parcelas e editar Treino / Outros
                                            IconButton(
                                              tooltip: 'Detalhes e edição',
                                              icon: Icon(
                                                Icons.info_outline_rounded,
                                                size: 20,
                                                color:
                                                    FichaTokens.textSecondary(
                                                      context,
                                                    ),
                                              ),
                                              onPressed: () =>
                                                  _abrirDetalheEEdicaoPericia(
                                                    context,
                                                    cubit,
                                                    comp,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}


class _DialogEditorOutrosPericia extends StatefulWidget {
  final FichaCubit cubit;
  final ComposicaoPericia comp;
  final int minValor;
  final int maxValor;

  const _DialogEditorOutrosPericia({
    required this.cubit,
    required this.comp,
    required this.minValor,
    required this.maxValor,
  });

  @override
  State<_DialogEditorOutrosPericia> createState() =>
      _DialogEditorOutrosPericiaState();
}

class _DialogEditorOutrosPericiaState
    extends State<_DialogEditorOutrosPericia> {
  late int _valorAtual;
  late final TextEditingController _valorCtrl;
  late final TextEditingController _motivoCtrl;
  String? _erroValor;

  @override
  void initState() {
    super.initState();
    _valorAtual = widget.comp.bonusOutros.clamp(
      widget.minValor,
      widget.maxValor,
    );
    _valorCtrl = TextEditingController(text: '$_valorAtual');
    _motivoCtrl = TextEditingController(
      text:
          widget.cubit.personagem.obterMotivoOutrosPericia(
            widget.comp.pericia.key,
          ) ??
          '',
    );
  }

  @override
  void dispose() {
    _valorCtrl.dispose();
    _motivoCtrl.dispose();
    super.dispose();
  }

  void _ajustar(int delta) {
    final novo = (_valorAtual + delta).clamp(widget.minValor, widget.maxValor);
    setState(() {
      _valorAtual = novo;
      _valorCtrl.text = '$novo';
      _erroValor = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        'Outros — ${widget.comp.pericia.label}',
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Ajuste Buff (+) ou Debuff (−) (limite lógico: ${widget.minValor} a +${widget.maxValor}):',
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                OutlinedButton(
                  key: const Key('btn_pericia_debuff_5'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFB91C1C),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(38, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => _ajustar(-5),
                  child: const Text('-5'),
                ),
                FilledButton.tonal(
                  key: const Key('btn_pericia_debuff_1'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFFEE2E2),
                    foregroundColor: const Color(0xFFB91C1C),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(40, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => _ajustar(-1),
                  child: const Text('-1'),
                ),
                SizedBox(
                  width: 64,
                  child: TextField(
                    key: const Key('input_pericia_outros_valor'),
                    controller: _valorCtrl,
                    textAlign: TextAlign.center,
                    keyboardType: const TextInputType.numberWithOptions(
                      signed: true,
                    ),
                    decoration: const InputDecoration(
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 8,
                      ),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (txt) {
                      final parsed = int.tryParse(txt.trim());
                      setState(() {
                        if (parsed == null) {
                          _erroValor = 'Digite um número inteiro válido.';
                        } else if (parsed < widget.minValor ||
                            parsed > widget.maxValor) {
                          _erroValor =
                              'Valor fora do limite lógico (${widget.minValor} a +${widget.maxValor}).';
                        } else {
                          _valorAtual = parsed;
                          _erroValor = null;
                        }
                      });
                    },
                  ),
                ),
                FilledButton.tonal(
                  key: const Key('btn_pericia_buff_1'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFDCFCE7),
                    foregroundColor: const Color(0xFF15803D),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(40, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => _ajustar(1),
                  child: const Text('+1'),
                ),
                OutlinedButton(
                  key: const Key('btn_pericia_buff_5'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF15803D),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(38, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => _ajustar(5),
                  child: const Text('+5'),
                ),
              ],
            ),
            if (_erroValor != null) ...[
              const SizedBox(height: 6),
              Text(
                _erroValor!,
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFFB91C1C),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              key: const Key('input_pericia_outros_motivo'),
              controller: _motivoCtrl,
              decoration: const InputDecoration(
                labelText: 'Motivo do Buff / Debuff',
                hintText: 'Ex: Item - Coleção de Livros, Magia, Condição',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        if (widget.comp.bonusOutros != 0)
          TextButton(
            onPressed: () {
              widget.cubit.definirOutrosBonusPericia(
                widget.comp.pericia.key,
                0,
                motivo: '',
              );
              Navigator.pop(context);
            },
            child: const Text('Zerar'),
          ),
        FilledButton(
          key: const Key('btn_salvar_pericia_outros'),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFB71C1C),
            foregroundColor: Colors.white,
          ),
          onPressed: _erroValor != null
              ? null
              : () {
                  final parsed = int.tryParse(_valorCtrl.text.trim());
                  if (parsed == null ||
                      parsed < widget.minValor ||
                      parsed > widget.maxValor) {
                    setState(() {
                      _erroValor =
                          'Informe um valor entre ${widget.minValor} e +${widget.maxValor}.';
                    });
                    return;
                  }
                  widget.cubit.definirOutrosBonusPericia(
                    widget.comp.pericia.key,
                    parsed,
                    motivo: _motivoCtrl.text.trim(),
                  );
                  Navigator.pop(context);
                },
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}
