import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../domain/entities/magia/magia.dart';
import '../../../../domain/services/data_services/call_magias.dart';
import '../../../../domain/services/ficha_services/calculo_ficha_service.dart';
import '../../../../domain/services/powers_service/aprendizado_magia_service.dart';
import '../../../controllers/ficha_controller/ficha_cubit.dart';
import '../../../controllers/ficha_controller/ficha_state.dart';
import '../../../widgets/app_safe_scaffold.dart';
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
  bool _somenteMemorizadasMago = false;
  final TextEditingController _buscaCtrl = TextEditingController();

  @override
  void dispose() {
    _buscaCtrl.dispose();
    super.dispose();
  }

  Future<void> _abrirDetalhesCdMagia(
    BuildContext context,
    FichaCubit cubit,
    List<Magia> magiasConhecidas,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: FichaTokens.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _SheetCdMagias(
        cubit: cubit,
        magiasConhecidas: magiasConhecidas,
      ),
    );
  }

  Future<void> _lancarMagia(
    BuildContext context,
    FichaCubit cubit,
    Magia magia,
    int custoFinal,
  ) async {
    await cubit.tentarAtivarComPM(custoFinal, nomeAcao: magia.nome);
  }

  Future<void> _alternarMemorizacaoMago(
    BuildContext context,
    FichaCubit cubit,
    Magia magia,
  ) async {
    await cubit.alternarMagiaMemorizadaMago(magia.id);
  }

  void _abrirDetalhesConjuracao(
    BuildContext context,
    FichaCubit cubit,
    Magia magia,
    int cdTotal, {
    bool ehMago = false,
    bool memorizada = false,
  }) {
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
            if (ehMago) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _alternarMemorizacaoMago(context, cubit, magia);
                  },
                  icon: Icon(
                    memorizada
                        ? Icons.bookmark_remove_outlined
                        : Icons.bookmark_add_outlined,
                    size: 18,
                  ),
                  label: Text(
                    memorizada
                        ? 'Remover da Memorização de Hoje'
                        : 'Memorizar do Grimório para Hoje',
                  ),
                ),
              ),
            ],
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

        final ehMago = p.ehMago;
        final memorizadasSet = ehMago
            ? p.magiasMemorizadasMago.toSet()
            : const <String>{};
        final limiteMem = ehMago ? p.limiteMagiasMemorizadasMago : 0;

        final magiasFiltradas = todasConhecidas.where((m) {
          if (ehMago &&
              _somenteMemorizadasMago &&
              !memorizadasSet.contains(m.id)) {
            return false;
          }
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
                    // 1. CARD DE CD DE MAGIA (CUSTOMIZÁVEL POR ESCOLA / TIPO / MAGIA)
                    Builder(
                      builder: (_) {
                        final cdsResumo = p.cdsEspecificasMagia
                            .map(
                              (c) =>
                                  '${c.alvo} ${c.bonus >= 0 ? "+${c.bonus}" : "${c.bonus}"}',
                            )
                            .toList();
                        final lembreteCd = cdsResumo.isEmpty
                            ? null
                            : (cdsResumo.length == 1
                                  ? '✦ ${cdsResumo.first}'
                                  : '✦ ${cdsResumo.first} (+${cdsResumo.length - 1})');
                        return Container(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [
                                Color(0xFF1E1B4B),
                                Color(0xFF312E81),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Material(
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              key: const Key('card_cd_magia_topo'),
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => _abrirDetalhesCdMagia(
                                context,
                                cubit,
                                todasConhecidas,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.14,
                                      ),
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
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
                                          lembreteCd ??
                                              'Mana: ${p.pmAtual}/${p.pmTotal} PM • Até ${circuloMax > 0 ? circuloMax : 1}º Círculo',
                                          style: TextStyle(
                                            color: lembreteCd != null
                                                ? const Color(0xFFFDE68A)
                                                : const Color(0xFF38BDF8),
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    key: const Key('btn_editar_cd_magia'),
                                    tooltip: 'Customizar CD de Magia',
                                    icon: Icon(
                                      lembreteCd != null
                                          ? Icons.auto_awesome_rounded
                                          : Icons.tune_rounded,
                                      color: Colors.white,
                                    ),
                                    onPressed: () => _abrirDetalhesCdMagia(
                                      context,
                                      cubit,
                                      todasConhecidas,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 10),

                    // 1.5 GRIMÓRIO DO MAGO (Arcanista — Caminho Mago)
                    if (ehMago) ...[
                      Container(
                        key: const Key('painel_grimorio_mago'),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: FichaTokens.card(context),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: FichaTokens.mana(context).withValues(alpha: 0.4),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.menu_book_rounded,
                                  size: 20,
                                  color: FichaTokens.mana(context),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Grimório do Mago',
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w800,
                                      color: FichaTokens.textPrimary(context),
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        memorizadasSet.length == limiteMem &&
                                            limiteMem > 0
                                        ? const Color(0xFFDCFCE7)
                                        : FichaTokens.surface(context),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: FichaTokens.border(context),
                                    ),
                                  ),
                                  child: Text(
                                    'Memorizadas: ${memorizadasSet.length}/$limiteMem',
                                    key: const Key('contador_grimorio_mago'),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color:
                                          memorizadasSet.length == limiteMem &&
                                              limiteMem > 0
                                          ? const Color(0xFF166534)
                                          : FichaTokens.textPrimary(context),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Memorize metade das magias do grimório por dia (mín. 1). Toque no marcador de cada magia para preparar.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: FichaTokens.textSecondary(context),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                ChoiceChip(
                                  key: const Key('chip_grimorio_todos'),
                                  label: Text(
                                    'Grimório (${todasConhecidas.length})',
                                  ),
                                  selected: !_somenteMemorizadasMago,
                                  onSelected: (_) => setState(
                                    () => _somenteMemorizadasMago = false,
                                  ),
                                ),
                                ChoiceChip(
                                  key: const Key('chip_grimorio_memorizadas'),
                                  label: Text(
                                    'Memorizadas (${memorizadasSet.length})',
                                  ),
                                  selected: _somenteMemorizadasMago,
                                  onSelected: (_) => setState(
                                    () => _somenteMemorizadasMago = true,
                                  ),
                                ),
                                if (memorizadasSet.isNotEmpty)
                                  TextButton.icon(
                                    onPressed: cubit.limparMemorizacaoMago,
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    icon: const Icon(
                                      Icons.refresh_rounded,
                                      size: 16,
                                    ),
                                    label: const Text('Novo dia'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],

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
                              : (ehMago && _somenteMemorizadasMago
                                    ? 'Nenhuma magia memorizada para hoje.'
                                    : 'Nenhuma magia corresponde ao filtro.'),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: FichaTokens.textPrimary(context),
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (ehMago &&
                            _somenteMemorizadasMago &&
                            todasConhecidas.isNotEmpty)
                          FilledButton.tonalIcon(
                            onPressed: () => setState(
                              () => _somenteMemorizadasMago = false,
                            ),
                            icon: const Icon(Icons.menu_book_rounded),
                            label: const Text('Ver Grimório Completo'),
                          )
                        else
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
                    final isMemorizada =
                        ehMago && memorizadasSet.contains(magia.id);
                    final podeMemorizar =
                        isMemorizada || memorizadasSet.length < limiteMem;
                    final bonusCdEsp = p.bonusCdEspecificoParaMagia(
                      magiaId: magia.id,
                      magiaNome: magia.nome,
                      escola: magia.escola,
                      tipo: magia.tipo,
                    );
                    final cdEfetivaMagia = cdInfo.cdTotal + bonusCdEsp;

                    return Card(
                      margin: EdgeInsets.zero,
                      color: FichaTokens.card(context),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: isMemorizada
                              ? FichaTokens.mana(context)
                              : FichaTokens.border(context),
                          width: isMemorizada ? 1.5 : 1,
                        ),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _abrirDetalhesConjuracao(
                          context,
                          cubit,
                          magia,
                          cdEfetivaMagia,
                          ehMago: ehMago,
                          memorizada: isMemorizada,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (ehMago) ...[
                                    IconButton(
                                      key: Key(
                                        'btn_memorizar_magia_${magia.id}',
                                      ),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(
                                        minWidth: 32,
                                        minHeight: 32,
                                      ),
                                      tooltip: isMemorizada
                                          ? 'Desmemorizar'
                                          : 'Memorizar no dia',
                                      icon: Icon(
                                        isMemorizada
                                            ? Icons.bookmark_rounded
                                            : Icons.bookmark_border_rounded,
                                        color: isMemorizada
                                            ? FichaTokens.mana(context)
                                            : FichaTokens.textSecondary(
                                                context,
                                              ),
                                      ),
                                      onPressed: podeMemorizar
                                          ? () => _alternarMemorizacaoMago(
                                              context,
                                              cubit,
                                              magia,
                                            )
                                          : null,
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 2,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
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
                                            if (bonusCdEsp != 0)
                                              Container(
                                                key: Key(
                                                  'badge_cd_magia_${magia.id}',
                                                ),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 1.5,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: const Color(
                                                    0xFFEEF2FF,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                  border: Border.all(
                                                    color: const Color(
                                                      0xFFC7D2FE,
                                                    ),
                                                  ),
                                                ),
                                                child: Text(
                                                  '✦ CD $cdEfetivaMagia (${bonusCdEsp > 0 ? "+$bonusCdEsp" : "$bonusCdEsp"})',
                                                  style: const TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w800,
                                                    color: Color(0xFF4338CA),
                                                  ),
                                                ),
                                              ),
                                            if (ehMago)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 1.5,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: isMemorizada
                                                      ? FichaTokens.mana(
                                                          context,
                                                        ).withValues(alpha: 0.14)
                                                      : FichaTokens.surface(
                                                          context,
                                                        ),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  isMemorizada
                                                      ? 'Memorizada'
                                                      : 'Grimório',
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w800,
                                                    color: isMemorizada
                                                        ? FichaTokens.mana(
                                                            context,
                                                          )
                                                        : FichaTokens.textSecondary(
                                                            context,
                                                          ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${magia.circulo}º Círculo • $escolaFmt • Execução: ${FichaTokens.formatarExecucaoMagia(magia.execucao.detalhes ?? magia.execucao.tipo)} • Alcance: ${FichaTokens.formatarAlcanceMagia(magia.alcance.detalhes ?? magia.alcance.tipo)}',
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
                                    onPressed: temPm
                                        ? () => _lancarMagia(
                                            context,
                                            cubit,
                                            magia,
                                            custo,
                                          )
                                        : null,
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


class _SheetCdMagias extends StatefulWidget {
  final FichaCubit cubit;
  final List<Magia> magiasConhecidas;

  const _SheetCdMagias({
    required this.cubit,
    required this.magiasConhecidas,
  });

  @override
  State<_SheetCdMagias> createState() => _SheetCdMagiasState();
}

class _SheetCdMagiasState extends State<_SheetCdMagias> {
  static const List<String> _escolasMagia = [
    'Abjuração',
    'Adivinhação',
    'Convocação',
    'Encantamento',
    'Evocação',
    'Ilusão',
    'Necromancia',
    'Transmutação',
  ];

  static const List<String> _tradicoesMagia = [
    'Arcana',
    'Divina',
    'Universal',
  ];

  String _escopoSelecionado = 'escola';
  String _escolaSel = _escolasMagia[3];
  String _tradicaoSel = _tradicoesMagia.first;
  String _magiaAlvoSel = '';
  int _valorNovo = 2;
  late final TextEditingController _magiaNomeCtrl;
  late final TextEditingController _origemCtrl;

  @override
  void initState() {
    super.initState();
    _magiaAlvoSel = widget.magiasConhecidas.isNotEmpty
        ? widget.magiasConhecidas.first.nome
        : '';
    _magiaNomeCtrl = TextEditingController(text: _magiaAlvoSel);
    _origemCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _magiaNomeCtrl.dispose();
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
        initialChildSize: 0.82,
        minChildSize: 0.45,
        maxChildSize: 0.95,
        builder: (sheetCtx, ctrl) => BlocBuilder<FichaCubit, FichaState>(
          bloc: widget.cubit,
          builder: (ctx, state) {
            final p = state.personagem;
            final cdInfo = CalculoFichaService.detalharCDMagia(p);
            final cdsEsp = p.cdsEspecificasMagia;

            return ListView(
              controller: ctrl,
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.auto_awesome_rounded,
                      color: Color(0xFF4338CA),
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'CD de Magias (Base: ${cdInfo.cdTotal})',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: FichaTokens.textPrimary(ctx),
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Text(
                  cdInfo.formulaFormatada,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: FichaTokens.textSecondary(ctx),
                  ),
                ),
                const SizedBox(height: 12),

                // Bônus Geral (todas as magias)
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
                            const Text(
                              'Bônus Geral (Todas as Magias)',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                              ),
                            ),
                            Text(
                              'Itens esotéricos gerais, parceiros ou condições',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: FichaTokens.textSecondary(ctx),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: const Key('btn_cd_geral_menos'),
                        onPressed: () => widget.cubit.definirOutrosBonusCDMagia(
                          p.outrosBonusCDMagia - 1,
                        ),
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                      Text(
                        p.outrosBonusCDMagia >= 0
                            ? '+${p.outrosBonusCDMagia}'
                            : '${p.outrosBonusCDMagia}',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      IconButton(
                        key: const Key('btn_cd_geral_mais'),
                        onPressed: () => widget.cubit.definirOutrosBonusCDMagia(
                          p.outrosBonusCDMagia + 1,
                        ),
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                const Text(
                  'CDs Customizadas (por Escola, Tradição ou Magia)',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                ),
                const SizedBox(height: 6),
                if (cdsEsp.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      'Nenhum modificador específico cadastrado (ex.: +2 em Encantamento, +2 em Bola de Fogo).',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: FichaTokens.textSecondary(ctx),
                      ),
                    ),
                  )
                else
                  ...cdsEsp.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final cd = entry.value;
                    final sinal = cd.bonus >= 0 ? '+${cd.bonus}' : '${cd.bonus}';
                    final escopoLabel = switch (cd.categoria) {
                      'escola' => 'Escola',
                      'tipo' => 'Tradição',
                      _ => 'Magia',
                    };
                    return Card(
                      margin: const EdgeInsets.only(bottom: 6),
                      color: const Color(0xFFEEF2FF),
                      child: ListTile(
                        dense: true,
                        leading: const Icon(
                          Icons.auto_awesome_rounded,
                          color: Color(0xFF4338CA),
                          size: 19,
                        ),
                        title: Text(
                          '${cd.alvo}: $sinal na CD',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                        subtitle: Text(
                          cd.origem.isNotEmpty
                              ? '$escopoLabel • ${cd.origem}'
                              : escopoLabel,
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: IconButton(
                          key: Key('btn_remover_cd_especifica_$idx'),
                          icon: const Icon(Icons.delete_outline, size: 20),
                          onPressed: () =>
                              widget.cubit.removerCdEspecificaMagia(idx),
                        ),
                      ),
                    );
                  }),

                const Divider(height: 24),
                const Text(
                  'Adicionar Modificador de CD',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      key: const Key('chip_cd_escopo_escola'),
                      label: const Text('Por Escola'),
                      selected: _escopoSelecionado == 'escola',
                      onSelected: (_) =>
                          setState(() => _escopoSelecionado = 'escola'),
                    ),
                    ChoiceChip(
                      key: const Key('chip_cd_escopo_tipo'),
                      label: const Text('Arcana / Divina'),
                      selected: _escopoSelecionado == 'tipo',
                      onSelected: (_) =>
                          setState(() => _escopoSelecionado = 'tipo'),
                    ),
                    ChoiceChip(
                      key: const Key('chip_cd_escopo_magia'),
                      label: const Text('Magia Específica'),
                      selected: _escopoSelecionado == 'magia',
                      onSelected: (_) =>
                          setState(() => _escopoSelecionado = 'magia'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                if (_escopoSelecionado == 'escola')
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _escolasMagia
                        .map(
                          (esc) => ChoiceChip(
                            key: Key('chip_cd_escola_$esc'),
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              esc,
                              style: const TextStyle(fontSize: 12),
                            ),
                            selected: _escolaSel == esc,
                            onSelected: (_) => setState(() => _escolaSel = esc),
                          ),
                        )
                        .toList(),
                  )
                else if (_escopoSelecionado == 'tipo')
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _tradicoesMagia
                        .map(
                          (tr) => ChoiceChip(
                            key: Key('chip_cd_tipo_$tr'),
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              tr,
                              style: const TextStyle(fontSize: 12),
                            ),
                            selected: _tradicaoSel == tr,
                            onSelected: (_) =>
                                setState(() => _tradicaoSel = tr),
                          ),
                        )
                        .toList(),
                  )
                else ...[
                  if (widget.magiasConhecidas.isNotEmpty) ...[
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: widget.magiasConhecidas
                          .map(
                            (m) => ChoiceChip(
                              key: Key('chip_cd_magia_${m.id}'),
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                m.nome,
                                style: const TextStyle(fontSize: 12),
                              ),
                              selected: _magiaAlvoSel == m.nome,
                              onSelected: (_) => setState(() {
                                _magiaAlvoSel = m.nome;
                                _magiaNomeCtrl.text = m.nome;
                              }),
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 8),
                  ],
                  TextField(
                    key: const Key('input_cd_magia_nome'),
                    controller: _magiaNomeCtrl,
                    scrollPadding: const EdgeInsets.only(bottom: 120),
                    decoration: const InputDecoration(
                      labelText: 'Nome da magia',
                      hintText: 'Ex: Bola de Fogo, Adaga Mental',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ],
                const SizedBox(height: 12),

                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    const Text(
                      'Modificador na CD:',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(38, 34),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => setState(
                            () => _valorNovo = (_valorNovo - 1).clamp(-10, 20),
                          ),
                          child: const Text('-1'),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            _valorNovo >= 0 ? '+$_valorNovo' : '$_valorNovo',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        OutlinedButton(
                          key: const Key('btn_cd_especifica_mais_1'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(38, 34),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => setState(
                            () => _valorNovo = (_valorNovo + 1).clamp(-10, 20),
                          ),
                          child: const Text('+1'),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('input_cd_especifica_origem'),
                  controller: _origemCtrl,
                  scrollPadding: const EdgeInsets.only(bottom: 120),
                  decoration: const InputDecoration(
                    labelText: 'Origem / Habilidade (opcional)',
                    hintText: 'Ex: Foco em Magia, Linhagem Feérica, Esotérico',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const Key('btn_salvar_cd_especifica'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF4338CA),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _valorNovo == 0
                      ? null
                      : () async {
                          final alvo = switch (_escopoSelecionado) {
                            'escola' => _escolaSel,
                            'tipo' => _tradicaoSel,
                            _ => _magiaNomeCtrl.text.trim(),
                          };
                          if (alvo.isEmpty) return;
                          await widget.cubit.adicionarCdEspecificaMagia(
                            categoria: _escopoSelecionado,
                            alvo: alvo,
                            bonus: _valorNovo,
                            origem: _origemCtrl.text.trim(),
                          );
                          if (mounted) _origemCtrl.clear();
                        },
                  icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                  label: const Text('Adicionar Modificador de CD'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
