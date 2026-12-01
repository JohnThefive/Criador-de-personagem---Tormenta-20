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
      backgroundColor: const Color(0xFF161622),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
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
        padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [estilo.corPrimaria, estilo.corSecundaria],
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(estilo.icone, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Co-Mestre • Rascunho Narrativo',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Sempre nasce privado (Somente Mestre) — nunca vai para a LAN',
                          style: TextStyle(color: Colors.white60, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fechar',
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: TipoRascunhoNarrativo.values.map((t) {
                  final ativo = _tipo == t;
                  return ChoiceChip(
                    label: Text(t.rotulo, style: const TextStyle(fontSize: 12)),
                    selected: ativo,
                    selectedColor: estilo.corPrimaria.withValues(alpha: 0.45),
                    backgroundColor: const Color(0xFF222234),
                    labelStyle: TextStyle(
                      color: ativo ? Colors.amber.shade200 : Colors.white70,
                    ),
                    onSelected: (_) => setState(() => _tipo = t),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('campo_tema_nota_co_mestre'),
                controller: _temaCtrl,
                maxLength: 140,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: InputDecoration(
                  hintText:
                      'Pedido (ex.: carta misteriosa do vilão ou gancho na taverna)',
                  hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                  counterStyle: const TextStyle(
                    color: Colors.white38,
                    fontSize: 10,
                  ),
                  filled: true,
                  fillColor: const Color(0xFF222234),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 6),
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
                        height: 44,
                        child: FilledButton.icon(
                          key: const Key('btn_consultar_co_mestre_nota'),
                          style: FilledButton.styleFrom(
                            backgroundColor: estilo.corPrimaria,
                            foregroundColor: Colors.white,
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
                              : Icon(estilo.icone, size: 18),
                          label: Text(
                            carregando
                                ? 'Redigindo rascunho...'
                                : 'Consultar Co-Mestre',
                            style: const TextStyle(fontWeight: FontWeight.bold),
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
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                        AgenteErro(:final erro) => _BannerNota(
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
                        AgenteObsoleta(:final motivo) => _BannerNota(
                          icone: Icons.update,
                          cor: Colors.amber,
                          mensagem: motivo,
                          rotuloAcao: 'Gerar novamente',
                          onAcao: () =>
                              widget.onGerar(_tipo, _temaCtrl.text.trim()),
                        ),
                        AgenteComProposta(:final proposta) => _ResultadoNota(
                          proposta: proposta,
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
  final VoidCallback onSalvar;
  final VoidCallback? onReportar;

  const _ResultadoNota({
    required this.proposta,
    required this.onSalvar,
    this.onReportar,
  });

  @override
  Widget build(BuildContext context) {
    final r = proposta.conteudo;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF202032),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.purpleAccent.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (proposta.exigeRotuloIa)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.amber.withValues(alpha: 0.5),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.auto_awesome, size: 12, color: Colors.amber),
                      SizedBox(width: 4),
                      Text(
                        'Gerado por IA',
                        style: TextStyle(
                          color: Colors.amber,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.redAccent.withValues(alpha: 0.5),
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
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              if (onReportar != null)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white54,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: onReportar,
                  icon: const Icon(Icons.flag_outlined, size: 14),
                  label: const Text('Reportar', style: TextStyle(fontSize: 11)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            r.titulo,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            r.conteudo,
            style: const TextStyle(color: Colors.white70, fontSize: 12.5),
          ),
          if (r.itensChecklist.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text(
              'Itens sugeridos para a checklist:',
              style: TextStyle(
                color: Colors.amber,
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            for (final it in r.itensChecklist)
              Text(
                '• $it',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            height: 44,
            child: FilledButton.icon(
              key: const Key('btn_salvar_nota_privada'),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.amber.shade700,
                foregroundColor: Colors.black,
              ),
              onPressed: onSalvar,
              icon: const Icon(Icons.save_outlined, size: 18),
              label: const Text(
                'Salvar nas Notas Privadas',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BannerNota extends StatelessWidget {
  final IconData icone;
  final Color cor;
  final String mensagem;
  final String? rotuloAcao;
  final VoidCallback? onAcao;

  const _BannerNota({
    required this.icone,
    required this.cor,
    required this.mensagem,
    this.rotuloAcao,
    this.onAcao,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cor.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icone, color: cor, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  mensagem,
                  style: const TextStyle(color: Colors.white, fontSize: 12.5),
                ),
              ),
            ],
          ),
          if (rotuloAcao != null && onAcao != null) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: onAcao, child: Text(rotuloAcao!)),
            ),
          ],
        ],
      ),
    );
  }
}
