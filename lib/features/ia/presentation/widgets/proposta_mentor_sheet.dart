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
      backgroundColor: const Color(0xFF161622),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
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
                          'Pedir ao Sábio',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Sugestões dentro dos poderes legais do seu nível',
                          style: TextStyle(color: Colors.white60, fontSize: 12),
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
                children: _objetivosRapidos.map((obj) {
                  final ativo = _chipSelecionado == obj && _campoObjetivo.text.trim().isEmpty;
                  return ChoiceChip(
                    label: Text(obj, style: const TextStyle(fontSize: 12)),
                    selected: ativo,
                    selectedColor: estilo.corPrimaria.withValues(alpha: 0.35),
                    backgroundColor: const Color(0xFF222234),
                    labelStyle: TextStyle(
                      color: ativo ? Colors.amber.shade200 : Colors.white70,
                    ),
                    onSelected: (_) => setState(() {
                      _chipSelecionado = obj;
                      _campoObjetivo.clear();
                    }),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('campo_objetivo_sabio'),
                controller: _campoObjetivo,
                maxLength: 140,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Ou descreva seu foco (ex.: maximizar Bola de Fogo)',
                  hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                  counterStyle: const TextStyle(color: Colors.white38, fontSize: 10),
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
              BlocBuilder<AgenteCubit<SugestaoBuildLevelUp>, AgenteState<SugestaoBuildLevelUp>>(
                bloc: widget.agenteCubit,
                builder: (context, state) {
                  final carregando = state is AgenteCarregando<SugestaoBuildLevelUp>;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 44,
                        child: FilledButton.icon(
                          key: const Key('btn_consultar_sabio'),
                          style: FilledButton.styleFrom(
                            backgroundColor: estilo.corPrimaria,
                            foregroundColor: Colors.white,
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
                              : Icon(estilo.icone, size: 18),
                          label: Text(
                            carregando ? 'Consultando o Sábio...' : 'Consultar Sábio',
                            style: const TextStyle(fontWeight: FontWeight.bold),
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
                              style: TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                          ),
                        ),
                        AgenteErro(:final erro) => _BannerMentor(
                          icone: Icons.error_outline,
                          cor: Colors.redAccent,
                          mensagem: erro.mensagemUsuario,
                          rotuloAcao: erro.tentavelNovamente ? 'Tentar novamente' : null,
                          onAcao: erro.tentavelNovamente
                              ? () => widget.onGerar(_objetivoAtual)
                              : null,
                        ),
                        AgenteObsoleta(:final motivo) => _BannerMentor(
                          icone: Icons.update,
                          cor: Colors.amber,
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
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.amber.withValues(alpha: 0.5)),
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
            const Spacer(),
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
        for (final aviso in proposta.avisos) ...[
          const SizedBox(height: 6),
          Text(
            aviso.mensagem,
            style: const TextStyle(color: Colors.amberAccent, fontSize: 11),
          ),
        ],
        const SizedBox(height: 8),
        for (int i = 0; i < proposta.conteudo.escolhas.length; i++) ...[
          _CardSugestaoMentor(
            indice: i,
            escolha: proposta.conteudo.escolhas[i],
            onAplicar: () => onAplicar(proposta.conteudo.escolhas[i]),
          ),
          const SizedBox(height: 8),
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
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF202032),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: destaque ? Colors.amber.withValues(alpha: 0.7) : Colors.white12,
          width: destaque ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: destaque
                      ? Colors.amber.withValues(alpha: 0.2)
                      : Colors.white10,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  destaque ? '#1 Recomendado' : '#${indice + 1}',
                  style: TextStyle(
                    color: destaque ? Colors.amber : Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  escolha.nome,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            escolha.motivo,
            style: const TextStyle(color: Colors.white70, fontSize: 12.5),
          ),
          if (escolha.sinergia != null) ...[
            const SizedBox(height: 4),
            Text(
              'Sinergia: ${escolha.sinergia}',
              style: const TextStyle(
                color: Colors.lightBlueAccent,
                fontSize: 11.5,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              height: 44,
              child: FilledButton.icon(
                key: Key('btn_aplicar_sabio_${escolha.poderKey}'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.amber.shade700,
                  foregroundColor: Colors.black,
                ),
                onPressed: onAplicar,
                icon: const Icon(Icons.check, size: 16),
                label: const Text(
                  'Aplicar',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BannerMentor extends StatelessWidget {
  final IconData icone;
  final Color cor;
  final String mensagem;
  final String? rotuloAcao;
  final VoidCallback? onAcao;

  const _BannerMentor({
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
            const SizedBox(height: 8),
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
