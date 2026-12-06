import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../domain/entities/magia/magia.dart';
import '../../../../domain/services/data_services/call_magias.dart';
import '../../../../domain/services/powers_service/aprendizado_magia_service.dart';
import '../../../controllers/ficha_controller/personagem_cubit.dart';
import '../../../widgets/app_safe_scaffold.dart';
import '../../ficha/widgets/ficha_tokens.dart';

const Map<String, List<String>> _magiasSugeridasPorClasse = {
  'arcanista:mago': [
    'armadura_arcana',
    'area_escorregadia',
    'seta_infalivel_de_talude',
  ],
  'arcanista:feiticeiro': [
    'adaga_mental',
    'area_escorregadia',
    'concentracao_de_combate',
    'armadura_arcana',
  ],
  'arcanista:bruxo': [
    'armadura_arcana',
    'adaga_mental',
    'area_escorregadia',
  ],
  'clerigo': [
    'curar_ferimentos',
    'comando',
    'escudo_da_fe',
    'protecao_divina',
  ],
  'bardo': [
    'arma_magica',
    'disfarce_ilusorio',
    'adaga_mental',
    'armadura_arcana',
  ],
  'druida': [
    'curar_ferimentos',
    'caminhos_da_natureza',
    'escudo_da_fe',
    'nevoa',
  ],
};

class PaginaSelecaoMagias extends StatefulWidget {
  final PersonagemState state;

  const PaginaSelecaoMagias({super.key, required this.state});

  @override
  State<PaginaSelecaoMagias> createState() => _PaginaSelecaoMagiasState();
}

class _PaginaSelecaoMagiasState extends State<PaginaSelecaoMagias> {
  String _filtroTexto = '';
  String _filtroEscola = 'TODAS';
  Magia? _magiaSelecionadaParaDetalhe;

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final cubit = context.read<PersonagemCubit>();
    final regras = state.regrasConjuracao;

    final magiasPreviasIds = state.personagem.magiasConhecidas;

