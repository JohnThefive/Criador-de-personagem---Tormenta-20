import 'dart:math';
import 'package:equatable/equatable.dart';
import '../../entities/combate/efeito_ativo_combate.dart';
import '../../entities/habilidades/modelos_habilidade_duracao.dart';
import '../../entities/magia/magia.dart';

/// Dados do conjurador necessários para validar e resolver uma conjuração.
class ContextoConjurador {
  final String conjuradorId;
  final String conjuradorNome;
  final int pmAtual;
  final int nivelPersonagem;
  final int circuloMaximoAcesso;

  /// CONFIRMAR NO LIVRO (T20 JdA): limite de PM por magia (padrão = nível do conjurador).
  final int? limitePmPorMagiaOverride;
  final int redutorCustoPm;

  const ContextoConjurador({
    required this.conjuradorId,
    this.conjuradorNome = 'Conjurador',
    required this.pmAtual,
    required this.nivelPersonagem,
    this.circuloMaximoAcesso = 5,
    this.limitePmPorMagiaOverride,
    this.redutorCustoPm = 0,
  });

  int get limitePmPorMagia =>
      max(1, limitePmPorMagiaOverride ?? nivelPersonagem);
}

/// Diferença entre a magia base e a conjuração resolvida para exibir na prévia da UI.
class DiffResolucaoMagia extends Equatable {
  final String campo;
  final String valorBase;
  final String valorResolvido;
  final bool melhorou;

  const DiffResolucaoMagia({
    required this.campo,
    required this.valorBase,
    required this.valorResolvido,
    this.melhorou = true,
  });

  String get textoFormatado =>
      '${melhorou ? "▲ " : ""}$campo: $valorBase → $valorResolvido';

  @override
  List<Object?> get props => [campo, valorBase, valorResolvido, melhorou];
}

/// Aprimoramento efetivamente escolhido na resolução (com contagem de aplicações).
class AprimoramentoAplicado extends Equatable {
  final String id;
  final String descricao;
  final int custoUnitarioPm;
  final int vezes;

  const AprimoramentoAplicado({
    required this.id,
    required this.descricao,
    required this.custoUnitarioPm,
    required this.vezes,
  });

  int get custoTotalPm => custoUnitarioPm * vezes;

  @override
  List<Object?> get props => [id, descricao, custoUnitarioPm, vezes];
}

/// SNAPSHOT imutável de uma conjuração resolvida.
/// Efeitos ativos, entidades e áreas persistentes guardam este snapshot para manter
/// os valores resolvidos mesmo que o PM ou estado do conjurador mude depois.
class ConjuracaoResolvida extends Equatable {
  final String magiaId;
  final String magiaNome;
  final String conjuradorId;
  final int circulo;
  final int custoPmBase;
  final int custoPmTotal;
  final List<AprimoramentoAplicado> aprimoramentosAplicados;
  final String execucao;
  final String alcance;
  final ModoAlvoMagia modoAlvo;
  final String? formaArea;
  final double? areaMetros;
  final String duracao;
  final String? formulaResultado;
  final bool ehCura;
  final String? tipoDano;
  final List<ModificadorStatEfeito> modificadores;
  final InvocacaoSpec? invocacaoResolvida;
  final bool areaMovel;
  final double alcanceMovimentoAreaMetros;
  final List<DiffResolucaoMagia> diffsVsBase;

  const ConjuracaoResolvida({
    required this.magiaId,
    required this.magiaNome,
    required this.conjuradorId,
    required this.circulo,
    required this.custoPmBase,
    required this.custoPmTotal,
    required this.aprimoramentosAplicados,
    required this.execucao,
    required this.alcance,
    required this.modoAlvo,
    this.formaArea,
    this.areaMetros,
    required this.duracao,
    this.formulaResultado,
    required this.ehCura,
    this.tipoDano,
    required this.modificadores,
    this.invocacaoResolvida,
    this.areaMovel = false,
    this.alcanceMovimentoAreaMetros = 9.0,
    required this.diffsVsBase,
  });

