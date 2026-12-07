import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/combate/monstro.dart';
import 'package:t20_creator/domain/entities/combate/tipo_acao.dart';
import 'package:t20_creator/domain/entities/entidade_sessao_lan/sessao_lan_modelos.dart';
import 'package:t20_creator/domain/entities/equipamento/arma.dart';
import 'package:t20_creator/domain/entities/magia/magia.dart';
import 'package:t20_creator/domain/entities/mestre/modelos_mestre.dart';
import 'package:t20_creator/domain/entities/personagem/personagem.dart';
import 'package:t20_creator/domain/services/combate_services/classificador_magia_combate.dart';
import 'package:t20_creator/domain/services/combate_services/motor_ataque_generico_service.dart';
import 'package:t20_creator/domain/services/combate_services/motor_reacao_service.dart';
import 'package:t20_creator/domain/services/combate_services/seletor_alvo_magia_service.dart';
import 'package:t20_creator/domain/services/data_services/call_magias.dart';
import 'package:t20_creator/domain/services/ficha_services/calculo_ficha_service.dart';
import 'package:t20_creator/presentation/controllers/combate_controller/combate_state.dart';
import 'package:t20_creator/presentation/controllers/ficha_controller/ficha_state.dart';
import 'package:t20_creator/presentation/controllers/mestre_controller/mestre_state.dart';

import '../../domain/entities/contexto_tatico.dart';
import '../../domain/entities/erro_agente.dart';

/// Constrói [ContextoTaticoTurno] puro a partir de Arena Solo, Mesa do Mestre
/// (restrita a [VisaoMestre]) ou Sessão LAN do Jogador (apenas visão sanitizada).
class ContextoTaticoBuilder {
  ContextoTaticoBuilder._();

  /// RF-IA5 (Arena Solo): traduz [CombateState] para o [TaticoPlanner].
  static ContextoTaticoTurno deArena(CombateState state) {
    final atual = state.combatenteAtual;
    if (atual == null || !state.combateIniciado) {
      throw const ErroAgente(
        tipo: TipoErroAgente.estadoInvalido,
        mensagemUsuario: 'Inicie o combate na Arena antes de pedir sugestões.',
      );
    }

    final efeitosAtivosAtorLower = state.efeitosAtivos
        .where((e) => e.combatenteId == atual.id)
        .map((e) => e.nome.toLowerCase())
        .toSet();

    final combatentes = <CombatenteTaticoSnapshot>[];
    for (final c in state.filaIniciativa) {
      final pos = state.posicoesCombatentes[c.id];
      if (pos == null) continue;
      final ehAliado = c.time == atual.time;
      final ehAtor = c.id == atual.id;
      final fichaHeroi = c is CombatenteJogador ? c.ficha : null;
      final reacoesInfo = (ehAtor && fichaHeroi != null)
          ? _reacoesDePersonagem(fichaHeroi, pmAtual: c.pmAtual)
          : (resumos: const <String>[], pmReserva: 0);

      combatentes.add(
        CombatenteTaticoSnapshot(
          id: c.id,
          nome: c.nome,
          ehAliadoDoAtor: ehAliado,
          posicao: pos,
          tamanhoQuadrados: c.tamanhoQuadrados,
          pvAtual: c.pvAtual,
          pvMax: c.pvMax,
          pmAtual: c.pmAtual,
          pmMax: c.pmMax,
          defesa: c.defesa,
          deslocamentoMetros: c.deslocamentoMetros,
          nivelTotal: fichaHeroi?.nivelPersonagem ?? 1,
          condicoesAtivas: c.condicoesAtivas.map((e) => e.name).toList(),
          ataques: ehAtor
              ? (fichaHeroi != null
                    ? _ataquesDePersonagem(fichaHeroi, pmAtual: c.pmAtual)
                    : _ataquesDeCombatente(c))
              : const [],
          habilidades: ehAtor
              ? (fichaHeroi != null
                    ? _magiasDePersonagem(
                        fichaHeroi,
                        pmAtual: c.pmAtual,
                        nomesEfeitosAtivosLower: efeitosAtivosAtorLower,
                      )
                    : _habilidadesDeCombatente(c))
              : const [],
          reacoesDefensivasResumo: reacoesInfo.resumos,
          pmReservaReacaoSugerido: reacoesInfo.pmReserva,
        ),
      );
    }

    return ContextoTaticoTurno(
      escopo: EscopoTatico.arenaSolo,
      rodada: state.rodadaAtual,
      atorId: atual.id,
      acoesPadraoRestantes: state.acoesPadraoRestantes,
      acoesMovimentoRestantes: state.acoesMovimentoRestantes,
      deslocamentoRestanteMetros: state.deslocamentoRestanteMetros,
      mirouNesteTurno: state.mirouNesteTurno,
      mapa: state.mapaGrid,
      combatentes: List.unmodifiable(combatentes),
      celulasZonaHostil: Set.unmodifiable(state.celulasAreaMagia),
    );
  }

