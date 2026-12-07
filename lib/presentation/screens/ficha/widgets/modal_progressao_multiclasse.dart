import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../domain/entities/habilidades_complexas/linhagem_arcanista.dart';
import '../../../../domain/entities/magia/magia.dart';
import '../../../../domain/entities/personagem/classe.dart';
import '../../../../domain/entities/personagem/divindade.dart';
import '../../../../domain/entities/personagem/personagem.dart';
import '../../../../domain/entities/personagem/poder.dart';
import '../../../../domain/services/data_services/call_classes.dart';
import '../../../../domain/services/data_services/call_divindades.dart';
import '../../../../domain/services/data_services/call_magias.dart';
import '../../../../domain/services/data_services/call_poderes.dart';
import '../../../../domain/services/powers_service/aprendizado_magia_service.dart';
import '../../../../helpers/deuses_jpeg.dart';
import '../../../controllers/ficha_controller/ficha_cubit.dart';
import '../../../controllers/ficha_controller/ficha_state.dart';
import '../../../widgets/app_safe_scaffold.dart';
import '../../../widgets/rpg_icon.dart';
import '../../wizard_personagem/selecao_poderes_screen.dart';
import '../../wizard_personagem/widgets/pagina_selecao_magias.dart';
import 'dialog_level_up_wizard.dart';
import 'ficha_tokens.dart';

/// Exibe diálogo informativo sobre as regras de nível e multiclasse em Tormenta 20.
void mostrarInfoNivel(BuildContext context) {
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Progressão & Multiclasse (T20 JdA)'),
      content: const Text(
        'Regras oficiais ao subir de nível ou fazer multiclasse:\n\n'
        '• Nova classe (Nv. 1): ganha habilidades inatas do 1º nível da classe;\n'
        '• PV e PM: recebe os valores de nível subsequente (+PV/nível + CON e +PM/nível);\n'
        '• Perícias e Proficiências: multiclasse NÃO concede perícias nem proficiências iniciais;\n'
        '• Poderes de Classe: liberados a partir do 2º nível na nova classe.',
      ),
      actions: [
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFD32F2F),
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Entendido'),
        ),
      ],
    ),
  );
}

/// Valida se o personagem pode evoluir (respeitando Modo Tabletop e XP) e solicita confirmação.
void verificarEExecutarEvolucao({
  required BuildContext context,
  required Personagem personagem,
  required String nomeClasse,
  required int novoNivelIndividual,
  required int novoNivelTotal,
  required VoidCallback onExecutar,
}) {
  if (personagem.modoTabletopAtivo && !personagem.podeSubirDeNivel) {
    final progresso = personagem.progressoXP;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Evolução Bloqueada (Tabletop)'),
        content: Text(
          'No Modo Tabletop, a subida para o Nível $novoNivelTotal exige permissão do mestre ou ${progresso.xpRestanteParaUpar} XP restantes.\n\n'
          'XP Atual: ${personagem.experienciaAtual} / ${progresso.xpNecessarioProximoNivel} XP.',
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
    return;
  }

  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Confirmar Evolução'),
      content: Text(
        'Subir para o Nível $novoNivelIndividual em $nomeClasse (Nível Total $novoNivelTotal)?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('CANCELAR'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFD32F2F),
            foregroundColor: Colors.white,
          ),
          onPressed: () {
            Navigator.pop(ctx);
            onExecutar();
          },
          child: const Text('CONFIRMAR'),
        ),
      ],
    ),
  );
}

/// Abre o modal responsivo e detalhado de Progressão de Níveis e Multiclasse.
Future<void> mostrarModalProgressaoEMulticlasse(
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
    builder: (_) => _SheetProgressaoEMulticlasse(cubit: cubit),
  );
}

class _SheetProgressaoEMulticlasse extends StatefulWidget {
  final FichaCubit cubit;

  const _SheetProgressaoEMulticlasse({required this.cubit});

  @override
  State<_SheetProgressaoEMulticlasse> createState() =>
      _SheetProgressaoEMulticlasseState();
}

