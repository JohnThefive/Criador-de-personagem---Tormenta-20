import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../../firebase_options.dart';
import 'firebase_ia_bootstrap.dart';

/// Categorias estruturadas de reporte de conteúdo gerado por IA (Google Play + TCC).
enum MotivoReporteIa {
  regraIncorreta('Regra de T20 incorreta'),
  alucinacao('Conteúdo inventado / fora do catálogo'),
  poucoUtil('Sugestão pouco útil'),
  inadequado('Conteúdo inadequado ou ofensivo'),
  outro('Outro motivo');

  final String rotulo;
  const MotivoReporteIa(this.rotulo);

  static MotivoReporteIa fromName(String? name) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return MotivoReporteIa.outro;
  }
}

/// Registro estruturado de um reporte feito pelo usuário sobre uma resposta de IA.
class ReporteIa {
  final String id;
  final String agente;
  final MotivoReporteIa motivo;
  final String comentario;
  final String resumoProposta;
  final DateTime criadoEm;
  final bool sincronizadoNuvem;

  const ReporteIa({
    required this.id,
    required this.agente,
    required this.motivo,
    required this.comentario,
    required this.resumoProposta,
    required this.criadoEm,
    this.sincronizadoNuvem = false,
  });

  ReporteIa copyWith({bool? sincronizadoNuvem}) => ReporteIa(
    id: id,
    agente: agente,
    motivo: motivo,
    comentario: comentario,
    resumoProposta: resumoProposta,
    criadoEm: criadoEm,
    sincronizadoNuvem: sincronizadoNuvem ?? this.sincronizadoNuvem,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'agente': agente,
    'motivo': motivo.name,
    'motivoRotulo': motivo.rotulo,
    'comentario': comentario,
    'resumoProposta': resumoProposta,
    'criadoEm': criadoEm.toIso8601String(),
    'sincronizadoNuvem': sincronizadoNuvem,
  };

  factory ReporteIa.fromJson(Map<String, dynamic> json) => ReporteIa(
    id: (json['id'] ?? '').toString(),
    agente: (json['agente'] ?? '').toString(),
    motivo: MotivoReporteIa.fromName(json['motivo']?.toString()),
    comentario: (json['comentario'] ?? '').toString(),
    resumoProposta: (json['resumoProposta'] ?? '').toString(),
    criadoEm:
        DateTime.tryParse((json['criadoEm'] ?? '').toString()) ??
        DateTime.fromMillisecondsSinceEpoch(0),
    sincronizadoNuvem: json['sincronizadoNuvem'] == true,
  );

  String formatarParaEnvio() {
    final buf = StringBuffer()
      ..writeln('[Reporte IA • Sábio de Arton]')
      ..writeln('Agente: $agente')
      ..writeln('Motivo: ${motivo.rotulo}')
      ..writeln('Data: ${criadoEm.toIso8601String()}');
    if (comentario.trim().isNotEmpty) {
      buf.writeln('Comentário: ${comentario.trim()}');
    }
    if (resumoProposta.trim().isNotEmpty) {
      buf.writeln('Resumo da resposta: ${resumoProposta.trim()}');
    }
    return buf.toString().trim();
  }
}

/// Persiste reportes de IA localmente em `ia_reportes.json` e envia para a
/// coleção `reportes_ia` no Cloud Firestore via REST API (usando o token de
/// autenticação anônima do Firebase, sem adicionar dependência nativa extra).
class ReporteIaRepository {
  static const int maxReportes = 200;

  final Future<Directory> Function() _diretorioProvider;
  final DateTime Function() _relogio;
  final Future<bool> Function(ReporteIa reporte) _enviarNuvem;

  ReporteIaRepository({
    Future<Directory> Function()? diretorioProvider,
    DateTime Function()? relogio,
    Future<bool> Function(ReporteIa reporte)? enviarNuvem,
  }) : _diretorioProvider =
           diretorioProvider ?? getApplicationDocumentsDirectory,
       _relogio = relogio ?? DateTime.now,
       _enviarNuvem = enviarNuvem ?? _enviarParaFirestoreRest;

  Future<File> _arquivo() async {
    final dir = await _diretorioProvider();
    return File('${dir.path}/ia_reportes.json');
  }

  Future<List<ReporteIa>> listar() async {
    try {
      final file = await _arquivo();
      if (!await file.exists()) return const [];
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((m) => ReporteIa.fromJson(Map<String, dynamic>.from(m)))
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<ReporteIa> registrar({
    required String agente,
    required MotivoReporteIa motivo,
    String comentario = '',
    String resumoProposta = '',
  }) async {
    final agora = _relogio();
    var novo = ReporteIa(
      id: 'rep_${agora.microsecondsSinceEpoch}',
      agente: agente.trim(),
      motivo: motivo,
      comentario: comentario.trim(),
      resumoProposta: resumoProposta.trim(),
      criadoEm: agora,
    );

    bool sincronizado = false;
    try {
      sincronizado = await _enviarNuvem(novo);
    } catch (_) {
      sincronizado = false;
    }
    if (sincronizado) {
      novo = novo.copyWith(sincronizadoNuvem: true);
    }

    final atuais = List<ReporteIa>.from(await listar());
    atuais.add(novo);
    final limitados = atuais.length > maxReportes
        ? atuais.sublist(atuais.length - maxReportes)
        : atuais;

    final file = await _arquivo();
    await file.writeAsString(
      jsonEncode(limitados.map((r) => r.toJson()).toList(growable: false)),
    );
    return novo;
  }

  Future<String> exportarJson() async {
    final lista = await listar();
    return const JsonEncoder.withIndent(
      '  ',
    ).convert(lista.map((r) => r.toJson()).toList(growable: false));
  }

  static Future<bool> _enviarParaFirestoreRest(ReporteIa reporte) async {
    if (!FirebaseIaBootstrap.inicializado) return false;
    final autenticado = await FirebaseIaBootstrap.garantirAuthAnonima();
    if (!autenticado) return false;

    final user = FirebaseAuth.instance.currentUser;
    final idToken = await user?.getIdToken();
    if (idToken == null || idToken.isEmpty) return false;

    final projectId = DefaultFirebaseOptions.android.projectId;
    final uri = Uri.https(
      'firestore.googleapis.com',
      '/v1/projects/$projectId/databases/(default)/documents/reportes_ia',
      {'documentId': reporte.id},
    );

    final body = jsonEncode({
      'fields': {
        'id': {'stringValue': reporte.id},
        'agente': {'stringValue': reporte.agente},
        'motivo': {'stringValue': reporte.motivo.name},
        'motivoRotulo': {'stringValue': reporte.motivo.rotulo},
        'comentario': {'stringValue': reporte.comentario},
        'resumoProposta': {'stringValue': reporte.resumoProposta},
        'criadoEm': {
          'timestampValue': reporte.criadoEm.toUtc().toIso8601String(),
        },
        if (user?.uid != null) 'uid': {'stringValue': user!.uid},
      },
    });

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.postUrl(uri);
      req.headers.contentType = ContentType.json;
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $idToken');
      req.write(body);
      final res = await req.close().timeout(const Duration(seconds: 8));
      await res.drain<void>();
      final ok = res.statusCode >= 200 && res.statusCode < 300;
      if (!ok && kDebugMode) {
        debugPrint(
          '[ReporteIaRepository] Firestore REST HTTP ${res.statusCode}',
        );
      }
      return ok;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ReporteIaRepository] Falha ao enviar reporte: $e');
      }
      return false;
    } finally {
      client.close(force: true);
    }
  }
}
