import '../../../../domain/entities/personagem/personagem.dart';
import '../../../../domain/entities/personagem/poder.dart';
import '../../../../domain/services/data_services/call_poderes.dart';
import '../../../../domain/services/powers_service/poder_validador_service.dart';
import '../../domain/entities/contexto_mentor.dart';
import '../../domain/entities/erro_agente.dart';

/// Constrói [ContextoMentorLevelUp] exclusivamente a partir da ficha pública do
/// jogador + [PoderValidadorService] (ADR-005, D2/D4).
///
/// Nunca lê anotações livres (`personagem.anotacoes`), caminhos de arquivo nem
/// estado do Mestre.
class ContextoMentorBuilder {
  ContextoMentorBuilder._();

  static const int limiteCandidatosPadrao = 35;
  static const int _maxCaracteresResumo = 120;

  static ContextoMentorLevelUp dePersonagem({
    required Personagem personagem,
    required int indiceClasse,
    required String objetivo,
    int maxCandidatos = limiteCandidatosPadrao,
  }) {
    if (personagem.classes.isEmpty ||
        indiceClasse < 0 ||
        indiceClasse >= personagem.classes.length) {
      throw const ErroAgente(
        tipo: TipoErroAgente.estadoInvalido,
        mensagemUsuario: 'Selecione uma classe válida para pedir sugestões.',
      );
    }

    final classeAtual = personagem.classes[indiceClasse];
    final idClasse = classeAtual.classeDefinicao.idClasse;
    final nomeClasse = classeAtual.classeDefinicao.nome;

    final fontes = <(String categoria, bool ehClasse, List<Poder> lista)>[
      (nomeClasse, true, BancoDePoderes.poderesDaClasse(idClasse)),
      ('Combate', false, BancoDePoderesGerais.poderesCombate),
      ('Destino', false, BancoDePoderesGerais.poderesDestino),
      ('Magia', false, BancoDePoderesGerais.poderesMagia),
      ('Tormenta', false, BancoDePoderesGerais.poderesTormenta),
    ];

    final termosObjetivo = _extrairTermos(objetivo);
    final vistos = <String>{};
    final elegiveis = <({CandidatoPoderLegal candidato, int pontuacao})>[];

    for (final (categoria, ehClasse, lista) in fontes) {
      for (final poder in lista) {
        final chaveNorm = poder.key.toLowerCase();
        if (!vistos.add(chaveNorm)) continue;

        final validacao = PoderValidadorService.validar(
          personagem: personagem,
          classeDoPersonagem: classeAtual,
          poder: poder,
        );
        if (!validacao.ehElegivel) continue;

        final candidato = CandidatoPoderLegal(
          key: poder.key,
          nome: poder.nome,
          categoria: categoria,
          resumoCurto: _compactar(poder.descricao),
        );

        var score = ehClasse ? 10 : 0;
        if (termosObjetivo.isNotEmpty) {
          final textoBusca = _normalizar(
            '${poder.nome} ${poder.descricao} $categoria',
          );
          for (final termo in termosObjetivo) {
            if (textoBusca.contains(termo)) score += 20;
          }
        }
        elegiveis.add((candidato: candidato, pontuacao: score));
      }
    }

    elegiveis.sort((a, b) {
      final cmp = b.pontuacao.compareTo(a.pontuacao);
      return cmp != 0 ? cmp : a.candidato.nome.compareTo(b.candidato.nome);
    });

    final selecionados = elegiveis
        .take(maxCandidatos)
        .map((e) => e.candidato)
        .toList(growable: false);

    final poderesPossuidos = <String>{
      for (final c in personagem.classes)
        for (final p in c.poderesEscolhidos) p.nome,
      for (final p in personagem.poderesGerais) p.nome,
      for (final p in personagem.poderesConcedidosAtivos) p.nome,
    }.toList()..sort();

    final atributos = <String, int>{
      for (final sigla in const ['FOR', 'DES', 'CON', 'INT', 'SAB', 'CAR'])
        sigla: personagem.getValorFinal(sigla),
    };

    return ContextoMentorLevelUp(
      personagemId: personagem.id,
      classeId: idClasse,
      classeNome: nomeClasse,
      nivelClasse: classeAtual.nivel,
      nivelTotal: personagem.nivelPersonagem > 0
          ? personagem.nivelPersonagem
          : classeAtual.nivel,
      racaNome: personagem.raca?.nome ?? 'Desconhecida',
      caminhoNome: classeAtual.caminhoEscolhido?.nome,
      atributos: atributos,
      poderesPossuidos: poderesPossuidos,
      magiasPossuidas: List<String>.from(personagem.magiasConhecidas),
      poderesPendentes: classeAtual.poderesPendentes,
      objetivo: objetivo,
      candidatosLegais: selecionados,
    );
  }

  /// Resolve uma `poderKey` sugerida de volta ao [Poder] oficial do catálogo.
  static Poder? resolverPoderPorKey(String poderKey, String idClasse) {
    final norm = poderKey.toLowerCase();
    for (final p in BancoDePoderes.poderesDaClasse(idClasse)) {
      if (p.key.toLowerCase() == norm) return p;
    }
    return BancoDePoderesGerais.getByKey(poderKey);
  }

  static String _compactar(String descricao) {
    final limpa = descricao.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (limpa.length <= _maxCaracteresResumo) return limpa;
    return '${limpa.substring(0, _maxCaracteresResumo - 1).trimRight()}…';
  }

  static List<String> _extrairTermos(String texto) {
    return _normalizar(texto)
        .split(RegExp(r'[^a-z0-9]+'))
        .where((t) => t.length >= 3)
        .toSet()
        .toList();
  }

  // ponytail: normalização leve sem pacote diacritic (cobre acentos PT-BR comuns).
  static String _normalizar(String s) {
    return s
        .toLowerCase()
        .replaceAll(RegExp(r'[áàâã]'), 'a')
        .replaceAll(RegExp(r'[éê]'), 'e')
        .replaceAll(RegExp(r'[íî]'), 'i')
        .replaceAll(RegExp(r'[óòôõ]'), 'o')
        .replaceAll(RegExp(r'[úû]'), 'u')
        .replaceAll('ç', 'c');
  }
}
