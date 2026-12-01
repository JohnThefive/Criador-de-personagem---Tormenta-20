import 'package:t20_creator/domain/entities/combate/combatente.dart';
import 'package:t20_creator/domain/entities/combate/grid_tatico.dart';
import 'package:t20_creator/domain/entities/combate/monstro.dart';
import 'package:t20_creator/domain/entities/combate/tipo_acao.dart';
import 'package:t20_creator/domain/entities/entidade_sessao_lan/sessao_lan_modelos.dart';
import 'package:t20_creator/domain/entities/equipamento/arma.dart';
import 'package:t20_creator/domain/entities/mestre/modelos_mestre.dart';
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

    final combatentes = <CombatenteTaticoSnapshot>[];
    for (final c in state.filaIniciativa) {
      final pos = state.posicoesCombatentes[c.id];
      if (pos == null) continue;
      final ehAliado = c.time == atual.time;
      final ehAtor = c.id == atual.id;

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
          condicoesAtivas: c.condicoesAtivas.map((e) => e.name).toList(),
          ataques: ehAtor ? _ataquesDeCombatente(c) : const [],
          habilidades: ehAtor ? _habilidadesDeCombatente(c) : const [],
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

    final ataquesHeroi = p.armas.map((arma) {
      final prev = CalculoFichaService.prepararPreviewAtaqueArma(p, arma);
      return AtaqueTaticoCandidato(
        id: arma.key,
        nome: arma.nome,
        bonusAtaque: prev.bonusAtaqueFinal,
        expressaoDano: arma.dano,
        bonusDanoFixo: prev.bonusDanoAtributo,
        margemAmeaca: arma.margemAmeaca,
        multiplicadorCritico: arma.multiplicadorCritico,
        alcanceMetros: _parseAlcanceMetros(arma.alcance, arma.ehCorpoACorpo),
        ehCorpoACorpo: arma.ehCorpoACorpo,
      );
    }).toList(growable: false);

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