    if (!regras.isConjurador) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: magiasPreviasIds.isNotEmpty
                      ? const Color(0xFFEFF6FF)
                      : Colors.grey.shade200,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  magiasPreviasIds.isNotEmpty
                      ? Icons.auto_awesome_rounded
                      : Icons.auto_fix_off_rounded,
                  size: 56,
                  color: magiasPreviasIds.isNotEmpty
                      ? const Color(0xFF2563EB)
                      : Colors.grey.shade600,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                magiasPreviasIds.isNotEmpty
                    ? 'Magias Inatas / Concedidas'
                    : 'Classe Não Conjuradora',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1F2937),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                magiasPreviasIds.isNotEmpty
                    ? 'Sua classe (${state.personagem.classes.isNotEmpty ? state.personagem.classes[0].classeDefinicao.nome : "Nenhuma"}) não conjura no 1º nível, mas você já recebeu estas magias da sua Raça ou Devoção:'
                    : 'A classe selecionada (${state.personagem.classes.isNotEmpty ? state.personagem.classes[0].classeDefinicao.nome : "Nenhuma"}) não possui conjuração de magias no 1º nível.\nVocê pode avançar diretamente para o próximo passo.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey.shade700,
                  height: 1.4,
                ),
              ),
              if (magiasPreviasIds.isNotEmpty) ...[
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: magiasPreviasIds.map((id) {
                    final m = BancoDeMagias.getById(id);
                    return ActionChip(
                      avatar: const Icon(
                        Icons.auto_awesome,
                        size: 16,
                        color: Color(0xFF1D4ED8),
                      ),
                      label: Text(
                        m.id == 'UNKNOWN' ? id : m.nome,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      backgroundColor: const Color(0xFFEFF6FF),
                      onPressed: m.id == 'UNKNOWN'
                          ? null
                          : () => _exibirDetalhesModal(m),
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final classeAtual = state.personagem.classes[0];
    final escolasClasse = state.classeExigeEscolasMagia
        ? state.escolasMagiaEscolhidas
        : null;
    final temTeurgista = AprendizadoMagiaService.possuiTeurgistaMistico(
      state.personagem,
    );
    final todasDisponiveis = AprendizadoMagiaService.obterMagiasDisponiveis(
      classeAtual.classeDefinicao.idClasse,
      caminhoId: classeAtual.caminhoEscolhido?.nome ?? regras.caminho,
      escolasPermitidas: escolasClasse,
      incluirTeurgistaMistico: temTeurgista,
    );
    final selecionadasIds = state.magiasSelecionadas;

    final escolas = [
      'TODAS',
      ...{...todasDisponiveis.map((m) => m.escola.toUpperCase())},
    ];
    final filtroEscolaEfetivo = escolas.contains(_filtroEscola)
        ? _filtroEscola
        : 'TODAS';

    // Filtra as magias pela busca e pela escola
    final magiasFiltradas = todasDisponiveis.where((magia) {
      final matchesTexto =
          _filtroTexto.isEmpty ||
          magia.nome.toLowerCase().contains(_filtroTexto.toLowerCase()) ||
          magia.descricao.toLowerCase().contains(_filtroTexto.toLowerCase());
      final matchesEscola =
          filtroEscolaEfetivo == 'TODAS' ||
          magia.escola.toLowerCase() == filtroEscolaEfetivo.toLowerCase();
      return matchesTexto && matchesEscola;
    }).toList();

    // Sugestões por classe/caminho (inspirado no Sábio de Arton)
    final classeIdLower = classeAtual.classeDefinicao.idClasse.toLowerCase();
    final caminhoLower =
        (classeAtual.caminhoEscolhido?.nome ?? regras.caminho ?? '')
            .toLowerCase();
    final chaveSug = classeIdLower == 'arcanista'
        ? 'arcanista:$caminhoLower'
        : classeIdLower;
    final idsSugeridos = _magiasSugeridasPorClasse[chaveSug] ?? const [];
    final magiasSugeridas =
        (_filtroTexto.isEmpty && filtroEscolaEfetivo == 'TODAS')
        ? todasDisponiveis
              .where((m) => idsSugeridos.contains(m.id.toLowerCase()))
              .toList()
        : const <Magia>[];

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isLargeScreen = constraints.maxWidth >= 720;

        return Column(
          children: [
            // TOPO COMPACTO: Status + Busca + Chips de Escola em altura reduzida
            _buildTopoCompacto(
              regras: regras,
              totalSelecionadas: selecionadasIds.length,
              escolas: escolas,
              filtroEscolaEfetivo: filtroEscolaEfetivo,
              magiasPreviasIds: magiasPreviasIds,
              temTeurgista: temTeurgista,
            ),

            // Conteúdo rolável (com seção "Magias Sugeridas" dentro da lista)
            Expanded(
              child: isLargeScreen
                  ? _buildLargeScreenLayout(
                      magias: magiasFiltradas,
                      selecionadasIds: selecionadasIds,
                      magiasPreviasIds: magiasPreviasIds,
                      regras: regras,
                      cubit: cubit,
                    )
                  : _buildSmallScreenLayout(
                      magias: magiasFiltradas,
                      magiasSugeridas: magiasSugeridas,
                      selecionadasIds: selecionadasIds,
                      magiasPreviasIds: magiasPreviasIds,
                      regras: regras,
                      cubit: cubit,
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTopoCompacto({
    required RegrasConjuracaoClasse regras,
    required int totalSelecionadas,
    required List<String> escolas,
    required String filtroEscolaEfetivo,
    required List<String> magiasPreviasIds,
    required bool temTeurgista,
  }) {
    final completo = totalSelecionadas == regras.qtdMagiasIniciais;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Colors.grey.shade300)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_awesome_rounded,
                color: Color(0xFF2563EB),
                size: 18,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '1º Círculo (${regras.tipoMagia?.toUpperCase() ?? ""}) • Chave: ${regras.atributoChave ?? "INT"}${temTeurgista ? " • Teurgista" : ""}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF111827),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: completo
                      ? const Color(0xFFDCFCE7)
                      : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  '$totalSelecionadas / ${regras.qtdMagiasIniciais}',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 12,
                    color: completo
                        ? const Color(0xFF166534)
                        : const Color(0xFF92400E),
                  ),
                ),
              ),
            ],
          ),
          if (magiasPreviasIds.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Já conhecidas (-1 PM se repetir): ${magiasPreviasIds.map((id) {
                final m = BancoDeMagias.getById(id);
                return m.id == 'UNKNOWN' ? id : m.nome;
              }).join(", ")}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1D4ED8),
              ),
            ),
          ],
          const SizedBox(height: 6),
          SizedBox(
            height: 36,
            child: TextField(
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Buscar magia...',
                hintStyle: TextStyle(fontSize: 12.5, color: Colors.grey.shade500),
                prefixIcon: const Icon(Icons.search, size: 18),
                suffixIcon: _filtroTexto.isNotEmpty
                    ? IconButton(
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.clear, size: 16),
                        onPressed: () => setState(() => _filtroTexto = ''),
                      )
                    : null,
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
              ),
              onChanged: (val) => setState(() => _filtroTexto = val),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 30,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: escolas.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (_, idx) {
                final escola = escolas[idx];
                final sel = filtroEscolaEfetivo == escola;
                final label = escola == 'TODAS'
                    ? 'Todas'
                    : FichaTokens.formatarEscolaMagia(escola);
                return ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                  label: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                      color: sel ? Colors.white : const Color(0xFF334155),
                    ),
                  ),
                  selected: sel,
                  selectedColor: const Color(0xFFB71C1C),
                  onSelected: (_) => setState(() => _filtroEscola = escola),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSmallScreenLayout({
    required List<Magia> magias,
    List<Magia> magiasSugeridas = const [],
    required List<String> selecionadasIds,
    required List<String> magiasPreviasIds,
    required RegrasConjuracaoClasse regras,
    required PersonagemCubit cubit,
  }) {
    if (magias.isEmpty) {
      return Center(
        child: Text(
          'Nenhuma magia encontrada.',
          style: TextStyle(color: Colors.grey.shade600),
        ),
      );
    }

    Widget buildCardMagia(Magia magia, {bool sugerida = false}) {
      final isMarcada = selecionadasIds.contains(magia.id);
      final jaRecebida = magiasPreviasIds.contains(magia.id);
      final ehOposta =
          regras.tipoMagia != null &&
          magia.tipo.toLowerCase() != 'universal' &&
          magia.tipo.toLowerCase() != regras.tipoMagia!.toLowerCase();

        final podeMarcarMais = selecionadasIds.length < regras.qtdMagiasIniciais;
        return Card(
          elevation: isMarcada ? 2 : 0.8,
          margin: const EdgeInsets.only(bottom: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: isMarcada
                  ? const Color(0xFFB71C1C)
                  : (sugerida ? Colors.green.shade300 : Colors.grey.shade300),
              width: isMarcada ? 1.5 : 1,
            ),
          ),
          color: isMarcada
              ? const Color(0xFFFEF2F2)
              : (sugerida ? const Color(0xFFF0FDF4) : Colors.white),
          child: ListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 2,
            ),
            leading: Checkbox(
              value: isMarcada,
              activeColor: const Color(0xFFB71C1C),
              onChanged: (isMarcada || podeMarcarMais)
                  ? (_) =>
                        _alternarSelecao(magia.id, selecionadasIds, regras, cubit)
                  : null,
            ),
          title: Wrap(
            spacing: 6,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                magia.nome,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14.5,
                  color: isMarcada
                      ? const Color(0xFF991B1B)
                      : const Color(0xFF111827),
                ),
              ),
              if (sugerida)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.green.shade100,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'Sugerida',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: Colors.green.shade900,
                    ),
                  ),
                ),
              if (jaRecebida)
                const Text(
                  '• Já recebida (-1 PM)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1D4ED8),
                  ),
                ),
              if (ehOposta)
                const Text(
                  '• Teurgista (Máx. 1)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF7C3AED),
                  ),
                ),
            ],
          ),
          subtitle: Text(
            '${FichaTokens.formatarEscolaMagia(magia.escola)} • ${FichaTokens.formatarExecucaoMagia(magia.execucao.detalhes ?? magia.execucao.tipo)} • ${FichaTokens.formatarAlcanceMagia(magia.alcance.detalhes ?? magia.alcance.tipo)}',
            style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
          ),
          trailing: IconButton(
            icon: const Icon(
              Icons.info_outline_rounded,
              color: Color(0xFF2563EB),
            ),
            onPressed: () => _exibirDetalhesModal(magia),
          ),
          onTap: () =>
              _alternarSelecao(magia.id, selecionadasIds, regras, cubit),
        ),
      );
    }

    final idsSug = magiasSugeridas.map((m) => m.id).toSet();
    final demaisMagias = magias.where((m) => !idsSug.contains(m.id)).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
      children: [
        if (magiasSugeridas.isNotEmpty) ...[
          Row(
            key: const Key('secao_magias_sugeridas'),
            children: [
              Icon(
                Icons.thumb_up_outlined,
                size: 15,
                color: Colors.green.shade800,
              ),
              const SizedBox(width: 6),
              Text(
                'Magias Sugeridas',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: Colors.green.shade900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...magiasSugeridas.map((m) => buildCardMagia(m, sugerida: true)),
          const Divider(height: 16),
          const Text(
            'Todas as Magias Disponíveis',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: Color(0xFF475569),
            ),
          ),
          const SizedBox(height: 6),
        ],
        ...demaisMagias.map(buildCardMagia),
      ],
    );
  }

  Widget _buildLargeScreenLayout({
    required List<Magia> magias,
    required List<String> selecionadasIds,
    required List<String> magiasPreviasIds,
    required RegrasConjuracaoClasse regras,
    required PersonagemCubit cubit,
  }) {
    final magiaExibida =
        _magiaSelecionadaParaDetalhe ??
        (magias.isNotEmpty ? magias.first : null);

    return Row(
      children: [
        // Coluna da Lista de Magias
        Expanded(
          flex: 3,
          child: magias.isEmpty
              ? Center(
                  child: Text(
                    'Nenhuma magia encontrada.',
                    style: TextStyle(color: Colors.grey.shade600),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: magias.length,
                  itemBuilder: (context, index) {
                    final magia = magias[index];
                    final isMarcada = selecionadasIds.contains(magia.id);
                    final isFocada = magiaExibida?.id == magia.id;
                    final jaRecebida = magiasPreviasIds.contains(magia.id);
                    final ehOposta =
                        regras.tipoMagia != null &&
                        magia.tipo.toLowerCase() != 'universal' &&
                        magia.tipo.toLowerCase() !=
                            regras.tipoMagia!.toLowerCase();

                      final podeMarcarMais =
                          selecionadasIds.length < regras.qtdMagiasIniciais;
                      return Card(
                        elevation: isFocada ? 2.5 : 1,
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: isFocada
                                ? const Color(0xFF2563EB)
                                : (isMarcada
                                      ? const Color(0xFFB71C1C)
                                      : Colors.grey.shade300),
                            width: isFocada ? 2 : (isMarcada ? 1.5 : 1),
                          ),
                        ),
                        color: isMarcada ? const Color(0xFFFEF2F2) : Colors.white,
                        child: ListTile(
                          leading: Checkbox(
                            value: isMarcada,
                            activeColor: const Color(0xFFB71C1C),
                            onChanged: (isMarcada || podeMarcarMais)
                                ? (_) => _alternarSelecao(
                                      magia.id,
                                      selecionadasIds,
                                      regras,
                                      cubit,
                                    )
                                : null,
                          ),
                        title: Wrap(
                          spacing: 6,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              magia.nome,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: isMarcada
                                    ? const Color(0xFF991B1B)
                                    : const Color(0xFF111827),
                              ),
                            ),
                            if (jaRecebida)
                              const Text(
                                '• Já recebida (-1 PM)',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF1D4ED8),
                                ),
                              ),
                            if (ehOposta)
                              const Text(
                                '• Teurgista (Máx. 1)',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF7C3AED),
                                ),
                              ),
                          ],
                        ),
                        subtitle: Text(
                          '${magia.escola.toUpperCase()} • ${magia.execucao.detalhes ?? magia.execucao.tipo}',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade700,
                          ),
                        ),
                        trailing: IconButton(
                          icon: Icon(
                            isFocada
                                ? Icons.visibility
                                : Icons.visibility_outlined,
                            color: const Color(0xFF2563EB),
                          ),
                          onPressed: () => setState(
                            () => _magiaSelecionadaParaDetalhe = magia,
                          ),
                        ),
                        onTap: () {
                          setState(() => _magiaSelecionadaParaDetalhe = magia);
                          _alternarSelecao(
                            magia.id,
                            selecionadasIds,
                            regras,
                            cubit,
                          );
                        },
                      ),
                    );
                  },
                ),
        ),

        // Divisor vertical
        const VerticalDivider(width: 1, thickness: 1),

        // Coluna de Detalhes da Magia
        Expanded(
          flex: 2,
          child: magiaExibida == null
              ? const Center(
                  child: Text(
                    'Selecione uma magia para visualizar seus detalhes.',
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: _buildConteudoDetalheMagia(magiaExibida),
                ),
        ),
      ],
    );
  }

  void _alternarSelecao(
    String id,
    List<String> selecionadas,
    RegrasConjuracaoClasse regras,
    PersonagemCubit cubit,
  ) {
    if (selecionadas.contains(id) ||
        selecionadas.length < regras.qtdMagiasIniciais) {
      cubit.alternarMagia(id);
    }
  }

  void _exibirDetalhesModal(Magia magia) =>
      mostrarModalDetalheMagia(context, magia);

  Widget _buildConteudoDetalheMagia(Magia magia) =>
      DetalheMagiaConteudo(magia: magia);
}

