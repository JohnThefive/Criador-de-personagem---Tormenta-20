import 'package:flutter/material.dart';

import '../../../../domain/entities/personagem/personagem.dart';
import '../../../controllers/ficha_controller/ficha_cubit.dart';
import '../../../widgets/app_safe_scaffold.dart';
import 'ficha_tokens.dart';

/// Diálogo com ciclo de vida seguro para entrada de texto
class CampoTextoDialog extends StatefulWidget {
  final String titulo;
  final String valorInicial;
  final String? label;
  final String? hint;
  final TextInputType keyboardType;
  final String textoBotaoConfirmar;
  final Color corBotaoConfirmar;

  const CampoTextoDialog({
    super.key,
    required this.titulo,
    this.valorInicial = '',
    this.label,
    this.hint,
    this.keyboardType = TextInputType.text,
    this.textoBotaoConfirmar = 'SALVAR',
    this.corBotaoConfirmar = const Color(0xFFD32F2F),
  });

  @override
  State<CampoTextoDialog> createState() => _CampoTextoDialogState();
}

class _CampoTextoDialogState extends State<CampoTextoDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.valorInicial);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _confirmar() {
    final texto = _controller.text.trim();
    Navigator.of(context).pop(texto.isNotEmpty ? texto : null);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.titulo),
      content: TextField(
        controller: _controller,
        keyboardType: widget.keyboardType,
        autofocus: true,
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: widget.hint,
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (_) => _confirmar(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('CANCELAR'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: widget.corBotaoConfirmar,
          ),
          onPressed: _confirmar,
          child: Text(
            widget.textoBotaoConfirmar,
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ],
    );
  }
}

/// Diálogo com ciclo de vida seguro para ajuste de recursos (PV / PM)
class AjusteRecursoDialog extends StatefulWidget {
  final String titulo;
  final String labelRecurso;
  final int valorAtual;
  final int valorTotal;
  final String labelReducao;
  final Color corReducao;
  final String labelAumento;
  final Color corAumento;
  final int? bonusMaximoAtual;
  final VoidCallback? onEditarBonusMaximo;

  const AjusteRecursoDialog({
    super.key,
    required this.titulo,
    required this.labelRecurso,
    required this.valorAtual,
    required this.valorTotal,
    required this.labelReducao,
    required this.corReducao,
    required this.labelAumento,
    required this.corAumento,
    this.bonusMaximoAtual,
    this.onEditarBonusMaximo,
  });

  @override
  State<AjusteRecursoDialog> createState() => _AjusteRecursoDialogState();
}

