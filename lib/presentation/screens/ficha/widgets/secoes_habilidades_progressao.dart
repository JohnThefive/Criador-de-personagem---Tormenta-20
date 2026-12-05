import 'package:flutter/material.dart';
import '../../../../domain/entities/personagem/personagem.dart';
import '../../../../domain/services/ficha_services/calculo_ficha_service.dart';
import '../../../controllers/ficha_controller/ficha_cubit.dart';
import '../../../widgets/app_safe_scaffold.dart';
import 'dialogos_ficha.dart';
import 'ficha_tokens.dart';

/// Botão compacto (>= 44px área útil) para ativar qualquer poder que consuma PM.
class BotaoAtivarPoderPM extends StatelessWidget {
  final String nomePoder;
  final FichaCubit cubit;

  const BotaoAtivarPoderPM({
    super.key,
    required this.nomePoder,
    required this.cubit,
  });

  Future<void> _abrirSeletorCusto(BuildContext context) async {
    final p = cubit.personagem;
    final custoEscolhido = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Ativar: $nomePoder',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'PM disponível: ${p.pmAtual} / ${p.pmTotal}',
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF0284C7),
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [1, 2, 3, 4, 5, 6].map((custo) {
                  final podePagar = !p.punicaoDivinaAtiva && p.pmAtual >= custo;
                  return ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(84, 44),
                      backgroundColor: podePagar
                          ? const Color(0xFF0284C7)
                          : const Color(0xFFE2E8F0),
                      foregroundColor: podePagar
                          ? Colors.white
                          : const Color(0xFF94A3B8),
                    ),
                    onPressed: () => Navigator.pop(ctx, custo),
                    child: Text(
                      '-$custo PM',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );

    if (custoEscolhido != null && context.mounted) {
      final ok = await cubit.tentarAtivarComPM(
        custoEscolhido,
        nomeAcao: nomePoder,
      );
      if (!context.mounted) return;
      final msg = ok
          ? '$nomePoder ativado (-$custoEscolhido PM)!'
          : (cubit.state.mensagemErro ?? 'PM insuficiente!');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: ok
              ? const Color(0xFF0284C7)
              : const Color(0xFFB91C1C),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Ativar gastando PM',
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _abrirSeletorCusto(context),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 52, minHeight: 44),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFE0F2FE),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF7DD3FC)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.bolt_rounded, size: 15, color: Color(0xFF0369A1)),
                SizedBox(width: 2),
                Text(
                  'PM',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0369A1),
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

/// Seção de Proficiências, Sentidos Especiais, Deslocamento e RDs Diversas.
class SecaoProficienciasEGerais extends StatelessWidget {
  final Personagem personagem;
  final FichaCubit cubit;

  const SecaoProficienciasEGerais({
    super.key,
    required this.personagem,
    required this.cubit,
  });

  static const _catalogoProficiencias = <({String nome, String categoria, String detalhe})>[
    (
      nome: 'Armas Simples',
      categoria: 'Proficiência',
      detalhe: 'Adagas, clavas, lanças, arcos curtos e demais armas simples sem penalidade de -5.',
    ),
    (
      nome: 'Armas Marciais',
      categoria: 'Proficiência',
      detalhe: 'Espadas longas, machados de batalha, arcos longos, montantes e armas de guerra.',
    ),
    (
      nome: 'Armas Exóticas',
      categoria: 'Proficiência',
      detalhe: 'Katana, espada bastarda (1 mão), corrente com cravos, chicote e armas raras.',
    ),
    (
      nome: 'Armas de Fogo',
      categoria: 'Proficiência',
      detalhe: 'Pistolas, mosquetes e armas de pólvora (ex: poder de Bucaneiro ou Proficiência).',
    ),
    (
      nome: 'Armaduras Leves',
      categoria: 'Proficiência',
      detalhe: 'Couro, gibão de peles e couraça sem sofrer penalidade por falta de proficiência.',
    ),
    (
      nome: 'Armaduras Pesadas',
      categoria: 'Proficiência',
      detalhe: 'Brunea, cota de malha, meia-armadura e armadura completa sem penalidade extra.',
    ),
    (
      nome: 'Escudos',
      categoria: 'Proficiência',
      detalhe: 'Permite empunhar escudos leves e pesados mantendo bônus na Defesa sem penalidade extra.',
    ),
    (
      nome: 'Visão na Penumbra',
      categoria: 'Sentido',
      detalhe: 'Enxerga normalmente em áreas de luz fraca (meia-luz), ignorando camuflagem leve.',
    ),
    (
      nome: 'Visão no Escuro',
      categoria: 'Sentido',
      detalhe: 'Enxerga no escuro total em preto e branco (alcance padrão 18m ou conforme a habilidade).',
    ),
    (
      nome: 'Faro',
      categoria: 'Sentido',
      detalhe: 'Percebe inimigos invisíveis ou escondidos em alcance curto pelo olfato.',
    ),
    (
      nome: 'Deslocamento de Escalada',
      categoria: 'Movimentação',
      detalhe: 'Escala superfícies verticais sem precisar de testes rotineiros de Atletismo.',
    ),
    (
      nome: 'Deslocamento de Natação',
      categoria: 'Movimentação',
      detalhe: 'Move-se na água com naturalidade e evita penalidades comuns de combate submerso.',
    ),
    (
      nome: 'Deslocamento de Voo',
      categoria: 'Movimentação',
      detalhe: 'Desloca-se livremente pelo ar conforme a habilidade ou poder concedido.',
    ),
  ];

