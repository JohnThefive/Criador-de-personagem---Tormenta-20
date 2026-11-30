import 'package:flutter/material.dart';
import '../../../../domain/entities/entidade_sessao_lan/sessao_lan_modelos.dart';

/// Modal de Relatório e Estatísticas de Combate da Sessão LAN.
///
/// Reutiliza o visual de métricas do Modo Arena exibindo:
/// 1. Estatísticas individuais do jogador (quando [meuCharId] está presente).
/// 2. Estatísticas e destaques do grupo (maior dano causado, mais dano sofrido,
///    mais ataques, maior golpe, PM gasto e tabela por herói).
Future<void> exibirRelatorioCombateLan(
  BuildContext context,
  RelatorioCombateLan relatorio, {
  String? meuCharId,
}) {
  final meuResumo = meuCharId != null
      ? relatorio.estatisticaDoJogador(meuCharId)
      : null;

  return showDialog<void>(
    context: context,
    builder: (ctx) {
      return Dialog(
        key: const Key('dialog_relatorio_combate_lan'),
        backgroundColor: const Color(0xFF1E293B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        color: relatorio.vitoria
                            ? Colors.amber.withValues(alpha: 0.2)
                            : Colors.blueGrey.withValues(alpha: 0.25),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: relatorio.vitoria
                              ? Colors.amberAccent
                              : Colors.lightBlueAccent,
                          width: 2,
                        ),
                      ),
                      child: Icon(
                        relatorio.vitoria
                            ? Icons.emoji_events_rounded
                            : Icons.flag_rounded,
                        color: relatorio.vitoria
                            ? Colors.amberAccent
                            : Colors.lightBlueAccent,
                        size: 30,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    relatorio.vitoria
                        ? 'VITÓRIA DO GRUPO!'
                        : 'COMBATE ENCERRADO',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: relatorio.vitoria
                          ? Colors.amberAccent
                          : Colors.lightBlueAccent,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.9,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Finalizado em ${relatorio.rodadasTotais} ${relatorio.rodadasTotais == 1 ? "rodada" : "rodadas"} • Dano total do grupo: ${relatorio.danoTotalGrupo} PV',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),

                  if (meuResumo != null) ...[
                    const SizedBox(height: 14),
                    const Divider(color: Colors.white24, height: 1),
                    const SizedBox(height: 12),
                    _secaoTitulo(
                      Icons.person_rounded,
                      'SUAS ESTATÍSTICAS (${meuResumo.nomePersonagem.toUpperCase()})',
                      Colors.orangeAccent,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _metricCard(
                            label: 'Dano Causado',
                            valor: '${meuResumo.danoTotalCausado} PV',
                            icone: Icons.flash_on,
                            cor: Colors.orangeAccent,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _metricCard(
                            label: 'DPR (Dano/Rod.)',
                            valor: meuResumo.dpr.toStringAsFixed(1),
                            icone: Icons.speed,
                            cor: Colors.amberAccent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _metricCard(
                            label: 'Taxa de Acerto',
                            valor:
                                '${meuResumo.taxaAcerto.toStringAsFixed(0)}%',
                            subtitulo:
                                '${meuResumo.totalAcertos}/${meuResumo.totalAtaques} ataques',
                            icone: Icons.gps_fixed,
                            cor: Colors.greenAccent,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _metricCard(
                            label: 'Críticos / Pico',
                            valor: '${meuResumo.totalCriticos}',
                            subtitulo:
                                'Maior golpe: ${meuResumo.maiorDanoGolpe} PV',
                            icone: Icons.star_rounded,
                            cor: Colors.yellowAccent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _metricCard(
                            label: 'Dano Sofrido',
                            valor: '${meuResumo.danoTotalRecebido} PV',
                            icone: Icons.heart_broken_outlined,
                            cor: Colors.redAccent,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _metricCard(
                            label: 'PM Gasto',
                            valor: '${meuResumo.pmGasto} PM',
                            subtitulo: '${meuResumo.magiasLancadas} magias',
                            icone: Icons.auto_awesome,
                            cor: Colors.purpleAccent,
                          ),
                        ),
                      ],
                    ),
                  ],

                  if (relatorio.jogadores.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    const Divider(color: Colors.white24, height: 1),
                    const SizedBox(height: 12),
                    _secaoTitulo(
                      Icons.groups_rounded,
                      'ESTATÍSTICAS DO GRUPO',
                      Colors.lightBlueAccent,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (relatorio.maiorDanoCausado != null)
                          _destaqueChip(
                            '🏆 Maior Dano',
                            '${relatorio.maiorDanoCausado!.nomePersonagem} (${relatorio.maiorDanoCausado!.danoTotalCausado} PV)',
                            Colors.orangeAccent,
                          ),
                        if (relatorio.maiorDanoSofrido != null)
                          _destaqueChip(
                            '🛡️ Mais Dano Sofrido',
                            '${relatorio.maiorDanoSofrido!.nomePersonagem} (${relatorio.maiorDanoSofrido!.danoTotalRecebido} PV)',
                            Colors.redAccent,
                          ),
                        if (relatorio.maisAtaques != null)
                          _destaqueChip(
                            '⚔️ Mais Ataques',
                            '${relatorio.maisAtaques!.nomePersonagem} (${relatorio.maisAtaques!.totalAtaques}x)',
                            Colors.cyanAccent,
                          ),
                        if (relatorio.maiorGolpe != null)
                          _destaqueChip(
                            '⚡ Maior Golpe',
                            '${relatorio.maiorGolpe!.nomePersonagem} (${relatorio.maiorGolpe!.maiorDanoGolpe} PV)',
                            Colors.amberAccent,
                          ),
                        if (relatorio.maiorGastoPm != null)
                          _destaqueChip(
                            '✨ Mais PM Gasto',
                            '${relatorio.maiorGastoPm!.nomePersonagem} (${relatorio.maiorGastoPm!.pmGasto} PM)',
                            Colors.purpleAccent,
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (final j in relatorio.jogadores)
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: j.characterId == meuCharId
                              ? const Color(0xFF172554)
                              : const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: j.characterId == meuCharId
                                ? Colors.lightBlueAccent
                                : Colors.white12,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    j.nomePersonagem,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  'Dano ${j.danoTotalCausado} • DPR ${j.dpr.toStringAsFixed(1)}',
                                  style: const TextStyle(
                                    color: Colors.orangeAccent,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Acerto ${j.taxaAcerto.toStringAsFixed(0)}% (${j.totalAcertos}/${j.totalAtaques}) • Crít ${j.totalCriticos} • Sofrido ${j.danoTotalRecebido} PV • ${j.pmGasto} PM',
                              style: const TextStyle(
                                color: Colors.white60,
                                fontSize: 10.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],

                  const SizedBox(height: 12),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFC62828),
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text(
                      'Fechar Relatório',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

Widget _secaoTitulo(IconData icone, String texto, Color cor) {
  return Row(
    children: [
      Icon(icone, size: 15, color: cor),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          texto,
          style: TextStyle(
            color: cor,
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
          ),
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ],
  );
}

Widget _metricCard({
  required String label,
  required String valor,
  String? subtitulo,
  required IconData icone,
  required Color cor,
}) {
  return Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: const Color(0xFF0F172A),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: Colors.white12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icone, size: 13, color: cor),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(color: Colors.white60, fontSize: 10.5),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          valor,
          style: TextStyle(
            color: cor,
            fontSize: 16,
            fontWeight: FontWeight.w900,
          ),
        ),
        if (subtitulo != null)
          Text(
            subtitulo,
            style: const TextStyle(color: Colors.white54, fontSize: 10),
            overflow: TextOverflow.ellipsis,
          ),
      ],
    ),
  );
}

Widget _destaqueChip(String titulo, String valor, Color cor) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(
      color: const Color(0xFF0F172A),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: cor.withValues(alpha: 0.45)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          titulo,
          style: TextStyle(
            color: cor,
            fontSize: 10,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          valor,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}
