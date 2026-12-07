import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/efeito_ativo_combate.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/combate/monstro.dart';
import 'package:t20_creator/domain/entities/equipamento/arma.dart';
import 'package:t20_creator/domain/entities/magia/magia.dart';
import 'package:t20_creator/domain/entities/personagem/classe.dart';
import 'package:t20_creator/domain/entities/personagem/classe_do_personagem.dart';
import 'package:t20_creator/domain/entities/personagem/personagem.dart';
import 'package:t20_creator/domain/entities/personagem/raca.dart';
import 'package:t20_creator/domain/services/data_services/call_magias.dart';
import 'package:t20_creator/features/ia/data/builders/contexto_tatico_builder.dart';
import 'package:t20_creator/features/ia/domain/entities/contexto_tatico.dart';
import 'package:t20_creator/features/ia/domain/services/tatico_planner.dart';
import 'package:t20_creator/presentation/controllers/combate_controller/combate_cubit.dart';

Classe _classe(String id, String nome) => Classe(
      idClasse: id,
      nome: nome,
      pvInicial: 20,
      pvPorNivel: 5,
      pmInicial: 4,
      pmPorNivel: 4,
      proficiencias: const [],
      periciasFixas: const ['Luta'],
      periciasOpcoes: const [],
      qtdPericiasEscolha: 0,
      descricaoclasse: nome,
    );

const _espada = Arma(
  key: 'espada_longa',
  nome: 'Espada Longa',
  proficiencia: ProficienciaArma.marcial,
  empunhadura: EmpunhaduraArma.umaMao,
  proposito: PropositoArma.corpoACorpo,
  dano: '1d8',
  tipoDano: TipoDanoArma.corte,
  alcance: '1,5m',
  descricao: 'Espada',
);

const _bolaDeFogo = Magia(
  id: 'bola_de_fogo',
  nome: 'Bola de Fogo',
  tipo: 'arcana',
  circulo: 2,
  escola: 'evocacao',
  execucao: ExecucaoMagia(tipo: 'padrao'),
  alcance: AlcanceMagia(tipo: 'medio'),
  efeito: EfeitoMagia(
    tipo: 'area',
    formaArea: 'esfera',
    tamanhoMetros: 6.0,
    descricao: 'esfera com 6m de raio',
  ),
  duracao: DuracaoMagia(tipo: 'instantanea'),
  resistencia: ResistenciaMagia(
    tipoTeste: 'Reflexos',
    resultadoSucesso: 'reduz à metade',
  ),
  descricao: 'Causa 6d6 pontos de dano de fogo em área.',
  aprimoramentos: [],
  formulaBase: '6d6',
);

const _armaduraArcana = Magia(
  id: 'armadura_arcana',
  nome: 'Armadura Arcana',
  tipo: 'arcana',
  circulo: 1,
  escola: 'abjuracao',
  execucao: ExecucaoMagia(tipo: 'padrao'),
  alcance: AlcanceMagia(tipo: 'pessoal'),
  efeito: EfeitoMagia(tipo: 'alvo', descricao: 'você'),
  duracao: DuracaoMagia(tipo: 'cena'),
  descricao: 'Você recebe +5 na Defesa pela cena.',
  aprimoramentos: [],
);

const _curarFerimentos = Magia(
  id: 'curar_ferimentos',
  nome: 'Curar Ferimentos',
  tipo: 'divina',
  circulo: 1,
  escola: 'evocacao',
  execucao: ExecucaoMagia(tipo: 'padrao'),
  alcance: AlcanceMagia(tipo: 'toque'),
  efeito: EfeitoMagia(tipo: 'alvo', descricao: '1 criatura'),
  duracao: DuracaoMagia(tipo: 'instantanea'),
  descricao: 'Você cura 2d8+2 PV no alvo.',
  aprimoramentos: [],
  formulaBase: '2d8+2',
  ehCuraBase: true,
);

