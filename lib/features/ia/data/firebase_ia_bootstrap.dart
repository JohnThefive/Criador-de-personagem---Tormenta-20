import 'dart:async';

import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../../../firebase_options.dart';

/// Inicializa Firebase Core + App Check + Auth anônima sem nunca bloquear o boot
/// offline do app (ADR-005, Invariante I6).
class FirebaseIaBootstrap {
  FirebaseIaBootstrap._();

  static bool _inicializado = false;
  static bool get inicializado => _inicializado;

  static String? _ultimoErroAuth;
  static String? get ultimoErroAuth => _ultimoErroAuth;

  static Future<void> inicializar() async {
    if (_inicializado) return;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
      // Ativa App Check apenas quando explicitamente habilitado (ex.: build Play Store
      // com --dart-define=ENABLE_APP_CHECK=true ou token de debug do projeto atual).
      // Evita falha 403 de Play Integrity em APKs beta distribuídos fora da Play Store.
      const enableAppCheck = bool.fromEnvironment('ENABLE_APP_CHECK');
      const debugToken = String.fromEnvironment('APP_CHECK_DEBUG_TOKEN');
      if (enableAppCheck || debugToken.isNotEmpty) {
        await FirebaseAppCheck.instance.activate(
          providerAndroid: (kDebugMode || debugToken.isNotEmpty)
              ? AndroidDebugProvider(
                  debugToken: debugToken.isNotEmpty ? debugToken : null,
                )
              : const AndroidPlayIntegrityProvider(),
        );
      }
      _inicializado = true;
      // Auth anônima roda em segundo plano para não atrasar abertura offline.
      unawaited(garantirAuthAnonima());
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[FirebaseIaBootstrap] Indisponível (modo offline): $e');
      }
    }
  }

  static Future<bool> garantirAuthAnonima() async {
    if (!_inicializado) return false;
    try {
      if (FirebaseAuth.instance.currentUser != null) {
        _ultimoErroAuth = null;
        return true;
      }
      await FirebaseAuth.instance.signInAnonymously();
      _ultimoErroAuth = null;
      return true;
    } on FirebaseAuthException catch (e) {
      _ultimoErroAuth = '[${e.code}] ${e.message ?? ''}'.trim();
      if (kDebugMode) {
        debugPrint('[FirebaseIaBootstrap] Falha na auth anônima: $_ultimoErroAuth');
      }
      return false;
    } catch (e) {
      _ultimoErroAuth = e.toString();
      if (kDebugMode) {
        debugPrint('[FirebaseIaBootstrap] Falha na auth anônima: $e');
      }
      return false;
    }
  }
}
