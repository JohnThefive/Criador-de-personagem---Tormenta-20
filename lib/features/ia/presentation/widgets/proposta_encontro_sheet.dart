import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../application/cubits/agente_cubit.dart';
import '../../domain/entities/contexto_co_mestre.dart';
import '../../domain/entities/proposta_agente.dart';
import 'botao_agente.dart';

typedef PedidoEncontroParams = ({
  int qtdJogadores,
  double nivelMedio,
  DificuldadeEncontro dificuldade,
  String? regiao,
  String tema,
});

/// Bottom sheet do Co-Mestre para geração de encontros equilibrados por ND (RF-IA3).
class PropostaEncontroSheet extends StatefulWidget {
  final AgenteCubit<SugestaoEncontroCoMestre> agenteCubit;
  final int qtdJogadoresInicial;
  final double nivelMedioInicial;
  final String resumoGrupo;
  final String? nomeMapaDestino;
  final List<String> regioesDisponiveis;
  final String? regiaoInicial;
  final void Function(PedidoEncontroParams params) onGerar;
  final Future<void> Function(SugestaoEncontroCoMestre sugestao) onAplicar;
  final VoidCallback? onReportar;

  const PropostaEncontroSheet({
    super.key,
    required this.agenteCubit,
    required this.qtdJogadoresInicial,
    required this.nivelMedioInicial,
    required this.resumoGrupo,
    this.nomeMapaDestino,
    required this.regioesDisponiveis,
    this.regiaoInicial,
    required this.onGerar,
    required this.onAplicar,
    this.onReportar,
  });

  static Future<void> exibir(
    BuildContext context, {
    required AgenteCubit<SugestaoEncontroCoMestre> agenteCubit,
    required int qtdJogadoresInicial,
    required double nivelMedioInicial,
    required String resumoGrupo,
    String? nomeMapaDestino,
    required List<String> regioesDisponiveis,
    String? regiaoInicial,
    required void Function(PedidoEncontroParams params) onGerar,
    required Future<void> Function(SugestaoEncontroCoMestre sugestao) onAplicar,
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
      builder: (_) => PropostaEncontroSheet(
        agenteCubit: agenteCubit,
        qtdJogadoresInicial: qtdJogadoresInicial,
        nivelMedioInicial: nivelMedioInicial,
        resumoGrupo: resumoGrupo,
        nomeMapaDestino: nomeMapaDestino,
        regioesDisponiveis: regioesDisponiveis,
        regiaoInicial: regiaoInicial,
        onGerar: onGerar,
        onAplicar: onAplicar,
        onReportar: onReportar,
      ),
    );
  }

  @override
  State<PropostaEncontroSheet> createState() => _PropostaEncontroSheetState();
}

class _PropostaEncontroSheetState extends State<PropostaEncontroSheet> {
  late int _qtdJogadores;
  late int _nivelMedio;
  DificuldadeEncontro _dificuldade = DificuldadeEncontro.medio;
  String? _regiao;
  final TextEditingController _temaCtrl = TextEditingController();
  bool _aplicando = false;

  @override
  void initState() {
    super.initState();
    _qtdJogadores = widget.qtdJogadoresInicial.clamp(1, 10);
    _nivelMedio = widget.nivelMedioInicial.round().clamp(1, 20);
    _regiao = widget.regiaoInicial;
  }

  @override
  void dispose() {
    _temaCtrl.dispose();
    super.dispose();
  }

  PedidoEncontroParams get _params => (
    qtdJogadores: _qtdJogadores,
    nivelMedio: _nivelMedio.toDouble(),
    dificuldade: _dificuldade,
    regiao: _regiao,
    tema: _temaCtrl.text.trim(),
  );

