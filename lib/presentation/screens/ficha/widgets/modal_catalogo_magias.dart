import 'package:flutter/material.dart';
import '../../../../domain/entities/magia/magia.dart';
import '../../../../domain/entities/personagem/personagem.dart';
import '../../../../domain/services/data_services/call_magias.dart';
import '../../../../domain/services/powers_service/aprendizado_magia_service.dart';
import '../../../controllers/ficha_controller/ficha_cubit.dart';
import '../../../widgets/app_safe_scaffold.dart';
import 'ficha_tokens.dart';

/// Modal para consulta e aprendizado de magias de Tormenta 20.
/// Valida círculos liberados por classe/tradição e permite desbloquear magias extras.
class ModalCatalogoMagias extends StatefulWidget {
  final Personagem personagem;
  final List<Magia> todasMagias;
  final List<String> conhecidasIds;
  final int circuloMaximoDesbloqueado;
  final int circuloInicial;
  final String? filtroTipoInicial;
  final bool modoEstritoLevelUp;
  final void Function(String magiaId, bool validarClasse) onAdicionar;

  const ModalCatalogoMagias({
    super.key,
    required this.personagem,
    required this.todasMagias,
    required this.conhecidasIds,
    this.circuloMaximoDesbloqueado = 1,
    this.circuloInicial = 0,
    this.filtroTipoInicial,
    this.modoEstritoLevelUp = false,
    required this.onAdicionar,
  });

  @override
  State<ModalCatalogoMagias> createState() => _ModalCatalogoMagiasState();
}

class _ModalCatalogoMagiasState extends State<ModalCatalogoMagias> {
  String _busca = '';
  late int _circulo;
  String? _filtroTipo;
  bool _liberarExtraOuRacial = false;

  @override
  void initState() {
    super.initState();
    _circulo = widget.circuloInicial;
    _filtroTipo = widget.filtroTipoInicial;
  }

