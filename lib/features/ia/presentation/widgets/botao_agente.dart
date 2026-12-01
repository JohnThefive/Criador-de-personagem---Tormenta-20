import 'package:flutter/material.dart';
import '../../domain/entities/proposta_agente.dart';

/// Identidade visual unificada para os 3 agentes do app (Tático, Mentor e Co-Mestre).
class EstiloAgenteUi {
  final IconData icone;
  final Color corPrimaria;
  final Color corSecundaria;
  final String rotuloPadrao;

  const EstiloAgenteUi({
    required this.icone,
    required this.corPrimaria,
    required this.corSecundaria,
    required this.rotuloPadrao,
  });

  static EstiloAgenteUi de(TipoAgente agente) => switch (agente) {
    TipoAgente.tatico => const EstiloAgenteUi(
      icone: Icons.psychology_alt_rounded,
      corPrimaria: Color(0xFF0284C7),
      corSecundaria: Color(0xFF4F46E5),
      rotuloPadrao: 'Dica Tática',
    ),
    TipoAgente.mentor => const EstiloAgenteUi(
      icone: Icons.auto_awesome_rounded,
      corPrimaria: Color(0xFFB3121F),
      corSecundaria: Color(0xFFD97706),
      rotuloPadrao: 'Pedir ao Sábio',
    ),
    TipoAgente.coMestre => const EstiloAgenteUi(
      icone: Icons.menu_book_rounded,
      corPrimaria: Color(0xFF6D28D9),
      corSecundaria: Color(0xFF9333EA),
      rotuloPadrao: 'Co-Mestre',
    ),
  };
}

/// Botão padrão reutilizável para acionar qualquer agente sob demanda (Invariante I1).
///
/// Garante alvo de toque >= 44px, semântica acessível, micro-interação de toque
/// e motivo visível quando desabilitado (Decisão D6).
class BotaoAgente extends StatefulWidget {
  final TipoAgente agente;
  final String? rotulo;
  final VoidCallback? onPressed;
  final bool carregando;
  final String? motivoDesabilitado;
  final bool compacto;

  const BotaoAgente({
    super.key,
    required this.agente,
    this.rotulo,
    required this.onPressed,
    this.carregando = false,
    this.motivoDesabilitado,
    this.compacto = false,
  });

  @override
  State<BotaoAgente> createState() => _BotaoAgenteState();
}

class _BotaoAgenteState extends State<BotaoAgente> {
  bool _pressionado = false;

  @override
  Widget build(BuildContext context) {
    final estilo = EstiloAgenteUi.de(widget.agente);
    final texto = widget.rotulo ?? estilo.rotuloPadrao;
    final habilitado =
        !widget.carregando &&
        widget.onPressed != null &&
        (widget.motivoDesabilitado == null ||
            widget.motivoDesabilitado!.isEmpty);

    final widgetBotao = Semantics(
      button: true,
      enabled: habilitado,
      label: habilitado
          ? '$texto — abrir sugestões do agente'
          : '$texto indisponível: ${widget.motivoDesabilitado ?? ""}',
      child: AnimatedScale(
        scale: _pressionado && habilitado ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(24),
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: habilitado ? widget.onPressed : null,
            onHighlightChanged: (v) {
              if (mounted) setState(() => _pressionado = v);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              constraints: const BoxConstraints(minHeight: 44),
              padding: EdgeInsets.symmetric(
                horizontal: widget.compacto ? 12 : 16,
                vertical: widget.compacto ? 8 : 10,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: habilitado
                    ? LinearGradient(
                        colors: [estilo.corPrimaria, estilo.corSecundaria],
                      )
                    : null,
                color: habilitado ? null : const Color(0xFF334155),
                border: Border.all(
                  color: habilitado
                      ? Colors.white.withValues(alpha: 0.25)
                      : Colors.white12,
                ),
                boxShadow: habilitado
                    ? [
                        BoxShadow(
                          color: estilo.corSecundaria.withValues(alpha: 0.35),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : const [],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.carregando)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  else
                    Icon(
                      estilo.icone,
                      size: widget.compacto ? 17 : 19,
                      color: habilitado ? Colors.white : Colors.white54,
                    ),
                  const SizedBox(width: 6),
                  Text(
                    texto,
                    style: TextStyle(
                      color: habilitado ? Colors.white : Colors.white54,
                      fontSize: widget.compacto ? 12.5 : 13.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (!habilitado &&
        widget.motivoDesabilitado != null &&
        widget.motivoDesabilitado!.isNotEmpty) {
      return Tooltip(
        message: widget.motivoDesabilitado!,
        child: widgetBotao,
      );
    }
    return widgetBotao;
  }
}
