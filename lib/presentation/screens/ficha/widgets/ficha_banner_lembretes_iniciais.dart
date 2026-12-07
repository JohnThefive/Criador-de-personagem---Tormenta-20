import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../domain/entities/equipamento/arma.dart';
import '../../../../domain/entities/equipamento/item_geral.dart';
import '../../../../domain/entities/personagem/personagem.dart';
import '../../../../domain/services/data_services/call_armaduras.dart';
import '../../../../domain/services/data_services/call_armas.dart';
import '../../../../domain/services/data_services/call_pericias.dart';
import '../../../controllers/ficha_controller/ficha_cubit.dart';
import '../../../controllers/ficha_controller/ficha_state.dart';
import '../../../widgets/app_safe_scaffold.dart';

/// Banner de lembretes de uso único para benefícios de 1º nível que dependem da ficha pronta:
/// - Especialista (Ladino): escolher max(1, INT) perícias treinadas
/// - Protótipo (Inventor): 1 item superior (+1 melhoria) ou 10 alquímicos até T$ 500
/// - Espólio (Nobre): 1 item gratuito de até T$ 2.000
class FichaBannerLembretesIniciais extends StatelessWidget {
  const FichaBannerLembretesIniciais({super.key});

  static bool temEspecialistaPendente(Personagem p) =>
      p.classes.any((c) => c.classeDefinicao.idClasse.toLowerCase() == 'ladino') &&
      p.escolhasHooks['ladino_especialista_concluido'] != true;

  static bool temPrototipoPendente(Personagem p) =>
      p.classes.any(
        (c) => c.classeDefinicao.idClasse.toLowerCase() == 'inventor',
      ) &&
      p.escolhasHooks['inventor_prototipo_concluido'] != true;