  /// RF-IA6 (Mesa do Mestre): exige [VisaoMestre] (Invariante I5) e lê o mapa completo do Host.
  static ContextoTaticoTurno deMestre(
    MestreState state, {
    String? atorIdForcado,
  }) {
    if (state.papelVisualizacao is! VisaoMestre) {
      throw const ErroAgente(
        tipo: TipoErroAgente.acessoNegadoPapel,
        mensagemUsuario:
            'O Agente Tático do Mestre só pode ser usado na Visão do Mestre.',
      );
    }
    final mapa = state.mapaAtual;
    if (mapa == null || mapa.tokens.isEmpty) {
      throw const ErroAgente(
        tipo: TipoErroAgente.estadoInvalido,
        mensagemUsuario: 'Nenhum mapa com combatentes ativo na mesa.',
      );
    }

    final atorId =
        atorIdForcado ??
        mapa.tokenTurnoAtualId ??
        state.tokenSelecionadoParaMoverId;
    final atorToken = mapa.tokens.where((t) => t.id == atorId).firstOrNull;
    if (atorToken == null) {
      throw const ErroAgente(
        tipo: TipoErroAgente.estadoInvalido,
        mensagemUsuario: 'Selecione ou inicie o turno de um combatente no mapa.',
      );
    }

    final combatentes = mapa.tokens.map((t) {
      final ehAliado = t.ehHeroi == atorToken.ehHeroi;
      final ehAtor = t.id == atorToken.id;
      final monstro = t.monstro;
      final gastas = t.habilidadesGastas.map((e) => e.toLowerCase()).toSet();

      return CombatenteTaticoSnapshot(
        id: t.id,
        nome: t.nome,
        ehAliadoDoAtor: ehAliado,
        posicao: t.posicao,
        tamanhoQuadrados: t.tamanhoQuadrados,
        pvAtual: t.pvAtual,
        pvMax: t.pvMax,
        pmAtual: t.pmAtual,
        pmMax: t.pmMax,
        defesa: t.defesa,
        deslocamentoMetros: t.deslocamentoMetros,
        condicoesAtivas: t.condicoes,
        ataques: ehAtor && monstro != null
            ? _ataquesDeMonstro(monstro)
            : const [],
        habilidades: ehAtor && monstro != null
            ? _habilidadesDeMonstro(monstro, gastas)
            : const [],
      );
    }).toList(growable: false);

    final zonasHostis = <Posicao2D>{
      for (final area in state.areasEfeitoAtivas) ...area.celulasAfetadas,
    };

    return ContextoTaticoTurno(
      escopo: EscopoTatico.mesaMestre,
      rodada: mapa.rodadaCombate,
      atorId: atorToken.id,
      acoesPadraoRestantes: mapa.acoesPadraoRestantes,
      acoesMovimentoRestantes: mapa.acoesMovimentoRestantes,
      deslocamentoRestanteMetros: atorToken.deslocamentoMetros,
      mapa: mapa.comoGridMapa,
      combatentes: List.unmodifiable(combatentes),
      celulasZonaHostil: Set.unmodifiable(zonasHostis),
    );
  }