  /// Resumo pronto para o log de combate contendo magia, aprimoramentos e PM gasto.
  String resumoLog(String nomeConjurador) {
    final aprs = aprimoramentosAplicados.isEmpty
        ? ''
        : ' [${aprimoramentosAplicados.map((a) => a.vezes > 1 ? "${a.descricao} (${a.vezes}x)" : a.descricao).join("; ")}]';
    return '✨ $nomeConjurador lançou $magiaNome$aprs — Custo: $custoPmTotal PM.';
  }

  /// Constrói um [EfeitoAtivoCombate] congelado com o snapshot desta conjuração,
  /// derivando automaticamente o tipo de duração a partir da magia/aprimoramentos resolvidos.
  EfeitoAtivoCombate criarEfeitoAtivo({
    required String id,
    required String alvoId,
  }) {
    final parsed = interpretarDuracao(duracao);
    return EfeitoAtivoCombate(
      id: id,
      nome: magiaNome,
      descricaoEfeito: diffsVsBase.isEmpty
          ? 'Efeito de $magiaNome'
          : diffsVsBase.map((d) => d.textoFormatado).join(' • '),
      combatenteId: alvoId,
      conjuradorId: conjuradorId,
      duracaoTipo: parsed.tipo,
      unidadeDuracao: parsed.unidade,
      rodadasRestantes: parsed.rodadas,
      origem: 'Magia ($magiaNome)',
      modificadores: List<ModificadorStatEfeito>.unmodifiable(modificadores),
      conjuracaoSnapshot: this,
    );
  }

  static ({TipoDuracao tipo, UnidadeDuracao unidade, int rodadas})
      interpretarDuracao(String raw) {
    final n = raw.trim().toLowerCase();
    if (n.contains('cena')) {
      return (tipo: TipoDuracao.cena, unidade: UnidadeDuracao.outra, rodadas: 0);
    }
    if (n.contains('dia')) {
      return (tipo: TipoDuracao.definida, unidade: UnidadeDuracao.dia, rodadas: 1);
    }
    if (n.contains('sustentad')) {
      return (
        tipo: TipoDuracao.sustentada,
        unidade: UnidadeDuracao.outra,
        rodadas: 0,
      );
    }
    if (n.contains('permanente')) {
      return (
        tipo: TipoDuracao.permanente,
        unidade: UnidadeDuracao.outra,
        rodadas: 0,
      );
    }
    if (n.contains('instant')) {
      return (
        tipo: TipoDuracao.instantanea,
        unidade: UnidadeDuracao.outra,
        rodadas: 0,
      );
    }
    final match = RegExp(r'(\d+)').firstMatch(n);
    final qtd = match != null ? int.tryParse(match.group(1)!) ?? 1 : 1;
    return (
      tipo: TipoDuracao.definida,
      unidade: UnidadeDuracao.rodada,
      rodadas: max(1, qtd),
    );
  }

  @override
  List<Object?> get props => [
        magiaId,
        magiaNome,
        conjuradorId,
        circulo,
        custoPmBase,
        custoPmTotal,
        aprimoramentosAplicados,
        execucao,
        alcance,
        modoAlvo,
        formaArea,
        areaMetros,
        duracao,
        formulaResultado,
        ehCura,
        tipoDano,
        modificadores,
        invocacaoResolvida,
        areaMovel,
        alcanceMovimentoAreaMetros,
        diffsVsBase,
      ];
}

/// Saída completa da resolução pura: snapshot + status de validação + motivos de bloqueio.
class ResultadoResolucaoMagia {
  final ConjuracaoResolvida conjuracao;
  final bool valido;
  final List<String> motivosBloqueioConfirmacao;
  final Map<String, String> bloqueiosPorAprimoramento;

  const ResultadoResolucaoMagia({
    required this.conjuracao,
    required this.valido,
    required this.motivosBloqueioConfirmacao,
    required this.bloqueiosPorAprimoramento,
  });
}

/// Função pura: resolver(magia, aprimoramentos, conjurador) -> conjuração resolvida.
class ResolverMagiaService {
  const ResolverMagiaService._();

  static const Map<int, int> _custoPmPorCirculo = {
    1: 1,
    2: 3,
    3: 6,
    4: 10,
    5: 15,
  };

  static int custoBasePorCirculo(int circulo) =>
      _custoPmPorCirculo[circulo] ?? 1;

