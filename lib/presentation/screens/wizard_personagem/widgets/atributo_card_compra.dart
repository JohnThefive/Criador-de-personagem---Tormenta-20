import 'package:flutter/material.dart';
import '../../../../domain/entities/personagem/atributos.dart';
import '../../../../domain/services/ficha_services/regras_atributos.dart';

class AtributoCardCompra extends StatelessWidget {
  final String sigla;
  final Atributo atributo;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;
  final int bonusRacial;
  final int? valorFinal;
  final int? pontosRestantes;
  final bool recomendado;
  final String? dicaNovato;

  const AtributoCardCompra({
    super.key,
    required this.sigla,
    required this.atributo,
    required this.onIncrement,
    required this.onDecrement,
    this.bonusRacial = 0,
    this.valorFinal,
    this.pontosRestantes,
    this.recomendado = false,
    this.dicaNovato,
  });

  static String _fmt(int v) => v >= 0 ? '+$v' : '$v';

  @override
  Widget build(BuildContext context) {
    final base = atributo.valor;
    final total = valorFinal ?? (base + bonusRacial);
    final modColor = total >= 0 ? Colors.green[700]! : Colors.red[700]!;

    final podeDecrementar = RegrasAtributos.valorEhValidoParaCompra(base - 1);
    final proxCusto = RegrasAtributos.valorEhValidoParaCompra(base + 1)
        ? (RegrasAtributos.custoPontos[base + 1]! -
            RegrasAtributos.custoPontos[base]!)
        : null;
    final podeIncrementar =
        proxCusto != null &&
        (pontosRestantes == null || pontosRestantes! >= proxCusto);

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 12),
      elevation: recomendado ? 2 : 0.8,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: recomendado ? const Color(0xFFB71C1C) : Colors.grey.shade300,
          width: recomendado ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            // Coluna 1: Sigla, nome, dica e bônus racial
            Expanded(
              flex: 4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        sigla,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Color(0xFF111827),
                        ),
                      ),
                      Text(
                        atributo.nome,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade700,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (recomendado)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEE2E2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'Chave',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF991B1B),
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (dicaNovato != null && dicaNovato!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      dicaNovato!,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade600,
                        height: 1.25,
                      ),
                    ),
                  ],
                  if (bonusRacial != 0) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Raça: ${_fmt(bonusRacial)}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: bonusRacial > 0
                            ? Colors.green[800]
                            : Colors.red[800],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Coluna 2: Controles (- Base +) + custo do próximo ponto
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: podeDecrementar ? onDecrement : null,
                      color: Colors.redAccent,
                    ),
                    SizedBox(
                      width: 28,
                      child: Text(
                        _fmt(base),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: podeIncrementar ? onIncrement : null,
                      color: Colors.green[700],
                    ),
                  ],
                ),
                Text(
                  proxCusto != null
                      ? 'Próx: $proxCusto pt${proxCusto == 1 ? '' : 's'}'
                      : 'Máx (+4)',
                  style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
                ),
              ],
            ),
            const SizedBox(width: 6),

            // Coluna 3: Total Final (Base + Raça)
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: modColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: modColor.withValues(alpha: 0.5)),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'FINAL',
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.bold,
                      color: modColor,
                    ),
                  ),
                  Text(
                    _fmt(total),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: modColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
