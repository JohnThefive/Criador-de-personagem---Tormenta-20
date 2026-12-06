import 'package:flutter/material.dart';
import '../../../../domain/services/ficha_services/calculo_ficha_service.dart';
import '../../../widgets/app_safe_scaffold.dart';

/// Tokens visuais semânticos da Ficha de Tormenta 20 (Light + Dark).
class FichaTokens {
  FichaTokens._();

  static bool _isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color brandPrimary(BuildContext context) =>
      _isDark(context) ? const Color(0xFFEF5350) : const Color(0xFFB71C1C);

  static Color brandSurface(BuildContext context) =>
      _isDark(context) ? const Color(0xFF3F1515) : const Color(0xFFFEF2F2);

  static Color mana(BuildContext context) =>
      _isDark(context) ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8);

  static Color manaSurface(BuildContext context) =>
      _isDark(context) ? const Color(0xFF172554) : const Color(0xFFEFF6FF);

  static Color condition(BuildContext context) =>
      _isDark(context) ? const Color(0xFFF59E0B) : const Color(0xFFB45309);

  static Color conditionSurface(BuildContext context) =>
      _isDark(context) ? const Color(0xFF451A03) : const Color(0xFFFFFBEB);

  static Color trained(BuildContext context) =>
      _isDark(context) ? const Color(0xFF4ADE80) : const Color(0xFF15803D);

  static Color trainedSurface(BuildContext context) =>
      _isDark(context) ? const Color(0xFF14532D) : const Color(0xFFDCFCE7);

  static Color hpColor(BuildContext context, double ratio) {
    final dark = _isDark(context);
    if (ratio <= 0.25) {
      return dark ? const Color(0xFFF87171) : const Color(0xFFB91C1C);
    }
    if (ratio <= 0.50) {
      return dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
    }
    return dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
  }

  static Color surface(BuildContext context) =>
      _isDark(context) ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);

  static Color card(BuildContext context) =>
      _isDark(context) ? const Color(0xFF1E293B) : Colors.white;

  static Color border(BuildContext context) =>
      _isDark(context) ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

  static Color textPrimary(BuildContext context) =>
      _isDark(context) ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);

  static Color textSecondary(BuildContext context) =>
      _isDark(context) ? const Color(0xFFCBD5E1) : const Color(0xFF475569);

  /// Cor de destaque semântica por atributo (reutilizada na Ficha e em Perícias).
  static Color corAtributo(BuildContext context, String sigla) {
    final dark = _isDark(context);
    return switch (sigla.toUpperCase()) {
      'FOR' => dark ? const Color(0xFFF87171) : const Color(0xFFB91C1C),
      'DES' => dark ? const Color(0xFF34D399) : const Color(0xFF047857),
      'CON' => dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
      'INT' => dark ? const Color(0xFF818CF8) : const Color(0xFF4338CA),
      'SAB' => dark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E),
      'CAR' => dark ? const Color(0xFFC084FC) : const Color(0xFF7E22CE),
      _ => brandPrimary(context),
    };
  }

  static String formatarEscolaMagia(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'abjur':
      case 'abjuracao':
      case 'abjuração':
        return 'Abjuração';
      case 'adiv':
      case 'adivinhacao':
      case 'adivinhação':
        return 'Adivinhação';
      case 'conv':
      case 'convocacao':
      case 'convocação':
        return 'Convocação';
      case 'encan':
      case 'encantamento':
        return 'Encantamento';
      case 'evoc':
      case 'evocacao':
      case 'evocação':
        return 'Evocação';
      case 'ilus':
      case 'ilusao':
      case 'ilusão':
        return 'Ilusão';
      case 'necro':
      case 'necromancia':
        return 'Necromancia';
      case 'trans':
      case 'transmutacao':
      case 'transmutação':
        return 'Transmutação';
      default:
        final s = raw.trim();
        if (s.isEmpty) return 'Universal';
        return '${s[0].toUpperCase()}${s.substring(1).toLowerCase()}';
    }
  }

  static String formatarAlcanceMagia(String raw) {
    final lower = raw.trim().toLowerCase();
    if (lower.startsWith('curto') || lower.startsWith('pcurto')) {
      return 'Curto (9m)';
    }
    if (lower.startsWith('medio') || lower.startsWith('médio')) {
      return 'Médio (30m)';
    }
    if (lower.startsWith('longo')) return 'Longo (90m)';
    if (lower == 'pessoal') return 'Pessoal';
    if (lower == 'toque') return 'Toque';
    if (lower.startsWith('ilimitado')) return 'Ilimitado';
    if (lower == 'veja_texto') return 'Veja texto';
    return raw.replaceAll('_', ' ');
  }

  static String formatarExecucaoMagia(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'padrao' || 'padrão' => 'Padrão',
      'movimento' => 'Movimento',
      'completa' => 'Completa',
      'livre' => 'Livre',
      'reacao' || 'reação' => 'Reação',
      'duas_rodadas' || '2_rodadas' => '2 rodadas',
      '10_minutos' => '10 minutos',
      _ => raw.replaceAll('_', ' '),
    };
  }
}

/// BottomSheet reutilizável de ⓘ contextual com fórmula real e parcelas do personagem.
class FichaInfoSheet {
  static Future<void> mostrar(
    BuildContext context, {
    required String titulo,
    required String resumo,
    List<ParcelaCalculo> parcelas = const [],
    String? valorFinal,
    String? notaRegra,
    Widget? acaoExtra,
  }) {
    return showModalBottomSheet<void>(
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
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  color: FichaTokens.brandPrimary(ctx),
                  size: 22,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    titulo,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: FichaTokens.textPrimary(ctx),
                    ),
                  ),
                ),
                if (valorFinal != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: FichaTokens.brandSurface(ctx),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      valorFinal,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: FichaTokens.brandPrimary(ctx),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              resumo,
              style: TextStyle(
                fontSize: 14,
                color: FichaTokens.textSecondary(ctx),
                height: 1.4,
              ),
            ),
            if (parcelas.isNotEmpty) ...[
              const SizedBox(height: 14),
              ...parcelas.map(
                (par) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          par.rotulo,
                          style: TextStyle(
                            fontSize: 14,
                            color: FichaTokens.textPrimary(ctx),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        par.valorFormatado,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: par.ehPenalidade
                              ? FichaTokens.brandPrimary(ctx)
                              : FichaTokens.trained(ctx),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (notaRegra != null && notaRegra.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: FichaTokens.conditionSurface(ctx),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  notaRegra,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: FichaTokens.textPrimary(ctx),
                    height: 1.35,
                  ),
                ),
              ),
            ],
            if (acaoExtra != null) ...[
              const SizedBox(height: 14),
              acaoExtra,
            ],
          ],
        ),
      ),
    );
  }
}
