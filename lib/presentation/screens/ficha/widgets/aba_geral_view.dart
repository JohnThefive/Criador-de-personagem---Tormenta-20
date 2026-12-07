import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../domain/entities/equipamento/arma.dart';
import '../../../../domain/entities/personagem/efeito_temporario.dart';
import '../../../../domain/entities/personagem/personagem.dart';
import '../../../../domain/services/data_services/call_magias.dart';
import '../../../../domain/services/ficha_services/calculo_ficha_service.dart';
import '../../../../domain/services/powers_service/effect_engine.dart';
import '../../../controllers/ficha_controller/ficha_cubit.dart';
import '../../../controllers/ficha_controller/ficha_state.dart';
import '../../../widgets/app_safe_scaffold.dart';
import 'dialogo_rolagem_dado.dart';
import 'dialogos_ficha.dart';
import 'ficha_tokens.dart';
import 'painel_destaque_classes.dart';

/// Tela principal "Ficha" (Mesa Primeiro):
/// Em 360×800 sem rolar mostra Defesa (com condicional se Caído), Deslocamento,
/// Iniciativa (rolável em 1 toque), RD, 6 atributos e as primeiras Ações Rápidas.
class AbaGeralView extends StatelessWidget {
  const AbaGeralView({super.key});

  Future<void> _editarOutrosDefesa(
    BuildContext context,
    FichaCubit cubit,
    int atual,
  ) async {
    final res = await showDialog<String>(
      context: context,
      builder: (_) => CampoTextoDialog(
        titulo: 'Bônus "Outros" na Defesa',
        valorInicial: '$atual',
        label: 'Modificador diverso na Defesa',
        hint: 'Ex: 2',
        keyboardType: const TextInputType.numberWithOptions(signed: true),
      ),
    );
    if (res != null) {
      cubit.definirOutrosBonusDefesa(int.tryParse(res) ?? 0);
    }
  }

  static String _capitalizarTipo(String raw) {
    if (raw.isEmpty) return raw;
    return raw[0].toUpperCase() + raw.substring(1);
  }

