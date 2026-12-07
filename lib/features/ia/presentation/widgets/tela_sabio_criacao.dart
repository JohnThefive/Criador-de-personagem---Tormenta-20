import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../presentation/widgets/app_safe_scaffold.dart';
import '../../application/cubits/agente_cubit.dart';
import '../../data/builders/contexto_criacao_builder.dart';
import '../../data/firebase_agent_gateway.dart';
import '../../data/preferencias_ia_repository.dart';
import '../../domain/entities/contexto_criacao.dart';
import '../../domain/entities/proposta_agente.dart';
import '../../domain/ports/agent_gateway.dart';
import '../../domain/services/criacao_build_service.dart';
import 'botao_agente.dart';
import 'consentimento_ia_dialog.dart';
import 'reporte_ia_dialog.dart';

/// Primeira tela opcional do Wizard de Criação: o jogador pode consultar o
/// Sábio da Criação (com arquétipo e/ou prompt livre) ou pular diretamente para
/// as 9 etapas manuais — após avançar, o Sábio é bloqueado.
class TelaSabioCriacao extends StatefulWidget {
  final VoidCallback onAvancarParaEtapas;
  final VoidCallback onCancelar;
  final AgentGateway? agentGateway;
  final PreferenciasIaRepository? preferenciasIa;

  const TelaSabioCriacao({
    super.key,
    required this.onAvancarParaEtapas,
    required this.onCancelar,
    this.agentGateway,
    this.preferenciasIa,
  });

  @override
  State<TelaSabioCriacao> createState() => _TelaSabioCriacaoState();
}

class _TelaSabioCriacaoState extends State<TelaSabioCriacao> {
  static const List<String> _arquetipos = [
    'Combatente Corpo a Corpo',
    'Arcanista / Magia',
    'Suporte / Devoto',
    'Furtivo / Especialista',
    'Atirador à Distância',
    'Diplomata / Bardo',
  ];

