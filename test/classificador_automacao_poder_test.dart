import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:t20_creator/domain/entities/personagem/classe.dart';
import 'package:t20_creator/domain/entities/personagem/classe_do_personagem.dart';
import 'package:t20_creator/domain/entities/personagem/personagem.dart';
import 'package:t20_creator/domain/entities/personagem/poder.dart';
import 'package:t20_creator/domain/repositories/i_personagem_repository.dart';
import 'package:t20_creator/domain/services/powers_service/classificador_automacao_poder.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/ficha_cubit.dart';
import 'package:t20_creator/presentation/screens/ficha/widgets/aba_habilidades_view.dart';
import 'package:t20_creator/presentation/widgets/selo_automacao_poder.dart';

class _MemRepo implements IPersonagemRepository {
  Personagem? salvo;
  @override
  Future<void> salvar(Personagem p) async => salvo = p;
  @override
  Future<List<Personagem>> obterTodos() async => salvo == null ? [] : [salvo!];
  @override
  Future<Personagem?> obterPorId(String id) async => salvo;
  @override
  Future<void> excluir(String id) async => salvo = null;
}

void main() {
  group('ClassificadorAutomacaoPoder', () {
    test('classifica corretamente Automático, Ativável e Manual', () {
      const vitalidade = Poder(
        key: 'vitalidade',
        nome: 'Vitalidade',
        descricao: '+1 PV por nível e +2 em Fortitude.',
      );
      const acuidade = Poder(
        key: 'acuidade_com_arma',
        nome: 'Acuidade com Arma',
        descricao: 'Usa DES no ataque e dano com armas leves/ágeis.',
      );
      const ataquePoderoso = Poder(
        key: 'ataque_poderoso',
        nome: 'Ataque Poderoso',
        descricao: '-2 no ataque para +5 no dano corpo a corpo.',
      );
      const julgamento = Poder(
        key: 'julgamento_divino_iluminacao',
        nome: 'Julgamento Divino: Iluminação',
        descricao: 'Gasta 2 PM para marcar inimigo.',
      );
      const escriba = Poder(
        key: 'escriba_arcano',
        nome: 'Escriba Arcano',
        descricao: 'Copia pergaminhos no grimório pagando T\$ 250 por PM.',
      );
      const aumentoAtributo = Poder(
        key: 'aumento_de_atributo',
        nome: 'Aumento de Atributo',
        descricao: 'Você recebe +1 em um atributo.',
        hookTier: HookTier.customHandler,
        hooks: [
          {'hook': 'custom_handler', 'handler': 'aumento_de_atributo'},
        ],
      );

      expect(
        ClassificadorAutomacaoPoder.classificar(vitalidade),
        StatusAutomacaoPoder.automatico,
      );
      expect(
        ClassificadorAutomacaoPoder.classificar(acuidade),
        StatusAutomacaoPoder.automatico,
      );
      expect(
        ClassificadorAutomacaoPoder.classificar(ataquePoderoso),
        StatusAutomacaoPoder.ativavel,
      );
      expect(
        ClassificadorAutomacaoPoder.classificar(julgamento),
        StatusAutomacaoPoder.ativavel,
      );
      expect(
        ClassificadorAutomacaoPoder.classificar(escriba),
        StatusAutomacaoPoder.manual,
      );
      expect(
        ClassificadorAutomacaoPoder.classificar(aumentoAtributo),
        StatusAutomacaoPoder.manual,
      );
    });
  });

  group('SeloAutomacaoPoder e filtro na AbaHabilidadesView', () {
    testWidgets('exibe selos e filtra poderes manuais na ficha', (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 820));
      const pAuto = Poder(
        key: 'vitalidade',
        nome: 'Vitalidade',
        descricao: '+1 PV por nível.',
      );
      const pAtiv = Poder(
        key: 'ataque_poderoso',
        nome: 'Ataque Poderoso',
        descricao: '-2 no ataque para +5 no dano.',
      );
      const pManual = Poder(
        key: 'escriba_arcano',
        nome: 'Escriba Arcano',
        descricao: 'Copia pergaminhos.',
      );

      final personagem = Personagem(
        id: 'p_badge_test',
        nome: 'Valeros',
        atributos: Personagem.inicial().atributos,
        classes: [
          ClasseDoPersonagem(
            classeDefinicao: const Classe(
              idClasse: 'guerreiro',
              nome: 'Guerreiro',
              pvInicial: 20,
              pvPorNivel: 5,
              pmInicial: 3,
              pmPorNivel: 3,
              descricaoclasse: 'Combatente versátil.',
              qtdPericiasEscolha: 2,
              periciasFixas: ['Luta', 'Fortitude'],
              periciasOpcoes: [],
              proficiencias: [],
            ),
            nivel: 2,
            poderesEscolhidos: const [pManual],
          ),
        ],
        poderesGerais: const [pAuto, pAtiv],
      );

      final cubit = FichaCubit(
        personagemInicial: personagem,
        repository: _MemRepo(),
        debounceDuration: Duration.zero,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<FichaCubit>.value(
            value: cubit,
            child: const Scaffold(body: AbaHabilidadesView()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SeloAutomacaoPoder), findsNWidgets(3));
      expect(find.text('Todos (3)'), findsOneWidget);
      expect(find.text('Auto na ficha (1)'), findsOneWidget);
      expect(find.text('Ativar na ficha (1)'), findsOneWidget);
      expect(find.text('Ajuste manual (1)'), findsOneWidget);

      final chipManual = find.byKey(const Key('filtro_automacao_manual'));
      await tester.ensureVisible(chipManual);
      await tester.pumpAndSettle();
      await tester.tap(chipManual);
      await tester.pumpAndSettle();

      expect(find.text('Escriba Arcano'), findsOneWidget);
      expect(find.text('Vitalidade'), findsNothing);
      expect(find.text('Ataque Poderoso'), findsNothing);

      await cubit.close();
    });
  });
}