  Future<void> _abrirDetalhesRd(
    BuildContext context,
    FichaCubit cubit,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: FichaTokens.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _SheetDetalhesRd(cubit: cubit),
    );
  }

  Future<void> _editarAtributosBase(
    BuildContext context,
    FichaCubit cubit,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: FichaTokens.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => BlocProvider<FichaCubit>.value(
        value: cubit,
        child: const _SheetEditarAtributosBase(),
      ),
    );
  }

  Future<void> _abrirCatalogoCondicoes(
    BuildContext context,
    FichaCubit cubit,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: FichaTokens.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        maxChildSize: 0.92,
        builder: (_, ctrl) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: FichaTokens.condition(ctx),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Condições',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: FichaTokens.textPrimary(ctx),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                controller: ctrl,
                padding: appListPaddingWithBottomInset(
                  ctx,
                  const EdgeInsets.fromLTRB(16, 4, 16, 20),
                ),
                itemCount: CatalogoCondicoesT20.condicoesPadrao.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, idx) {
                  final cond = CatalogoCondicoesT20.condicoesPadrao[idx];
                  final jaAtiva = cubit.personagem.efeitosTemporarios.any(
                    (e) => e.id == cond.id && e.ativo,
                  );
                  final ehBuff = cond.tipo == TipoEfeitoTemporario.buff;
                  final corTipo = ehBuff
                      ? FichaTokens.trained(ctx)
                      : FichaTokens.condition(ctx);
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 4,
                    ),
                    leading: CircleAvatar(
                      backgroundColor: corTipo.withValues(alpha: 0.14),
                      child: Icon(
                        ehBuff
                            ? Icons.trending_up_rounded
                            : Icons.warning_amber_rounded,
                        size: 20,
                        color: corTipo,
                      ),
                    ),
                    title: Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          cond.nome,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: FichaTokens.textPrimary(ctx),
                          ),
                        ),
                        if (cond.possuiModificadorNumerico)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: corTipo.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              cond.resumoModificadores,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: corTipo,
                              ),
                            ),
                          ),
                      ],
                    ),
                    subtitle: Text(
                      cond.descricao,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: FichaTokens.textSecondary(ctx),
                      ),
                    ),
                    trailing: jaAtiva
                        ? Icon(
                            Icons.check_circle_rounded,
                            color: FichaTokens.trained(ctx),
                          )
                        : const Icon(Icons.add_circle_outline_rounded),
                    onTap: () {
                      if (!jaAtiva) {
                        cubit.adicionarEfeitoTemporario(cond);
                      }
                      Navigator.pop(ctx);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editarDeslocamento(
    BuildContext context,
    FichaCubit cubit,
    Personagem p,
  ) async {
    final res = await showDialog<String>(
      context: context,
      builder: (_) => CampoTextoDialog(
        titulo: 'Deslocamento Base (metros)',
        valorInicial: p.deslocamentoBaseMetros % 1 == 0
            ? '${p.deslocamentoBaseMetros.toInt()}'
            : '${p.deslocamentoBaseMetros}',
        label: 'Deslocamento em metros (ex: 9, 12, 10.5)',
        hint: 'Sugestão racial: ${p.deslocamentoRacialSugeridoFormatado}',
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
      ),
    );
    if (res != null) {
      final parsed = double.tryParse(res.replaceAll(',', '.'));
      if (parsed != null) {
        cubit.definirDeslocamentoCustom(parsed);
      }
    }
  }

  Future<void> _rolarAtaqueArma(
    BuildContext context,
    Personagem p,
    Arma arma,
  ) async {
    final cubit = context.read<FichaCubit>();
    if (arma.tipoMunicaoAssociada != null) {
      final consumiu = await cubit.consumirMunicaoArma(arma);
      if (!consumiu || !context.mounted) return;
    }
    mostrarDialogoAtaqueArma(context, personagem: cubit.personagem, arma: arma);
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FichaCubit, FichaState>(
      builder: (context, state) {
        final cubit = context.read<FichaCubit>();
        final p = state.personagem;
        final compDefesa = CalculoFichaService.detalharDefesaERd(p);
        final iniciativa = CalculoFichaService.detalharPericia(p, 'INICIATIVA');
        final hooksEval = EffectEngine.avaliar(p);
        final magiasRapidas = p.magiasConhecidas
            .map(BancoDeMagias.getById)
            .where((m) => m.id != 'UNKNOWN')
            .take(3)
            .toList();

        return ListView(
          padding: appListPaddingWithBottomInset(
            context,
            const EdgeInsets.fromLTRB(12, 10, 12, 24),
          ),
          children: [
            // 1. CARDS DE COMBATE 2×2 (ESTILO RICH GRADIENT COMO O CD DE MAGIA)
            Row(
              children: [
                Expanded(
                  child: _buildMetricaCombate(
                    context,
                    rotulo: 'DEFESA',
                    valor: '${p.defesaFinal}',
                    subtitulo: p.detalheDefesaCondicional ?? 'Toque p/ detalhes',
                    icone: Icons.shield_rounded,
                    iconeAcao: Icons.info_outline_rounded,
                    gradiente: p.estaCaido
                        ? const [Color(0xFF92400E), Color(0xFFD97706)]
                        : const [Color(0xFF1E3A8A), Color(0xFF2563EB)],
                    onTap: () => FichaInfoSheet.mostrar(
                      context,
                      titulo: 'Composição da Defesa',
                      resumo: 'Defesa base usada para evitar ataques.',
                      valorFinal: '${compDefesa.defesaFinal}',
                      parcelas: compDefesa.parcelasDefesa,
                      notaRegra: p.estaCaido
                          ? 'Condição Caído ativa: -5 na Defesa contra ataques corpo a corpo (${p.defesaFinal - 5}) e +5 contra ataques à distância (${p.defesaFinal + 5}).'
                          : null,
                      acaoExtra: SizedBox(
                        width: double.infinity,
                        child: FilledButton.tonalIcon(
                          onPressed: () {
                            Navigator.pop(context);
                            _editarOutrosDefesa(
                              context,
                              cubit,
                              p.outrosBonusDefesa,
                            );
                          },
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: Text(
                            'Editar Outros (${p.outrosBonusDefesa >= 0 ? "+${p.outrosBonusDefesa}" : "${p.outrosBonusDefesa}"})',
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMetricaCombate(
                    context,
                    key: const Key('btn_rolar_iniciativa_topo'),
                    rotulo: 'INICIATIVA',
                    valor: iniciativa.totalFormatado,
                    subtitulo: 'Rolar 1d20',
                    icone: Icons.bolt_rounded,
                    iconeAcao: Icons.casino_outlined,
                    gradiente: const [Color(0xFF991B1B), Color(0xFFDC2626)],
                    onTap: () => mostrarDialogoRolagemPericia(
                      context,
                      personagem: p,
                      periciaKey: 'INICIATIVA',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _buildMetricaCombate(
                    context,
                    key: const Key('card_deslocamento_topo'),
                    rotulo: 'DESLOCAMENTO',
                    valor: p.deslocamentoEfetivoFormatado,
                    subtitulo: p.estaCaido
                        ? 'Caído (1,5m)'
                        : (p.sofreReducaoDeslocamentoArmaduraOuCarga
                              ? 'Reduzido (-3m)'
                              : (p.usaDeslocamentoCustomizado
                                    ? 'Editado • Toque'
                                    : 'Base ${p.deslocamentoBaseFormatado}')),
                    icone: Icons.directions_run_rounded,
                    iconeAcao: Icons.edit_outlined,
                    gradiente:
                        (p.estaCaido || p.sofreReducaoDeslocamentoArmaduraOuCarga)
                        ? const [Color(0xFF92400E), Color(0xFFD97706)]
                        : const [Color(0xFF065F46), Color(0xFF059669)],
                    onTap: () => FichaInfoSheet.mostrar(
                      context,
                      titulo: 'Deslocamento',
                      valorFinal: p.deslocamentoEfetivoFormatado,
                      resumo: p.estaCaido
                          ? 'Reduzido para 1,5m enquanto a condição Caído estiver ativa.'
                          : (p.sofreReducaoDeslocamentoArmaduraOuCarga
                                ? 'Base ${p.deslocamentoBaseFormatado} com redução de -3m por armadura pesada ou sobrecarga.'
                                : (p.usaDeslocamentoCustomizado
                                      ? 'Deslocamento customizado (${p.deslocamentoBaseFormatado}). Sugestão racial: ${p.deslocamentoRacialSugeridoFormatado}.'
                                      : 'Base racial de ${p.deslocamentoBaseFormatado}.')),
                      acaoExtra: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: () {
                              Navigator.pop(context);
                              _editarDeslocamento(context, cubit, p);
                            },
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: const Text('Editar Deslocamento'),
                          ),
                          if (p.usaDeslocamentoCustomizado)
                            OutlinedButton.icon(
                              onPressed: () {
                                Navigator.pop(context);
                                cubit.definirDeslocamentoCustom(null);
                              },
                              icon: const Icon(Icons.restore_rounded, size: 18),
                              label: Text(
                                'Restaurar (${p.deslocamentoRacialSugeridoFormatado})',
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Builder(
                    builder: (_) {
                      final rdsResumo = <String>[
                        ...hooksEval.bonusRdTipada.entries.map((e) {
                          final tot = e.value.fold<int>(
                            0,
                            (s, x) => s + x.valor,
                          );
                          return '${_capitalizarTipo(e.key)} $tot';
                        }),
                        ...p.rdsEspecificasCustom.map(
                          (r) => '${r.tipo} ${r.valor}',
                        ),
                      ];
                      final temDetalheRd = rdsResumo.isNotEmpty;
                      final subtituloRd = !temDetalheRd
                          ? 'Toque p/ editar RD'
                          : (rdsResumo.length == 1
                                ? 'RD: ${rdsResumo.first}'
                                : 'RD: ${rdsResumo.first} (+${rdsResumo.length - 1})');
                      return _buildMetricaCombate(
                        context,
                        key: const Key('card_rd_topo'),
                        rotulo: 'REDUÇÃO DE DANO',
                        valor: '${p.rdTotal}',
                        subtitulo: subtituloRd,
                        icone: Icons.security_rounded,
                        iconeAcao: temDetalheRd
                            ? Icons.info_outline_rounded
                            : Icons.edit_outlined,
                        gradiente: const [Color(0xFF78350F), Color(0xFFB45309)],
                        onTap: () => _abrirDetalhesRd(context, cubit),
                      );
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 2. GRADE 3×2 DE ATRIBUTOS (COM BOTÃO DE AJUSTE BASE / AUMENTO DE ATRIBUTO)
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Atributos',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: FichaTokens.textPrimary(context),
                    ),
                  ),
                ),
                TextButton.icon(
                  key: const Key('btn_editar_atributos_base'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  onPressed: () => _editarAtributosBase(context, cubit),
                  icon: const Icon(Icons.tune_rounded, size: 15),
                  label: const Text(
                    'Aumento / Editar',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            GridView.count(
              padding: EdgeInsets.zero,
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.9,
              children: p.atributos.entries.map((entry) {
                final sigla = entry.key;
                final val = p.getValorFinal(sigla);
                final textoVal = val >= 0 ? '+$val' : '$val';
                final corAttr = FichaTokens.corAtributo(context, sigla);
                return Material(
                  color: FichaTokens.card(context),
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => mostrarDialogoRolagemAtributo(
                      context,
                      personagem: p,
                      siglaAtributo: sigla,
                    ),
                    onLongPress: () => _editarAtributosBase(context, cubit),
                    child: Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: corAttr.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(width: 4, color: corAttr),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        sigla,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                          color: corAttr,
                                          letterSpacing: 0.4,
                                        ),
                                      ),
                                      Text(
                                        textoVal,
                                        style: TextStyle(
                                          fontSize: 19,
                                          fontWeight: FontWeight.w900,
                                          color: FichaTokens.textPrimary(
                                            context,
                                          ),
                                          height: 1.1,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Container(
                                    padding: const EdgeInsets.all(5),
                                    decoration: BoxDecoration(
                                      color: corAttr.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(
                                      Icons.casino_outlined,
                                      size: 15,
                                      color: corAttr,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),

            // 2.5 DESTAQUES DE CLASSE (ETAPA 1: BÁRBARO, GUERREIRO, LUTADOR, CAÇADOR, CAVALEIRO, LADINO)
            PainelDestaqueClasses(personagem: p, cubit: cubit),

            // 3. AÇÕES RÁPIDAS (ARMAS, TOGGLES DE COMBATE E MAGIAS)
            Row(
              children: [
                Icon(
                  Icons.flash_on_rounded,
                  size: 18,
                  color: FichaTokens.brandPrimary(context),
                ),
                const SizedBox(width: 6),
                Text(
                  'Ações Rápidas',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: FichaTokens.textPrimary(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Toggles de combate do EffectEngine (Fúria, Ataque Especial, etc.)
            if (hooksEval.togglesCombate.isNotEmpty) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: hooksEval.togglesCombate.map((t) {
                  return FilterChip(
                    label: Text(
                      '${t.nome} (${t.descricaoCurta})',
                      style: const TextStyle(fontSize: 12),
                    ),
                    selected: t.ativo,
                    selectedColor: FichaTokens.brandSurface(context),
                    onSelected: (_) async {
                      int? dano;
                      if (t.id == 'durao') {
                        final valor = await showDialog<String>(
                          context: context,
                          builder: (_) => CampoTextoDialog(
                            titulo: 'Usar Durão',
                            valorInicial: '',
                            label: 'Dano recebido antes da redução',
                            hint: 'Ex: 12',
                            keyboardType: TextInputType.number,
                          ),
                        );
                        dano = int.tryParse(valor ?? '');
                        if (dano == null || dano <= 0 || !context.mounted) return;
                      }
                      await cubit.ativarHook(t.id, danoRecebido: dano);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
            ],

            // Armas equipadas
            if (p.armasEfetivas.isEmpty && magiasRapidas.isEmpty)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: FichaTokens.card(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: FichaTokens.border(context)),
                ),
                child: Text(
                  'Nenhuma arma ou magia cadastrada. Adicione armas na aba Inventário ou magias na aba Magias para agir em 1 toque.',
                  style: TextStyle(
                    fontSize: 13,
                    color: FichaTokens.textSecondary(context),
                  ),
                ),
              )
            else ...[
              ...p.armasEfetivas.take(3).map((arma) {
                final tipoMun = arma.tipoMunicaoAssociada;
                final munEquipada = p.municaoEquipadaPara(arma);
                final lotesCompativeis = tipoMun == null
                    ? const []
                    : p.municoes
                        .where((m) => m.tipo == tipoMun && m.quantidade > 0)
                        .toList();
                final semMunicao = tipoMun != null && munEquipada == null;
                final prev = CalculoFichaService.prepararPreviewAtaqueArma(
                  p,
                  arma,
                );
                return Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  color: FichaTokens.card(context),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: semMunicao
                          ? Colors.redAccent.withValues(alpha: 0.6)
                          : FichaTokens.border(context),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ListTile(
                        dense: true,
                        minVerticalPadding: 8,
                        leading: Icon(
                          tipoMun != null
                              ? Icons.gps_fixed_rounded
                              : Icons.colorize_rounded,
                          color: semMunicao
                              ? Colors.redAccent
                              : FichaTokens.brandPrimary(context),
                        ),
                        title: Text(
                          arma.nome,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                            color: FichaTokens.textPrimary(context),
                          ),
                        ),
                        subtitle: Text(
                          '${prev.formulaDanoCompleta} (${prev.criticoFormatado})'
                          '${tipoMun != null ? (munEquipada != null ? " • ${munEquipada.nomeExibicao}: ${munEquipada.quantidade}" : " • Sem ${tipoMun.nome}!") : ""}',
                          style: TextStyle(
                            fontSize: 12,
                            color: semMunicao
                                ? Colors.redAccent
                                : FichaTokens.textSecondary(context),
                          ),
                        ),
                        trailing: FilledButton.tonalIcon(
                          key: Key('btn_ataque_rapido_${arma.key}'),
                          onPressed: semMunicao
                              ? null
                              : () => _rolarAtaqueArma(context, p, arma),
                          icon: const Icon(Icons.casino_outlined, size: 16),
                          label: Text(semMunicao ? 'Sem mun.' : 'Atacar'),
                        ),
                      ),
                      if (lotesCompativeis.length > 1)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: lotesCompativeis.map((m) {
                                final selecionada = munEquipada?.id == m.id;
                                return ChoiceChip(
                                  key: Key('chip_mun_${arma.key}_${m.id}'),
                                  label: Text(
                                    '${m.nomeExibicao} (${m.quantidade})',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  selected: selecionada,
                                  visualDensity: VisualDensity.compact,
                                  onSelected: (_) =>
                                      cubit.equiparMunicaoNaArma(arma.key, m.id),
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              }),
              ...magiasRapidas.map((magia) {
                final custo = CalculoFichaService.custoBaseMagiaPorCirculo(
                  magia.circulo,
                );
                final podeLancar = !p.punicaoDivinaAtiva && p.pmAtual >= custo;
                return Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  color: FichaTokens.card(context),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: FichaTokens.border(context)),
                  ),
                  child: ListTile(
                    dense: true,
                    minVerticalPadding: 8,
                    leading: Icon(
                      Icons.auto_awesome_rounded,
                      color: FichaTokens.mana(context),
                    ),
                    title: Text(
                      magia.nome,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        color: FichaTokens.textPrimary(context),
                      ),
                    ),
                    subtitle: Text(
                      '${magia.circulo}º Círculo • ${FichaTokens.formatarEscolaMagia(magia.escola)}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: FichaTokens.textSecondary(context),
                      ),
                    ),
                    trailing: FilledButton.tonal(
                      onPressed: podeLancar
                          ? () => cubit.tentarAtivarComPM(
                              custo,
                              nomeAcao: magia.nome,
                            )
                          : null,
                      child: Text('-$custo PM'),
                    ),
                  ),
                );
              }),
            ],
            const SizedBox(height: 12),

            // 4. CONDIÇÕES & EFEITOS TEMPORÁRIOS (VISUAL ENRIQUECIDO DA VERSÃO ANTERIOR)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: FichaTokens.card(context),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: p.efeitosTemporarios.any((e) => e.ativo)
                      ? FichaTokens.condition(context).withValues(alpha: 0.5)
                      : FichaTokens.border(context),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: FichaTokens.condition(context),
                        size: 20,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Condições',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: FichaTokens.textPrimary(context),
                          ),
                        ),
                      ),
                      if (p.efeitosTemporarios.isNotEmpty)
                        TextButton(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: cubit.limparEfeitosTemporarios,
                          child: const Text(
                            'Limpar',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      FilledButton.tonalIcon(
                        key: const Key('btn_condicoes_rapidas'),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          backgroundColor: FichaTokens.conditionSurface(
                            context,
                          ),
                          foregroundColor: FichaTokens.condition(context),
                        ),
                        onPressed: () => _abrirCatalogoCondicoes(context, cubit),
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text(
                          'Condição',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (p.efeitosTemporarios.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 10,
                      ),
                      decoration: BoxDecoration(
                        color: FichaTokens.surface(context),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'Nenhuma condição ativa na cena. Modificadores ativos atualizam Defesa, Perícias e RD automaticamente.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: FichaTokens.textSecondary(context),
                        ),
                      ),
                    )
                  else
                    ...p.efeitosTemporarios.map(
                      (ef) => _CardCondicaoAtiva(
                        efeito: ef,
                        onToggle: () =>
                            cubit.alternarAtivacaoEfeitoTemporario(ef.id),
                        onRemover: () => cubit.removerEfeitoTemporario(ef.id),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // 5. DESCANSO & RECUPERAÇÃO (RUIM, NORMAL, CONFORTÁVEL, LUXUOSO)
            Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                key: const Key('btn_descanso_ficha'),
                borderRadius: BorderRadius.circular(14),
                onTap: () => mostrarModalDescanso(context, cubit, p),
                child: Ink(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0C4A6E), Color(0xFF0369A1)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.nightlight_round,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Descansar e Recuperar',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'Ruim, Normal, Confortável, Luxuoso ou 100%',
                              style: TextStyle(
                                color: Color(0xFFBAE6FD),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: Colors.white,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // 6. RODAPÉ COMPACTO: CARGA COM ⓘ EXPLICANDO SOBRECARGA
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => FichaInfoSheet.mostrar(
                context,
                titulo: 'Capacidade de Carga (T20 JdA)',
                valorFinal: '${p.cargaAtual}/${p.limiteCarga}',
                resumo:
                    'Limite normal = 10 + 2×FOR (${p.limiteCarga} espaços). Acima disso você fica sobrecarregado (-2 penalidade de armadura e -3m deslocamento). O máximo absoluto é 2× o limite (${p.limiteCarga * 2} espaços).',
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: FichaTokens.card(context),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: FichaTokens.border(context)),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.inventory_2_outlined,
                      size: 18,
                      color: p.estaSobrecarregado
                          ? FichaTokens.brandPrimary(context)
                          : FichaTokens.textSecondary(context),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        p.estaSobrecarregado
                            ? 'Carga: ${p.cargaAtual}/${p.limiteCarga} (Sobrecarregado • Máx. ${p.limiteCarga * 2})'
                            : 'Carga: ${p.cargaAtual}/${p.limiteCarga} espaços (Máx. ${p.limiteCarga * 2})',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: p.estaSobrecarregado
                              ? FichaTokens.brandPrimary(context)
                              : FichaTokens.textPrimary(context),
                        ),
                      ),
                    ),
                    Icon(
                      Icons.info_outline_rounded,
                      size: 18,
                      color: FichaTokens.textSecondary(context),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),

            // 7. CARD COMPLETO DE EVOLUÇÃO: SUBIR DE NÍVEL, XP, DESCANSO & MULTICLASSE (LOGO APÓS CARGA)
            CardEvolucaoNivel(
              key: const Key('card_subir_nivel_inicio'),
              personagem: p,
              cubit: cubit,
              keyBotaoSubirNivel: const Key('btn_subir_nivel_inicio'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildMetricaCombate(
    BuildContext context, {
    Key? key,
    required String rotulo,
    required String valor,
    required String subtitulo,
    required IconData icone,
    required IconData iconeAcao,
    required List<Color> gradiente,
    required VoidCallback onTap,
  }) {
    return Container(
      key: key,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradiente,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: gradiente.first.withValues(alpha: 0.22),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
            child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icone, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            rotulo,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.82),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                        Icon(
                          iconeAcao,
                          size: 13,
                          color: Colors.white.withValues(alpha: 0.8),
                        ),
                      ],
                    ),
                    Text(
                      valor,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                        height: 1.1,
                      ),
                    ),
                    Text(
                      subtitulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class _CardCondicaoAtiva extends StatelessWidget {
  final EfeitoTemporario efeito;
  final VoidCallback onToggle;
  final VoidCallback onRemover;

  const _CardCondicaoAtiva({
    required this.efeito,
    required this.onToggle,
    required this.onRemover,
  });

  @override
  Widget build(BuildContext context) {
    final corBadge = switch (efeito.tipo) {
      TipoEfeitoTemporario.buff => FichaTokens.trained(context),
      TipoEfeitoTemporario.debuff => FichaTokens.brandPrimary(context),
      TipoEfeitoTemporario.condicao => FichaTokens.condition(context),
      TipoEfeitoTemporario.nota => FichaTokens.textSecondary(context),
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: efeito.ativo
            ? FichaTokens.card(context)
            : FichaTokens.surface(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: efeito.ativo
              ? corBadge.withValues(alpha: 0.45)
              : FichaTokens.border(context),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            Switch.adaptive(
              value: efeito.ativo,
              activeTrackColor: corBadge,
              onChanged: (_) => onToggle(),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: corBadge.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          efeito.tipo.label.toUpperCase(),
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            color: corBadge,
                          ),
                        ),
                      ),
                      Text(
                        efeito.nome,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          decoration: efeito.ativo
                              ? null
                              : TextDecoration.lineThrough,
                          color: efeito.ativo
                              ? FichaTokens.textPrimary(context)
                              : FichaTokens.textSecondary(context),
                        ),
                      ),
                    ],
                  ),
                  if (efeito.possuiModificadorNumerico)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        efeito.resumoModificadores,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: corBadge,
                        ),
                      ),
                    ),
                  if (efeito.descricao.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        efeito.descricao,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: FichaTokens.textSecondary(context),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Remover condição',
              icon: Icon(
                Icons.close_rounded,
                size: 18,
                color: FichaTokens.textSecondary(context),
              ),
              onPressed: onRemover,
            ),
          ],
        ),
      ),
    );
  }
}


class _SheetDetalhesRd extends StatefulWidget {
  final FichaCubit cubit;

  const _SheetDetalhesRd({required this.cubit});

  @override
  State<_SheetDetalhesRd> createState() => _SheetDetalhesRdState();
}

class _SheetDetalhesRdState extends State<_SheetDetalhesRd> {
  static const List<String> _tiposDanoRd = [
    'Fogo',
    'Frio',
    'Eletricidade',
    'Ácido',
    'Corte',
    'Perfuração',
    'Impacto',
    'Luz',
    'Trevas',
    'Psíquico',
    'Essência',
  ];

  static String _capitalizarTipo(String raw) {
    if (raw.isEmpty) return raw;
    return raw[0].toUpperCase() + raw.substring(1);
  }

  String _tipoSelecionado = _tiposDanoRd.first;
  int _valorNovoRd = 5;
  late final TextEditingController _origemCtrl;

  @override
  void initState() {
    super.initState();
    _origemCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _origemCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insetBottom = MediaQuery.viewInsetsOf(context).bottom;
    return AnimatedPadding(
      padding: EdgeInsets.only(bottom: insetBottom),
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        builder: (sheetCtx, ctrl) => BlocBuilder<FichaCubit, FichaState>(
          bloc: widget.cubit,
          builder: (ctx, state) {
            final p = state.personagem;
            final hooks = EffectEngine.avaliar(p);
            final customRds = p.rdsEspecificasCustom;
            return ListView(
              controller: ctrl,
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
              children: [
                Text(
                  'Redução de Dano (RD)',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: FichaTokens.textPrimary(ctx),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: FichaTokens.surface(ctx),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: FichaTokens.border(ctx)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'RD Geral (todo dano)',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                color: FichaTokens.textPrimary(ctx),
                              ),
                            ),
                            Text(
                              'Total atual: ${p.rdTotal} (base editável: ${p.rdPadrao})',
                              style: TextStyle(
                                fontSize: 12,
                                color: FichaTokens.textSecondary(ctx),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: p.rdPadrao > 0
                            ? () => widget.cubit.definirRdPadrao(p.rdPadrao - 1)
                            : null,
                      ),
                      Text(
                        '${p.rdPadrao}',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline),
                        onPressed: p.rdPadrao < 50
                            ? () => widget.cubit.definirRdPadrao(p.rdPadrao + 1)
                            : null,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'RDs Específicas por Tipo de Dano',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: FichaTokens.textPrimary(ctx),
                  ),
                ),
                const SizedBox(height: 6),
                if (hooks.bonusRdTipada.isEmpty && customRds.isEmpty)
                  Text(
                    'Nenhuma RD específica cadastrada ainda (ex.: Feiticeiro Dracônico — RD 5 Fogo).',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: FichaTokens.textSecondary(ctx),
                    ),
                  ),
                ...hooks.bonusRdTipada.entries.map((entry) {
                  final total = entry.value.fold<int>(
                    0,
                    (s, x) => s + x.valor,
                  );
                  final origens = entry.value.map((x) => x.rotulo).join(', ');
                  return Card(
                    margin: const EdgeInsets.only(bottom: 6),
                    color: const Color(0xFFFFFBEB),
                    child: ListTile(
                      dense: true,
                      leading: const Icon(
                        Icons.verified_user_rounded,
                        color: Color(0xFFB45309),
                        size: 20,
                      ),
                      title: Text(
                        'RD $total contra ${_capitalizarTipo(entry.key)}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text('$origens (Automática)'),
                    ),
                  );
                }),
                ...customRds.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final rd = entry.value;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 6),
                    child: ListTile(
                      dense: true,
                      leading: const Icon(
                        Icons.shield_outlined,
                        color: Color(0xFFB45309),
                        size: 20,
                      ),
                      title: Text(
                        'RD ${rd.valor} contra ${rd.tipo}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: rd.origem.isNotEmpty ? Text(rd.origem) : null,
                      trailing: IconButton(
                        icon: const Icon(
                          Icons.delete_outline,
                          size: 20,
                          color: Colors.red,
                        ),
                        onPressed: () => widget.cubit.removerRdEspecifica(idx),
                      ),
                    ),
                  );
                }),
                const Divider(height: 24),
                Text(
                  'Adicionar RD por Tipo de Dano',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: FichaTokens.textPrimary(ctx),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _tiposDanoRd.map((t) {
                    final sel = _tipoSelecionado == t;
                    return ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(t, style: const TextStyle(fontSize: 12)),
                      selected: sel,
                      onSelected: (_) => setState(() => _tipoSelecionado = t),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Text(
                      'Valor da RD:',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: _valorNovoRd > 1
                          ? () => setState(() => _valorNovoRd--)
                          : null,
                    ),
                    Text(
                      '$_valorNovoRd',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: _valorNovoRd < 50
                          ? () => setState(() => _valorNovoRd++)
                          : null,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _origemCtrl,
                  scrollPadding: const EdgeInsets.only(bottom: 120),
                  decoration: const InputDecoration(
                    labelText: 'Origem / Habilidade (opcional)',
                    hintText: 'Ex: Feiticeiro Dracônico, Anel de Proteção',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const Key('btn_salvar_rd_especifica'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFB45309),
                  ),
                    onPressed: () async {
                      await widget.cubit.adicionarRdEspecifica(
                        tipo: _tipoSelecionado,
                        valor: _valorNovoRd,
                        origem: _origemCtrl.text,
                      );
                      if (mounted) _origemCtrl.clear();
                    },
                    icon: const Icon(Icons.add_moderator_outlined, size: 18),
                    label: Text('Adicionar RD $_valorNovoRd ($_tipoSelecionado)'),
                  ),
                ],
              );
            },
          ),
        ),
      );
    }
  }

class _SheetEditarAtributosBase extends StatelessWidget {
  const _SheetEditarAtributosBase();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FichaCubit, FichaState>(
      builder: (context, state) {
        final cubit = context.read<FichaCubit>();
        final p = state.personagem;

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Aumento de Atributo & Ajustes',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  'Altere o Atributo Base (ex.: poder Aumento de Atributo) ou o modificador "Outros" (itens mágicos, bênçãos). PV, PM, Defesa e Perícias atualizam automaticamente.',
                  style: TextStyle(
                    fontSize: 12,
                    color: FichaTokens.textSecondary(context),
                  ),
                ),
                const SizedBox(height: 12),
                for (final entry in p.atributos.entries) ...[
                  _buildLinhaAtributo(context, cubit, p, entry.key),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildLinhaAtributo(
    BuildContext context,
    FichaCubit cubit,
    Personagem p,
    String sigla,
  ) {
    final baseVal = p.atributos[sigla]?.valor ?? 0;
    final outrosVal = p.obterOutrosBonusAtributo(sigla);
    final finalVal = p.getValorFinal(sigla);
    final cor = FichaTokens.corAtributo(context, sigla);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: FichaTokens.surface(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cor.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(
              color: cor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              children: [
                Text(
                  sigla,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: cor,
                  ),
                ),
                Text(
                  finalVal >= 0 ? '+$finalVal' : '$finalVal',
                  key: Key('valor_final_attr_$sigla'),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: FichaTokens.textPrimary(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Wrap(
              spacing: 12,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Base:',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    IconButton(
                      key: Key('btn_attr_base_menos_$sigla'),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      onPressed: () =>
                          cubit.definirAtributoBase(sigla, baseVal - 1),
                      icon: const Icon(Icons.remove_circle_outline, size: 19),
                    ),
                    Text(
                      '$baseVal',
                      key: Key('texto_attr_base_$sigla'),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    IconButton(
                      key: Key('btn_attr_base_mais_$sigla'),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      onPressed: () =>
                          cubit.definirAtributoBase(sigla, baseVal + 1),
                      icon: const Icon(Icons.add_circle_outline, size: 19),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Outros:',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    IconButton(
                      key: Key('btn_attr_outros_menos_$sigla'),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      onPressed: () => cubit.definirOutrosBonusAtributo(
                        sigla,
                        outrosVal - 1,
                      ),
                      icon: const Icon(Icons.remove_circle_outline, size: 19),
                    ),
                    Text(
                      outrosVal >= 0 ? '+$outrosVal' : '$outrosVal',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    IconButton(
                      key: Key('btn_attr_outros_mais_$sigla'),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      onPressed: () => cubit.definirOutrosBonusAtributo(
                        sigla,
                        outrosVal + 1,
                      ),
                      icon: const Icon(Icons.add_circle_outline, size: 19),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