  late final AgenteCubit<PlanoCriacaoHeroi> _agenteCubit;
  String? _arquetipoSelecionado = _arquetipos.first;
  final TextEditingController _conceitoCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _agenteCubit = AgenteCubit<PlanoCriacaoHeroi>();
  }

  @override
  void dispose() {
    _conceitoCtrl.dispose();
    _agenteCubit.close();
    super.dispose();
  }

  Future<void> _consultarSabio() async {
    final repo = widget.preferenciasIa ?? PreferenciasIaRepository();
    final prefs = await repo.carregar();
    if (!prefs.iaAtivada) {
      if (!mounted) return;
      final aceito = await exibirDialogoConsentimentoIa(
        context,
        preferencias: repo,
      );
      if (!aceito || !mounted) return;
    }

    final gw = widget.agentGateway ?? FirebaseAgentGateway(preferencias: repo);
    final service = CriacaoBuildService(gw);
    final ctx = ContextoCriacaoBuilder.dosCatalogos(
      arquetipo: _arquetipoSelecionado ?? '',
      conceitoLivre: _conceitoCtrl.text.trim(),
    );

    await _agenteCubit.gerar(() => service.recomendarPlano(ctx));
  }

  void _reportar(PlanoCriacaoHeroi plano) {
    if (!mounted) return;
    exibirDialogoReporteIa(
      context,
      agente: 'Sábio da Criação',
      resumoProposta:
          '${plano.racaNome} ${plano.classeNome} | ${plano.resumoConceito}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final estilo = EstiloAgenteUi.de(TipoAgente.mentor);

    return Scaffold(
      backgroundColor: AgenteSheetTokens.fundoSheet,
      appBar: AppBar(
        systemOverlayStyle: T20SystemUi.estiloEscuro,
        backgroundColor: AgenteSheetTokens.fundoSheet,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          key: const Key('btn_sabio_criacao_cancelar'),
          tooltip: 'Cancelar criação',
          icon: const Icon(Icons.close, color: Colors.white70),
          onPressed: widget.onCancelar,
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconeAgente(
              estilo: estilo,
              tamanho: 20,
              cor: estilo.corDestaque,
            ),
            const SizedBox(width: 8),
            const Flexible(
              child: Text(
                'Sábio da Criação',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            key: const Key('btn_sabio_criacao_pular'),
            onPressed: widget.onAvancarParaEtapas,
            style: TextButton.styleFrom(
              foregroundColor: estilo.corDestaque,
            ),
            child: const Text(
              'Pular',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: BlocBuilder<
              AgenteCubit<PlanoCriacaoHeroi>,
              AgenteState<PlanoCriacaoHeroi>
            >(
              bloc: _agenteCubit,
              builder: (context, state) {
                final carregando = state is AgenteCarregando<PlanoCriacaoHeroi>;
                final temProposta =
                    state is AgenteComProposta<PlanoCriacaoHeroi>;

                return Column(
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                        children: [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AgenteSheetTokens.superficieCard,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: estilo.corDestaque.withValues(
                                  alpha: 0.28,
                                ),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        estilo.corPrimaria,
                                        estilo.corSecundaria,
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: estilo.corDestaque.withValues(
                                        alpha: 0.45,
                                      ),
                                    ),
                                  ),
                                  child: Center(
                                    child: IconeAgente(
                                      estilo: estilo,
                                      tamanho: 21,
                                      cor: Colors.white,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Conselho antes de começar',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      SizedBox(height: 4),
                                      Text(
                                        'Escolha um arquétipo ou descreva livremente seu herói. O Sábio consulta os catálogos oficiais de Arton e sugere raça, classe, origem e devoção. Ao entrar nas etapas, o Sábio é bloqueado — lembre-se do que ler aqui.',
                                        style: TextStyle(
                                          color:
                                              AgenteSheetTokens.textoSecundario,
                                          fontSize: 12,
                                          height: 1.4,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          const Text(
                            'Arquétipo base (opcional — toque novamente para modo livre)',
                            style: TextStyle(
                              color: AgenteSheetTokens.textoSecundario,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _arquetipos.map((arq) {
                              final selecionado = _arquetipoSelecionado == arq;
                              return ChipOpcaoAgente(
                                rotulo: arq,
                                selecionado: selecionado,
                                estilo: estilo,
                                onTap: () => setState(() {
                                  _arquetipoSelecionado =
                                      selecionado ? null : arq;
                                }),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            key: const Key('campo_conceito_sabio_criacao'),
                            controller: _conceitoCtrl,
                            maxLength: 240,
                            maxLines: 2,
                            minLines: 1,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                            ),
                            decoration: InputDecoration(
                              hintText:
                                  'Descreva seu herói (ex.: anão paladino focado em escudo e proteção)',
                              hintStyle: const TextStyle(
                                color: AgenteSheetTokens.textoHint,
                                fontSize: 12.5,
                              ),
                              counterStyle: const TextStyle(
                                color: AgenteSheetTokens.textoHint,
                                fontSize: 10.5,
                              ),
                              filled: true,
                              fillColor: AgenteSheetTokens.superficieCampo,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: AgenteSheetTokens.bordaSutil,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                  color: estilo.corDestaque.withValues(
                                    alpha: 0.7,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: 46,
                            child: FilledButton.icon(
                              key: const Key('btn_consultar_sabio_criacao'),
                              style: FilledButton.styleFrom(
                                backgroundColor: estilo.corPrimaria,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: carregando ? null : _consultarSabio,
                              icon: carregando
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : IconeAgente(
                                      estilo: estilo,
                                      tamanho: 18,
                                      cor: estilo.corDestaque,
                                    ),
                              label: Text(
                                carregando
                                    ? 'Consultando catálogos de Arton...'
                                    : (temProposta
                                          ? 'Gerar outra recomendação'
                                          : 'Consultar Sábio'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          switch (state) {
                            AgenteOcioso() => const SizedBox.shrink(),
                            AgenteCarregando() => const Padding(
                              padding: EdgeInsets.symmetric(vertical: 20),
                              child: Center(
                                child: Text(
                                  'Analisando raças, classes, origens e divindades de Tormenta20...',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: AgenteSheetTokens.textoSecundario,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            ),
                            AgenteErro(:final erro) => BannerEstadoAgente(
                              icone: Icons.error_outline,
                              cor: Colors.redAccent,
                              mensagem: erro.mensagemUsuario,
                              rotuloAcao: erro.tentavelNovamente
                                  ? 'Tentar novamente'
                                  : null,
                              onAcao: erro.tentavelNovamente
                                  ? _consultarSabio
                                  : null,
                            ),
                            AgenteObsoleta(:final motivo) => BannerEstadoAgente(
                              icone: Icons.update,
                              cor: AgenteSheetTokens.ouroArton,
                              mensagem: motivo,
                              rotuloAcao: 'Gerar novamente',
                              onAcao: _consultarSabio,
                            ),
                            AgenteComProposta(:final proposta) =>
                              _CardPlanoCriacao(
                                proposta: proposta,
                                onReportar: () => _reportar(proposta.conteudo),
                              ),
                          },
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                      decoration: const BoxDecoration(
                        color: AgenteSheetTokens.fundoSheet,
                        border: Border(
                          top: BorderSide(color: AgenteSheetTokens.bordaSutil),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (temProposta)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.lock_outline_rounded,
                                    size: 14,
                                    color: AgenteSheetTokens.ouroArton,
                                  ),
                                  const SizedBox(width: 6),
                                  const Expanded(
                                    child: Text(
                                      'Memorize suas escolhas: o Sábio será bloqueado nas etapas.',
                                      style: TextStyle(
                                        color: AgenteSheetTokens.ouroArton,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          SizedBox(
                            height: 46,
                            child: temProposta
                                ? FilledButton.icon(
                                    key: const Key(
                                      'btn_iniciar_criacao_pos_sabio',
                                    ),
                                    style: FilledButton.styleFrom(
                                      backgroundColor:
                                          AgenteSheetTokens.ouroArton,
                                      foregroundColor: const Color(0xFF1C1618),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    onPressed: widget.onAvancarParaEtapas,
                                    icon: const Icon(
                                      Icons.arrow_forward_rounded,
                                      size: 18,
                                    ),
                                    label: const Text(
                                      'Iniciar criação do personagem',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14,
                                      ),
                                    ),
                                  )
                                : OutlinedButton(
                                    key: const Key('btn_pular_rodape_sabio'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor:
                                          AgenteSheetTokens.textoSecundario,
                                      side: const BorderSide(
                                        color: AgenteSheetTokens.bordaSutil,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    onPressed: widget.onAvancarParaEtapas,
                                    child: const Text(
                                      'Pular e montar manualmente',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _CardPlanoCriacao extends StatelessWidget {
  final PropostaAgente<PlanoCriacaoHeroi> proposta;
  final VoidCallback onReportar;

  const _CardPlanoCriacao({
    required this.proposta,
    required this.onReportar,
  });

  @override
  Widget build(BuildContext context) {
    final p = proposta.conteudo;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AgenteSheetTokens.superficieCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AgenteSheetTokens.ouroArton.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (proposta.exigeRotuloIa)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AgenteSheetTokens.ouroArton.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AgenteSheetTokens.ouroArton.withValues(
                        alpha: 0.45,
                      ),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.auto_awesome,
                        size: 12,
                        color: AgenteSheetTokens.ouroArton,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Gerado por IA',
                        style: TextStyle(
                          color: AgenteSheetTokens.ouroArton,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              const Spacer(),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: AgenteSheetTokens.textoSecundario,
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: onReportar,
                icon: const Icon(Icons.flag_outlined, size: 14),
                label: const Text('Reportar', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
          for (final aviso in proposta.avisos) ...[
            const SizedBox(height: 4),
            Text(
              aviso.mensagem,
              style: const TextStyle(color: Colors.amberAccent, fontSize: 11.5),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            p.resumoConceito,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w700,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          _LinhaRecomendacao(
            etapa: 'Raça',
            valor: p.racaNome,
            motivo: p.motivoRaca,
          ),
          _LinhaRecomendacao(
            etapa: 'Classe',
            valor: p.caminhoSugerido != null
                ? '${p.classeNome} (${p.caminhoSugerido})'
                : p.classeNome,
            motivo: p.motivoClasse,
          ),
          if (p.atributosPrioritarios.isNotEmpty)
            _LinhaRecomendacao(
              etapa: 'Atributos prioritários',
              valor: p.atributosPrioritarios.join('  ›  '),
            ),
          if (p.origemNome != null)
            _LinhaRecomendacao(
              etapa: 'Origem',
              valor: p.origemNome!,
              motivo: p.motivoOrigem,
            ),
          if (p.divindadeNome != null)
            _LinhaRecomendacao(
              etapa: 'Divindade',
              valor: p.poderConcedidoSugerido != null
                  ? '${p.divindadeNome!} • ${p.poderConcedidoSugerido!}'
                  : p.divindadeNome!,
              motivo: p.motivoDivindade,
            ),
          if (p.periciasSugeridas.isNotEmpty)
            _LinhaRecomendacao(
              etapa: 'Perícias recomendadas',
              valor: p.periciasSugeridas.join(', '),
            ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AgenteSheetTokens.superficieCampo,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AgenteSheetTokens.bordaSutil),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Dica inicial (Nível 1)',
                  style: TextStyle(
                    color: AgenteSheetTokens.ouroArton,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  p.dicaInicial,
                  style: const TextStyle(
                    color: AgenteSheetTokens.textoSecundario,
                    fontSize: 12.5,
                    height: 1.4,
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

class _LinhaRecomendacao extends StatelessWidget {
  final String etapa;
  final String valor;
  final String? motivo;

  const _LinhaRecomendacao({
    required this.etapa,
    required this.valor,
    this.motivo,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            etapa,
            style: const TextStyle(
              color: AgenteSheetTokens.ouroArton,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            valor,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (motivo != null && motivo!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              motivo!,
              style: const TextStyle(
                color: AgenteSheetTokens.textoSecundario,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
