import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../domain/entities/personagem/personagem.dart';
import '../../../domain/entities/personagem/poder.dart';
import '../../../domain/repositories/i_personagem_repository.dart';
import '../../../domain/services/powers_service/classificador_automacao_poder.dart';
import '../../../features/ia/application/cubits/agente_cubit.dart';
import '../../../features/ia/data/builders/contexto_mentor_builder.dart';
import '../../../features/ia/data/firebase_agent_gateway.dart';
import '../../../features/ia/data/preferencias_ia_repository.dart';
import '../../../features/ia/domain/entities/contexto_mentor.dart';
import '../../../features/ia/domain/entities/erro_agente.dart';
import '../../../features/ia/domain/entities/proposta_agente.dart';
import '../../../features/ia/domain/ports/agent_gateway.dart';
import '../../../features/ia/domain/services/mentor_build_service.dart';
import '../../../features/ia/presentation/widgets/botao_agente.dart';
import '../../../features/ia/presentation/widgets/consentimento_ia_dialog.dart';
import '../../../features/ia/presentation/widgets/proposta_mentor_sheet.dart';
import '../../../features/ia/presentation/widgets/reporte_ia_dialog.dart';
import '../../controllers/ficha_controller/evolucao_cubit.dart';
import '../../widgets/app_safe_scaffold.dart';
import '../../widgets/selo_automacao_poder.dart';
import '../ficha/widgets/modal_escolha_companheiro.dart';

class SelecaoPoderesScreen extends StatelessWidget {
  final Personagem personagem;
  final int indiceClasse;
  final AgentGateway? agentGateway;
  final PreferenciasIaRepository? preferenciasIa;
  final IPersonagemRepository? personagemRepository;

  const SelecaoPoderesScreen({
    super.key,
    required this.personagem,
    this.indiceClasse = 0,
    this.agentGateway,
    this.preferenciasIa,
    this.personagemRepository,
  });

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) => EvolucaoCubit(
            personagem: personagem,
            indiceClasse: indiceClasse,
            repository: personagemRepository,
          ),
        ),
        BlocProvider(create: (_) => AgenteCubit<SugestaoBuildLevelUp>()),
      ],
      child: _SelecaoPoderesView(
        agentGateway: agentGateway,
        preferenciasIa: preferenciasIa,
      ),
    );
  }
}

class _SelecaoPoderesView extends StatelessWidget {
  final AgentGateway? agentGateway;
  final PreferenciasIaRepository? preferenciasIa;

