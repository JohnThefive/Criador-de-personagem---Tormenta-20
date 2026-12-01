import '../../entities/equipamento/item_geral.dart';
import '../../entities/magia/magia.dart';
import '../../entities/personagem/personagem.dart';
import '../../entities/personagem/poder.dart';
import '../data_services/call_armaduras.dart';
import '../data_services/call_armas.dart';
import '../data_services/call_divindades.dart';
import '../data_services/call_magias.dart';
import '../data_services/call_poderes.dart';
import '../powers_service/aprendizado_magia_service.dart';
import '../powers_service/poder_validador_service.dart';

enum CategoriaBuscaRegra {
  todos,
  poderes,
  magias,
  itens;

  String get label => switch (this) {
    CategoriaBuscaRegra.todos => 'Todos',
    CategoriaBuscaRegra.poderes => 'Poderes',
    CategoriaBuscaRegra.magias => 'Magias',
    CategoriaBuscaRegra.itens => 'Itens & Melhorias',
  };
}

enum FiltroEfeitoRegra {
  multiplicadorCritico,
  margemAmeaca,
  deslocamento,
  dano,
  ataque,
  defesaRd,
  cdMagia,
  custoPm;

  String get label => switch (this) {
    FiltroEfeitoRegra.multiplicadorCritico => 'Mult. Crítico',
    FiltroEfeitoRegra.margemAmeaca => 'Margem Ameaça',
    FiltroEfeitoRegra.deslocamento => 'Deslocamento',
    FiltroEfeitoRegra.dano => 'Dano',
    FiltroEfeitoRegra.ataque => 'Ataque',
    FiltroEfeitoRegra.defesaRd => 'Defesa / RD',
    FiltroEfeitoRegra.cdMagia => 'CD de Magia',
    FiltroEfeitoRegra.custoPm => 'Custo PM',
  };

  bool corresponde(String textoNorm) {
    return switch (this) {
      FiltroEfeitoRegra.multiplicadorCritico =>
        textoNorm.contains('multiplicador') ||
            textoNorm.contains('lancinante') ||
            textoNorm.contains('critico x3') ||
            textoNorm.contains('critico x4') ||
            textoNorm.contains('/x3') ||
            textoNorm.contains('/x4'),
      FiltroEfeitoRegra.margemAmeaca =>
        textoNorm.contains('margem de ameaca') ||
            textoNorm.contains('ameacadora') ||
            textoNorm.contains('19/x') ||
            textoNorm.contains('18/x'),
      FiltroEfeitoRegra.deslocamento => textoNorm.contains('deslocamento'),
      FiltroEfeitoRegra.dano =>
        textoNorm.contains('rolagens de dano') ||
            textoNorm.contains('rolagem de dano') ||
            textoNorm.contains('dano em um passo') ||
            textoNorm.contains('passo de dano') ||
            textoNorm.contains('dano extra') ||
            textoNorm.contains('dano de '),
      FiltroEfeitoRegra.ataque =>
        textoNorm.contains('teste de ataque') ||
            textoNorm.contains('testes de ataque') ||
            textoNorm.contains('ataque extra') ||
            textoNorm.contains('ataque e dano'),
      FiltroEfeitoRegra.defesaRd =>
        textoNorm.contains('na defesa') ||
            textoNorm.contains('+1 defesa') ||
            textoNorm.contains('+2 defesa') ||
            textoNorm.contains('reducao de dano') ||
            textoNorm.contains(' rd '),
      FiltroEfeitoRegra.cdMagia =>
        textoNorm.contains('cd para resistir') ||
            textoNorm.contains('cd de magia') ||
            textoNorm.contains('cd das') ||
            textoNorm.contains('aumenta a cd') ||
            textoNorm.contains('+1 cd') ||
            textoNorm.contains('+2 cd'),
      FiltroEfeitoRegra.custoPm =>
        textoNorm.contains('custo em pm') ||
            textoNorm.contains('-1 pm') ||
            textoNorm.contains('reduz o custo'),
    };
  }
}

enum StatusRegraItem { jaPossui, elegivel, restrito, informativo }

class ResultadoBuscaRegra {
  final String id;
  final String titulo;
  final CategoriaBuscaRegra categoria;
  final String subtituloFonte;
  final String descricao;
  final StatusRegraItem statusRegra;
  final String? motivoRegra;
  final Poder? poder;
  final Magia? magia;