  static ResultadoResolucaoMagia resolver({
    required Magia magia,
    required Map<String, int> aprimoramentosSelecionados,
    required ContextoConjurador conjurador,
  }) {
    final aprPorId = {for (final a in magia.aprimoramentos) a.id: a};

    // Normaliza seleções válidas (> 0)
    final selecionados = <AprimoramentoMagia, int>{};
    for (final entry in aprimoramentosSelecionados.entries) {
      if (entry.value <= 0) continue;
      final apr = aprPorId[entry.key];
      if (apr != null) selecionados[apr] = entry.value;
    }

    // Truque zera o custo base se selecionado sem outros aprimoramentos pagos
    final temTruque = selecionados.keys.any((a) => a.isTruque);
    final custoBase = temTruque ? 0 : custoBasePorCirculo(magia.circulo);
    final somaAprimoramentosPm = selecionados.entries.fold<int>(
      0,
      (acc, e) => acc + (e.key.custoAdicionalPM * e.value),
    );
    final custoBruto = custoBase + somaAprimoramentosPm;
    final custoTotal = temTruque
        ? max(0, custoBruto - conjurador.redutorCustoPm)
        : max(1, custoBruto - conjurador.redutorCustoPm);

    // 1. Validações da seleção atual
    final motivosConfirmacao = <String>[];
    final idsSelecionados = selecionados.keys.map((a) => a.id).toSet();

    if (custoTotal > conjurador.pmAtual) {
      motivosConfirmacao.add(
        'PM insuficiente: requer $custoTotal PM, você possui ${conjurador.pmAtual} PM.',
      );
    }
    if (custoTotal > conjurador.limitePmPorMagia) {
      motivosConfirmacao.add(
        'Excede o limite de PM por magia (${conjurador.limitePmPorMagia} PM; total selecionado: $custoTotal PM).',
      );
    }

    for (final entry in selecionados.entries) {
      final apr = entry.key;
      final vezes = entry.value;
      if (apr.maxAplicacoes != null && vezes > apr.maxAplicacoes!) {
        motivosConfirmacao.add(
          '${apr.descricao}: máximo de ${apr.maxAplicacoes} aplicação(ões).',
        );
      }
      if (apr.circuloMinimo != null &&
          conjurador.circuloMaximoAcesso < apr.circuloMinimo!) {
        motivosConfirmacao.add(
          '${apr.descricao}: requer acesso ao ${apr.circuloMinimo}º círculo.',
        );
      }
      for (final incId in apr.incompativeisIds) {
        if (idsSelecionados.contains(incId)) {
          motivosConfirmacao.add(
            'Aprimoramentos incompatíveis marcados juntos: "${apr.id}" e "$incId".',
          );
        }
      }
      for (final reqId in apr.requerAprimoramentoIds) {
        if (!idsSelecionados.contains(reqId)) {
          motivosConfirmacao.add(
            '${apr.descricao}: requer o aprimoramento "$reqId".',
          );
        }
      }
    }

    // 2. Bloqueios por aprimoramento (explica na UI por que cada opção está bloqueada)
    final bloqueiosPorApr = <String, String>{};
    for (final apr in magia.aprimoramentos) {
      final qtdAtual = aprimoramentosSelecionados[apr.id] ?? 0;
      if (apr.circuloMinimo != null &&
          conjurador.circuloMaximoAcesso < apr.circuloMinimo!) {
        bloqueiosPorApr[apr.id] = 'Requer ${apr.circuloMinimo}º círculo.';
        continue;
      }
      final conflito = apr.incompativeisIds
          .where((id) => idsSelecionados.contains(id) && id != apr.id)
          .firstOrNull;
      if (conflito != null) {
        bloqueiosPorApr[apr.id] = 'Incompatível com "$conflito".';
        continue;
      }
      final faltandoReq = apr.requerAprimoramentoIds
          .where((id) => !idsSelecionados.contains(id))
          .firstOrNull;
      if (faltandoReq != null) {
        bloqueiosPorApr[apr.id] = 'Requer "$faltandoReq".';
        continue;
      }
      if (apr.maxAplicacoes != null && qtdAtual >= apr.maxAplicacoes!) {
        bloqueiosPorApr[apr.id] =
            'Limite de ${apr.maxAplicacoes} aplicação(ões) atingido.';
        continue;
      }
      final custoSeAdicionar = custoTotal + apr.custoAdicionalPM;
      if (custoSeAdicionar > conjurador.limitePmPorMagia) {
        bloqueiosPorApr[apr.id] =
            'Excederia o limite de ${conjurador.limitePmPorMagia} PM por magia.';
      } else if (custoSeAdicionar > conjurador.pmAtual) {
        bloqueiosPorApr[apr.id] =
            'PM insuficiente (restam ${conjurador.pmAtual} PM).';
      }
    }

    // 3. Execução determinística das operações em 3 fases (Estrutural -> Aditiva -> Multiplicativa)
    final filaOps = <({OperacaoAprimoramento op, int ordemSeq})>[];
    int seq = 0;
    for (final entry in selecionados.entries) {
      for (int i = 0; i < entry.value; i++) {
        for (final op in entry.key.operacoes) {
          filaOps.add((op: op, ordemSeq: seq++));
        }
      }
    }
    filaOps.sort((a, b) {
      final f = a.op.tipo.fase.compareTo(b.op.tipo.fase);
      if (f != 0) return f;
      final p = a.op.prioridade.compareTo(b.op.prioridade);
      if (p != 0) return p;
      return a.ordemSeq.compareTo(b.ordemSeq);
    });

    // Estado inicial = magia base
    String execucao = magia.execucao.tipo;
    String alcance = magia.alcance.tipo;
    ModoAlvoMagia modoAlvo = magia.modoAlvoInferido;
    String? formaArea = magia.efeito.formaArea;
    double? areaMetros = magia.efeito.tamanhoMetros;
    String duracao = magia.duracao.tipo;
    bool ehCura = magia.ehCuraBase;
    String? tipoDano = magia.tipoDanoBase;
    _ExpressaoDados? expr = _ExpressaoDados.tryParse(magia.formulaBase);
    final mods = List<ModificadorStatEfeito>.from(magia.modificadoresBase);
    InvocacaoSpec? invocacao = magia.invocacaoBase;
    bool areaMovel = false;
    double alcanceMovimentoAreaMetros = 9.0;

    for (final item in filaOps) {
      final op = item.op;
      switch (op.tipo) {
        case TipoOperacaoAprimoramento.substituirModoAlvo:
          final novo = ModoAlvoMagia.fromString(op.valorTexto);
          if (novo != null) modoAlvo = novo;
          break;
        case TipoOperacaoAprimoramento.substituirAlcance:
          if (op.valorTexto != null && op.valorTexto!.isNotEmpty) {
            alcance = op.valorTexto!;
          }
          break;
        case TipoOperacaoAprimoramento.substituirDuracao:
          if (op.valorTexto != null && op.valorTexto!.isNotEmpty) {
            duracao = op.valorTexto!;
          }
          break;
        case TipoOperacaoAprimoramento.substituirExecucao:
          if (op.valorTexto != null && op.valorTexto!.isNotEmpty) {
            execucao = op.valorTexto!;
          }
          break;
        case TipoOperacaoAprimoramento.ativarVariante:
          if (op.ehCura != null) ehCura = op.ehCura!;
          if (op.tipoDano != null) tipoDano = op.tipoDano;
          break;
        case TipoOperacaoAprimoramento.somarDados:
          final delta = _ExpressaoDados.tryParse(op.valorTexto);
          if (delta != null) {
            expr = expr == null ? delta : expr.somar(delta);
          }
          break;
        case TipoOperacaoAprimoramento.somarBonus:
          final bonus = op.valorNumerico?.round() ??
              int.tryParse(op.valorTexto ?? '') ??
              0;
          if (bonus != 0) {
            expr = (expr ?? const _ExpressaoDados(qtd: 0, faces: 0, bonus: 0))
                .somarBonus(bonus);
          }
          break;
        case TipoOperacaoAprimoramento.alterarAreaMetros:
          if (op.valorNumerico != null) {
            areaMetros = (areaMetros ?? 0) + op.valorNumerico!;
          }
          break;
        case TipoOperacaoAprimoramento.adicionarModificador:
          if (op.modificador != null) {
            mods.add(op.modificador!);
          }
          break;
        case TipoOperacaoAprimoramento.alterarInvocacao:
          if (invocacao != null) {
            invocacao = invocacao.copyWith(
              nome: op.novoNomeInvocacao ?? invocacao.nome,
              pvMax: invocacao.pvMax + op.deltaPvInvocacao,
              defesa: invocacao.defesa + op.deltaDefesaInvocacao,
              bonusAtaque: invocacao.bonusAtaque + op.deltaAtaqueInvocacao,
              dano: op.novaFormulaDanoInvocacao ?? invocacao.dano,
            );
          }
          break;
        case TipoOperacaoAprimoramento.criarAreaMovel:
          areaMovel = true;
          alcanceMovimentoAreaMetros = op.valorNumerico ?? 9.0;
          break;
        case TipoOperacaoAprimoramento.multiplicarTotal:
          final mult = op.valorNumerico ?? 1.0;
          if (expr != null && mult > 0) {
            expr = expr.multiplicar(mult);
          }
          break;
      }
    }

    // 4. Diffs base -> resolvido para prévia na UI (▲)
    final diffs = <DiffResolucaoMagia>[];
    final formulaFinal = expr?.formatar();
    if (magia.formulaBase != null &&
        formulaFinal != null &&
        formulaFinal != magia.formulaBase) {
      diffs.add(
        DiffResolucaoMagia(
          campo: ehCura ? 'Cura' : 'Dano',
          valorBase: magia.formulaBase!,
          valorResolvido: formulaFinal,
        ),
      );
    }
    if (alcance != magia.alcance.tipo) {
      diffs.add(
        DiffResolucaoMagia(
          campo: 'Alcance',
          valorBase: magia.alcance.tipo,
          valorResolvido: alcance,
        ),
      );
    }
    if (modoAlvo != magia.modoAlvoInferido) {
      diffs.add(
        DiffResolucaoMagia(
          campo: 'Alvo',
          valorBase: magia.modoAlvoInferido.rotulo,
          valorResolvido: modoAlvo.rotulo,
        ),
      );
    }
    if (duracao != magia.duracao.tipo) {
      diffs.add(
        DiffResolucaoMagia(
          campo: 'Duração',
          valorBase: magia.duracao.tipo,
          valorResolvido: duracao,
        ),
      );
    }
    if (execucao != magia.execucao.tipo) {
      diffs.add(
        DiffResolucaoMagia(
          campo: 'Execução',
          valorBase: magia.execucao.tipo,
          valorResolvido: execucao,
        ),
      );
    }
    if (areaMetros != magia.efeito.tamanhoMetros && areaMetros != null) {
      diffs.add(
        DiffResolucaoMagia(
          campo: 'Área',
          valorBase: '${magia.efeito.tamanhoMetros ?? 0}m',
          valorResolvido: '${areaMetros}m',
        ),
      );
    }
    // Diff agregado de modificadores (ex.: Defesa +5 -> +7)
    final somaBaseMods = _agregarMods(magia.modificadoresBase);
    final somaFinalMods = _agregarMods(mods);
    for (final alvo in {...somaBaseMods.keys, ...somaFinalMods.keys}) {
      final b = somaBaseMods[alvo] ?? 0;
      final f = somaFinalMods[alvo] ?? 0;
      if (b != f) {
        diffs.add(
          DiffResolucaoMagia(
            campo: alvo,
            valorBase: '${b >= 0 ? "+" : ""}$b',
            valorResolvido: '${f >= 0 ? "+" : ""}$f',
            melhorou: f > b,
          ),
        );
      }
    }

    // Diff da invocação (ex.: Conjurar Monstro aprimorado)
    if (magia.invocacaoBase != null && invocacao != null) {
      final b = magia.invocacaoBase!;
      if (invocacao.pvMax != b.pvMax) {
        diffs.add(
          DiffResolucaoMagia(
            campo: 'Invocação PV',
            valorBase: '${b.pvMax}',
            valorResolvido: '${invocacao.pvMax}',
          ),
        );
      }
      if (invocacao.defesa != b.defesa) {
        diffs.add(
          DiffResolucaoMagia(
            campo: 'Invocação Defesa',
            valorBase: '${b.defesa}',
            valorResolvido: '${invocacao.defesa}',
          ),
        );
      }
      if (invocacao.dano != b.dano) {
        diffs.add(
          DiffResolucaoMagia(
            campo: 'Invocação Dano',
            valorBase: b.dano,
            valorResolvido: invocacao.dano,
          ),
        );
      }
    }

    if (areaMovel) {
      diffs.add(
        DiffResolucaoMagia(
          campo: 'Área Móvel',
          valorBase: 'Fixa',
          valorResolvido: 'Móvel (${alcanceMovimentoAreaMetros.toStringAsFixed(0)}m)',
        ),
      );
    }

    final snapshot = ConjuracaoResolvida(
      magiaId: magia.id,
      magiaNome: magia.nome,
      conjuradorId: conjurador.conjuradorId,
      circulo: magia.circulo,
      custoPmBase: custoBase,
      custoPmTotal: custoTotal,
      aprimoramentosAplicados: selecionados.entries
          .map(
            (e) => AprimoramentoAplicado(
              id: e.key.id,
              descricao: e.key.descricao,
              custoUnitarioPm: e.key.custoAdicionalPM,
              vezes: e.value,
            ),
          )
          .toList(growable: false),
      execucao: execucao,
      alcance: alcance,
      modoAlvo: modoAlvo,
      formaArea: formaArea,
      areaMetros: areaMetros,
      duracao: duracao,
      formulaResultado: formulaFinal,
      ehCura: ehCura,
      tipoDano: tipoDano,
      modificadores: List<ModificadorStatEfeito>.unmodifiable(mods),
      invocacaoResolvida: invocacao,
      areaMovel: areaMovel,
      alcanceMovimentoAreaMetros: alcanceMovimentoAreaMetros,
      diffsVsBase: List<DiffResolucaoMagia>.unmodifiable(diffs),
    );

    return ResultadoResolucaoMagia(
      conjuracao: snapshot,
      valido: motivosConfirmacao.isEmpty,
      motivosBloqueioConfirmacao: List<String>.unmodifiable(motivosConfirmacao),
      bloqueiosPorAprimoramento: Map<String, String>.unmodifiable(bloqueiosPorApr),
    );
  }

