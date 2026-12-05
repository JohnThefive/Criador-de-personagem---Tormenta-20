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

  Future<void> _editarRdPadrao(
    BuildContext context,
    FichaCubit cubit,
    int atual,
  ) async {
    final res = await showDialog<String>(
      context: context,
      builder: (_) => CampoTextoDialog(
        titulo: 'Redução de Dano (RD)',
        valorInicial: '$atual',
        label: 'RD padrão do personagem',
        hint: 'Ex: 5',
        keyboardType: TextInputType.number,
      ),
    );
    if (res != null) {
      cubit.definirRdPadrao((int.tryParse(res) ?? 0).clamp(0, 99));
    }
  }

  Future<void> _editarOutrosAtributo(
    BuildContext context,
    FichaCubit cubit,
    String sigla,
    int atual,
  ) async {
    final res = await showDialog<String>(
      context: context,
      builder: (_) => CampoTextoDialog(
        titulo: 'Ajustar $sigla (Outros)',
        valorInicial: '$atual',
        label: 'Bônus/penalidade extra em $sigla',
        hint: 'Ex: 1',
        keyboardType: const TextInputType.numberWithOptions(signed: true),
      ),
    );
    if (res != null) {
      cubit.definirOutrosBonusAtributo(sigla, int.tryParse(res) ?? 0);
    }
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
                            ? Icons.auto_awesome_rounded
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

  void _rolarAtaqueArma(BuildContext context, Personagem p, Arma arma) {
    mostrarDialogoAtaqueArma(context, personagem: p, arma: arma);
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
                  child: _buildMetricaCombate(
                    context,
                    rotulo: 'REDUÇÃO DE DANO',
                    valor: '${p.rdTotal}',
                    subtitulo: 'Toque p/ editar RD',
                    icone: Icons.security_rounded,
                    iconeAcao: Icons.edit_outlined,
                    gradiente: const [Color(0xFF78350F), Color(0xFFB45309)],
                    onTap: () => _editarRdPadrao(context, cubit, p.rdPadrao),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 2. GRADE 3×2 DE ATRIBUTOS (COM DESTAQUE POR COR E SEM ESPAÇO VAZIO)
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
                    onLongPress: () => _editarOutrosAtributo(
                      context,
                      cubit,
                      sigla,
                      p.obterOutrosBonusAtributo(sigla),
                    ),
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
              ...p.armasEfetivas.take(3).map(
                (arma) => Card(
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
                      Icons.colorize_rounded,
                      color: FichaTokens.brandPrimary(context),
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
                      'Dano ${arma.dano} (${arma.criticoFormatado}) • ${arma.tipoDano.label}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: FichaTokens.textSecondary(context),
                      ),
                    ),
                    trailing: FilledButton.tonalIcon(
                      onPressed: () => _rolarAtaqueArma(context, p, arma),
                      icon: const Icon(Icons.casino_outlined, size: 16),
                      label: const Text('Atacar'),
                    ),
                  ),
                ),
              ),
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
    return Material(
      key: key,
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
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
