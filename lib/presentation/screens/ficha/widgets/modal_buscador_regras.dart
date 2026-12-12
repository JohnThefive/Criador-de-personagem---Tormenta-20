import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../domain/entities/personagem/personagem.dart';
import '../../../../domain/services/ficha_services/buscador_regras_service.dart';
import '../../../controllers/ficha_controller/ficha_cubit.dart';
import '../../../widgets/app_safe_scaffold.dart';

/// Modal unificado para filtrar poderes, magias, armas, proteções, itens gerais,
/// melhorias e encantos por efeito mecânico, mantendo o jogador informado sobre
/// as regras de Tormenta 20 frente à sua ficha atual.
class ModalBuscadorRegras extends StatefulWidget {
  final Personagem? personagem;
  final FichaCubit? cubit;
  final FiltroEfeitoRegra? efeitoInicial;

  const ModalBuscadorRegras({
    super.key,
    this.personagem,
    this.cubit,
    this.efeitoInicial,
  });

  @override
  State<ModalBuscadorRegras> createState() => _ModalBuscadorRegrasState();
}

class _ModalBuscadorRegrasState extends State<ModalBuscadorRegras> {
  static const Duration _debounceDuration = Duration(milliseconds: 250);

  String _busca = '';
  CategoriaBuscaRegra _categoria = CategoriaBuscaRegra.todos;
  FiltroEfeitoRegra? _efeito;
  bool _apenasElegiveis = false;
  List<ResultadoBuscaRegra> _resultados = const [];
  final Set<String> _expandidos = <String>{};
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _efeito = widget.efeitoInicial;
    _recalcularResultados();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Personagem? get _personagemAtual =>
      widget.cubit?.personagem ?? widget.personagem;

  void _recalcularResultados() {
    _resultados = BuscadorRegrasService.buscar(
      query: _busca,
      categoria: _categoria,
      efeito: _efeito,
      personagem: _personagemAtual,
      apenasElegiveis: _apenasElegiveis,
    );
  }

  void _onBuscaChanged(String valor) {
    _debounce?.cancel();
    _debounce = Timer(_debounceDuration, () {
      if (!mounted) return;
      setState(() {
        _busca = valor;
        _recalcularResultados();
      });
    });
  }

  void _alternarExpandido(String id) {
    setState(() {
      if (!_expandidos.remove(id)) {
        _expandidos.add(id);
      }
    });
  }

