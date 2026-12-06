import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/magia/magia.dart';
import 'package:t20_creator/domain/services/combate_services/resolver_magia_service.dart';
import 'package:t20_creator/domain/services/combate_services/seletor_alvo_magia_service.dart';

Combatente _combatente(String id, TimeCombatente time) => Combatente(
      id: id,
      nome: id,
      time: time,
      pvMax: 20,
      pvAtual: 20,
      pmMax: 10,
      pmAtual: 10,
      defesa: 14,
      deslocamentoMetros: 9.0,
      modIniciativa: 2,
      modLuta: 2,
      modPontaria: 2,
      modPercepcao: 2,
      modForca: 0,
      modDestreza: 1,
      modConstituicao: 1,
    );

void main() {
  group('Etapa 3.4 — Modos de alvo e alcance dinâmico', () {
    const curarFerimentos = Magia(
      id: 'curar_ferimentos',
      nome: 'Curar Ferimentos',
      tipo: 'divina',
      circulo: 1,
      escola: 'evocacao',
      execucao: ExecucaoMagia(tipo: 'padrao'),
      alcance: AlcanceMagia(tipo: 'toque'),
      efeito: EfeitoMagia(tipo: 'alvo'),
      duracao: DuracaoMagia(tipo: 'instantanea'),
      descricao: 'Cura 2d8+2 PV (CONFIRMAR NO LIVRO).',
      modoAlvoPadrao: ModoAlvoMagia.criatura,
      formulaBase: '2d8+2',
      ehCuraBase: true,
      aprimoramentos: [
        AprimoramentoMagia(
          id: 'cf_curto_multiplos',
          descricao: 'Muda alcance para curto e afeta múltiplas criaturas',
          custoAdicionalPM: 2,
          operacoes: [
            OperacaoAprimoramento(
              tipo: TipoOperacaoAprimoramento.substituirAlcance,
              valorTexto: 'curto',
            ),
            OperacaoAprimoramento(
              tipo: TipoOperacaoAprimoramento.substituirModoAlvo,
              valorTexto: 'multiplasCriaturas',
            ),
          ],
        ),
      ],
    );

    test('Aprimoramento que muda alcance (toque -> curto) e modo de alvo (1 -> múltiplos) altera as opções oferecidas', () {
      final clerigo = _combatente('clerigo', TimeCombatente.heroi);
      final aliadoPerto = _combatente('aliado_perto', TimeCombatente.heroi);
      final aliadoLonge = _combatente('aliado_longe', TimeCombatente.heroi);
      final mapa = const GridMapa(largura: 12, altura: 12);
      final posicoes = {
        'clerigo': const Posicao2D(2, 2),
        'aliado_perto': const Posicao2D(3, 2), // 1,5m (toque)
        'aliado_longe': const Posicao2D(6, 2), // 6,0m (curto)
      };

      // Base: toque (1,5m), 1 criatura -> não alcança aliado_longe
      final base = ResolverMagiaService.resolver(
        magia: curarFerimentos,
        aprimoramentosSelecionados: const {},
        conjurador: const ContextoConjurador(
          conjuradorId: 'clerigo',
          pmAtual: 10,
          nivelPersonagem: 5,
        ),
      );
      final opBase = SeletorAlvoMagiaService.calcularOpcoes(
        conjuracao: base.conjuracao,
        conjurador: clerigo,
        origem: posicoes['clerigo']!,
        mapa: mapa,
        todosCombatentes: [clerigo, aliadoPerto, aliadoLonge],
        posicoes: posicoes,
      );
      expect(opBase.permiteMultiplosAlvos, isFalse);
      expect(opBase.criaturasValidas.map((c) => c.id), contains('aliado_perto'));
      expect(
        opBase.criaturasValidas.map((c) => c.id),
        isNot(contains('aliado_longe')),
      );

      // Aprimorado: curto (9m), múltiplas criaturas -> inclui aliado_longe
      final aprim = ResolverMagiaService.resolver(
        magia: curarFerimentos,
        aprimoramentosSelecionados: const {'cf_curto_multiplos': 1},
        conjurador: const ContextoConjurador(
          conjuradorId: 'clerigo',
          pmAtual: 10,
          nivelPersonagem: 5,
        ),
      );
      final opAprim = SeletorAlvoMagiaService.calcularOpcoes(
        conjuracao: aprim.conjuracao,
        conjurador: clerigo,
        origem: posicoes['clerigo']!,
        mapa: mapa,
        todosCombatentes: [clerigo, aliadoPerto, aliadoLonge],
        posicoes: posicoes,
      );
      expect(opAprim.permiteMultiplosAlvos, isTrue);
      expect(
        opAprim.criaturasValidas.map((c) => c.id),
        containsAll(['clerigo', 'aliado_perto', 'aliado_longe']),
      );
    });

    test('Modo ponto (Conjurar Monstro) oferece apenas pontos vazios dentro do alcance e bloqueia fora/ocupados', () {
      const conjurar = Magia(
        id: 'conjurar_monstro',
        nome: 'Conjurar Monstro',
        tipo: 'arcana',
        circulo: 1,
        escola: 'convocacao',
        execucao: ExecucaoMagia(tipo: 'completa'),
        alcance: AlcanceMagia(tipo: 'curto'),
        efeito: EfeitoMagia(tipo: 'efeito'),
        duracao: DuracaoMagia(tipo: 'sustentada'),
        descricao: 'Cria uma criatura em um ponto desocupado no alcance.',
        modoAlvoPadrao: ModoAlvoMagia.ponto,
        aprimoramentos: [],
      );

      final mago = _combatente('mago', TimeCombatente.heroi);
      final goblin = _combatente('goblin', TimeCombatente.inimigo);
      final mapa = const GridMapa(largura: 12, altura: 12);
      final posicoes = {
        'mago': const Posicao2D(1, 1),
        'goblin': const Posicao2D(3, 1),
      };

      final res = ResolverMagiaService.resolver(
        magia: conjurar,
        aprimoramentosSelecionados: const {},
        conjurador: const ContextoConjurador(
          conjuradorId: 'mago',
          pmAtual: 10,
          nivelPersonagem: 5,
        ),
      );

      final op = SeletorAlvoMagiaService.calcularOpcoes(
        conjuracao: res.conjuracao,
        conjurador: mago,
        origem: posicoes['mago']!,
        mapa: mapa,
        todosCombatentes: [mago, goblin],
        posicoes: posicoes,
        apenasPontosDesocupados: true,
      );

      expect(op.modoAlvo, ModoAlvoMagia.ponto);
      expect(
        SeletorAlvoMagiaService.validarPonto(
          ponto: const Posicao2D(4, 1), // 4,5m e vazio
          opcoes: op,
        ).valido,
        isTrue,
      );
      expect(
        SeletorAlvoMagiaService.validarPonto(
          ponto: const Posicao2D(3, 1), // ocupado pelo goblin
          opcoes: op,
        ).valido,
        isFalse,
      );
      expect(
        SeletorAlvoMagiaService.validarPonto(
          ponto: const Posicao2D(10, 1), // 13,5m > 9m
          opcoes: op,
        ).valido,
        isFalse,
      );
    });
  });
}
