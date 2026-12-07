import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../features/ia/data/preferencias_ia_repository.dart';
import '../../../features/ia/domain/entities/proposta_agente.dart';
import '../../../features/ia/domain/ports/agent_gateway.dart';
import '../../../features/ia/presentation/widgets/botao_agente.dart';
import '../../../features/ia/presentation/widgets/tela_sabio_criacao.dart';
import '../../controllers/ficha_controller/personagem_cubit.dart';
import '../../widgets/app_safe_scaffold.dart';
import 'widgets/pagina_atributos.dart';
import 'widgets/pagina_divindades.dart';
import 'widgets/pagina_finalizacao.dart';
import 'widgets/pagina_origens.dart';
import 'widgets/pagina_pericias.dart';
import 'widgets/pagina_racas.dart';
import 'widgets/pagina_selecao_classe.dart';
import 'widgets/pagina_selecao_equipamento.dart';
import 'widgets/pagina_selecao_magias.dart';
import 'widgets/wizard_dialogs.dart';

/// Tela coordenadora do Wizard de Criação de Personagem.
///
/// Gerencia a navegação unidirecional em etapas sequenciais (0 a 8) usando
/// [PageView] e [PageController], sincronizado com o [PersonagemCubit].
class CharacterCreatorScreen extends StatefulWidget {
  final bool iniciarComSabio;
  final AgentGateway? agentGateway;
  final PreferenciasIaRepository? preferenciasIa;

  const CharacterCreatorScreen({
    super.key,
    this.iniciarComSabio = false,
    this.agentGateway,
    this.preferenciasIa,
  });

  @override
  State<CharacterCreatorScreen> createState() => _CharacterCreatorScreenState();
}

class _CharacterCreatorScreenState extends State<CharacterCreatorScreen> {
  static const _totalEtapas = 9;
  late final PageController _pageController;
  late bool _mostrarSabioInicial;