  /// Ajudante Tático do Jogador na LAN: usa APENAS a ficha local + [SnapshotMesa]
  /// já sanitizado pelo Host (zero acesso a PV/PM/DEF ocultos de inimigos).
  static ContextoTaticoTurno deSessaoJogadorLan({
    required FichaState ficha,
    required SnapshotMesa snapshot,
  }) {
    final p = ficha.personagem;
    final meuToken = snapshot.tokensVisiveis
        .where((t) => t.id == p.id)
        .firstOrNull;
    if (meuToken == null) {
      throw const ErroAgente(
        tipo: TipoErroAgente.estadoInvalido,
        mensagemUsuario:
            'Seu personagem ainda não está posicionado no mapa da mesa.',
      );
    }

    final ataquesHeroi = _ataquesDePersonagem(p, pmAtual: p.pmAtual);
    final efeitosAtivosLower = {
      ...p.efeitosTemporarios.map((e) => e.nome.toLowerCase()),
      ...meuToken.efeitos.map((e) => e.nome.toLowerCase()),
    };
    final habilidadesHeroi = _magiasDePersonagem(
      p,
      pmAtual: p.pmAtual,
      nomesEfeitosAtivosLower: efeitosAtivosLower,
    );
    final reacoesInfo = _reacoesDePersonagem(p, pmAtual: p.pmAtual);

    // ponytail: inimigos com statsOcultos usam estimativa neutra (DEF 15 + PV qualitativo)
    // para sugerir tática sem vazar ficha real; substituir se houver conhecimento de criatura.
    final combatentes = snapshot.tokensVisiveis.map((t) {
      final ehMeu = t.id == p.id;
      final oculto = t.statsOcultos || !t.ehHeroi;
      final (pvEst, pvMaxEst) = oculto
          ? _estimarPvQualitativo(t.estadoSaudeEfetivo)
          : (t.pvAtual, t.pvMax);

      return CombatenteTaticoSnapshot(
        id: t.id,
        nome: t.nome,
        ehAliadoDoAtor: t.ehHeroi,
        posicao: t.posicao,
        tamanhoQuadrados: t.tamanhoQuadrados,
        pvAtual: ehMeu ? p.pvAtual : pvEst,
        pvMax: ehMeu ? p.pvTotal : pvMaxEst,
        pmAtual: ehMeu ? p.pmAtual : (oculto ? 0 : t.pmAtual),
        pmMax: ehMeu ? p.pmTotal : (oculto ? 0 : t.pmMax),
        defesa: ehMeu ? p.defesaFinal : (oculto ? 15 : t.defesa),
        deslocamentoMetros: ehMeu
            ? p.deslocamentoEfetivoMetros.toDouble()
            : t.deslocamentoMetros,
        nivelTotal: ehMeu ? p.nivelPersonagem : 1,
        condicoesAtivas: t.condicoes,
        ataques: ehMeu ? ataquesHeroi : const [],
        habilidades: ehMeu ? habilidadesHeroi : const [],
        reacoesDefensivasResumo: ehMeu ? reacoesInfo.resumos : const [],
        pmReservaReacaoSugerido: ehMeu ? reacoesInfo.pmReserva : 0,
      );
    }).toList(growable: false);

    final grid = GridMapa(
      largura: snapshot.largura,
      altura: snapshot.altura,
      terrenos: snapshot.terrenos,
    );
    final zonasHostis = <Posicao2D>{
      for (final area in snapshot.areasEfeitoVisiveis)
        if (area.ehDoMestre) ...area.celulasAfetadas,
    };

    return ContextoTaticoTurno(
      escopo: EscopoTatico.arenaSolo,
      rodada: snapshot.rodadaCombate,
      atorId: p.id,
      acoesPadraoRestantes: snapshot.acoesPadraoRestantes,
      acoesMovimentoRestantes: snapshot.acoesMovimentoRestantes,
      deslocamentoRestanteMetros: p.deslocamentoEfetivoMetros.toDouble(),
      mapa: grid,
      combatentes: List.unmodifiable(combatentes),
      celulasZonaHostil: Set.unmodifiable(zonasHostis),
    );
  }

