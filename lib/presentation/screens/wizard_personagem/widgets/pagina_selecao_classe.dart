import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:t20_creator/domain/entities/habilidades_complexas/linhagem_arcanista.dart';
import '../../../../domain/entities/personagem/classe.dart';
import '../../../../domain/entities/personagem/proficiencias.dart';
import '../../../../domain/services/data_services/call_classes.dart';
import '../../../../domain/services/data_services/call_magias.dart';
import '../../../../domain/services/data_services/call_poderes.dart';
import '../../../../domain/services/powers_service/aprendizado_magia_service.dart';
import '../../../controllers/ficha_controller/personagem_cubit.dart';
import '../../../widgets/app_safe_scaffold.dart';
import '../../../widgets/rpg_icon.dart';
import '../../../widgets/seletor_mestre_detalhe_responsivo.dart';
import '../../ficha/widgets/ficha_tokens.dart';
import 'pagina_selecao_magias.dart';

class PaginaSelecaoClasse extends StatefulWidget {
  final PersonagemState state;

  const PaginaSelecaoClasse({super.key, required this.state});

  @override
  State<PaginaSelecaoClasse> createState() => _PaginaSelecaoClasseState();
}

class _PaginaSelecaoClasseState extends State<PaginaSelecaoClasse> {
  static String _atributoPrincipalClasse(Classe classe) {
    return switch (classe.idClasse.toLowerCase()) {
      'arcanista' => 'INT ou CAR',
      'barbaro' || 'bárbaro' => 'FOR / CON',
      'bardo' => 'CAR',
      'bucaneiro' => 'DES / CAR',
      'cacador' || 'caçador' => 'DES / SAB',
      'cavaleiro' => 'FOR / CON',
      'clerigo' || 'clérigo' => 'SAB',
      'druida' => 'SAB',
      'guerreiro' => 'FOR / DES',
      'inventor' => 'INT',
      'ladino' => 'DES / INT',
      'lutador' => 'FOR / CON',
      'nobre' => 'CAR',
      'paladino' => 'FOR / CAR',
      _ => 'FOR / DES',
    };
  }