  @override
  Widget build(BuildContext context) {
    final estilo = EstiloAgenteUi.de(TipoAgente.coMestre);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CabecalhoSheetAgente(
                estilo: estilo,
                titulo: 'Co-Mestre • Gerar Encontro',
                subtitulo: widget.resumoGrupo,
                rodapeTitulo: Row(
                  children: [
                    Icon(
                      widget.nomeMapaDestino != null
                          ? Icons.map_outlined
                          : Icons.warning_amber_rounded,
                      size: 13,
                      color: widget.nomeMapaDestino != null
                          ? Colors.greenAccent.shade200
                          : AgenteSheetTokens.ouroArton,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        widget.nomeMapaDestino != null
                            ? 'Mapa da sessão: ${widget.nomeMapaDestino}'
                            : 'Nenhum mapa conectado à sessão atual',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: widget.nomeMapaDestino != null
                              ? Colors.greenAccent.shade200
                              : AgenteSheetTokens.ouroArton,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                onFechar: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _StepperCompacto(
                      rotulo: 'Jogadores',
                      valor: _qtdJogadores,
                      onMenos: _qtdJogadores > 1
                          ? () => setState(() => _qtdJogadores--)
                          : null,
                      onMais: _qtdJogadores < 10
                          ? () => setState(() => _qtdJogadores++)
                          : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _StepperCompacto(
                      rotulo: 'Nível médio',
                      valor: _nivelMedio,
                      onMenos: _nivelMedio > 1
                          ? () => setState(() => _nivelMedio--)
                          : null,
                      onMais: _nivelMedio < 20
                          ? () => setState(() => _nivelMedio++)
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'Dificuldade',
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
                children: DificuldadeEncontro.values.map((dif) {
                  return ChipOpcaoAgente(
                    rotulo: dif.rotulo,
                    selecionado: _dificuldade == dif,
                    estilo: estilo,
                    onTap: () => setState(() => _dificuldade = dif),
                  );
                }).toList(),
              ),
              if (widget.regioesDisponiveis.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: widget.regioesDisponiveis.contains(_regiao)
                      ? _regiao
                      : null,
                  dropdownColor: AgenteSheetTokens.superficieCard,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    labelText: 'Região do Bestiário (opcional)',
                    labelStyle: const TextStyle(
                      color: AgenteSheetTokens.textoSecundario,
                      fontSize: 12,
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
                        color: estilo.corDestaque.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Todas as regiões'),
                    ),
                    ...widget.regioesDisponiveis.map(
                      (r) => DropdownMenuItem<String?>(
                        value: r,
                        child: Text(r.replaceAll('_', ' ')),
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => _regiao = v),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                key: const Key('campo_tema_encontro'),
                controller: _temaCtrl,
                maxLength: 140,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: InputDecoration(
                  hintText:
                      'Tema / terreno (ex.: emboscada na ponte sob tempestade)',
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
                      color: estilo.corDestaque.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              BlocBuilder<
                AgenteCubit<SugestaoEncontroCoMestre>,
                AgenteState<SugestaoEncontroCoMestre>
              >(
                bloc: widget.agenteCubit,
                builder: (context, state) {
                  final carregando =
                      state is AgenteCarregando<SugestaoEncontroCoMestre>;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 46,
                        child: FilledButton.icon(
                          key: const Key('btn_consultar_co_mestre_encontro'),
                          style: FilledButton.styleFrom(
                            backgroundColor: estilo.corPrimaria,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: carregando
                              ? null
                              : () => widget.onGerar(_params),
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
                                ? 'Calculando ND e montando encontro...'
                                : 'Consultar Co-Mestre',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      switch (state) {
                        AgenteOcioso() => const SizedBox.shrink(),
                        AgenteCarregando() => const Padding(
                          padding: EdgeInsets.symmetric(vertical: 14),
                          child: Center(
                            child: Text(
                              'Validando criaturas do bestiário e orçamento de ND...',
                              style: TextStyle(
                                color: AgenteSheetTokens.textoSecundario,
                                fontSize: 12,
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
                              ? () => widget.onGerar(_params)
                              : null,
                        ),
                        AgenteObsoleta(:final motivo) => BannerEstadoAgente(
                          icone: Icons.update,
                          cor: AgenteSheetTokens.ouroArton,
                          mensagem: motivo,
                          rotuloAcao: 'Gerar novamente',
                          onAcao: () => widget.onGerar(_params),
                        ),
                        AgenteComProposta(:final proposta) => _ResultadoEncontro(
                          proposta: proposta,
                          estilo: estilo,
                          aplicando: _aplicando,
                          nomeMapaDestino: widget.nomeMapaDestino,
                          onReportar: widget.onReportar,
                          onAplicar: () async {
                            setState(() => _aplicando = true);
                            await widget.onAplicar(proposta.conteudo);
                            if (context.mounted) Navigator.of(context).pop();
                          },
                        ),
                      },
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResultadoEncontro extends StatelessWidget {
  final PropostaAgente<SugestaoEncontroCoMestre> proposta;
  final EstiloAgenteUi estilo;
  final bool aplicando;
  final String? nomeMapaDestino;
  final VoidCallback onAplicar;
  final VoidCallback? onReportar;

  const _ResultadoEncontro({
    required this.proposta,
    required this.estilo,
    required this.aplicando,
    this.nomeMapaDestino,
    required this.onAplicar,
    this.onReportar,
  });

  @override
  Widget build(BuildContext context) {
    final s = proposta.conteudo;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AgenteSheetTokens.superficieCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: estilo.corDestaque.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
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
                      color: AgenteSheetTokens.ouroArton.withValues(alpha: 0.45),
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
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'ND ${s.ndEfetivoCalculado.toStringAsFixed(1)} (Alvo ${s.ndAlvo.toStringAsFixed(1)})',
                  style: const TextStyle(
                    color: Colors.greenAccent,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (onReportar != null)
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
            const SizedBox(height: 6),
            Text(
              aviso.mensagem,
              style: const TextStyle(color: Colors.amberAccent, fontSize: 11.5),
            ),
          ],
          const SizedBox(height: 12),
          const Text(
            'Ameaças do Bestiário:',
            style: TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          for (final item in s.itens)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: estilo.corPrimaria.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${item.quantidade}×',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${item.nome} (ND ${item.ndTexto})${item.papelTatico != null ? " — ${item.papelTatico}" : ""}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Text(
            s.ambientacao,
            style: const TextStyle(
              color: AgenteSheetTokens.textoSecundario,
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
          if (s.perigoAmbiental != null) ...[
            const SizedBox(height: 10),
            _BlocoExtraEncontro(
              icone: Icons.thunderstorm_outlined,
              cor: Colors.orangeAccent,
              titulo: 'Perigo / Armadilha / Clima',
              texto: s.perigoAmbiental!,
            ),
          ],
          if (s.tesouroSugerido != null) ...[
            const SizedBox(height: 8),
            _BlocoExtraEncontro(
              icone: Icons.savings_outlined,
              cor: AgenteSheetTokens.ouroArton,
              titulo: 'Tesouro Sugerido',
              texto: s.tesouroSugerido!,
            ),
          ],
          if (s.dicaConducao != null) ...[
            const SizedBox(height: 8),
            Text(
              'Dica tática: ${s.dicaConducao}',
              style: const TextStyle(
                color: Color(0xFF7DD3FC),
                fontSize: 11.5,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (nomeMapaDestino == null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Conecte um mapa à sessão ativa para adicionar estes inimigos.',
                style: TextStyle(
                  color: Colors.amber.shade200,
                  fontSize: 11.5,
                ),
              ),
            ),
          SizedBox(
            height: 46,
            child: FilledButton.icon(
              key: const Key('btn_adicionar_encontro_mapa'),
              style: FilledButton.styleFrom(
                backgroundColor: AgenteSheetTokens.ouroArton,
                foregroundColor: const Color(0xFF1C1618),
                disabledBackgroundColor: Colors.white12,
                disabledForegroundColor: Colors.white38,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: (aplicando || nomeMapaDestino == null)
                  ? null
                  : onAplicar,
              icon: aplicando
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF1C1618),
                      ),
                    )
                  : const Icon(Icons.add_location_alt_outlined, size: 18),
              label: Text(
                aplicando
                    ? 'Adicionando...'
                    : nomeMapaDestino != null
                    ? 'Adicionar em "$nomeMapaDestino"'
                    : 'Sem mapa conectado à sessão',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BlocoExtraEncontro extends StatelessWidget {
  final IconData icone;
  final Color cor;
  final String titulo;
  final String texto;

  const _BlocoExtraEncontro({
    required this.icone,
    required this.cor,
    required this.titulo,
    required this.texto,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cor.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icone, size: 16, color: cor),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: TextStyle(
                    color: cor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  texto,
                  style: const TextStyle(
                    color: AgenteSheetTokens.textoSecundario,
                    fontSize: 12,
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

class _StepperCompacto extends StatelessWidget {
  final String rotulo;
  final int valor;
  final VoidCallback? onMenos;
  final VoidCallback? onMais;

  const _StepperCompacto({
    required this.rotulo,
    required this.valor,
    this.onMenos,
    this.onMais,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: AgenteSheetTokens.superficieCampo,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AgenteSheetTokens.bordaSutil),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            rotulo,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AgenteSheetTokens.textoSecundario,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                '$valor',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Diminuir $rotulo',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                onPressed: onMenos,
                icon: const Icon(Icons.remove, size: 17, color: Colors.white70),
              ),
              IconButton(
                tooltip: 'Aumentar $rotulo',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                onPressed: onMais,
                icon: const Icon(Icons.add, size: 17, color: Colors.white70),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
