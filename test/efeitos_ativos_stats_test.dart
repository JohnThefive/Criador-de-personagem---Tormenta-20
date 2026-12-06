import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/efeito_ativo_combate.dart';
import 'package:t20_creator/domain/entities/personagem/atributos.dart';
import 'package:t20_creator/domain/entities/personagem/classe.dart';
import 'package:t20_creator/domain/entities/personagem/classe_do_personagem.dart';
import 'package:t20_creator/domain/entities/personagem/personagem.dart';
import 'package:t20_creator/domain/entities/personagem/raca.dart';
import 'package:t20_creator/domain/services/combate_services/calcular_stats_combatente.dart';
import 'package:t20_creator/presentation/screens/arena/widgets/mini_ficha_combatente_widget.dart';

Personagem _criarBardo({int nivel = 4, int car = 3}) {
  const raca = Raca(
    id: 'humano',
    nome: 'Humano',
    descricaoRaca: 'Versátil',
    icone: 'person',
    modificadores: {},
  );
  const classe = Classe(
    idClasse: 'bardo',
    nome: 'Bardo',
    pvInicial: 12,
    pvPorNivel: 3,
    pmInicial: 4,
    pmPorNivel: 4,
    proficiencias: [],
    periciasFixas: ['Atuação'],
    periciasOpcoes: ['Diplomacia'],
    qtdPericiasEscolha: 1,
    descricaoclasse: 'Conjurador',
  );
  return Personagem(
    id: 'bardo_1',
    nome: 'Lyra',
    raca: raca,
    classes: [ClasseDoPersonagem(classeDefinicao: classe, nivel: nivel)],
    atributos: {
      'FOR': const Atributo(nome: 'FOR', valor: 0),
      'DES': const Atributo(nome: 'DES', valor: 2),
      'CON': const Atributo(nome: 'CON', valor: 1),
      'INT': const Atributo(nome: 'INT', valor: 1),
      'SAB': const Atributo(nome: 'SAB', valor: 0),
      'CAR': Atributo(nome: 'CAR', valor: car),
    },
    periciasTreinadas: const ['Diplomacia'],
  );
}

void main() {
  group('Etapa 3.1 — Efeitos ativos e recálculo de estatísticas', () {
    test('Armadura Arcana aumenta Defesa sem alterar base e reverte ao expirar', () {
      final conjurador = CombatenteJogador.doPersonagem(_criarBardo());
      final defesaBase = conjurador.defesa;

      const armaduraArcana = EfeitoAtivoCombate(
        id: 'ef_armadura_arcana',
        nome: 'Armadura Arcana',
        descricaoEfeito: '+5 na Defesa (CONFIRMAR NO LIVRO)',
        combatenteId: 'bardo_1',
        modificadores: [
          ModificadorStatEfeito(alvo: AlvoStatEfeito.defesa, valor: 5),
        ],
      );

      final comBuff = CalcularStatsCombatente.calcular(
        conjurador,
        const [armaduraArcana],
      );
      expect(comBuff.defesa, defesaBase + 5);
      expect(comBuff.detalhe('defesa')?.delta, 5);
      expect(comBuff.detalhe('defesa')?.fontes, contains('Armadura Arcana'));
      expect(conjurador.defesa, defesaBase); // nunca sobrescreve a base

      final semBuff = CalcularStatsCombatente.calcular(conjurador, const []);
      expect(semBuff.defesa, defesaBase);
      expect(semBuff.detalhe('defesa')?.alterado, isFalse);
    });

    test('Buff de Carisma altera perícias e CDs derivados e reverte ao expirar', () {
      final conjurador = CombatenteJogador.doPersonagem(
        _criarBardo(nivel: 4, car: 3),
      );
      final base = CalcularStatsCombatente.calcular(conjurador, const []);
      expect(base.cdMagias, 10 + 2 + 3); // 15
      final diploBase = base.pericia('Diplomacia', atributoChave: 'CAR');

      const esplendorAguia = EfeitoAtivoCombate(
        id: 'ef_car',
        nome: 'Aparência Perfeita',
        descricaoEfeito: '+2 em Carisma',
        combatenteId: 'bardo_1',
        modificadores: [
          ModificadorStatEfeito(alvo: AlvoStatEfeito.carisma, valor: 2),
        ],
      );

      final comBuff = CalcularStatsCombatente.calcular(
        conjurador,
        const [esplendorAguia],
      );
      expect(comBuff.modCarisma, 5);
      expect(comBuff.cdMagias, 17);
      expect(comBuff.pericia('Diplomacia', atributoChave: 'CAR'), diploBase + 2);
      expect(comBuff.detalhe('cd')?.ehBuff, isTrue);

      final expirado = CalcularStatsCombatente.calcular(conjurador, const []);
      expect(expirado.cdMagias, 15);
      expect(expirado.pericia('Diplomacia', atributoChave: 'CAR'), diploBase);
    });

    test('Política de empilhamento configurável (acumularTudo vs maiorPorFonteMagica)', () {
      final conjurador = CombatenteJogador.doPersonagem(_criarBardo());
      final defesaBase = conjurador.defesa;
      const efeitos = [
        EfeitoAtivoCombate(
          id: 'e1',
          nome: 'Armadura Arcana',
          descricaoEfeito: '+5 Def',
          combatenteId: 'bardo_1',
          modificadores: [
            ModificadorStatEfeito(alvo: AlvoStatEfeito.defesa, valor: 5),
          ],
        ),
        EfeitoAtivoCombate(
          id: 'e2',
          nome: 'Escudo da Fé',
          descricaoEfeito: '+2 Def',
          combatenteId: 'bardo_1',
          modificadores: [
            ModificadorStatEfeito(alvo: AlvoStatEfeito.defesa, valor: 2),
          ],
        ),
      ];

      final acumulado = CalcularStatsCombatente.calcular(
        conjurador,
        efeitos,
        politica: PoliticaEmpilhamentoEfeito.acumularTudo,
      );
      expect(acumulado.defesa, defesaBase + 7);

      final maior = CalcularStatsCombatente.calcular(
        conjurador,
        efeitos,
        politica: PoliticaEmpilhamentoEfeito.maiorPorFonteMagica,
      );
      expect(maior.defesa, defesaBase + 5);
    });

    testWidgets('MiniFichaCombatenteWidget exibe ▲ na Defesa com Armadura Arcana e reverte ao remover', (tester) async {
      final conjurador = CombatenteJogador.doPersonagem(_criarBardo());
      final defBase = conjurador.defesa;
      const armadura = EfeitoAtivoCombate(
        id: 'arm_1',
        nome: 'Armadura Arcana',
        descricaoEfeito: '+5 Defesa',
        combatenteId: 'bardo_1',
        modificadores: [
          ModificadorStatEfeito(alvo: AlvoStatEfeito.defesa, valor: 5),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MiniFichaCombatenteWidget(
              combatente: conjurador,
              efeitosAtivos: const [armadura],
            ),
          ),
        ),
      );
      expect(find.text('${defBase + 5} ▲'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MiniFichaCombatenteWidget(
              combatente: conjurador,
              efeitosAtivos: const [],
            ),
          ),
        ),
      );
      expect(find.text('$defBase'), findsOneWidget);
      expect(find.text('${defBase + 5} ▲'), findsNothing);
    });
  });
}
