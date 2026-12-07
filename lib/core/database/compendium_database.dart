import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Gerencia a abertura e consultas somente leitura do banco SQLite `tormenta20.sqlite3`.
///
/// - Android / iOS: copia `assets/db/tormenta20.sqlite3` na 1ª execução (ou ao
///   incrementar [compendiumVersion]) e abre `readOnly`.
/// - Linux / Windows / macOS / `flutter test`: inicializa `sqflite_common_ffi`
///   e abre `assets/db/tormenta20.sqlite3` direto do disco (ou via AssetBundle).
class CompendiumDatabase {
  CompendiumDatabase._();

  static const int compendiumVersion = 3;
  static const String assetPath = 'assets/db/tormenta20.sqlite3';

  static Database? _instance;
  static Future<Database>? _opening;
  static bool _ffiInitialized = false;

  static String get _localFileName => 'tormenta20_v$compendiumVersion.sqlite3';

  static void _ensureDesktopFfi() {
    if (_ffiInitialized) return;
    if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    _ffiInitialized = true;
  }

  /// Retorna a instância compartilhada aberta do compêndio SQLite.
  static Future<Database> instance() {
    if (_instance != null && _instance!.isOpen) {
      return Future.value(_instance!);
    }
    return _opening ??= _openDefault().then((db) {
      _instance = db;
      _opening = null;
      return db;
    }, onError: (Object err, StackTrace st) {
      _opening = null;
      Error.throwWithStackTrace(err, st);
    });
  }

  static Future<Database> _openDefault() async {
    _ensureDesktopFfi();
    if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
      final localAsset = File(assetPath);
      if (await localAsset.exists()) {
        return openFile(localAsset.path);
      }
    }
    return openFromAsset();
  }

  /// Abre o banco embarcado nos assets (Android/iOS), copiando na primeira execução.
  static Future<Database> openFromAsset({
    AssetBundle? bundle,
    String? databasesDir,
  }) async {
    _ensureDesktopFfi();
    final dbDir = databasesDir ?? await getDatabasesPath();
    final targetPath = p.join(dbDir, _localFileName);
    final targetFile = File(targetPath);

    if (!await targetFile.exists()) {
      await Directory(dbDir).create(recursive: true);
      final assetBundle = bundle ?? rootBundle;
      final byteData = await assetBundle.load(assetPath);
      final bytes = byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      );

      final tmpFile = File('$targetPath.tmp');
      await tmpFile.writeAsBytes(bytes, flush: true);
      await tmpFile.rename(targetPath);

      await _cleanupOlderVersions(Directory(dbDir), _localFileName);
    }

    return openDatabase(targetPath, readOnly: true);
  }

  /// Abre um arquivo `.sqlite3` diretamente pelo caminho em disco.
  static Future<Database> openFile(String filePath) async {
    _ensureDesktopFfi();
    final file = File(filePath).absolute;
    if (!await file.exists()) {
      throw FileSystemException(
        'Arquivo do compêndio SQLite não encontrado.',
        file.path,
      );
    }
    return openDatabase(file.path, readOnly: true);
  }

  /// Consulta uma tabela filtrando por `livro_id` (padrão `{'t20_eja'}`).
  static Future<List<Map<String, Object?>>> queryByBooks(
    String table, {
    Set<String> books = const {'t20_eja'},
    String? extraWhere,
    List<Object?> extraArgs = const [],
    String? orderBy,
  }) async {
    final db = await instance();
    final bookList = books.toList(growable: false);
    final placeholders = List.filled(bookList.length, '?').join(', ');
    final where = extraWhere == null
        ? 'livro_id IN ($placeholders)'
        : 'livro_id IN ($placeholders) AND ($extraWhere)';
    return db.query(
      table,
      where: where,
      whereArgs: [...bookList, ...extraArgs],
      orderBy: orderBy,
    );
  }

  /// Decodifica um payload JSON da tabela `subsistemas_classe`.
  static Future<dynamic> loadSubsistemaJson(String id) async {
    final rows = await queryByBooks(
      'subsistemas_classe',
      extraWhere: 'id = ?',
      extraArgs: [id],
    );
    if (rows.isEmpty) return null;
    final raw = rows.first['payload_json'] as String?;
    return raw == null ? null : jsonDecode(raw);
  }

  static Future<void> _cleanupOlderVersions(
    Directory dir,
    String currentFileName,
  ) async {
    try {
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        if (name.startsWith('tormenta20_v') &&
            name.endsWith('.sqlite3') &&
            name != currentFileName) {
          await entity.delete();
        }
      }
    } catch (_) {}
  }
}
