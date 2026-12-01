import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

class PreferenciasIa {
  final bool iaAtivada;
  final DateTime? dataConsentimento;
  final String diaCota;
  final int chamadasHoje;

  const PreferenciasIa({
    required this.iaAtivada,
    required this.dataConsentimento,
    required this.diaCota,
    required this.chamadasHoje,
  });

  factory PreferenciasIa.inicial(String hoje) => PreferenciasIa(
    iaAtivada: false,
    dataConsentimento: null,
    diaCota: hoje,
    chamadasHoje: 0,
  );
}

/// Persiste consentimento (LGPD / I6) e cota diária local em um único JSON.
// ponytail: arquivo JSON via path_provider (já usado no app), sem adicionar shared_preferences.
class PreferenciasIaRepository {
  static const int limiteDiarioPadrao = 20;

  final Future<Directory> Function() _diretorioProvider;
  final DateTime Function() _relogio;

  PreferenciasIaRepository({
    Future<Directory> Function()? diretorioProvider,
    DateTime Function()? relogio,
  }) : _diretorioProvider =
           diretorioProvider ?? getApplicationDocumentsDirectory,
       _relogio = relogio ?? DateTime.now;

  String get _hoje {
    final d = _relogio();
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  Future<File> _arquivo() async {
    final dir = await _diretorioProvider();
    return File('${dir.path}/ia_preferencias.json');
  }

  Future<PreferenciasIa> carregar() async {
    final hoje = _hoje;
    try {
      final file = await _arquivo();
      if (!await file.exists()) return PreferenciasIa.inicial(hoje);
      final map = jsonDecode(await file.readAsString());
      if (map is! Map<String, dynamic>) return PreferenciasIa.inicial(hoje);
      final diaSalvo = map['diaCota'] as String? ?? hoje;
      final chamadas = diaSalvo == hoje
          ? (map['chamadasHoje'] as num?)?.toInt() ?? 0
          : 0;
      return PreferenciasIa(
        iaAtivada: map['iaAtivada'] == true,
        dataConsentimento: DateTime.tryParse(
          map['dataConsentimento'] as String? ?? '',
        ),
        diaCota: hoje,
        chamadasHoje: chamadas,
      );
    } catch (_) {
      return PreferenciasIa.inicial(hoje);
    }
  }

  Future<PreferenciasIa> definirConsentimento(bool ativada) async {
    final atual = await carregar();
    final novo = PreferenciasIa(
      iaAtivada: ativada,
      dataConsentimento: ativada ? _relogio() : null,
      diaCota: atual.diaCota,
      chamadasHoje: atual.chamadasHoje,
    );
    await _salvar(novo);
    return novo;
  }

  /// Incrementa o contador diário se ainda houver cota. Retorna `false` se estourou.
  Future<bool> consumirCotaSeDisponivel({
    int limiteDiario = limiteDiarioPadrao,
  }) async {
    final atual = await carregar();
    if (atual.chamadasHoje >= limiteDiario) return false;
    await _salvar(
      PreferenciasIa(
        iaAtivada: atual.iaAtivada,
        dataConsentimento: atual.dataConsentimento,
        diaCota: atual.diaCota,
        chamadasHoje: atual.chamadasHoje + 1,
      ),
    );
    return true;
  }

  Future<void> _salvar(PreferenciasIa prefs) async {
    final file = await _arquivo();
    await file.writeAsString(
      jsonEncode({
        'iaAtivada': prefs.iaAtivada,
        'dataConsentimento': prefs.dataConsentimento?.toIso8601String(),
        'diaCota': prefs.diaCota,
        'chamadasHoje': prefs.chamadasHoje,
      }),
    );
  }
}