  const _SelecaoPoderesView({this.agentGateway, this.preferenciasIa});

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<EvolucaoCubit, EvolucaoState>(
      listener: (context, state) {
        final agenteCubit = context.read<AgenteCubit<SugestaoBuildLevelUp>>();
        final atual = agenteCubit.state;
        if (atual is AgenteComProposta<SugestaoBuildLevelUp>) {
          final hash = _hashMentor(state, atual.proposta.conteudo.objetivo);
          agenteCubit.sincronizarHashAtual(hash ?? '');
        }
        if (state.mensagemErro != null || state.mensagemSucesso != null) {
          context.read<EvolucaoCubit>().limparMensagens();
        }
      },
      builder: (context, state) {
        final classe = state.classeAtual;
        final cubit = context.read<EvolucaoCubit>();
        final itens = state.itensFiltrados;

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            // Retorna o personagem atualizado para a tela anterior
            Navigator.pop(context, state.personagem);
          },
          child: Scaffold(
            appBar: AppBar(
              systemOverlayStyle: T20SystemUi.estiloEscuro,
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Evolução de Poderes',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF008000),
                    ),
                  ),
                  Text(
                    '${classe.classeDefinicao.nome} (Nível ${classe.nivel}) • ${state.categoria.label}',
                    style: const TextStyle(fontSize: 13, color: Colors.white70),
                  ),
                ],
              ),
              backgroundColor: const Color(0xFF1E1E2C),
              iconTheme: const IconThemeData(color: Colors.white),
              actions: [
                IconButton(
                  key: const Key('btn_poder_customizado'),
                  tooltip: 'Criar Poder/Habilidade Customizado',
                  icon: const Icon(Icons.add_box_outlined, color: Colors.white),
                  onPressed: () => _abrirDialogoPoderCustomizado(context, cubit),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: FilterChip(
                    key: const Key('chip_modo_livre_poderes'),
                    visualDensity: VisualDensity.compact,
                    selected: state.modoLivre,
                    selectedColor: Colors.amber.shade700,
                    backgroundColor: const Color(0xFF2A2A3C),
                    checkmarkColor: Colors.black,
                    label: Text(
                      'Modo Livre',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: state.modoLivre ? Colors.black : Colors.white70,
                      ),
                    ),
                    onSelected: cubit.alternarModoLivre,
                  ),
                ),
                IconButton(
                  tooltip: 'Concluir',
                  icon: const Icon(Icons.check, color: Colors.amber),
                  onPressed: () => Navigator.pop(context, state.personagem),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF12121A),
            body: SafeArea(
              top: false,
              child: CustomScrollView(
                slivers: [
                  if (state.modoLivre)
                    SliverToBoxAdapter(
                      child: Container(
                        width: double.infinity,
                        color: Colors.amber.shade900.withValues(alpha: 0.35),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.lock_open_rounded,
                              size: 15,
                              color: Colors.amber,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Modo Livre ativo: você pode adicionar poderes extras ou fora dos pré-requisitos. Os avisos de regras continuam visíveis.',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.amberAccent,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  // 1. Painel Informativo de Evolução
                  SliverToBoxAdapter(
                    child: _buildCabecalhoEvolucao(context, state, cubit),
                  ),

                  // 2. Barra de Busca, Categorias e Filtros
                  SliverToBoxAdapter(
                    child: _buildBarraBuscaEFiltros(context, state, cubit),
                  ),

                  // 3. Lista de Poderes
                  if (itens.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _buildListaVazia(state),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      sliver: SliverList.builder(
                        itemCount: itens.length,
                        itemBuilder: (context, index) {
                          final item = itens[index];
                          return _CardPoderEvolucao(
                            item: item,
                            temPoderPendente: state.temPoderPendente,
                            modoLivre: state.modoLivre,
                            onAprender: () => _confirmarAprender(
                              context,
                              cubit,
                              item.poder,
                            ),
                            onRemover: () =>
                                _confirmarRemover(context, cubit, item.poder),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCabecalhoEvolucao(
    BuildContext context,
    EvolucaoState state,
    EvolucaoCubit cubit,
  ) {
    final classe = state.classeAtual;
    final pendentes = state.poderesPendentes;
    final permitidos = state.poderesPermitidos;
    final escolhidos = classe.poderesEscolhidos.length;
    final p = state.personagem;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E2C),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          if (p.classes.length > 1) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(p.classes.length, (idx) {
                  final cItem = p.classes[idx];
                  final selecionado = idx == state.indiceClasse;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8, bottom: 10),
                    child: ChoiceChip(
                      label: Text(
                        '${cItem.classeDefinicao.nome} Nv.${cItem.nivel} (${cItem.poderesPendentes} vaga${cItem.poderesPendentes == 1 ? "" : "s"})',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: selecionado ? Colors.black : Colors.white70,
                        ),
                      ),
                      selected: selecionado,
                      selectedColor: Colors.amber,
                      backgroundColor: const Color(0xFF2A2A3C),
                      onSelected: (_) => cubit.selecionarClasse(idx),
                    ),
                  );
                }),
              ),
            ),
          ],
          Row(
            children: [
              Expanded(
                child: _buildInfoItem(
                  'Nível de Classe',
                  '${classe.nivel}º',
                  Icons.shield_outlined,
                  Colors.white,
                ),
              ),
              Container(width: 1, height: 35, color: Colors.white24),
              Expanded(
                child: _buildInfoItem(
                  'Poderes no Nível',
                  '$escolhidos de $permitidos',
                  Icons.military_tech_rounded,
                  Colors.amber,
                ),
              ),
              Container(width: 1, height: 35, color: Colors.white24),
              Expanded(
                child: _buildInfoItem(
                  'Vagas Livres',
                  '$pendentes',
                  Icons.add_circle_outline,
                  pendentes > 0 ? Colors.greenAccent : Colors.grey,
                ),
              ),
            ],
          ),
          if (pendentes > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.star, color: Colors.amber, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Você possui $pendentes ${pendentes == 1 ? "vaga" : "vagas"}! A cada nível, escolha 1 Poder de Classe OU 1 Poder Geral (Combate, Destino, Magia ou Tormenta).',
                      style: const TextStyle(
                        color: Colors.amber,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: BotaoAgente(
              key: const Key('btn_pedir_ao_sabio'),
              agente: TipoAgente.mentor,
              compacto: true,
              motivoDesabilitado: pendentes > 0
                  ? null
                  : 'Sem vagas de poder livres neste nível',
              onPressed: pendentes > 0
                  ? () => _abrirPedirAoSabio(context, cubit)
                  : null,
            ),
          ),
          if (state.categoria == CategoriaEvolucaoPoder.tormenta ||
              p.totalPoderesTormenta > 0) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.red.shade900.withValues(alpha: 0.28),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Colors.redAccent.withValues(alpha: 0.5),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.coronavirus_outlined,
                    color: Colors.redAccent,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      p.dominadoPelaTormenta
                          ? 'ALERTA: Carisma atual ${p.getValorFinal('CAR')} (menor que –5). O personagem perdeu a identidade e tornou-se um NPC sob controle do Mestre!'
                          : 'Tormenta: ${p.totalPoderesTormenta} poder(es) ativo(s) • Penalidade: -${p.perdaCarismaTormenta} CAR (Carisma atual: ${p.getValorFinal('CAR')})',
                      style: TextStyle(
                        color: p.dominadoPelaTormenta
                            ? Colors.redAccent
                            : Colors.red.shade200,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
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
  }

  Widget _buildInfoItem(
    String label,
    String valor,
    IconData icon,
    Color corValor,
  ) {
    return Column(
      children: [
        Icon(icon, size: 18, color: Colors.white70),
        const SizedBox(height: 4),
        Text(
          valor,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: corValor,
          ),
        ),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: Colors.white60),
        ),
      ],
    );
  }

  Widget _buildBarraBuscaEFiltros(
    BuildContext context,
    EvolucaoState state,
    EvolucaoCubit cubit,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Abas de Categoria (Poder de Classe OU Poder Geral)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: CategoriaEvolucaoPoder.values.map((cat) {
                final bool ativo = state.categoria == cat;
                final bool ehTormenta = cat == CategoriaEvolucaoPoder.tormenta;
                final Color corAtiva = ehTormenta
                    ? Colors.redAccent
                    : const Color(0xFF00A86B);
                final String rotulo = cat == CategoriaEvolucaoPoder.classe
                    ? 'Classe (${state.classeAtual.classeDefinicao.nome})'
                    : cat.label;

                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(
                      rotulo,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: ativo ? FontWeight.bold : FontWeight.normal,
                        color: ativo ? Colors.white : Colors.white70,
                      ),
                    ),
                    selected: ativo,
                    selectedColor: corAtiva,
                    backgroundColor: const Color(0xFF222232),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(
                        color: ativo ? corAtiva : Colors.white24,
                        width: 1,
                      ),
                    ),
                    showCheckmark: false,
                    onSelected: (_) => cubit.alterarCategoria(cat),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 8),

          // Campo de busca
          TextField(
            onChanged: cubit.atualizarBusca,
            style: const TextStyle(color: Colors.white, fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Buscar poder em ${state.categoria.label}...',
              hintStyle: const TextStyle(color: Colors.white54, fontSize: 14),
              prefixIcon: const Icon(
                Icons.search,
                color: Colors.white54,
                size: 20,
              ),
              suffixIcon: state.busca.isNotEmpty
                  ? IconButton(
                      icon: const Icon(
                        Icons.clear,
                        color: Colors.white54,
                        size: 18,
                      ),
                      onPressed: () => cubit.atualizarBusca(''),
                    )
                  : null,
              filled: true,
              fillColor: const Color(0xFF2A2A3C),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                vertical: 10,
                horizontal: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 8),

          // Chips de filtro de status
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildFiltroChip(
                  label: 'Todos (${state.todosItens.length})',
                  filtro: FiltroPoderes.todos,
                  filtroAtual: state.filtro,
                  onSelect: () => cubit.alterarFiltro(FiltroPoderes.todos),
                ),
                const SizedBox(width: 8),
                _buildFiltroChip(
                  label:
                      'Disponíveis (${state.todosItens.where((i) => i.podeAprender).length})',
                  filtro: FiltroPoderes.disponiveis,
                  filtroAtual: state.filtro,
                  onSelect: () =>
                      cubit.alterarFiltro(FiltroPoderes.disponiveis),
                  corAtiva: Colors.greenAccent.shade700,
                ),
                const SizedBox(width: 8),
                _buildFiltroChip(
                  label:
                      'Adquiridos (${state.todosItens.where((i) => i.jaAdquirido).length})',
                  filtro: FiltroPoderes.adquiridos,
                  filtroAtual: state.filtro,
                  onSelect: () => cubit.alterarFiltro(FiltroPoderes.adquiridos),
                  corAtiva: Colors.blueAccent,
                ),
                const SizedBox(width: 8),
                _buildFiltroChip(
                  label:
                      'Bloqueados (${state.todosItens.where((i) => i.bloqueado).length})',
                  filtro: FiltroPoderes.bloqueados,
                  filtroAtual: state.filtro,
                  onSelect: () => cubit.alterarFiltro(FiltroPoderes.bloqueados),
                  corAtiva: Colors.redAccent,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFiltroChip({
    required String label,
    required FiltroPoderes filtro,
    required FiltroPoderes filtroAtual,
    required VoidCallback onSelect,
    Color? corAtiva,
  }) {
    final bool ativo = filtro == filtroAtual;
    final cor = corAtiva ?? Colors.amber;

    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: ativo ? FontWeight.bold : FontWeight.normal,
          color: ativo ? Colors.black : Colors.white70,
        ),
      ),
      selected: ativo,
      onSelected: (_) => onSelect(),
      selectedColor: cor,
      backgroundColor: const Color(0xFF2A2A3C),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: ativo ? cor : Colors.white24, width: 1),
      ),
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 4),
    );
  }

  Widget _buildListaVazia(EvolucaoState state) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off_outlined,
              size: 54,
              color: Colors.white.withValues(alpha: 0.3),
            ),
            const SizedBox(height: 12),
            Text(
              state.busca.isNotEmpty
                  ? 'Nenhum poder encontrado para "${state.busca}"'
                  : 'Nenhum poder nesta categoria.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }

  static String? _hashMentor(EvolucaoState state, String objetivo) {
    try {
      return ContextoMentorBuilder.dePersonagem(
        personagem: state.personagem,
        indiceClasse: state.indiceClasse,
        objetivo: objetivo,
      ).calcularStateHash();
    } on ErroAgente {
      return null;
    }
  }

  Future<void> _abrirPedirAoSabio(
    BuildContext context,
    EvolucaoCubit cubit,
  ) async {
    final repo = preferenciasIa ?? PreferenciasIaRepository();
    final prefs = await repo.carregar();
    if (!context.mounted) return;
    if (!prefs.iaAtivada) {
      final aceito = await exibirDialogoConsentimentoIa(
        context,
        preferencias: repo,
      );
      if (!aceito || !context.mounted) return;
    }

    final agenteCubit = context.read<AgenteCubit<SugestaoBuildLevelUp>>();
    final gw = agentGateway ?? FirebaseAgentGateway(preferencias: repo);
    final service = MentorBuildService(gw);

    await PropostaMentorSheet.exibir(
      context,
      agenteCubit: agenteCubit,
      onGerar: (objetivo) {
        agenteCubit.gerar(() {
          final ctx = ContextoMentorBuilder.dePersonagem(
            personagem: cubit.state.personagem,
            indiceClasse: cubit.state.indiceClasse,
            objetivo: objetivo,
          );
          return service.sugerirPoderes(ctx);
        });
      },
      onAplicarEscolha: (escolha) =>
          _aplicarEscolhaSabio(context, cubit, agenteCubit, escolha),
      onReportar: () {
        final estado = agenteCubit.state;
        final resumo = estado is AgenteComProposta<SugestaoBuildLevelUp>
            ? estado.proposta.conteudo.escolhas.map((e) => e.nome).join(', ')
            : '';
        exibirDialogoReporteIa(
          context,
          agente: 'Pedir ao Sábio (Poderes)',
          resumoProposta: resumo,
        );
      },
    );
  }

  void _aplicarEscolhaSabio(
    BuildContext context,
    EvolucaoCubit cubit,
    AgenteCubit<SugestaoBuildLevelUp> agenteCubit,
    SugestaoPoderMentor escolha,
  ) {
    final atual = agenteCubit.state;
    if (atual is! AgenteComProposta<SugestaoBuildLevelUp>) return;
    final hashAtual = _hashMentor(
      cubit.state,
      atual.proposta.conteudo.objetivo,
    );
    if (hashAtual == null || agenteCubit.validarParaAplicar(hashAtual) == null) {
      return;
    }

    final idClasse = cubit.state.classeAtual.classeDefinicao.idClasse;
    final poder = ContextoMentorBuilder.resolverPoderPorKey(
      escolha.poderKey,
      idClasse,
    );
    agenteCubit.descartar();
    if (poder != null && context.mounted) {
      _confirmarAprender(context, cubit, poder);
    }
  }

  void _confirmarAprender(
    BuildContext context,
    EvolucaoCubit cubit,
    Poder poder,
  ) {
    if (poder.key == 'COMPANHEIRO_ANIMAL') {
      mostrarModalEscolhaCompanheiro(
        context: context,
        nivelDruida: cubit.state.personagem.nivelDruida,
        onSelecionado: (comp) =>
            cubit.aprenderPoder(poder, tipoCompanheiro: comp.key),
      );
      return;
    }

    final p = cubit.state.personagem;
    final qtdTormentaAtual = p.poderesTormentaComPerdaCarisma;
    final novaQtdTormenta = qtdTormentaAtual + 1;
    final perdaAtual = p.perdaCarismaTormenta;
    final novaPerda = 1 + ((novaQtdTormenta - 1) ~/ 2);
    final vaiPerderCarisma = poder.ehPoderTormenta && (novaPerda > perdaAtual);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E2C),
        title: Text(
          'Aprender ${poder.nome}?',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              poder.descricao,
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: 16),
            const Text(
              'Esta escolha consumirá 1 vaga de poder do nível (você escolhe entre Poder de Classe ou Poder Geral).',
              style: TextStyle(
                color: Colors.amber,
                fontSize: 12,
                fontStyle: FontStyle.italic,
              ),
            ),
            if (poder.ehPoderTormenta) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.red.shade900.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.redAccent),
                ),
                child: Text(
                  vaiPerderCarisma
                      ? 'Atenção (Poder da Tormenta): Ao escolher este poder, você perderá -1 de Carisma (Carisma passará para ${p.getValorFinal('CAR') - 1}).'
                      : 'Poder da Tormenta: Este poder contará para o escalonamento da Tormenta. O próximo poder da Tormenta causará -1 de Carisma.',
                  style: const TextStyle(
                    color: Colors.redAccent,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            child: const Text(
              'Cancelar',
              style: TextStyle(color: Colors.white60),
            ),
            onPressed: () => Navigator.pop(ctx),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.amber.shade700,
              foregroundColor: Colors.black,
            ),
            child: const Text(
              'Confirmar Escolha',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              cubit.aprenderPoder(poder);
            },
          ),
        ],
      ),
    );
  }

  void _confirmarRemover(
    BuildContext context,
    EvolucaoCubit cubit,
    Poder poder,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E2C),
        title: Text(
          'Remover ${poder.nome}?',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: const Text(
          'Você poderá escolher outro poder no lugar deste.',
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            child: const Text(
              'Cancelar',
              style: TextStyle(color: Colors.white60),
            ),
            onPressed: () => Navigator.pop(ctx),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            child: const Text('Remover'),
            onPressed: () {
              Navigator.pop(ctx);
              cubit.removerPoder(poder.key);
            },
          ),
        ],
      ),
    );
  }

  void _abrirDialogoPoderCustomizado(
    BuildContext context,
    EvolucaoCubit cubit,
  ) {
    final nomeCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E2C),
        title: const Text(
          'Novo Poder / Habilidade Customizado',
          style: TextStyle(color: Colors.white, fontSize: 16),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nomeCtrl,
              autofocus: true,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Nome do Poder ou Habilidade',
                labelStyle: TextStyle(color: Colors.white70),
                hintText: 'Ex.: Passo Leve (Distinção / Homebrew)',
                hintStyle: TextStyle(color: Colors.white38),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: descCtrl,
              maxLines: 3,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Descrição / Regra',
                labelStyle: TextStyle(color: Colors.white70),
                hintText: 'Descreva o efeito mecânico...',
                hintStyle: TextStyle(color: Colors.white38),
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'Cancelar',
              style: TextStyle(color: Colors.white60),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.amber.shade700,
              foregroundColor: Colors.black,
            ),
            onPressed: () {
              final nome = nomeCtrl.text.trim();
              if (nome.isEmpty) return;
              Navigator.pop(ctx);
              cubit.adicionarPoderCustomizado(
                nome: nome,
                descricao: descCtrl.text.trim(),
              );
            },
            child: const Text('Adicionar'),
          ),
        ],
      ),
    ).then((_) {
      nomeCtrl.dispose();
      descCtrl.dispose();
    });
  }
}

