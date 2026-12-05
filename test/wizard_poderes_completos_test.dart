import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/services/data_services/call_classes.dart';
import 'package:t20_creator/domain/services/data_services/call_origens.dart';
import 'package:t20_creator/domain/services/data_services/call_poderes.dart';
import 'package:t20_creator/domain/services/data_services/call_racas.dart';
import 'package:t20_creator/domain/services/data_services/catalogo_service.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/personagem_cubit.dart';

void main() {
  group('Wizard Ordem Canônica e Preservação de Poderes na Criação', () {
    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      CatalogoService.resetar();
      await CatalogoService.carregarTodos();
    });

    test('Humano (Versátil) preserva Poder Geral + Perícia ao consolidar Origem e Perícias', () {
      final cubit = PersonagemCubit();
      final humano = BancoDeRacas.getById('humano')!;
      final guerreiro = BancoDeClasses.getById('guerreiro')!;
      final acolito = BancoDeOrigens.getById('acolito')!;
      final esquiva = BancoDePoderesGerais.getByKey('esquiva')!;

      // Etapa 0: Raça -> Humano com Versátil (Percepção + Esquiva)
      cubit.selecionarRaca(humano, atributosVariaveis: ['FOR', 'DES', 'CON']);
      cubit.atualizarEscolhaHook('versatil_pericia_1', 'PERCEPCAO');
      cubit.atualizarEscolhaHook('versatil_poder', esquiva.key);
      cubit.avancarEtapa(); // consolida Raça -> vai para Etapa 1 (Classe)

      expect(cubit.state.etapaAtual, equals(1));
      expect(cubit.state.personagem.poderesGerais.any((p) => p.key == 'esquiva'), isTrue);
      expect(cubit.state.personagem.periciasTreinadas, contains('PERCEPCAO'));

      // Etapa 1: Classe
      cubit.selecionarClasse(guerreiro);
      cubit.avancarEtapa(); // -> Etapa 2 (Atributos)
      expect(cubit.state.etapaAtual, equals(2));

      // Etapa 2: Atributos (escolher método NÃO apaga Raça nem Classe!)
      cubit.escolherMetodoAtributos(MetodoAtributos.compra);
      expect(cubit.state.personagem.raca?.id, equals('humano'));
      expect(cubit.state.personagem.classes.first.classeDefinicao.idClasse, equals('guerreiro'));
      cubit.avancarEtapa(); // -> Etapa 3 (Origem)

      // Etapa 3: Origem (Acólito -> 2 benefícios: poder único + Medicina)
      cubit.selecionarOrigem(acolito);
      cubit.togglePoderOrigem(acolito.poderUnico);
      cubit.togglePoderOrigem(acolito.poderesGeraisOpcoes.first);
      cubit.avancarEtapa(); // consolida Origem SEM apagar Esquiva do Versátil!

      final chavesPoderes = cubit.state.personagem.poderesGerais.map((p) => p.key).toSet();
      expect(chavesPoderes, contains('esquiva'));
      expect(chavesPoderes, contains(acolito.poderUnico.key));
      expect(chavesPoderes, contains(acolito.poderesGeraisOpcoes.first.key));
      expect(cubit.state.personagem.periciasTreinadas, contains('PERCEPCAO'));

      // Etapa 4 (Divindade -> Não Devoto) -> Etapa 5 (Perícias)
      cubit.avancarEtapa();
      expect(cubit.state.etapaAtual, equals(5));
      cubit.togglePericiaClasse('ATLETISMO');
      cubit.togglePericiaClasse('INICIATIVA');
      cubit.avancarEtapa(); // consolida Perícias SEM apagar Percepção do Versátil!

      expect(cubit.state.personagem.periciasTreinadas, containsAll(['PERCEPCAO', 'ATLETISMO', 'INICIATIVA']));
      cubit.close();
    });

    test('Golem (Propósito de Criação) recebe Poder Geral e pula etapa de Origem automaticamente', () {
      final cubit = PersonagemCubit();
      final golem = BancoDeRacas.getById('golem')!;
      final guerreiro = BancoDeClasses.getById('guerreiro')!;
      final vitalidade = BancoDePoderesGerais.getByKey('vitalidade')!;

      cubit.selecionarRaca(golem);
      cubit.atualizarEscolhaHook('golem_fonte_elemental', 'Fogo');
      cubit.atualizarEscolhaHook('golem_proposito_poder', vitalidade.key);
      cubit.avancarEtapa(); // 0 -> 1 (Classe)
      cubit.selecionarClasse(guerreiro);
      cubit.avancarEtapa(); // 1 -> 2 (Atributos)
      cubit.avancarEtapa(); // 2 -> pula 3 (Origem) -> 4 (Divindade)!

      expect(cubit.state.etapaAtual, equals(4));
      expect(cubit.state.personagem.poderesGerais.any((p) => p.key == 'vitalidade'), isTrue);
      cubit.close();
    });

    test('Qareen (Tatuagem Mística) preserva magia racial ao consolidar etapa de Magias', () {
      final cubit = PersonagemCubit();
      final qareen = BancoDeRacas.getById('qareen')!;
      final arcanista = BancoDeClasses.getById('arcanista')!;

      cubit.selecionarRaca(qareen);
      cubit.atualizarEscolhaHook('qareen_elemento', 'Fogo');
      cubit.atualizarEscolhaHook('qareen_tatuagem_magia', 'seta_infalivel_de_talude');
      cubit.avancarEtapa(); // consolida Raça -> injeta magia racial
      expect(cubit.state.personagem.magiasConhecidas, contains('seta_infalivel_de_talude'));

      cubit.selecionarClasse(arcanista);
      cubit.definirMagias(['armadura_arcana']);
      cubit.consolidarMagias();

      expect(
        cubit.state.personagem.magiasConhecidas,
        containsAll(['seta_infalivel_de_talude', 'armadura_arcana']),
      );
      cubit.close();
    });

    test('validarEtapa bloqueia avanço até preencher Versátil, Golem, Bardo 3 escolas e perícia exclusiva', () {
      final cubit = PersonagemCubit();
      final humano = BancoDeRacas.getById('humano')!;
      final bardo = BancoDeClasses.getById('bardo')!;
      final guerreiro = BancoDeClasses.getById('guerreiro')!;

      // Humano sem atributos variáveis nem Versátil -> bloqueado
      cubit.selecionarRaca(humano);
      expect(cubit.state.validarEtapa(0), isNotNull);
      cubit.selecionarRaca(humano, atributosVariaveis: ['FOR', 'DES', 'CON']);
      expect(cubit.state.validarEtapa(0), contains('Versátil'));
      cubit.atualizarEscolhaHook('versatil_pericia_1', 'PERCEPCAO');
      cubit.atualizarEscolhaHook('versatil_poder', 'esquiva');
      expect(cubit.state.validarEtapa(0), isNull);

      // Bardo sem 3 escolas de magia -> bloqueado na etapa 1
      cubit.selecionarClasse(bardo);
      expect(cubit.state.validarEtapa(1), contains('3 escolas'));
      cubit.atualizarEscolhaHook('escolas_magia_classe', ['encantamento', 'ilusao', 'evocacao']);
      expect(cubit.state.validarEtapa(1), isNull);

      // Guerreiro sem perícia obrigatória (Luta ou Pontaria) -> bloqueado na etapa 5
      cubit.selecionarClasse(guerreiro);
      expect(cubit.state.validarEtapa(5), contains('obrigatória'));
      cubit.selecionarPericiaExclusiva(0, 'LUTA');
      cubit.togglePericiaClasse('ATLETISMO');
      cubit.togglePericiaClasse('INICIATIVA');
      expect(cubit.state.validarEtapa(5), isNull);
      cubit.close();
    });
  });
}
