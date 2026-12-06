import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../helpers/deuses_jpeg.dart';
import '../../../controllers/ficha_controller/ficha_cubit.dart';
import '../../../controllers/ficha_controller/ficha_state.dart';
import '../../../controllers/ficha_controller/sessao_jogador_cubit.dart';
import '../../../widgets/app_safe_scaffold.dart';
import 'aba_historia_view.dart';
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

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FichaCubit, FichaState>(
      buildWhen: (prev, curr) => prev.personagem != curr.personagem,
      builder: (context, state) {
        final cubit = context.read<FichaCubit>();
        final p = state.personagem;

        return ListView(
          padding: appListPaddingWithBottomInset(
            context,
            const EdgeInsets.fromLTRB(12, 12, 12, 24),
          ),
          children: [
            // 1. NÍVEL, XP, DESCANSO & MULTICLASSE
            CardEvolucaoNivel(
              personagem: p,
              cubit: cubit,
              keyBotaoSubirNivel: const Key('btn_subir_nivel_mais'),
              keyTextoNivel: const Key('texto_nivel_mais'),
              keyTextoXp: const Key('texto_xp_mais'),
              keyBotaoXp: const Key('btn_adicionar_xp_mais'),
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
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          SimboloDivindade(
                            key: const Key('icone_divindade_mais'),
                            idDivindade: p.divindade!.id,
                            tamanho: 40,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Devoto de ${p.divindade!.nome}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                    color: FichaTokens.brandPrimary(context),
                                  ),
                                ),
                                if (p.divindade!.titulo.isNotEmpty)
                                  Text(
                                    p.divindade!.titulo,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: FichaTokens.textSecondary(context),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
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