/// Exibe um modal com todos os detalhes e aprimoramentos de uma [Magia].
void mostrarModalDetalheMagia(BuildContext context, Magia magia) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (modalContext) {
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.68,
        minChildSize: 0.4,
        maxChildSize: 0.92,
        builder: (_, controller) {
          return ListView(
            controller: controller,
            padding: appListPaddingWithBottomInset(
              modalContext,
              const EdgeInsets.all(20),
            ),
            children: [
              DetalheMagiaConteudo(magia: magia),
            ],
          );
        },
      );
    },
  );
}

/// Modal detalhado para seleção única de uma magia (ex.: Linhagem Feérica, Centelha Mágica),
/// com busca, resumo técnico, botão de detalhes completos + aprimoramentos.
Future<Magia?> mostrarModalSeletorMagiaDetalhado({
  required BuildContext context,
  required String titulo,
  String? subtitulo,
  required List<Magia> opcoes,
  String? magiaSelecionadaId,
}) {
  return showModalBottomSheet<Magia>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (modalContext) {
      var filtro = '';
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          final filtradas = opcoes.where((m) {
            if (filtro.trim().isEmpty) return true;
            final q = filtro.toLowerCase();
            return m.nome.toLowerCase().contains(q) ||
                FichaTokens.formatarEscolaMagia(m.escola)
                    .toLowerCase()
                    .contains(q) ||
                m.descricao.toLowerCase().contains(q);
          }).toList();

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.82,
            minChildSize: 0.5,
            maxChildSize: 0.94,
            builder: (_, scrollController) {
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                titulo,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () => Navigator.pop(ctx),
                            ),
                          ],
                        ),
                        if (subtitulo != null && subtitulo.isNotEmpty) ...[
                          Text(
                            subtitulo,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade700,
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                        SizedBox(
                          height: 38,
                          child: TextField(
                            style: const TextStyle(fontSize: 13),
                            decoration: InputDecoration(
                              hintText: 'Buscar magia...',
                              prefixIcon: const Icon(Icons.search, size: 18),
                              filled: true,
                              fillColor: const Color(0xFFF8FAFC),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(
                                  color: Colors.grey.shade300,
                                ),
                              ),
                            ),
                            onChanged: (v) => setModalState(() => filtro = v),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: filtradas.isEmpty
                        ? Center(
                            child: Text(
                              'Nenhuma magia encontrada.',
                              style: TextStyle(color: Colors.grey.shade600),
                            ),
                          )
                        : ListView.builder(
                            controller: scrollController,
                            padding: appListPaddingWithBottomInset(
                              ctx,
                              const EdgeInsets.fromLTRB(12, 8, 12, 20),
                            ),
                            itemCount: filtradas.length,
                            itemBuilder: (_, index) {
                              final m = filtradas[index];
                              final sel = m.id == magiaSelecionadaId;
                              final escolaFmt = FichaTokens.formatarEscolaMagia(
                                m.escola,
                              );
                              final execFmt = FichaTokens.formatarExecucaoMagia(
                                m.execucao.detalhes ?? m.execucao.tipo,
                              );
                              final alcFmt = FichaTokens.formatarAlcanceMagia(
                                m.alcance.detalhes ?? m.alcance.tipo,
                              );
                              return Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                elevation: sel ? 2 : 0.5,
                                color: sel
                                    ? const Color(0xFFFEF2F2)
                                    : Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(
                                    color: sel
                                        ? const Color(0xFFB71C1C)
                                        : Colors.grey.shade300,
                                    width: sel ? 1.6 : 1,
                                  ),
                                ),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () => Navigator.pop(ctx, m),
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      12,
                                      10,
                                      6,
                                      10,
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 2,
                                          ),
                                          child: Icon(
                                            sel
                                                ? Icons.check_circle
                                                : Icons.radio_button_unchecked,
                                            size: 20,
                                            color: sel
                                                ? const Color(0xFFB71C1C)
                                                : Colors.grey.shade500,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                m.nome,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14.5,
                                                  color: sel
                                                      ? const Color(0xFF991B1B)
                                                      : const Color(0xFF111827),
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                '$escolaFmt • ${m.tipo.toUpperCase()} • $execFmt • $alcFmt',
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  color: Colors.grey.shade700,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                m.descricao,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.grey.shade800,
                                                  height: 1.3,
                                                ),
                                              ),
                                              if (m.aprimoramentos.isNotEmpty) ...[
                                                const SizedBox(height: 3),
                                                Text(
                                                  '${m.aprimoramentos.length} aprimoramento(s) — toque no ⓘ para ver tudo',
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    color: Color(0xFF2563EB),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          tooltip:
                                              'Ver detalhes e aprimoramentos',
                                          icon: const Icon(
                                            Icons.info_outline_rounded,
                                            color: Color(0xFF2563EB),
                                          ),
                                          onPressed: () =>
                                              mostrarModalDetalheMagia(ctx, m),
                                        ),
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
        },
      );
    },
  );
}

