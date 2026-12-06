import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../domain/entities/entidade_sessao_lan/sessao_lan_modelos.dart';
import '../../../domain/entities/personagem/personagem.dart';
import '../../../helpers/deuses_jpeg.dart';
import '../../../domain/repositories/i_personagem_repository.dart';
import '../../../domain/services/powers_service/aprendizado_magia_service.dart';
import '../../../domain/services/sessao_lan/sessao_cliente_lan_service.dart';
import '../../../domain/services/sessao_lan/sessao_lan_transport.dart';
import '../../../domain/services/sessao_lan/sessao_loopback_transport.dart';
import '../../controllers/ficha_controller/ficha_cubit.dart';
import '../../controllers/ficha_controller/ficha_state.dart';
import '../../controllers/ficha_controller/sessao_jogador_cubit.dart';
import '../../controllers/ficha_controller/sessao_jogador_state.dart';
import '../../widgets/app_safe_scaffold.dart';

import 'widgets/aba_geral_view.dart';
import 'widgets/aba_habilidades_view.dart';
import 'widgets/aba_inventario_view.dart';
import 'widgets/aba_magias_view.dart';
import 'widgets/aba_mais_view.dart';
import 'widgets/aba_pericias_view.dart';
import 'widgets/aba_sessao_view.dart';
import 'widgets/ficha_banner_evolucao.dart';
import 'widgets/ficha_banner_lembretes_iniciais.dart';
import 'widgets/ficha_cabecalho_widget.dart';
import 'widgets/ficha_tokens.dart';
import 'widgets/mapa_jogador_screen.dart';
import 'widgets/modal_buscador_regras.dart';

/// Tela principal da Ficha do Personagem (Arquitetura "Mesa Primeiro" — 5 destinos fixos).
class FichaScreen extends StatelessWidget {
  final Personagem personagemInicial;
  final IPersonagemRepository? repository;
  final SessaoClienteService? sessaoClienteService;
  final bool usarTransporteLan;
  final VoidCallback? onAbrirMapaMesa;
  final bool forcarAvisoInicial;

  const FichaScreen({
    super.key,
    required this.personagemInicial,
    this.repository,
    this.sessaoClienteService,
    this.usarTransporteLan = false,
    this.onAbrirMapaMesa,
    this.forcarAvisoInicial = false,
  });

  @override
  Widget build(BuildContext context) {
    final gerenciarClienteInterno =
        sessaoClienteService == null && usarTransporteLan;
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) => FichaCubit(
            personagemInicial: personagemInicial,
            repository: repository,
          ),
        ),
        BlocProvider(
          create: (ctx) => SessaoJogadorCubit(
            clienteService:
                sessaoClienteService ??
                (usarTransporteLan
                    ? SessaoClienteLanService()
                    : SessaoLoopbackTransport().cliente),
            lerFichaState: () => ctx.read<FichaCubit>().state,
            disposeClienteAoFechar: gerenciarClienteInterno,
          ),
        ),
      ],
      child: MultiBlocListener(
        listeners: [
          BlocListener<FichaCubit, FichaState>(
            listenWhen: (prev, curr) {
              final p1 = prev.personagem;
              final p2 = curr.personagem;
              return p1.pvAtual != p2.pvAtual ||
                  p1.pvTotal != p2.pvTotal ||
                  p1.pmAtual != p2.pmAtual ||
                  p1.pmTotal != p2.pmTotal ||
                  p1.defesaFinal != p2.defesaFinal ||
                  p1.deslocamentoEfetivoMetros != p2.deslocamentoEfetivoMetros ||
                  p1.efeitosTemporarios != p2.efeitosTemporarios ||
                  p1.punicaoDivinaAtiva != p2.punicaoDivinaAtiva;
            },
            listener: (ctx, state) {
              ctx.read<SessaoJogadorCubit>().sincronizarPersonagemAtual(state);
            },
          ),
          BlocListener<SessaoJogadorCubit, SessaoJogadorState>(
            listenWhen: (prev, curr) =>
                prev.ultimoSnapshot != curr.ultimoSnapshot &&
                curr.ultimoSnapshot != null,
            listener: (ctx, sessaoState) {
              final snap = sessaoState.ultimoSnapshot;
              if (snap == null) return;
              final fichaCubit = ctx.read<FichaCubit>();
              final p = fichaCubit.personagem;
              final meuToken = snap.tokensVisiveis
                  .where((t) => t.id == p.id)
                  .firstOrNull;
              if (meuToken == null) return;
              if (meuToken.pvAtual != p.pvAtual) {
                final deltaPv = meuToken.pvAtual - p.pvAtual;
                if (deltaPv < 0) {
                  fichaCubit.aplicarDano(-deltaPv);
                } else {
                  fichaCubit.curarPV(deltaPv);
                }
              }
              if (!p.punicaoDivinaAtiva && meuToken.pmAtual != p.pmAtual) {
                final deltaPm = meuToken.pmAtual - p.pmAtual;
                if (deltaPm < 0) {
                  fichaCubit.gastarPM(-deltaPm);
                } else {
                  fichaCubit.recuperarPM(deltaPm);
                }
              }
            },
          ),
        ],
        child: _FichaView(
          onAbrirMapaMesa: onAbrirMapaMesa,
          forcarAvisoInicial: forcarAvisoInicial,
        ),
      ),
    );
  }
}

