import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/monstro.dart';
import 'package:t20_creator/domain/entities/combate/tipo_dano.dart';
import 'package:t20_creator/domain/entities/equipamento/arma.dart';
import 'package:t20_creator/domain/services/combate_services/seletor_alvo_magia_service.dart';
import 'package:t20_creator/domain/services/data_services/call_ameacas.dart';
import 'package:t20_creator/domain/services/data_services/call_armas.dart';
import 'package:t20_creator/domain/services/data_services/call_magias.dart';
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

    test('filtragem por todos os 5 papéis (lacaio, especial, padrão, solo, chefe) e busca sem acento funciona', () {
      for (final papel in PapelMonstro.values) {
        final lista = BancoDeAmeacas.filtrarResumos(papel: papel);
        expect(lista, isNotEmpty, reason: 'Papel ${papel.name} deve retornar ameaças');
        expect(lista.every((r) => r.papel == papel), isTrue);
      }

      // Busca sem acento por nome, tipo e ND
      final porNomeSemAcento = BancoDeAmeacas.filtrarResumos(busca: 'dragao');
      expect(porNomeSemAcento.any((r) => r.id == 'dragao_adulto'), isTrue);

      final porTipo = BancoDeAmeacas.filtrarResumos(busca: 'morto-vivo');
      expect(porTipo, isNotEmpty);
      expect(porTipo.any((r) => r.id == 'esqueleto'), isTrue);

      final porNd = BancoDeAmeacas.filtrarResumos(busca: '1/4');
      expect(porNd, isNotEmpty);
    });

    test('conversão SQLite preserva atributos nulos, recarga, RD condicional, imunidades e ataques à distância', () async {
      await BancoDeAmeacas.carregarTodasRegioes();

      final dragao = BancoDeAmeacas.getById('dragao_adulto')!;
      expect(dragao.papel, equals(PapelMonstro.chefe));
      expect(dragao.habilidades.any((h) => h.nome == 'Sopro' && h.possuiRecarga), isTrue);
      expect(dragao.habilidadesDefensivas.any((h) => h.contains('Resistência a Magia +3')), isTrue);
      expect(dragao.recursoExtraivel, isNotNull);

      final dragaoJovem = BancoDeAmeacas.getById('dragao_jovem')!;
      expect(dragaoJovem.imunidadesDano, contains('fogo'));
      expect(dragaoJovem.imunidadesEfeitos, contains('paralisia'));
      expect(dragaoJovem.rd.containsKey('magia'), isFalse);
      expect(dragaoJovem.habilidadesDefensivas.any((h) => h.contains('Resistência a Magia +2')), isTrue);

      final vampiro = BancoDeAmeacas.getById('vampiro')!;
      expect(vampiro.constituicaoNula, isTrue);
      expect(vampiro.rd['geral'], equals(10));
      expect(vampiro.habilidadesDefensivas.any((h) => h.contains('Cura Acelerada')), isTrue);

      final combDragao = CombatenteMonstro.doMonstro(dragaoJovem);
      expect(combDragao.imuneADano(TipoDano.fogo), isTrue);
      expect(combDragao.vulneravelADano(TipoDano.frio), isTrue);
    });

    test('SQLite magias e armas preservam alcance médio/longo, área, nomes corrigidos e propriedades', () {
      final bolaDeFogo = BancoDeMagias.getById('bola_de_fogo');
      expect(bolaDeFogo.alcance.tipo, equals('medio'));
      expect(SeletorAlvoMagiaService.alcanceMetros(bolaDeFogo.alcance.tipo), equals(30.0));
      expect(bolaDeFogo.efeito.tipo, equals('area'));
      expect(bolaDeFogo.efeito.tamanhoMetros, equals(6.0));

      final relampago = BancoDeMagias.getById('relampago');
      expect(relampago.alcance.tipo, equals('medio'));
      expect(relampago.efeito.formaArea, equals('linha'));
      expect(relampago.efeito.tamanhoMetros, equals(30.0));

      final controlarAgua = BancoDeMagias.getById('controlar_agua');
      expect(controlarAgua.nome, equals('Controlar Água'));
      final controlarClima = BancoDeMagias.getById('controlar_o_clima');
      expect(controlarClima.nome, equals('Controlar o Clima'));

      final alabarda = BancoDeArmas.getByKey('ALABARDA')!;
      expect(alabarda.ehAlongada, isTrue);
      expect(alabarda.alcanceMetros, equals(3.0));

      final chicote = BancoDeArmas.getByKey('CHICOTE')!;
      expect(chicote.ehAgil, isTrue);
      expect(chicote.alcanceMetros, equals(4.5));
      expect(chicote.ehCorpoACorpo, isTrue);

      final espadaCurta = BancoDeArmas.getByKey('ESPADA_CURTA')!;
      expect(espadaCurta.empunhadura, equals(EmpunhaduraArma.leve));
    });
  });
}