class DetalheMagiaConteudo extends StatelessWidget {
  final Magia magia;

  const DetalheMagiaConteudo({super.key, required this.magia});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                magia.nome,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF111827),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFBFDBFE)),
              ),
              child: Text(
                '${magia.circulo}º CÍRCULO',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1D4ED8),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '${FichaTokens.formatarEscolaMagia(magia.escola).toUpperCase()} • ${magia.tipo.toUpperCase()}',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Colors.grey.shade600,
          ),
        ),
        const Divider(height: 24),
        _buildInfoRow(
          Icons.timer_outlined,
          'Execução',
          FichaTokens.formatarExecucaoMagia(
            magia.execucao.detalhes ?? magia.execucao.tipo,
          ),
        ),
        _buildInfoRow(
          Icons.radar_outlined,
          'Alcance',
          FichaTokens.formatarAlcanceMagia(
            magia.alcance.detalhes ?? magia.alcance.tipo,
          ),
        ),
        _buildInfoRow(
          Icons.filter_center_focus_outlined,
          'Alvo/Área',
          magia.efeito.descricao ?? magia.efeito.tipo,
        ),
        _buildInfoRow(
          Icons.hourglass_bottom_outlined,
          'Duração',
          magia.duracao.detalhes ?? magia.duracao.tipo,
        ),
        if (magia.resistencia != null)
          _buildInfoRow(
            Icons.shield_outlined,
            'Resistência',
            '${magia.resistencia!.tipoTeste ?? ""} (${magia.resistencia!.resultadoSucesso})',
          ),
        const SizedBox(height: 16),
        const Text(
          'Descrição:',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        const SizedBox(height: 6),
        Text(
          magia.descricao,
          style: const TextStyle(
            fontSize: 14,
            height: 1.45,
            color: Color(0xFF374151),
          ),
        ),
        if (magia.aprimoramentos.isNotEmpty) ...[
          const SizedBox(height: 20),
          const Text(
            'Aprimoramentos:',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
          const SizedBox(height: 8),
          ...magia.aprimoramentos.map((ap) {
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ap.custoAdicionalPM > 0
                        ? '+${ap.custoAdicionalPM} PM: '
                        : (ap.isTruque ? 'Truque: ' : '• '),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: Color(0xFFB71C1C),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      ap.descricao,
                      style: const TextStyle(fontSize: 13, height: 1.35),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ],
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 16, color: Colors.grey.shade600),
          ),
          const SizedBox(width: 8),
          Text(
            '$label: ',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade800),
            ),
          ),
        ],
      ),
    );
  }
}