  static List<AtaqueTaticoCandidato> _ataquesDePersonagem(
    Personagem p, {
    required int pmAtual,
  }) {
    final lista = <AtaqueTaticoCandidato>[];
    for (final arma in p.armasEfetivas) {
      final prev = CalculoFichaService.prepararPreviewAtaqueArma(p, arma);
      final alcance = _parseAlcanceMetros(arma.alcance, arma.ehCorpoACorpo);
      lista.add(
        AtaqueTaticoCandidato(
          id: arma.key,
          armaKeyBase: arma.key,
          nome: arma.nome,
          bonusAtaque: prev.bonusAtaqueFinal,
          expressaoDano: arma.dano,
          bonusDanoFixo: prev.bonusDanoAtributo,
          margemAmeaca: prev.margemAmeaca,
          multiplicadorCritico: prev.multiplicadorCritico,
          alcanceMetros: alcance,
          ehCorpoACorpo: arma.ehCorpoACorpo,
        ),
      );

      // Adiciona variantes pagáveis de poderes de classe/raça/combate (MotorAtaqueGenericoService)
      final opcoesPoder = MotorAtaqueGenericoService.opcoesPara(p, arma)
          .where((o) => o.custoPm <= pmAtual)
          .where(
            (o) =>
                o.bonusAtaque > 0 ||
                o.bonusDano > 0 ||
                (o.dadoExtra != null && o.dadoExtra!.isNotEmpty) ||
                o.ataqueAdicional,
          )
          .take(3);

      for (final op in opcoesPoder) {
        final danoExtraMedio = _mediaDadoSimples(op.dadoExtra);
        lista.add(
          AtaqueTaticoCandidato(
            id: '${arma.key}__${op.id}',
            armaKeyBase: arma.key,
            nome: '${arma.nome} + ${op.nome}',
            bonusAtaque: prev.bonusAtaqueFinal + op.bonusAtaque,
            expressaoDano: arma.dano,
            bonusDanoFixo:
                prev.bonusDanoAtributo + op.bonusDano + danoExtraMedio,
            bonusAtaquePoder: op.bonusAtaque,
            bonusDanoPoder: op.bonusDano,
            ehAtaqueAdicional: op.ataqueAdicional,
            margemAmeaca: (prev.margemAmeaca - op.bonusMargemAmeaca).clamp(1, 20),
            multiplicadorCritico:
                prev.multiplicadorCritico + op.bonusMultiplicadorCritico,
            alcanceMetros: alcance,
            ehCorpoACorpo: arma.ehCorpoACorpo,
            acao: op.ataqueAdicional ? TipoAcao.livre : TipoAcao.padrao,
            custoPm: op.custoPm,
            descricaoEfeito: op.resumo,
          ),
        );
      }
    }
    return List.unmodifiable(lista);
  }

  static int _mediaDadoSimples(String? expr) {
    if (expr == null || expr.trim().isEmpty) return 0;
    final m = RegExp(r'(\d+)\s*d\s*(\d+)', caseSensitive: false).firstMatch(expr);
    if (m == null) return 0;
    final n = int.tryParse(m.group(1)!) ?? 0;
    final faces = int.tryParse(m.group(2)!) ?? 0;
    return (n * (faces + 1) / 2).round();
  }