  const ResultadoBuscaRegra({
    required this.id,
    required this.titulo,
    required this.categoria,
    required this.subtituloFonte,
    required this.descricao,
    required this.statusRegra,
    this.motivoRegra,
    this.poder,
    this.magia,
  });
}

/// Buscador unificado sobre os catálogos já carregados em memória (poderes, magias,
/// armas, proteções, itens gerais, melhorias e encantos), com validação opcional
/// das regras de Tormenta 20 frente ao [Personagem] atual.
class BuscadorRegrasService {
  static String normalizar(String texto) {
    const mapaAcentos = {
      'á': 'a',
      'à': 'a',
      'â': 'a',
      'ã': 'a',
      'ä': 'a',
      'é': 'e',
      'è': 'e',
      'ê': 'e',
      'ë': 'e',
      'í': 'i',
      'ì': 'i',
      'î': 'i',
      'ï': 'i',
      'ó': 'o',
      'ò': 'o',
      'ô': 'o',
      'õ': 'o',
      'ö': 'o',
      'ú': 'u',
      'ù': 'u',
      'û': 'u',
      'ü': 'u',
      'ç': 'c',
    };
    final lower = texto.toLowerCase();
    final sb = StringBuffer();
    for (int i = 0; i < lower.length; i++) {
      final ch = lower[i];
      sb.write(mapaAcentos[ch] ?? ch);
    }
    return sb.toString();
  }

  /// Executa busca linear em memória pelos catálogos carregados.
  // ponytail: varredura linear sobre ~600 entradas (<2ms); indexar apenas se catálogo crescer 10x.
  static List<ResultadoBuscaRegra> buscar({
    String query = '',
    CategoriaBuscaRegra categoria = CategoriaBuscaRegra.todos,
    FiltroEfeitoRegra? efeito,
    Personagem? personagem,
    bool apenasElegiveis = false,
  }) {
    final tokens = normalizar(query)
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();

    final resultados = <ResultadoBuscaRegra>[];

    bool combina(String textoBruto) {
      final norm = normalizar(textoBruto);
      if (efeito != null && !efeito.corresponde(norm)) return false;
      for (final tok in tokens) {
        if (!norm.contains(tok)) return false;
      }
      return true;
    }

    if (categoria == CategoriaBuscaRegra.todos ||
        categoria == CategoriaBuscaRegra.poderes) {
      _coletarPoderes(resultados, combina, personagem);
    }

    if (categoria == CategoriaBuscaRegra.todos ||
        categoria == CategoriaBuscaRegra.magias) {
      _coletarMagias(resultados, combina, personagem);
    }

    if (categoria == CategoriaBuscaRegra.todos ||
        categoria == CategoriaBuscaRegra.itens) {
      _coletarItensEMelhorias(resultados, combina);
    }

    final filtrados = apenasElegiveis
        ? resultados
              .where(
                (r) =>
                    r.statusRegra == StatusRegraItem.elegivel ||
                    r.statusRegra == StatusRegraItem.jaPossui ||
                    r.statusRegra == StatusRegraItem.informativo,
              )
              .toList()
        : resultados;

    filtrados.sort((a, b) {
      final ordA = _prioridadeStatus(a.statusRegra);
      final ordB = _prioridadeStatus(b.statusRegra);
      if (ordA != ordB) return ordA.compareTo(ordB);
      return a.titulo.compareTo(b.titulo);
    });

    return filtrados;
  }

  static int _prioridadeStatus(StatusRegraItem s) => switch (s) {
    StatusRegraItem.elegivel => 0,
    StatusRegraItem.jaPossui => 1,
    StatusRegraItem.informativo => 2,
    StatusRegraItem.restrito => 3,
  };

