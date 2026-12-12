import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter/foundation.dart';

import '../domain/entities/erro_agente.dart';
import '../domain/ports/agent_gateway.dart';
import 'firebase_ia_bootstrap.dart';
import 'preferencias_ia_repository.dart';

/// Gateway real usando Firebase AI Logic (Gemini Developer API, plano Spark).
// ponytail: modelo fixo no cliente por ora; mover para Remote Config só se precisar trocar sem release.
class FirebaseAgentGateway implements AgentGateway {
  static const String modeloPadrao = 'gemini-3.5-flash-lite';
  static const List<String> _modelosFallback = [
    'gemini-3.1-flash-lite',
    'gemini-3.8-flash',
  ];
  static const int maxTurnosFerramentas = 5;

  final PreferenciasIaRepository _preferencias;
  final String modelo;
  final int limiteDiario;
  final bool Function() _estaInicializado;
  final Future<bool> Function() _garantirAuth;

  FirebaseAgentGateway({
    PreferenciasIaRepository? preferencias,
    this.modelo = modeloPadrao,
    int? limiteDiario,
    bool Function()? estaInicializado,
    Future<bool> Function()? garantirAuth,
  }) : _preferencias = preferencias ?? PreferenciasIaRepository(),
       limiteDiario =
           limiteDiario ??
           (kDebugMode ? 100 : PreferenciasIaRepository.limiteDiarioPadrao),
       _estaInicializado =
           estaInicializado ?? (() => FirebaseIaBootstrap.inicializado),
       _garantirAuth = garantirAuth ?? FirebaseIaBootstrap.garantirAuthAnonima;

  @override
  Future<Map<String, dynamic>> gerarJson({
    required String instrucaoSistema,
    required String promptUsuario,
    List<FerramentaAgente> ferramentas = const [],
    Duration timeout = const Duration(seconds: 45),
  }) async {
    final prefs = await _preferencias.carregar();
    if (!prefs.iaAtivada) {
      throw const ErroAgente(
        tipo: TipoErroAgente.semConsentimento,
        mensagemUsuario:
            'Os recursos de IA estão desativados. Ative-os nas Configurações de IA.',
      );
    }

    if (!_estaInicializado()) {
      throw const ErroAgente(
        tipo: TipoErroAgente.servicoIndisponivel,
        mensagemUsuario:
            'Serviço de IA indisponível neste dispositivo ou sem conexão.',
        tentavelNovamente: true,
      );
    }

    final autenticado = await _garantirAuth();
    if (!autenticado) {
      final detalheAuth = FirebaseIaBootstrap.ultimoErroAuth;
      throw ErroAgente(
        tipo: TipoErroAgente.semRede,
        mensagemUsuario: detalheAuth != null && detalheAuth.isNotEmpty
            ? 'Falha ao autenticar com o serviço de IA ($detalheAuth).'
            : 'Sem conexão para autenticar com o serviço de IA. Verifique sua internet.',
        detalheTecnico: detalheAuth,
        tentavelNovamente: true,
      );
    }

    final dentroDaCota = await _preferencias.consumirCotaSeDisponivel(
      limiteDiario: limiteDiario,
    );
    if (!dentroDaCota) {
      throw ErroAgente(
        tipo: TipoErroAgente.cotaExcedida,
        mensagemUsuario:
            'Você atingiu o limite diário de $limiteDiario consultas de IA. Tente novamente amanhã.',
      );
    }

    final modelosParaTentar = <String>[
      modelo,
      for (final fb in _modelosFallback)
        if (fb != modelo) fb,
    ];

    FirebaseAIException? ultimoErroSobrecarregado;
    for (var i = 0; i < modelosParaTentar.length; i++) {
      final modeloAtual = modelosParaTentar[i];
      try {
        return await _executarComModelo(
          modeloAtual: modeloAtual,
          instrucaoSistema: instrucaoSistema,
          promptUsuario: promptUsuario,
          ferramentas: ferramentas,
          timeout: timeout,
        );
      } on ErroAgente {
        rethrow;
      } on TimeoutException {
        throw const ErroAgente(
          tipo: TipoErroAgente.timeout,
          mensagemUsuario: 'A IA demorou demais para responder. Tente novamente.',
          tentavelNovamente: true,
        );
      } on SocketException catch (e) {
        throw ErroAgente(
          tipo: TipoErroAgente.semRede,
          mensagemUsuario: 'Sem conexão com a internet para consultar a IA.',
          detalheTecnico: e.message,
          tentavelNovamente: true,
        );
      } on FirebaseAIException catch (e) {
        final msg = e.message.toLowerCase();
        if (msg.contains('quota') ||
            msg.contains('resource_exhausted') ||
            msg.contains('429')) {
          throw ErroAgente(
            tipo: TipoErroAgente.cotaExcedida,
            mensagemUsuario:
                'Limite temporário do serviço de IA atingido. Aguarde um minuto.',
            detalheTecnico: e.message,
            tentavelNovamente: true,
          );
        }
        final sobrecarregado =
            msg.contains('overloaded') ||
            msg.contains('503') ||
            msg.contains('unavailable');
        final modeloIndisponivel =
            sobrecarregado ||
            msg.contains('not found') ||
            msg.contains('404') ||
            msg.contains('no longer available');
        if (modeloIndisponivel && i < modelosParaTentar.length - 1) {
          ultimoErroSobrecarregado = e;
          await Future<void>.delayed(const Duration(milliseconds: 500));
          continue;
        }
        throw ErroAgente(
          tipo: TipoErroAgente.servicoIndisponivel,
          mensagemUsuario: sobrecarregado
              ? 'O servidor de IA está sobrecarregado no momento. Tente novamente em alguns segundos.'
              : 'Não foi possível consultar a IA agora.',
          detalheTecnico: e.message,
          tentavelNovamente: true,
        );
      } catch (e) {
        throw ErroAgente(
          tipo: TipoErroAgente.desconhecido,
          mensagemUsuario: 'Erro inesperado ao consultar a IA.',
          detalheTecnico: e.toString(),
          tentavelNovamente: true,
        );
      }
    }

    throw ErroAgente(
      tipo: TipoErroAgente.servicoIndisponivel,
      mensagemUsuario:
          'O servidor de IA está sobrecarregado no momento. Tente novamente em alguns segundos.',
      detalheTecnico: ultimoErroSobrecarregado?.message,
      tentavelNovamente: true,
    );
  }

