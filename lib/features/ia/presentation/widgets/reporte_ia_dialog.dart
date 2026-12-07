import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/reporte_ia_repository.dart';
import 'botao_agente.dart';

/// Abre o diálogo estruturado de reporte de resposta de IA (registra localmente
/// em `ia_reportes.json` e opcionalmente copia o resumo para envio ao dev).
Future<void> exibirDialogoReporteIa(
  BuildContext context, {
  required String agente,
  required String resumoProposta,
  ReporteIaRepository? repository,
}) async {
  final repo = repository ?? ReporteIaRepository();
  final resultado =
      await showDialog<({bool registrado, bool copiado, bool naNuvem})>(
        context: context,
        builder: (ctx) => _DialogoReporteIa(
          agente: agente,
          resumoProposta: resumoProposta,
          repository: repo,
        ),
      );
  if (resultado == null || !resultado.registrado || !context.mounted) return;
  final texto = resultado.copiado
      ? (resultado.naNuvem
            ? 'Reporte enviado para o Firebase e copiado!'
            : 'Reporte salvo localmente e copiado!')
      : (resultado.naNuvem
            ? 'Reporte enviado para o Firebase! Obrigado pelo feedback.'
            : 'Reporte salvo localmente (sem conexão no momento).');
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    SnackBar(content: Text(texto)),
  );
}

class _DialogoReporteIa extends StatefulWidget {
  final String agente;
  final String resumoProposta;
  final ReporteIaRepository repository;

  const _DialogoReporteIa({
    required this.agente,
    required this.resumoProposta,
    required this.repository,
  });

  @override
  State<_DialogoReporteIa> createState() => _DialogoReporteIaState();
}

class _DialogoReporteIaState extends State<_DialogoReporteIa> {
  MotivoReporteIa _motivo = MotivoReporteIa.regraIncorreta;
  final TextEditingController _comentarioCtrl = TextEditingController();
  bool _salvando = false;

  @override
  void dispose() {
    _comentarioCtrl.dispose();
    super.dispose();
  }

  Future<void> _enviar({required bool copiar}) async {
    setState(() => _salvando = true);
    final reporte = await widget.repository.registrar(
      agente: widget.agente,
      motivo: _motivo,
      comentario: _comentarioCtrl.text,
      resumoProposta: widget.resumoProposta,
    );
    if (copiar) {
      await Clipboard.setData(ClipboardData(text: reporte.formatarParaEnvio()));
    }
    if (mounted) {
      Navigator.of(context).pop((
        registrado: true,
        copiado: copiar,
        naNuvem: reporte.sincronizadoNuvem,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AgenteSheetTokens.fundoSheet,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AgenteSheetTokens.bordaSutil),
      ),
      title: const Row(
        children: [
          Icon(
            Icons.flag_outlined,
            color: AgenteSheetTokens.ouroArton,
            size: 20,
          ),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Reportar resposta da IA',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Agente: ${widget.agente}',
              style: const TextStyle(
                color: AgenteSheetTokens.textoSecundario,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: MotivoReporteIa.values.map((m) {
                final ativo = _motivo == m;
                return ChoiceChip(
                  label: Text(m.rotulo, style: const TextStyle(fontSize: 11.5)),
                  selected: ativo,
                  selectedColor: const Color(0xFFB3121F).withValues(alpha: 0.3),
                  backgroundColor: AgenteSheetTokens.superficieCampo,
                  side: BorderSide(
                    color: ativo
                        ? AgenteSheetTokens.ouroArton
                        : AgenteSheetTokens.bordaSutil,
                  ),
                  labelStyle: TextStyle(
                    color: ativo
                        ? Colors.white
                        : AgenteSheetTokens.textoSecundario,
                    fontWeight: ativo ? FontWeight.w700 : FontWeight.w500,
                  ),
                  onSelected: (_) => setState(() => _motivo = m),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('campo_comentario_reporte_ia'),
              controller: _comentarioCtrl,
              maxLength: 240,
              maxLines: 2,
              minLines: 1,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Detalhe opcional (ex.: qual regra ou poder falhou)',
                hintStyle: const TextStyle(
                  color: AgenteSheetTokens.textoHint,
                  fontSize: 12,
                ),
                counterStyle: const TextStyle(
                  color: AgenteSheetTokens.textoHint,
                  fontSize: 10,
                ),
                filled: true,
                fillColor: AgenteSheetTokens.superficieCampo,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(
                    color: AgenteSheetTokens.bordaSutil,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _salvando ? null : () => Navigator.of(context).pop(),
          child: const Text(
            'Cancelar',
            style: TextStyle(color: AgenteSheetTokens.textoSecundario),
          ),
        ),
        OutlinedButton(
          key: const Key('btn_registrar_reporte_ia'),
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            side: const BorderSide(color: AgenteSheetTokens.bordaSutil),
          ),
          onPressed: _salvando ? null : () => _enviar(copiar: false),
          child: const Text('Registrar'),
        ),
        FilledButton.icon(
          key: const Key('btn_copiar_reporte_ia'),
          style: FilledButton.styleFrom(
            backgroundColor: AgenteSheetTokens.ouroArton,
            foregroundColor: const Color(0xFF1C1618),
          ),
          onPressed: _salvando ? null : () => _enviar(copiar: true),
          icon: const Icon(Icons.copy_rounded, size: 15),
          label: const Text(
            'Salvar e copiar',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}