  static void _coletarPoderes(
    List<ResultadoBuscaRegra> out,
    bool Function(String) combina,
    Personagem? personagem,
  ) {
    final vistos = <String>{};

    // 1. Poderes Gerais (Combate, Destino, Magia, Tormenta)
    for (final p in BancoDePoderesGerais.todos) {
      final chave = 'geral_${p.key.toLowerCase()}';
      if (!vistos.add(chave)) continue;
      final fonte = _rotuloCategoriaPoderGeral(p.categoria);
      final textoBusca = '${p.nome} $fonte ${p.descricao} ${p.preRequisitoTexto}';
      if (!combina(textoBusca)) continue;

      final aval = _avaliarPoder(personagem, p, idClasseDona: null);
      out.add(
        ResultadoBuscaRegra(
          id: chave,
          titulo: p.nome,
          categoria: CategoriaBuscaRegra.poderes,
          subtituloFonte: fonte,
          descricao: p.preRequisitoTexto.isNotEmpty
              ? '${p.descricao}\nPré-requisito: ${p.preRequisitoTexto}'
              : p.descricao,
          statusRegra: aval.status,
          motivoRegra: aval.motivo,
          poder: p,
        ),
      );
    }

    // 2. Poderes de Classe
    BancoDePoderes.todosPorClasse.forEach((idClasse, lista) {
      final nomeClasse = _formatarNomeClasse(idClasse);
      for (final p in lista) {
        final chave = 'classe_${idClasse.toLowerCase()}_${p.key.toLowerCase()}';
        if (!vistos.add(chave)) continue;
        final fonte = 'Poder de $nomeClasse';
        final textoBusca =
            '${p.nome} $fonte ${p.descricao} ${p.preRequisitoTexto}';
        if (!combina(textoBusca)) continue;

        final aval = _avaliarPoder(personagem, p, idClasseDona: idClasse);
        out.add(
          ResultadoBuscaRegra(
            id: chave,
            titulo: p.nome,
            categoria: CategoriaBuscaRegra.poderes,
            subtituloFonte: fonte,
            descricao: p.preRequisitoTexto.isNotEmpty
                ? '${p.descricao}\nPré-requisito: ${p.preRequisitoTexto}'
                : p.descricao,
            statusRegra: aval.status,
            motivoRegra: aval.motivo,
            poder: p,
          ),
        );
      }
    });

    // 3. Poderes Concedidos (Divindades)
    for (final div in BancoDeDivindades.todas) {
      for (final p in div.poderesConcedidos) {
        final chave = 'div_${p.key.toLowerCase()}';
        if (!vistos.add(chave)) continue;
        final fonte = 'Poder Concedido • ${div.nome}';
        final textoBusca = '${p.nome} $fonte ${p.descricao}';
        if (!combina(textoBusca)) continue;

        final StatusRegraItem status;
        final String? motivo;
        if (personagem == null) {
          status = StatusRegraItem.informativo;
          motivo = 'Devoção: ${div.nome}';
        } else if (personagem.chavesPoderesAtivos.contains(
          p.key.trim().toLowerCase(),
        )) {
          status = StatusRegraItem.jaPossui;
          motivo = 'Já possui';
        } else if (personagem.divindade?.id.toLowerCase() ==
            div.id.toLowerCase()) {
          status = StatusRegraItem.elegivel;
          motivo = 'Devoto de ${div.nome}';
        } else {
          status = StatusRegraItem.restrito;
          motivo = 'Requer devoção a ${div.nome}';
        }

        out.add(
          ResultadoBuscaRegra(
            id: chave,
            titulo: p.nome,
            categoria: CategoriaBuscaRegra.poderes,
            subtituloFonte: fonte,
            descricao: p.descricao,
            statusRegra: status,
            motivoRegra: motivo,
            poder: p,
          ),
        );
      }
    }
  }