class _SheetProgressaoEMulticlasseState
    extends State<_SheetProgressaoEMulticlasse> {
  String _buscaClasse = '';

  Future<void> _confirmarMulticlasse(
    BuildContext context,
    Personagem p,
    Classe novaCl,
  ) async {
    if (!p.podeSubirDeNivel) return;

    final idLower = novaCl.idClasse.trim().toLowerCase();
    CaminhoDeClasse? caminhoEscolhido;
    Linhagem? linhagemEscolhida;
    final escolhasHooksExtras = <String, dynamic>{};
    final magiasBonusIds = <String>[];
    Poder? poderBonusExtra;
    Divindade? divindadeBonus;
    TipoEnergia? canalizacaoBonus;

    // 1. Arcanista (ou classe com caminhos de nível 1): Caminho + Linhagem obrigatórios
    if (idLower == 'arcanista' || novaCl.caminhosNivel1.length > 1) {
      final escolha = await showDialog<
          ({
            CaminhoDeClasse caminho,
            Linhagem? linhagem,
            String? magiaFeericaId,
            Poder? poderRubro,
          })>(
        context: context,
        builder: (_) => _DialogoCaminhoMulticlasse(classe: novaCl),
      );
      if (escolha == null || !context.mounted) return;
      caminhoEscolhido = escolha.caminho;
      linhagemEscolhida = escolha.linhagem;
      if (escolha.magiaFeericaId != null &&
          escolha.magiaFeericaId!.isNotEmpty) {
        escolhasHooksExtras['linhagem_feerica_magia'] = escolha.magiaFeericaId;
        magiasBonusIds.add(escolha.magiaFeericaId!);
      }
      if (escolha.poderRubro != null) {
        escolhasHooksExtras['linhagem_rubra_poder'] = escolha.poderRubro!.key;
        poderBonusExtra = escolha.poderRubro;
      }
    }

    // 2. Bardo e Druida: escolha obrigatória de 3 escolas de magia (+ devoção p/ Druida)
    if (idLower == 'bardo' || idLower == 'druida') {
      final escolhaEscolas = await showDialog<
          ({List<String> escolas, Divindade? divindade})>(
        context: context,
        builder: (_) => _DialogoEscolasMagiaMulticlasse(
          classe: novaCl,
          personagem: p,
        ),
      );
      if (escolhaEscolas == null || !context.mounted) return;
      escolhasHooksExtras['escolas_magia_$idLower'] = escolhaEscolas.escolas;
      if (escolhaEscolas.divindade != null) {
        divindadeBonus = escolhaEscolas.divindade;
      }
    }

    // 3. Clérigo: devoção / canalização de energia (se ainda não definidas)
    if (idLower == 'clerigo' || idLower == 'clérigo') {
      final precisaDev = p.divindade == null;
      final precisaEnergia =
          p.canalizacaoEnergia == null &&
          (p.divindade == null ||
              p.divindade!.energiaCanalizada == TipoEnergia.qualquer);
      if (precisaDev || precisaEnergia) {
        final escolhaDev = await showDialog<
            ({Divindade? divindade, TipoEnergia? energia})>(
          context: context,
          builder: (_) => _DialogoDevocaoMulticlasse(personagem: p),
        );
        if (escolhaDev == null || !context.mounted) return;
        divindadeBonus = escolhaDev.divindade;
        canalizacaoBonus = escolhaDev.energia;
      }
    }

    if (!context.mounted) return;
    verificarEExecutarEvolucao(
      context: context,
      personagem: p,
      nomeClasse: caminhoEscolhido != null
          ? '${novaCl.nome} (${caminhoEscolhido.nome})'
          : novaCl.nome,
      novoNivelIndividual: 1,
      novoNivelTotal: p.nivelPersonagem + 1,
      onExecutar: () async {
        final resumo = await widget.cubit.adicionarMulticlasseComResumo(
          novaCl,
          caminho: caminhoEscolhido,
          linhagem: linhagemEscolhida,
          escolhasHooksExtras: escolhasHooksExtras.isEmpty
              ? null
              : escolhasHooksExtras,
          magiasBonusIds: magiasBonusIds.isEmpty ? null : magiasBonusIds,
          poderBonusExtra: poderBonusExtra,
          divindadeBonus: divindadeBonus,
          canalizacaoEnergiaBonus: canalizacaoBonus,
        );
        if (context.mounted && resumo != null) {
          Navigator.of(context).pop();
          mostrarDialogLevelUpWizard(
            context: context,
            resumo: resumo,
            cubit: widget.cubit,
          );
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final todasClasses = BancoDeClasses.todas;

    return DraggableScrollableSheet(
      initialChildSize: 0.86,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      expand: false,
      builder: (_, scrollController) => BlocBuilder<FichaCubit, FichaState>(
        bloc: widget.cubit,
        builder: (ctx, state) {
          final p = state.personagem;
          final dist = p.distribuicaoMulticlasse;
          final podeEvoluir = p.podeSubirDeNivel;
          final idsJaPossuidos = p.classes
              .map((c) => c.classeDefinicao.idClasse.toLowerCase())
              .toSet();
          final classesDisponiveis = todasClasses.where((c) {
            if (idsJaPossuidos.contains(c.idClasse.toLowerCase())) return false;
            if (_buscaClasse.trim().isEmpty) return true;
            final q = _buscaClasse.toLowerCase();
            return c.nome.toLowerCase().contains(q) ||
                c.descricaoclasse.toLowerCase().contains(q);
          }).toList();

          return ListView(
            controller: scrollController,
            padding: appListPaddingWithBottomInset(
              ctx,
              const EdgeInsets.fromLTRB(16, 8, 16, 24),
            ),
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.call_split_rounded,
                    color: Color(0xFFB71C1C),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Progressão & Multiclasse (Nv. ${p.nivelPersonagem}/20)',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.info_outline_rounded,
                      color: Color(0xFFB71C1C),
                      size: 20,
                    ),
                    tooltip: 'Regras de Multiclasse',
                    onPressed: () => mostrarInfoNivel(ctx),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 6),

              // Banner de regras oficiais T20 JdA
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                child: const Text(
                  'Regras T20 JdA: ao pegar Nível 1 em uma nova classe, você recebe as habilidades inatas de Nv. 1 e os PV/PM de nível subsequente. Não ganha perícias nem proficiências iniciais; poderes da nova classe liberam a partir do Nv. 2 nela.',
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF991B1B),
                  ),
                ),
              ),
              if (!podeEvoluir && p.nivelPersonagem < 20) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFFCD34D)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.lock_outline_rounded,
                        size: 18,
                        color: Color(0xFFB45309),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Modo Tabletop: evolução e multiclasse bloqueadas até atingir ${p.progressoXP.xpNecessarioProximoNivel} XP ou liberação do Mestre.',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF92400E),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),

              // Resumo atual
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFCBD5E1)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          dist.nomePersonagem,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: const Color(0xFFFCA5A5)),
                          ),
                          child: Text(
                            'Patamar: ${dist.patamar.label} (${dist.patamar.faixaNiveis})',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFFB91C1C),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Nível Total: ${dist.nivelTotal} • PV: ${p.pvTotal} • PM: ${p.pmTotal} • XP: ${p.experienciaAtual}/${p.progressoXP.xpNecessarioProximoNivel}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF334155),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),
              const Text(
                'CLASSES REGISTRADAS',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF475569),
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 8),
              ...List.generate(p.classes.length, (idx) {
                final cl = p.classes[idx];
                final pendentes = cl.poderesPendentes;
                final habsNivelAtual =
                    cl.classeDefinicao.tabelaDeProgressao[cl.nivel] ??
                    const <String>[];
                final ehArcanista =
                    cl.classeDefinicao.idClasse.toLowerCase() == 'arcanista';
                final caminhosNivel1 = cl.classeDefinicao.caminhosNivel1;

                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 17,
                              backgroundColor: const Color(
                                0xFFB71C1C,
                              ).withValues(alpha: 0.1),
                              child: RpgIcon(
                                iconName: cl.classeDefinicao.iconeSvg,
                                size: 18,
                                color: const Color(0xFFB71C1C),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${cl.classeDefinicao.nome}${idx == 0 ? " (Inicial)" : " (Multiclasse)"}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14.5,
                                    ),
                                  ),
                                  if (cl.caminhoEscolhido != null)
                                    Text(
                                      'Caminho: ${cl.caminhoEscolhido!.nome}${cl.linhagemEscolhida != null ? " • ${cl.linhagemEscolhida!.nome}" : ""}',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: Colors.black54,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Text(
                              'Nív ${cl.nivel}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              tooltip: podeEvoluir
                                  ? 'Adquirir nível nesta classe'
                                  : 'Bloqueado no Modo Tabletop',
                              onPressed: podeEvoluir
                                  ? () => verificarEExecutarEvolucao(
                                      context: ctx,
                                      personagem: p,
                                      nomeClasse: cl.classeDefinicao.nome,
                                      novoNivelIndividual: cl.nivel + 1,
                                      novoNivelTotal: p.nivelPersonagem + 1,
                                      onExecutar: () async {
                                        final resumo = await widget.cubit
                                            .subirNivelComResumo(idx);
                                        if (ctx.mounted && resumo != null) {
                                          Navigator.of(ctx).pop();
                                          mostrarDialogLevelUpWizard(
                                            context: ctx,
                                            resumo: resumo,
                                            cubit: widget.cubit,
                                          );
                                        }
                                      },
                                    )
                                  : null,
                              icon: Icon(
                                podeEvoluir
                                    ? Icons.add_circle_outline
                                    : Icons.lock_outline,
                                color: podeEvoluir
                                    ? const Color(0xFFD32F2F)
                                    : Colors.grey,
                              ),
                            ),
                          ],
                        ),
                        if (habsNivelAtual.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            'No Nv. ${cl.nivel} da classe: ${habsNivelAtual.join(", ")}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF475569),
                            ),
                          ),
                        ],
                        // Caminho do Arcanista é definitivo após escolhido
                        if (!ehArcanista && caminhosNivel1.length > 1) ...[
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: caminhosNivel1.map((cam) {
                              final selecionado =
                                  cl.caminhoEscolhido?.nome == cam.nome;
                              return ChoiceChip(
                                selected: selecionado,
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  cam.nome,
                                  style: const TextStyle(fontSize: 11),
                                ),
                                onSelected: (_) => widget.cubit
                                    .definirCaminhoClasse(idx, cam),
                              );
                            }).toList(),
                          ),
                        ],
                        if (cl.nivel >= 2)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () async {
                                Navigator.pop(ctx);
                                final atualizado =
                                    await Navigator.push<Personagem>(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => SelecaoPoderesScreen(
                                          personagem: p,
                                          indiceClasse: idx,
                                        ),
                                      ),
                                    );
                                if (context.mounted && atualizado != null) {
                                  widget.cubit.atualizarPersonagem(atualizado);
                                }
                              },
                              icon: Icon(
                                Icons.auto_fix_high,
                                size: 16,
                                color: pendentes > 0
                                    ? Colors.amber.shade900
                                    : const Color(0xFF1E293B),
                              ),
                              label: Text(
                                pendentes > 0
                                    ? 'Escolher Poderes ($pendentes pendente(s))'
                                    : 'Gerenciar Poderes (${cl.poderesEscolhidos.length}/${cl.nivel - 1})',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                  color: pendentes > 0
                                      ? Colors.amber.shade900
                                      : const Color(0xFF1E293B),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }),

              if (p.nivelPersonagem < 20) ...[
                const Divider(height: 24),
                const Text(
                  'ADQUIRIR NOVA CLASSE — MULTICLASSE (NÍVEL 1)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF475569),
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 38,
                  child: TextField(
                    key: const Key('input_busca_multiclasse'),
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'Filtrar classes disponíveis...',
                      prefixIcon: const Icon(Icons.search, size: 18),
                      isDense: true,
                      filled: true,
                      fillColor: FichaTokens.surface(ctx),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onChanged: (v) => setState(() => _buscaClasse = v),
                  ),
                ),
                const SizedBox(height: 10),
                if (classesDisponiveis.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'Nenhuma outra classe disponível para este filtro.',
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                  )
                else
                  ...classesDisponiveis.map((Classe novaCl) {
                    final regrasMagia =
                        AprendizadoMagiaService.obterRegrasIniciais(
                          novaCl.idClasse,
                        );
                    final habsNv1Nomes =
                        novaCl.tabelaDeProgressao[1] ?? const <String>[];
                    final habsInatasDetalhes = novaCl.habilidadesFixas.entries
                        .where(
                          (e) =>
                              habsNv1Nomes.isEmpty ||
                              habsNv1Nomes.any(
                                (n) =>
                                    n.toLowerCase().contains(
                                      e.key.toLowerCase(),
                                    ) ||
                                    e.key.toLowerCase().contains(
                                      n.toLowerCase(),
                                    ),
                              ),
                        )
                        .toList();

                    return Card(
                      key: Key('card_multiclasse_${novaCl.idClasse}'),
                      margin: const EdgeInsets.only(bottom: 10),
                      color: FichaTokens.card(ctx),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: FichaTokens.border(ctx)),
                      ),
                      child: Theme(
                        data: Theme.of(
                          ctx,
                        ).copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          tilePadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          childrenPadding: const EdgeInsets.fromLTRB(
                            12,
                            0,
                            12,
                            12,
                          ),
                          leading: CircleAvatar(
                            radius: 19,
                            backgroundColor: const Color(
                              0xFF1E3A8A,
                            ).withValues(alpha: 0.1),
                            child: RpgIcon(
                              iconName: novaCl.iconeSvg,
                              size: 20,
                              color: const Color(0xFF1E3A8A),
                            ),
                          ),
                          title: Text(
                            novaCl.nome,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                _pillStat(
                                  '+${novaCl.pvPorNivel} PV (+CON)',
                                  const Color(0xFF991B1B),
                                  const Color(0xFFFEE2E2),
                                ),
                                _pillStat(
                                  '+${novaCl.pmPorNivel} PM',
                                  const Color(0xFF1D4ED8),
                                  const Color(0xFFDBEAFE),
                                ),
                                if (regrasMagia.isConjurador)
                                  _pillStat(
                                    'Magia ${regrasMagia.tipoMagia == "arcana" ? "Arcana" : "Divina"}',
                                    const Color(0xFF6D28D9),
                                    const Color(0xFFEDE9FE),
                                  ),
                              ],
                            ),
                          ),
                          children: [
                            if (novaCl.descricaoclasse.isNotEmpty) ...[
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  novaCl.descricaoclasse,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    height: 1.35,
                                    color: FichaTokens.textSecondary(ctx),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                            ],
                            if (habsNv1Nomes.isNotEmpty) ...[
                              const Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  'Habilidades Inatas de Nível 1:',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12.5,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              if (habsInatasDetalhes.isNotEmpty)
                                ...habsInatasDetalhes.map(
                                  (e) => Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF8FAFC),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: const Color(0xFFE2E8F0),
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            e.key,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 12,
                                              color: Color(0xFF1E3A8A),
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            e.value,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              height: 1.35,
                                              color: Color(0xFF334155),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                )
                              else
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    habsNv1Nomes.join(' • '),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF334155),
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 6),
                            ],
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                key: Key(
                                  'btn_escolher_multiclasse_${novaCl.idClasse}',
                                ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: podeEvoluir
                                      ? const Color(0xFFB71C1C)
                                      : Colors.grey.shade400,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: podeEvoluir
                                    ? () => _confirmarMulticlasse(
                                        ctx,
                                        p,
                                        novaCl,
                                      )
                                    : null,
                                icon: Icon(
                                  podeEvoluir
                                      ? Icons.add_rounded
                                      : Icons.lock_outline_rounded,
                                  size: 18,
                                ),
                                label: Text(
                                  switch (novaCl.idClasse.toLowerCase()) {
                                    'arcanista' =>
                                      'Escolher Caminho e Multiclasse (Arcanista 1)',
                                    'bardo' =>
                                      'Escolher 3 Escolas e Multiclasse (Bardo 1)',
                                    'druida' =>
                                      'Escolher 3 Escolas e Multiclasse (Druida 1)',
                                    'clerigo' || 'clérigo' =>
                                      'Configurar Devoção e Multiclasse (Clérigo 1)',
                                    _ =>
                                      'Adquirir Multiclasse: ${novaCl.nome} 1',
                                  },
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _pillStat(String texto, Color corTexto, Color corFundo) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: corFundo,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        texto,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: corTexto,
        ),
      ),
    );
  }
}

