import 'package:equatable/equatable.dart';
import '../habilidades/modelos_habilidade_duracao.dart';
import '../../services/combate_services/resolver_magia_service.dart';

/// Política de empilhamento de bônus de efeitos ativos.
/// CONFIRMAR NO LIVRO (T20 JdA): bônus de fontes mágicas acumulam ou aplica-se apenas o maior?
enum PoliticaEmpilhamentoEfeito {
  acumularTudo,
  maiorPorFonteMagica,
}

/// Estatística alvo de um modificador de efeito ativo em combate.
enum AlvoStatEfeito {
  defesa,
  ataque,
  dano,
  deslocamento,
  cd,
  rd,
  forca,
  destreza,
  constituicao,
  inteligencia,
  sabedoria,
  carisma,
  luta,
  pontaria,
  fortitude,
  reflexos,
  vontade,
  pericia,
}

/// Modificador declarativo aplicado por um [EfeitoAtivoCombate] sobre uma estatística.
class ModificadorStatEfeito extends Equatable {
  final AlvoStatEfeito alvo;
  final int valor;
  final String? periciaChave;

  const ModificadorStatEfeito({
    required this.alvo,
    required this.valor,
    this.periciaChave,
  });

  String get rotuloCurto {
    final sinal = valor > 0 ? '+' : '';
    final nome = switch (alvo) {
      AlvoStatEfeito.defesa => 'Def',
      AlvoStatEfeito.ataque => 'Atq',
      AlvoStatEfeito.dano => 'Dano',
      AlvoStatEfeito.deslocamento => 'Desl',
      AlvoStatEfeito.cd => 'CD',
      AlvoStatEfeito.rd => 'RD',
      AlvoStatEfeito.forca => 'FOR',
      AlvoStatEfeito.destreza => 'DES',
      AlvoStatEfeito.constituicao => 'CON',
      AlvoStatEfeito.inteligencia => 'INT',
      AlvoStatEfeito.sabedoria => 'SAB',
      AlvoStatEfeito.carisma => 'CAR',
      AlvoStatEfeito.luta => 'Luta',
      AlvoStatEfeito.pontaria => 'Pont',
      AlvoStatEfeito.fortitude => 'Fort',
      AlvoStatEfeito.reflexos => 'Ref',
      AlvoStatEfeito.vontade => 'Von',
      AlvoStatEfeito.pericia => periciaChave ?? 'Perícia',
    };
    return '$sinal$valor $nome';
  }

  @override
  List<Object?> get props => [alvo, valor, periciaChave];
}

/// Representa um efeito ou magia ativa no combatente sob o sistema de honestidade.
class EfeitoAtivoCombate extends Equatable {
  final String id;
  final String nome;
  final String descricaoEfeito;
  final int bonusAtaque;
  final int bonusDano;
  final int rodadasRestantes;
  final String combatenteId;
  final String? conjuradorId;
  final TipoDuracao duracaoTipo;
  final UnidadeDuracao unidadeDuracao;
  final int custoManutencaoPm;
  final String origem;
  final String fonteEmpilhamento;
  final List<ModificadorStatEfeito> modificadores;
  final ConjuracaoResolvida? conjuracaoSnapshot;

  const EfeitoAtivoCombate({
    required this.id,
    required this.nome,
    required this.descricaoEfeito,
    this.bonusAtaque = 0,
    this.bonusDano = 0,
    this.rodadasRestantes = 10,
    required this.combatenteId,
    this.conjuradorId,
    this.duracaoTipo = TipoDuracao.definida,
    this.unidadeDuracao = UnidadeDuracao.rodada,
    this.custoManutencaoPm = 0,
    this.origem = 'Magia',
    this.fonteEmpilhamento = 'magia',
    this.modificadores = const [],
    this.conjuracaoSnapshot,
  });

  /// Rótulo amigável de duração exibido na UI para o efeito ativo.
  String get rotuloDuracao {
    return switch (duracaoTipo) {
      TipoDuracao.instantanea => 'Instantânea',
      TipoDuracao.cena => 'Fim da cena',
      TipoDuracao.sustentada =>
        custoManutencaoPm > 0 ? 'Sustentada ($custoManutencaoPm PM)' : 'Sustentada',
      TipoDuracao.permanente => 'Permanente',
      TipoDuracao.definida => switch (unidadeDuracao) {
          UnidadeDuracao.rodada =>
            '$rodadasRestantes ${rodadasRestantes == 1 ? "rodada" : "rodadas"}',
          UnidadeDuracao.dia => 'Fim do dia',
          UnidadeDuracao.hora => '$rodadasRestantes h',
          UnidadeDuracao.minuto => '$rodadasRestantes min',
          UnidadeDuracao.outra => 'Definida',
        },
    };
  }

  /// Lista unificada de modificadores (retrocompatível com [bonusAtaque] e [bonusDano]).
  List<ModificadorStatEfeito> get todosModificadores => [
        if (bonusAtaque != 0)
          ModificadorStatEfeito(alvo: AlvoStatEfeito.ataque, valor: bonusAtaque),
        if (bonusDano != 0)
          ModificadorStatEfeito(alvo: AlvoStatEfeito.dano, valor: bonusDano),
        ...modificadores,
      ];

  @override
  List<Object?> get props => [
        id,
        nome,
        descricaoEfeito,
        bonusAtaque,
        bonusDano,
        rodadasRestantes,
        combatenteId,
        conjuradorId,
        duracaoTipo,
        unidadeDuracao,
        custoManutencaoPm,
        origem,
        fonteEmpilhamento,
        modificadores,
        conjuracaoSnapshot,
      ];

  EfeitoAtivoCombate copyWith({
    String? id,
    String? nome,
    String? descricaoEfeito,
    int? bonusAtaque,
    int? bonusDano,
    int? rodadasRestantes,
    String? combatenteId,
    String? conjuradorId,
    TipoDuracao? duracaoTipo,
    UnidadeDuracao? unidadeDuracao,
    int? custoManutencaoPm,
    String? origem,
    String? fonteEmpilhamento,
    List<ModificadorStatEfeito>? modificadores,
    ConjuracaoResolvida? conjuracaoSnapshot,
  }) {
    return EfeitoAtivoCombate(
      id: id ?? this.id,
      nome: nome ?? this.nome,
      descricaoEfeito: descricaoEfeito ?? this.descricaoEfeito,
      bonusAtaque: bonusAtaque ?? this.bonusAtaque,
      bonusDano: bonusDano ?? this.bonusDano,
      rodadasRestantes: rodadasRestantes ?? this.rodadasRestantes,
      combatenteId: combatenteId ?? this.combatenteId,
      conjuradorId: conjuradorId ?? this.conjuradorId,
      duracaoTipo: duracaoTipo ?? this.duracaoTipo,
      unidadeDuracao: unidadeDuracao ?? this.unidadeDuracao,
      custoManutencaoPm: custoManutencaoPm ?? this.custoManutencaoPm,
      origem: origem ?? this.origem,
      fonteEmpilhamento: fonteEmpilhamento ?? this.fonteEmpilhamento,
      modificadores: modificadores ?? this.modificadores,
      conjuracaoSnapshot: conjuracaoSnapshot ?? this.conjuracaoSnapshot,
    );
  }
}