  Future<Map<String, dynamic>> _executarComModelo({
    required String modeloAtual,
    required String instrucaoSistema,
    required String promptUsuario,
    required List<FerramentaAgente> ferramentas,
    required Duration timeout,
  }) async {
    final tools = ferramentas.isEmpty
        ? null
        : [
            Tool.functionDeclarations([
              for (final f in ferramentas)
                FunctionDeclaration(
                  f.nome,
                  f.descricao,
                  parameters: {
                    for (final p in f.parametros)
                      p.nome: _converterSchemaParametro(p),
                  },
                  optionalParameters: [
                    for (final p in f.parametros)
                      if (!p.obrigatorio) p.nome,
                  ],
                ),
            ]),
          ];

    final model = FirebaseAI.googleAI().generativeModel(
      model: modeloAtual,
      systemInstruction: Content.system(instrucaoSistema),
      tools: tools,
      generationConfig: GenerationConfig(
        // Evita incompatibilidade da Gemini API ao combinar responseMimeType JSON com tools.
        responseMimeType: ferramentas.isEmpty ? 'application/json' : null,
        maxOutputTokens: 1024,
        // Mantida explicitamente em 1.0 conforme recomendação oficial do Google para modelos Gemini com thinking.
        temperature: 1.0,
        thinkingConfig: ThinkingConfig.withThinkingLevel(ThinkingLevel.low),
      ),
    );

    if (ferramentas.isEmpty) {
      final response = await model
          .generateContent([Content.text(promptUsuario)])
          .timeout(timeout);
      return parseJsonEstrito(response.text);
    }

    final mapaFerramentas = {for (final f in ferramentas) f.nome: f};
    final chat = model.startChat();
    var response = await chat
        .sendMessage(Content.text(promptUsuario))
        .timeout(timeout);

    var turnos = 0;
    while (response.functionCalls.isNotEmpty && turnos < maxTurnosFerramentas) {
      turnos++;
      final respostas = <FunctionResponse>[];
      for (final call in response.functionCalls) {
        final tool = mapaFerramentas[call.name];
        final resultado = tool != null
            ? await tool.executar(call.args)
            : <String, Object?>{'erro': 'Ferramenta desconhecida: ${call.name}'};
        respostas.add(FunctionResponse(call.name, resultado, id: call.id));
      }
      response = await chat
          .sendMessage(Content.functionResponses(respostas))
          .timeout(timeout);
    }

    if (response.functionCalls.isNotEmpty ||
        (response.text == null || response.text!.trim().isEmpty)) {
      response = await chat
          .sendMessage(
            Content.text(
              'Conclua agora e responda exclusivamente com o objeto JSON final solicitado, sem chamar mais ferramentas.',
            ),
          )
          .timeout(timeout);
    }

    return parseJsonEstrito(response.text);
  }

  static Schema _converterSchemaParametro(ParametroFerramenta p) =>
      switch (p.tipo) {
        TipoParametroFerramenta.texto => Schema.string(
          description: p.descricao,
        ),
        TipoParametroFerramenta.numero => Schema.number(
          description: p.descricao,
        ),
        TipoParametroFerramenta.inteiro => Schema.integer(
          description: p.descricao,
        ),
        TipoParametroFerramenta.listaObjetos => Schema.array(
          description: p.descricao,
          items: Schema.object(
            properties: {
              for (final prop in p.propriedadesItem)
                prop.nome: _converterSchemaParametro(prop),
            },
            optionalProperties: [
              for (final prop in p.propriedadesItem)
                if (!prop.obrigatorio) prop.nome,
            ],
          ),
        ),
      };

  /// Decodifica estritamente um objeto JSON retornado pelo modelo (aceita blocos ```json).
  static Map<String, dynamic> parseJsonEstrito(String? texto) {
    if (texto == null || texto.trim().isEmpty) {
      throw const ErroAgente(
        tipo: TipoErroAgente.respostaInvalida,
        mensagemUsuario: 'A IA retornou uma resposta vazia.',
        tentavelNovamente: true,
      );
    }
    var limpo = texto.trim();
    final bloco = RegExp(
      r'^```(?:json)?\s*([\s\S]*?)\s*```$',
      caseSensitive: false,
    ).firstMatch(limpo);
    if (bloco != null) {
      limpo = bloco.group(1)!.trim();
    }

    Map<String, dynamic>? tentarDecodificar(String candidato) {
      try {
        final decoded = jsonDecode(candidato);
        if (decoded is Map<String, dynamic>) return decoded;
      } catch (_) {}
      return null;
    }

    final direto = tentarDecodificar(limpo);
    if (direto != null) return direto;

    final inicio = limpo.indexOf('{');
    final fim = limpo.lastIndexOf('}');
    if (inicio >= 0 && fim > inicio) {
      final extraido = tentarDecodificar(limpo.substring(inicio, fim + 1));
      if (extraido != null) return extraido;
    }

    throw const ErroAgente(
      tipo: TipoErroAgente.respostaInvalida,
      mensagemUsuario: 'A IA retornou um formato inválido.',
      tentavelNovamente: true,
    );
  }
}
