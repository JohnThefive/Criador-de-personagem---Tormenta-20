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
      backgroundColor: const Color(0xFF161622),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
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
        padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [estilo.corPrimaria, estilo.corSecundaria],
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(estilo.icone, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Co-Mestre • Gerar Encontro',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          widget.resumoGrupo,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white60,
                            fontSize: 11.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(
                              widget.nomeMapaDestino != null
                                  ? Icons.map_outlined
                                  : Icons.warning_amber_rounded,
                              size: 12,
                              color: widget.nomeMapaDestino != null
                                  ? Colors.greenAccent.shade200
                                  : Colors.amberAccent,
                            ),
                            const SizedBox(width: 4),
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
                                      : Colors.amberAccent,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fechar',
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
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
                  const SizedBox(width: 8),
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
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: DificuldadeEncontro.values.map((dif) {
                  final ativo = _dificuldade == dif;
                  return ChoiceChip(
                    label: Text(dif.rotulo, style: const TextStyle(fontSize: 12)),
                    selected: ativo,
                    selectedColor: estilo.corPrimaria.withValues(alpha: 0.45),
                    backgroundColor: const Color(0xFF222234),
                    labelStyle: TextStyle(
                      color: ativo ? Colors.amber.shade200 : Colors.white70,
                    ),
                    onSelected: (_) => setState(() => _dificuldade = dif),
                  );
                }).toList(),
              ),
              if (widget.regioesDisponiveis.isNotEmpty) ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<String?>(
                  initialValue: widget.regioesDisponiveis.contains(_regiao)
                      ? _regiao
                      : null,
                  dropdownColor: const Color(0xFF222234),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    labelText: 'Região do Bestiário (opcional)',
                    labelStyle: const TextStyle(
                      color: Colors.white60,
                      fontSize: 12,
                    ),
                    filled: true,
                    fillColor: const Color(0xFF222234),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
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
              const SizedBox(height: 8),
              TextField(
                key: const Key('campo_tema_encontro'),
                controller: _temaCtrl,
                maxLength: 140,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: InputDecoration(
                  hintText:
                      'Tema / terreno (ex.: emboscada na ponte sob tempestade)',
                  hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                  counterStyle: const TextStyle(
                    color: Colors.white38,
                    fontSize: 10,
                  ),
                  filled: true,
                  fillColor: const Color(0xFF222234),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 6),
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
                        height: 44,
                        child: FilledButton.icon(
                          key: const Key('btn_consultar_co_mestre_encontro'),
                          style: FilledButton.styleFrom(
                            backgroundColor: estilo.corPrimaria,
                            foregroundColor: Colors.white,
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
                              : Icon(estilo.icone, size: 18),
                          label: Text(
                            carregando
                                ? 'Calculando ND e montando encontro...'
                                : 'Consultar Co-Mestre',
                            style: const TextStyle(fontWeight: FontWeight.bold),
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
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                        AgenteErro(:final erro) => _BannerCoMestre(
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
                        AgenteObsoleta(:final motivo) => _BannerCoMestre(
                          icone: Icons.update,
                          cor: Colors.amber,
                          mensagem: motivo,
                          rotuloAcao: 'Gerar novamente',
                          onAcao: () => widget.onGerar(_params),
                        ),
                        AgenteComProposta(:final proposta) => _ResultadoEncontro(
                          proposta: proposta,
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
  final bool aplicando;
  final String? nomeMapaDestino;
  final VoidCallback onAplicar;
  final VoidCallback? onReportar;

  const _ResultadoEncontro({
    required this.proposta,
    required this.aplicando,
    this.nomeMapaDestino,
    required this.onAplicar,
    this.onReportar,
  });

  @override
  Widget build(BuildContext context) {
    final s = proposta.conteudo;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF202032),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.purpleAccent.withValues(alpha: 0.45)),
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
                    color: Colors.amber.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.amber.withValues(alpha: 0.5),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.auto_awesome, size: 12, color: Colors.amber),
                      SizedBox(width: 4),
                      Text(
                        'Gerado por IA',
                        style: TextStyle(
                          color: Colors.amber,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'ND ${s.ndEfetivoCalculado.toStringAsFixed(1)} (Alvo ${s.ndAlvo.toStringAsFixed(1)})',
                  style: const TextStyle(
                    color: Colors.greenAccent,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const Spacer(),
              if (onReportar != null)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white54,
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
              style: const TextStyle(color: Colors.amberAccent, fontSize: 11),
            ),
          ],
          const SizedBox(height: 10),
          const Text(
            'Ameaças do Bestiário:',
            style: TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          for (final item in s.itens)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.purple.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${item.quantidade}×',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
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
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
          if (s.perigoAmbiental != null) ...[
            const SizedBox(height: 8),
            _BlocoExtraEncontro(
              icone: Icons.thunderstorm_outlined,
              cor: Colors.orangeAccent,
              titulo: 'Perigo / Armadilha / Clima',
              texto: s.perigoAmbiental!,
            ),
          ],
          if (s.tesouroSugerido != null) ...[
            const SizedBox(height: 6),
            _BlocoExtraEncontro(
              icone: Icons.savings_outlined,
              cor: Colors.amberAccent,
              titulo: 'Tesouro Sugerido',
              texto: s.tesouroSugerido!,
            ),
          ],
          if (s.dicaConducao != null) ...[
            const SizedBox(height: 6),
            Text(
              'Dica tática: ${s.dicaConducao}',
              style: const TextStyle(
                color: Colors.lightBlueAccent,
                fontSize: 11.5,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
          const SizedBox(height: 12),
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
            height: 44,
            child: FilledButton.icon(
              key: const Key('btn_adicionar_encontro_mapa'),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.amber.shade700,
                foregroundColor: Colors.black,
                disabledBackgroundColor: Colors.white12,
                disabledForegroundColor: Colors.white38,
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
                        color: Colors.black,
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
                style: const TextStyle(fontWeight: FontWeight.bold),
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
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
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
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  texto,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF222234),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$rotulo: $valor',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: onMenos,
            icon: const Icon(Icons.remove, size: 16, color: Colors.white70),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: onMais,
            icon: const Icon(Icons.add, size: 16, color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

class _BannerCoMestre extends StatelessWidget {
  final IconData icone;
  final Color cor;
  final String mensagem;
  final String? rotuloAcao;
  final VoidCallback? onAcao;

  const _BannerCoMestre({
    required this.icone,
    required this.cor,
    required this.mensagem,
    this.rotuloAcao,
    this.onAcao,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cor.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icone, color: cor, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  mensagem,
                  style: const TextStyle(color: Colors.white, fontSize: 12.5),
                ),
              ),
            ],
          ),
          if (rotuloAcao != null && onAcao != null) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: onAcao, child: Text(rotuloAcao!)),
            ),
          ],
        ],
      ),
    );
  }
}
