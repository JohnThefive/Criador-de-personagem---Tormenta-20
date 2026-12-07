import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/firebase_agent_gateway.dart';
import '../../data/preferencias_ia_repository.dart';
import '../../data/reporte_ia_repository.dart';
import '../../domain/entities/erro_agente.dart';
import '../../domain/ports/agent_gateway.dart';

/// Diálogo de consentimento na 1ª ativação (ADR-005 / LGPD).
Future<bool> exibirDialogoConsentimentoIa(
  BuildContext context, {
  PreferenciasIaRepository? preferencias,
}) async {
  final repo = preferencias ?? PreferenciasIaRepository();
  final aceito = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.auto_awesome, color: Color(0xFF7B1FA2)),
          SizedBox(width: 8),
          Expanded(child: Text('Ativar recursos de IA?')),
        ],
      ),
      content: const Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Os agentes de IA são opcionais. Sem eles, o app e o Tático offline continuam funcionando 100%.',
          ),
          SizedBox(height: 12),
          Text(
            '• O que é enviado: apenas dados da ficha ou pergunta necessários para a sugestão (nunca dados pessoais nem segredos do Mestre).',
          ),
          SizedBox(height: 6),
          Text('• Para quem: Google (Firebase AI Logic / Gemini).'),
          SizedBox(height: 6),
          Text(
            '• Como desligar: a qualquer momento no botão de IA na tela inicial.',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Não ativar'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Ativar IA'),
        ),
      ],
    ),
  );
  if (aceito == true) {
    await repo.definirConsentimento(true);
    return true;
  }
  return false;
}

/// Sheet enxuto para ligar/desligar IA, ver cota diária e (em debug) testar a conexão.
Future<void> exibirConfiguracoesIaSheet(
  BuildContext context, {
  PreferenciasIaRepository? preferencias,
  AgentGateway? gateway,
}) {
  final repo = preferencias ?? PreferenciasIaRepository();
  final gw = gateway ?? FirebaseAgentGateway(preferencias: repo);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _ConfiguracoesIaSheet(repo: repo, gateway: gw),
  );
}

class _ConfiguracoesIaSheet extends StatefulWidget {
  final PreferenciasIaRepository repo;
  final AgentGateway gateway;

  const _ConfiguracoesIaSheet({required this.repo, required this.gateway});

  @override
  State<_ConfiguracoesIaSheet> createState() => _ConfiguracoesIaSheetState();
}

class _ConfiguracoesIaSheetState extends State<_ConfiguracoesIaSheet> {
  final ReporteIaRepository _reporteRepo = ReporteIaRepository();
  PreferenciasIa? _prefs;
  int _qtdReportes = 0;
  bool _testando = false;
  String? _resultadoTeste;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    final p = await widget.repo.carregar();
    final reportes = await _reporteRepo.listar();
    if (mounted) {
      setState(() {
        _prefs = p;
        _qtdReportes = reportes.length;
      });
    }
  }

  Future<void> _copiarReportesJson() async {
    final json = await _reporteRepo.exportarJson();
    await Clipboard.setData(ClipboardData(text: json));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '$_qtdReportes reporte(s) copiado(s) em JSON para a área de transferência.',
        ),
      ),
    );
  }

  Future<void> _alternar(bool ligar) async {
    if (ligar) {
      await exibirDialogoConsentimentoIa(context, preferencias: widget.repo);
    } else {
      await widget.repo.definirConsentimento(false);
    }
    await _carregar();
  }

  Future<void> _testarConexao() async {
    setState(() {
      _testando = true;
      _resultadoTeste = null;
    });
    try {
      final res = await widget.gateway.gerarJson(
        instrucaoSistema:
            'Responda apenas JSON válido no formato {"ok": true, "mensagem": "..."}.',
        promptUsuario: 'Diga olá em 5 palavras para um teste do Sábio de Arton.',
      );
      if (mounted) {
        setState(() => _resultadoTeste = 'OK: ${res['mensagem'] ?? res}');
      }
    } on ErroAgente catch (e) {
      if (mounted) {
        setState(
          () => _resultadoTeste =
              'Erro (${e.tipo.name}): ${e.mensagemUsuario}${e.detalheTecnico != null ? " [${e.detalheTecnico}]" : ""}',
        );
      }
    } finally {
      if (mounted) setState(() => _testando = false);
      await _carregar();
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = _prefs;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: prefs == null
            ? const SizedBox(
                height: 120,
                child: Center(child: CircularProgressIndicator()),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Recursos de IA (Opcional)',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Usar agentes de IA na nuvem'),
                    subtitle: Text(
                      prefs.iaAtivada
                          ? 'Ativado · Cota hoje: ${prefs.chamadasHoje}/${kDebugMode ? 100 : PreferenciasIaRepository.limiteDiarioPadrao}'
                          : 'Desativado · App funciona 100% offline',
                    ),
                    value: prefs.iaAtivada,
                    onChanged: _alternar,
                  ),
                  if (_qtdReportes > 0) ...[
                    const Divider(),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.flag_outlined),
                      title: Text('Reportes de IA salvos: $_qtdReportes'),
                      subtitle: const Text(
                        'Exporte em JSON para análise ou envio ao desenvolvedor',
                        style: TextStyle(fontSize: 12),
                      ),
                      trailing: TextButton.icon(
                        onPressed: _copiarReportesJson,
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: const Text('Copiar JSON'),
                      ),
                    ),
                  ],
                  if (kDebugMode) ...[
                    const Divider(),
                    OutlinedButton.icon(
                      onPressed: _testando ? null : _testarConexao,
                      icon: _testando
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.bolt),
                      label: const Text('Testar conexão Firebase AI (debug)'),
                    ),
                    if (_resultadoTeste != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _resultadoTeste!,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ],
                ],
              ),
      ),
    );
  }
}