  static Map<String, int> _agregarMods(List<ModificadorStatEfeito> mods) {
    final mapa = <String, int>{};
    for (final m in mods) {
      final k = m.alvo == AlvoStatEfeito.pericia
          ? (m.periciaChave ?? 'Perícia')
          : m.alvo.name;
      mapa[k] = (mapa[k] ?? 0) + m.valor;
    }
    return mapa;
  }
}

class _ExpressaoDados {
  static final _regex = RegExp(r'^(\d+)[dD](\d+)(?:\s*([+-])\s*(\d+))?$');
  final int qtd;
  final int faces;
  final int bonus;

  const _ExpressaoDados({
    required this.qtd,
    required this.faces,
    required this.bonus,
  });

  static _ExpressaoDados? tryParse(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final m = _regex.firstMatch(raw.trim());
    if (m == null) return null;
    final qtd = int.parse(m.group(1)!);
    final faces = int.parse(m.group(2)!);
    int bonus = 0;
    if (m.group(3) != null && m.group(4) != null) {
      bonus = (m.group(3) == '-' ? -1 : 1) * int.parse(m.group(4)!);
    }
    return _ExpressaoDados(qtd: qtd, faces: faces, bonus: bonus);
  }

  _ExpressaoDados somar(_ExpressaoDados outro) {
    if (faces == outro.faces || faces == 0) {
      return _ExpressaoDados(
        qtd: qtd + outro.qtd,
        faces: outro.faces,
        bonus: bonus + outro.bonus,
      );
    }
    return _ExpressaoDados(
      qtd: qtd + outro.qtd,
      faces: faces,
      bonus: bonus + outro.bonus,
    );
  }

  _ExpressaoDados somarBonus(int delta) =>
      _ExpressaoDados(qtd: qtd, faces: faces, bonus: bonus + delta);

  _ExpressaoDados multiplicar(double fator) => _ExpressaoDados(
        qtd: (qtd * fator).round(),
        faces: faces,
        bonus: (bonus * fator).round(),
      );

  String formatar() {
    final base = qtd > 0 && faces > 0 ? '${qtd}d$faces' : '';
    if (bonus == 0) return base.isEmpty ? '0' : base;
    if (base.isEmpty) return '$bonus';
    return bonus > 0 ? '$base+$bonus' : '$base$bonus';
  }
}
