import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/personagem/poder.dart';
import 'package:t20_creator/domain/services/data_services/call_ameacas.dart';
import 'package:t20_creator/domain/services/data_services/call_armaduras.dart';
import 'package:t20_creator/domain/services/data_services/call_armas.dart';
import 'package:t20_creator/domain/services/data_services/call_classes.dart';
import 'package:t20_creator/domain/services/data_services/call_companheiros.dart';
import 'package:t20_creator/domain/services/data_services/call_divindades.dart';
import 'package:t20_creator/domain/services/data_services/call_efeitos_golpe_pessoal.dart';
import 'package:t20_creator/domain/services/data_services/call_formas_selvagens.dart';
import 'package:t20_creator/domain/services/data_services/call_magias.dart';
import 'package:t20_creator/domain/services/data_services/call_montaria_sagrada.dart';
import 'package:t20_creator/domain/services/data_services/call_origens.dart';
import 'package:t20_creator/domain/services/data_services/call_pericias.dart';
import 'package:t20_creator/domain/services/data_services/call_poderes.dart';
import 'package:t20_creator/domain/services/data_services/call_racas.dart';
import 'package:t20_creator/domain/services/data_services/call_regras_engenhocas.dart';
import 'package:t20_creator/domain/services/data_services/catalogo_service.dart';

void main() {
  group('Integração 100% SQLite (tormenta20.sqlite3 — t20_eja)', () {
    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      CatalogoService.resetar();
      await CatalogoService.carregarTodos();
    });

    test('assets/data não existe mais e tormenta20.sqlite3 é a única fonte', () {
      expect(Directory('assets/data').existsSync(), isFalse);
      expect(File('assets/db/tormenta20.sqlite3').existsSync(), isTrue);
    });

    test('todos os 15 catálogos carregam corretamente do SQLite t20_eja', () {
      expect(BancoDeRacas.todas.length, equals(18));
      expect(BancoDeClasses.todas.length, equals(14));
      expect(BancoDeOrigens.todas.length, equals(35));
      expect(BancoDeDivindades.todas.length, equals(20));
      expect(BancoDePericias.todas.length, equals(35)); // 29 + 6 ofícios
      expect(BancoDeMagias.todas.length, equals(198));
      expect(BancoDeArmas.todas.length, equals(40));
      expect(BancoDeArmaduras.todas.length, equals(12)); // 10 armaduras + 2 escudos
      expect(BancoDeAmeacas.resumos.length, equals(80));
      expect(BancoDePoderes.catalogoCompletoPorId.length, equals(780));
      expect(BancoDeEfeitosGolpePessoal.todos.length, equals(17));
      expect(BancoDeFormasSelvagens.todas.length, equals(5));
      expect(BancoDeCompanheiros.todos, isNotEmpty);
      expect(BancoDeRegrasEngenhocas.regras, isNotEmpty);
      expect(BancoDeRegrasMontariaSagrada.regras, isNotEmpty);
    });

    test('poderes carregados preservam hookTier e hooks nas 3 camadas', () {
      final esquiva = BancoDePoderes.getByKey('esquiva');
      expect(esquiva, isNotNull);
      expect(esquiva!.hookTier, equals(HookTier.declarative));
      expect(esquiva.hooks, isNotEmpty);

      final carapaca = BancoDePoderes.getByKey('carapaca');
      expect(carapaca, isNotNull);
      expect(carapaca!.hookTier, equals(HookTier.customHandler));

      final altaArcana = BancoDePoderes.getByKey('alta_arcana');
      expect(altaArcana, isNotNull);
      expect(altaArcana!.hookTier, equals(HookTier.manualOnly));
    });
  });
}