  @override
  Widget build(BuildContext context) {
    final classeSelecionada = widget.state.personagem.classes.isNotEmpty
        ? widget.state.personagem.classes[0].classeDefinicao
        : null;

    final caminhoSelecionado = widget.state.personagem.classes.isNotEmpty
        ? widget.state.personagem.classes[0].caminhoEscolhido
        : null;

    final poderesDoBanco = classeSelecionada != null
        ? BancoDePoderes.poderesDaClasse(classeSelecionada.idClasse)
        : <dynamic>[];

    return SeletorMestreDetalheResponsivo(
      temSelecaoInicial: classeSelecionada != null,
      labelVoltarLista: 'Todas as Classes',
      resumoSelecionado: classeSelecionada?.nome,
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
                      "Classes",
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
                    itemCount: BancoDeClasses.todas.length,
                    itemBuilder: (context, index) {
                      final classe = BancoDeClasses.todas[index];
                      final isSelected = classeSelecionada?.nome == classe.nome;

                      void selecionar() {
                        context.read<PersonagemCubit>().selecionarClasse(
                          classe,
                        );
                        onItemSelecionado();
                      }

                      if (modoCompacto) {
                        return Card(
                          elevation: isSelected ? 2 : 0.5,
                          margin: const EdgeInsets.only(bottom: 8),
                          color: isSelected ? Colors.red[50] : Colors.white,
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
                                  CircleAvatar(
                                    radius: 18,
                                    backgroundColor: isSelected
                                        ? Colors.brown.shade900
                                        : Colors.red.shade700,
                                    child: RpgIcon(
                                      iconName: classe.iconeSvg,
                                      size: 18,
                                      color: isSelected
                                          ? Colors.amber
                                          : Colors.white,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          classe.nome,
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
                                          "PV ${classe.pvInicial} (+${classe.pvPorNivel}/nív) • PM ${classe.pmInicial} (+${classe.pmPorNivel}/nív)",
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.grey[700],
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          "Atributo principal: ${_atributoPrincipalClasse(classe)}",
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.red[800],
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
                            vertical: 8,
                            horizontal: 6,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? Colors.grey[400]
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 12,
                                backgroundColor: isSelected
                                    ? Colors.brown.shade900
                                    : Colors.red.shade900,
                                child: RpgIcon(
                                  iconName: classe.iconeSvg,
                                  size: 14,
                                  color: isSelected
                                      ? Colors.amber
                                      : Colors.white,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  classe.nome,
                                  style: TextStyle(
                                    color: isSelected
                                        ? Colors.black
                                        : Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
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
            if (classeSelecionada == null) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    "Selecione uma classe na lista.",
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
                      // Fonte
                      Row(
                        children: [
                          Icon(Icons.circle, color: Colors.red[700], size: 12),
                          const SizedBox(width: 4),
                          const Flexible(
                            child: Text(
                              "Fonte: Tormenta 20",
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Ícone da Classe
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: Colors.red[50],
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.red.shade200,
                              width: 2,
                            ),
                          ),
                          child: RpgIcon(
                            iconName: classeSelecionada.iconeSvg,
                            size: 64,
                            color: Colors.red[800],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Descrição da Classe
                      Text(
                        classeSelecionada.descricaoclasse,
                        style: const TextStyle(
                          fontSize: 14,
                          color: Colors.black87,
                          height: 1.3,
                        ),
                        textAlign: TextAlign.justify,
                      ),
                      const SizedBox(height: 16),

                      // Painel de Proficiências e Equipamentos
                      _PainelProficienciasEquipamentos(
                        classe: classeSelecionada,
                        caminho: caminhoSelecionado,
                      ),
                      const SizedBox(height: 16),

                      // Atributos Mecânicos
                      Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(
                              text: "Pontos de Vida (Nvl 1): ",
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            TextSpan(
                              text:
                                  "${classeSelecionada.pvInicial} + Modificador de Constituição\n",
                            ),
                            const TextSpan(
                              text: "Pontos de Mana (Nvl 1): ",
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            TextSpan(text: "${classeSelecionada.pmInicial}\n"),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Divider(),

                      // 1. CAMINHOS DE CLASSE (NÍVEL 1)
                      if (classeSelecionada.caminhosNivel1.isNotEmpty) ...[
                        Row(
                          children: [
                            const Flexible(
                              child: Text(
                                "Caminhos Arcanos",
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              Icons.circle,
                              color: Colors.red[700],
                              size: 12,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          "Você deve escolher seu caminho no 1º Nível:",
                          style: TextStyle(fontSize: 12),
                        ),
                        const SizedBox(height: 12),
                        ...classeSelecionada.caminhosNivel1.map((caminho) {
                          final isCaminhoSelecionado =
                              caminhoSelecionado?.nome == caminho.nome;
                          return GestureDetector(
                            onTap: () => context
                                .read<PersonagemCubit>()
                                .selecionarCaminhoDaClasse(caminho),
                            child: Card(
                              color: isCaminhoSelecionado
                                  ? Colors.red[50]
                                  : Colors.white,
                              shape: RoundedRectangleBorder(
                                side: BorderSide(
                                  color: isCaminhoSelecionado
                                      ? Colors.red
                                      : Colors.grey[300]!,
                                  width: 2,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      caminho.nome,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: isCaminhoSelecionado
                                            ? Colors.red[900]
                                            : Colors.black,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      caminho.descricao,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                      ],

                      // 2. LINHAGEM (FEITICEIRO)
                      if (caminhoSelecionado?.nome == "Feiticeiro") ...[
                        const SizedBox(height: 16),
                        const Divider(),
                        Row(
                          children: [
                            Icon(Icons.bloodtype, color: Colors.red[700]),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                "Linhagem Sobrenatural",
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          "Sua magia provém de uma herança ancestral. Escolha sua linhagem:",
                          style: TextStyle(fontSize: 12),
                        ),
                        const SizedBox(height: 12),
                        _LinhagemCard(
                          nome: "Dracônica",
                          descricao:
                              "Descende de dragões. Soma Carisma nos PV iniciais, concede RD 5 elemental e +1 de dano por dado no elemento escolhido.",
                          isSelected:
                              widget
                                      .state
                                      .personagem
                                      .classes[0]
                                      .linhagemEscolhida
                                  is LinhagemDraconica,
                          onTap: () {
                            final atual = widget
                                .state
                                .personagem
                                .classes[0]
                                .linhagemEscolhida;
                            final tipoAtual = atual is LinhagemDraconica
                                ? atual.tipoDanoEscolhido
                                : TipoDanoDraconico.fogo;
                            context.read<PersonagemCubit>().selecionarLinhagem(
                              LinhagemDraconica(tipoDanoEscolhido: tipoAtual),
                            );
                          },
                        ),
                        if (widget
                                .state
                                .personagem
                                .classes[0]
                                .linhagemEscolhida
                            is LinhagemDraconica)
                          _buildSeletorElementoDraconico(
                            context,
                            widget
                                    .state
                                    .personagem
                                    .classes[0]
                                    .linhagemEscolhida
                                as LinhagemDraconica,
                          ),
                        _LinhagemCard(
                          nome: "Feérica",
                          descricao:
                              "Ancestralidade das fadas. Torna-se treinado em Enganação e aprende uma magia extra de Encantamento ou Ilusão.",
                          isSelected:
                              widget
                                      .state
                                      .personagem
                                      .classes[0]
                                      .linhagemEscolhida
                                  is LinhagemFeerica,
                          onTap: () {
                            final magiaIdAtual = widget
                                .state
                                .personagem
                                .escolhasHooks['linhagem_feerica_magia']
                                ?.toString();
                            final nomeAtual =
                                (magiaIdAtual != null &&
                                    magiaIdAtual.isNotEmpty)
                                ? BancoDeMagias.getById(magiaIdAtual).nome
                                : "A Escolher";
                            context.read<PersonagemCubit>().selecionarLinhagem(
                              LinhagemFeerica(
                                magiaBonusEncantamentoOuIlusao: nomeAtual,
                              ),
                            );
                          },
                        ),
                        if (widget
                                .state
                                .personagem
                                .classes[0]
                                .linhagemEscolhida
                            is LinhagemFeerica) ...[
                          const SizedBox(height: 8),
                          _buildSeletorMagiaLinhagemFeerica(context),
                          const SizedBox(height: 8),
                        ],
                        _LinhagemCard(
                          nome: "Rubra",
                          descricao:
                              "A mácula da Tormenta corre nas suas veias. Interage com Poderes da Tormenta.",
                          isSelected:
                              widget
                                      .state
                                      .personagem
                                      .classes[0]
                                      .linhagemEscolhida
                                  is LinhagemRubra,
                          onTap: () {
                            context.read<PersonagemCubit>().selecionarLinhagem(
                              LinhagemRubra(),
                            );
                          },
                        ),
                        if (widget
                                .state
                                .personagem
                                .classes[0]
                                .linhagemEscolhida
                            is LinhagemRubra) ...[
                          const SizedBox(height: 8),
                          _buildSeletorPoderLinhagemRubra(context),
                        ],
                      ],

                      if (classeSelecionada.idClasse.toLowerCase() == 'bardo' ||
                          classeSelecionada.idClasse.toLowerCase() ==
                              'druida') ...[
                        const SizedBox(height: 16),
                        const Divider(),
                        _buildSeletorEscolasMagiaClasse(
                          context,
                          classeSelecionada.nome,
                        ),
                      ],

                      // 3. HABILIDADES FIXAS
                      if (classeSelecionada.habilidadesFixas.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        const Divider(),
                        ExpansionTile(
                          title: const Text(
                            "Habilidades de Classe",
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          subtitle: const Text(
                            "Ganha automaticamente ao subir de nível",
                          ),
                          iconColor: Colors.red[900],
                          collapsedIconColor: Colors.grey,
                          children: classeSelecionada.habilidadesFixas.entries
                              .map((entry) {
                                return ListTile(
                                  title: Text(
                                    entry.key,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                  subtitle: Text(
                                    entry.value,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 4,
                                  ),
                                );
                              })
                              .toList(),
                        ),
                      ],

                      // 4. PODERES DA CLASSE
                      if (poderesDoBanco.isNotEmpty) ...[
                        ExpansionTile(
                          title: const Text(
                            "Poderes da Classe",
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          subtitle: const Text(
                            "Pode escolher 1 a cada nível a partir do nível 2",
                          ),
                          iconColor: Colors.red[900],
                          collapsedIconColor: Colors.grey,
                          children: poderesDoBanco.map((poder) {
                            return Container(
                              margin: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 4,
                              ),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.grey[100],
                                border: Border.all(color: Colors.grey[300]!),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.bolt,
                                        size: 16,
                                        color: Colors.orange[700],
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          poder.nome,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        poder.descricao,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Colors.black87,
                                        ),
                                      ),

                                      if (poder.preRequisitoTexto.isNotEmpty)
                                        Text(
                                          poder.preRequisitoTexto,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: Colors.black87,
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  );
          },
    );
  }

  Widget _buildSeletorMagiaLinhagemFeerica(BuildContext context) {
    final cubit = context.read<PersonagemCubit>();
    final escolhidaId =
        widget.state.personagem.escolhasHooks['linhagem_feerica_magia']
            ?.toString();
    final opcoes = BancoDeMagias.todas
        .where(
          (m) =>
              m.circulo == 1 &&
              (m.escola.toLowerCase() == 'encantamento' ||
                  m.escola.toLowerCase() == 'ilusao'),
        )
        .toList();
    final magiaAtual = (escolhidaId != null && escolhidaId.isNotEmpty)
        ? opcoes.where((m) => m.id == escolhidaId).firstOrNull
        : null;

    Future<void> abrirSeletor() async {
      final selecionada = await mostrarModalSeletorMagiaDetalhado(
        context: context,
        titulo: 'Linhagem Feérica — Magia Bônus',
        subtitulo:
            'Escolha 1 magia de 1º círculo de Encantamento ou Ilusão (arcana ou divina). Toque no ⓘ para ver descrição completa e aprimoramentos.',
        opcoes: opcoes,
        magiaSelecionadaId: magiaAtual?.id,
      );
      if (selecionada != null) {
        cubit.atualizarEscolhaHook('linhagem_feerica_magia', selecionada.id);
        cubit.selecionarLinhagem(
          LinhagemFeerica(magiaBonusEncantamentoOuIlusao: selecionada.nome),
        );
      }
    }

    return Card(
      color: Colors.purple.shade50,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.purple.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Linhagem Feérica — +1 Magia de Encantamento ou Ilusão (${magiaAtual != null ? "1/1" : "0/1"})',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.purple.shade900,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.green.shade300),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.check_circle,
                    size: 14,
                    color: Colors.green.shade800,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Perícia Enganação treinada automaticamente',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.green.shade900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (magiaAtual != null) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.purple.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            magiaAtual.nome,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: Colors.purple.shade900,
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Ver detalhes e aprimoramentos',
                          icon: const Icon(
                            Icons.info_outline_rounded,
                            color: Color(0xFF2563EB),
                            size: 20,
                          ),
                          onPressed: () =>
                              mostrarModalDetalheMagia(context, magiaAtual),
                        ),
                      ],
                    ),
                    Text(
                      '${FichaTokens.formatarEscolaMagia(magiaAtual.escola)} • ${magiaAtual.tipo.toUpperCase()} • ${FichaTokens.formatarExecucaoMagia(magiaAtual.execucao.detalhes ?? magiaAtual.execucao.tipo)} • ${FichaTokens.formatarAlcanceMagia(magiaAtual.alcance.detalhes ?? magiaAtual.alcance.tipo)}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.grey.shade700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      magiaAtual.descricao,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, height: 1.3),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: const Key('btn_escolher_magia_feerica'),
                onPressed: abrirSeletor,
                icon: const Icon(Icons.auto_awesome, size: 16),
                label: Text(
                  magiaAtual != null
                      ? 'Trocar magia (${magiaAtual.nome})'
                      : 'Escolher magia (com detalhes e aprimoramentos)',
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.purple.shade900,
                  side: BorderSide(color: Colors.purple.shade400),
                  backgroundColor: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSeletorPoderLinhagemRubra(BuildContext context) {
    final cubit = context.read<PersonagemCubit>();
    final escolhido =
        widget.state.personagem.escolhasHooks['linhagem_rubra_poder']
            ?.toString();
    final elegiveisNivel1 = BancoDePoderesGerais.poderesTormenta
        .where(
          (pod) =>
              pod.poderesTormentaMinimos <= 1 &&
              pod.poderesExigidos.isEmpty &&
              pod.atributosExigidos.isEmpty,
        )
        .toList();
    final poderesTormenta = elegiveisNivel1.isNotEmpty
        ? elegiveisNivel1
        : BancoDePoderesGerais.poderesTormenta;

    return Card(
      color: Colors.red.shade50,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.red.shade300),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Linhagem Rubra — 1 Poder da Tormenta (${escolhido != null ? "1/1" : "0/1"})',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.red.shade900,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Escolha 1 Poder da Tormenta elegível no 1º nível (você perde 1 ponto de Carisma ou outro atributo escolhido):',
              style: TextStyle(fontSize: 11.5, color: Colors.black54),
            ),
            const SizedBox(height: 8),
            ...poderesTormenta.map((pod) {
              final sel = escolhido == pod.key;
              return Card(
                margin: const EdgeInsets.only(bottom: 6),
                color: sel ? Colors.red.shade100 : Colors.white,
                elevation: sel ? 1.5 : 0.4,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(
                    color: sel ? Colors.red.shade700 : Colors.grey.shade300,
                    width: sel ? 1.5 : 1,
                  ),
                ),
                child: ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 2,
                  ),
                  title: Text(
                    pod.nome,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: sel ? Colors.red.shade900 : Colors.black87,
                    ),
                  ),
                  subtitle: Text(
                    pod.descricao,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  trailing: Icon(
                    sel ? Icons.check_circle : Icons.radio_button_unchecked,
                    color: sel ? Colors.red.shade900 : Colors.grey,
                    size: 20,
                  ),
                  onTap: () => cubit.atualizarEscolhaHook(
                    'linhagem_rubra_poder',
                    sel ? null : pod.key,
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildSeletorEscolasMagiaClasse(
    BuildContext context,
    String nomeClasse,
  ) {
    const escolas = [
      (
        id: 'abjuracao',
        nome: 'Abjuração',
        desc:
            'Proteção, barreiras mágicas, anulação de magias e expulsão de criaturas invocadas.',
      ),
      (
        id: 'adivinhacao',
        nome: 'Adivinhação',
        desc: 'Detecção, sentidos místicos e visões do passado ou futuro.',
      ),
      (
        id: 'convocacao',
        nome: 'Convocação',
        desc: 'Transporta matéria e invoca aliados ou obstáculos pelo Éter.',
      ),
      (
        id: 'encantamento',
        nome: 'Encantamento',
        desc: 'Afeta a mente para inspirar aliados ou controlar inimigos.',
      ),
      (
        id: 'evocacao',
        nome: 'Evocação',
        desc: 'Manipula energia pura (fogo, frio, eletricidade, luz, cura e dano).',
      ),
      (
        id: 'ilusao',
        nome: 'Ilusão',
        desc: 'Engana os sentidos com disfarces, cópias e efeitos mentais.',
      ),
      (
        id: 'necromancia',
        nome: 'Necromancia',
        desc: 'Energia negativa, escuridão, drenagem vital e mortos-vivos.',
      ),
      (
        id: 'transmutacao',
        nome: 'Transmutação',
        desc: 'Altera propriedades físicas, melhora atributos, armas e formas.',
      ),
    ];

    final ehBardo = nomeClasse.toLowerCase().contains('bardo');
    final sugeridasIds = ehBardo
        ? const ['evocacao', 'adivinhacao', 'abjuracao', 'ilusao']
        : const ['evocacao', 'adivinhacao', 'abjuracao', 'transmutacao'];

    final cubit = context.read<PersonagemCubit>();
    final atuais = List<String>.from(widget.state.escolasMagiaEscolhidas);

    return Card(
      color: Colors.deepPurple.shade50,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.deepPurple.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Escolas de Magia — $nomeClasse (${atuais.length}/3)',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.deepPurple.shade900,
                    ),
                  ),
                ),
                TextButton.icon(
                  key: const Key('btn_escolas_sugeridas'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: Colors.green.shade800,
                  ),
                  onPressed: () {
                    cubit.atualizarEscolhaHook(
                      'escolas_magia_classe',
                      sugeridasIds.take(3).toList(),
                    );
                  },
                  icon: const Icon(Icons.thumb_up_outlined, size: 15),
                  label: const Text(
                    'Sugeridas',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const Text(
              'Escolha 3 escolas de magia que você poderá lançar (marcadas com "Sugerida" são ótimas para iniciantes):',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 8),
            ...escolas.map((e) {
              final sel = atuais.contains(e.id);
              final sugerida = sugeridasIds.contains(e.id);
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Material(
                  color: sel ? Colors.deepPurple.shade100 : Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      if (sel) {
                        atuais.remove(e.id);
                      } else if (atuais.length < 3) {
                        atuais.add(e.id);
                      }
                      cubit.atualizarEscolhaHook('escolas_magia_classe', atuais);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: sel
                              ? Colors.deepPurple.shade700
                              : Colors.deepPurple.shade100,
                          width: sel ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            sel
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded,
                            size: 18,
                            color: sel
                                ? Colors.deepPurple.shade800
                                : Colors.grey.shade500,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      e.nome,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: sel
                                            ? Colors.deepPurple.shade900
                                            : Colors.black87,
                                      ),
                                    ),
                                    if (sugerida)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.green.shade50,
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(
                                            color: Colors.green.shade300,
                                          ),
                                        ),
                                        child: Text(
                                          'Sugerida',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.green.shade800,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  e.desc,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: Colors.grey.shade700,
                                    height: 1.25,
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
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildSeletorElementoDraconico(
    BuildContext context,
    LinhagemDraconica atual,
  ) {
    String rotulo(TipoDanoDraconico t) => switch (t) {
      TipoDanoDraconico.acido => 'Ácido',
      TipoDanoDraconico.eletricidade => 'Eletricidade',
      TipoDanoDraconico.fogo => 'Fogo',
      TipoDanoDraconico.frio => 'Frio',
    };

    return Container(
      key: const Key('seletor_inline_dragao'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Elemento da Ancestralidade Dracônica',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13,
              color: Colors.orange.shade900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'O elemento escolhido concede RD 5 contra esse dano e +1 de dano por dado em todas as suas magias desse tipo (além de somar Carisma nos PV iniciais).',
            style: TextStyle(
              fontSize: 11.5,
              color: Colors.brown.shade800,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: TipoDanoDraconico.values.map((tipo) {
              final sel = atual.tipoDanoEscolhido == tipo;
              return ChoiceChip(
                selected: sel,
                selectedColor: Colors.orange.shade200,
                label: Text(
                  rotulo(tipo),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: sel ? Colors.orange.shade900 : Colors.black87,
                  ),
                ),
                onSelected: (_) {
                  context.read<PersonagemCubit>().selecionarLinhagem(
                    LinhagemDraconica(tipoDanoEscolhido: tipo),
                  );
                },
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

// Widget auxiliar para os cards de linhagem
class _LinhagemCard extends StatelessWidget {
  final String nome;
  final String descricao;
  final bool isSelected;
  final VoidCallback onTap;

  const _LinhagemCard({
    required this.nome,
    required this.descricao,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Card(
        color: isSelected ? Colors.red[50] : Colors.white,
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: isSelected ? Colors.red : Colors.grey[300]!,
            width: 2,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                nome,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: isSelected ? Colors.red[900] : Colors.black,
                ),
              ),
              const SizedBox(height: 4),
              Text(descricao, style: const TextStyle(fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

class _PainelProficienciasEquipamentos extends StatelessWidget {
  final Classe classe;
  final CaminhoDeClasse? caminho;

  const _PainelProficienciasEquipamentos({
    required this.classe,
    this.caminho,
  });

  @override
  Widget build(BuildContext context) {
    // 1. Armas
    final temMarciais =
        classe.proficiencias.contains(TipoProficiencia.armasMarciais);
    final textoArmas =
        temMarciais ? 'Armas Marciais e Simples' : 'Apenas Armas Simples';

    // 2. Armaduras e Escudos
    final ehArcanista = classe.idClasse.trim().toLowerCase() == 'arcanista';
    final temPesadas =
        classe.proficiencias.contains(TipoProficiencia.armadurasPesadas);
    final temLeves =
        !ehArcanista ||
        classe.proficiencias.contains(TipoProficiencia.armadurasLeves);
    final temEscudos = classe.proficiencias.contains(TipoProficiencia.escudos);

    String textoArmaduras;
    if (!temLeves && !temPesadas && !temEscudos) {
      textoArmaduras = 'Nenhuma';
    } else if (temPesadas) {
      textoArmaduras =
          temEscudos
              ? 'Armaduras Leves, Pesadas e Escudos'
              : 'Armaduras Leves e Pesadas';
    } else if (temLeves) {
      textoArmaduras =
          temEscudos ? 'Armaduras Leves e Escudos' : 'Armaduras Leves';
    } else {
      textoArmaduras = 'Escudos';
    }

    // 3. Conjuração / Foco Mágico
    final regras = AprendizadoMagiaService.obterRegrasIniciais(
      classe.idClasse,
      caminhoId: caminho?.nome,
    );

    String textoConjuracao;
    if (regras.isConjurador) {
      final tipo = regras.tipoMagia == 'arcana' ? 'Arcana' : 'Divina';
      if (ehArcanista && caminho == null) {
        textoConjuracao = 'Conjuradora $tipo (atributo-chave: INT ou CAR)';
      } else if (caminho?.temFocoMagico == true) {
        textoConjuracao =
            'Conjuradora $tipo (atributo-chave: ${regras.atributoChave}, requer Foco Mágico)';
      } else {
        textoConjuracao =
            'Conjuradora $tipo (atributo-chave: ${regras.atributoChave})';
      }
    } else {
      textoConjuracao = 'Não-conjuradora';
    }

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.shield_outlined,
                size: 18,
                color: Colors.red[800],
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Proficiências e Equipamentos',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: Colors.red[900],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _itemInfo(
            icone: Icons.sports_martial_arts,
            rotulo: 'Armas',
            valor: textoArmas,
          ),
          const SizedBox(height: 6),
          _itemInfo(
            icone: Icons.shield,
            rotulo: 'Armaduras e Escudos',
            valor: textoArmaduras,
          ),
          const SizedBox(height: 6),
          _itemInfo(
            icone: Icons.auto_fix_high,
            rotulo: 'Conjuração / Foco Mágico',
            valor: textoConjuracao,
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.amber.shade200),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  size: 15,
                  color: Colors.amber.shade900,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Você selecionará e equipará suas armas, armadura e escudo na Etapa 6 (Equipamento Inicial).',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.brown.shade900,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _itemInfo({
    required IconData icone,
    required String rotulo,
    required String valor,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icone, size: 14, color: const Color(0xFF6B7280)),
        const SizedBox(width: 6),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$rotulo: ',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    color: Color(0xFF374151),
                  ),
                ),
                TextSpan(
                  text: valor,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF1F2937),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

