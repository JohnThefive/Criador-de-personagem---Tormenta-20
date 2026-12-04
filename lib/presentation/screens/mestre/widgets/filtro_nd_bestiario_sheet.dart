import 'package:flutter/material.dart';
import '../../../../domain/services/mestre_services/bestiario_filtro_service.dart';

/// BottomSheet reutilizável para configurar o filtro por ND no bestiário:
/// alterna entre valor fixo (Dropdown) e faixa (RangeSlider) sobre a escala T20.
class FiltroNdBestiarioSheet extends StatefulWidget {
  final FiltroNdBestiario filtroInicial;

  const FiltroNdBestiarioSheet({
    super.key,
    required this.filtroInicial,
  });

  /// Abre o BottomSheet e retorna o novo [FiltroNdBestiario] (ou null se cancelado).
  static Future<FiltroNdBestiario?> exibir(
    BuildContext context, {
    required FiltroNdBestiario filtroInicial,
  }) {
    final tema = Theme.of(context);
    return showModalBottomSheet<FiltroNdBestiario>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: tema.colorScheme.surface,
      builder: (_) => Theme(
        data: tema,
        child: FiltroNdBestiarioSheet(filtroInicial: filtroInicial),
      ),
    );
  }

  @override
  State<FiltroNdBestiarioSheet> createState() => _FiltroNdBestiarioSheetState();
}

class _FiltroNdBestiarioSheetState extends State<FiltroNdBestiarioSheet> {
  static const _escala = BestiarioFiltroService.escalaNdRotulos;

  late ModoFiltroNd _modo;
  late String _valorFixo;
  late RangeValues _faixaIndices;

  @override
  void initState() {
    super.initState();
    final f = widget.filtroInicial;
    _modo = f.modo == ModoFiltroNd.desativado ? ModoFiltroNd.fixo : f.modo;
    _valorFixo =
        (f.valorFixo != null && _escala.contains(f.valorFixo))
            ? f.valorFixo!
            : '1';
    final minIdx = BestiarioFiltroService.indiceNaEscala(f.faixaMin).toDouble();
    final maxIdx = BestiarioFiltroService.indiceNaEscala(f.faixaMax).toDouble();
    _faixaIndices = RangeValues(
      minIdx <= maxIdx ? minIdx : maxIdx,
      minIdx <= maxIdx ? maxIdx : minIdx,
    );
  }

  String get _rotuloMin => _escala[_faixaIndices.start.round()];
  String get _rotuloMax => _escala[_faixaIndices.end.round()];

  void _aplicar() {
    final resultado = _modo == ModoFiltroNd.fixo
        ? FiltroNdBestiario(
            modo: ModoFiltroNd.fixo,
            valorFixo: _valorFixo,
            faixaMin: _rotuloMin,
            faixaMax: _rotuloMax,
          )
        : FiltroNdBestiario(
            modo: ModoFiltroNd.faixa,
            valorFixo: _valorFixo,
            faixaMin: _rotuloMin,
            faixaMax: _rotuloMax,
          );
    Navigator.pop(context, resultado);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Filtrar por Nível de Desafio (ND)',
              style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            SegmentedButton<ModoFiltroNd>(
              key: const Key('segmented_modo_filtro_nd'),
              segments: const [
                ButtonSegment<ModoFiltroNd>(
                  value: ModoFiltroNd.fixo,
                  label: Text('Valor fixo'),
                  icon: Icon(Icons.pin_outlined, size: 18),
                ),
                ButtonSegment<ModoFiltroNd>(
                  value: ModoFiltroNd.faixa,
                  label: Text('Faixa'),
                  icon: Icon(Icons.linear_scale, size: 18),
                ),
              ],
              selected: {_modo},
              onSelectionChanged: (sel) => setState(() => _modo = sel.first),
            ),
            const SizedBox(height: 16),
            if (_modo == ModoFiltroNd.fixo)
              DropdownButtonFormField<String>(
                key: const Key('dropdown_nd_fixo'),
                initialValue: _valorFixo,
                decoration: const InputDecoration(
                  labelText: 'ND exato',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: _escala
                    .map(
                      (nd) => DropdownMenuItem<String>(
                        value: nd,
                        child: Text('ND $nd'),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _valorFixo = v);
                },
              )
            else ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Mínimo: ND $_rotuloMin', style: textTheme.bodyMedium),
                  Text('Máximo: ND $_rotuloMax', style: textTheme.bodyMedium),
                ],
              ),
              RangeSlider(
                key: const Key('slider_faixa_nd'),
                values: _faixaIndices,
                min: 0,
                max: (_escala.length - 1).toDouble(),
                divisions: _escala.length - 1,
                labels: RangeLabels('ND $_rotuloMin', 'ND $_rotuloMax'),
                onChanged: (vals) => setState(() => _faixaIndices = vals),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('btn_limpar_filtro_nd'),
                    onPressed: () =>
                        Navigator.pop(context, FiltroNdBestiario.vazio),
                    icon: const Icon(Icons.clear_all, size: 18),
                    label: const Text('Limpar filtros'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    key: const Key('btn_aplicar_filtro_nd'),
                    onPressed: _aplicar,
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('Aplicar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
