import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../domain/entities/magia/magia.dart';
import '../../../../domain/services/data_services/call_magias.dart';
import '../../../../domain/services/ficha_services/calculo_ficha_service.dart';
import '../../../../domain/services/powers_service/aprendizado_magia_service.dart';
import '../../../controllers/ficha_controller/ficha_cubit.dart';
import '../../../controllers/ficha_controller/ficha_state.dart';
import '../../../widgets/app_safe_scaffold.dart';
import 'dialogos_ficha.dart';
import 'ficha_tokens.dart';
import 'modal_catalogo_magias.dart';

class AbaMagiasView extends StatefulWidget {
  const AbaMagiasView({super.key});

  @override
  State<AbaMagiasView> createState() => _AbaMagiasViewState();
}

class _AbaMagiasViewState extends State<AbaMagiasView> {
  int _circuloFiltro = 0; // 0 = Todos
  String _termoBusca = '';
  final TextEditingController _buscaCtrl = TextEditingController();

  @override
  void dispose() {
    _buscaCtrl.dispose();
    super.dispose();
  }

  Future<void> _editarBonusCD(
    BuildContext context,
    FichaCubit cubit,
    int atual,
  ) async {
    final res = await showDialog<String>(
      context: context,
      builder: (_) => CampoTextoDialog(
        titulo: 'Bônus "Outros" na CD de Magia',
        valorInicial: '$atual',
        label: 'Bônus de itens esotéricos, poderes ou parceiros',
        hint: 'Ex: 2',
        keyboardType: const TextInputType.numberWithOptions(signed: true),
      ),
    );
    if (res != null) {
      cubit.definirOutrosBonusCDMagia(int.tryParse(res) ?? 0);
    }
  }

