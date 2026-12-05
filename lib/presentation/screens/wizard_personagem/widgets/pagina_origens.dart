import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../domain/entities/personagem/poder.dart';
import '../../../../domain/services/data_services/call_origens.dart';
import '../../../../domain/services/data_services/call_pericias.dart';
import '../../../../domain/services/powers_service/poder_validador_service.dart';
import '../../../controllers/ficha_controller/personagem_cubit.dart';
import '../../../widgets/app_safe_scaffold.dart';
import '../../../widgets/seletor_mestre_detalhe_responsivo.dart';

class PaginaSelecaoOrigem extends StatefulWidget {
  final PersonagemState state;

  const PaginaSelecaoOrigem({super.key, required this.state});

  @override
  State<PaginaSelecaoOrigem> createState() => _PaginaSelecaoOrigemState();
}

class _PaginaSelecaoOrigemState extends State<PaginaSelecaoOrigem> {
  String _filtroPoderes = '';
  final TextEditingController _buscaController = TextEditingController();

  @override
  void dispose() {
    _buscaController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.state.ehGolem) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Card(
            elevation: 1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: Colors.amber.shade400),
            ),
            child: const Padding(
              padding: EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.smart_toy_outlined, size: 44, color: Colors.amber),
                  SizedBox(height: 12),
                  Text(
                    'Propósito de Criação (Golem)',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Golens não escolhem Origem — em vez disso, recebem 1 Poder Geral na etapa de Raça. Avance para a próxima etapa.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: Colors.black54),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final origemSelecionada = widget.state.origemSelecionada;
    final cubit = context.read<PersonagemCubit>();
    final metaBeneficios = widget.state.metaBeneficiosOrigem;

    return Column(
      children: [
        // HUD Superior com contador de benefícios (apenas quando uma origem foi escolhida)
        if (origemSelecionada != null) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: Colors.grey[200],
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Text(
                  "Origem: ${origemSelecionada.nome}",
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: Colors.black87,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: widget.state.concluiuOrigem
                        ? Colors.green[700]
                        : Colors.orange[800],
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    "Benefícios: ${widget.state.totalBeneficiosOrigem} / $metaBeneficios",
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
        ],

        // Área principal responsiva (lista em tela cheia no celular; lado a lado >= 600 dp)
        Expanded(
          child: SeletorMestreDetalheResponsivo(
            temSelecaoInicial: origemSelecionada != null,
            labelVoltarLista: 'Todas as Origens',
            resumoSelecionado: origemSelecionada?.nome,
            corListaWide: Colors.red[600]!,
            corAlcaWide: Colors.red[800]!,
            listaBuilder:
                (
                  context, {
                  required modoCompacto,
                  required onItemSelecionado,
                }) {
                  return Column(
                    children: [
                      if (!modoCompacto) ...[
                        const Padding(
                          padding: EdgeInsets.all(10),
                          child: Text(
                            "Origens",
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const Divider(color: Colors.white54, height: 1),
                      ],
                      Expanded(
                        child: ListView.builder(
                          padding: appListPaddingWithBottomInset(
                            context,
                            EdgeInsets.symmetric(
                              horizontal: modoCompacto ? 12 : 8,
                              vertical: modoCompacto ? 10 : 4,
                            ),
                          ),
                          itemCount: BancoDeOrigens.todas.length,
                          itemBuilder: (context, index) {
                            final origem = BancoDeOrigens.todas[index];
                            final isSelected =
                                origemSelecionada?.id == origem.id;

                            void selecionar() {
                              setState(() {
                                _filtroPoderes = '';
                                _buscaController.clear();
                              });
                              cubit.selecionarOrigem(origem);
                              onItemSelecionado();
                            }

                            if (modoCompacto) {
                              return Card(
                                elevation: isSelected ? 2 : 0.5,
                                margin: const EdgeInsets.only(bottom: 8),
                                color: isSelected
                                    ? Colors.red[50]
                                    : Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(
                                    color: isSelected
                                        ? Colors.red[700]!
                                        : Colors.grey.shade300,
                                    width: isSelected ? 1.8 : 1,
                                  ),
                                ),
                                child: InkWell(
                                  onTap: selecionar,
                                  borderRadius: BorderRadius.circular(12),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                origem.nome,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 16,
                                                  color: isSelected
                                                      ? Colors.red[900]
                                                      : Colors.black87,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                origem.descricao,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.grey[700],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        if (isSelected)
                                          Icon(
                                            Icons.check_circle,
                                            color: Colors.red[700],
                                            size: 20,
                                          ),
                                        const SizedBox(width: 4),
                                        Icon(
                                          Icons.chevron_right,
                                          color: Colors.grey[600],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }

                            return GestureDetector(
                              onTap: selecionar,
                              child: Container(
                                margin: const EdgeInsets.symmetric(vertical: 4),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? Colors.grey[400]
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  origem.nome,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: isSelected
                                        ? Colors.black
                                        : Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  );
                },
            detalheBuilder:
                (
                  context, {
                  required modoCompacto,
                  required onVoltarLista,
                }) {
                  if (origemSelecionada == null) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          "Selecione uma origem no menu ao lado.",
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 16, color: Colors.grey),
                        ),
                      ),
                    );
                  }

                  return ListView(
                    padding: appListPaddingWithBottomInset(
                      context,
                      const EdgeInsets.all(16),
                    ),
                    children: [
                            // Título da Origem
                            Text(
                              origemSelecionada.nome,
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 8),

                            // Lore / Descrição
                            Text(
                              origemSelecionada.descricao,
                              style: const TextStyle(
                                fontSize: 14,
                                color: Colors.black87,
                                height: 1.3,
                              ),
                              textAlign: TextAlign.justify,
                            ),
                            const SizedBox(height: 16),
                            const Divider(),

                            // 1. Itens Iniciais (Grátis)
                            Row(
                              children: [
                                Icon(
                                  Icons.inventory_2_outlined,
                                  color: Colors.red[800],
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    "Itens Iniciais (Recebidos Gratuitamente)",
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: origemSelecionada.itensIniciais.map((
                                item,
                              ) {
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.grey[100],
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: Colors.grey[350]!),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.check,
                                        size: 16,
                                        color: Colors.green,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          item,
                                          style: const TextStyle(fontSize: 12),
                                          softWrap: true,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 16),
                            const Divider(),

                            // 2. Benefícios da Origem
                            SizedBox(
                              width: double.infinity,
                              child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  const Text(
                                    "Benefícios da Origem",
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                                  Text(
                                    metaBeneficios == 2
                                        ? "Escolha exatamente 2"
                                        : "Escolha $metaBeneficios benefício",
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey[700],
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              origemSelecionada.beneficiosEspeciais != null &&
                                      origemSelecionada
                                          .beneficiosEspeciais!
                                          .isNotEmpty
                                  ? origemSelecionada.beneficiosEspeciais!
                                  : "Você pode escolher 2 perícias, 2 poderes ou 1 perícia e 1 poder.",
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey[600],
                              ),
                            ),
                            const SizedBox(height: 12),

                            // A. Poder Único (Destaque Especial, resolvido via poderUnicoId)
                            if (origemSelecionada
                                .poderUnico
                                .key
                                .isNotEmpty) ...[
                              _buildCardPoderUnico(
                                context,
                                origemSelecionada.poderUnico,
                                cubit,
                              ),
                              const SizedBox(height: 12),
                            ],

                            // B. Perícias Disponíveis
                            if (origemSelecionada
                                .periciasOpcoes
                                .isNotEmpty) ...[
                              const Text(
                                "Perícias Disponíveis:",
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: Colors.black87,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Column(
                                children: origemSelecionada.periciasOpcoes.map((
                                  sigla,
                                ) {
                                  final isSelected = widget
                                      .state
                                      .periciasEscolhidasOrigem
                                      .contains(sigla);
                                  final pericia = BancoDePericias.getByKey(
                                    sigla,
                                  );
                                  final jaTreinadaNaClasse = widget.state
                                      .periciaJaTreinada(sigla);

                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Material(
                                      color: jaTreinadaNaClasse
                                          ? Colors.grey[100]
                                          : (isSelected
                                                ? Colors.red[50]
                                                : Colors.white),
                                      borderRadius: BorderRadius.circular(12),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(12),
                                        onTap: jaTreinadaNaClasse
                                            ? null
                                            : () => cubit.togglePericiaOrigem(
                                                sigla,
                                              ),
                                        child: Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            border: Border.all(
                                              color: jaTreinadaNaClasse
                                                  ? Colors.grey[300]!
                                                  : (isSelected
                                                        ? Colors.red[800]!
                                                        : Colors.grey[350]!),
                                              width: isSelected ? 1.8 : 1,
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      pericia.label,
                                                      style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        fontSize: 14,
                                                        color:
                                                            jaTreinadaNaClasse
                                                            ? Colors.grey[500]
                                                            : (isSelected
                                                                  ? Colors
                                                                        .red[900]
                                                                  : Colors
                                                                        .black87),
                                                      ),
                                                    ),
                                                  ),
                                                  Container(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 7,
                                                          vertical: 2,
                                                        ),
                                                    decoration: BoxDecoration(
                                                      color: jaTreinadaNaClasse
                                                          ? Colors.grey[300]
                                                          : const Color(
                                                              0xFF334155,
                                                            ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            6,
                                                          ),
                                                    ),
                                                    child: Text(
                                                      pericia.atributoChave,
                                                      style: TextStyle(
                                                        fontSize: 10.5,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        color:
                                                            jaTreinadaNaClasse
                                                            ? Colors.grey[600]
                                                            : Colors.white,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  if (jaTreinadaNaClasse)
                                                    Text(
                                                      'Já treinada',
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        fontStyle:
                                                            FontStyle.italic,
                                                        color: Colors.grey[500],
                                                      ),
                                                    )
                                                  else if (isSelected)
                                                    Icon(
                                                      Icons
                                                          .check_circle_rounded,
                                                      size: 18,
                                                      color: Colors.red[800],
                                                    ),
                                                ],
                                              ),
                                              if (pericia
                                                  .descricao
                                                  .isNotEmpty) ...[
                                                const SizedBox(height: 4),
                                                Text(
                                                  pericia.descricao,
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: jaTreinadaNaClasse
                                                        ? Colors.grey[500]
                                                        : Colors.grey[700],
                                                    height: 1.3,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                              const SizedBox(height: 16),
                            ],

                            // C. Poderes Gerais Disponíveis
                            if (origemSelecionada
                                .poderesGeraisOpcoes
                                .isNotEmpty) ...[
                              SizedBox(
                                width: double.infinity,
                                child: Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  runSpacing: 4,
                                  children: [
                                    const Text(
                                      "Poderes Gerais Disponíveis:",
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                        color: Colors.black87,
                                      ),
                                    ),
                                    if (origemSelecionada
                                            .escolhaLivrePoderCombate ||
                                        origemSelecionada
                                            .escolhaLivrePoderTormenta)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.red[50],
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(
                                            color: Colors.red[300]!,
                                          ),
                                        ),
                                        child: Text(
                                          origemSelecionada
                                                  .escolhaLivrePoderTormenta
                                              ? "Todos os Poderes da Tormenta"
                                              : "Todos os Poderes de Combate",
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.red[900],
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),

                              // Barra de filtro rápida quando escolha livre (Combate ou Tormenta)
                              if (origemSelecionada.escolhaLivrePoderCombate ||
                                  origemSelecionada
                                      .escolhaLivrePoderTormenta) ...[
                                TextField(
                                  controller: _buscaController,
                                  onChanged: (valor) {
                                    setState(() {
                                      _filtroPoderes = valor.trim();
                                    });
                                  },
                                  decoration: InputDecoration(
                                    hintText: origemSelecionada
                                            .escolhaLivrePoderTormenta
                                        ? "Filtrar poderes da Tormenta por nome..."
                                        : "Filtrar poderes de combate por nome...",
                                    prefixIcon: const Icon(
                                      Icons.search,
                                      size: 20,
                                    ),
                                    suffixIcon: _filtroPoderes.isNotEmpty
                                        ? IconButton(
                                            icon: const Icon(
                                              Icons.clear,
                                              size: 18,
                                            ),
                                            onPressed: () {
                                              setState(() {
                                                _filtroPoderes = '';
                                                _buscaController.clear();
                                              });
                                            },
                                          )
                                        : null,
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                              ],

                              ..._filtrarPoderesGerais(
                                origemSelecionada.poderesGeraisOpcoes,
                              ).map((poder) {
                                final ehEspecificoDaOrigem = origemSelecionada
                                    .poderesGeraisOpcoesIds
                                    .contains(poder.key);
                                return _buildCardPoderGeral(
                                  context,
                                  poder,
                                  cubit,
                                  ehEspecificoDaOrigem: ehEspecificoDaOrigem,
                                );
                              }),
                            ],
                            const SizedBox(height: 24),
                          ],
                  );
                },
          ),
        ),
      ],
    );
  }

  List<Poder> _filtrarPoderesGerais(List<Poder> poderes) {
    if (_filtroPoderes.isEmpty) return poderes;
    final termo = _filtroPoderes.toLowerCase();
    return poderes.where((p) {
      final selecionado = widget.state.poderesEscolhidosOrigem.any(
        (sel) => sel.key == p.key,
      );
      if (selecionado) return true;
      return p.nome.toLowerCase().contains(termo) ||
          p.descricao.toLowerCase().contains(termo);
    }).toList();
  }

  Widget _buildCardPoderUnico(
    BuildContext context,
    Poder poder,
    PersonagemCubit cubit,
  ) {
    final isSelected = widget.state.poderesEscolhidosOrigem.any(
      (p) => p.key == poder.key,
    );

    return InkWell(
      onTap: () => cubit.togglePoderOrigem(poder),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected ? Colors.amber[50] : Colors.grey[50],
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? Colors.amber[800]! : Colors.amber[400]!,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.star, color: Colors.amber[800], size: 20),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.amber[800],
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    "PODER ÚNICO",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const Spacer(),
                Checkbox(
                  value: isSelected,
                  activeColor: Colors.amber[800],
                  onChanged: (_) => cubit.togglePoderOrigem(poder),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              poder.nome,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 4),
            Text(
              poder.descricao,
              style: TextStyle(fontSize: 13, color: Colors.grey[800]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCardPoderGeral(
    BuildContext context,
    Poder poder,
    PersonagemCubit cubit, {
    bool ehEspecificoDaOrigem = true,
  }) {
    final isSelected = widget.state.poderesEscolhidosOrigem.any(
      (p) => p.key == poder.key,
    );
    final p = widget.state.personagem;
    final validacao = p.classes.isNotEmpty
        ? PoderValidadorService.validar(
            personagem: p,
            classeDoPersonagem: p.classes[0],
            poder: poder,
          )
        : null;
    final bloqueado =
        !isSelected && validacao != null && !validacao.ehElegivel;

    void aoClicar() {
      if (bloqueado) {
        final motivo = validacao.jaPossui
            ? 'Você já possui este poder.'
            : 'Pré-requisitos não cumpridos: ${validacao.pendencias.map((r) => r.descricao).join(", ")}';
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
          SnackBar(content: Text(motivo), duration: const Duration(seconds: 2)),
        );
        return;
      }
      cubit.togglePoderOrigem(poder);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: aoClicar,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isSelected
                ? Colors.red[50]
                : (bloqueado ? Colors.grey[100] : Colors.white),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected
                  ? Colors.red[700]!
                  : (bloqueado ? Colors.grey[350]! : Colors.grey[300]!),
              width: isSelected ? 1.8 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: isSelected,
                activeColor: Colors.red[800],
                onChanged: bloqueado ? null : (_) => aoClicar(),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          poder.nome,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: bloqueado ? Colors.grey[600] : Colors.black87,
                          ),
                        ),
                        if (ehEspecificoDaOrigem)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.blueGrey[50],
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Colors.blueGrey[200]!),
                            ),
                            child: Text(
                              "Da Origem",
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: Colors.blueGrey[800],
                              ),
                            ),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.orange[50],
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Colors.orange[200]!),
                            ),
                            child: Text(
                              "Combate",
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: Colors.orange[900],
                              ),
                            ),
                          ),
                        if (bloqueado)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.red[50],
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Colors.red[200]!),
                            ),
                            child: Text(
                              validacao.jaPossui
                                  ? "Já possui"
                                  : "Req: ${validacao.pendencias.map((r) => r.descricao).join(', ')}",
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Colors.red[800],
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (poder.preRequisitoTexto.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        "Pré-requisito: ${poder.preRequisitoTexto}",
                        style: TextStyle(
                          fontSize: 11,
                          fontStyle: FontStyle.italic,
                          color: Colors.red[800],
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      poder.descricao,
                      style: TextStyle(fontSize: 13, color: Colors.grey[750]),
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
