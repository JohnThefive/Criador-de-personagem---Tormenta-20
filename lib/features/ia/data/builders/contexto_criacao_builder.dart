import '../../../../domain/services/data_services/call_classes.dart';
import '../../../../domain/services/data_services/call_divindades.dart';
import '../../../../domain/services/data_services/call_origens.dart';
import '../../../../domain/services/data_services/call_racas.dart';
import '../../domain/entities/contexto_criacao.dart';

/// Constrói [ContextoCriacaoHeroi] a partir dos catálogos oficiais em memória
/// (Raças, Classes, Origens e Divindades) para consulta via *function calling*.
class ContextoCriacaoBuilder {
  ContextoCriacaoBuilder._();

  static ContextoCriacaoHeroi dosCatalogos({
    String arquetipo = '',
    required String conceitoLivre,
  }) {
    final racas = BancoDeRacas.todas
        .map(
          (r) => CandidatoRacaCriacao(
            id: r.id,
            nome: r.nome,
            modificadores: Map<String, int>.from(r.modificadores),
            ehFlexivel: r.ehFlexivel,
            atributosBloqueados: List<String>.from(r.atributosBloqueados),
            habilidades: Map<String, String>.from(r.habilidadesRaca),
            descricao: _limpar(r.descricaoRaca),
          ),
        )
        .toList(growable: false);

    final classes = BancoDeClasses.todas
        .map(
          (c) => CandidatoClasseCriacao(
            id: c.idClasse,
            nome: c.nome,
            pvInicial: c.pvInicial,
            pmInicial: c.pmInicial,
            caminhos: c.caminhosDisponiveis
                .map((cam) => '${cam.nome} (${cam.atributoChave})')
                .toList(growable: false),
            periciasFixas: List<String>.from(c.periciasFixas),
            descricao: _limpar(c.descricaoclasse),
            habilidadesFixas: Map<String, String>.from(c.habilidadesFixas),
          ),
        )
        .toList(growable: false);

    final origens = BancoDeOrigens.todas
        .map(
          (o) => CandidatoOrigemCriacao(
            id: o.id,
            nome: o.nome,
            pericias: List<String>.from(o.periciasOpcoes),
            poderUnicoNome: o.poderUnico.nome,
            poderUnicoDescricao: _limpar(o.poderUnico.descricao),
            poderesGeraisNomes: o.poderesGeraisOpcoes
                .map((p) => p.nome)
                .toList(growable: false),
            descricao: _limpar(o.descricao),
          ),
        )
        .toList(growable: false);

    final divindades = BancoDeDivindades.todas
        .map(
          (d) => CandidatoDivindadeCriacao(
            id: d.id,
            nome: d.nome,
            titulo: d.titulo,
            classesPermitidas: List<String>.from(d.classesPermitidas),
            poderesConcedidos: d.poderesConcedidos
                .map((p) => (nome: p.nome, descricao: _limpar(p.descricao)))
                .toList(growable: false),
            obrigacoesResumo: _limpar(d.obrigacoesERestricoes.join(' ')),
          ),
        )
        .toList(growable: false);

    return ContextoCriacaoHeroi(
      arquetipo: arquetipo,
      conceitoLivre: conceitoLivre,
      racas: racas,
      classes: classes,
      origens: origens,
      divindades: divindades,
    );
  }

  static String _limpar(String raw) =>
      raw.replaceAll(RegExp(r'\s+'), ' ').trim();
}