/// Diálogo obrigatório para escolher Caminho (e Linhagem, se Feiticeiro) ao fazer
/// multiclasse para Arcanista (ou outra classe com caminhos de nível 1).
class _DialogoCaminhoMulticlasse extends StatefulWidget {
  final Classe classe;

  const _DialogoCaminhoMulticlasse({required this.classe});

  @override
  State<_DialogoCaminhoMulticlasse> createState() =>
      _DialogoCaminhoMulticlasseState();
}

class _DialogoCaminhoMulticlasseState
    extends State<_DialogoCaminhoMulticlasse> {
  CaminhoDeClasse? _caminhoSel;
  String _linhagemTipo = 'draconica'; // draconica | feerica | rubra
  TipoDanoDraconico _danoDraconico = TipoDanoDraconico.fogo;
  Magia? _magiaFeericaSel;
  Poder? _poderRubroSel;

  @override
  void initState() {
    super.initState();
    if (widget.classe.caminhosNivel1.isNotEmpty) {
      _caminhoSel = widget.classe.caminhosNivel1.first;
    }
  }

  bool get _ehFeiticeiro =>
      _caminhoSel?.nome.trim().toLowerCase() == 'feiticeiro';

  bool get _podeContinuar {
    if (_caminhoSel == null) return false;
    if (_ehFeiticeiro && _linhagemTipo == 'feerica') {
      return _magiaFeericaSel != null;
    }
    if (_ehFeiticeiro && _linhagemTipo == 'rubra') {
      return _poderRubroSel != null;
    }
    return true;
  }

  Linhagem? _construirLinhagem() {
    if (!_ehFeiticeiro) return null;
    return switch (_linhagemTipo) {
      'feerica' => LinhagemFeerica(
        magiaBonusEncantamentoOuIlusao: _magiaFeericaSel?.nome ?? '',
      ),
      'rubra' => LinhagemRubra(),
      _ => LinhagemDraconica(tipoDanoEscolhido: _danoDraconico),
    };
  }

  static String _labelDanoDraconico(TipoDanoDraconico t) => switch (t) {
    TipoDanoDraconico.acido => 'Ácido',
    TipoDanoDraconico.eletricidade => 'Eletricidade',
    TipoDanoDraconico.fogo => 'Fogo',
    TipoDanoDraconico.frio => 'Frio',
  };

  @override
  Widget build(BuildContext context) {
    final caminhos = widget.classe.caminhosNivel1;
    return AlertDialog(
      title: Text(
        'Escolha o Caminho — ${widget.classe.nome}',
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Antes de aprender suas magias, defina o caminho desta classe (escolha definitiva):',
              style: TextStyle(fontSize: 12.5, color: Colors.black54),
            ),
            const SizedBox(height: 10),
            ...caminhos.map((cam) {
              final sel = _caminhoSel?.nome == cam.nome;
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                color: sel ? const Color(0xFFFEF2F2) : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(
                    color: sel
                        ? const Color(0xFFB71C1C)
                        : const Color(0xFFE2E8F0),
                    width: sel ? 1.6 : 1,
                  ),
                ),
                child: InkWell(
                  key: Key('opcao_caminho_${cam.nome.toLowerCase()}'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() => _caminhoSel = cam),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              sel
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_off,
                              size: 18,
                              color: sel
                                  ? const Color(0xFFB71C1C)
                                  : Colors.grey,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                cam.nome,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          cam.descricao,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF475569),
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
            if (_ehFeiticeiro) ...[
              const SizedBox(height: 8),
              const Text(
                'Linhagem Sobrenatural (Feiticeiro):',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('Dracônica'),
                    selected: _linhagemTipo == 'draconica',
                    onSelected: (_) =>
                        setState(() => _linhagemTipo = 'draconica'),
                  ),
                  ChoiceChip(
                    label: const Text('Feérica'),
                    selected: _linhagemTipo == 'feerica',
                    onSelected: (_) =>
                        setState(() => _linhagemTipo = 'feerica'),
                  ),
                  ChoiceChip(
                    label: const Text('Rubra'),
                    selected: _linhagemTipo == 'rubra',
                    onSelected: (_) => setState(() => _linhagemTipo = 'rubra'),
                  ),
                ],
              ),
              if (_linhagemTipo == 'draconica') ...[
                const SizedBox(height: 8),
                const Text(
                  'Tipo de Dano Dracônico:',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: TipoDanoDraconico.values
                      .map(
                        (t) => ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            _labelDanoDraconico(t),
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          selected: _danoDraconico == t,
                          onSelected: (_) =>
                              setState(() => _danoDraconico = t),
                        ),
                      )
                      .toList(),
                ),
              ] else if (_linhagemTipo == 'feerica') ...[
                const SizedBox(height: 8),
                const Text(
                  'Magia Bônus (1º Círculo — Encantamento ou Ilusão):',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                ),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  key: const Key('btn_magia_feerica_multiclasse'),
                  onPressed: () async {
                    final opcoes = BancoDeMagias.todas.where((m) {
                      if (m.circulo != 1) return false;
                      final esc = m.escola.toLowerCase();
                      return esc.contains('encant') ||
                          esc.contains('ilus');
                    }).toList();
                    final sel = await mostrarModalSeletorMagiaDetalhado(
                      context: context,
                      titulo: 'Linhagem Feérica — Magia Bônus',
                      subtitulo:
                          'Escolha 1 magia de 1º círculo de Encantamento ou Ilusão.',
                      opcoes: opcoes,
                      magiaSelecionadaId: _magiaFeericaSel?.id,
                    );
                    if (sel != null && mounted) {
                      setState(() => _magiaFeericaSel = sel);
                    }
                  },
                  icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                  label: Text(
                    _magiaFeericaSel != null
                        ? 'Trocar magia (${_magiaFeericaSel!.nome})'
                        : 'Escolher magia feérica',
                  ),
                ),
              ] else if (_linhagemTipo == 'rubra') ...[
                const SizedBox(height: 8),
                const Text(
                  'Poder da Tormenta (Nível 1):',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                ),
                const SizedBox(height: 6),
                ...BancoDePoderesGerais.poderesTormenta
                    .where(
                      (pod) =>
                          pod.poderesTormentaMinimos <= 1 &&
                          pod.poderesExigidos.isEmpty &&
                          pod.atributosExigidos.isEmpty,
                    )
                    .take(8)
                    .map((pod) {
                      final sel = _poderRubroSel?.key == pod.key;
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          sel
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                          size: 18,
                          color: sel ? const Color(0xFFB71C1C) : Colors.grey,
                        ),
                        title: Text(
                          pod.nome,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          pod.descricao,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11),
                        ),
                        onTap: () => setState(() => _poderRubroSel = pod),
                      );
                    }),
              ],
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('btn_confirmar_caminho_multiclasse'),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFB71C1C),
            foregroundColor: Colors.white,
          ),
          onPressed: !_podeContinuar
              ? null
              : () => Navigator.pop(
                  context,
                  (
                    caminho: _caminhoSel!,
                    linhagem: _construirLinhagem(),
                    magiaFeericaId: _ehFeiticeiro && _linhagemTipo == 'feerica'
                        ? _magiaFeericaSel?.id
                        : null,
                    poderRubro: _ehFeiticeiro && _linhagemTipo == 'rubra'
                        ? _poderRubroSel
                        : null,
                  ),
                ),
          child: const Text('Continuar'),
        ),
      ],
    );
  }
}