typedef PainelJogadorScreen = FichaScreen;

class _FichaView extends StatefulWidget {
  final VoidCallback? onAbrirMapaMesa;
  final bool forcarAvisoInicial;

  const _FichaView({
    this.onAbrirMapaMesa,
    this.forcarAvisoInicial = false,
  });

  @override
  State<_FichaView> createState() => _FichaViewState();
}

class _FichaViewState extends State<_FichaView> {
  int _abaAtual = 0;
  final ScrollController _navScrollCtrl = ScrollController();
  bool _navPodeRolarEsq = false;
  bool _navPodeRolarDir = false;

  @override
  void initState() {
    super.initState();
    _navScrollCtrl.addListener(_atualizarIndicadoresNav);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _atualizarIndicadoresNav();
      _verificarAvisoInicialFicha();
    });
  }

  Future<void> _verificarAvisoInicialFicha() async {
    if (!mounted) return;
    final cubit = context.read<FichaCubit>();
    if (cubit.personagem.escolhasHooks['aviso_inicial_ficha_visto'] == true) {
      return;
    }
    if (!widget.forcarAvisoInicial && !Navigator.of(context).canPop()) {
      return;
    }
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.shield_outlined, color: Color(0xFFB71C1C)),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Bem-vindo à sua Ficha!',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
              ),
            ),
          ],
        ),
        content: const Text(
          'Habilidades inatas e passivas (como Sentidos Élficos, bônus raciais e atributos) já são aplicadas automaticamente onde possível.\n\n'
          'Porém, esta ficha é livremente editável e personalizável — lembre-se sempre de acompanhar os poderes, custos de PM e condições do seu personagem.\n\n'
          'Seu mestre confia em você para manter sua ficha honesta e atualizada durante o jogo!',
          style: TextStyle(fontSize: 13.5, height: 1.4),
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB71C1C),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              cubit.marcarAvisoInicialFichaVisto();
              Navigator.of(ctx).pop();
            },
            child: const Text('Entendi!'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmarSaidaFicha(BuildContext context) async {
    final sair = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Voltar para a Home?',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: const Text(
          'Tem certeza que deseja sair da ficha e voltar para a tela inicial?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Ficar na Ficha'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB71C1C),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Voltar para Home'),
          ),
        ],
      ),
    );
    if (sair == true && context.mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _navScrollCtrl.removeListener(_atualizarIndicadoresNav);
    _navScrollCtrl.dispose();
    super.dispose();
  }

  void _atualizarIndicadoresNav() {
    if (!mounted || !_navScrollCtrl.hasClients) return;
    final pos = _navScrollCtrl.position;
    final esq = pos.pixels > 4;
    final dir = pos.pixels < (pos.maxScrollExtent - 4);
    if (esq != _navPodeRolarEsq || dir != _navPodeRolarDir) {
      setState(() {
        _navPodeRolarEsq = esq;
        _navPodeRolarDir = dir;
      });
    }
  }

  void _rolarBarraNav(double delta) {
    if (!_navScrollCtrl.hasClients) return;
    final destino = (_navScrollCtrl.offset + delta).clamp(
      0.0,
      _navScrollCtrl.position.maxScrollExtent,
    );
    _navScrollCtrl.animateTo(
      destino,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  void _abrirGlossarioETour(BuildContext context) {
    showModalBottomSheet<void>(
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
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Guia Rápido da Ficha (T20 JdA)',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: FichaTokens.textPrimary(ctx),
              ),
            ),
            const SizedBox(height: 10),
            const _ItemGuia(
              numero: '1',
              titulo: 'PV e PM no topo fixo',
              texto: 'Toque nos números de PV ou PM para aplicar dano, cura ou gasto rápido.',
            ),
            const _ItemGuia(
              numero: '2',
              titulo: '1 toque = Rolar',
              texto: 'Toque em Iniciativa, qualquer Atributo, Arma ou Perícia para rolar direto.',
            ),
            const _ItemGuia(
              numero: '3',
              titulo: 'Ícone ⓘ mostra a conta real',
              texto: 'Defesa, CD de Magia, Perícias e Carga explicam cada bônus do seu herói.',
            ),
            const _ItemGuia(
              numero: '4',
              titulo: 'Legenda de símbolos',
              texto: '✱ Somente treinada  •  🛡 Sofre penalidade de armadura  •  T\$ Tibares.',
            ),
          ],
        ),
      ),
    );
  }

  void _abrirDetalhesIdentidade(BuildContext context, Personagem p) {
    final cubit = context.read<FichaCubit>();
    final resumoClasses = p.classes.isNotEmpty
        ? p.classes.map((c) => '${c.classeDefinicao.nome} ${c.nivel}').join(' / ')
        : 'Sem classe';
    FichaInfoSheet.mostrar(
      context,
      titulo: p.nome,
      resumo:
          '${p.raca?.nome ?? "Sem raça"} • $resumoClasses\n'
          'Origem: ${p.origem?.nome ?? "Nenhuma"} • Devoção: ${p.divindade?.nome ?? "Não devoto"}\n'
          '${p.alinhamento} • ${p.idade} anos • Porte: ${p.tamanho}',
      acaoExtra: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (p.divindade != null) ...[
            Row(
              children: [
                SimboloDivindade(idDivindade: p.divindade!.id, tamanho: 38),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Devoto de ${p.divindade!.nome} — ${p.divindade!.titulo}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: FichaTokens.brandPrimary(context),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          FilledButton.tonalIcon(
            onPressed: () {
              Navigator.pop(context);
              mostrarDialogoIdentidade(context, cubit);
            },
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Editar Identidade'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _confirmarSaidaFicha(context);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: T20SystemUi.estiloFicha,
        child: Scaffold(
        backgroundColor: FichaTokens.surface(context),
        body: Column(
          children: [
            // 1. CABEÇALHO COMPACTO FIXO (PV, PM E CONDIÇÕES ATIVAS SEMPRE VISÍVEIS)
            _buildCabecalhoCompacto(context),

            // 2. BANNERS CONDICIONAIS (EVOLUÇÃO, LEMBRETES DE USO ÚNICO, MINI-MAPA)
            BlocSelector<FichaCubit, FichaState, bool>(
              selector: (state) =>
                  state.personagem.classes.any((c) => c.temPoderPendente) ||
                  AprendizadoMagiaService.calcularMagiasPendentesPersonagem(
                        state.personagem,
                      ) >
                      0,
              builder: (context, temPendente) {
                if (!temPendente) return const SizedBox.shrink();
                return const FichaBannerEvolucao();
              },
            ),
            const FichaBannerLembretesIniciais(),
            BlocBuilder<SessaoJogadorCubit, SessaoJogadorState>(
              buildWhen: (prev, curr) =>
                  prev.estaConectado != curr.estaConectado ||
                  prev.ultimoSnapshot != curr.ultimoSnapshot,
              builder: (context, sessaoState) {
                final snap = sessaoState.ultimoSnapshot;
                if (!sessaoState.estaConectado || snap == null) {
                  return const SizedBox.shrink();
                }
                return _buildMiniBarraLan(context, snap);
              },
            ),

            // 3. CONTEÚDO DA ABA ATIVA
            Expanded(
              child: IndexedStack(
                index: _abaAtual,
                children: const [
                  AbaGeralView(),
                  AbaPericiasView(),
                  AbaHabilidadesView(),
                  AbaMagiasView(),
                  AbaInventarioView(),
                  AbaSessaoView(),
                  AbaMaisView(),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: _buildBarraNavegacao(context),
      ),
    ),
    );
  }

  Widget _buildBarraNavegacao(BuildContext context) {
    const destinos = [
      (
        label: 'Ficha',
        icon: Icons.shield_outlined,
        selectedIcon: Icons.shield_rounded,
      ),
      (
        label: 'Perícias',
        icon: Icons.fact_check_outlined,
        selectedIcon: Icons.fact_check_rounded,
      ),
      (
        label: 'Poderes',
        icon: Icons.military_tech_outlined,
        selectedIcon: Icons.military_tech_rounded,
      ),
      (
        label: 'Magias',
        icon: Icons.auto_awesome_outlined,
        selectedIcon: Icons.auto_awesome_rounded,
      ),
      (
        label: 'Inventário',
        icon: Icons.backpack_outlined,
        selectedIcon: Icons.backpack_rounded,
      ),
      (
        label: 'Sessão',
        icon: Icons.wifi_tethering_outlined,
        selectedIcon: Icons.wifi_tethering_rounded,
      ),
      (
        label: 'Mais',
        icon: Icons.more_horiz_rounded,
        selectedIcon: Icons.menu_open_rounded,
      ),
    ];

    Widget buildItem(int idx) {
      final item = destinos[idx];
      final selecionado = _abaAtual == idx;
      final corAtiva = FichaTokens.brandPrimary(context);
      final corInativa = FichaTokens.textSecondary(context);
      return Semantics(
        selected: selecionado,
        button: true,
        label: item.label,
        child: InkWell(
          key: Key('nav_aba_${item.label.toLowerCase()}'),
          onTap: () => setState(() => _abaAtual = idx),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: selecionado
                        ? FichaTokens.brandSurface(context)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    selecionado ? item.selectedIcon : item.icon,
                    size: 21,
                    color: selecionado ? corAtiva : corInativa,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: selecionado ? FontWeight.w800 : FontWeight.w600,
                    color: selecionado ? corAtiva : corInativa,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Material(
      color: FichaTokens.card(context),
      elevation: 8,
      child: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: FichaTokens.border(context))),
        ),
        child: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 470) {
                return Row(
                  children: List.generate(
                    destinos.length,
                    (i) => Expanded(child: buildItem(i)),
                  ),
                );
              }
              return Stack(
                alignment: Alignment.center,
                children: [
                  SingleChildScrollView(
                    controller: _navScrollCtrl,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      children: List.generate(
                        destinos.length,
                        (i) => ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 66),
                          child: buildItem(i),
                        ),
                      ),
                    ),
                  ),
                  if (_navPodeRolarEsq)
                    Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      child: _buildIndicadorScrollNav(
                        context,
                        paraEsquerda: true,
                      ),
                    ),
                  if (_navPodeRolarDir)
                    Positioned(
                      right: 0,
                      top: 0,
                      bottom: 0,
                      child: _buildIndicadorScrollNav(
                        context,
                        paraEsquerda: false,
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildIndicadorScrollNav(
    BuildContext context, {
    required bool paraEsquerda,
  }) {
    final corFundo = FichaTokens.card(context);
    return GestureDetector(
      key: Key(paraEsquerda ? 'nav_scroll_esq' : 'nav_scroll_dir'),
      onTap: () => _rolarBarraNav(paraEsquerda ? -140 : 140),
      child: Container(
        width: 34,
        alignment: paraEsquerda ? Alignment.centerLeft : Alignment.centerRight,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: paraEsquerda ? Alignment.centerLeft : Alignment.centerRight,
            end: paraEsquerda ? Alignment.centerRight : Alignment.centerLeft,
            colors: [corFundo, corFundo.withValues(alpha: 0.85), corFundo.withValues(alpha: 0.0)],
          ),
        ),
        child: Container(
          margin: EdgeInsets.only(
            left: paraEsquerda ? 2 : 0,
            right: paraEsquerda ? 0 : 2,
          ),
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: FichaTokens.brandSurface(context),
            shape: BoxShape.circle,
            border: Border.all(
              color: FichaTokens.brandPrimary(context).withValues(alpha: 0.35),
            ),
          ),
          child: Icon(
            paraEsquerda
                ? Icons.chevron_left_rounded
                : Icons.chevron_right_rounded,
            size: 16,
            color: FichaTokens.brandPrimary(context),
          ),
        ),
      ),
    );
  }

  Widget _buildCabecalhoCompacto(BuildContext context) {
    return BlocBuilder<FichaCubit, FichaState>(
      buildWhen: (prev, curr) => prev.personagem != curr.personagem,
      builder: (context, state) {
        final cubit = context.read<FichaCubit>();
        final p = state.personagem;
        final classesResumo = p.classes.isNotEmpty
            ? p.classes
                  .map((c) => '${c.classeDefinicao.nome} ${c.nivel}')
                  .join(' / ')
            : 'Nível ${p.nivelPersonagem}';
        final pvRatio = p.pvTotal > 0
            ? (p.pvAtual / p.pvTotal).clamp(0.0, 1.0)
            : 0.0;
        final pmRatio = p.pmTotal > 0
            ? (p.pmAtual / p.pmTotal).clamp(0.0, 1.0)
            : 0.0;
        final condicoesAtivas = p.efeitosTemporarios
            .where((e) => e.ativo)
            .toList();

        return Container(
          color: const Color(0xFFB71C1C),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Linha 1: Voltar + Nome/Classe + Detalhes + Busca + Ajuda
                  Row(
                    children: [
                      IconButton(
                        key: const Key('btn_ficha_sair'),
                        tooltip: 'Sair da ficha',
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                        ),
                        onPressed: () => _confirmarSaidaFicha(context),
                      ),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => _abrirDetalhesIdentidade(context, p),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 2,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p.nome,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  '$classesResumo • Toque p/ detalhes',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (p.divindade != null) ...[
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: SimboloDivindade(
                            key: const Key('icone_divindade_cabecalho'),
                            idDivindade: p.divindade!.id,
                            tamanho: 30,
                          ),
                        ),
                      ],
                      IconButton(
                        tooltip: 'Buscar regras',
                        icon: const Icon(
                          Icons.search_rounded,
                          color: Colors.white,
                        ),
                        onPressed: () => abrirModalBuscadorRegras(
                          context: context,
                          personagem: p,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Guia rápido da ficha',
                        icon: const Icon(
                          Icons.help_outline_rounded,
                          color: Colors.white,
                        ),
                        onPressed: () => _abrirGlossarioETour(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // Linha 2: PV e PM com toque direto para teclado numérico
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: _buildBarraRecurso(
                            key: const Key('barra_pv_topo'),
                            rotulo: 'PV',
                            icone: Icons.favorite_rounded,
                            texto: '${p.pvAtual}/${p.pvTotal}',
                            progresso: pvRatio,
                            corBarra: FichaTokens.hpColor(context, pvRatio),
                            onTap: () => mostrarDialogoAjustePV(context, cubit),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildBarraRecurso(
                            key: const Key('barra_pm_topo'),
                            rotulo: 'PM',
                            icone: Icons.bolt_rounded,
                            texto: p.punicaoDivinaAtiva
                                ? '0/${p.pmTotal} (Pun.)'
                                : '${p.pmAtual}/${p.pmTotal}',
                            progresso: p.punicaoDivinaAtiva ? 0.0 : pmRatio,
                            corBarra: const Color(0xFF38BDF8),
                            onTap: () => mostrarDialogoAjustePM(context, cubit),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Linha 3 (Condicional): Chips de Condições Ativas sempre visíveis no topo
                  if (condicoesAtivas.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 30,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        itemCount: condicoesAtivas.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 6),
                        itemBuilder: (ctx, idx) {
                          final cond = condicoesAtivas[idx];
                          return InputChip(
                            visualDensity: VisualDensity.compact,
                            backgroundColor: const Color(0xFFFFFBEB),
                            side: const BorderSide(color: Color(0xFFF59E0B)),
                            label: Text(
                              cond.nome,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF92400E),
                              ),
                            ),
                            onPressed: () => FichaInfoSheet.mostrar(
                              context,
                              titulo: cond.nome,
                              resumo: cond.descricao,
                              acaoExtra: SizedBox(
                                width: double.infinity,
                                child: FilledButton.tonalIcon(
                                  onPressed: () {
                                    cubit.removerEfeitoTemporario(cond.id);
                                    Navigator.pop(context);
                                  },
                                  icon: const Icon(Icons.close, size: 18),
                                  label: const Text('Remover condição'),
                                ),
                              ),
                            ),
                            onDeleted: () =>
                                cubit.removerEfeitoTemporario(cond.id),
                            deleteIconColor: const Color(0xFF92400E),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBarraRecurso({
    Key? key,
    required String rotulo,
    required IconData icone,
    required String texto,
    required double progresso,
    required Color corBarra,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      label: 'Ajustar $rotulo: $texto',
      child: Material(
        key: key,
        color: Colors.black.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          splashColor: Colors.white24,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 50),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.32),
                width: 1,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Icon(icone, size: 14, color: corBarra),
                    const SizedBox(width: 4),
                    Text(
                      rotulo,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          texto,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        '±',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          height: 1.0,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progresso,
                    minHeight: 6,
                    backgroundColor: Colors.white24,
                    valueColor: AlwaysStoppedAnimation<Color>(corBarra),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMiniBarraLan(BuildContext context, SnapshotMesa snap) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: const Color(0xFF1E293B),
      child: Row(
        children: [
          const Icon(
            Icons.wifi_tethering_rounded,
            color: Color(0xFF4ADE80),
            size: 16,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Conectado à mesa • ${snap.nomeMapa}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              if (widget.onAbrirMapaMesa != null) {
                widget.onAbrirMapaMesa!();
              } else {
                final sessaoCubit = context.read<SessaoJogadorCubit>();
                final fichaCubit = context.read<FichaCubit>();
                Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => MultiBlocProvider(
                      providers: [
                        BlocProvider.value(value: sessaoCubit),
                        BlocProvider.value(value: fichaCubit),
                      ],
                      child: const MapaJogadorScreen(),
                    ),
                  ),
                );
              }
            },
            child: const Text(
              'Abrir Mapa',
              style: TextStyle(color: Color(0xFF38BDF8)),
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemGuia extends StatelessWidget {
  final String numero;
  final String titulo;
  final String texto;

  const _ItemGuia({
    required this.numero,
    required this.titulo,
    required this.texto,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 12,
            backgroundColor: FichaTokens.brandPrimary(context),
            child: Text(
              numero,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: FichaTokens.textPrimary(context),
                  ),
                ),
                Text(
                  texto,
                  style: TextStyle(
                    fontSize: 13,
                    color: FichaTokens.textSecondary(context),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