const _campoDeForca = Magia(
  id: 'campo_de_forca',
  nome: 'Campo de Força',
  tipo: 'arcana',
  circulo: 2,
  escola: 'abjuracao',
  execucao: ExecucaoMagia(tipo: 'reacao'),
  alcance: AlcanceMagia(tipo: 'pessoal'),
  efeito: EfeitoMagia(tipo: 'alvo', descricao: 'você'),
  duracao: DuracaoMagia(tipo: 'instantanea'),
  descricao: 'Recebe RD 30 contra o próximo ataque.',
  aprimoramentos: [],
);

void main() {
  const planner = TaticoPlanner();

  setUp(() {
    BancoDeMagias.carregarParaTestes(const [
      _bolaDeFogo,
      _armaduraArcana,
      _curarFerimentos,
      _campoDeForca,
    ]);
  });

  group('Agente Tático v2 — Magias, Armas Naturais, Poderes, Manobras e Reações', () {
    test('Arcanista recebe sugestão de Bola de Fogo em área, Armadura Arcana (sem duplicar se já ativa) e aviso de reserva de PM para reação', () {
      final arcanista = Combatente.doPersonagem(
        Personagem(
          id: 'h_arc',
          nome: 'Talude',
          atributos: Personagem.inicial().atributos,
          classes: [
            ClasseDoPersonagem(
              classeDefinicao: _classe('arcanista', 'Arcanista'),
              nivel: 5,
            ),
          ],
          magiasConhecidas: const [
            'bola_de_fogo',
            'armadura_arcana',
            'campo_de_forca',
          ],
          pvAtual: 24,
          pmAtual: 20,
        ),
      );
      final orc1 = CombatenteMonstro.doMonstro(
        const Monstro(
          id: 'o1',
          nome: 'Orc 1',
          nd: '1',
          pvMax: 20,
          defesa: 14,
          iniciativa: 5,
        ),
        time: TimeCombatente.inimigo,
      );
      final orc2 = CombatenteMonstro.doMonstro(
        const Monstro(
          id: 'o2',
          nome: 'Orc 2',
          nd: '1',
          pvMax: 20,
          defesa: 14,
          iniciativa: 4,
        ),
        time: TimeCombatente.inimigo,
      );

      final cubit = CombateCubit();
      addTearDown(cubit.close);
      cubit.iniciarCombate(
        [arcanista, orc1, orc2],
        mapa: const GridMapa(largura: 10, altura: 8),
        posicoesIniciais: const {
          'h_arc': Posicao2D(1, 3),
          'o1': Posicao2D(6, 3),
          'o2': Posicao2D(7, 3),
        },
        iniciativas: const {'h_arc': 20, 'o1': 5, 'o2': 4},
      );

      final ctx1 = ContextoTaticoBuilder.deArena(cubit.state);
      // Enxergou Bola de Fogo e Armadura Arcana, e detectou reserva de PM de reação (Armadura Arcana 2 PM / Campo de Força 4 PM)
      expect(
        ctx1.ator!.habilidades.any((h) => h.magiaId == 'bola_de_fogo'),
        isTrue,
      );
      expect(
        ctx1.ator!.habilidades.any((h) => h.magiaId == 'armadura_arcana' && !h.jaAtiva),
        isTrue,
      );
      expect(ctx1.ator!.pmReservaReacaoSugerido, greaterThan(0));

      final proposta = planner.sugerirPlanoTurno(ctx1);
      expect(
        proposta.conteudo.opcoes.any((o) => o.titulo.contains('Bola de Fogo')),
        isTrue,
      );
      expect(
        proposta.avisos.any((a) => a.codigo == 'RESERVA_PM_REACAO'),
        isTrue,
      );

      // Com Armadura Arcana JÁ ativa na cena, o builder marca jaAtiva = true e o planner não sugere de novo
      cubit.emit(
        cubit.state.copyWith(
          efeitosAtivos: const [
            EfeitoAtivoCombate(
              id: 'ef_1',
              nome: 'Armadura Arcana',
              descricaoEfeito: '+5 Defesa',
              combatenteId: 'h_arc',
              rodadasRestantes: 10,
            ),
          ],
        ),
      );
      final ctx2 = ContextoTaticoBuilder.deArena(cubit.state);
      expect(
        ctx2.ator!.habilidades
            .firstWhere((h) => h.magiaId == 'armadura_arcana')
            .jaAtiva,
        isTrue,
      );
      final proposta2 = planner.sugerirPlanoTurno(ctx2);
      expect(
        proposta2.conteudo.opcoes.any((o) => o.titulo.contains('Armadura Arcana')),
        isFalse,
      );
    });

    test('Minotauro enxerga arma natural (Chifres) e Guerreiro enxerga variantes de Ataque Especial', () {
      final minotauro = Combatente.doPersonagem(
        Personagem(
          id: 'h_mino',
          nome: 'Tauron',
          raca: const Raca(
            id: 'minotauro',
            nome: 'Minotauro',
            descricaoRaca: 'Forte',
            icone: 'person',
            modificadores: {},
          ),
          atributos: Personagem.inicial().atributos,
          classes: [
            ClasseDoPersonagem(
              classeDefinicao: _classe('guerreiro', 'Guerreiro'),
              nivel: 3,
            ),
          ],
          armas: const [_espada],
          pvAtual: 30,
          pmAtual: 10,
        ),
      );
      final orc = CombatenteMonstro.doMonstro(
        const Monstro(
          id: 'o1',
          nome: 'Orc',
          nd: '1',
          pvMax: 25,
          defesa: 16,
          iniciativa: 5,
        ),
        time: TimeCombatente.inimigo,
      );

      final cubit = CombateCubit();
      addTearDown(cubit.close);
      cubit.iniciarCombate(
        [minotauro, orc],
        posicoesIniciais: const {'h_mino': Posicao2D(2, 2), 'o1': Posicao2D(3, 2)},
        iniciativas: const {'h_mino': 20, 'o1': 5},
      );

      final ctx = ContextoTaticoBuilder.deArena(cubit.state);
      expect(
        ctx.ator!.ataques.any((a) => a.armaKeyBase == 'natural_chifres'),
        isTrue,
      );
      expect(
        ctx.ator!.ataques.any((a) => a.nome.contains('Ataque Especial')),
        isTrue,
      );
      // Guerreiro nv 3 tem Durão (3 PM) como reação defensiva detectada!
      expect(ctx.ator!.pmReservaReacaoSugerido, 3);
    });

    test('Manobras situacionais: Levantar (Caído), Soltar sem movimento (Agarrado), Fintar (DEF alta) e Investida (2x deslocamento)', () {
      const mapa = GridMapa(largura: 16, altura: 8);
      const ataqueBase = AtaqueTaticoCandidato(
        id: 'espada',
        armaKeyBase: 'espada',
        nome: 'Espada',
        bonusAtaque: 5,
        expressaoDano: '1d8',
        bonusDanoFixo: 3,
      );

      // 1. Caído -> prioriza Levantar-se + aviso CONDICAO_CAIDO
      const ctxCaido = ContextoTaticoTurno(
        escopo: EscopoTatico.arenaSolo,
        atorId: 'h1',
        mapa: mapa,
        combatentes: [
          CombatenteTaticoSnapshot(
            id: 'h1',
            nome: 'Herói',
            ehAliadoDoAtor: true,
            posicao: Posicao2D(2, 2),
            pvAtual: 20,
            pvMax: 20,
            defesa: 16,
            condicoesAtivas: ['caido'],
            ataques: [ataqueBase],
          ),
          CombatenteTaticoSnapshot(
            id: 'o1',
            nome: 'Orc',
            ehAliadoDoAtor: false,
            posicao: Posicao2D(3, 2),
            pvAtual: 20,
            pvMax: 20,
            defesa: 14,
          ),
        ],
      );
      final pCaido = planner.sugerirPlanoTurno(ctxCaido);
      expect(pCaido.conteudo.opcoes.first.id, 'manobra_levantar');
      expect(pCaido.avisos.any((a) => a.codigo == 'CONDICAO_CAIDO'), isTrue);

      // 2. Agarrado -> não sugere movimento, prioriza Soltar-se + aviso CONDICAO_AGARRADO
      const ctxAgarrado = ContextoTaticoTurno(
        escopo: EscopoTatico.arenaSolo,
        atorId: 'h1',
        mapa: mapa,
        combatentes: [
          CombatenteTaticoSnapshot(
            id: 'h1',
            nome: 'Herói',
            ehAliadoDoAtor: true,
            posicao: Posicao2D(2, 2),
            pvAtual: 20,
            pvMax: 20,
            defesa: 16,
            condicoesAtivas: ['agarrado'],
            ataques: [ataqueBase],
          ),
          CombatenteTaticoSnapshot(
            id: 'o1',
            nome: 'Orc',
            ehAliadoDoAtor: false,
            posicao: Posicao2D(5, 2),
            pvAtual: 20,
            pvMax: 20,
            defesa: 14,
          ),
        ],
      );
      final pAgarrado = planner.sugerirPlanoTurno(ctxAgarrado);
      expect(pAgarrado.conteudo.opcoes.first.id, 'manobra_soltar');
      expect(
        pAgarrado.conteudo.opcoes
            .expand((o) => o.passos)
            .any((p) => p.tipo == TipoPassoTatico.mover),
        isFalse,
      );
      expect(pAgarrado.avisos.any((a) => a.codigo == 'CONDICAO_AGARRADO'), isTrue);

      // 3. Inimigo com DEF muito alta -> sugere Fintar
      const ctxDefAlta = ContextoTaticoTurno(
        escopo: EscopoTatico.arenaSolo,
        atorId: 'h1',
        mapa: mapa,
        combatentes: [
          CombatenteTaticoSnapshot(
            id: 'h1',
            nome: 'Ladino',
            ehAliadoDoAtor: true,
            posicao: Posicao2D(2, 2),
            pvAtual: 20,
            pvMax: 20,
            defesa: 16,
            ataques: [ataqueBase],
          ),
          CombatenteTaticoSnapshot(
            id: 'o1',
            nome: 'Golem',
            ehAliadoDoAtor: false,
            posicao: Posicao2D(3, 2),
            pvAtual: 50,
            pvMax: 50,
            defesa: 24,
          ),
        ],
      );
      final pDefAlta = planner.sugerirPlanoTurno(ctxDefAlta);
      expect(
        pDefAlta.conteudo.opcoes.any((o) => o.id == 'manobra_fintar_o1'),
        isTrue,
      );

      // 4. Inimigo a 15m (além dos 9m + 1.5m, mas dentro de 2×9m + 1.5m) -> sugere Investida!
      const ctxLonge = ContextoTaticoTurno(
        escopo: EscopoTatico.arenaSolo,
        atorId: 'h1',
        mapa: mapa,
        deslocamentoRestanteMetros: 9.0,
        combatentes: [
          CombatenteTaticoSnapshot(
            id: 'h1',
            nome: 'Cavaleiro',
            ehAliadoDoAtor: true,
            posicao: Posicao2D(1, 2),
            pvAtual: 30,
            pvMax: 30,
            defesa: 18,
            ataques: [ataqueBase],
          ),
          CombatenteTaticoSnapshot(
            id: 'o1',
            nome: 'Orc',
            ehAliadoDoAtor: false,
            posicao: Posicao2D(11, 2), // 10 células = 15m
            pvAtual: 20,
            pvMax: 20,
            defesa: 14,
          ),
        ],
      );
      final pLonge = planner.sugerirPlanoTurno(ctxLonge);
      expect(
        pLonge.conteudo.opcoes.any((o) => o.id == 'manobra_investida_o1'),
        isTrue,
      );
    });
  });
}
