import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../application/cubits/agente_cubit.dart';
import '../../domain/entities/contexto_mentor.dart';
import '../../domain/entities/proposta_agente.dart';
import 'botao_agente.dart';

/// Bottom sheet do Mentor do Jogador ("Pedir ao Sábio", RF-IA1).
class PropostaMentorSheet extends StatefulWidget {
  final AgenteCubit<SugestaoBuildLevelUp> agenteCubit;
  final void Function(String objetivo) onGerar;
  final void Function(SugestaoPoderMentor escolha) onAplicarEscolha;
  final VoidCallback? onReportar;

  const PropostaMentorSheet({
    super.key,
    required this.agenteCubit,
    required this.onGerar,
    required this.onAplicarEscolha,
    this.onReportar,
  });

  static Future<void> exibir(
    BuildContext context, {
    required AgenteCubit<SugestaoBuildLevelUp> agenteCubit,
    required void Function(String objetivo) onGerar,
    required void Function(SugestaoPoderMentor escolha) onAplicarEscolha,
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
      builder: (_) => PropostaMentorSheet(
        agenteCubit: agenteCubit,
        onGerar: onGerar,
        onAplicarEscolha: onAplicarEscolha,
        onReportar: onReportar,
      ),
    );
  }

  @override
  State<PropostaMentorSheet> createState() => _PropostaMentorSheetState();
}

class _PropostaMentorSheetState extends State<PropostaMentorSheet> {
  static const List<String> _objetivosRapidos = [
    'Dano corpo a corpo',
    'Dano à distância',
    'Magia / Dano arcano',
    'Tanque / Defesa',
    'Suporte / Cura',
    'Perícias / Utilidade',
  ];

  String _chipSelecionado = _objetivosRapidos.first;
  final TextEditingController _campoObjetivo = TextEditingController();

  @override
  void dispose() {
    _campoObjetivo.dispose();
    super.dispose();
  }

  String get _objetivoAtual {
    final texto = _campoObjetivo.text.trim();
    return texto.isNotEmpty ? texto : _chipSelecionado;
  }

  @override
  Widget build(BuildContext context) {
    final estilo = EstiloAgenteUi.de(TipoAgente.mentor);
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
                titulo: 'Pedir ao Sábio',
                subtitulo: 'Sugestões dentro dos poderes legais do seu nível',
                onFechar: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 16),
              const Text(
                'Foco da build',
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
                children: _objetivosRapidos.map((obj) {
                  final ativo =
                      _chipSelecionado == obj &&
                      _campoObjetivo.text.trim().isEmpty;
                  return ChipOpcaoAgente(
                    rotulo: obj,
                    selecionado: ativo,
                    estilo: estilo,
                    onTap: () => setState(() {
                      _chipSelecionado = obj;
                      _campoObjetivo.clear();
                    }),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('campo_objetivo_sabio'),
                controller: _campoObjetivo,
                maxLength: 140,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: InputDecoration(
                  hintText:
                      'Ou descreva seu foco (ex.: maximizar Bola de Fogo)',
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
                AgenteCubit<SugestaoBuildLevelUp>,
                AgenteState<SugestaoBuildLevelUp>
              >(
                bloc: widget.agenteCubit,
                builder: (context, state) {
                  final carregando =
                      state is AgenteCarregando<SugestaoBuildLevelUp>;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 46,
                        child: FilledButton.icon(
                          key: const Key('btn_consultar_sabio'),
                          style: FilledButton.styleFrom(
                            backgroundColor: estilo.corPrimaria,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: carregando
                              ? null
                              : () => widget.onGerar(_objetivoAtual),
                          icon: carregando
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : IconeAgente(
                                  estilo: estilo,
                                  tamanho: 18,
                                  cor: estilo.corDestaque,
                                ),
                          label: Text(
                            carregando
                                ? 'Consultando o Sábio...'
                                : 'Consultar Sábio',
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
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Center(
                            child: Text(
                              'Analisando poderes legais e sinergias de Tormenta20...',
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
                              ? () => widget.onGerar(_objetivoAtual)
                              : null,
                        ),
                        AgenteObsoleta(:final motivo) => BannerEstadoAgente(
                          icone: Icons.update,
                          cor: AgenteSheetTokens.ouroArton,
                          mensagem: motivo,
                          rotuloAcao: 'Gerar novamente',
                          onAcao: () => widget.onGerar(_objetivoAtual),
                        ),
                        AgenteComProposta(:final proposta) => _ResultadosMentor(
                          proposta: proposta,
                          onAplicar: (escolha) {
                            Navigator.of(context).pop();
                            widget.onAplicarEscolha(escolha);
                          },
                          onReportar: widget.onReportar,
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

class _ResultadosMentor extends StatelessWidget {
  final PropostaAgente<SugestaoBuildLevelUp> proposta;
  final void Function(SugestaoPoderMentor escolha) onAplicar;
  final VoidCallback? onReportar;

  const _ResultadosMentor({
    required this.proposta,
    required this.onAplicar,
    this.onReportar,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (proposta.exigeRotuloIa)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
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
            const Spacer(),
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
        for (final aviso in proposta.avisos) ...[
          const SizedBox(height: 6),
          Text(
            aviso.mensagem,
            style: const TextStyle(color: Colors.amberAccent, fontSize: 11.5),
          ),
        ],
        const SizedBox(height: 10),
        for (int i = 0; i < proposta.conteudo.escolhas.length; i++) ...[
          _CardSugestaoMentor(
            indice: i,
            escolha: proposta.conteudo.escolhas[i],
            onAplicar: () => onAplicar(proposta.conteudo.escolhas[i]),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _CardSugestaoMentor extends StatelessWidget {
  final int indice;
  final SugestaoPoderMentor escolha;
  final VoidCallback onAplicar;

  const _CardSugestaoMentor({
    required this.indice,
    required this.escolha,
    required this.onAplicar,
  });

  @override
  Widget build(BuildContext context) {
    final destaque = indice == 0;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AgenteSheetTokens.superficieCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: destaque
              ? AgenteSheetTokens.ouroArton.withValues(alpha: 0.65)
              : AgenteSheetTokens.bordaSutil,
          width: destaque ? 1.3 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: destaque
                      ? AgenteSheetTokens.ouroArton.withValues(alpha: 0.18)
                      : Colors.white10,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  destaque ? '#1 Recomendado' : '#${indice + 1}',
                  style: TextStyle(
                    color: destaque
                        ? AgenteSheetTokens.ouroArton
                        : AgenteSheetTokens.textoSecundario,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  escolha.nome,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            escolha.motivo,
            style: const TextStyle(
              color: AgenteSheetTokens.textoSecundario,
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
          if (escolha.sinergia != null) ...[
            const SizedBox(height: 6),
            Text(
              'Sinergia: ${escolha.sinergia}',
              style: const TextStyle(
                color: Color(0xFF7DD3FC),
                fontSize: 11.5,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              height: 44,
              child: FilledButton.icon(
                key: Key('btn_aplicar_sabio_${escolha.poderKey}'),
                style: FilledButton.styleFrom(
                  backgroundColor: destaque
                      ? AgenteSheetTokens.ouroArton
                      : AgenteSheetTokens.superficieCampo,
                  foregroundColor: destaque ? const Color(0xFF1C1618) : Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: onAplicar,
                icon: const Icon(Icons.check_rounded, size: 17),
                label: const Text(
                  'Aplicar',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
