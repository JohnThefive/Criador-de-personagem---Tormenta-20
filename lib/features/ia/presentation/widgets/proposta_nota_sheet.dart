import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../application/cubits/agente_cubit.dart';
import '../../domain/entities/contexto_co_mestre.dart';
import '../../domain/entities/proposta_agente.dart';
import 'botao_agente.dart';

/// Bottom sheet do Co-Mestre para rascunhos privados `SomenteMestre` (RF-IA4).
class PropostaNotaSheet extends StatefulWidget {
  final AgenteCubit<RascunhoNarrativoMestre> agenteCubit;
  final void Function(TipoRascunhoNarrativo tipo, String tema) onGerar;
  final void Function(RascunhoNarrativoMestre rascunho) onSalvarPrivado;
  final VoidCallback? onReportar;

  const PropostaNotaSheet({
    super.key,
    required this.agenteCubit,
    required this.onGerar,
    required this.onSalvarPrivado,
    this.onReportar,
  });

  static Future<void> exibir(
    BuildContext context, {
    required AgenteCubit<RascunhoNarrativoMestre> agenteCubit,
    required void Function(TipoRascunhoNarrativo tipo, String tema) onGerar,
    required void Function(RascunhoNarrativoMestre rascunho) onSalvarPrivado,
    VoidCallback? onReportar,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AgenteSheetTokens.fundoSheet,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => PropostaNotaSheet(
        agenteCubit: agenteCubit,
        onGerar: onGerar,
        onSalvarPrivado: onSalvarPrivado,
        onReportar: onReportar,
      ),
    );
  }

  @override
  State<PropostaNotaSheet> createState() => _PropostaNotaSheetState();
}

class _PropostaNotaSheetState extends State<PropostaNotaSheet> {
  TipoRascunhoNarrativo _tipo = TipoRascunhoNarrativo.cena;
  final TextEditingController _temaCtrl = TextEditingController();

