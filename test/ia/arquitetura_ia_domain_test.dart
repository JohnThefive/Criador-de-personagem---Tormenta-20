import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Arquitetura lib/features/ia/domain/', () {
    final regexDiretiva = RegExp(
      r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
      multiLine: true,
    );

    File? resolverImportLocal(File arquivoOrigem, String uri) {
      if (uri.startsWith('dart:')) return null;
      if (uri.startsWith('package:t20_creator/')) {
        final rel = uri.substring('package:t20_creator/'.length);
        return File('lib/$rel');
      }
      if (uri.startsWith('package:')) {
        return null;
      }
      return File(
        arquivoOrigem.parent.uri.resolve(uri).toFilePath(),
      );
    }

    test(
      'nenhum arquivo em lib/features/ia/domain/ importa flutter, firebase_* ou presentation/ (direta ou transitivamente)',
      () {
        final dirDomain = Directory('lib/features/ia/domain');
        expect(
          dirDomain.existsSync(),
          isTrue,
          reason: 'Diretório lib/features/ia/domain deve existir.',
        );

        final arquivosRaiz = dirDomain
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))
            .toList();

        expect(
          arquivosRaiz,
          isNotEmpty,
          reason: 'Deve haver ao menos um arquivo .dart em lib/features/ia/domain.',
        );

        final visitados = <String>{};
        final fila = <({File arquivo, List<String> trilha})>[
          for (final f in arquivosRaiz)
            (arquivo: File(f.absolute.path), trilha: [f.path]),
        ];
        final violacoes = <String>[];

        while (fila.isNotEmpty) {
          final item = fila.removeAt(0);
          final caminhoNorm = item.arquivo.absolute.uri.normalizePath().toFilePath();
          if (!visitados.add(caminhoNorm)) continue;
          if (!item.arquivo.existsSync()) {
            violacoes.add(
              'Import quebrado na trilha ${item.trilha.join(" -> ")}',
            );
            continue;
          }

          final conteudo = item.arquivo.readAsStringSync();
          for (final match in regexDiretiva.allMatches(conteudo)) {
            final uri = match.group(1)!;

            if (uri == 'dart:ui' || uri.startsWith('package:flutter/')) {
              violacoes.add(
                'Dependência proibida de Flutter ($uri) em: ${[...item.trilha, uri].join(" -> ")}',
              );
              continue;
            }
            if (uri.startsWith('package:firebase_') ||
                uri.startsWith('package:cloud_')) {
              violacoes.add(
                'Dependência proibida de Firebase ($uri) em: ${[...item.trilha, uri].join(" -> ")}',
              );
              continue;
            }

            final destino = resolverImportLocal(item.arquivo, uri);
            if (destino != null) {
              final destinoNorm =
                  destino.absolute.uri.normalizePath().toFilePath();
              if (destinoNorm.contains('/lib/presentation/') ||
                  destinoNorm.contains('/lib/features/ia/presentation/') ||
                  destinoNorm.contains('/lib/features/ia/data/')) {
                violacoes.add(
                  'Violação de camada ($uri) em: ${[...item.trilha, uri].join(" -> ")}',
                );
                continue;
              }
              if (!visitados.contains(destinoNorm)) {
                fila.add((
                  arquivo: File(destinoNorm),
                  trilha: [...item.trilha, uri],
                ));
              }
            }
          }
        }

        expect(
          violacoes,
          isEmpty,
          reason: violacoes.join('\n'),
        );
      },
    );
  });
}
