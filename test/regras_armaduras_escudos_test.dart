import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/combate/monstro.dart';
import 'package:t20_creator/domain/entities/equipamento/protecao.dart';
import 'package:t20_creator/domain/entities/personagem/atributos.dart';
import 'package:t20_creator/domain/entities/personagem/classe.dart';
import 'package:t20_creator/domain/entities/personagem/classe_do_personagem.dart';
import 'package:t20_creator/domain/entities/personagem/pericias.dart';
import 'package:t20_creator/domain/entities/personagem/personagem.dart';
import 'package:t20_creator/domain/entities/personagem/proficiencias.dart';
import 'package:t20_creator/domain/repositories/i_personagem_repository.dart';
import 'package:t20_creator/domain/services/ficha_services/calculo_ficha_service.dart';
import 'package:t20_creator/presentation/controllers/combate_controller/combate_cubit.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/ficha_cubit.dart';
import 'package:t20_creator/presentation/screens/ficha/widgets/aba_inventario_view.dart';
import 'package:t20_creator/presentation/screens/ficha/widgets/dialogos_ficha.dart';

class _RepoMem implements IPersonagemRepository {
  @override
  Future<void> excluir(String id) async {}
  @override
  Future<Personagem?> obterPorId(String id) async => null;
  @override
  Future<List<Personagem>> obterTodos() async => const [];
  @override
  Future<void> salvar(Personagem p) async {}
}

Classe _classe(String id, String nome, List<TipoProficiencia> profs) => Classe(
      idClasse: id,
      nome: nome,
      pvInicial: 20,
      pvPorNivel: 5,
      pmInicial: 3,
      pmPorNivel: 3,
      proficiencias: profs,
      periciasFixas: const ['Luta'],
      periciasOpcoes: const [],
      qtdPericiasEscolha: 0,
      descricaoclasse: nome,
    );

const _armaduraCompleta = Protecao(
  key: 'ARMADURA_COMPLETA',
  nome: 'Armadura Completa',
  descricao: 'Armadura pesada',
  precoEmTibares: 3000,
  bonusDefesa: 10,
  penalidadeArmadura: -5,
  espacos: 5,
  tipo: TipoProtecao.armaduraPesada,
);

const _escudoPesado = Protecao(
  key: 'ESCUDO_PESADO',
  nome: 'Escudo Pesado',
  descricao: 'Escudo pesado',
  precoEmTibares: 15,
  bonusDefesa: 2,
  penalidadeArmadura: -2,
  espacos: 2,
  tipo: TipoProtecao.escudoPesado,
  danoAtaque: '1d6',
);

const _perAcrobacia = Pericia(
  key: 'ACROBACIA',
  label: 'Acrobacia',
  atributoChave: 'DES',
  somenteTreinada: false,
  penalidadeArmadura: true,
  descricao: '',
  acoesExecutadas: '',
);
const _perLuta = Pericia(
  key: 'LUTA',
  label: 'Luta',
  atributoChave: 'FOR',
  somenteTreinada: false,
  penalidadeArmadura: false,
  descricao: '',
  acoesExecutadas: '',
);
const _perAtletismo = Pericia(
  key: 'ATLETISMO',
  label: 'Atletismo',
  atributoChave: 'FOR',
  somenteTreinada: false,
  penalidadeArmadura: false,
  descricao: '',
  acoesExecutadas: '',
);

