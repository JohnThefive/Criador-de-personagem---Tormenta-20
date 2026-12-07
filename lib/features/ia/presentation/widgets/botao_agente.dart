import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../domain/entities/proposta_agente.dart';

/// Tokens visuais unificados para os bottom sheets dos agentes de IA.
abstract final class AgenteSheetTokens {
  static const Color fundoSheet = Color(0xFF141218);
  static const Color superficieCard = Color(0xFF1D1A24);
  static const Color superficieCampo = Color(0xFF252130);
  static const Color bordaSutil = Color(0x1AFFFFFF);
  static const Color textoSecundario = Color(0xFFB4AEC0);
  static const Color textoHint = Color(0xFF7B748A);
  static const Color ouroArton = Color(0xFFF2C230);
}

/// Identidade visual unificada para os 3 agentes do app (Tático, Mentor e Co-Mestre).
class EstiloAgenteUi {
  final IconData icone;
  final String? iconeAsset;
  final Color corPrimaria;
  final Color corSecundaria;
  final Color corDestaque;
  final String rotuloPadrao;

  const EstiloAgenteUi({
    required this.icone,
    this.iconeAsset,
    required this.corPrimaria,
    required this.corSecundaria,
    required this.corDestaque,
    required this.rotuloPadrao,
  });

  static EstiloAgenteUi de(TipoAgente agente) => switch (agente) {
    TipoAgente.tatico => const EstiloAgenteUi(
      icone: Icons.shield_rounded,
      iconeAsset: 'assets/icons/ia/warlord-helmet.svg',
      corPrimaria: Color(0xFF0369A1),
      corSecundaria: Color(0xFF1E3A8A),
      corDestaque: Color(0xFF38BDF8),
      rotuloPadrao: 'Dica Tática',
    ),
    TipoAgente.mentor => const EstiloAgenteUi(
      icone: Icons.auto_awesome_rounded,
      iconeAsset: 'assets/icons/ia/wisdom.svg',
      corPrimaria: Color(0xFFB3121F),
      corSecundaria: Color(0xFF6E1423),
      corDestaque: Color(0xFFF2C230),
      rotuloPadrao: 'Pedir ao Sábio',
    ),
    TipoAgente.coMestre => const EstiloAgenteUi(
      icone: Icons.groups_rounded,
      iconeAsset: 'assets/icons/ia/dark-squad.svg',
      corPrimaria: Color(0xFF6D28D9),
      corSecundaria: Color(0xFF4C1D95),
      corDestaque: Color(0xFFC4B5FD),
      rotuloPadrao: 'Co-Mestre',
    ),
  };
}

/// Renderiza o símbolo do agente (SVG customizado quando disponível, ou [IconData]).
class IconeAgente extends StatelessWidget {
  final EstiloAgenteUi estilo;
  final double tamanho;
  final Color? cor;
  final IconData? iconeOverride;

  const IconeAgente({
    super.key,
    required this.estilo,
    this.tamanho = 19,
    this.cor,
    this.iconeOverride,
  });

  @override
  Widget build(BuildContext context) {
    final corEfetiva = cor ?? IconTheme.of(context).color ?? Colors.white;
    if (iconeOverride != null || estilo.iconeAsset == null) {
      return Icon(iconeOverride ?? estilo.icone, size: tamanho, color: corEfetiva);
    }
    return SvgPicture.asset(
      estilo.iconeAsset!,
      width: tamanho,
      height: tamanho,
      colorFilter: ColorFilter.mode(corEfetiva, BlendMode.srcIn),
    );
  }
}

/// Botão padrão reutilizável para acionar qualquer agente sob demanda (Invariante I1).
///
/// Garante alvo de toque >= 44px, semântica acessível, micro-interação de toque,
/// suporte a modo somente-ícone e motivo visível quando desabilitado (Decisão D6).
class BotaoAgente extends StatefulWidget {
  final TipoAgente agente;
  final String? rotulo;
  final VoidCallback? onPressed;
  final bool carregando;
  final String? motivoDesabilitado;
  final bool compacto;
  final bool somenteIcone;
  final IconData? iconeOverride;
  final bool estiloClaro;