class _AjusteRecursoDialogState extends State<AjusteRecursoDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _aplicar(bool ehAumento) {
    final valor = int.tryParse(_controller.text) ?? 0;
    if (valor <= 0) {
      Navigator.of(context).pop(null);
      return;
    }
    Navigator.of(context).pop(ehAumento ? valor : -valor);
  }

  @override
  Widget build(BuildContext context) {
    final bonusMax = widget.bonusMaximoAtual ?? 0;
    return AlertDialog(
      title: Text(widget.titulo),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${widget.labelRecurso}: ${widget.valorAtual} / ${widget.valorTotal}',
          ),
          if (widget.onEditarBonusMaximo != null) ...[
            const SizedBox(height: 6),
            TextButton.icon(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () {
                Navigator.of(context).pop(null);
                widget.onEditarBonusMaximo!();
              },
              icon: const Icon(Icons.tune_rounded, size: 16),
              label: Text(
                bonusMax == 0
                    ? 'Ajustar Bônus no Máximo (Outros)'
                    : 'Bônus no Máximo: ${bonusMax > 0 ? '+$bonusMax' : '$bonusMax'} (editar)',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            keyboardType: TextInputType.number,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Quantidade',
              hintText: 'Ex: 5',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _aplicar(true),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('CANCELAR'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: widget.corReducao),
          onPressed: () => _aplicar(false),
          child: Text(
            widget.labelReducao,
            style: const TextStyle(color: Colors.white),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: widget.corAumento),
          onPressed: () => _aplicar(true),
          child: Text(
            widget.labelAumento,
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ],
    );
  }
}

/// Modal compartilhado de Descanso & Recuperação (Ruim, Normal, Confortável, Luxuoso, 100%).
Future<void> mostrarModalDescanso(
  BuildContext context,
  FichaCubit cubit,
  Personagem p,
) async {
  final niv = p.nivelPersonagem > 0 ? p.nivelPersonagem : 1;
  final recRuim = (niv / 2).floor().clamp(1, 99);

  void aplicar(BuildContext ctx, int rec, String rotulo) {
    cubit.curarPV(rec);
    cubit.recuperarPM(rec);
    Navigator.pop(ctx);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text('Descanso $rotulo: +$rec PV e +$rec PM recuperados.'),
        ),
      );
  }

  Widget opcao(
    BuildContext ctx, {
    required IconData icone,
    required Color cor,
    required String titulo,
    required String subtitulo,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: FichaTokens.surface(ctx),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: FichaTokens.border(ctx)),
      ),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        leading: CircleAvatar(
          backgroundColor: cor.withValues(alpha: 0.14),
          child: Icon(icone, color: cor, size: 20),
        ),
        title: Text(
          titulo,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 14.5,
            color: FichaTokens.textPrimary(ctx),
          ),
        ),
        subtitle: Text(
          subtitulo,
          style: TextStyle(
            fontSize: 12.5,
            color: FichaTokens.textSecondary(ctx),
          ),
        ),
        trailing: Icon(
          Icons.chevron_right_rounded,
          color: FichaTokens.textSecondary(ctx),
        ),
        onTap: onTap,
      ),
    );
  }

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: FichaTokens.card(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => AppBottomSheetContainer(
      scrollable: true,
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.nightlight_round,
                color: FichaTokens.mana(ctx),
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Descanso & Recuperação',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: FichaTokens.textPrimary(ctx),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Escolha a condição do descanso (Nível $niv) para recuperar PV e PM:',
            style: TextStyle(
              fontSize: 13,
              color: FichaTokens.textSecondary(ctx),
            ),
          ),
          const SizedBox(height: 14),
          opcao(
            ctx,
            icone: Icons.terrain_rounded,
            cor: const Color(0xFFB45309),
            titulo: 'Ruim (½ Nível)',
            subtitulo: '+$recRuim PV e +$recRuim PM • Ao relento ou desconfortável',
            onTap: () => aplicar(ctx, recRuim, 'Ruim'),
          ),
          opcao(
            ctx,
            icone: Icons.bed_rounded,
            cor: const Color(0xFF1D4ED8),
            titulo: 'Normal (Nível)',
            subtitulo: '+$niv PV e +$niv PM • Estalagem simples ou acampamento',
            onTap: () => aplicar(ctx, niv, 'Normal'),
          ),
          opcao(
            ctx,
            icone: Icons.hotel_rounded,
            cor: const Color(0xFF047857),
            titulo: 'Confortável (2× Nível)',
            subtitulo: '+${niv * 2} PV e +${niv * 2} PM • Boa pousada ou quarto privado',
            onTap: () => aplicar(ctx, niv * 2, 'Confortável'),
          ),
          opcao(
            ctx,
            icone: Icons.king_bed_rounded,
            cor: const Color(0xFF7E22CE),
            titulo: 'Luxuoso (3× Nível)',
            subtitulo: '+${niv * 3} PV e +${niv * 3} PM • Estadia nobre ou banquete',
            onTap: () => aplicar(ctx, niv * 3, 'Luxuoso'),
          ),
          const SizedBox(height: 6),
          FilledButton.tonalIcon(
            onPressed: () {
              cubit.atualizarPersonagem(p.restaurarRecursos());
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context)
                ..clearSnackBars()
                ..showSnackBar(
                  const SnackBar(
                    content: Text('PV e PM restaurados para 100%.'),
                  ),
                );
            },
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Restaurar 100% PV e PM'),
          ),
        ],
      ),
    ),
  );
}
