import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../domain/entities/personagem/personagem.dart';
import '../../../controllers/ficha_controller/ficha_cubit.dart';
import '../../../controllers/ficha_controller/ficha_state.dart';
import '../../../controllers/ficha_controller/sessao_jogador_cubit.dart';
import '../../../widgets/app_safe_scaffold.dart';
import 'aba_historia_view.dart';
import 'dialog_level_up_wizard.dart';
import 'dialogos_ficha.dart';
import 'ficha_cabecalho_widget.dart';
import 'ficha_tokens.dart';

/// Aba "Mais": Nível & Evolução (com botão SUBIR DE NÍVEL) no topo,
/// seguido de Identidade/Devoção e Notas & História.
class AbaMaisView extends StatelessWidget {
  const AbaMaisView({super.key});

  void _abrirSubtela(
    BuildContext context, {
    required String titulo,
    required Widget tela,
  }) {
    final fichaCubit = context.read<FichaCubit>();
    final sessaoCubit = context.read<SessaoJogadorCubit>();
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => MultiBlocProvider(
          providers: [
            BlocProvider.value(value: fichaCubit),
            BlocProvider.value(value: sessaoCubit),
          ],
          child: AppSafeScaffold(
            backgroundColor: FichaTokens.surface(context),
            appBar: AppBar(
              title: Text(titulo),
              backgroundColor: const Color(0xFFB71C1C),
              foregroundColor: Colors.white,
            ),
            body: tela,
          ),
        ),
      ),
    );
  }

  Future<void> _dialogoXP(BuildContext context, FichaCubit cubit) async {
    final ctrl = TextEditingController();
    String? erro;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Adicionar XP'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: 'Pontos de XP a somar',
                  hintText: 'Ex: 500 (máx. ${FichaCubit.maxXpPorAdicao})',
                  errorText: erro,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Apenas valores inteiros positivos até ${FichaCubit.maxXpPorAdicao} XP por operação.',
                style: TextStyle(
                  fontSize: 12,
                  color: FichaTokens.textSecondary(ctx),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('CANCELAR'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: FichaTokens.brandPrimary(ctx),
              ),
              onPressed: () {
                final val = int.tryParse(ctrl.text.trim());
                if (val == null || val <= 0) {
                  setDialogState(
                    () => erro = 'Digite um número inteiro maior que zero.',
                  );
                  return;
                }
                if (val > FichaCubit.maxXpPorAdicao) {
                  setDialogState(
                    () => erro =
                        'Valor absurdo! Máximo ${FichaCubit.maxXpPorAdicao} XP por vez.',
                  );
                  return;
                }
                if (cubit.personagem.experienciaAtual + val >
                    FichaCubit.maxXpTotal) {
                  setDialogState(
                    () => erro =
                        'Ultrapassa o limite máximo de ${FichaCubit.maxXpTotal} XP.',
                  );
                  return;
                }
                Navigator.pop(ctx);
                cubit.adicionarXP(val);
              },
              child: const Text('ADICIONAR'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
  }

  Future<void> _acionarSubirDeNivel(
    BuildContext context,
    FichaCubit cubit,
    Personagem p,
  ) async {
    if (p.nivelPersonagem >= 20) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Personagem já está no nível máximo (20)!')),
      );
      return;
    }

    int indiceClasse = 0;
    if (p.classes.length > 1) {
      final escolhido = await showModalBottomSheet<int>(
        context: context,
        backgroundColor: FichaTokens.card(context),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (ctx) => AppBottomSheetContainer(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Evoluir qual classe?',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: FichaTokens.textPrimary(ctx),
                ),
              ),
              const SizedBox(height: 10),
              ...p.classes.asMap().entries.map(
                (e) => ListTile(
                  leading: Icon(
                    Icons.upgrade_rounded,
                    color: FichaTokens.brandPrimary(ctx),
                  ),
                  title: Text(
                    '${e.value.classeDefinicao.nome} (Nv. ${e.value.nivel} → ${e.value.nivel + 1})',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  onTap: () => Navigator.pop(ctx, e.key),
                ),
              ),
            ],
          ),
        ),
      );
      if (escolhido == null || !context.mounted) return;
      indiceClasse = escolhido;
    }

    final resumo = await cubit.subirNivelComResumo(indiceClasse);
    if (!context.mounted) return;
    if (resumo != null) {
      await mostrarDialogLevelUpWizard(
        context: context,
        resumo: resumo,
        cubit: cubit,
      );
    } else if (cubit.state.mensagemErro != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(cubit.state.mensagemErro!)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FichaCubit, FichaState>(
      buildWhen: (prev, curr) => prev.personagem != curr.personagem,
      builder: (context, state) {
        final cubit = context.read<FichaCubit>();
        final p = state.personagem;
        final prog = p.progressoXP;
        final podeSubir = p.podeSubirDeNivel;

        return ListView(
          padding: appListPaddingWithBottomInset(
            context,
            const EdgeInsets.fromLTRB(12, 12, 12, 24),
          ),
          children: [
            // 1. NÍVEL, XP & EVOLUÇÃO NA FRENTE (TOPO DA ABA)
            Card(
              margin: EdgeInsets.zero,
              color: FichaTokens.card(context),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: podeSubir
                      ? FichaTokens.condition(context).withValues(alpha: 0.6)
                      : FichaTokens.border(context),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: FichaTokens.conditionSurface(context),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.auto_graph_rounded,
                            size: 20,
                            color: FichaTokens.condition(context),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Nível ${p.nivelPersonagem} • ${p.patamar.label}',
                                key: const Key('texto_nivel_mais'),
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 16,
                                  color: FichaTokens.textPrimary(context),
                                ),
                              ),
                              Text(
                                p.nivelPersonagem >= 20
                                    ? '${p.experienciaAtual} XP • Nível máximo atingido'
                                    : '${p.experienciaAtual} / ${prog.xpNecessarioProximoNivel} XP para o Nível ${p.nivelPersonagem + 1}',
                                key: const Key('texto_xp_mais'),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: FichaTokens.textSecondary(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Explicar modo Solo vs Tabletop',
                          icon: const Icon(
                            Icons.info_outline_rounded,
                            size: 18,
                          ),
                          onPressed: () => FichaInfoSheet.mostrar(
                            context,
                            titulo: 'Modo Solo vs Tabletop',
                            resumo:
                                'No modo Solo você pode subir de nível livremente a qualquer momento. No modo Tabletop, evoluir exige XP suficiente ou liberação do Mestre.',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: p.nivelPersonagem >= 20 ? 1.0 : prog.porcentagem,
                        minHeight: 8,
                        backgroundColor: FichaTokens.border(context),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          podeSubir
                              ? FichaTokens.condition(context)
                              : FichaTokens.brandPrimary(context),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Botão destacável SUBIR DE NÍVEL
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton.icon(
                        key: const Key('btn_subir_nivel_mais'),
                        style: FilledButton.styleFrom(
                          backgroundColor: podeSubir
                              ? const Color(0xFFB71C1C)
                              : FichaTokens.border(context),
                          foregroundColor: podeSubir
                              ? Colors.white
                              : FichaTokens.textSecondary(context),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: podeSubir
                            ? () => _acionarSubirDeNivel(context, cubit, p)
                            : null,
                        icon: const Icon(Icons.upgrade_rounded, size: 22),
                        label: const Text(
                          'SUBIR DE NÍVEL',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                    if (!podeSubir && p.nivelPersonagem < 20) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Modo Tabletop ativo: acumule ${prog.xpNecessarioProximoNivel} XP ou alterne para Modo Solo para evoluir.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: FichaTokens.textSecondary(context),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),

                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.tonalIcon(
                          key: const Key('btn_adicionar_xp_mais'),
                          onPressed: () => _dialogoXP(context, cubit),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('XP'),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: () =>
                              mostrarModalDescanso(context, cubit, p),
                          icon: const Icon(Icons.hotel_outlined, size: 18),
                          label: const Text('Descansar'),
                        ),
                        ActionChip(
                          label: Text(
                            p.modoTabletopAtivo ? 'Modo: Tabletop' : 'Modo: Solo',
                          ),
                          onPressed: () =>
                              cubit.alternarModoTabletop(!p.modoTabletopAtivo),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // 2. Identidade & Devoção
            Card(
              margin: EdgeInsets.zero,
              color: FichaTokens.card(context),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: FichaTokens.border(context)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Identidade & Devoção',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              color: FichaTokens.textPrimary(context),
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () =>
                              mostrarDialogoIdentidade(context, cubit),
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          label: const Text('Editar'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${p.raca?.nome ?? "Sem raça"} • ${p.origem?.nome ?? "Sem origem"} • ${p.alinhamento} • ${p.idade} anos',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: FichaTokens.textSecondary(context),
                      ),
                    ),
                    if (p.divindade != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Devoto de ${p.divindade!.nome}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: FichaTokens.brandPrimary(context),
                        ),
                      ),
                      if (p.divindade!.obrigacoesERestricoes.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            p.divindade!.obrigacoesERestricoes.join(' '),
                            style: TextStyle(
                              fontSize: 12.5,
                              color: FichaTokens.textSecondary(context),
                              height: 1.35,
                            ),
                          ),
                        ),
                      const SizedBox(height: 10),
                      Container(
                        decoration: BoxDecoration(
                          color: p.punicaoDivinaAtiva
                              ? FichaTokens.brandSurface(context)
                              : FichaTokens.surface(context),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: p.punicaoDivinaAtiva
                                ? FichaTokens.brandPrimary(context)
                                : FichaTokens.border(context),
                          ),
                        ),
                        child: SwitchListTile.adaptive(
                          key: const Key('switch_punicao_divina'),
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 2,
                          ),
                          activeTrackColor: FichaTokens.brandPrimary(context),
                          value: p.punicaoDivinaAtiva,
                          onChanged: (ativar) {
                            if (ativar) {
                              cubit.aplicarPunicaoDivina();
                            } else {
                              cubit.removerPunicaoDivina();
                            }
                          },
                          title: Text(
                            'Punição Divina',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: p.punicaoDivinaAtiva
                                  ? FichaTokens.brandPrimary(context)
                                  : FichaTokens.textPrimary(context),
                            ),
                          ),
                          subtitle: Text(
                            p.punicaoDivinaAtiva
                                ? 'Ativa: seus PM ficam zerados até cumprir penitência.'
                                : 'Ative se descumpriu uma Obrigação & Restrição da sua divindade.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: FichaTokens.textSecondary(context),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // 3. Notas & História
            Card(
              key: const Key('mais_item_notas'),
              margin: EdgeInsets.zero,
              color: FichaTokens.card(context),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: FichaTokens.border(context)),
              ),
              child: ListTile(
                minVerticalPadding: 12,
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: FichaTokens.textPrimary(
                      context,
                    ).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.edit_note_rounded,
                    color: FichaTokens.textPrimary(context),
                    size: 22,
                  ),
                ),
                title: Text(
                  'Notas & História',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: FichaTokens.textPrimary(context),
                  ),
                ),
                subtitle: Text(
                  'Anotações de sessão, aparência e histórico do herói',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: FichaTokens.textSecondary(context),
                  ),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _abrirSubtela(
                  context,
                  titulo: 'Notas & História',
                  tela: const AbaHistoriaView(),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