  static ({StatusRegraItem status, String? motivo}) _avaliarPoder(
    Personagem? personagem,
    Poder poder, {
    required String? idClasseDona,
  }) {
    if (personagem == null) {
      return (
        status: StatusRegraItem.informativo,
        motivo: poder.preRequisitoTexto.isNotEmpty
            ? poder.preRequisitoTexto
            : null,
      );
    }

    if (personagem.chavesPoderesAtivos.contains(poder.key.trim().toLowerCase())) {
      return (status: StatusRegraItem.jaPossui, motivo: 'Já possui');
    }

    if (personagem.classes.isEmpty) {
      return (status: StatusRegraItem.informativo, motivo: null);
    }

    if (idClasseDona != null) {
      final classeAlvo = personagem.classes
          .where(
            (c) =>
                c.classeDefinicao.idClasse.toUpperCase() ==
                idClasseDona.toUpperCase(),
          )
          .firstOrNull;
      if (classeAlvo == null) {
        return (
          status: StatusRegraItem.restrito,
          motivo: 'Classe: ${_formatarNomeClasse(idClasseDona)}',
        );
      }
      final res = PoderValidadorService.validar(
        personagem: personagem,
        classeDoPersonagem: classeAlvo,
        poder: poder,
      );
      if (res.ehElegivel) {
        return (status: StatusRegraItem.elegivel, motivo: 'Elegível');
      }
      return (
        status: StatusRegraItem.restrito,
        motivo: res.pendencias.map((e) => e.descricao).join(', '),
      );
    }

    final res = PoderValidadorService.validar(
      personagem: personagem,
      classeDoPersonagem: personagem.classes.first,
      poder: poder,
    );
    if (res.ehElegivel) {
      return (status: StatusRegraItem.elegivel, motivo: 'Elegível');
    }
    return (
      status: StatusRegraItem.restrito,
      motivo: res.pendencias.map((e) => e.descricao).join(', '),
    );
  }

  static void _coletarMagias(
    List<ResultadoBuscaRegra> out,
    bool Function(String) combina,
    Personagem? personagem,
  ) {
    for (final m in BancoDeMagias.todas) {
      final aprimTexto = m.aprimoramentos
          .map((a) => '+${a.custoAdicionalPM} PM: ${a.descricao}')
          .join(' | ');
      final fonte = 'Magia ${m.circulo}º Círculo • ${m.tipo} (${m.escola})';
      final textoBusca = '${m.nome} $fonte ${m.descricao} $aprimTexto';
      if (!combina(textoBusca)) continue;

      final StatusRegraItem status;
      final String? motivo;
      if (personagem == null) {
        status = StatusRegraItem.informativo;
        motivo = '${m.circulo}º Círculo';
      } else if (personagem.magiasConhecidas.contains(m.id)) {
        status = StatusRegraItem.jaPossui;
        motivo = 'Já conhece';
      } else if (AprendizadoMagiaService.podeAprenderMagiaNoPersonagem(
        personagem,
        m,
      )) {
        status = StatusRegraItem.elegivel;
        motivo = 'Elegível (${m.circulo}º Círculo)';
      } else {
        status = StatusRegraItem.restrito;
        motivo = 'Requer ${m.circulo}º Círculo ${m.tipo}';
      }

      out.add(
        ResultadoBuscaRegra(
          id: 'magia_${m.id}',
          titulo: m.nome,
          categoria: CategoriaBuscaRegra.magias,
          subtituloFonte: fonte,
          descricao: aprimTexto.isNotEmpty
              ? '${m.descricao}\nAprimoramentos: $aprimTexto'
              : m.descricao,
          statusRegra: status,
          motivoRegra: motivo,
          magia: m,
        ),
      );
    }
  }