  const BotaoAgente({
    super.key,
    required this.agente,
    this.rotulo,
    required this.onPressed,
    this.carregando = false,
    this.motivoDesabilitado,
    this.compacto = false,
    this.somenteIcone = false,
    this.iconeOverride,
    this.estiloClaro = false,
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

    final raio = widget.somenteIcone ? 12.0 : 14.0;
    final corConteudo = !habilitado
        ? (widget.estiloClaro ? const Color(0xFF94A3B8) : Colors.white54)
        : (widget.estiloClaro ? estilo.corSecundaria : Colors.white);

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
          borderRadius: BorderRadius.circular(raio),
          child: InkWell(
            borderRadius: BorderRadius.circular(raio),
            onTap: habilitado ? widget.onPressed : null,
            onHighlightChanged: (v) {
              if (mounted) setState(() => _pressionado = v);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              constraints: BoxConstraints(
                minHeight: 44,
                minWidth: widget.somenteIcone ? 44 : 0,
              ),
              padding: widget.somenteIcone
                  ? const EdgeInsets.all(10)
                  : EdgeInsets.symmetric(
                      horizontal: widget.compacto ? 12 : 16,
                      vertical: widget.compacto ? 8 : 10,
                    ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(raio),
                gradient: habilitado && !widget.estiloClaro
                    ? LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [estilo.corPrimaria, estilo.corSecundaria],
                      )
                    : null,
                color: !habilitado
                    ? (widget.estiloClaro
                          ? const Color(0xFFE2E8F0)
                          : const Color(0xFF2B2836))
                    : (widget.estiloClaro
                          ? estilo.corPrimaria.withValues(alpha: 0.09)
                          : null),
                border: Border.all(
                  width: 1.2,
                  color: !habilitado
                      ? (widget.estiloClaro
                            ? const Color(0xFFCBD5E1)
                            : Colors.white12)
                      : (widget.estiloClaro
                            ? estilo.corPrimaria.withValues(alpha: 0.35)
                            : estilo.corDestaque.withValues(alpha: 0.45)),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (widget.carregando)
                    SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: corConteudo,
                      ),
                    )
                  else if (widget.somenteIcone)
                    IconeAgente(
                      estilo: estilo,
                      tamanho: 20,
                      cor: corConteudo,
                      iconeOverride: widget.iconeOverride,
                    )
                  else
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: widget.estiloClaro
                            ? estilo.corPrimaria.withValues(alpha: 0.12)
                            : Colors.black.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: IconeAgente(
                        estilo: estilo,
                        tamanho: widget.compacto ? 16 : 18,
                        cor: habilitado && !widget.estiloClaro
                            ? estilo.corDestaque
                            : corConteudo,
                        iconeOverride: widget.iconeOverride,
                      ),
                    ),
                  if (!widget.somenteIcone) ...[
                    const SizedBox(width: 8),
                    Text(
                      texto,
                      style: TextStyle(
                        color: corConteudo,
                        fontSize: widget.compacto ? 12.5 : 13.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final tooltipMsg =
        !habilitado &&
            widget.motivoDesabilitado != null &&
            widget.motivoDesabilitado!.isNotEmpty
        ? widget.motivoDesabilitado!
        : (widget.somenteIcone ? texto : null);

    if (tooltipMsg != null) {
      return Tooltip(message: tooltipMsg, child: widgetBotao);
    }
    return widgetBotao;
  }
}

/// Cabeçalho padronizado para todos os bottom sheets de agentes (com drag handle).
class CabecalhoSheetAgente extends StatelessWidget {
  final EstiloAgenteUi estilo;
  final String titulo;
  final String subtitulo;
  final Color? corSubtitulo;
  final Widget? rodapeTitulo;
  final IconData? iconeOverride;
  final VoidCallback onFechar;
  final String tooltipFechar;

  const CabecalhoSheetAgente({
    super.key,
    required this.estilo,
    required this.titulo,
    required this.subtitulo,
    this.corSubtitulo,
    this.rodapeTitulo,
    this.iconeOverride,
    required this.onFechar,
    this.tooltipFechar = 'Fechar',
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [estilo.corPrimaria, estilo.corSecundaria],
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: estilo.corDestaque.withValues(alpha: 0.45),
            ),
          ),
          child: Center(
            child: IconeAgente(
              estilo: estilo,
              tamanho: 22,
              cor: Colors.white,
              iconeOverride: iconeOverride,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                titulo,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.1,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitulo,
                style: TextStyle(
                  color: corSubtitulo ?? AgenteSheetTokens.textoSecundario,
                  fontSize: 12,
                  height: 1.3,
                ),
              ),
              if (rodapeTitulo != null) ...[
                const SizedBox(height: 4),
                rodapeTitulo!,
              ],
            ],
          ),
        ),
        IconButton(
          tooltip: tooltipFechar,
          visualDensity: VisualDensity.compact,
          style: IconButton.styleFrom(
            backgroundColor: Colors.white.withValues(alpha: 0.06),
          ),
          icon: const Icon(Icons.close, color: Colors.white70, size: 19),
          onPressed: onFechar,
        ),
      ],
    );
  }
}

/// Chip de seleção tátil de alto contraste para os sheets de agentes.
class ChipOpcaoAgente extends StatelessWidget {
  final String rotulo;
  final bool selecionado;
  final EstiloAgenteUi estilo;
  final VoidCallback onTap;

  const ChipOpcaoAgente({
    super.key,
    required this.rotulo,
    required this.selecionado,
    required this.estilo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: selecionado
                ? estilo.corPrimaria.withValues(alpha: 0.24)
                : AgenteSheetTokens.superficieCampo,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selecionado
                  ? estilo.corDestaque.withValues(alpha: 0.85)
                  : AgenteSheetTokens.bordaSutil,
              width: selecionado ? 1.2 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selecionado) ...[
                Icon(Icons.check_rounded, size: 14, color: estilo.corDestaque),
                const SizedBox(width: 5),
              ],
              Text(
                rotulo,
                style: TextStyle(
                  color: selecionado ? Colors.white : AgenteSheetTokens.textoSecundario,
                  fontSize: 12,
                  fontWeight: selecionado ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Banner padronizado de erro ou proposta obsoleta para os sheets de agentes.
class BannerEstadoAgente extends StatelessWidget {
  final IconData icone;
  final Color cor;
  final String mensagem;
  final String? rotuloAcao;
  final VoidCallback? onAcao;

  const BannerEstadoAgente({
    super.key,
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
        color: cor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cor.withValues(alpha: 0.45)),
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
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          if (rotuloAcao != null && onAcao != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                style: TextButton.styleFrom(foregroundColor: cor),
                onPressed: onAcao,
                child: Text(
                  rotuloAcao!,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
