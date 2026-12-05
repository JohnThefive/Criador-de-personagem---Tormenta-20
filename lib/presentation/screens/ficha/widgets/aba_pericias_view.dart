import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../domain/services/ficha_services/calculo_ficha_service.dart';
import '../../../controllers/ficha_controller/ficha_cubit.dart';
import '../../../controllers/ficha_controller/ficha_state.dart';
import '../../../widgets/app_safe_scaffold.dart';
import 'dialogo_rolagem_dado.dart';
import 'dialogos_ficha.dart';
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

  Future<void> _abrirDetalheEEdicaoPericia(
    BuildContext context,
    FichaCubit cubit,
    ComposicaoPericia comp,
  ) async {
    await FichaInfoSheet.mostrar(
      context,
      titulo: '${comp.pericia.label} (${comp.pericia.atributoChave})',
      valorFinal: comp.totalFormatado,
      resumo: comp.bloqueadaSemTreino
          ? 'Perícia marcada com ✱ exige treinamento para ser usada.'
          : 'Toque na linha da perícia para rolar 1d20 ${comp.totalFormatado}.',
      parcelas: comp.parcelas,
      notaRegra: comp.sofrePenalidadeArmadura
          ? '🛡 Sofre penalidade de armadura/sobrecarga.'
          : null,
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
            onPressed: () async {
              Navigator.pop(context);
              final res = await showDialog<String>(
                context: context,
                builder: (_) => CampoTextoDialog(
                  titulo: 'Outros — ${comp.pericia.label}',
                  valorInicial: '${comp.bonusOutros}',
                  label: 'Bônus/penalidade extra nesta perícia',
                  hint: 'Ex: 2',
                  keyboardType: const TextInputType.numberWithOptions(
                    signed: true,
                  ),
                ),
              );
              if (res != null) {
                cubit.definirOutrosBonusPericia(
                  comp.pericia.key,
                  int.tryParse(res) ?? 0,
                );
              }
            },
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: Text(
              'Outros (${comp.bonusOutros >= 0 ? "+${comp.bonusOutros}" : "${comp.bonusOutros}"})',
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
