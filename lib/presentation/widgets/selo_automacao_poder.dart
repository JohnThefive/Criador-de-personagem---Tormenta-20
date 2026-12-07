import 'package:flutter/material.dart';

import '../../domain/services/powers_service/classificador_automacao_poder.dart';

/// Selo visual + micro-legenda indicando se o poder é aplicado automaticamente,
/// ativável por botão na ficha/ataque ou gerenciado manualmente pelo jogador.
class SeloAutomacaoPoder extends StatelessWidget {
  final StatusAutomacaoPoder status;
  final bool temaEscuro;
  final bool mostrarResumoInline;

  const SeloAutomacaoPoder({
    super.key,
    required this.status,
    this.temaEscuro = false,
    this.mostrarResumoInline = true,
  });

  @override
  Widget build(BuildContext context) {
    final (:icone, :fundo, :borda, :texto, :legenda) = _cores(
      status,
      temaEscuro,
    );

    return Tooltip(
      message: status.explicacaoCurta,
      child: Semantics(
        button: true,
        label: '${status.rotulo}: ${status.explicacaoCurta}',
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: () {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  duration: const Duration(seconds: 3),
                  content: Text('${status.rotulo}: ${status.explicacaoCurta}'),
                ),
              );
          },
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: fundo,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: borda),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icone, size: 12, color: texto),
                    const SizedBox(width: 4),
                    Text(
                      status.rotulo,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: texto,
                      ),
                    ),
                  ],
                ),
              ),
              if (mostrarResumoInline)
                Text(
                  status.resumoInline,
                  style: TextStyle(
                    fontSize: 11,
                    color: legenda,
                    fontWeight: FontWeight.w500,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static ({
    IconData icone,
    Color fundo,
    Color borda,
    Color texto,
    Color legenda,
  })
  _cores(StatusAutomacaoPoder status, bool escuro) {
    final corLegenda = escuro
        ? const Color(0xFF94A3B8)
        : const Color(0xFF64748B);
    return switch (status) {
      StatusAutomacaoPoder.automatico => (
        icone: Icons.check_circle_outline_rounded,
        fundo: escuro
            ? Colors.greenAccent.withValues(alpha: 0.14)
            : const Color(0xFFDCFCE7),
        borda: escuro
            ? Colors.greenAccent.withValues(alpha: 0.45)
            : const Color(0xFF86EFAC),
        texto: escuro ? Colors.greenAccent.shade200 : const Color(0xFF166534),
        legenda: corLegenda,
      ),
      StatusAutomacaoPoder.ativavel => (
        icone: Icons.touch_app_rounded,
        fundo: escuro
            ? const Color(0xFF38BDF8).withValues(alpha: 0.14)
            : const Color(0xFFE0F2FE),
        borda: escuro
            ? const Color(0xFF38BDF8).withValues(alpha: 0.45)
            : const Color(0xFF7DD3FC),
        texto: escuro ? const Color(0xFF7DD3FC) : const Color(0xFF075985),
        legenda: corLegenda,
      ),
      StatusAutomacaoPoder.manual => (
        icone: Icons.edit_note_rounded,
        fundo: escuro
            ? Colors.amber.withValues(alpha: 0.14)
            : const Color(0xFFFEF3C7),
        borda: escuro
            ? Colors.amber.withValues(alpha: 0.45)
            : const Color(0xFFFCD34D),
        texto: escuro ? Colors.amber.shade200 : const Color(0xFF92400E),
        legenda: corLegenda,
      ),
    };
  }
}
