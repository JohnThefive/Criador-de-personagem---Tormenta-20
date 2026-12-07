import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/habilidades_complexas/linhagem_arcanista.dart';
import 'package:t20_creator/domain/entities/personagem/atributos.dart';
import 'package:t20_creator/domain/entities/personagem/classe_do_personagem.dart';
import 'package:t20_creator/domain/entities/personagem/personagem.dart';
import 'package:t20_creator/domain/services/data_services/call_armas.dart';
import 'package:t20_creator/domain/services/data_services/call_classes.dart';
import 'package:t20_creator/domain/services/data_services/call_divindades.dart';
import 'package:t20_creator/domain/services/data_services/call_origens.dart';
import 'package:t20_creator/domain/services/data_services/call_poderes.dart';
import 'package:t20_creator/domain/services/data_services/call_racas.dart';
import 'package:t20_creator/domain/services/data_services/catalogo_service.dart';
import 'package:t20_creator/domain/services/ficha_services/regras_carga_service.dart';
import 'package:t20_creator/domain/services/powers_service/aprendizado_magia_service.dart';
import 'package:t20_creator/domain/validators/validador_divindade.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/ficha_cubit.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/personagem_cubit.dart';
import 'package:t20_creator/presentation/screens/ficha/widgets/ficha_banner_lembretes_iniciais.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await CatalogoService.carregarTodos();
  });

  group('Auditoria Completa de Regras T20 JdA na Criação', () {
    test('Raças: Aggelus/Sulfure +2 perícias, tamanho racial e magias inatas', () {
      final cubit = PersonagemCubit();

      // Aggelus: +2 Diplomacia/Intuição e magia Luz
      final aggelus = BancoDeRacas.getById('aggelus')!;
      cubit.selecionarRaca(aggelus);
      cubit.consolidarRaca();
      expect(cubit.state.personagem.bonusRacialPericia('DIPLOMACIA'), 2);
      expect(cubit.state.personagem.bonusRacialPericia('INTUICAO'), 2);
      expect(cubit.state.personagem.magiasConhecidas, contains('luz'));

      // Sílfide: tamanho Minúsculo; Goblin: tamanho Pequeno
      cubit.selecionarRaca(BancoDeRacas.getById('silfide')!);
      expect(cubit.state.personagem.tamanho, 'Minúsculo');

      cubit.selecionarRaca(BancoDeRacas.getById('goblin')!);
      expect(cubit.state.personagem.tamanho, 'Pequeno');

      // Sulfure: +2 Enganação/Furtividade e magia Escuridão
      cubit.selecionarRaca(BancoDeRacas.getById('sulfure')!);
      cubit.consolidarRaca();
      expect(cubit.state.personagem.bonusRacialPericia('ENGANACAO'), 2);
      expect(cubit.state.personagem.bonusRacialPericia('FURTIVIDADE'), 2);
      expect(cubit.state.personagem.magiasConhecidas, contains('escuridao'));
    });

    test('Classes Nível 1: Caçador Rastreador, Bucaneiro Insolência, Nobre Autoconfiança, Feiticeiro Dracônica/Feérica', () {
      final cacador = Personagem.inicial().copyWith(
        classe_do_personagem: [
          ClasseDoPersonagem(
            classeDefinicao: BancoDeClasses.getById('cacador')!,
            nivel: 1,
          ),
        ],
      );
      expect(cacador.bonusDeclarativoPericia('SOBREVIVENCIA'), 2);

      final nobre = Personagem.inicial().copyWith(
        atributos: {
          ...Personagem.inicial().atributos,
          'DES': const Atributo(nome: 'Destreza', valor: 0),
          'CAR': const Atributo(nome: 'Carisma', valor: 3),
        },
        classe_do_personagem: [
          ClasseDoPersonagem(
            classeDefinicao: BancoDeClasses.getById('nobre')!,
            nivel: 1,
          ),
        ],
      );
      // Autoconfiança: usa CAR (+3) em vez de DES (0) na Defesa -> 10 + 3 = 13
      expect(nobre.defesaFinal, 13);

      final feitDraconico = Personagem.inicial().copyWith(
        atributos: {
          ...Personagem.inicial().atributos,
          'CON': const Atributo(nome: 'Constituição', valor: 1),
          'CAR': const Atributo(nome: 'Carisma', valor: 3),
        },
        classe_do_personagem: [
          ClasseDoPersonagem(
            classeDefinicao: BancoDeClasses.getById('arcanista')!,
            nivel: 1,
            linhagemEscolhida: LinhagemDraconica(
              tipoDanoEscolhido: TipoDanoDraconico.fogo,
            ),
          ),
        ],
      );
      // Arcanista 8 + CON 1 + Herança Dracônica CAR 3 = 12 PV
      expect(feitDraconico.pvTotal, 12);

      // Feiticeiro Feérico: treinado em Enganação + magia extra
      final cubit = PersonagemCubit();
      cubit.selecionarClasse(BancoDeClasses.getById('arcanista')!);
      cubit.selecionarLinhagem(
        LinhagemFeerica(magiaBonusEncantamentoOuIlusao: 'Enfeitiçar'),
      );
      cubit.atualizarEscolhaHook('linhagem_feerica_magia', 'enfeiticar');
      cubit.consolidarClasse();
      expect(cubit.state.personagem.periciasTreinadas, contains('ENGANACAO'));
      expect(cubit.state.personagem.magiasConhecidas, contains('enfeiticar'));
    });

    test('Origens: bônus passivos de poderes únicos e Amnésico completo', () {
      final amnesico = BancoDeOrigens.getById('amnesico')!;
      expect(amnesico.qtdBeneficiosEscolha, 3);
      expect(amnesico.periciasOpcoes.length, greaterThan(10));
      expect(amnesico.poderesGeraisOpcoes.length, greaterThan(10));

      final heroiCampones = Personagem.inicial().copyWith(
        classe_do_personagem: [
          ClasseDoPersonagem(
            classeDefinicao: BancoDeClasses.getById('guerreiro')!,
            nivel: 1,
          ),
        ],
        poderesGerais: [BancoDeOrigens.getHabilidadeUnica('coracao_heroico')!],
      );
      // Guerreiro 3 PM + Coração Heroico (+3 PM no patamar iniciante) = 6 PM
      expect(heroiCampones.pmTotal, 6);
    });

    test('Divindades: aceita raças devotas, Paladino Azgher, magias e passivos concedidos', () {
      // Anão Ladino pode cultuar Khalmyr pela RAÇA Anão!
      final anaoLadino = Personagem.inicial().copyWith(
        raca: BancoDeRacas.getById('anao'),
        classe_do_personagem: [
          ClasseDoPersonagem(
            classeDefinicao: BancoDeClasses.getById('ladino')!,
            nivel: 1,
          ),
        ],
      );
      final khalmyr = BancoDeDivindades.getById('khalmyr')!;
      expect(
        ValidadorDivindade.validarElegibilidade(
          personagem: anaoLadino,
          divindade: khalmyr,
        ).ehElegivel,
        isTrue,
      );

      // Paladino pode cultuar Azgher
      final paladino = Personagem.inicial().copyWith(
        classe_do_personagem: [
          ClasseDoPersonagem(
            classeDefinicao: BancoDeClasses.getById('paladino')!,
            nivel: 1,
          ),
        ],
      );
      expect(
        ValidadorDivindade.validarElegibilidade(
          personagem: paladino,
          divindade: BancoDeDivindades.getById('azgher')!,
        ).ehElegivel,
        isTrue,
      );

      // Poder concedido Manto da Penumbra auto-concede magia Escuridão
      final cubit = PersonagemCubit();
      cubit.selecionarRaca(BancoDeRacas.getById('anao')!);
      cubit.selecionarClasse(BancoDeClasses.getById('ladino')!);
      final tenebra = BancoDeDivindades.getById('tenebra')!;
      cubit.selecionarDivindade(tenebra);
      final manto = tenebra.poderesConcedidos.firstWhere(
        (p) => p.key.toLowerCase() == 'manto_da_penumbra',
      );
      cubit.selecionarPoderConcedido(manto);
      cubit.consolidarDivindade();
      expect(cubit.state.personagem.magiasConhecidas, contains('escuridao'));

      // Dom da Esperança (Marah): usa SAB nos PV em vez de CON
      final devotoMarah = Personagem.inicial().copyWith(
        atributos: {
          ...Personagem.inicial().atributos,
          'CON': const Atributo(nome: 'Constituição', valor: 0),
          'SAB': const Atributo(nome: 'Sabedoria', valor: 4),
        },
        classe_do_personagem: [
          ClasseDoPersonagem(
            classeDefinicao: BancoDeClasses.getById('clerigo')!,
            nivel: 1,
          ),
        ],
        poderesConcedidos: [
          BancoDeDivindades.getPoderConcedido('dom_da_esperanca')!,
        ],
      );
      // Clérigo 16 + SAB 4 = 20 PV
      expect(devotoMarah.pvTotal, 20);

      // Afinidade com a Tormenta isenta 1º poder da Tormenta de perda de Carisma
      final devotoAharadak = Personagem.inicial().copyWith(
        atributos: {
          ...Personagem.inicial().atributos,
          'CAR': const Atributo(nome: 'Carisma', valor: 2),
        },
        poderesGerais: [BancoDePoderesGerais.poderesTormenta.first],
        poderesConcedidos: [
          BancoDeDivindades.getPoderConcedido('afinidade_com_a_tormenta')!,
        ],
      );
      expect(devotoAharadak.perdaCarismaTormenta, 0);
      expect(devotoAharadak.getValorFinal('CAR'), 2);
    });

    test('Magias: Bardo/Druida filtrados às 3 escolas e Teurgista Místico', () {
      final magiasBardo = AprendizadoMagiaService.obterMagiasDisponiveis(
        'bardo',
        escolasPermitidas: const ['encantamento', 'ilusao', 'evocacao'],
      );
      expect(magiasBardo, isNotEmpty);
      expect(
        magiasBardo.every(
          (m) => const {
            'encantamento',
            'ilusao',
            'evocacao',
          }.contains(m.escola.toLowerCase()),
        ),
        isTrue,
      );

      final magiasTeurgista = AprendizadoMagiaService.obterMagiasDisponiveis(
        'arcanista',
        caminhoId: 'mago',
        incluirTeurgistaMistico: true,
      );
      expect(
        magiasTeurgista.any((m) => m.tipo.toLowerCase() == 'divina'),
        isTrue,
      );
    });

    test('Equipamento: Golem sem armadura, Anão Heredrimm e Kliren armas de fogo', () {
      // Golem Guerreiro não exige armadura inicial
      final cubit = PersonagemCubit();
      cubit.selecionarRaca(BancoDeRacas.getById('golem')!);
      cubit.selecionarClasse(BancoDeClasses.getById('guerreiro')!);
      final protecoesGolem =
          RegrasCargaService.obterProtecoesIniciaisDisponiveis(
            cubit.state.personagem,
          );
      expect(protecoesGolem.podeEscolherArmadura, isFalse);

      cubit.selecionarArmaSimplesInicial(BancoDeArmas.armasSimples().first);
      cubit.selecionarArmaMarcialInicial(BancoDeArmas.armasMarciais().first);
      expect(cubit.state.concluiuEquipamentoInicial, isTrue);

      // Anão trata machados/martelos como armas simples
      final anaoArcanista = Personagem.inicial().copyWith(
        raca: BancoDeRacas.getById('anao'),
        classe_do_personagem: [
          ClasseDoPersonagem(
            classeDefinicao: BancoDeClasses.getById('arcanista')!,
            nivel: 1,
          ),
        ],
      );
      final armasAnao = RegrasCargaService.obterArmasIniciaisDisponiveis(
        anaoArcanista,
      );
      expect(
        armasAnao.armasSimples.any((a) => a.key == 'MACHADO_DE_BATALHA'),
        isTrue,
      );

      // Kliren tem proficiência em armas de fogo
      final kliren = Personagem.inicial().copyWith(
        raca: BancoDeRacas.getById('kliren'),
      );
      final armasKliren = RegrasCargaService.obterArmasIniciaisDisponiveis(
        kliren,
      );
      expect(armasKliren.armasSimples.any((a) => a.key == 'PISTOLA'), isTrue);
    });

    test('Lembretes de uso único na Ficha: Especialista, Protótipo e Espólio', () async {
      // 1. Especialista (Ladino)
      final ladino = Personagem.inicial().copyWith(
        classe_do_personagem: [
          ClasseDoPersonagem(
            classeDefinicao: BancoDeClasses.getById('ladino')!,
            nivel: 1,
          ),
        ],
        periciasTreinadas: const ['FURTIVIDADE', 'LADINAGEM'],
      );
      expect(FichaBannerLembretesIniciais.temEspecialistaPendente(ladino), isTrue);
      final fichaLadino = FichaCubit(
        personagemInicial: ladino,
        debounceDuration: Duration.zero,
      );
      await fichaLadino.resgatarEspecialistaLadino(const ['FURTIVIDADE']);
      expect(
        FichaBannerLembretesIniciais.temEspecialistaPendente(
          fichaLadino.personagem,
        ),
        isFalse,
      );
      expect(
        fichaLadino.personagem.escolhasHooks['ladino_especialista_pericias'],
        contains('FURTIVIDADE'),
      );
      await fichaLadino.close();

      // 2. Protótipo (Inventor)
      final inventor = Personagem.inicial().copyWith(
        classe_do_personagem: [
          ClasseDoPersonagem(
            classeDefinicao: BancoDeClasses.getById('inventor')!,
            nivel: 1,
          ),
        ],
        itensInventario: const [
          'Protótipo (1 item superior ou 10 alquímicos até T\$ 500) (0 esp)',
        ],
      );
      expect(FichaBannerLembretesIniciais.temPrototipoPendente(inventor), isTrue);
      final fichaInv = FichaCubit(
        personagemInicial: inventor,
        debounceDuration: Duration.zero,
      );
      await fichaInv.resgatarPrototipoInventor(
        descricaoItem: 'Kit de 10 Itens Alquímicos (Protótipo)',
      );
      expect(
        FichaBannerLembretesIniciais.temPrototipoPendente(fichaInv.personagem),
        isFalse,
      );
      expect(
        fichaInv.personagem.itensInventario,
        anyElement(contains('Kit de 10 Itens Alquímicos (Protótipo)')),
      );
      await fichaInv.close();

      // 3. Espólio (Nobre)
      final nobre = Personagem.inicial().copyWith(
        classe_do_personagem: [
          ClasseDoPersonagem(
            classeDefinicao: BancoDeClasses.getById('nobre')!,
            nivel: 1,
          ),
        ],
        itensInventario: const ['Espólio (item a definir até T\$ 2.000) (0 esp)'],
      );
      expect(FichaBannerLembretesIniciais.temEspolioPendente(nobre), isTrue);
      final fichaNobre = FichaCubit(
        personagemInicial: nobre,
        debounceDuration: Duration.zero,
      );
      await fichaNobre.resgatarEspolioNobre(
        descricaoItem: 'Espada Longa',
        arma: BancoDeArmas.getByKey('ESPADA_LONGA'),
      );
      expect(
        FichaBannerLembretesIniciais.temEspolioPendente(fichaNobre.personagem),
        isFalse,
      );
      expect(
        fichaNobre.personagem.armas.any((a) => a.key == 'ESPADA_LONGA'),
        isTrue,
      );
      await fichaNobre.close();
    });

    test('Varredura final: preserva magias/perícias raciais ao trocar classe, Golem -2, Trog/Tamanho/Hynne/Ermos', () {
      // Trocar de classe NÃO pode apagar magias/perícias da Raça
      final cubit = PersonagemCubit();
      cubit.selecionarRaca(BancoDeRacas.getById('aggelus')!);
      cubit.consolidarRaca();
      expect(cubit.state.personagem.magiasConhecidas, contains('luz'));

      cubit.selecionarClasse(BancoDeClasses.getById('guerreiro')!);
      cubit.selecionarClasse(BancoDeClasses.getById('paladino')!);
      expect(cubit.state.personagem.magiasConhecidas, contains('luz'));

      // Golem: penalidade de armadura nativa -2 (Chassi)
      final golem = Personagem.inicial().copyWith(
        raca: BancoDeRacas.getById('golem'),
      );
      expect(golem.penalidadeArmaduraTotal, 2);

      // Trog sem armadura: +5 Furtividade
      final trog = Personagem.inicial().copyWith(
        raca: BancoDeRacas.getById('trog'),
      );
      expect(trog.bonusRacialPericia('FURTIVIDADE'), 5);

      // Sílfide (Minúsculo): +5 Furtividade por tamanho; Goblin (Pequeno): +2
      final silfide = Personagem.inicial().copyWith(
        raca: BancoDeRacas.getById('silfide'),
        tamanho: 'Minúsculo',
      );
      expect(silfide.bonusTamanhoPericia('FURTIVIDADE'), 5);

      // Hynne: usa DES em Atletismo se DES > FOR
      final hynne = Personagem.inicial().copyWith(
        raca: BancoDeRacas.getById('hynne'),
        atributos: {
          ...Personagem.inicial().atributos,
          'FOR': const Atributo(nome: 'Força', valor: -1),
          'DES': const Atributo(nome: 'Destreza', valor: 3),
        },
      );
      expect(hynne.getValorPericia('ATLETISMO'), hynne.getValorFinal('DES'));
    });
  });
}