  @override
  Widget build(BuildContext context) {
    final circArcano = AprendizadoMagiaService.obterCirculoMaximoPorTipoMagia(
      widget.personagem,
      'arcana',
    );
    final circDivino = AprendizadoMagiaService.obterCirculoMaximoPorTipoMagia(
      widget.personagem,
      'divina',
    );

    final filtradas = widget.todasMagias.where((m) {
      if (widget.modoEstritoLevelUp &&
          !AprendizadoMagiaService.podeAprenderMagiaNoPersonagem(
            widget.personagem,
            m,
          )) {
        return false;
      }
      if (_circulo > 0 && m.circulo != _circulo) return false;
      if (_filtroTipo != null && _filtroTipo!.isNotEmpty) {
        if (m.tipo.toLowerCase() != _filtroTipo!.toLowerCase() &&
            m.tipo.toLowerCase() != 'universal') {
          return false;
        }
      }
      if (_busca.isNotEmpty &&
          !m.nome.toLowerCase().contains(_busca.toLowerCase())) {
        return false;
      }
      return true;
    }).toList();

    final circulosChips = widget.modoEstritoLevelUp
        ? [
            if (widget.circuloMaximoDesbloqueado > 1) 0,
            for (int c = 1; c <= widget.circuloMaximoDesbloqueado; c++) c,
          ]
        : const [0, 1, 2, 3, 4, 5];

    return AnimatedPadding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      child: DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (_, scrollController) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Icon(
                  Icons.auto_stories,
                  color: FichaTokens.brandPrimary(context),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Catálogo de Magias',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: FichaTokens.textPrimary(context),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Align(
              alignment: Alignment.centerLeft,
              child: Builder(
                builder: (_) {
                  final escolasBardo = widget.personagem
                      .escolasMagiaDaClasse('bardo')
                      .map(FichaTokens.formatarEscolaMagia)
                      .toList();
                  final escolasDruida = widget.personagem
                      .escolasMagiaDaClasse('druida')
                      .map(FichaTokens.formatarEscolaMagia)
                      .toList();
                  final partes = <String>[
                    'Círculos por classe: Arcana ${circArcano > 0 ? "$circArcanoº" : "—"} • Divina ${circDivino > 0 ? "$circDivinoº" : "—"}',
                    if (escolasBardo.isNotEmpty)
                      'Escolas (Bardo): ${escolasBardo.join(", ")}',
                    if (escolasDruida.isNotEmpty)
                      'Escolas (Druida): ${escolasDruida.join(", ")}',
                  ];
                  return Text(
                    partes.join('\n'),
                    style: TextStyle(
                      fontSize: 12,
                      color: FichaTokens.textSecondary(context),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              onChanged: (v) => setState(() => _busca = v),
              decoration: const InputDecoration(
                hintText: 'Buscar magia por nome...',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            // Filtros de círculo ocupando 100% da largura sem obstrução
            SizedBox(
              width: double.infinity,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: circulosChips.map((c) {
                    final acimaDoLimite =
                        c > 0 && c > widget.circuloMaximoDesbloqueado;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        selected: _circulo == c,
                        label: Text(
                          c == 0
                              ? 'Todos'
                              : (acimaDoLimite ? '$cº 🔒' : '$cº'),
                        ),
                        onSelected: (_) => setState(() => _circulo = c),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            if (!widget.modoEstritoLevelUp) ...[
              const SizedBox(height: 8),
              // Opção separada e explicada para magias extras (Poder / Mestre)
              Container(
                decoration: BoxDecoration(
                  color: _liberarExtraOuRacial
                      ? FichaTokens.manaSurface(context)
                      : FichaTokens.surface(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _liberarExtraOuRacial
                        ? FichaTokens.mana(context).withValues(alpha: 0.45)
                        : FichaTokens.border(context),
                  ),
                ),
                child: SwitchListTile.adaptive(
                  key: const Key('switch_magia_extra_poder'),
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 2,
                  ),
                  value: _liberarExtraOuRacial,
                  onChanged: (v) => setState(() => _liberarExtraOuRacial = v),
                  title: Text(
                    'Liberar magia extra (Poder ou Mestre)',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: FichaTokens.textPrimary(context),
                    ),
                  ),
                  subtitle: Text(
                    'Ative se um poder concedeu uma magia fora da classe, o criador não adicionou automaticamente ou o mestre liberou uma magia extra.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: FichaTokens.textSecondary(context),
                      height: 1.3,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Expanded(
              child: ListView.separated(
                controller: scrollController,
                padding: appListPaddingWithBottomInset(
                  context,
                  const EdgeInsets.only(bottom: 16),
                ),
                itemCount: filtradas.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, idx) {
                  final m = filtradas[idx];
                  final jaConhece = widget.conhecidasIds.contains(m.id);
                  final liberadaNaClasse =
                      AprendizadoMagiaService.podeAprenderMagiaNoPersonagem(
                        widget.personagem,
                        m,
                      );
                  final podeSelecionar =
                      !jaConhece &&
                      (liberadaNaClasse ||
                          (!widget.modoEstritoLevelUp &&
                              _liberarExtraOuRacial));

                  return ListTile(
                    dense: true,
                    enabled: podeSelecionar || jaConhece,
                    title: Text(
                      m.nome,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      liberadaNaClasse
                          ? '${m.circulo}º Círculo • ${m.tipo.toUpperCase()} • ${FichaTokens.formatarEscolaMagia(m.escola)}'
                          : '${m.circulo}º Círculo • ${m.tipo.toUpperCase()} • 🔒 Requer nível na classe conjuradora',
                    ),
                    trailing: jaConhece
                        ? const Icon(Icons.check_circle, color: Colors.green)
                        : (podeSelecionar
                              ? const Icon(
                                  Icons.add_circle_outline,
                                  color: Color(0xFFD32F2F),
                                )
                              : const Icon(
                                  Icons.lock_outline,
                                  color: Colors.grey,
                                  size: 18,
                                )),
                    onTap: !podeSelecionar
                        ? null
                        : () {
                            widget.onAdicionar(
                              m.id,
                              widget.modoEstritoLevelUp ||
                                  !_liberarExtraOuRacial,
                            );
                            Navigator.pop(context, m);
                          },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }
}

/// Função de conveniência para abrir o modal de catálogo de magias
Future<Magia?> abrirModalCatalogoMagias({
  required BuildContext context,
  required Personagem personagem,
  required FichaCubit cubit,
  int circuloInicial = 0,
  String? filtroTipoInicial,
  bool modoEstritoLevelUp = false,
}) async {
  final todas = BancoDeMagias.todas;
  final circuloMax = AprendizadoMagiaService.obterCirculoMaximoPersonagem(
    personagem,
  );

  return showModalBottomSheet<Magia>(
    context: context,
    isScrollControlled: true,
    backgroundColor: FichaTokens.card(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => ModalCatalogoMagias(
      personagem: personagem,
      todasMagias: todas,
      conhecidasIds: personagem.magiasConhecidas,
      circuloMaximoDesbloqueado: circuloMax,
      circuloInicial: circuloInicial,
      filtroTipoInicial: filtroTipoInicial,
      modoEstritoLevelUp: modoEstritoLevelUp,
      onAdicionar: (id, validarClasse) => cubit.adicionarMagiaConhecida(
        id,
        validarCirculoClasse: validarClasse,
      ),
    ),
  );
}