  @override
  void initState() {
    super.initState();
    final stateInicial = context.read<PersonagemCubit>().state;
    _pageController = PageController(initialPage: stateInicial.etapaAtual);
    _mostrarSabioInicial =
        widget.iniciarComSabio &&
        stateInicial.etapaAtual == 0 &&
        stateInicial.personagem.raca == null &&
        stateInicial.personagem.classes.isEmpty;
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  bool _deveMostrarHudAtributos(int etapa) {
    // Visível em Raça (0), Classe (1), Origem (3), Divindade (4) e Perícias (5)
    return etapa == 0 || etapa == 1 || etapa == 3 || etapa == 4 || etapa == 5;
  }

  @override
  Widget build(BuildContext context) {
    if (_mostrarSabioInicial) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) mostrarDialogoDesistencia(context);
        },
        child: TelaSabioCriacao(
          agentGateway: widget.agentGateway,
          preferenciasIa: widget.preferenciasIa,
          onCancelar: () => mostrarDialogoDesistencia(context),
          onAvancarParaEtapas: () =>
              setState(() => _mostrarSabioInicial = false),
        ),
      );
    }

    return BlocListener<PersonagemCubit, PersonagemState>(
      listenWhen: (previous, current) =>
          current.etapaAtual > previous.etapaAtual,
      listener: (context, state) {
        if (_pageController.hasClients) {
          _pageController.animateToPage(
            state.etapaAtual,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut,
          );
        }
      },
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          final cubit = context.read<PersonagemCubit>();
          if (cubit.state.etapaAtual == 2 &&
              cubit.state.metodoAtributos != MetodoAtributos.nenhum) {
            cubit.escolherMetodoAtributos(MetodoAtributos.nenhum);
            return;
          }
          mostrarDialogoDesistencia(context);
        },
        child: Scaffold(
          backgroundColor: const Color(0xFFF4F6F8),
          appBar: PreferredSize(
            preferredSize: const Size.fromHeight(kToolbarHeight),
            child:
                BlocSelector<
                  PersonagemCubit,
                  PersonagemState,
                  ({int etapaAtual, MetodoAtributos metodoAtributos})
                >(
                  selector: (state) => (
                    etapaAtual: state.etapaAtual,
                    metodoAtributos: state.metodoAtributos,
                  ),
                  builder: (context, dados) {
                    return AppBar(
                      systemOverlayStyle: T20SystemUi.estiloClaro,
                      backgroundColor: Colors.white,
                      elevation: 0.5,
                      shadowColor: Colors.black.withValues(alpha: 0.08),
                      iconTheme: const IconThemeData(color: Color(0xFF1F2937)),
                      title: Text(
                        _getTituloEtapa(dados.etapaAtual),
                        style: const TextStyle(
                          color: Color(0xFF111827),
                          fontWeight: FontWeight.bold,
                          fontSize: 17.5,
                        ),
                      ),
                      leading: IconButton(
                        key: const Key('btn_wizard_fechar'),
                        icon: const Icon(Icons.close),
                        tooltip: 'Cancelar criação',
                        onPressed: () {
                          if (dados.etapaAtual == 2 &&
                              dados.metodoAtributos != MetodoAtributos.nenhum) {
                            context
                                .read<PersonagemCubit>()
                                .escolherMetodoAtributos(
                                  MetodoAtributos.nenhum,
                                );
                          } else {
                            mostrarDialogoDesistencia(context);
                          }
                        },
                      ),
                      actions: [
                        Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: Center(
                            child: BotaoAgente(
                              key: const Key('btn_sabio_criacao'),
                              agente: TipoAgente.mentor,
                              rotulo: 'Sábio',
                              compacto: true,
                              estiloClaro: true,
                              iconeOverride: Icons.lock_outline_rounded,
                              motivoDesabilitado:
                                  'O Sábio fica bloqueado após iniciar as etapas de criação.',
                              onPressed: null,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
          ),
          body: SafeArea(
            top: false,
            bottom: false,
            child: Column(
              children: [
                // 1. INDICADOR SEQUENCIAL DE PROGRESSO (1 -> 2 -> 3 ... -> 9)
                BlocSelector<PersonagemCubit, PersonagemState, int>(
                  selector: (state) => state.etapaAtual,
                  builder: (context, etapaAtual) =>
                      _buildStepperSequencial(etapaAtual),
                ),

                // 2. HUD DE ATRIBUTOS VISÍVEL NAS ETAPAS DE SELEÇÃO
                BlocBuilder<PersonagemCubit, PersonagemState>(
                  buildWhen: (prev, curr) =>
                      prev.etapaAtual != curr.etapaAtual ||
                      prev.personagem.atributos != curr.personagem.atributos ||
                      prev.personagem.raca != curr.personagem.raca ||
                      prev.atributosVariaveisRaca !=
                          curr.atributosVariaveisRaca,
                  builder: (context, state) {
                    if (!_deveMostrarHudAtributos(state.etapaAtual)) {
                      return const SizedBox.shrink();
                    }
                    return _buildHudAtributos(state);
                  },
                ),

                // 3. CONTEÚDO COM LIMITE DE LARGURA DE TEXTO PARA LEGIBILIDADE
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: PageView(
                        controller: _pageController,
                        physics: const NeverScrollableScrollPhysics(),
                        children: [
                          // 0: Raça
                          BlocBuilder<PersonagemCubit, PersonagemState>(
                            builder: (context, state) =>
                                PaginaSelecaoRaca(state: state),
                          ),
                          // 1: Classe
                          BlocBuilder<PersonagemCubit, PersonagemState>(
                            builder: (context, state) =>
                                PaginaSelecaoClasse(state: state),
                          ),
                          // 2: Atributos
                          BlocBuilder<PersonagemCubit, PersonagemState>(
                            builder: (context, state) =>
                                PaginaAtributos(state: state),
                          ),
                          // 3: Origem
                          BlocBuilder<PersonagemCubit, PersonagemState>(
                            builder: (context, state) =>
                                PaginaSelecaoOrigem(state: state),
                          ),
                          // 4: Divindade
                          BlocBuilder<PersonagemCubit, PersonagemState>(
                            builder: (context, state) =>
                                PaginaSelecaoDivindade(state: state),
                          ),
                          // 5: Perícias
                          BlocBuilder<PersonagemCubit, PersonagemState>(
                            builder: (context, state) =>
                                PaginaSelecaoPericias(state: state),
                          ),
                          // 6: Equipamento
                          BlocBuilder<PersonagemCubit, PersonagemState>(
                            builder: (context, state) =>
                                PaginaSelecaoEquipamento(state: state),
                          ),
                          // 7: Magias
                          BlocBuilder<PersonagemCubit, PersonagemState>(
                            builder: (context, state) =>
                                PaginaSelecaoMagias(state: state),
                          ),
                          // 8: Finalização
                          const PaginaFinalizacao(),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // 4. RODAPÉ PERTO DO DEDÃO: ÚNICO AVISO DE PENDÊNCIA + BOTÃO "PRÓXIMO"
          bottomNavigationBar: BlocBuilder<PersonagemCubit, PersonagemState>(
            builder: (context, state) {
              if (state.etapaAtual >= _totalEtapas - 1) {
                return const SizedBox.shrink();
              }
              final pendencia = state.validarEtapa(state.etapaAtual);
              final podeAvancar = pendencia == null;
              return Material(
                color: Colors.white,
                elevation: 8,
                child: Container(
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Center(
                      heightFactor: 1,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 720),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                          child: SizedBox(
                            height: 48,
                            width: double.infinity,
                            child: FilledButton.icon(
                              key: const Key('btn_wizard_proximo'),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFB71C1C),
                                foregroundColor: Colors.white,
                                disabledBackgroundColor: const Color(
                                  0xFFE5E7EB,
                                ),
                                disabledForegroundColor: const Color(
                                  0xFF6B7280,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: podeAvancar
                                  ? () => mostrarDialogoConfirmarAvanco(
                                      context,
                                      etapaAtual: state.etapaAtual,
                                      nomeEtapa: _getTituloEtapa(
                                        state.etapaAtual,
                                      ),
                                    )
                                  : null,
                              icon: Icon(
                                podeAvancar
                                    ? Icons.arrow_forward_rounded
                                    : Icons.lock_outline_rounded,
                                size: 18,
                              ),
                              iconAlignment: podeAvancar
                                  ? IconAlignment.end
                                  : IconAlignment.start,
                              label: Text(
                                podeAvancar
                                    ? 'Próximo (${state.etapaAtual + 1}/$_totalEtapas)'
                                    : pendencia,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildStepperSequencial(int etapaAtual) {
    return Container(
      key: const Key('wizard_stepper_sequencial'),
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      'Etapa ${etapaAtual + 1} de $_totalEtapas',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFB71C1C),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      etapaAtual == 0
                          ? 'Iniciando criação'
                          : '$etapaAtual concluída${etapaAtual == 1 ? "" : "s"}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: List.generate(_totalEtapas * 2 - 1, (i) {
                  if (i.isOdd) {
                    final idxAntes = i ~/ 2;
                    final concluida = idxAntes < etapaAtual;
                    return Expanded(
                      child: Container(
                        height: 2.5,
                        color: concluida
                            ? const Color(0xFF15803D)
                            : const Color(0xFFE2E8F0),
                      ),
                    );
                  }
                  final stepIdx = i ~/ 2;
                  final concluida = stepIdx < etapaAtual;
                  final atual = stepIdx == etapaAtual;
                  return Container(
                    width: atual ? 24 : 20,
                    height: atual ? 24 : 20,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: concluida
                          ? const Color(0xFF15803D)
                          : (atual
                                ? const Color(0xFFB71C1C)
                                : const Color(0xFFF1F5F9)),
                      border: Border.all(
                        color: concluida
                            ? const Color(0xFF15803D)
                            : (atual
                                  ? const Color(0xFFB71C1C)
                                  : const Color(0xFFCBD5E1)),
                      ),
                    ),
                    child: concluida
                        ? const Icon(
                            Icons.check_rounded,
                            size: 13,
                            color: Colors.white,
                          )
                        : Text(
                            '${stepIdx + 1}',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: atual
                                  ? Colors.white
                                  : const Color(0xFF64748B),
                            ),
                          ),
                  );
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHudAtributos(PersonagemState state) {
    final p = state.personagem;
    return Container(
      key: const Key('wizard_hud_atributos'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
      decoration: const BoxDecoration(
        color: Color(0xFFF1F5F9),
        border: Border(
          top: BorderSide(color: Color(0xFFE2E8F0)),
          bottom: BorderSide(color: Color(0xFFE2E8F0)),
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: p.atributos.keys.map((sigla) {
              final valorFinal = p.getValorFinal(
                sigla,
                bonusVariaveis: state.atributosVariaveisRaca,
              );
              final valorBase = p.atributos[sigla]?.valor ?? 0;
              final foiAlterado =
                  (p.raca?.modificadores[sigla] ?? 0) != 0 ||
                  state.atributosVariaveisRaca.contains(sigla);

              Color corTexto = const Color(0xFF0F172A);
              if (foiAlterado) {
                corTexto = valorFinal > valorBase
                    ? const Color(0xFF15803D)
                    : const Color(0xFFB91C1C);
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    sigla,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF64748B),
                    ),
                  ),
                  Text(
                    valorFinal >= 0 ? '+$valorFinal' : '$valorFinal',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: corTexto,
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  String _getTituloEtapa(int step) {
    switch (step) {
      case 0:
        return "Escolher Raça";
      case 1:
        return "Escolher Classe";
      case 2:
        return "Definir Atributos";
      case 3:
        return "Escolher Origem";
      case 4:
        return "Escolher Divindade";
      case 5:
        return "Escolher Perícias";
      case 6:
        return "Equipamento Inicial";
      case 7:
        return "Escolher Magias";
      case 8:
        return "Finalização";
      default:
        return "Criação de Personagem";
    }
  }
}
