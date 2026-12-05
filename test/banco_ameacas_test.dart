import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/monstro.dart';
import 'package:t20_creator/domain/services/data_services/call_ameacas.dart';
import 'package:t20_creator/domain/services/data_services/catalogo_service.dart';

void main() {
  group('BancoDeAmeacas e Camada de Dados de Ameaças', () {
    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      CatalogoService.resetar();
      await CatalogoService.carregarTodos();
    });

    tearDown(() {
      BancoDeAmeacas.mesclarCustomizadas(const []);
    });

    test('CatalogoService carrega índice leve do SQLite t20_eja (80 resumos) com lazy-loading', () {
      expect(BancoDeAmeacas.resumos.length, equals(80));
      expect(BancoDeAmeacas.regioes.length, greaterThanOrEqualTo(9));
      expect(BancoDeAmeacas.carregadas, isEmpty);

      final resumo = BancoDeAmeacas.getResumoById('dragao_adulto');
      expect(resumo, isNotNull);
      expect(resumo!.nome, equals('Dragão Adulto'));
      expect(resumo.nd, equals('11'));
      expect(resumo.regiao, equals('dragoes'));

      expect(BancoDeAmeacas.getResumoById('DRAGAO_ADULTO')?.id, equals('dragao_adulto'));
      expect(BancoDeAmeacas.getResumoById('id_que_nao_existe'), isNull);
    });

    test('getByIdAsync carrega o grupo sob demanda (lazy-loading via SQLite)', () async {
      expect(BancoDeAmeacas.regiaoCarregada('dragoes'), isFalse);
      expect(BancoDeAmeacas.getById('dragao_adulto'), isNull);

      final dragao = await BancoDeAmeacas.getByIdAsync('dragao_adulto');
      expect(dragao, isNotNull);
      expect(BancoDeAmeacas.regiaoCarregada('dragoes'), isTrue);
      expect(dragao!.pvMax, equals(600));
      expect(dragao.pmMax, equals(70));
      expect(dragao.defesa, equals(42));
      expect(dragao.tamanhoQuadrados, equals(3)); // enorme = 3x3
      expect(dragao.rd['geral'], equals(10));
      expect(dragao.imunidadesDano, contains('fogo'));
      expect(dragao.deslocamentos['voo'], equals(24.0));
      expect(dragao.ataques, isNotEmpty);
      expect(dragao.habilidades, isNotEmpty);
      expect(dragao.possuiPm, isTrue);

      // Chamada síncrona O(1) após lazy-loading
      expect(BancoDeAmeacas.getById('dragao_adulto')?.nome, equals(dragao.nome));
    });

    test('carregarRegiao tolera região vazia ou inexistente sem falhar', () async {
      await BancoDeAmeacas.carregarRegiao('regiao_inexistente_vazia');
      expect(BancoDeAmeacas.regiaoCarregada('regiao_inexistente_vazia'), isTrue);
    });

    test('filtros por região, ND, tipo e busca funcionam no índice', () {
      final dragoes = BancoDeAmeacas.filtrarResumos(regiao: 'dragoes');
      expect(dragoes, isNotEmpty);
      expect(dragoes.any((r) => r.id == 'dragao_adulto'), isTrue);

      final ndUmQuarto = BancoDeAmeacas.filtrarResumos(nd: '1/4');
      expect(ndUmQuarto, isNotEmpty);
      expect(ndUmQuarto.every((r) => r.ndNumerico == 0.25), isTrue);

      final porNome = BancoDeAmeacas.filtrarResumos(busca: 'Dragão Adulto');
      expect(porNome.length, equals(1));
      expect(porNome.first.id, equals('dragao_adulto'));
    });

    test('carregarTodasRegioes desserializa todas as 80 criaturas t20_eja', () async {
      await BancoDeAmeacas.carregarTodasRegioes();
      expect(BancoDeAmeacas.carregadas.length, equals(80));
      final dragao = BancoDeAmeacas.getById('dragao_adulto');
      expect(dragao, isNotNull);

      // Round-trip toJson -> fromJson
      final jsonRoundTrip = dragao!.toJson();
      final reconstruida = Monstro.fromJson(jsonRoundTrip);
      expect(reconstruida.id, equals(dragao.id));
      expect(reconstruida.nome, equals(dragao.nome));
      expect(reconstruida.pvMax, equals(dragao.pvMax));
      expect(reconstruida.deslocamentos, equals(dragao.deslocamentos));
    });

    test('mesclarCustomizadas adiciona, sobrescreve e remove ameaças do Mestre', () {
      const custom = Monstro(
        id: 'chefe_campanha_1',
        nome: 'Lorde da Mina Rubra',
        nd: '6',
        regiao: 'campanha_propria',
        papel: PapelMonstro.solo,
        tipoCriatura: 'Humanoide',
        pvMax: 180,
        pmMax: 30,
        defesa: 24,
        iniciativa: 7,
      );

      BancoDeAmeacas.mesclarCustomizadas([custom]);

      expect(BancoDeAmeacas.getById('chefe_campanha_1')?.customizado, isTrue);
      expect(BancoDeAmeacas.getResumoById('chefe_campanha_1')?.customizado, isTrue);
      expect(BancoDeAmeacas.regioes, contains('campanha_propria'));
      expect(
        BancoDeAmeacas.filtrarResumos(regiao: 'campanha_propria').length,
        equals(1),
      );

      BancoDeAmeacas.removerCustomizada('chefe_campanha_1');
      expect(BancoDeAmeacas.getById('chefe_campanha_1'), isNull);
      expect(BancoDeAmeacas.getResumoById('chefe_campanha_1'), isNull);
    });
  });
}