  @override
  void dispose() {
    _temaCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final estilo = EstiloAgenteUi.de(TipoAgente.coMestre);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CabecalhoSheetAgente(
                estilo: estilo,
                iconeOverride: Icons.menu_book_rounded,
                titulo: 'Co-Mestre • Rascunho Narrativo',
                subtitulo:
                    'Sempre nasce privado (Somente Mestre) — nunca vai para a LAN',
                onFechar: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 16),
              const Text(
                'Tipo de rascunho',
                style: TextStyle(
                  color: AgenteSheetTokens.textoSecundario,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: TipoRascunhoNarrativo.values.map((t) {
                  return ChipOpcaoAgente(
                    rotulo: t.rotulo,
                    selecionado: _tipo == t,
                    estilo: estilo,
                    onTap: () => setState(() => _tipo = t),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('campo_tema_nota_co_mestre'),
                controller: _temaCtrl,
                maxLength: 140,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: InputDecoration(
                  hintText:
                      'Pedido (ex.: carta misteriosa do vilão ou gancho na taverna)',
                  hintStyle: const TextStyle(
                    color: AgenteSheetTokens.textoHint,
                    fontSize: 12.5,
                  ),
                  counterStyle: const TextStyle(
                    color: AgenteSheetTokens.textoHint,
                    fontSize: 10.5,
                  ),
                  filled: true,
                  fillColor: AgenteSheetTokens.superficieCampo,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: AgenteSheetTokens.bordaSutil,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: estilo.corDestaque.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              BlocBuilder<
                AgenteCubit<RascunhoNarrativoMestre>,
                AgenteState<RascunhoNarrativoMestre>
              >(
                bloc: widget.agenteCubit,
                builder: (context, state) {
                  final carregando =
                      state is AgenteCarregando<RascunhoNarrativoMestre>;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 46,
                        child: FilledButton.icon(
                          key: const Key('btn_consultar_co_mestre_nota'),
                          style: FilledButton.styleFrom(
                            backgroundColor: estilo.corPrimaria,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: carregando
                              ? null
                              : () => widget.onGerar(
                                    _tipo,
                                    _temaCtrl.text.trim(),
                                  ),
                          icon: carregando
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.menu_book_rounded, size: 18),
                          label: Text(
                            carregando
                                ? 'Redigindo rascunho...'
                                : 'Consultar Co-Mestre',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      switch (state) {
                        AgenteOcioso() => const SizedBox.shrink(),
                        AgenteCarregando() => const Padding(
                          padding: EdgeInsets.symmetric(vertical: 14),
                          child: Center(
                            child: Text(
                              'Preparando rascunho privado para sua sessão...',
                              style: TextStyle(
                                color: AgenteSheetTokens.textoSecundario,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                        AgenteErro(:final erro) => BannerEstadoAgente(
                          icone: Icons.error_outline,
                          cor: Colors.redAccent,
                          mensagem: erro.mensagemUsuario,
                          rotuloAcao: erro.tentavelNovamente
                              ? 'Tentar novamente'
                              : null,
                          onAcao: erro.tentavelNovamente
                              ? () => widget.onGerar(
                                    _tipo,
                                    _temaCtrl.text.trim(),
                                  )
                              : null,
                        ),
                        AgenteObsoleta(:final motivo) => BannerEstadoAgente(
                          icone: Icons.update,
                          cor: AgenteSheetTokens.ouroArton,
                          mensagem: motivo,
                          rotuloAcao: 'Gerar novamente',
                          onAcao: () =>
                              widget.onGerar(_tipo, _temaCtrl.text.trim()),
                        ),
                        AgenteComProposta(:final proposta) => _ResultadoNota(
                          proposta: proposta,
                          estilo: estilo,
                          onReportar: widget.onReportar,
                          onSalvar: () {
                            Navigator.of(context).pop();
                            widget.onSalvarPrivado(proposta.conteudo);
                          },
                        ),
                      },
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResultadoNota extends StatelessWidget {
  final PropostaAgente<RascunhoNarrativoMestre> proposta;
  final EstiloAgenteUi estilo;
  final VoidCallback onSalvar;
  final VoidCallback? onReportar;

  const _ResultadoNota({
    required this.proposta,
    required this.estilo,
    required this.onSalvar,
    this.onReportar,
  });

  @override
  Widget build(BuildContext context) {
    final r = proposta.conteudo;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AgenteSheetTokens.superficieCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: estilo.corDestaque.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (proposta.exigeRotuloIa)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AgenteSheetTokens.ouroArton.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AgenteSheetTokens.ouroArton.withValues(alpha: 0.45),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.auto_awesome,
                        size: 12,
                        color: AgenteSheetTokens.ouroArton,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Gerado por IA',
                        style: TextStyle(
                          color: AgenteSheetTokens.ouroArton,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: Colors.redAccent.withValues(alpha: 0.45),
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.lock_outline, size: 12, color: Colors.redAccent),
                    SizedBox(width: 4),
                    Text(
                      'Somente Mestre',
                      style: TextStyle(
                        color: Colors.redAccent,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              if (onReportar != null)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: AgenteSheetTokens.textoSecundario,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: onReportar,
                  icon: const Icon(Icons.flag_outlined, size: 14),
                  label: const Text('Reportar', style: TextStyle(fontSize: 11)),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            r.titulo,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            r.conteudo,
            style: const TextStyle(
              color: AgenteSheetTokens.textoSecundario,
              fontSize: 12.5,
              height: 1.45,
            ),
          ),
          if (r.itensChecklist.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text(
              'Itens sugeridos para a checklist:',
              style: TextStyle(
                color: AgenteSheetTokens.ouroArton,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            for (final it in r.itensChecklist)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  '• $it',
                  style: const TextStyle(
                    color: AgenteSheetTokens.textoSecundario,
                    fontSize: 12,
                  ),
                ),
              ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            height: 46,
            child: FilledButton.icon(
              key: const Key('btn_salvar_nota_privada'),
              style: FilledButton.styleFrom(
                backgroundColor: AgenteSheetTokens.ouroArton,
                foregroundColor: const Color(0xFF1C1618),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: onSalvar,
              icon: const Icon(Icons.save_outlined, size: 18),
              label: const Text(
                'Salvar nas Notas Privadas',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