/// Diálogo obrigatório para Bardo e Druida escolherem suas 3 escolas de magia
/// (e divindade patrona para Druida, caso ainda não seja devoto) na multiclasse.
class _DialogoEscolasMagiaMulticlasse extends StatefulWidget {
  final Classe classe;
  final Personagem personagem;

  const _DialogoEscolasMagiaMulticlasse({
    required this.classe,
    required this.personagem,
  });

  @override
  State<_DialogoEscolasMagiaMulticlasse> createState() =>
      _DialogoEscolasMagiaMulticlasseState();
}

class _DialogoEscolasMagiaMulticlasseState
    extends State<_DialogoEscolasMagiaMulticlasse> {
  static const _escolas = [
    (
      id: 'abjuracao',
      nome: 'Abjuração',
      desc: 'Proteção, barreiras mágicas e anulação de magias.',
    ),
    (
      id: 'adivinhacao',
      nome: 'Adivinhação',
      desc: 'Detecção, sentidos místicos e visões.',
    ),
    (
      id: 'convocacao',
      nome: 'Convocação',
      desc: 'Invoca aliados, criaturas e obstáculos pelo Éter.',
    ),
    (
      id: 'encantamento',
      nome: 'Encantamento',
      desc: 'Inspira aliados ou controla a mente de inimigos.',
    ),
    (
      id: 'evocacao',
      nome: 'Evocação',
      desc: 'Energia elemental, cura e dano direto.',
    ),
    (
      id: 'ilusao',
      nome: 'Ilusão',
      desc: 'Disfarces, cópias e efeitos ilusórios.',
    ),
    (
      id: 'necromancia',
      nome: 'Necromancia',
      desc: 'Energia negativa, escuridão e drenagem vital.',
    ),
    (
      id: 'transmutacao',
      nome: 'Transmutação',
      desc: 'Altera formas, atributos e propriedades físicas.',
    ),
  ];

  static const _idsDivindadesDruida = {'allihanna', 'megalokk', 'oceano'};

  final List<String> _selecionadas = [];
  Divindade? _divindadeDruidaSel;

  bool get _ehDruida =>
      widget.classe.idClasse.trim().toLowerCase() == 'druida';

  List<String> get _sugeridas => _ehDruida
      ? const ['evocacao', 'abjuracao', 'transmutacao']
      : const ['evocacao', 'abjuracao', 'ilusao'];

  List<Divindade> get _divindadesDruida => BancoDeDivindades.todas
      .where((d) => _idsDivindadesDruida.contains(d.id.toLowerCase()))
      .toList();

  bool get _precisaEscolherDivindadeDruida =>
      _ehDruida && widget.personagem.divindade == null;

  bool get _divindadeIncompativelDruida =>
      _ehDruida &&
      widget.personagem.divindade != null &&
      !_idsDivindadesDruida.contains(
        widget.personagem.divindade!.id.toLowerCase(),
      );

  bool get _podeConfirmar {
    if (_selecionadas.length != 3) return false;
    if (_precisaEscolherDivindadeDruida && _divindadeDruidaSel == null) {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        'Escolas de Magia — ${widget.classe.nome} (${_selecionadas.length}/3)',
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Escolha exatamente 3 escolas que você poderá lançar por esta classe:',
                    style: TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                ),
                TextButton(
                  key: const Key('btn_escolas_sugeridas_multiclasse'),
                  onPressed: () {
                    setState(() {
                      _selecionadas
                        ..clear()
                        ..addAll(_sugeridas);
                    });
                  },
                  child: const Text('Sugeridas'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ..._escolas.map((e) {
              final sel = _selecionadas.contains(e.id);
              return Card(
                margin: const EdgeInsets.only(bottom: 6),
                color: sel ? Colors.deepPurple.shade50 : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(
                    color: sel
                        ? Colors.deepPurple.shade700
                        : Colors.grey.shade300,
                    width: sel ? 1.5 : 1,
                  ),
                ),
                child: InkWell(
                  key: Key('opcao_escola_multiclasse_${e.id}'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    setState(() {
                      if (sel) {
                        _selecionadas.remove(e.id);
                      } else if (_selecionadas.length < 3) {
                        _selecionadas.add(e.id);
                      }
                    });
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          sel
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 18,
                          color: sel ? Colors.deepPurple.shade700 : Colors.grey,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                e.nome,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                e.desc,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.black54,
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
            }),
            if (_precisaEscolherDivindadeDruida) ...[
              const Divider(height: 20),
              const Text(
                'Devoção de Druida (Obrigatória no T20 JdA):',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: _divindadesDruida.map((d) {
                  final sel = _divindadeDruidaSel?.id == d.id;
                  return ChoiceChip(
                    key: Key('chip_divindade_druida_${d.id}'),
                    avatar: SimboloDivindade(idDivindade: d.id, tamanho: 20),
                    label: Text(d.nome),
                    selected: sel,
                    onSelected: (_) => setState(() => _divindadeDruidaSel = d),
                  );
                }).toList(),
              ),
            ] else if (_divindadeIncompativelDruida) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFCD34D)),
                ),
                child: Text(
                  'Atenção (T20 JdA): Druidas normalmente são devotos de Allihanna, Megalokk ou Oceano (sua divindade atual é ${widget.personagem.divindade!.nome}). Combine com o Mestre.',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF92400E),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('btn_confirmar_escolas_multiclasse'),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFB71C1C),
            foregroundColor: Colors.white,
          ),
          onPressed: !_podeConfirmar
              ? null
              : () => Navigator.pop(
                  context,
                  (
                    escolas: List<String>.from(_selecionadas),
                    divindade: _divindadeDruidaSel,
                  ),
                ),
          child: const Text('Continuar'),
        ),
      ],
    );
  }
}

