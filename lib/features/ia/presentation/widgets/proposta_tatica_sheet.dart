import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../application/cubits/agente_cubit.dart';
import '../../domain/entities/contexto_tatico.dart';
import '../../domain/entities/proposta_agente.dart';
import 'botao_agente.dart';

/// Bottom Sheet / Card de revisão do Top-3 do Agente Tático.
///
/// O usuário (jogador ou mestre) apenas lê as 3 sugestões e decide livremente se
/// quer tocar em **Aplicar** em uma delas ou fechar e jogar manualmente.
class PropostaTaticaSheet extends StatelessWidget {
  final AgenteCubit<PlanoTaticoTurno> agenteCubit;
  final VoidCallback onRegenerar;
  final void Function(AcaoTaticaSugerida opcao) onAplicarOpcao;
  final VoidCallback? onReportar;

  const PropostaTaticaSheet({
    super.key,
    required this.agenteCubit,
    required this.onRegenerar,
    required this.onAplicarOpcao,
    this.onReportar,
  });

  static Future<void> exibir(
    BuildContext context, {
    required AgenteCubit<PlanoTaticoTurno> agenteCubit,
    required VoidCallback onRegenerar,
    required void Function(AcaoTaticaSugerida opcao) onAplicarOpcao,
    VoidCallback? onReportar,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AgenteSheetTokens.fundoSheet,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: PropostaTaticaSheet(
            agenteCubit: agenteCubit,
            onRegenerar: onRegenerar,
            onAplicarOpcao: (opcao) {
              onAplicarOpcao(opcao);
              if (Navigator.of(sheetCtx).canPop()) {
                Navigator.of(sheetCtx).pop();
              }
            },
            onReportar: onReportar,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final estilo = EstiloAgenteUi.de(TipoAgente.tatico);

    return BlocBuilder<
      AgenteCubit<PlanoTaticoTurno>,
      AgenteState<PlanoTaticoTurno>
    >(
      bloc: agenteCubit,
      builder: (context, state) {
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.78,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CabecalhoSheetAgente(
                estilo: estilo,
                titulo: 'Sugestões Táticas',
                subtitulo: 'Análise determinística • Offline',
                corSubtitulo: estilo.corDestaque,
                tooltipFechar: 'Fechar e jogar manualmente',
                onFechar: () {
                  agenteCubit.descartar();
                  if (Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                  }
                },
              ),
              const SizedBox(height: 14),

              // Corpo dinâmico conforme máquina de estados do AgenteCubit
              Flexible(
                child: switch (state) {
                  AgenteOcioso<PlanoTaticoTurno>() => const SizedBox.shrink(),
                  AgenteCarregando<PlanoTaticoTurno>() => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: estilo.corDestaque,
                      ),
                    ),
                  ),
                  AgenteErro<PlanoTaticoTurno>(:final erro) =>
                    BannerEstadoAgente(
                      icone: Icons.error_outline,
                      cor: Colors.redAccent,
                      mensagem: erro.mensagemUsuario,
                      rotuloAcao: erro.tentavelNovamente
                          ? 'Tentar novamente'
                          : null,
                      onAcao: erro.tentavelNovamente ? onRegenerar : null,
                    ),
                  AgenteObsoleta<PlanoTaticoTurno>(:final motivo) =>
                    BannerEstadoAgente(
                      icone: Icons.update_rounded,
                      cor: AgenteSheetTokens.ouroArton,
                      mensagem: motivo,
                      rotuloAcao: 'Atualizar sugestões',
                      onAcao: onRegenerar,
                    ),
                  AgenteComProposta<PlanoTaticoTurno>(:final proposta) =>
                    _ListaOpcoesTaticas(
                      proposta: proposta,
                      estilo: estilo,
                      onAplicarOpcao: onAplicarOpcao,
                      onReportar: onReportar,
                    ),
                },
              ),

              const SizedBox(height: 10),
              OutlinedButton(
                key: const Key('btn_fechar_proposta_tatica'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                  foregroundColor: AgenteSheetTokens.textoSecundario,
                  side: const BorderSide(color: AgenteSheetTokens.bordaSutil),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () {
                  agenteCubit.descartar();
                  if (Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                  }
                },
                child: const Text('Fechar e jogar manualmente'),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ListaOpcoesTaticas extends StatelessWidget {
  final PropostaAgente<PlanoTaticoTurno> proposta;
  final EstiloAgenteUi estilo;
  final void Function(AcaoTaticaSugerida opcao) onAplicarOpcao;
  final VoidCallback? onReportar;

  const _ListaOpcoesTaticas({
    required this.proposta,
    required this.estilo,
    required this.onAplicarOpcao,
    this.onReportar,
  });

  @override
  Widget build(BuildContext context) {
    final opcoes = proposta.conteudo.opcoes;

    return ListView(
      shrinkWrap: true,
      children: [
        if (proposta.exigeRotuloIa)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                const Icon(
                  Icons.auto_awesome,
                  size: 14,
                  color: AgenteSheetTokens.ouroArton,
                ),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'Gerado por IA',
                    style: TextStyle(
                      color: AgenteSheetTokens.ouroArton,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (onReportar != null)
                  TextButton(
                    onPressed: onReportar,
                    child: const Text('Reportar'),
                  ),
              ],
            ),
          ),
        for (final aviso in proposta.avisos)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: AgenteSheetTokens.ouroArton.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AgenteSheetTokens.ouroArton.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: AgenteSheetTokens.ouroArton,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    aviso.mensagem,
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        for (int i = 0; i < opcoes.length; i++)
          _CardOpcaoTatica(
            indice: i,
            opcao: opcoes[i],
            estilo: estilo,
            onAplicar: () => onAplicarOpcao(opcoes[i]),
          ),
      ],
    );
  }
}

class _CardOpcaoTatica extends StatelessWidget {
  final int indice;
  final AcaoTaticaSugerida opcao;
  final EstiloAgenteUi estilo;
  final VoidCallback onAplicar;

  const _CardOpcaoTatica({
    required this.indice,
    required this.opcao,
    required this.estilo,
    required this.onAplicar,
  });

  @override
  Widget build(BuildContext context) {
    final ehRecomendada = indice == 0;

    return Container(
      key: Key('card_opcao_tatica_$indice'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AgenteSheetTokens.superficieCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: ehRecomendada
              ? estilo.corDestaque.withValues(alpha: 0.7)
              : AgenteSheetTokens.bordaSutil,
          width: ehRecomendada ? 1.3 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: ehRecomendada
                      ? estilo.corPrimaria
                      : AgenteSheetTokens.superficieCampo,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  ehRecomendada ? '#1 Recomendada' : '#${indice + 1}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (opcao.custoPmTotal > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF312E81).withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '${opcao.custoPmTotal} PM',
                    style: const TextStyle(
                      color: Color(0xFFBFDBFE),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Text(
            opcao.titulo,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            opcao.explicacao,
            style: const TextStyle(
              color: AgenteSheetTokens.textoSecundario,
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
          if (opcao.tagsVantagem.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final tag in opcao.tagsVantagem)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AgenteSheetTokens.superficieCampo,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: AgenteSheetTokens.bordaSutil),
                    ),
                    child: Text(
                      tag,
                      style: TextStyle(
                        color: estilo.corDestaque,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              key: Key('btn_aplicar_opcao_tatica_$indice'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(116, 44),
                backgroundColor: ehRecomendada
                    ? estilo.corPrimaria
                    : AgenteSheetTokens.superficieCampo,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.check_rounded, size: 17),
              label: const Text(
                'Aplicar',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              onPressed: onAplicar,
            ),
          ),
        ],
      ),
    );
  }
}
