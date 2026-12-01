import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/features/ia/data/firebase_agent_gateway.dart';
import 'package:t20_creator/features/ia/data/preferencias_ia_repository.dart';
import 'package:t20_creator/features/ia/domain/entities/erro_agente.dart';

void main() {
  group('Fase 0 — PreferenciasIaRepository & FirebaseAgentGateway', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('t20_ia_fase0_');
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    test('consentimento começa desligado, persiste e cota diária reseta no dia seguinte', () async {
      var agora = DateTime(2026, 11, 30, 22);
      final repo = PreferenciasIaRepository(
        diretorioProvider: () async => tempDir,
        relogio: () => agora,
      );

      expect((await repo.carregar()).iaAtivada, isFalse);

      await repo.definirConsentimento(true);
      expect((await repo.carregar()).iaAtivada, isTrue);

      expect(await repo.consumirCotaSeDisponivel(limiteDiario: 2), isTrue);
      expect(await repo.consumirCotaSeDisponivel(limiteDiario: 2), isTrue);
      expect(await repo.consumirCotaSeDisponivel(limiteDiario: 2), isFalse);

      // Novo dia zera a cota automaticamente.
      agora = DateTime(2026, 12, 1, 8);
      expect((await repo.carregar()).chamadasHoje, 0);
      expect(await repo.consumirCotaSeDisponivel(limiteDiario: 2), isTrue);
    });

    test('gateway bloqueia sem consentimento e quando cota local estoura', () async {
      final repo = PreferenciasIaRepository(
        diretorioProvider: () async => tempDir,
      );
      final gateway = FirebaseAgentGateway(
        preferencias: repo,
        limiteDiario: 0,
        estaInicializado: () => true,
        garantirAuth: () async => true,
      );

      await expectLater(
        () => gateway.gerarJson(instrucaoSistema: 's', promptUsuario: 'p'),
        throwsA(
          isA<ErroAgente>().having(
            (e) => e.tipo,
            'tipo',
            TipoErroAgente.semConsentimento,
          ),
        ),
      );

      await repo.definirConsentimento(true);
      await expectLater(
        () => gateway.gerarJson(instrucaoSistema: 's', promptUsuario: 'p'),
        throwsA(
          isA<ErroAgente>().having(
            (e) => e.tipo,
            'tipo',
            TipoErroAgente.cotaExcedida,
          ),
        ),
      );
    });

    test('parseJsonEstrito aceita objeto JSON e rejeita texto/lista/vazio', () {
      expect(
        FirebaseAgentGateway.parseJsonEstrito('{"ok": true}'),
        {'ok': true},
      );
      for (final invalido in [null, '', '   ', 'texto solto', '[1, 2, 3]']) {
        expect(
          () => FirebaseAgentGateway.parseJsonEstrito(invalido),
          throwsA(
            isA<ErroAgente>().having(
              (e) => e.tipo,
              'tipo',
              TipoErroAgente.respostaInvalida,
            ),
          ),
        );
      }
    });
  });
}