/// Diálogo para configurar devoção / energia canalizada ao fazer multiclasse em Clérigo.
class _DialogoDevocaoMulticlasse extends StatefulWidget {
  final Personagem personagem;

  const _DialogoDevocaoMulticlasse({required this.personagem});

  @override
  State<_DialogoDevocaoMulticlasse> createState() =>
      _DialogoDevocaoMulticlasseState();
}

class _DialogoDevocaoMulticlasseState
    extends State<_DialogoDevocaoMulticlasse> {
  Divindade? _divSel;
  TipoEnergia? _energiaSel;

  @override
  void initState() {
    super.initState();
    _divSel = widget.personagem.divindade;
    _energiaSel = widget.personagem.canalizacaoEnergia;
  }

  bool get _exigeEscolhaEnergia {
    if (_divSel == null) return false;
    return _divSel!.energiaCanalizada == TipoEnergia.qualquer &&
        widget.personagem.canalizacaoEnergia == null;
  }

  bool get _podeConfirmar {
    if (widget.personagem.divindade == null && _divSel == null) return false;
    if (_exigeEscolhaEnergia && _energiaSel == null) return false;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final divindades = BancoDeDivindades.todas;
    return AlertDialog(
      title: const Text(
        'Devoção — Clérigo (Multiclasse)',
        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.personagem.divindade == null) ...[
              const Text(
                'Clérigos precisam ser devotos de uma divindade. Escolha seu patrono:',
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: divindades.map((d) {
                  final sel = _divSel?.id == d.id;
                  return ChoiceChip(
                    avatar: SimboloDivindade(idDivindade: d.id, tamanho: 18),
                    label: Text(d.nome, style: const TextStyle(fontSize: 12)),
                    selected: sel,
                    onSelected: (_) => setState(() {
                      _divSel = d;
                      if (d.energiaCanalizada != TipoEnergia.qualquer) {
                        _energiaSel = d.energiaCanalizada;
                      } else {
                        _energiaSel = null;
                      }
                    }),
                  );
                }).toList(),
              ),
            ],
            if (_exigeEscolhaEnergia) ...[
              const SizedBox(height: 12),
              Text(
                'Canalização de Energia (${_divSel!.nome}):',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    avatar: const Icon(
                      Icons.wb_sunny_rounded,
                      size: 16,
                      color: Colors.amber,
                    ),
                    label: const Text('Positiva'),
                    selected: _energiaSel == TipoEnergia.positiva,
                    onSelected: (_) =>
                        setState(() => _energiaSel = TipoEnergia.positiva),
                  ),
                  ChoiceChip(
                    avatar: const Icon(
                      Icons.nightlight_round,
                      size: 16,
                      color: Colors.deepPurple,
                    ),
                    label: const Text('Negativa'),
                    selected: _energiaSel == TipoEnergia.negativa,
                    onSelected: (_) =>
                        setState(() => _energiaSel = TipoEnergia.negativa),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFB71C1C),
            foregroundColor: Colors.white,
          ),
          onPressed: !_podeConfirmar
              ? null
              : () => Navigator.pop(
                  context,
                  (
                    divindade: widget.personagem.divindade == null
                        ? _divSel
                        : null,
                    energia: _energiaSel,
                  ),
                ),
          child: const Text('Continuar'),
        ),
      ],
    );
  }
}