  static void _coletarItensEMelhorias(
    List<ResultadoBuscaRegra> out,
    bool Function(String) combina,
  ) {
    // 1. Melhorias e Encantos de Armas
    CatalogoItensGeraisEMelhorias.melhoriasArma.forEach((k, desc) {
      if (!combina('melhoria arma $k $desc')) return;
      final titulo = desc.split('(').first.trim();
      out.add(
        ResultadoBuscaRegra(
          id: 'melhoria_arma_$k',
          titulo: titulo,
          categoria: CategoriaBuscaRegra.itens,
          subtituloFonte: 'Melhoria de Arma (Item Superior)',
          descricao: desc,
          statusRegra: StatusRegraItem.informativo,
          motivoRegra: 'Item Superior',
        ),
      );
    });

    CatalogoItensGeraisEMelhorias.encantosArma.forEach((k, desc) {
      if (!combina('encanto arma magico $k $desc')) return;
      final titulo = desc.split('(').first.trim();
      out.add(
        ResultadoBuscaRegra(
          id: 'encanto_arma_$k',
          titulo: titulo,
          categoria: CategoriaBuscaRegra.itens,
          subtituloFonte: 'Encanto de Arma (Item Mágico)',
          descricao: desc,
          statusRegra: StatusRegraItem.informativo,
          motivoRegra: 'Item Mágico',
        ),
      );
    });

    // 2. Melhorias e Encantos de Proteções
    CatalogoItensGeraisEMelhorias.melhoriasProtecao.forEach((k, desc) {
      if (!combina('melhoria armadura escudo protecao $k $desc')) return;
      final titulo = desc.split('(').first.trim();
      out.add(
        ResultadoBuscaRegra(
          id: 'melhoria_prot_$k',
          titulo: titulo,
          categoria: CategoriaBuscaRegra.itens,
          subtituloFonte: 'Melhoria de Proteção (Item Superior)',
          descricao: desc,
          statusRegra: StatusRegraItem.informativo,
          motivoRegra: 'Item Superior',
        ),
      );
    });

    CatalogoItensGeraisEMelhorias.encantosProtecao.forEach((k, desc) {
      if (!combina('encanto armadura escudo protecao magico $k $desc')) return;
      final titulo = desc.split('(').first.trim();
      out.add(
        ResultadoBuscaRegra(
          id: 'encanto_prot_$k',
          titulo: titulo,
          categoria: CategoriaBuscaRegra.itens,
          subtituloFonte: 'Encanto de Proteção (Item Mágico)',
          descricao: desc,
          statusRegra: StatusRegraItem.informativo,
          motivoRegra: 'Item Mágico',
        ),
      );
    });

    // 3. Itens Gerais / Vestuário / Esotéricos
    for (final item in CatalogoItensGeraisEMelhorias.itensGerais) {
      final fonte = 'Item Geral • ${item.categoria.label}';
      if (!combina('${item.nome} $fonte ${item.descricao}')) continue;
      out.add(
        ResultadoBuscaRegra(
          id: 'item_${item.key}',
          titulo: item.nome,
          categoria: CategoriaBuscaRegra.itens,
          subtituloFonte: fonte,
          descricao: '${item.descricao} (${item.precoTibar} T\$)',
          statusRegra: StatusRegraItem.informativo,
          motivoRegra: item.categoria.label,
        ),
      );
    }

    // 4. Armas do Catálogo
    for (final arma in BancoDeArmas.todas) {
      final criticoTexto = arma.margemAmeaca < 20
          ? '${arma.margemAmeaca}/x${arma.multiplicadorCritico}'
          : 'x${arma.multiplicadorCritico}';
      final desc =
          'Dano ${arma.dano} • Crítico $criticoTexto • ${arma.proficiencia.label} • ${arma.tipoDano.label}'
          '${arma.propriedades.isNotEmpty ? ' • ${arma.propriedades.join(', ')}' : ''}';
      if (!combina('${arma.nome} arma $desc')) continue;
      out.add(
        ResultadoBuscaRegra(
          id: 'arma_${arma.key}',
          titulo: arma.nome,
          categoria: CategoriaBuscaRegra.itens,
          subtituloFonte: 'Arma ${arma.proficiencia.label}',
          descricao: desc,
          statusRegra: StatusRegraItem.informativo,
          motivoRegra: 'Crítico $criticoTexto',
        ),
      );
    }

    // 5. Armaduras e Escudos
    for (final prot in BancoDeArmaduras.todas) {
      final desc =
          'Defesa +${prot.bonusDefesa} • Penalidade ${prot.penalidadeArmadura} • ${prot.tipo.label}';
      if (!combina('${prot.nome} armadura escudo protecao $desc')) continue;
      out.add(
        ResultadoBuscaRegra(
          id: 'prot_${prot.key}',
          titulo: prot.nome,
          categoria: CategoriaBuscaRegra.itens,
          subtituloFonte: prot.tipo.label,
          descricao: desc,
          statusRegra: StatusRegraItem.informativo,
          motivoRegra: '+${prot.bonusDefesa} Defesa',
        ),
      );
    }
  }

  static String _rotuloCategoriaPoderGeral(String? cat) {
    return switch (cat?.toLowerCase()) {
      'poder_combate' => 'Poder de Combate',
      'poder_destino' => 'Poder de Destino',
      'poder_magia' => 'Poder de Magia',
      'poder_tormenta' => 'Poder da Tormenta',
      _ => 'Poder Geral',
    };
  }

  static String _formatarNomeClasse(String idClasse) {
    if (idClasse.isEmpty) return '';
    final limpo = idClasse.toLowerCase().replaceAll('_', ' ');
    return limpo[0].toUpperCase() + limpo.substring(1);
  }
}