  static List<HabilidadeTaticaCandidata> _magiasDePersonagem(
    Personagem p, {
    required int pmAtual,
    required Set<String> nomesEfeitosAtivosLower,
  }) {
    if (p.magiasConhecidas.isEmpty || BancoDeMagias.todas.isEmpty) {
      return const [];
    }
    const custosPorCirculo = [1, 3, 6, 10, 15];
    final int modInt = p.atributos['int']?.modificador ?? 0;
    final int modSab = p.atributos['sab']?.modificador ?? 0;
    final int modCar = p.atributos['car']?.modificador ?? 0;
    final int maiorMental = [modInt, modSab, modCar].reduce((a, b) => a > b ? a : b);
    final int cdBase = 10 + (p.nivelPersonagem ~/ 2) + maiorMental;
    final candidatas = <HabilidadeTaticaCandidata>[];

    for (final magiaKey in p.magiasConhecidas) {
      Magia? magia;
      final keyLower = magiaKey.trim().toLowerCase();
      for (final m in BancoDeMagias.todas) {
        if (m.id.toLowerCase() == keyLower ||
            m.nome.toLowerCase() == keyLower) {
          magia = m;
          break;
        }
      }
      if (magia == null) continue;

      final execLower = magia.execucao.tipo.toLowerCase();
      // Reações puras são tratadas pelo aviso de reserva de PM, não como ação do turno
      if (execLower.contains('rea')) continue;

      final custoBase = custosPorCirculo[(magia.circulo - 1).clamp(0, 4)];
      if (custoBase > pmAtual) continue;

      final sug = ClassificadorMagiaCombate.analisar(magia);
      if (sug.modoInicial == ModoAplicacaoMagia.utilidadeLog) continue;

      final alcanceMetros = SeletorAlvoMagiaService.alcanceMetros(
        magia.alcance.tipo,
      );
      final alcanceFinito = alcanceMetros.isFinite ? alcanceMetros : 90.0;
      final ehPessoal = magia.alcance.tipo.toLowerCase().contains('pessoal');
      final areaPadrao = magia.efeito.extrairAreaPadrao(
        alcanceDetalhes: magia.alcance.detalhes,
      );
      final tipoArea = areaPadrao?.tipo;
      final tamArea = areaPadrao?.tamanhoMetros;

      final exprDado = magia.formulaBase ?? _extrairDadoTexto(magia.descricao);
      final ehBuff = sug.modoInicial == ModoAplicacaoMagia.efeitoStat &&
          (sug.modificadoresSugeridos.isEmpty ||
              sug.modificadoresSugeridos.any((m) => m.valor >= 0)) &&
          sug.condicaoSugerida == null;
      final nomeLower = magia.nome.toLowerCase();
      final jaAtiva = nomesEfeitosAtivosLower.any(
        (ef) => ef.contains(nomeLower) || nomeLower.contains(ef),
      );

      candidatas.add(
        HabilidadeTaticaCandidata(
          id: 'magia_${magia.id}',
          magiaId: magia.id,
          nome: magia.nome,
          acao: _parseTipoAcao(magia.execucao.tipo),
          custoPm: custoBase,
          alcanceMetros: alcanceFinito,
          ehAlcancePessoal: ehPessoal,
          tipoArea: tipoArea,
          tamanhoAreaMetros: tamArea,
          expressaoDanoOuCura: exprDado,
          ehCura: sug.ehCura,
          ehBuff: ehBuff,
          jaAtiva: jaAtiva,
          cdResistencia: magia.resistencia != null ? cdBase : null,
          descricao: magia.descricao,
        ),
      );
    }
    return List.unmodifiable(candidatas);
  }

  static ({List<String> resumos, int pmReserva}) _reacoesDePersonagem(
    Personagem p, {
    required int pmAtual,
  }) {
    final opcoes = MotorReacaoService.opcoesParaHeroi(p, pmAtual: pmAtual);
    if (opcoes.isEmpty) return (resumos: const <String>[], pmReserva: 0);
    int menorPm = opcoes.first.custoPm;
    final resumos = <String>[];
    for (final op in opcoes) {
      if (op.custoPm < menorPm) menorPm = op.custoPm;
      resumos.add('${op.nome} (${op.custoPm} PM)');
    }
    return (resumos: List.unmodifiable(resumos), pmReserva: menorPm);
  }

  static String? _extrairDadoTexto(String texto) {
    final m = RegExp(
      r'(\d+)\s*d\s*(4|6|8|10|12)(?:\s*([+-])\s*(\d+))?',
      caseSensitive: false,
    ).firstMatch(texto);
    if (m == null) return null;
    final sinal = m.group(3);
    final mod = m.group(4);
    return '${m.group(1)}d${m.group(2)}${sinal != null && mod != null ? "$sinal$mod" : ""}';
  }

  static List<AtaqueTaticoCandidato> _ataquesDeCombatente(Combatente c) {
    if (c is CombatenteMonstro && c.fichaMonstro.ataques.isNotEmpty) {
      return _ataquesDeMonstro(c.fichaMonstro);
    }
    return c.armas.map((Arma a) {
      final modAtq = a.ehCorpoACorpo ? c.modLuta : c.modPontaria;
      final modDano = a.ehCorpoACorpo ? c.modForca : 0;
      return AtaqueTaticoCandidato(
        id: a.key,
        nome: a.nome,
        bonusAtaque: modAtq,
        expressaoDano: a.dano,
        bonusDanoFixo: modDano,
        margemAmeaca: a.margemAmeaca,
        multiplicadorCritico: a.multiplicadorCritico,
        alcanceMetros: _parseAlcanceMetros(a.alcance, a.ehCorpoACorpo),
        ehCorpoACorpo: a.ehCorpoACorpo,
      );
    }).toList(growable: false);
  }