void main() {
  group('Regras de Armaduras & Escudos (Seções 2.2, 3.2, 4.1 e 5.3)', () {
    test('Seção 4.1 & 5.3: penalidade sem proficiência é calculada SEPARADAMENTE por equipamento e sem duplicar', () {
      // Personagem TEM proficiência em Armaduras Pesadas (-5), mas NÃO tem proficiência em Escudos (-2)!
      final p = Personagem(
        id: 'p_sep',
        nome: 'Cavaleiro',
        atributos: {
          'FOR': const Atributo(nome: 'Força', valor: 2),
          'DES': const Atributo(nome: 'Destreza', valor: 2),
          'CON': const Atributo(nome: 'Constituição', valor: 1),
          'INT': const Atributo(nome: 'Inteligência', valor: 0),
          'SAB': const Atributo(nome: 'Sabedoria', valor: 0),
          'CAR': const Atributo(nome: 'Carisma', valor: 0),
        },
        classes: [
          ClasseDoPersonagem(
            classeDefinicao: _classe(
              'cavaleiro',
              'Cavaleiro',
              const [
                TipoProficiencia.armadurasPesadas,
                TipoProficiencia.armasMarciais,
              ],
            ),
            nivel: 1,
          ),
        ],
        armaduraEquipada: _armaduraCompleta, // -5 (COM proficiência)
        escudoEquipado: _escudoPesado, // -2 (SEM proficiência)
      );

      expect(p.armaduraSemProficiencia, isFalse);
      expect(p.escudoSemProficiencia, isTrue);

      // Acrobacia (sofre penalidade convencional): aplica -5 + -2 = 7 (NÃO duplica!)
      expect(p.penalidadeArmaduraParaPericia(_perAcrobacia), 7);

      // Luta (FOR): aplica APENAS -2 do Escudo sem proficiência (NÃO aplica -5 da Armadura Pesada!)
      expect(p.penalidadeArmaduraParaPericia(_perLuta), 2);
      final compLuta = CalculoFichaService.detalharPericia(
        p,
        'LUTA',
        periciaObjeto: _perLuta,
      );
      expect(compLuta.penalidadeArmaduraAplicada, 2);

      // Atletismo fora de natação: apenas -2 (escudo sem prof); em natação: -7 total!
      expect(p.penalidadeArmaduraParaPericia(_perAtletismo), 2);
      expect(
        p.penalidadeArmaduraParaPericia(_perAtletismo, ehNatacao: true),
        7,
      );
    });

    test('Seção 2.2: encerrarDia dormindo de Armadura Pesada aplica Fatigado durante o dia', () async {
      final p = Personagem(
        id: 'p_pes',
        nome: 'Paladino',
        atributos: Personagem.inicial().atributos,
        classes: [
          ClasseDoPersonagem(
            classeDefinicao: _classe(
              'paladino',
              'Paladino',
              const [
                TipoProficiencia.armadurasPesadas,
                TipoProficiencia.escudos,
                TipoProficiencia.armasMarciais,
              ],
            ),
            nivel: 1,
          ),
        ],
        armaduraEquipada: _armaduraCompleta,
      );
      final cubit = FichaCubit(
        personagemInicial: p,
        repository: _RepoMem(),
        debounceDuration: Duration.zero,
      );
      addTearDown(cubit.close);

      await cubit.encerrarDia(dormirComArmaduraPesada: true);
      expect(
        cubit.personagem.efeitosTemporarios
            .any((e) => e.id == 'cond_fatigado_armadura_pesada'),
        isTrue,
      );
    });

    test('Seção 3.2: Golpe com Escudo exige proficiência marcial, não torna escudo arma e suspende Defesa na Arena', () {
      final guerreiro = Personagem(
        id: 'g_esc',
        nome: 'Escudeiro',
        atributos: Personagem.inicial().atributos,
        classes: [
          ClasseDoPersonagem(
            classeDefinicao: _classe(
              'guerreiro',
              'Guerreiro',
              const [
                TipoProficiencia.armasMarciais,
                TipoProficiencia.escudos,
              ],
            ),
            nivel: 1,
          ),
        ],
        pvAtual: 20,
        escudoEquipado: _escudoPesado,
      );
      expect(guerreiro.armaGolpeEscudo, isNotNull);
      expect(guerreiro.armaGolpeEscudo!.dano, '1d6');
      // Escudo NÃO é classificado como arma em `armasEfetivas`
      expect(
        guerreiro.armasEfetivas.any((a) => a.key == 'golpe_escudo'),
        isFalse,
      );

      final heroiComb = Combatente.doPersonagem(guerreiro);
      final orc = CombatenteMonstro.doMonstro(
        const Monstro(
          id: 'o1',
          nome: 'Orc',
          nd: '1',
          pvMax: 25,
          defesa: 12,
          iniciativa: 5,
        ),
        time: TimeCombatente.inimigo,
      );
      final cubit = CombateCubit();
      addTearDown(cubit.close);
      cubit.iniciarCombate(
        [heroiComb, orc],
        posicoesIniciais: {
          heroiComb.id: const Posicao2D(2, 2),
          orc.id: const Posicao2D(3, 2),
        },
        iniciativas: {heroiComb.id: 20, orc.id: 5},
      );

      cubit.executarAtaque(
        defensor: orc,
        arma: guerreiro.armaGolpeEscudo!,
      );
      // Aplicou efeito de 1 rodada suspendendo o bônus do escudo (-2 Def)
      expect(
        cubit.state.efeitosAtivos
            .any((e) => e.id == 'escudo_suspenso_${heroiComb.id}'),
        isTrue,
      );
    });

    testWidgets('AbaInventarioView exibe badges de Armadura Pesada, Sem Proficiência e botão Golpear com Escudo', (tester) async {
      final p = Personagem(
        id: 'p_ui',
        nome: 'Valeros',
        atributos: Personagem.inicial().atributos,
        classes: [
          ClasseDoPersonagem(
            classeDefinicao: _classe(
              'guerreiro',
              'Guerreiro',
              const [
                TipoProficiencia.armasMarciais,
                TipoProficiencia.armadurasPesadas,
              ], // sem proficiência em escudos
            ),
            nivel: 1,
          ),
        ],
        armaduraEquipada: _armaduraCompleta,
        escudoEquipado: _escudoPesado,
      );
      final cubit = FichaCubit(
        personagemInicial: p,
        repository: _RepoMem(),
        debounceDuration: Duration.zero,
      );
      addTearDown(cubit.close);

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<FichaCubit>.value(
            value: cubit,
            child: const Scaffold(body: AbaInventarioView()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final btnGolpe = find.byKey(const Key('btn_golpear_com_escudo'));
      await tester.scrollUntilVisible(
        btnGolpe,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Pesada: sem DES'), findsOneWidget);
      expect(find.textContaining('Sem Proficiência (-2 em FOR/DES)'), findsOneWidget);
      expect(btnGolpe, findsOneWidget);

      final defAntes = cubit.personagem.defesaFinal;
      await tester.tap(btnGolpe);
      await tester.pumpAndSettle();

      // Golpear com Escudo suspendeu os +2 de Defesa do Escudo Pesado na Ficha!
      expect(cubit.personagem.escudoComDefesaSuspensa, isTrue);
      expect(cubit.personagem.defesaFinal, defAntes - 2);
    });

    testWidgets('mostrarModalDescanso exibe switch "Dormiu vestindo Armadura Completa?" e aplica Fatigado ao descansar', (tester) async {
      final p = Personagem(
        id: 'p_desc',
        nome: 'Paladino',
        atributos: Personagem.inicial().atributos,
        classes: [
          ClasseDoPersonagem(
            classeDefinicao: _classe(
              'paladino',
              'Paladino',
              const [TipoProficiencia.armadurasPesadas],
            ),
            nivel: 2,
          ),
        ],
        pvAtual: 10,
        armaduraEquipada: _armaduraCompleta,
      );
      final cubit = FichaCubit(
        personagemInicial: p,
        repository: _RepoMem(),
        debounceDuration: Duration.zero,
      );
      addTearDown(cubit.close);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => mostrarModalDescanso(ctx, cubit, cubit.personagem),
                child: const Text('Abrir Descanso'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir Descanso'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('switch_dormiu_armadura_pesada')),
        findsOneWidget,
      );
      await tester.tap(find.text('Normal (Nível)'));
      await tester.pumpAndSettle();

      expect(
        cubit.personagem.efeitosTemporarios
            .any((e) => e.id == 'cond_fatigado_armadura_pesada'),
        isTrue,
      );
    });
  });
}