  Future<void> _lancarMagia(
    BuildContext context,
    FichaCubit cubit,
    Magia magia,
    int custoFinal,
  ) async {
    final ok = await cubit.tentarAtivarComPM(custoFinal, nomeAcao: magia.nome);
    if (!context.mounted) return;
    final texto = ok
        ? (custoFinal == 0
              ? '✨ ${magia.nome} conjurada como Truque (0 PM)!'
              : '✨ ${magia.nome} conjurada (-$custoFinal PM)!')
        : (cubit.state.mensagemErro ?? 'PM insuficiente para conjurar!');

    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(texto),
        backgroundColor: ok ? const Color(0xFF1D4ED8) : const Color(0xFFB91C1C),
      ),
    );
  }

  void _abrirDetalhesConjuracao(
    BuildContext context,
    FichaCubit cubit,
    Magia magia,
    int cdTotal,
  ) {
    final custoBase = CalculoFichaService.custoBaseMagiaPorCirculo(magia.circulo);
    final escolaFormatada = FichaTokens.formatarEscolaMagia(magia.escola);

    showModalBottomSheet<void>(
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
        builder: (_, ctrl) => ListView(
          controller: ctrl,
          padding: appListPaddingWithBottomInset(
            ctx,
            const EdgeInsets.fromLTRB(20, 16, 20, 24),
          ),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    magia.nome,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: FichaTokens.textPrimary(ctx),
                    ),
                  ),
                ),
                Chip(
                  label: Text('${magia.circulo}º Círculo • $escolaFormatada'),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _metaChip(
                  ctx,
                  'Execução: ${FichaTokens.formatarExecucaoMagia(magia.execucao.detalhes ?? magia.execucao.tipo)}',
                ),
                _metaChip(
                  ctx,
                  'Alcance: ${FichaTokens.formatarAlcanceMagia(magia.alcance.detalhes ?? magia.alcance.tipo)}',
                ),
                _metaChip(
                  ctx,
                  'Duração: ${magia.duracao.detalhes ?? magia.duracao.tipo}',
                ),
                if (magia.resistencia != null)
                  _metaChip(
                    ctx,
                    'Resistência: ${magia.resistencia!.tipoTeste ?? ""} (CD $cdTotal)',
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              magia.descricao,
              style: TextStyle(
                fontSize: 14,
                height: 1.45,
                color: FichaTokens.textPrimary(ctx),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: FichaTokens.mana(ctx),
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  _lancarMagia(context, cubit, magia, custoBase);
                },
                icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                label: Text('Lançar Base (-$custoBase PM)'),
              ),
            ),
            if (magia.aprimoramentos.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'Aprimoramentos',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: FichaTokens.textPrimary(ctx),
                ),
              ),
              const SizedBox(height: 8),
              ...magia.aprimoramentos.map((ap) {
                final custoTotal = ap.isTruque
                    ? 0
                    : custoBase + ap.custoAdicionalPM;
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  color: FichaTokens.surface(ctx),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              ap.isTruque
                                  ? 'Truque (0 PM)'
                                  : '+${ap.custoAdicionalPM} PM (Total: $custoTotal PM)',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                                color: FichaTokens.mana(ctx),
                              ),
                            ),
                            FilledButton.tonal(
                              onPressed: () {
                                Navigator.pop(ctx);
                                _lancarMagia(context, cubit, magia, custoTotal);
                              },
                              child: Text('Lançar (-$custoTotal PM)'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          ap.descricao,
                          style: TextStyle(
                            fontSize: 13,
                            color: FichaTokens.textSecondary(ctx),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }

  Widget _metaChip(BuildContext context, String texto) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: FichaTokens.surface(context),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: FichaTokens.border(context)),
      ),
      child: Text(
        texto,
        style: TextStyle(
          fontSize: 12,
          color: FichaTokens.textSecondary(context),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FichaCubit, FichaState>(
      buildWhen: (prev, curr) => prev.personagem != curr.personagem,
      builder: (context, state) {
        final cubit = context.read<FichaCubit>();
        final p = state.personagem;
        final cdInfo = CalculoFichaService.detalharCDMagia(p);
        final circuloMax = AprendizadoMagiaService.obterCirculoMaximoPersonagem(
          p,
        );

        final todasConhecidas =
            p.magiasConhecidas
                .map((id) => BancoDeMagias.getById(id))
                .where((m) => m.id != 'UNKNOWN')
                .toList()
              ..sort((a, b) {
                final cmp = a.circulo.compareTo(b.circulo);
                return cmp != 0 ? cmp : a.nome.compareTo(b.nome);
              });

        final circulosDisponiveis = todasConhecidas
            .map((m) => m.circulo)
            .toSet()
            .toList()
          ..sort();

        final magiasFiltradas = todasConhecidas.where((m) {
          if (_circuloFiltro > 0 && m.circulo != _circuloFiltro) return false;
          if (_termoBusca.trim().isNotEmpty) {
            final q = _termoBusca.toLowerCase();
            final esc = FichaTokens.formatarEscolaMagia(m.escola).toLowerCase();
            return m.nome.toLowerCase().contains(q) || esc.contains(q);
          }
          return true;
        }).toList();

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. CARD DE CD DE MAGIA (PRESERVADO + ⓘ)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF1E1B4B), Color(0xFF312E81)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Column(
                              children: [
                                const Text(
                                  'CD MAGIA',
                                  style: TextStyle(
                                    color: Color(0xFFC7D2FE),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  '${cdInfo.cdTotal}',
                                  key: const Key('valor_cd_magia'),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 26,
                                    fontWeight: FontWeight.w900,
                                    height: 1.05,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Teste de Resistência',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  cdInfo.formulaFormatada,
                                  style: const TextStyle(
                                    color: Color(0xFFE0E7FF),
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Mana: ${p.pmAtual}/${p.pmTotal} PM • Até ${circuloMax > 0 ? circuloMax : 1}º Círculo',
                                  style: const TextStyle(
                                    color: Color(0xFF38BDF8),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Editar Outros na CD',
                            icon: const Icon(
                              Icons.edit_outlined,
                              color: Colors.white,
                            ),
                            onPressed: () =>
                                _editarBonusCD(context, cubit, p.outrosBonusCDMagia),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // 2. BUSCA + BOTÃO APRENDER MAGIA
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _buscaCtrl,
                            decoration: InputDecoration(
                              hintText: 'Buscar magia ou escola...',
                              prefixIcon: const Icon(Icons.search, size: 20),
                              filled: true,
                              fillColor: FichaTokens.card(context),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onChanged: (v) => setState(() => _termoBusca = v),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.tonalIcon(
                          onPressed: () => abrirModalCatalogoMagias(
                            context: context,
                            personagem: p,
                            cubit: cubit,
                          ),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Aprender'),
                        ),
                      ],
                    ),

                    if (circulosDisponiveis.length > 1) ...[
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: const Text('Todos'),
                                selected: _circuloFiltro == 0,
                                onSelected: (_) =>
                                    setState(() => _circuloFiltro = 0),
                              ),
                            ),
                            ...circulosDisponiveis.map(
                              (c) => Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(
                                  label: Text('$cº Círculo'),
                                  selected: _circuloFiltro == c,
                                  onSelected: (_) =>
                                      setState(() => _circuloFiltro = c),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),

            // 3. LISTA DE MAGIAS COM RESUMO VISÍVEL E ACENTOS CORRETOS
            if (magiasFiltradas.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          todasConhecidas.isEmpty
                              ? 'Nenhuma magia no grimório.'
                              : 'Nenhuma magia corresponde ao filtro.',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: FichaTokens.textPrimary(context),
                          ),
                        ),
                        const SizedBox(height: 8),
                        FilledButton.tonalIcon(
                          onPressed: () => abrirModalCatalogoMagias(
                            context: context,
                            personagem: p,
                            cubit: cubit,
                          ),
                          icon: const Icon(Icons.auto_stories_rounded),
                          label: const Text('Abrir Catálogo de Magias'),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: appListPaddingWithBottomInset(
                  context,
                  const EdgeInsets.fromLTRB(12, 0, 12, 24),
                ),
                sliver: SliverList.separated(
                  itemCount: magiasFiltradas.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, idx) {
                    final magia = magiasFiltradas[idx];
                    final custo = CalculoFichaService.custoBaseMagiaPorCirculo(
                      magia.circulo,
                    );
                    final temPm = !p.punicaoDivinaAtiva && p.pmAtual >= custo;
                    final escolaFmt = FichaTokens.formatarEscolaMagia(
                      magia.escola,
                    );

                    return Card(
                      margin: EdgeInsets.zero,
                      color: FichaTokens.card(context),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: FichaTokens.border(context)),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _abrirDetalhesConjuracao(
                          context,
                          cubit,
                          magia,
                          cdInfo.cdTotal,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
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
                                          magia.nome,
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w800,
                                            color: FichaTokens.textPrimary(
                                              context,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${magia.circulo}º Círculo • $escolaFmt • Execução: ${magia.execucao.detalhes ?? magia.execucao.tipo} • Alcance: ${magia.alcance.detalhes ?? magia.alcance.tipo}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: FichaTokens.textSecondary(
                                              context,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  FilledButton(
                                    key: Key('btn_lancar_magia_${magia.id}'),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: temPm
                                          ? FichaTokens.mana(context)
                                          : FichaTokens.border(context),
                                      foregroundColor: temPm
                                          ? Colors.white
                                          : FichaTokens.textSecondary(context),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                    ),
                                    onPressed: () =>
                                        _lancarMagia(context, cubit, magia, custo),
                                    child: Text(
                                      temPm
                                          ? 'Lançar (-$custo PM)'
                                          : 'Sem PM ($custo)',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                magia.descricao,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: FichaTokens.textSecondary(context),
                                  height: 1.35,
                                ),
                              ),
                              if (magia.aprimoramentos.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Toque para ver efeito completo e ${magia.aprimoramentos.length} aprimoramento(s)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: FichaTokens.mana(context),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}
