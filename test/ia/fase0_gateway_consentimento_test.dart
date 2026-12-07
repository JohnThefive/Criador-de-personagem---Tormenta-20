import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/features/ia/data/firebase_agent_gateway.dart';
import 'package:t20_creator/features/ia/data/preferencias_ia_repository.dart';
import 'package:t20_creator/features/ia/data/reporte_ia_repository.dart';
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
      expect(
        FirebaseAgentGateway.parseJsonEstrito('```json\n{"ok": true}\n```'),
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

    test('ReporteIaRepository persiste, lista e exporta reportes em JSON', () async {
      final dir = await Directory.systemTemp.createTemp('reporte_ia_test_');
      addTearDown(() => dir.deleteSync(recursive: true));

      final repo = ReporteIaRepository(
        diretorioProvider: () async => dir,
        relogio: () => DateTime(2026, 12, 7, 10, 30),
        enviarNuvem: (_) async => true,
      );

      final salvo = await repo.registrar(
        agente: 'Pedir ao Sábio (Poderes)',
        motivo: MotivoReporteIa.regraIncorreta,
        comentario: 'Sugeriu poder sem sinergia.',
        resumoProposta: 'Arcano de Batalha',
      );

      final lista = await repo.listar();
      expect(lista.length, 1);
      expect(lista.first.id, salvo.id);
      expect(lista.first.sincronizadoNuvem, isTrue);
      expect(lista.first.motivo, MotivoReporteIa.regraIncorreta);
      expect(salvo.formatarParaEnvio(), contains('Regra de T20 incorreta'));

      final jsonExport = await repo.exportarJson();
      expect(jsonExport, contains('Pedir ao Sábio (Poderes)'));
      expect(jsonExport, contains('Arcano de Batalha'));
    });
  });
}
