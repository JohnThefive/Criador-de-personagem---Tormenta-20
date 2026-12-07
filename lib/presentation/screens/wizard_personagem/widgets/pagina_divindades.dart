import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../../../domain/entities/personagem/divindade.dart';
import '../../../../domain/services/data_services/call_divindades.dart';
import '../../../../domain/services/data_services/call_magias.dart';
import '../../../../domain/services/data_services/call_pericias.dart';
import '../../../../domain/validators/validador_divindade.dart';
import '../../../controllers/ficha_controller/personagem_cubit.dart';
import '../../../../helpers/deuses_jpeg.dart';
import '../../../widgets/app_safe_scaffold.dart';
import '../../../widgets/seletor_mestre_detalhe_responsivo.dart';
import 'pagina_selecao_magias.dart';

class PaginaSelecaoDivindade extends StatefulWidget {
  final PersonagemState state;

  const PaginaSelecaoDivindade({super.key, required this.state});

  @override
  State<PaginaSelecaoDivindade> createState() => _PaginaSelecaoDivindadeState();
}

class _PaginaSelecaoDivindadeState extends State<PaginaSelecaoDivindade> {
  @override
  Widget build(BuildContext context) {
    final divindadeSelecionada = widget.state.divindadeSelecionada;
    final cubit = context.read<PersonagemCubit>();
    final modoEstrito = widget.state.modoEstritoDevocao;
    final exigeDevocao = ValidadorDivindade.exigeDevocao(
      widget.state.personagem,
      modoEstrito: modoEstrito,
    );

    return Column(
      children: [
        // HUD Superior Compacto (reduz overhead vertical na criação)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          color: Colors.grey[200],
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                divindadeSelecionada != null
                    ? (divindadeSelecionada.id == 'o_bem'
                          ? "Paladino • Segue o Bem"
                          : (divindadeSelecionada.id == 'panteao'
                                ? "Clérigo • Cultua o Panteão"
                                : "Devoto de ${divindadeSelecionada.nome}"))
                    : (exigeDevocao
                          ? "Devoção Obrigatória"
                          : "Não Devoto"),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: Colors.black87,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  InkWell(
                    onTap: () {
                      cubit.alternarModoEstritoDevocao(!modoEstrito);
                    },
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: modoEstrito
                            ? Colors.white
                            : Colors.deepPurple[50],
                        border: Border.all(
                          color: modoEstrito
                              ? Colors.grey[400]!
                              : Colors.deepPurple[400]!,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            modoEstrito
                                ? Icons.gavel
                                : Icons.lock_open_rounded,
                            size: 13,
                            color: modoEstrito
                                ? Colors.grey[800]
                                : Colors.deepPurple[800],
                          ),
                          const SizedBox(width: 3),
                          Text(
                            modoEstrito ? "Estrito" : "Livre",
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: modoEstrito
                                  ? Colors.grey[800]
                                  : Colors.deepPurple[800],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  _buildBadgeStatus(),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),

        // Área principal responsiva (lista em tela cheia no celular; lado a lado >= 600 dp)
        Expanded(
          child: SeletorMestreDetalheResponsivo(
            temSelecaoInicial: divindadeSelecionada != null,
            labelVoltarLista: 'Todas as Divindades',
            resumoSelecionado: divindadeSelecionada?.nome ?? 'Não Devoto',
            corListaWide: const Color(0xFFD32F2F),
            corAlcaWide: const Color(0xFFB71C1C),
            listaBuilder:
                (
                  context, {
                  required modoCompacto,
                  required onItemSelecionado,
                }) {
                  return Column(
                    children: [
                      Container(
                        width: double.infinity,
                        color: modoCompacto
                            ? const Color(0xFFD32F2F)
                            : Colors.transparent,
                        padding: const EdgeInsets.all(10),
                        child: Text(
                          "Panteão de Arton",
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: modoCompacto ? 14 : 12,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      if (!modoCompacto)
                        const Divider(color: Colors.white54, height: 1),

                      // Opção 0: Não ser devoto (Pular)
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: modoCompacto ? 12 : 8,
                          vertical: 6,
                        ),
                        child: InkWell(
                          onTap: () {
                            if (exigeDevocao) {
                              return;
                            }
                            cubit.selecionarDivindade(null);
                            onItemSelecionado();
                          },
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              vertical: 10,
                              horizontal: 10,
                            ),
                            decoration: BoxDecoration(
                              color: modoCompacto
                                  ? (divindadeSelecionada == null
                                        ? Colors.grey[100]
                                        : (exigeDevocao
                                              ? Colors.grey[200]
                                              : Colors.white))
                                  : (divindadeSelecionada == null
                                        ? Colors.grey[300]
                                        : (exigeDevocao
                                              ? Colors.black26
                                              : Colors.transparent)),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: modoCompacto
                                    ? (divindadeSelecionada == null
                                          ? Colors.red[700]!
                                          : Colors.grey.shade300)
                                    : Colors.white38,
                                width: modoCompacto && divindadeSelecionada == null
                                    ? 1.6
                                    : 1,
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: modoCompacto
                                  ? MainAxisAlignment.start
                                  : MainAxisAlignment.center,
                              children: [
                                Icon(
                                  exigeDevocao ? Icons.lock : Icons.block,
                                  size: modoCompacto ? 18 : 14,
                                  color: modoCompacto
                                      ? (exigeDevocao
                                            ? Colors.grey[500]
                                            : Colors.black87)
                                      : (divindadeSelecionada == null
                                            ? Colors.black
                                            : Colors.white),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    "Não Devoto",
                                    style: TextStyle(
                                      color: modoCompacto
                                          ? (exigeDevocao
                                                ? Colors.grey[600]
                                                : Colors.black87)
                                          : (divindadeSelecionada == null
                                                ? Colors.black
                                                : (exigeDevocao
                                                      ? Colors.white38
                                                      : Colors.white)),
                                      fontWeight: FontWeight.bold,
                                      fontSize: modoCompacto ? 15 : 13,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (modoCompacto)
                                  Icon(
                                    Icons.chevron_right,
                                    color: Colors.grey[600],
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const Divider(color: Colors.white54, height: 1),

                      // Opções oficiais alternativas: Paladino ("Seguir o Bem") e Clérigo ("Cultuar o Panteão")
                      ..._buildOpcoesAlternativasClasse(
                        cubit: cubit,
                        divindadeSelecionada: divindadeSelecionada,
                        modoCompacto: modoCompacto,
                        onItemSelecionado: onItemSelecionado,
                      ),

                      // Lista das Divindades
                      Expanded(
                        child: ListView.builder(
                          padding: appListPaddingWithBottomInset(
                            context,
                            EdgeInsets.symmetric(
                              horizontal: modoCompacto ? 12 : 8,
                              vertical: modoCompacto ? 6 : 4,
                            ),
                          ),
                          itemCount: BancoDeDivindades.todas.length,
                          itemBuilder: (context, index) {
                            final divindade = BancoDeDivindades.todas[index];
                            final isSelected =
                                divindadeSelecionada?.id == divindade.id;

                            // Verifica elegibilidade oficial desta divindade
                            final elegibilidade =
                                ValidadorDivindade.validarElegibilidade(
                                  personagem: widget.state.personagem,
                                  divindade: divindade,
                                  modoEstrito: modoEstrito,
                                );

                            void selecionar() {
                              cubit.selecionarDivindade(divindade);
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
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    child: Row(
                                      children: [
                                        SimboloDivindade(
                                          idDivindade: divindade.id,
                                          tamanho: 36,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  if (!elegibilidade
                                                      .ehElegivel) ...[
                                                    Icon(
                                                      Icons.block,
                                                      size: 14,
                                                      color: Colors.red[700],
                                                    ),
                                                    const SizedBox(width: 4),
                                                  ],
                                                  Expanded(
                                                    child: Text(
                                                      divindade.nome,
                                                      style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize: 15,
                                                        color: isSelected
                                                            ? Colors.red[900]
                                                            : (!elegibilidade
                                                                      .ehElegivel
                                                                  ? Colors
                                                                        .grey[700]
                                                                  : Colors
                                                                        .black87),
                                                      ),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              Text(
                                                divindade.titulo,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.grey[700],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        if (isSelected)
                                          Icon(
                                            Icons.check_circle,
                                            color: Colors.red[700],
                                            size: 20,
                                          ),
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
                                  vertical: 10,
                                  horizontal: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? Colors.grey[300]
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.start,
                                  children: [
                                    const SizedBox(width: 8),
                                    if (!elegibilidade.ehElegivel) ...[
                                      const Icon(
                                        Icons.block,
                                        size: 14,
                                        color: Colors.white70,
                                      ),
                                      const SizedBox(width: 6),
                                    ] else if (isSelected) ...[
                                      const Icon(
                                        Icons.arrow_right,
                                        size: 16,
                                        color: Colors.black87,
                                      ),
                                    ],
                                    Expanded(
                                      child: Text(
                                        divindade.nome,
                                        style: TextStyle(
                                          color: isSelected
                                              ? Colors.black
                                              : (!elegibilidade.ehElegivel
                                                    ? Colors.white60
                                                    : Colors.white),
                                          fontWeight: isSelected
                                              ? FontWeight.w900
                                              : FontWeight.w600,
                                          fontSize: 13,
                                          letterSpacing: 0.3,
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
                  return divindadeSelecionada == null
                      ? _buildPainelNaoDevoto(exigeDevocao)
                      : _buildPainelDivindade(divindadeSelecionada, cubit);
                },
          ),
        ),
      ],
    );
  }

  Widget _buildBadgeStatus() {
    final divindade = widget.state.divindadeSelecionada;
    final modoEstrito = widget.state.modoEstritoDevocao;
    final exigeDevocao = ValidadorDivindade.exigeDevocao(
      widget.state.personagem,
      modoEstrito: modoEstrito,
    );

    if (divindade == null) {
      if (exigeDevocao) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.red[800],
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Text(
            "Devoção Exigida",
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
        );
      }
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.green[700],
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Text(
          "Não Devoto (Pronto)",
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      );
    }

    final elegibilidade = ValidadorDivindade.validarElegibilidade(
      personagem: widget.state.personagem,
      divindade: divindade,
      modoEstrito: modoEstrito,
    );

    if (!elegibilidade.ehElegivel) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.red[800],
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Text(
          "Restrito para sua Classe",
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      );
    }

    // Se é devoto, verifica se precisa escolher canalização
    if (divindade.canalizacaoPermitida == CanalizacaoOpcao.qualquer &&
        widget.state.canalizacaoSelecionada == null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.orange[800],
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Text(
          "Escolha a Energia",
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      );
    }

    // Opções oficiais alternativas sem Poder Concedido (O Bem / O Panteão)
    if (divindade.ehDevocaoSemPoderConcedido) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.green[700],
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Text(
          "Pronto",
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 11.5,
          ),
        ),
      );
    }

    // Validação da cota de poderes concedidos
    final ehDevotoFiel = ValidadorDivindade.ehDevotoFiel(
      widget.state.personagem,
    );
    final cota = widget.state.cotaPoderesConcedidos;
    final selecionados = widget.state.poderesConcedidosSelecionados.length;
    final completo = selecionados == cota;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: completo ? Colors.green[700] : Colors.orange[800],
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        completo
            ? (ehDevotoFiel
                  ? "Devoto Fiel: 2/2 Poderes"
                  : "Poder Concedido: 1/1")
            : (ehDevotoFiel
                  ? "Escolha 2 Poderes ($selecionados/2)"
                  : "Escolha 1 Poder Concedido"),
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _buildPainelNaoDevoto(bool exigeDevocao) {
    return Center(
      child: SingleChildScrollView(
        padding: appListPaddingWithBottomInset(
          context,
          const EdgeInsets.all(24.0),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              exigeDevocao
                  ? Icons.warning_amber_rounded
                  : Icons.shield_outlined,
              size: 64,
              color: exigeDevocao ? Colors.red[700] : Colors.grey[500],
            ),
            const SizedBox(height: 16),
            Text(
              exigeDevocao
                  ? "Devoção Obrigatória!"
                  : "Aventureiro Livre (Não Devoto)",
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: exigeDevocao ? Colors.red[800] : Colors.black87,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              exigeDevocao
                  ? "Sua classe (Clérigo, Druida ou Paladino) exige a escolha de um deus padroeiro no Panteão. Selecione uma divindade no menu ao lado para prosseguir."
                  : "Você optou por não seguir nenhum deus do Panteão. Seu personagem não recebe poderes concedidos, mas tem total liberdade moral e não sofre nenhuma Obrigação ou Restrição sagrada.",
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey[750],
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            if (!exigeDevocao)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.green[50],
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.green[400]!),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.check_circle,
                      size: 18,
                      color: Colors.green,
                    ),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        "Você pode avançar sem escolher um deus",
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.green,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPainelDivindade(Divindade divindade, PersonagemCubit cubit) {
    final modoEstrito = widget.state.modoEstritoDevocao;
    final elegibilidade = ValidadorDivindade.validarElegibilidade(
      personagem: widget.state.personagem,
      divindade: divindade,
      modoEstrito: modoEstrito,
    );
    final ehDevotoFiel = ValidadorDivindade.ehDevotoFiel(
      widget.state.personagem,
    );
    final canalizacaoAtual = widget.state.canalizacaoSelecionada;

    return ListView(
      padding: appListPaddingWithBottomInset(
        context,
        const EdgeInsets.all(16),
      ),
      children: [
        // Símbolo Sagrado (omitido para "O Bem"), Nome e Título da Divindade
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (divindade.id != 'o_bem') ...[
              SimboloDivindade(idDivindade: divindade.id, tamanho: 64),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    divindade.nome,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  Text(
                    divindade.titulo,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Colors.red[900],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Banner Informativo de Elegibilidade / Devoção Fiel
        if (!elegibilidade.ehElegivel)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.red[50],
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.red[400]!),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.error_outline, color: Colors.red[800], size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Restrição de Classe Oficial",
                        style: TextStyle(
                          color: Colors.red[900],
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        elegibilidade.motivoIneligibilidade ?? '',
                        style: TextStyle(color: Colors.red[950], fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        "Para permitir esta escolha, desative o Modo Estrito no topo (Modo Livre / Homebrew).",
                        style: TextStyle(
                          color: Colors.red[900],
                          fontSize: 11,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          )
        else if (ehDevotoFiel && !divindade.ehDevocaoSemPoderConcedido)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF8E1),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.amber[700]!),
            ),
            child: Row(
              children: [
                Icon(Icons.stars_rounded, color: Colors.amber[800], size: 24),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Devoto Fiel (${widget.state.personagem.classes[0].classeDefinicao.nome})",
                        style: TextStyle(
                          color: Colors.amber[900],
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        "Como devoto fiel (membro do clero ou campeão sagrado), você pode escolher 2 poderes concedidos desta divindade (em vez de apenas 1)!",
                        style: TextStyle(
                          color: Color(0xFF5D4037),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

        // Especificações Rápidas
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            if (divindade.simboloSagrado.trim().isNotEmpty)
              _buildSpecBadge(
                icone: Icons.auto_stories_outlined,
                corIcone: Colors.indigo,
                texto: "Símbolo: ${divindade.simboloSagrado}",
              ),
            if (divindade.armaPreferida.trim().isNotEmpty)
              _buildSpecBadge(
                icone: Icons.colorize,
                corIcone: Colors.brown,
                texto: "Arma: ${divindade.armaPreferida}",
              ),
            _buildSpecBadge(
              icone: Icons.bolt,
              corIcone: Colors.amber.shade800,
              texto:
                  "Canalização: ${_nomeCanalizacaoOpcao(divindade.canalizacaoPermitida)}",
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Divider(),

        // Lore / Descrição
        Text(
          divindade.descricao,
          style: const TextStyle(
            fontSize: 14,
            color: Colors.black87,
            height: 1.35,
          ),
          textAlign: TextAlign.justify,
        ),
        const SizedBox(height: 16),

        // Card de Obrigações & Restrições (Destaque Vermelho)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.red[50],
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.red[400]!, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.gavel, color: Colors.red[900], size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "Obrigações & Restrições",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: Colors.red[950],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ...divindade.obrigacoesERestricoes.map(
                (regra) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "• ",
                        style: TextStyle(
                          color: Colors.red[950],
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          regra,
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.red[950],
                            height: 1.3,
                          ),
                          textAlign: TextAlign.justify,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Seletor de Canalização de Energia (quando a divindade permite qualquer)
        if (divindade.canalizacaoPermitida == CanalizacaoOpcao.qualquer) ...[
          const Divider(),
          const Text(
            "Canalização de Energia Sagrada",
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 4),
          Text(
            "Esta divindade aceita ambas as energias. Você deve escolher qual canaliza:",
            style: TextStyle(fontSize: 12, color: Colors.grey[700]),
          ),
          const SizedBox(height: 8),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: InkWell(
                    key: const Key('card_energia_positiva'),
                    onTap: () =>
                        cubit.selecionarCanalizacao(TipoEnergia.positiva),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 10,
                      ),
                      decoration: BoxDecoration(
                        color: canalizacaoAtual == TipoEnergia.positiva
                            ? Colors.amber[50]
                            : Colors.grey[50],
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: canalizacaoAtual == TipoEnergia.positiva
                              ? Colors.amber[700]!
                              : Colors.grey[300]!,
                          width: canalizacaoAtual == TipoEnergia.positiva
                              ? 2
                              : 1,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.wb_sunny_rounded,
                            color: canalizacaoAtual == TipoEnergia.positiva
                                ? Colors.amber[800]
                                : Colors.grey[500],
                            size: 22,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            "Energia Positiva",
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: canalizacaoAtual == TipoEnergia.positiva
                                  ? Colors.amber[900]
                                  : Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            "Cura vivos / Fere mortos-vivos",
                            style: TextStyle(
                              fontSize: 10.5,
                              color: Colors.grey[700],
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: InkWell(
                    key: const Key('card_energia_negativa'),
                    onTap: () =>
                        cubit.selecionarCanalizacao(TipoEnergia.negativa),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 10,
                      ),
                      decoration: BoxDecoration(
                        color: canalizacaoAtual == TipoEnergia.negativa
                            ? Colors.deepPurple[50]
                            : Colors.grey[50],
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: canalizacaoAtual == TipoEnergia.negativa
                              ? Colors.deepPurple[700]!
                              : Colors.grey[300]!,
                          width: canalizacaoAtual == TipoEnergia.negativa
                              ? 2
                              : 1,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.nightlight_round,
                            color: canalizacaoAtual == TipoEnergia.negativa
                                ? Colors.deepPurple[700]
                                : Colors.grey[500],
                            size: 22,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            "Energia Negativa",
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: canalizacaoAtual == TipoEnergia.negativa
                                  ? Colors.deepPurple[900]
                                  : Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            "Dano em vivos / Cura mortos-vivos",
                            style: TextStyle(
                              fontSize: 10.5,
                              color: Colors.grey[700],
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        const Divider(),

        // Seletor de Poder Concedido (omitido nas opções alternativas sem poder concedido)
        if (!divindade.ehDevocaoSemPoderConcedido) ...[
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                const Text(
                  "Poderes Concedidos",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                Text(
                  ehDevotoFiel
                      ? "Escolha 2 poderes (${widget.state.poderesConcedidosSelecionados.length}/2)"
                      : "Escolha 1 poder (${widget.state.poderesConcedidosSelecionados.length}/1)",
                  style: TextStyle(
                    fontSize: 12,
                    color: ehDevotoFiel ? Colors.green[800] : Colors.grey[700],
                    fontWeight:
                        ehDevotoFiel ? FontWeight.bold : FontWeight.normal,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],

        ...divindade.poderesConcedidos.map((poder) {
          final isSelected = widget.state.poderesConcedidosSelecionados.any(
            (p) => p.key == poder.key,
          );

          // Valida pré-requisitos do poder
          final validacaoPoder = ValidadorDivindade.validarPoderConcedido(
            personagem: widget.state.personagem,
            poder: poder,
          );

          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              onTap: () {
                if (!validacaoPoder.ehElegivel && modoEstrito) {
                  return;
                }
                cubit.selecionarPoderConcedido(poder);
              },
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isSelected
                      ? (ehDevotoFiel ? Colors.green[50] : Colors.red[50])
                      : Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isSelected
                        ? (ehDevotoFiel ? Colors.green[700]! : Colors.red[700]!)
                        : Colors.grey[300]!,
                    width: isSelected ? 2 : 1,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2, right: 6),
                      child: Icon(
                        isSelected
                            ? (ehDevotoFiel
                                  ? Icons.check_box_rounded
                                  : Icons.radio_button_checked)
                            : (ehDevotoFiel
                                  ? Icons.check_box_outline_blank_rounded
                                  : Icons.radio_button_unchecked),
                        color: isSelected
                            ? (ehDevotoFiel
                                  ? Colors.green[700]
                                  : Colors.red[800])
                            : Colors.grey[500],
                        size: 22,
                      ),
                    ),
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
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                              if (isSelected)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: ehDevotoFiel
                                        ? Colors.green[100]
                                        : Colors.red[100],
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    ehDevotoFiel
                                        ? "Selecionado (Fiel)"
                                        : "Selecionado",
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: ehDevotoFiel
                                          ? const Color(0xFF1B5E20)
                                          : const Color(0xFFB71C1C),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            poder.descricao,
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey[800],
                              height: 1.25,
                            ),
                          ),
                          if (!validacaoPoder.ehElegivel) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 4,
                              children: validacaoPoder.pendencias.map((pend) {
                                return Chip(
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  padding: EdgeInsets.zero,
                                  labelPadding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                  backgroundColor: Colors.red[100],
                                  label: Text(
                                    "Requer: ${pend.descricao}",
                                    style: const TextStyle(
                                      fontSize: 10,
                                      color: Color(0xFFB71C1C),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
        if (widget.state.poderesConcedidosSelecionados.any(
          (p) => p.key.toLowerCase() == 'conhecimento_enciclopedico',
        ))
          _buildSeletorConhecimentoEnciclopedico(cubit),
        if (widget.state.poderesConcedidosSelecionados.any(
          (p) => p.key.toLowerCase() == 'centelha_magica',
        ))
          _buildSeletorCentelhaMagica(cubit),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildSeletorConhecimentoEnciclopedico(PersonagemCubit cubit) {
    final hooks = widget.state.personagem.escolhasHooks;
    final p1 = hooks['conhecimento_enciclopedico_1']?.toString();
    final p2 = hooks['conhecimento_enciclopedico_2']?.toString();
    final periciasInt = BancoDePericias.todas
        .where((p) => p.atributoChave == 'INT')
        .toList();

    return Card(
      color: Colors.amber.shade50,
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Conhecimento Enciclopédico — 2 Perícias de INT (${(p1 != null ? 1 : 0) + (p2 != null ? 1 : 0)}/2)',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: periciasInt.map((per) {
                final sel = p1 == per.key || p2 == per.key;
                return FilterChip(
                  label: Text(per.label, style: const TextStyle(fontSize: 12)),
                  selected: sel,
                  onSelected: (_) {
                    if (p1 == per.key) {
                      cubit.atualizarEscolhaHook(
                        'conhecimento_enciclopedico_1',
                        null,
                      );
                    } else if (p2 == per.key) {
                      cubit.atualizarEscolhaHook(
                        'conhecimento_enciclopedico_2',
                        null,
                      );
                    } else if (p1 == null || p1.isEmpty) {
                      cubit.atualizarEscolhaHook(
                        'conhecimento_enciclopedico_1',
                        per.key,
                      );
                    } else {
                      cubit.atualizarEscolhaHook(
                        'conhecimento_enciclopedico_2',
                        per.key,
                      );
                    }
                  },
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSeletorCentelhaMagica(PersonagemCubit cubit) {
    final escolhidaId =
        widget.state.personagem.escolhasHooks['centelha_magica']?.toString();
    final magias1 = BancoDeMagias.todas.where((m) => m.circulo == 1).toList();
    final magiaAtual = (escolhidaId != null && escolhidaId.isNotEmpty)
        ? magias1.where((m) => m.id == escolhidaId).firstOrNull
        : null;

    return Card(
      color: Colors.deepPurple.shade50,
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Centelha Mágica — 1 Magia de 1º Círculo (${magiaAtual != null ? "1/1" : "0/1"})',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(height: 8),
            if (magiaAtual != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.deepPurple.shade200),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        magiaAtual.nome,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.deepPurple.shade900,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Ver detalhes e aprimoramentos',
                      icon: const Icon(
                        Icons.info_outline_rounded,
                        size: 20,
                        color: Color(0xFF2563EB),
                      ),
                      onPressed: () =>
                          mostrarModalDetalheMagia(context, magiaAtual),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () async {
                  final sel = await mostrarModalSeletorMagiaDetalhado(
                    context: context,
                    titulo: 'Centelha Mágica — 1º Círculo',
                    subtitulo:
                        'Escolha 1 magia de 1º círculo. Toque no ⓘ para ver descrição e aprimoramentos.',
                    opcoes: magias1,
                    magiaSelecionadaId: magiaAtual?.id,
                  );
                  if (sel != null) {
                    cubit.atualizarEscolhaHook('centelha_magica', sel.id);
                  }
                },
                icon: const Icon(Icons.auto_awesome, size: 16),
                label: Text(
                  magiaAtual != null
                      ? 'Trocar magia (${magiaAtual.nome})'
                      : 'Escolher magia (com detalhes)',
                ),
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.deepPurple.shade900,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSpecBadge({
    required IconData icone,
    required Color corIcone,
    required String texto,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.grey[100],
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 16, color: corIcone),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              texto,
              style: const TextStyle(fontSize: 12),
              softWrap: true,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildOpcoesAlternativasClasse({
    required PersonagemCubit cubit,
    required Divindade? divindadeSelecionada,
    required bool modoCompacto,
    required VoidCallback onItemSelecionado,
  }) {
    final classes = widget.state.personagem.classes;
    if (classes.isEmpty) return const [];
    final idClasse = classes.first.classeDefinicao.idClasse
        .trim()
        .toLowerCase();

    Divindade? opcao;
    Key? chave;
    String titulo = '';
    String subtitulo = '';
    Color corDestaque = const Color(0xFFB45309);

    if (idClasse == 'paladino') {
      opcao = Divindade.seguirOBem;
      chave = const Key('opcao_divindade_seguir_o_bem');
      titulo = 'Seguir o Bem';
      subtitulo = 'Sem deus específico • Código do Herói';
      corDestaque = const Color(0xFFB45309);
    } else if (idClasse == 'clerigo' || idClasse == 'clérigo') {
      opcao = Divindade.panteao;
      chave = const Key('opcao_divindade_panteao');
      titulo = 'Cultuar o Panteão';
      subtitulo = 'Sem Poder Concedido • Maça • Sem corte/perfuração';
      corDestaque = const Color(0xFF1D4ED8);
    } else {
      return const [];
    }

    final selecionada = divindadeSelecionada?.id == opcao.id;

    return [
      Padding(
        padding: EdgeInsets.symmetric(
          horizontal: modoCompacto ? 12 : 8,
          vertical: 6,
        ),
        child: InkWell(
          key: chave,
          onTap: () {
            cubit.selecionarDivindade(opcao);
            onItemSelecionado();
          },
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
            decoration: BoxDecoration(
              color: modoCompacto
                  ? (selecionada
                        ? corDestaque.withValues(alpha: 0.12)
                        : Colors.amber[50])
                  : (selecionada
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.15)),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: modoCompacto
                    ? (selecionada ? corDestaque : corDestaque.withValues(alpha: 0.45))
                    : (selecionada ? Colors.amber : Colors.white54),
                width: selecionada ? 1.8 : 1.1,
              ),
            ),
            child: Row(
              children: [
                if (opcao.id == 'panteao') ...[
                  SvgPicture.asset(
                    'assets/icons/deuses/panteao.svg',
                    width: modoCompacto ? 22 : 18,
                    height: modoCompacto ? 22 : 18,
                    colorFilter: ColorFilter.mode(
                      modoCompacto
                          ? corDestaque
                          : (selecionada ? corDestaque : Colors.amber[200]!),
                      BlendMode.srcIn,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titulo,
                        style: TextStyle(
                          color: modoCompacto
                              ? corDestaque
                              : (selecionada ? Colors.black : Colors.white),
                          fontWeight: FontWeight.w800,
                          fontSize: modoCompacto ? 14.5 : 12.5,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (modoCompacto)
                        Text(
                          subtitulo,
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey[700],
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                if (modoCompacto)
                  Icon(Icons.chevron_right, color: corDestaque),
              ],
            ),
          ),
        ),
      ),
      const Divider(color: Colors.white54, height: 1),
    ];
  }

  String _nomeCanalizacaoOpcao(CanalizacaoOpcao opcao) {
    switch (opcao) {
      case CanalizacaoOpcao.apenasPositiva:
        return "Exclusiva Positiva";
      case CanalizacaoOpcao.apenasNegativa:
        return "Exclusiva Negativa";
      case CanalizacaoOpcao.qualquer:
        return "À Escolha (Positiva ou Negativa)";
    }
  }
}