  static bool temEspolioPendente(Personagem p) =>
      p.classes.any((c) => c.classeDefinicao.idClasse.toLowerCase() == 'nobre') &&
      p.escolhasHooks['nobre_espolio_concluido'] != true;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FichaCubit, FichaState>(
      buildWhen: (prev, curr) =>
          prev.personagem.escolhasHooks != curr.personagem.escolhasHooks ||
          prev.personagem.classes != curr.personagem.classes,
      builder: (context, state) {
        final p = state.personagem;
        final lembretes = <Widget>[];

        if (temEspecialistaPendente(p)) {
          final qtd = max(1, p.getValorFinal('INT'));
          lembretes.add(
            _buildFaixa(
              titulo: 'Especialista (Ladino) — Uso Único',
              subtitulo:
                  'Escolha $qtd perícia(s) treinada(s) para dobrar o treino gastando 1 PM.',
              onTap: () => _abrirModalEspecialista(context, p, qtd),
            ),
          );
        }
        if (temPrototipoPendente(p)) {
          lembretes.add(
            _buildFaixa(
              titulo: 'Protótipo (Inventor) — Uso Único',
              subtitulo:
                  'Resgate 1 item superior (+1 melhoria) ou 10 alquímicos até T\$ 500.',
              onTap: () => _abrirModalPrototipo(context),
            ),
          );
        }
        if (temEspolioPendente(p)) {
          lembretes.add(
            _buildFaixa(
              titulo: 'Espólio (Nobre) — Uso Único',
              subtitulo: 'Resgate 1 item gratuito de até T\$ 2.000.',
              onTap: () => _abrirModalEspolio(context),
            ),
          );
        }

        if (lembretes.isEmpty) return const SizedBox.shrink();
        return Column(mainAxisSize: MainAxisSize.min, children: lembretes);
      },
    );
  }

  Widget _buildFaixa({
    required String titulo,
    required String subtitulo,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 2),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFF59E0B)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.card_giftcard_rounded,
            color: Color(0xFFB45309),
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                    color: Color(0xFF92400E),
                  ),
                ),
                Text(
                  subtitulo,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF78350F),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: onTap,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB45309),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Resgatar', style: TextStyle(fontSize: 11.5)),
          ),
        ],
      ),
    );
  }

  void _abrirModalEspecialista(
    BuildContext parentContext,
    Personagem p,
    int limite,
  ) {
    final cubit = parentContext.read<FichaCubit>();
    final treinadas = BancoDePericias.todas
        .where((per) => p.ehPericiaTreinada(per.key))
        .toList();
    final selecionadas = <String>{};

    showModalBottomSheet(
      context: parentContext,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final completo =
              selecionadas.length == min(limite, treinadas.length);
          return AppBottomSheetContainer(
            scrollable: true,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Especialista (Ladino) — ${selecionadas.length}/$limite',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Escolha suas perícias treinadas favoritas. Ao testar uma delas, você poderá gastar 1 PM para dobrar seu bônus de treinamento.',
                  style: TextStyle(fontSize: 12.5, color: Colors.black54),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: treinadas.map((per) {
                    final sel = selecionadas.contains(per.key);
                    return FilterChip(
                      label: Text(per.label),
                      selected: sel,
                      selectedColor: Colors.amber.shade100,
                      onSelected: (_) => setState(() {
                        if (sel) {
                          selecionadas.remove(per.key);
                        } else if (selecionadas.length < limite) {
                          selecionadas.add(per.key);
                        }
                      }),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: completo
                        ? () {
                            cubit.resgatarEspecialistaLadino(
                              selecionadas.toList(),
                            );
                            Navigator.pop(ctx);
                          }
                        : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFB71C1C),
                    ),
                    child: const Text('Confirmar Especialista'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _abrirModalPrototipo(BuildContext parentContext) {
    final cubit = parentContext.read<FichaCubit>();
    var modoAlquimico = false;
    var melhoria = 'Certeira';
    Arma? armaEscolhida;
    final customCtrl = TextEditingController();
    const melhoriasDetalhadas = {
      'Certeira': '+1 nos testes de ataque com a arma.',
      'Cruel': '+1 nas rolagens de dano com a arma.',
      'Pungente': '+2 nos testes de ataque (ou +1 margem de ameaça com Precisa).',
      'Reforçada': '+1 na Defesa da armadura/escudo (-1 penalidade adicional).',
      'Ajustada': 'Reduz a penalidade de armadura em 1 ponto.',
      'Aprimorada': '+1 em testes de uma perícia ligada ao item/ferramenta.',
    };
    final melhorias = melhoriasDetalhadas.keys.toList();
    int espacosCustom = 1;
    // Item superior (+1 melhoria = +T$ 300) dentro do teto de T$ 500 -> item base até T$ 200
    final armasBase = BancoDeArmas.todas
        .where((a) => a.precoTibar <= 200)
        .toList();

    showModalBottomSheet(
      context: parentContext,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          return AppBottomSheetContainer(
            scrollable: true,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Protótipo (Inventor) — Até T\$ 500',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('1 Item Superior (+1 melhoria)'),
                      selected: !modoAlquimico,
                      onSelected: (_) => setState(() => modoAlquimico = false),
                    ),
                    ChoiceChip(
                      label: const Text('10 Itens Alquímicos'),
                      selected: modoAlquimico,
                      onSelected: (_) => setState(() => modoAlquimico = true),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (!modoAlquimico) ...[
                  DropdownButtonFormField<String>(
                    initialValue: melhoria,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Melhoria Superior (+T\$ 300)',
                      isDense: true,
                    ),
                    items: melhorias
                        .map(
                          (m) => DropdownMenuItem(
                            value: m,
                            child: Text(
                              '$m — ${melhoriasDetalhadas[m]}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => melhoria = v);
                    },
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: const Color(0xFFB45309).withValues(alpha: 0.30),
                      ),
                    ),
                    child: Text(
                      '$melhoria: ${melhoriasDetalhadas[melhoria]}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF92400E),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<Arma>(
                    initialValue: armaEscolhida,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText:
                          'Escolher arma base (até T\$ 200) ou digite abaixo',
                      isDense: true,
                    ),
                    items: armasBase
                        .map(
                          (a) => DropdownMenuItem(
                            value: a,
                            child: Text(
                              '${a.nome} (T\$ ${a.precoTibar} • ${a.espacos} esp.)',
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => armaEscolhida = v),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: customCtrl,
                    decoration: const InputDecoration(
                      labelText:
                          'Ou outro item superior (ex.: Ferramentas Aprimoradas)',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Espaços na mochila (item personalizado):',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: espacosCustom > 1
                            ? () => setState(() => espacosCustom--)
                            : null,
                        icon: const Icon(Icons.remove_circle_outline, size: 19),
                      ),
                      Text(
                        '$espacosCustom esp.',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: espacosCustom < 5
                            ? () => setState(() => espacosCustom++)
                            : null,
                        icon: const Icon(Icons.add_circle_outline, size: 19),
                      ),
                    ],
                  ),
                ] else ...[
                  TextField(
                    controller: customCtrl,
                    decoration: const InputDecoration(
                      labelText:
                          'Descreva seus 10 itens alquímicos (até T\$ 500)',
                      hintText: 'Ex.: 5x Fogo Alquímico, 5x Ácido',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Carga: 10 itens alquímicos ocupam 5 espaços (0,5 esp. cada) na mochila.',
                    style: TextStyle(fontSize: 11.5, color: Colors.black54),
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFB71C1C),
                    ),
                    onPressed: () {
                      if (modoAlquimico) {
                        final desc = customCtrl.text.trim().isEmpty
                            ? 'Kit de 10 Itens Alquímicos (Protótipo)'
                            : '${customCtrl.text.trim()} (Protótipo)';
                        cubit.resgatarPrototipoInventor(
                          descricaoItem: desc,
                          espacos: 5,
                        );
                      } else if (armaEscolhida != null &&
                          customCtrl.text.trim().isEmpty) {
                        final armaSup = armaEscolhida!.copyWith(
                          nome: '${armaEscolhida!.nome} ($melhoria)',
                        );
                        cubit.resgatarPrototipoInventor(
                          descricaoItem: armaSup.nome,
                          arma: armaSup,
                        );
                      } else {
                        final base = customCtrl.text.trim().isEmpty
                            ? 'Item Superior'
                            : customCtrl.text.trim();
                        cubit.resgatarPrototipoInventor(
                          descricaoItem: '$base ($melhoria • Protótipo)',
                          espacos: espacosCustom,
                        );
                      }
                      Navigator.pop(ctx);
                    },
                    child: const Text('Resgatar Protótipo'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _abrirModalEspolio(BuildContext parentContext) {
    final cubit = parentContext.read<FichaCubit>();
    var categoria = 'armas';
    var busca = '';
    final customCtrl = TextEditingController();

    final armasElegiveis = BancoDeArmas.todas
        .where((a) => a.precoTibar <= 2000)
        .toList();
    final protecoesElegiveis = BancoDeArmaduras.todas
        .where((p) => p.precoEmTibares <= 2000)
        .toList();
    final geraisElegiveis = CatalogoItensGeraisEMelhorias.itensGerais
        .where((i) => i.precoTibar <= 2000)
        .toList();

    showModalBottomSheet(
      context: parentContext,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final q = busca.toLowerCase();
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.78,
            maxChildSize: 0.92,
            minChildSize: 0.5,
            builder: (_, scrollCtrl) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Espólio (Nobre) — 1 Item até T\$ 2.000',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    children: [
                      ChoiceChip(
                        label: const Text('Armas'),
                        selected: categoria == 'armas',
                        onSelected: (_) => setState(() => categoria = 'armas'),
                      ),
                      ChoiceChip(
                        label: const Text('Armaduras/Escudos'),
                        selected: categoria == 'protecoes',
                        onSelected: (_) =>
                            setState(() => categoria = 'protecoes'),
                      ),
                      ChoiceChip(
                        label: const Text('Itens Gerais'),
                        selected: categoria == 'gerais',
                        onSelected: (_) => setState(() => categoria = 'gerais'),
                      ),
                      ChoiceChip(
                        label: const Text('Personalizado'),
                        selected: categoria == 'custom',
                        onSelected: (_) => setState(() => categoria = 'custom'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (categoria != 'custom')
                    TextField(
                      decoration: const InputDecoration(
                        hintText: 'Filtrar por nome...',
                        prefixIcon: Icon(Icons.search, size: 18),
                        isDense: true,
                      ),
                      onChanged: (v) => setState(() => busca = v),
                    ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: categoria == 'custom'
                        ? ListView(
                            controller: scrollCtrl,
                            children: [
                              TextField(
                                controller: customCtrl,
                                decoration: const InputDecoration(
                                  labelText:
                                      'Nome do item (até T\$ 2.000, ex.: Cavalo de Guerra + Sela)',
                                ),
                              ),
                              const SizedBox(height: 16),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFFB71C1C),
                                ),
                                onPressed: () {
                                  final txt = customCtrl.text.trim();
                                  if (txt.isEmpty) return;
                                  cubit.resgatarEspolioNobre(
                                    descricaoItem: '$txt (Espólio)',
                                  );
                                  Navigator.pop(ctx);
                                },
                                child: const Text('Resgatar Item'),
                              ),
                            ],
                          )
                        : categoria == 'armas'
                        ? ListView(
                            controller: scrollCtrl,
                            children: armasElegiveis
                                .where((a) => a.nome.toLowerCase().contains(q))
                                .map(
                                  (a) => ListTile(
                                    dense: true,
                                    title: Text(a.nome),
                                    subtitle: Text(
                                      'Dano ${a.dano} • T\$ ${a.precoTibar}',
                                    ),
                                    trailing: const Icon(Icons.add_circle),
                                    onTap: () {
                                      cubit.resgatarEspolioNobre(
                                        descricaoItem: a.nome,
                                        arma: a,
                                      );
                                      Navigator.pop(ctx);
                                    },
                                  ),
                                )
                                .toList(),
                          )
                        : categoria == 'protecoes'
                        ? ListView(
                            controller: scrollCtrl,
                            children: protecoesElegiveis
                                .where((p) => p.nome.toLowerCase().contains(q))
                                .map(
                                  (pr) => ListTile(
                                    dense: true,
                                    title: Text(pr.nome),
                                    subtitle: Text(
                                      'Defesa +${pr.bonusDefesa} • T\$ ${pr.precoEmTibares}',
                                    ),
                                    trailing: const Icon(Icons.add_circle),
                                    onTap: () {
                                      cubit.resgatarEspolioNobre(
                                        descricaoItem: pr.nome,
                                        protecao: pr,
                                      );
                                      Navigator.pop(ctx);
                                    },
                                  ),
                                )
                                .toList(),
                          )
                        : ListView(
                            controller: scrollCtrl,
                            children: geraisElegiveis
                                .where((i) => i.nome.toLowerCase().contains(q))
                                .map(
                                  (it) => ListTile(
                                    dense: true,
                                    title: Text(it.nome),
                                    subtitle: Text('T\$ ${it.precoTibar}'),
                                    trailing: const Icon(Icons.add_circle),
                                    onTap: () {
                                      cubit.resgatarEspolioNobre(
                                        descricaoItem: it.nome,
                                      );
                                      Navigator.pop(ctx);
                                    },
                                  ),
                                )
                                .toList(),
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
