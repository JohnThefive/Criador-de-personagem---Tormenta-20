import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'rpg_icon.dart';

/// Avatar unificado para tokens no grid (Mestre e Jogador via LAN).
/// Prioridade de renderização:
/// 1. Foto customizada (`data:image/...;base64,...` em memória ou arquivo local).
/// 2. Ícone vetorial da raça (`iconeRaca` via [RpgIcon]).
/// 3. Iniciais do nome (fallback para ameaças/NPCs sem imagem).
class TokenAvatarWidget extends StatelessWidget {
  static final Map<String, Uint8List> _cacheBase64 = {};

  final String nome;
  final String? retrato;
  final String? iconeRaca;
  final double size;
  final double fontSize;
  final bool duasIniciais;

  const TokenAvatarWidget({
    super.key,
    required this.nome,
    this.retrato,
    this.iconeRaca,
    required this.size,
    this.fontSize = 11,
    this.duasIniciais = true,
  });

  /// Converte um arquivo de foto local do personagem em thumbnail PNG Base64 (64×64)
  /// para envio seguro e leve (~4–6 KB) via LAN WebSocket.
  static Future<String?> gerarThumbnailBase64DeArquivo(
    String? caminhoFoto,
  ) async {
    if (kIsWeb || caminhoFoto == null || caminhoFoto.trim().isEmpty) {
      return null;
    }
    try {
      final arquivo = File(caminhoFoto);
      if (!await arquivo.exists()) return null;
      final bytesOriginais = await arquivo.readAsBytes();
      final codec = await ui.instantiateImageCodec(
        bytesOriginais,
        targetWidth: 64,
        targetHeight: 64,
      );
      final frame = await codec.getNextFrame();
      final byteData = await frame.image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      frame.image.dispose();
      codec.dispose();
      if (byteData == null) return null;
      final pngBytes = byteData.buffer.asUint8List();
      return 'data:image/png;base64,${base64Encode(pngBytes)}';
    } catch (_) {
      return null;
    }
  }

  static Uint8List? _decodificarDataUri(String dataUri) {
    final cached = _cacheBase64[dataUri];
    if (cached != null) return cached;
    final idx = dataUri.indexOf('base64,');
    if (idx < 0) return null;
    try {
      final bytes = base64Decode(dataUri.substring(idx + 7));
      // ponytail: cache simples em memória; se crescer acima de 64 avatares limpa.
      if (_cacheBase64.length >= 64) {
        _cacheBase64.clear();
      }
      _cacheBase64[dataUri] = bytes;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  Widget _buildFallback() {
    final raca = iconeRaca?.trim() ?? '';
    if (raca.isNotEmpty) {
      return Center(
        child: RpgIcon(iconName: raca, size: size * 0.62, color: Colors.white),
      );
    }
    final limpo = nome.trim();
    final iniciais = limpo.isEmpty
        ? '?'
        : (duasIniciais && limpo.length >= 2
              ? limpo.substring(0, 2).toUpperCase()
              : limpo.substring(0, 1).toUpperCase());
    return Center(
      child: Text(
        iniciais,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w900,
          fontSize: fontSize,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final src = retrato?.trim() ?? '';
    if (src.isEmpty) return _buildFallback();

    if (src.startsWith('data:image/')) {
      final bytes = _decodificarDataUri(src);
      if (bytes != null) {
        return ClipOval(
          child: Image.memory(
            bytes,
            width: size,
            height: size,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => _buildFallback(),
          ),
        );
      }
      return _buildFallback();
    }

    if (!kIsWeb) {
      return ClipOval(
        child: Image.file(
          File(src),
          width: size,
          height: size,
          cacheWidth: (size * 2).round().clamp(32, 160),
          cacheHeight: (size * 2).round().clamp(32, 160),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _buildFallback(),
        ),
      );
    }

    return _buildFallback();
  }
}