  static List<HabilidadeTaticaCandidata> _habilidadesDeCombatente(Combatente c) {
    if (c is! CombatenteMonstro) return const [];
    final recargas = c.habilidadesEmRecarga
        .map((e) => e.toLowerCase())
        .toSet();
    return _habilidadesDeMonstro(c.fichaMonstro, recargas);
  }

  /// Id estável do ataque de uma ameaça; usado pelo planner e pelo aplicador do Mestre.
  static String idAtaqueMonstro(Monstro m, AtaqueMonstro a) =>
      '${m.id}_${a.nome.toLowerCase().replaceAll(' ', '_')}';

  static List<AtaqueTaticoCandidato> _ataquesDeMonstro(Monstro m) {
    return m.ataques.map((a) {
      final ehCac = _ehAlcanceCorpoACorpo(a.alcance);
      return AtaqueTaticoCandidato(
        id: idAtaqueMonstro(m, a),
        nome: a.nome,
        bonusAtaque: a.bonusAtaque,
        expressaoDano: a.dano,
        margemAmeaca: a.margemAmeaca,
        multiplicadorCritico: a.multiplicadorCritico,
        alcanceMetros: _parseAlcanceMetros(a.alcance, ehCac),
        ehCorpoACorpo: ehCac,
        acao: _parseTipoAcao(a.acao),
        custoPm: a.custoPm,
        descricaoEfeito: a.descricaoEfeito,
      );
    }).toList(growable: false);
  }

  static List<HabilidadeTaticaCandidata> _habilidadesDeMonstro(
    Monstro m,
    Set<String> nomesEmRecargaLower,
  ) {
    return m.habilidades
        .where((h) => !h.ehPassiva)
        .map((h) {
          final nomeLower = h.nome.toLowerCase();
          return HabilidadeTaticaCandidata(
            id: h.nome,
            nome: h.nome,
            acao: _parseTipoAcao(h.acao),
            custoPm: h.custoPm,
            emRecarga: nomesEmRecargaLower.contains(nomeLower),
            acaoRecarga: h.possuiRecarga
                ? _parseTipoAcao(h.recarga!)
                : null,
            cdResistencia: h.cdResistencia,
            descricao: h.descricao,
          );
        })
        .toList(growable: false);
  }

  static bool _ehAlcanceCorpoACorpo(String raw) {
    final n = raw.toLowerCase().trim();
    return n.isEmpty ||
        n.contains('corpo') ||
        n == '1,5m' ||
        n == '1.5m' ||
        n.contains('adjacente');
  }

  static double _parseAlcanceMetros(String raw, bool ehCorpoACorpo) {
    if (ehCorpoACorpo) return 1.5;
    final n = raw.toLowerCase().trim();
    if (n.contains('curto')) return 9.0;
    if (n.contains('médio') || n.contains('medio')) return 30.0;
    if (n.contains('longo')) return 90.0;
    final match = RegExp(r'(\d+(?:[.,]\d+)?)').firstMatch(n);
    if (match != null) {
      return double.tryParse(match.group(1)!.replaceAll(',', '.')) ?? 9.0;
    }
    return 9.0;
  }

  static TipoAcao _parseTipoAcao(String raw) {
    final n = raw.toLowerCase().trim();
    if (n.contains('completa')) return TipoAcao.completa;
    if (n.contains('movimento')) return TipoAcao.movimento;
    if (n.contains('livre')) return TipoAcao.livre;
    if (n.contains('reac') || n.contains('reaç')) return TipoAcao.reacao;
    return TipoAcao.padrao;
  }

  static (int, int) _estimarPvQualitativo(EstadoSaudePublico saude) {
    return switch (saude) {
      EstadoSaudePublico.intacto => (20, 20),
      EstadoSaudePublico.ferido => (12, 20),
      EstadoSaudePublico.gravementeFerido => (4, 20),
      EstadoSaudePublico.caido => (0, 20),
    };
  }
}