class _CardPoderEvolucao extends StatelessWidget {
  final ItemPoderEvolucao item;
  final bool temPoderPendente;
  final bool modoLivre;
  final VoidCallback onAprender;
  final VoidCallback onRemover;

  const _CardPoderEvolucao({
    required this.item,
    required this.temPoderPendente,
    this.modoLivre = false,
    required this.onAprender,
    required this.onRemover,
  });

  @override
  Widget build(BuildContext context) {
    final poder = item.poder;
    final podeAprender = item.podeAprender;
    final jaAdquirido = item.jaAdquirido;
    final bloqueado = item.bloqueado;

    // Definição de cores e bordas por status
    Color corBorda = Colors.white12;
    Color corFundo = const Color(0xFF1A1A26);
    if (jaAdquirido) {
      corBorda = Colors.blueAccent.withValues(alpha: 0.5);
      corFundo = const Color(0xFF142033);
    } else if (podeAprender) {
      corBorda = temPoderPendente
          ? Colors.greenAccent.withValues(alpha: 0.6)
          : Colors.amber.withValues(alpha: 0.4);
      corFundo = const Color(0xFF1E2822);
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: corFundo,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: corBorda, width: 1.2),
      ),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Topo do card: Nome + Status Badge
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    poder.nome,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: jaAdquirido
                          ? Colors.blue.shade200
                          : (podeAprender ? Colors.white : Colors.white60),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _buildBadgeStatus(),
              ],
            ),
            const SizedBox(height: 6),
            SeloAutomacaoPoder(
              status: ClassificadorAutomacaoPoder.classificar(poder),
              temaEscuro: true,
            ),
            const SizedBox(height: 8),

            // Descrição do Poder
            Text(
              poder.descricao,
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                color: bloqueado ? Colors.white54 : Colors.white70,
              ),
            ),

            // Lista de Requisitos Discriminados
            if (item.elegibilidade.requisitos.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Divider(color: Colors.white12, height: 1),
              const SizedBox(height: 8),
              const Text(
                'Pré-requisitos:',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Colors.white54,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: item.elegibilidade.requisitos.map((req) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: req.atendido
                          ? Colors.green.withValues(alpha: 0.15)
                          : Colors.red.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: req.atendido
                            ? Colors.green.withValues(alpha: 0.4)
                            : Colors.red.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          req.atendido ? Icons.check : Icons.close,
                          size: 13,
                          color: req.atendido
                              ? Colors.greenAccent
                              : Colors.redAccent,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          req.descricao,
                          style: TextStyle(
                            fontSize: 11,
                            color: req.atendido
                                ? Colors.green.shade200
                                : Colors.red.shade200,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ],

            // Botão de Ação
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 6,
              children: [
                if (jaAdquirido) ...[
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.redAccent,
                      side: const BorderSide(color: Colors.redAccent),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.delete_outline, size: 16),
                    label: Text(
                      item.permiteMultiplas && item.quantidadeAdquirida > 1
                          ? 'Remover 1'
                          : 'Remover Poder',
                      style: const TextStyle(fontSize: 12),
                    ),
                    onPressed: onRemover,
                  ),
                ],
                if ((!jaAdquirido || item.permiteMultiplas) &&
                    (podeAprender || modoLivre)) ...[
                  ElevatedButton.icon(
                    key: item.permiteMultiplas && jaAdquirido
                        ? Key('btn_repetir_poder_${poder.key}')
                        : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: (temPoderPendente || modoLivre)
                          ? (podeAprender
                                ? Colors.amber.shade700
                                : Colors.deepOrange.shade600)
                          : Colors.grey.shade700,
                      foregroundColor: (temPoderPendente || modoLivre)
                          ? (podeAprender ? Colors.black : Colors.white)
                          : Colors.white70,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: Icon(
                      (temPoderPendente || modoLivre)
                          ? (podeAprender ? Icons.add : Icons.lock_open_rounded)
                          : Icons.lock_clock,
                      size: 16,
                    ),
                    label: Text(
                      jaAdquirido && item.permiteMultiplas
                          ? (temPoderPendente || modoLivre
                                ? 'Escolher Novamente'
                                : 'Sem Vagas de Poder')
                          : (modoLivre && !podeAprender
                                ? 'Adicionar (Modo Livre)'
                                : (modoLivre && !temPoderPendente
                                      ? 'Adicionar Extra'
                                      : (temPoderPendente
                                            ? 'Aprender Poder'
                                            : 'Sem Vagas de Poder'))),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    onPressed: (temPoderPendente || modoLivre)
                        ? onAprender
                        : null,
                  ),
                ] else if (!jaAdquirido) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.lock, size: 14, color: Colors.white38),
                        SizedBox(width: 4),
                        Text(
                          'Requisitos Pendentes',
                          style: TextStyle(fontSize: 11, color: Colors.white38),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBadgeStatus() {
    if (item.jaAdquirido) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.blueAccent.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.blueAccent.withValues(alpha: 0.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.check_circle, size: 13, color: Colors.blueAccent),
            const SizedBox(width: 4),
            Text(
              item.permiteMultiplas && item.quantidadeAdquirida > 0
                  ? 'Adquirido (${item.quantidadeAdquirida}x)'
                  : 'Adquirido',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Colors.blueAccent,
              ),
            ),
          ],
        ),
      );
    }

    if (item.podeAprender) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.greenAccent.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.greenAccent.withValues(alpha: 0.5)),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_outline_rounded, size: 13, color: Colors.greenAccent),
            SizedBox(width: 4),
            Text(
              'Disponível',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Colors.greenAccent,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.redAccent.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.3)),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock, size: 13, color: Colors.redAccent),
          SizedBox(width: 4),
          Text(
            'Bloqueado',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: Colors.redAccent,
            ),
          ),
        ],
      ),
    );
  }
}
