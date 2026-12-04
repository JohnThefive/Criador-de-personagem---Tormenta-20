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

    try {
      final model = FirebaseAI.googleAI().generativeModel(
        model: modelo,
        systemInstruction: Content.system(instrucaoSistema),
        generationConfig: GenerationConfig(
          responseMimeType: 'application/json',
          maxOutputTokens: 1024,
          thinkingConfig: ThinkingConfig.withThinkingLevel(ThinkingLevel.low),
        ),
      );
      final response = await model
          .generateContent([Content.text(promptUsuario)])
          .timeout(timeout);
      return parseJsonEstrito(response.text);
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
      if (msg.contains('quota') || msg.contains('resource_exhausted') || msg.contains('429')) {
        throw ErroAgente(
          tipo: TipoErroAgente.cotaExcedida,
          mensagemUsuario: 'Limite temporário do serviço de IA atingido. Aguarde um minuto.',
          detalheTecnico: e.message,
          tentavelNovamente: true,
        );
      }
      throw ErroAgente(
        tipo: TipoErroAgente.servicoIndisponivel,
        mensagemUsuario: 'Não foi possível consultar a IA agora.',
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

  /// Decodifica estritamente um objeto JSON retornado pelo modelo.
  static Map<String, dynamic> parseJsonEstrito(String? texto) {
    if (texto == null || texto.trim().isEmpty) {
      throw const ErroAgente(
        tipo: TipoErroAgente.respostaInvalida,
        mensagemUsuario: 'A IA retornou uma resposta vazia.',
        tentavelNovamente: true,
      );
    }
    try {
      final decoded = jsonDecode(texto.trim());
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      // Cai no erro padronizado abaixo.
    }
    throw const ErroAgente(
      tipo: TipoErroAgente.respostaInvalida,
      mensagemUsuario: 'A IA retornou um formato inválido.',
      tentavelNovamente: true,
    );
  }
}
