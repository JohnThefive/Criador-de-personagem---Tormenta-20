import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../domain/entities/equipamento/municao.dart';
import '../../../../domain/entities/personagem/personagem.dart';
import '../../../../domain/services/ficha_services/regras_carga_service.dart';
import '../../../controllers/ficha_controller/ficha_cubit.dart';
import '../../../controllers/ficha_controller/ficha_state.dart';
import '../../../widgets/app_safe_scaffold.dart';
import 'dialogo_rolagem_dado.dart';
import 'ficha_tokens.dart';
import 'modal_loja_inventario.dart';

class AbaInventarioView extends StatelessWidget {
  const AbaInventarioView({super.key});

  Future<void> _abrirCarteiraTibares(
    BuildContext context,
    FichaCubit cubit,
    Personagem p,
  ) async {
    final tcCtrl = TextEditingController(text: '${p.tibaresCobre}');
    final tpCtrl = TextEditingController(text: '${p.tibares}');
    final toCtrl = TextEditingController(text: '${p.tibaresOuro}');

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
            Text(
              'Bolsa de Tibares (T\$)',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: FichaTokens.textPrimary(ctx),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '1 TO (Ouro) = 10 T\$ (Prata) = 100 TC (Cobre).',
              style: TextStyle(
                fontSize: 12.5,
                color: FichaTokens.textSecondary(ctx),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: tcCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'TC (Cobre)',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: tpCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'T\$ (Prata)',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: toCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'TO (Ouro)',
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: FichaTokens.brandPrimary(ctx),
              ),
              onPressed: () {
                cubit.definirTibares(
                  cobre: (int.tryParse(tcCtrl.text) ?? 0).clamp(0, 999999),
                  prata: (int.tryParse(tpCtrl.text) ?? 0).clamp(0, 999999),
                  ouro: (int.tryParse(toCtrl.text) ?? 0).clamp(0, 999999),
                );
                Navigator.pop(ctx);
              },
              child: const Text('Salvar Saldo'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _adicionarArma(BuildContext context, FichaCubit cubit) async {
    await abrirModalLojaInventario(
      context: context,
      cubit: cubit,
      modo: ModoCatalogoInventario.armas,
    );
  }

  Future<void> _adicionarItemMochila(
    BuildContext context,
    FichaCubit cubit,
  ) async {
    await abrirModalLojaInventario(
      context: context,
      cubit: cubit,
      modo: ModoCatalogoInventario.mochila,
    );
  }

  Future<void> _selecionarArmadura(
    BuildContext context,
    FichaCubit cubit,
  ) async {
    if (cubit.personagem.ehGolem) return;
    await abrirModalLojaInventario(
      context: context,
      cubit: cubit,
      modo: ModoCatalogoInventario.armaduras,
    );
  }

  Future<void> _selecionarEscudo(BuildContext context, FichaCubit cubit) async {
    await abrirModalLojaInventario(
      context: context,
      cubit: cubit,
      modo: ModoCatalogoInventario.escudos,
    );
  }

  Future<void> _adicionarItemVestidoExtra(
    BuildContext context,
    FichaCubit cubit,
  ) async {
    await abrirModalLojaInventario(
      context: context,
      cubit: cubit,
      modo: ModoCatalogoInventario.vestidos,
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FichaCubit, FichaState>(
      builder: (context, state) {
        final cubit = context.read<FichaCubit>();
        final p = state.personagem;
        final statusCarga = RegrasCargaService.avaliarCarga(p);
        final slotsUsados =
            (p.armaduraEquipada != null ? 1 : 0) + p.itensVestidosExtras.length;
        final slotsLivres = (4 - slotsUsados).clamp(0, 4);

        final progressoCarga = statusCarga.limiteCarga > 0
            ? (statusCarga.cargaAtual / statusCarga.limiteCarga).clamp(0.0, 1.0)
            : 1.0;

        return ListView(
          padding: appListPaddingWithBottomInset(
            context,
            const EdgeInsets.fromLTRB(12, 10, 12, 24),
          ),
          children: [
            // 1. CAPACIDADE DE CARGA (ESPAÇOS VISUALMENTE MARCANTE)
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => FichaInfoSheet.mostrar(
                context,
                titulo: 'Capacidade de Carga',
                valorFinal:
                    '${statusCarga.cargaAtual}/${statusCarga.limiteCarga}',
                resumo:
                    'Limite normal: ${statusCarga.limiteCarga} espaços (10 + 2×FOR).\n'
                    'Sobrecarga (${statusCarga.limiteCarga + 1} a ${statusCarga.cargaMaximaAbsoluta}): -2 penalidade de armadura e -3m deslocamento.\n'
                    'Máximo absoluto: ${statusCarga.cargaMaximaAbsoluta} espaços (2× o limite).',
              ),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: statusCarga.sobrecarregado
                      ? FichaTokens.brandSurface(context)
                      : FichaTokens.card(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: statusCarga.sobrecarregado
                        ? FichaTokens.brandPrimary(context)
                        : FichaTokens.border(context),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.fitness_center_rounded,
                          size: 18,
                          color: statusCarga.sobrecarregado
                              ? FichaTokens.brandPrimary(context)
                              : FichaTokens.textPrimary(context),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Capacidade de Carga',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: FichaTokens.textPrimary(context),
                            ),
                          ),
                        ),
                        Text(
                          '${statusCarga.cargaAtual} / ${statusCarga.limiteCarga} esp. (Máx ${statusCarga.cargaMaximaAbsoluta})',
                          key: const Key('texto_resumo_carga'),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            color: statusCarga.sobrecarregado
                                ? FichaTokens.brandPrimary(context)
                                : FichaTokens.textPrimary(context),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: progressoCarga,
                        minHeight: 10,
                        backgroundColor: FichaTokens.border(context),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          statusCarga.sobrecarregado
                              ? const Color(0xFFDC2626)
                              : (progressoCarga > 0.8
                                    ? const Color(0xFFF59E0B)
                                    : const Color(0xFF10B981)),
                        ),
                      ),
                    ),
                    if (statusCarga.sobrecarregado) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Sobrecarregado: -2 penalidade de armadura e -3m no deslocamento!',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: FichaTokens.brandPrimary(context),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),

            // 2. BOLSA DE TIBARES EXPRESSIVA (TC, T$, TO)
            Container(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF78350F), Color(0xFFB45309)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF78350F).withValues(alpha: 0.22),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  key: const Key('card_bolsa_tibares'),
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _abrirCarteiraTibares(context, cubit, p),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.monetization_on_rounded,
                              color: Color(0xFFFDE68A),
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Bolsa de Tibares',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Total: T\$ ${p.patrimonioTotalTibares.toStringAsFixed(1)}',
                              style: const TextStyle(
                                color: Color(0xFFFEF3C7),
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.edit_outlined,
                            color: Colors.white70,
                            size: 16,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _buildMoedaTile(
                              key: const Key('card_tibar_cobre'),
                              sigla: 'TC',
                              nome: 'Cobre',
                              valor: '${p.tibaresCobre}',
                              corBadge: const Color(0xFFFB923C),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildMoedaTile(
                              key: const Key('card_tibar_prata'),
                              sigla: 'T\$',
                              nome: 'Prata',
                              valor: '${p.tibares}',
                              corBadge: const Color(0xFFE2E8F0),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildMoedaTile(
                              key: const Key('card_tibar_ouro'),
                              sigla: 'TO',
                              nome: 'Ouro',
                              valor: '${p.tibaresOuro}',
                              corBadge: const Color(0xFFFCD34D),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              ),
            ),
            const SizedBox(height: 10),
            // 2.5 LOJA DE ARTON (COMPRA LIVRE DO CATÁLOGO T20 JdA)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('btn_abrir_loja_inventario'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFB45309),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => abrirModalLojaInventario(
                  context: context,
                  cubit: cubit,
                ),
                icon: const Icon(Icons.storefront_rounded, size: 20),
                label: const Text(
                  'Abrir Loja de Arton (Equipamentos, Armas & Itens)',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // 2. ARMAS (USO FREQUENTE — PRIMEIRO!)
            _buildSecaoHeader(
              context,
              titulo: 'Armas (${p.armas.length})',
              rotuloBotao: '+ Arma',
              onPressed: () => _adicionarArma(context, cubit),
            ),
            const SizedBox(height: 6),
            if (p.armas.isEmpty)
              _buildEstadoVazio(
                context,
                'Nenhuma arma equipada. Toque em "+ Arma" para adicionar.',
              )
            else
              ...p.armas.asMap().entries.map((entry) {
                final idx = entry.key;
                final arma = entry.value;
                return Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  color: FichaTokens.card(context),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: FichaTokens.border(context)),
                  ),
                  child: ListTile(
                    dense: true,
                    title: Text(
                      arma.nome,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        color: FichaTokens.textPrimary(context),
                      ),
                    ),
                    subtitle: Text(
                      '${arma.dano} (${arma.criticoFormatado}) • ${arma.tipoDano.label} • ${arma.espacosEfetivos} esp.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: FichaTokens.textSecondary(context),
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Rolar ataque',
                          icon: Icon(
                            Icons.casino_outlined,
                            color: FichaTokens.brandPrimary(context),
                          ),
                          onPressed: () => mostrarDialogoAtaqueArma(
                            context,
                            personagem: p,
                            arma: arma,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Remover arma',
                          icon: const Icon(Icons.delete_outline, size: 20),
                          onPressed: () => cubit.removerArmaInventario(idx),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            const SizedBox(height: 12),

            // 3. MOCHILA / ITENS (USO FREQUENTE — ACIMA DOS SLOTS VAZIOS!)
            // SEÇÃO DE MUNIÇÕES (Seção 8 — Pacotes de 20 = 1 esp.)
            _buildSecaoHeader(
              context,
              titulo: 'Munições (${p.municoes.length})',
              rotuloBotao: '+ Pacote',
              onPressed: () => _abrirDialogAdicionarMunicao(context, cubit),
            ),
            const SizedBox(height: 6),
            if (p.municoes.isEmpty)
              _buildEstadoVazio(
                context,
                'Sem munições (Flechas, Virotes, Pedras ou Balas). Toque em "+ Pacote" para adicionar 20 un. (1 esp.).',
              )
            else
              Card(
                margin: EdgeInsets.zero,
                color: FichaTokens.card(context),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: FichaTokens.border(context)),
                ),
                child: Column(
                  children: p.municoes.map((m) {
                    final armasCompativeis = p.armas
                        .where((a) => a.tipoMunicaoAssociada == m.tipo)
                        .toList();
                    return ListTile(
                      dense: true,
                      title: Text(
                        '${m.nomeExibicao} • ${m.quantidade} un.',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                          color: FichaTokens.textPrimary(context),
                        ),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${m.espacosOcupados} espaço${m.espacosOcupados == 1 ? "" : "s"} (20 un./esp.)',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: FichaTokens.textSecondary(context),
                            ),
                          ),
                          if (armasCompativeis.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Wrap(
                                spacing: 4,
                                runSpacing: 4,
                                children: armasCompativeis.map((a) {
                                  final equipada =
                                      p.municaoEquipadaPara(a)?.id == m.id;
                                  return ChoiceChip(
                                    label: Text(
                                      equipada
                                          ? 'Equipada: ${a.nome}'
                                          : 'Equipar em ${a.nome}',
                                      style: const TextStyle(fontSize: 10.5),
                                    ),
                                    selected: equipada,
                                    visualDensity: VisualDensity.compact,
                                    onSelected: (_) => cubit
                                        .equiparMunicaoNaArma(a.key, m.id),
                                  );
                                }).toList(),
                              ),
                            ),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Usar 1 unidade',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.remove_circle_outline, size: 18),
                            onPressed: () =>
                                cubit.alterarQuantidadeMunicao(m.id, -1),
                          ),
                          IconButton(
                            tooltip: 'Adicionar +20 unidades',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.add_circle_outline, size: 18),
                            onPressed: () =>
                                cubit.alterarQuantidadeMunicao(m.id, 20),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            const SizedBox(height: 16),

            _buildSecaoHeader(
              context,
              titulo: 'Mochila & Itens (${p.itensInventario.length})',
              rotuloBotao: '+ Item',
              onPressed: () => _adicionarItemMochila(context, cubit),
            ),
            const SizedBox(height: 6),
            if (p.itensInventario.isEmpty)
              _buildEstadoVazio(
                context,
                'Mochila vazia. Toque em "+ Item" para registrar equipamentos.',
              )
            else
              Card(
                margin: EdgeInsets.zero,
                color: FichaTokens.card(context),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: FichaTokens.border(context)),
                ),
                child: Column(
                  children: p.itensInventario.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final item = entry.value;
                    final esp = RegrasCargaService.obterEspacoItem(item);
                    return ListTile(
                      dense: true,
                      title: Text(
                        item,
                        style: TextStyle(
                          fontSize: 14,
                          color: FichaTokens.textPrimary(context),
                        ),
                      ),
                      subtitle: Text(
                        '$esp espaço${esp == 1 ? "" : "s"}',
                        style: TextStyle(
                          fontSize: 12,
                          color: FichaTokens.textSecondary(context),
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: FichaTokens.surface(context),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: FichaTokens.border(context),
                              ),
                            ),
                            child: Text(
                              '$esp esp.',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: FichaTokens.textSecondary(context),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Remover item',
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () => cubit.removerItemMochila(idx),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            const SizedBox(height: 14),

            // 4. PROTEÇÕES & ITENS VESTIDOS (COMPACTO — SEM 3 CARDS VAZIOS REPETIDOS)
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Proteções & Vestidos ($slotsUsados/4)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: FichaTokens.textPrimary(context),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Regra de itens vestidos T20 JdA',
                  icon: const Icon(Icons.info_outline_rounded, size: 18),
                  onPressed: () => FichaInfoSheet.mostrar(
                    context,
                    titulo: 'Limite de Itens Vestidos (T20 JdA)',
                    resumo:
                        'Você pode vestir até 4 itens simultaneamente (incluindo sua armadura). Itens adicionais na mochila não concedem bônus passivos.',
                  ),
                ),
              ],
            ),
            Card(
              margin: EdgeInsets.zero,
              color: FichaTokens.card(context),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: FichaTokens.border(context)),
              ),
              child: Column(
                children: [
                  ListTile(
                    dense: true,
                    leading: Icon(
                      Icons.shield_outlined,
                      color: p.armaduraSemProficiencia ? Colors.redAccent : null,
                    ),
                    title: Text(
                      p.ehGolem
                          ? 'Armadura: Chassi de Golem (+2 Def)'
                          : (p.armaduraEquipada != null
                                ? 'Armadura: ${p.armaduraEquipada!.nome}'
                                : 'Armadura: Nenhuma'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: p.armaduraEquipada != null
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Defesa +${p.armaduraEquipada!.bonusDefesaEfetivo} • Pen. -${p.armaduraEquipada!.penalidadeArmaduraEfetiva.abs()} • ${p.armaduraEquipada!.espacosEfetivos} esp.',
                              ),
                              if (p.usaArmaduraPesada || p.armaduraSemProficiencia)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      if (p.usaArmaduraPesada)
                                        _buildTagProtecao(
                                          'Pesada: sem DES na Def • -3m desloc.',
                                          const Color(0xFFB45309),
                                        ),
                                      if (p.armaduraSemProficiencia)
                                        _buildTagProtecao(
                                          'Sem Proficiência (-${p.armaduraEquipada!.penalidadeArmaduraEfetiva.abs()} em FOR/DES)',
                                          const Color(0xFFDC2626),
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          )
                        : null,
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _selecionarArmadura(context, cubit),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    dense: true,
                    leading: Icon(
                      Icons.security_outlined,
                      color: p.escudoSemProficiencia ? Colors.redAccent : null,
                    ),
                    title: Text(
                      p.escudoEquipado != null
                          ? 'Escudo: ${p.escudoEquipado!.nome}'
                          : 'Escudo: Nenhum',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: p.escudoEquipado != null
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Defesa +${p.escudoEquipado!.bonusDefesaEfetivo} • Pen. -${p.escudoEquipado!.penalidadeArmaduraEfetiva.abs()} • ${p.escudoEquipado!.espacosEfetivos} esp.',
                              ),
                              if (p.escudoSemProficiencia ||
                                  p.escudoComDefesaSuspensa)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      if (p.escudoSemProficiencia)
                                        _buildTagProtecao(
                                          'Sem Proficiência (-${p.escudoEquipado!.penalidadeArmaduraEfetiva.abs()} em FOR/DES)',
                                          const Color(0xFFDC2626),
                                        ),
                                      if (p.escudoComDefesaSuspensa)
                                        _buildTagProtecao(
                                          'Defesa suspensa até próximo turno',
                                          const Color(0xFFD97706),
                                        ),
                                    ],
                                  ),
                                ),
                              if (p.armaGolpeEscudo != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: OutlinedButton.icon(
                                    key: const Key('btn_golpear_com_escudo'),
                                    style: OutlinedButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.sports_mma_rounded,
                                      size: 14,
                                    ),
                                    label: Text(
                                      'Golpear com Escudo (${p.armaGolpeEscudo!.dano} • suspende Def)',
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                    onPressed: () async {
                                      final armaEsc = p.armaGolpeEscudo!;
                                      await cubit
                                          .suspenderDefesaEscudoAteProximoTurno();
                                      if (!context.mounted) return;
                                      mostrarDialogoAtaqueArma(
                                        context,
                                        personagem: cubit.personagem,
                                        arma: armaEsc,
                                      );
                                    },
                                  ),
                                ),
                            ],
                          )
                        : null,
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _selecionarEscudo(context, cubit),
                  ),
                  ...p.itensVestidosExtras.map(
                    (it) => Column(
                      children: [
                        const Divider(height: 1),
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.checkroom_outlined),
                          title: Text(
                            it.nome,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text('${it.espacos} esp.'),
                          trailing: IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () =>
                                cubit.removerItemVestidoExtra(it.slotIndex),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (slotsLivres > 0) ...[
                    const Divider(height: 1),
                    ListTile(
                      dense: true,
                      leading: Icon(
                        Icons.add_circle_outline,
                        color: FichaTokens.brandPrimary(context),
                      ),
                      title: Text(
                        'Equipar item vestido ($slotsLivres slot${slotsLivres == 1 ? "" : "s"} livre${slotsLivres == 1 ? "" : "s"})',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: FichaTokens.brandPrimary(context),
                        ),
                      ),
                      onTap: () => _adicionarItemVestidoExtra(context, cubit),
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _abrirDialogAdicionarMunicao(
    BuildContext context,
    FichaCubit cubit,
  ) async {
    TipoMunicao tipo = TipoMunicao.flechas;
    final melhoriasSel = <String>{};
    bool descontarTibares = true;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final precoTotal = FichaCubit.calcularPrecoPacoteMunicao(
            tipo,
            melhorias: melhoriasSel.toList(),
          );
          final precoTotalFmt = precoTotal % 1 == 0
              ? 'T\$ ${precoTotal.toInt()}'
              : 'T\$ ${precoTotal.toStringAsFixed(1)}';
          return AlertDialog(
            title: const Text('Adicionar Pacote de Munição (20 un.)'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: TipoMunicao.values.map((t) {
                      final preco = t.precoPacoteTibares ==
                              t.precoPacoteTibares.roundToDouble()
                          ? 'T\$ ${t.precoPacoteTibares.round()}'
                          : 'T\$ ${t.precoPacoteTibares.toStringAsFixed(1)}';
                      return ChoiceChip(
                        label: Text('${t.nome} ($preco)'),
                        selected: tipo == t,
                        onSelected: (_) => setModalState(() => tipo = t),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Melhoria opcional (preço = metade da arma, não acumula com melhoria equivalente da arma):',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: const [
                      ('CERTEIRA', 'Certeira (+1 Atq)'),
                      ('CRUEL', 'Cruel (+1 Dano)'),
                      ('PRECISA', 'Precisa (+1 Margem)'),
                      ('MACICA', 'Maciça (+1x Crítico)'),
                    ].map((par) {
                      final sel = melhoriasSel.contains(par.$1);
                      return FilterChip(
                        label: Text(par.$2, style: const TextStyle(fontSize: 11)),
                        selected: sel,
                        onSelected: (v) => setModalState(() {
                          if (v) {
                            melhoriasSel.add(par.$1);
                          } else {
                            melhoriasSel.remove(par.$1);
                          }
                        }),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      'Descontar $precoTotalFmt do inventário',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    value: descontarTibares,
                    onChanged: (v) => setModalState(() => descontarTibares = v),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () async {
                  Navigator.of(ctx).pop();
                  await cubit.adicionarPacoteMunicao(
                    tipo,
                    melhorias: melhoriasSel.toList(),
                    descontarTibares: descontarTibares,
                  );
                },
                child: Text(
                  descontarTibares
                      ? 'Comprar ($precoTotalFmt)'
                      : 'Adicionar grátis',
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTagProtecao(String texto, Color cor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cor.withValues(alpha: 0.6)),
      ),
      child: Text(
        texto,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: cor,
        ),
      ),
    );
  }

  Widget _buildSecaoHeader(
    BuildContext context, {
    required String titulo,
    required String rotuloBotao,
    required VoidCallback onPressed,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            titulo,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: FichaTokens.textPrimary(context),
            ),
          ),
        ),
        const SizedBox(width: 8),
        FilledButton.tonal(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            minimumSize: const Size(48, 36),
          ),
          child: Text(rotuloBotao),
        ),
      ],
    );
  }

  Widget _buildMoedaTile({
    Key? key,
    required String sigla,
    required String nome,
    required String valor,
    required Color corBadge,
  }) {
    return Container(
      key: key,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Column(
        children: [
          Text(
            '$sigla • $nome',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: corBadge,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            valor,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEstadoVazio(BuildContext context, String msg) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: FichaTokens.card(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: FichaTokens.border(context)),
      ),
      child: Text(
        msg,
        style: TextStyle(
          fontSize: 13,
          color: FichaTokens.textSecondary(context),
        ),
      ),
    );
  }
}