  Future<void> _adicionarItemAFicha(ResultadoBuscaRegra item) async {
    final cubit = widget.cubit;
    if (cubit == null) return;

    if (item.magia != null) {
      final ok = await cubit.adicionarMagiaConhecida(
        item.magia!.id,
        validarCirculoClasse: false,
      );
      if (!mounted) return;
      if (ok) {
        setState(_recalcularResultados);
      }
    } else if (item.poder != null) {
      final ok = await cubit.adicionarPoderExtra(item.poder!);
      if (!mounted) return;
      if (ok) {
        setState(_recalcularResultados);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _personagemAtual;
    final resultados = _resultados;

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.55,
      maxChildSize: 0.96,
      expand: false,
      builder: (_, scrollController) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.manage_search_rounded,
                  color: Color(0xFFD32F2F),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Buscador de Regras & Builds (T20)',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Text(
              'Filtre poderes, magias e itens por efeito (ex.: multiplicador de crítico, deslocamento, defesa).',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('campo_busca_regras'),
              onChanged: _onBuscaChanged,
              decoration: const InputDecoration(
                hintText: 'Ex.: multiplicador de crítico, deslocamento, +2...',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            // Categorias principais + filtro de elegibilidade
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ...CategoriaBuscaRegra.values.map(
                    (cat) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        selected: _categoria == cat,
                        label: Text(cat.label, style: const TextStyle(fontSize: 11.5)),
                        onSelected: (_) => setState(() {
                          _categoria = cat;
                          _recalcularResultados();
                        }),
                      ),
                    ),
                  ),
                  if (p != null)
                    FilterChip(
                      visualDensity: VisualDensity.compact,
                      selected: _apenasElegiveis,
                      label: const Text(
                        'Elegíveis',
                        style: TextStyle(fontSize: 11.5),
                      ),
                      onSelected: (v) => setState(() {
                        _apenasElegiveis = v;
                        _recalcularResultados();
                      }),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            // Filtros rápidos de efeito mecânico
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: FiltroEfeitoRegra.values.map((ef) {
                  final sel = _efeito == ef;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      visualDensity: VisualDensity.compact,
                      selected: sel,
                      selectedColor: const Color(0xFFFEE2E2),
                      checkmarkColor: const Color(0xFFB91C1C),
                      label: Text(
                        ef.label,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                          color: sel
                              ? const Color(0xFFB91C1C)
                              : const Color(0xFF334155),
                        ),
                      ),
                      onSelected: (v) => setState(() {
                        _efeito = v ? ef : null;
                        _recalcularResultados();
                      }),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${resultados.length} resultado${resultados.length == 1 ? '' : 's'}',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: resultados.isEmpty
                  ? const Center(
                      child: Text(
                        'Nenhum poder, magia ou item encontrado para este filtro.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.black54),
                      ),
                    )
                  : ListView.separated(
                      controller: scrollController,
                      padding: appListPaddingWithBottomInset(
                        context,
                        const EdgeInsets.only(bottom: 16),
                      ),
                      itemCount: resultados.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, index) {
                        final item = resultados[index];
                        final podeAdicionar =
                            widget.cubit != null &&
                            item.statusRegra != StatusRegraItem.jaPossui &&
                            (item.poder != null || item.magia != null);
                        final expandido = _expandidos.contains(item.id);
                        final podeExpandir =
                            item.descricao.length > 130 ||
                            item.descricao.contains('\n');

                        return InkWell(
                          onTap: podeExpandir
                              ? () => _alternarExpandido(item.id)
                              : null,
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.titulo,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 14,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            item.subtituloFonte,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                              color: Color(0xFF64748B),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    _buildBadgeRegra(item),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  item.descricao,
                                  maxLines: expandido ? null : 3,
                                  overflow: expandido
                                      ? TextOverflow.visible
                                      : TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: Color(0xFF334155),
                                    height: 1.35,
                                  ),
                                ),
                                if (podeExpandir) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    expandido ? 'Recolher' : 'Ver mais',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFFD32F2F),
                                    ),
                                  ),
                                ],
                                if (podeAdicionar) ...[
                                  const SizedBox(height: 6),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: TextButton.icon(
                                      style: TextButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        foregroundColor:
                                            item.statusRegra ==
                                                StatusRegraItem.restrito
                                            ? const Color(0xFFB45309)
                                            : const Color(0xFF15803D),
                                      ),
                                      onPressed: () =>
                                          _adicionarItemAFicha(item),
                                      icon: Icon(
                                        item.statusRegra ==
                                                StatusRegraItem.restrito
                                            ? Icons.lock_open_rounded
                                            : Icons.add_circle_outline_rounded,
                                        size: 16,
                                      ),
                                      label: Text(
                                        item.statusRegra ==
                                                StatusRegraItem.restrito
                                            ? 'Adicionar (Livre)'
                                            : 'Adicionar à Ficha',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBadgeRegra(ResultadoBuscaRegra item) {
    final (Color bg, Color fg, String texto) = switch (item.statusRegra) {
      StatusRegraItem.jaPossui => (
        const Color(0xFFDBEAFE),
        const Color(0xFF1D4ED8),
        'Já possui',
      ),
      StatusRegraItem.elegivel => (
        const Color(0xFFDCFCE7),
        const Color(0xFF15803D),
        item.motivoRegra ?? 'Elegível',
      ),
      StatusRegraItem.restrito => (
        const Color(0xFFFEF3C7),
        const Color(0xFF92400E),
        item.motivoRegra ?? 'Restrito',
      ),
      StatusRegraItem.informativo => (
        const Color(0xFFF1F5F9),
        const Color(0xFF475569),
        item.motivoRegra ?? item.categoria.label,
      ),
    };

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 160),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          texto,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: fg,
          ),
        ),
      ),
    );
  }
}

/// Abre o modal do Buscador Unificado de Regras a partir da ficha.
Future<void> abrirModalBuscadorRegras({
  required BuildContext context,
  Personagem? personagem,
  FichaCubit? cubit,
  FiltroEfeitoRegra? efeitoInicial,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => ModalBuscadorRegras(
      personagem: personagem,
      cubit: cubit,
      efeitoInicial: efeitoInicial,
    ),
  );
}
