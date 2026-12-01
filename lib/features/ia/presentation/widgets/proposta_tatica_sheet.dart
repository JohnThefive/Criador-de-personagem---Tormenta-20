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
      backgroundColor: const Color(0xFF0F172A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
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

    return BlocBuilder<AgenteCubit<PlanoTaticoTurno>, AgenteState<PlanoTaticoTurno>>(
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
              // Cabeçalho
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      gradient: LinearGradient(
                        colors: [estilo.corPrimaria, estilo.corSecundaria],
                      ),
                    ),
                    child: Icon(estilo.icone, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Sugestões Táticas',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Análise determinística • Offline',
                          style: TextStyle(
                            color: Color(0xFF38BDF8),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fechar e jogar manualmente',
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () {
                      agenteCubit.descartar();
                      if (Navigator.of(context).canPop()) {
                        Navigator.of(context).pop();
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Corpo dinâmico conforme máquina de estados do AgenteCubit
              Flexible(
                child: switch (state) {
                  AgenteOcioso<PlanoTaticoTurno>() => const SizedBox.shrink(),
                  AgenteCarregando<PlanoTaticoTurno>() => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFF38BDF8),
                      ),
                    ),
                  ),
                  AgenteErro<PlanoTaticoTurno>(:final erro) => _BannerEstado(
                    icone: Icons.error_outline,
                    cor: Colors.redAccent,
                    titulo: erro.mensagemUsuario,
                    acaoRotulo: erro.tentavelNovamente
                        ? 'Tentar novamente'
                        : null,
                    onAcao: erro.tentavelNovamente ? onRegenerar : null,
                  ),
                  AgenteObsoleta<PlanoTaticoTurno>(:final motivo) =>
                    _BannerEstado(
                      icone: Icons.update_rounded,
                      cor: Colors.amberAccent,
                      titulo: motivo,
                      acaoRotulo: 'Atualizar sugestões',
                      onAcao: onRegenerar,
                    ),
                  AgenteComProposta<PlanoTaticoTurno>(:final proposta) =>
                    _ListaOpcoesTaticas(
                      proposta: proposta,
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
                  foregroundColor: Colors.white70,
                  side: const BorderSide(color: Colors.white24),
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
  final void Function(AcaoTaticaSugerida opcao) onAplicarOpcao;
  final VoidCallback? onReportar;

  const _ListaOpcoesTaticas({
    required this.proposta,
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
                  color: Colors.amberAccent,
                ),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'Gerado por IA',
                    style: TextStyle(
                      color: Colors.amberAccent,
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
              color: Colors.amber.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.5)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: Colors.amberAccent,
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
            onAplicar: () => onAplicarOpcao(opcoes[i]),
          ),
      ],
    );
  }
}

class _CardOpcaoTatica extends StatelessWidget {
  final int indice;
  final AcaoTaticaSugerida opcao;
  final VoidCallback onAplicar;

  const _CardOpcaoTatica({
    required this.indice,
    required this.opcao,
    required this.onAplicar,
  });

  @override
  Widget build(BuildContext context) {
    final ehRecomendada = indice == 0;
    final corBorda = ehRecomendada
        ? const Color(0xFF38BDF8)
        : Colors.white12;

    return Container(
      key: Key('card_opcao_tatica_$indice'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: corBorda, width: ehRecomendada ? 1.5 : 1),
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
                      ? const Color(0xFF0284C7)
                      : const Color(0xFF334155),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  ehRecomendada ? '#1 Recomendada' : '#${indice + 1}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (opcao.custoPmTotal > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.indigo.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${opcao.custoPmTotal} PM',
                    style: const TextStyle(
                      color: Color(0xFFBFDBFE),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            opcao.titulo,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            opcao.explicacao,
            style: const TextStyle(color: Colors.white70, fontSize: 12.5),
          ),
          if (opcao.tagsVantagem.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final tag in opcao.tagsVantagem)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Text(
                      tag,
                      style: const TextStyle(
                        color: Color(0xFF7DD3FC),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              key: Key('btn_aplicar_opcao_tatica_$indice'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(110, 44),
                backgroundColor: ehRecomendada
                    ? const Color(0xFF0284C7)
                    : const Color(0xFF334155),
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.check_rounded, size: 18),
              label: const Text('Aplicar'),
              onPressed: onAplicar,
            ),
          ),
        ],
      ),
    );
  }
}

class _BannerEstado extends StatelessWidget {
  final IconData icone;
  final Color cor;
  final String titulo;
  final String? acaoRotulo;
  final VoidCallback? onAcao;

  const _BannerEstado({
    required this.icone,
    required this.cor,
    required this.titulo,
    this.acaoRotulo,
    this.onAcao,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cor.withValues(alpha: 0.6)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, color: cor, size: 28),
          const SizedBox(height: 8),
          Text(
            titulo,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 13),
          ),
          if (acaoRotulo != null && onAcao != null) ...[
            const SizedBox(height: 12),
            FilledButton(
              onPressed: onAcao,
              child: Text(acaoRotulo!),
            ),
          ],
        ],
      ),
    );
  }
}