  static String _detalheItem(String nome) {
    final lower = nome.trim().toLowerCase();
    for (final item in _catalogoProficiencias) {
      if (item.nome.toLowerCase() == lower) return item.detalhe;
    }
    return 'Proficiência, sentido ou característica especial registrada para este personagem (pode vir de raça, poder de classe, poder geral ou acordo com o mestre).';
  }

  Future<void> _adicionarProficienciaPersonalizada(BuildContext context) async {
    final res = await showDialog<String>(
      context: context,
      builder: (_) => const CampoTextoDialog(
        titulo: 'Proficiência ou Sentido Personalizado',
        label: 'Descrição',
        hint: 'Ex: Armas de Fogo (Pistola), Visão no Escuro 18m...',
        textoBotaoConfirmar: 'ADICIONAR',
      ),
    );
    if (res != null && res.trim().isNotEmpty) {
      cubit.adicionarProficienciaExtra(res.trim());
    }
  }

  Future<void> _adicionarProficiencia(
    BuildContext context,
    ResumoProficienciasESentidos resumo,
  ) async {
    final jaPossui = {
      ...resumo.proficienciasClasse.map((e) => e.toLowerCase()),
      ...resumo.proficienciasExtras.map((e) => e.toLowerCase()),
    };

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
              padding: const EdgeInsets.fromLTRB(16, 16, 12, 6),
              child: Row(
                children: [
                  Icon(
                    Icons.verified_user_outlined,
                    color: FichaTokens.brandPrimary(ctx),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Escolher Proficiência ou Sentido',
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: FichaTokens.textPrimary(ctx),
                          ),
                        ),
                        Text(
                          'Selecione da lista oficial (ex: poder de classe/geral) ou adicione personalizado.',
                          style: TextStyle(
                            fontSize: 12,
                            color: FichaTokens.textSecondary(ctx),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                controller: ctrl,
                padding: appListPaddingWithBottomInset(
                  ctx,
                  const EdgeInsets.fromLTRB(16, 4, 16, 16),
                ),
                itemCount: _catalogoProficiencias.length + 1,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, idx) {
                  if (idx == _catalogoProficiencias.length) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _adicionarProficienciaPersonalizada(context);
                        },
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Digitar personalizado...'),
                      ),
                    );
                  }
                  final item = _catalogoProficiencias[idx];
                  final possui = jaPossui.contains(item.nome.toLowerCase());
                  final corCat = item.categoria == 'Proficiência'
                      ? FichaTokens.brandPrimary(ctx)
                      : FichaTokens.mana(ctx);
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 4,
                    ),
                    leading: CircleAvatar(
                      backgroundColor: corCat.withValues(alpha: 0.12),
                      child: Icon(
                        item.categoria == 'Proficiência'
                            ? Icons.shield_outlined
                            : Icons.visibility_outlined,
                        color: corCat,
                        size: 19,
                      ),
                    ),
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            item.nome,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: FichaTokens.textPrimary(ctx),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: corCat.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            item.categoria,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: corCat,
                            ),
                          ),
                        ),
                      ],
                    ),
                    subtitle: Text(
                      item.detalhe,
                      style: TextStyle(
                        fontSize: 12,
                        color: FichaTokens.textSecondary(ctx),
                      ),
                    ),
                    trailing: possui
                        ? Icon(
                            Icons.check_circle_rounded,
                            color: FichaTokens.trained(ctx),
                          )
                        : const Icon(Icons.add_circle_outline_rounded),
                    onTap: possui
                        ? null
                        : () {
                            cubit.adicionarProficienciaExtra(item.nome);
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

  Future<void> _editarDeslocamento(BuildContext context) async {
    final res = await showDialog<String>(
      context: context,
      builder: (_) => CampoTextoDialog(
        titulo: 'Deslocamento Base (metros)',
        valorInicial: personagem.deslocamentoBaseMetros % 1 == 0
            ? '${personagem.deslocamentoBaseMetros.toInt()}'
            : '${personagem.deslocamentoBaseMetros}',
        label: 'Deslocamento em metros (ex: 9, 12, 10.5)',
        hint: 'Sugestão racial: ${personagem.deslocamentoRacialSugeridoFormatado}',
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

  Future<void> _adicionarRdDiversa(BuildContext context) async {
    final res = await showDialog<String>(
      context: context,
      builder: (_) => const CampoTextoDialog(
        titulo: 'Adicionar RD Específica / Diversa',
        label: 'Tipo e valor da Redução de Dano',
        hint: 'Ex: RD 10 Fogo, RD 5 Trevas, RD 5 Corte...',
        textoBotaoConfirmar: 'ADICIONAR',
      ),
    );
    if (res != null) {
      cubit.adicionarRdDiversa(res);
    }
  }

  @override
  Widget build(BuildContext context) {
    final resumo = CalculoFichaService.extrairProficienciasESentidos(
      personagem,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Deslocamento (editável direto aqui também!)
        Material(
          color: FichaTokens.card(context),
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _editarDeslocamento(context),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: FichaTokens.border(context)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: FichaTokens.brandSurface(context),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.directions_run_rounded,
                      color: FichaTokens.brandPrimary(context),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Deslocamento Terrestre',
                          style: TextStyle(
                            fontSize: 12,
                            color: FichaTokens.textSecondary(context),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          resumo.deslocamentoBase,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: FichaTokens.textPrimary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: FichaTokens.textSecondary(context),
                  ),
                ],
              ),
            ),
          ),
        ),

        const SizedBox(height: 12),

        // Proficiências & Características Gerais
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: FichaTokens.card(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: FichaTokens.border(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Proficiências & Sentidos',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: FichaTokens.textPrimary(context),
                      ),
                    ),
                  ),
                  TextButton.icon(
                    key: const Key('btn_adicionar_proficiencia_resumo'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(44, 44),
                    ),
                    onPressed: () => _adicionarProficiencia(context, resumo),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Escolher'),
                  ),
                ],
              ),
              Text(
                'Toque em qualquer item para ver detalhes. Use "Escolher" para adicionar proficiências ganhas por poderes (ex: Armas de Fogo).',
                style: TextStyle(
                  fontSize: 11.5,
                  color: FichaTokens.textSecondary(context),
                ),
              ),
              const SizedBox(height: 10),
              if (resumo.proficienciasClasse.isEmpty &&
                  resumo.proficienciasExtras.isEmpty)
                Text(
                  'Nenhuma proficiência especial registrada.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: FichaTokens.textSecondary(context),
                  ),
                )
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ...resumo.proficienciasClasse.map(
                      (prof) => ActionChip(
                        backgroundColor: FichaTokens.surface(context),
                        side: BorderSide(color: FichaTokens.border(context)),
                        avatar: Icon(
                          Icons.shield_outlined,
                          size: 15,
                          color: FichaTokens.textSecondary(context),
                        ),
                        label: Text(
                          prof,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: FichaTokens.textPrimary(context),
                          ),
                        ),
                        onPressed: () => FichaInfoSheet.mostrar(
                          context,
                          titulo: prof,
                          resumo: _detalheItem(prof),
                          notaRegra: 'Origem: Proficiência base da sua classe.',
                        ),
                      ),
                    ),
                    ...List.generate(resumo.proficienciasExtras.length, (idx) {
                      final extra = resumo.proficienciasExtras[idx];
                      return InputChip(
                        backgroundColor: FichaTokens.brandSurface(context),
                        side: BorderSide(
                          color: FichaTokens.brandPrimary(
                            context,
                          ).withValues(alpha: 0.35),
                        ),
                        label: Text(
                          extra,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: FichaTokens.brandPrimary(context),
                          ),
                        ),
                        onPressed: () => FichaInfoSheet.mostrar(
                          context,
                          titulo: extra,
                          resumo: _detalheItem(extra),
                          notaRegra:
                              'Origem: Proficiência/sentido adicionado por poder ou escolha do jogador.',
                        ),
                        onDeleted: () => cubit.removerProficienciaExtra(idx),
                      );
                    }),
                  ],
                ),
              const Divider(height: 22),
              Text(
                'Sentidos, Imunidades & Movimentação',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: FichaTokens.textPrimary(context),
                ),
              ),
              const SizedBox(height: 6),
              if (resumo.sentidosEDeslocamentosEspeciais.isEmpty)
                Row(
                  children: [
                    Icon(
                      Icons.visibility_outlined,
                      size: 15,
                      color: FichaTokens.textSecondary(context),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Visão comum (sem sentidos especiais raciais detectados). Toque em "Escolher" para adicionar sentidos de poderes ou itens.',
                        style: TextStyle(
                          fontSize: 12,
                          color: FichaTokens.textSecondary(context),
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                )
              else
                ...resumo.sentidosEDeslocamentosEspeciais.map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Icon(
                            Icons.visibility_outlined,
                            size: 15,
                            color: FichaTokens.brandPrimary(context),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: FichaTokens.textPrimary(context),
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Reduções de Dano Diversas
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Reduções de Dano Diversas (RDs)',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        Text(
                          'Resistências elementais ou específicas (fogo, frio, trevas, corte...)',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(44, 44),
                    ),
                    onPressed: () => _adicionarRdDiversa(context),
                    icon: const Icon(Icons.add_moderator_outlined, size: 18),
                    label: const Text('Nova RD'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (resumo.rdsDiversas.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Nenhuma RD diversa cadastrada.',
                    style: TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                  ),
                )
              else
                ...List.generate(resumo.rdsDiversas.length, (idx) {
                  final rd = resumo.rdsDiversas[idx];
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.shield_moon_outlined,
                      color: Color(0xFF0284C7),
                      size: 20,
                    ),
                    title: Text(
                      rd,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    trailing: IconButton(
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      onPressed: () => cubit.removerRdDiversa(idx),
                      icon: const Icon(
                        Icons.delete_outline,
                        size: 19,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
      ],
    );
  }
}

/// Linha do tempo sequencial de Progressão de Personagem (útil para revisão do Mestre e Distinções).
class SecaoProgressaoPersonagem extends StatelessWidget {
  final Personagem personagem;
  final FichaCubit cubit;
  final VoidCallback onGerenciarPoderes;

  const SecaoProgressaoPersonagem({
    super.key,
    required this.personagem,
    required this.cubit,
    required this.onGerenciarPoderes,
  });

  Future<void> _editarNotaNivel(
    BuildContext context,
    EtapaProgressaoNivel etapa,
  ) async {
    final res = await showDialog<String>(
      context: context,
      builder: (_) => CampoTextoDialog(
        titulo: 'Nível ${etapa.nivelPersonagem} — Distinção / Revisão',
        valorInicial: etapa.notaOuDistincao,
        label: 'Poder de distinção, aumento de atributo ou nota do mestre',
        hint: 'Ex: Poder de Distinção Cavaleiro do Corvo, +1 FOR...',
        textoBotaoConfirmar: 'SALVAR',
      ),
    );
    if (res != null) {
      cubit.salvarNotaProgressaoNivel(etapa.nivelPersonagem, res);
    }
  }

  @override
  Widget build(BuildContext context) {
    final etapas = CalculoFichaService.gerarTrilhaProgressao(personagem);
    final dist = personagem.distribuicaoMulticlasse;

    if (etapas.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(
          child: Text('Nenhuma classe registrada para exibir a progressão.'),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // RF10 & RF11 — Visualização da Distribuição dos Níveis e Patamar
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFCBD5E1)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.workspace_premium_rounded,
                    color: Color(0xFFD32F2F),
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Personagem: ${dist.nomePersonagem}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFFFCA5A5)),
                    ),
                    child: Text(
                      'Patamar: ${dist.patamar.label}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFB91C1C),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Nível total: ${dist.nivelTotal} (Faixa ${dist.patamar.faixaNiveis})',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF334155),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Classes:',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF475569),
                ),
              ),
              const SizedBox(height: 4),
              ...dist.classes.map(
                (c) => Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    '- ${c.nomeClasse}: ${c.nivel}${c.ehClasseInicial ? " (Classe Inicial)" : " (Multiclasse)"}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.timeline_rounded,
                color: Color(0xFFD32F2F),
                size: 20,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Progressão cronológica distinguindo o Nível Geral do personagem e o Nível Individual na classe.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF475569)),
                ),
              ),
              TextButton(
                onPressed: onGerenciarPoderes,
                child: const Text('Poderes'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ...etapas.map((etapa) {
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: etapa.novoPatamarAlcancado
                    ? const Color(0xFFF59E0B)
                    : const Color(0xFFE2E8F0),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'NÍVEL ${etapa.nivelPersonagem}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${etapa.nomeClasse} — Nv. ${etapa.nivelNaClasse} na classe${etapa.caminhoEscolhido != null ? " (${etapa.caminhoEscolhido})" : ""}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          Text(
                            'Patamar: ${etapa.patamar.label} • +${etapa.pvAdquiridos} PV / +${etapa.pmAdquiridos} PM',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Anotar distinção ou observação neste nível',
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      onPressed: () => _editarNotaNivel(context, etapa),
                      icon: Icon(
                        etapa.notaOuDistincao.isNotEmpty
                            ? Icons.edit_note_rounded
                            : Icons.note_add_outlined,
                        color: etapa.notaOuDistincao.isNotEmpty
                            ? const Color(0xFFD32F2F)
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
                if (etapa.novoPatamarAlcancado ||
                    etapa.ehAquisicaoNovaMulticlasse) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (etapa.novoPatamarAlcancado)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFBEB),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFFFCD34D)),
                          ),
                          child: Text(
                            'Novo Patamar: ${etapa.patamar.label}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFFB45309),
                            ),
                          ),
                        ),
                      if (etapa.ehAquisicaoNovaMulticlasse)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFFBFDBFE)),
                          ),
                          child: const Text(
                            'Multiclasse (PV subsequente • sem perícias/proficiências iniciais)',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1D4ED8),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                if (etapa.marcosIniciais.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: etapa.marcosIniciais
                        .map(
                          (m) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              m,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF334155),
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ],
                if (etapa.habilidadesDeClasse.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Características da Classe (Nv. ${etapa.nivelNaClasse}): ${etapa.habilidadesDeClasse.join(", ")}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF475569),
                    ),
                  ),
                ],
                if (etapa.nivelNaClasse >= 2) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        etapa.poderEscolhido != null
                            ? Icons.bolt_rounded
                            : Icons.pending_outlined,
                        size: 16,
                        color: etapa.poderEscolhido != null
                            ? const Color(0xFFD32F2F)
                            : const Color(0xFFF59E0B),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          etapa.poderEscolhido != null
                              ? 'Poder escolhido: ${etapa.poderEscolhido!.nome}'
                              : 'Poder de nível pendente de escolha',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: etapa.poderEscolhido != null
                                ? const Color(0xFF0F172A)
                                : const Color(0xFFB45309),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (etapa.notaOuDistincao.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Distinção / Nota: ${etapa.notaOuDistincao}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF92400E),
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: () => cubit.salvarNotaProgressaoNivel(
                            etapa.nivelPersonagem,
                            '',
                          ),
                          child: const Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(
                              Icons.close,
                              size: 16,
                              color: Color(0xFF92400E),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          );
        }),
      ],
    );
  }
}
