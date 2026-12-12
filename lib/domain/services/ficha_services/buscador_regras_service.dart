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

class _EntradaIndexada {
  final String id;
  final String titulo;
  final CategoriaBuscaRegra categoria;
  final String subtituloFonte;
  final String descricao;
  final String textoNormalizado;
  final Poder? poder;
  final String? idClasseDona;
  final String? idDivindade;
  final String? nomeDivindade;
  final Magia? magia;
  final String? motivoInformativo;

  const _EntradaIndexada({
    required this.id,
    required this.titulo,
    required this.categoria,
    required this.subtituloFonte,
    required this.descricao,
    required this.textoNormalizado,
    this.poder,
    this.idClasseDona,
    this.idDivindade,
    this.nomeDivindade,
    this.magia,
    this.motivoInformativo,
  });
}

/// Buscador unificado sobre os catálogos já carregados em memória (poderes, magias,
/// armas, proteções, itens gerais, melhorias e encantos), com validação opcional
/// das regras de Tormenta 20 frente ao [Personagem] atual.
class BuscadorRegrasService {
  static String? _assinaturaCache;
  static List<_EntradaIndexada> _indicePoderes = const [];
  static List<_EntradaIndexada> _indiceMagias = const [];
  static List<_EntradaIndexada> _indiceItens = const [];

  /// Limpa o índice normalizado em memória (útil em testes ou recarga de catálogos).
  static void invalidarCache() {
    _assinaturaCache = null;
    _indicePoderes = const [];
    _indiceMagias = const [];
    _indiceItens = const [];
  }

  static String _calcularAssinaturaCatalogos() {
    final gerais = BancoDePoderesGerais.todos;
    final porClasse = BancoDePoderes.todosPorClasse;
    int totalPorClasse = 0;
    String primeiroClasse = '';
    for (final entry in porClasse.entries) {
      totalPorClasse += entry.value.length;
      if (primeiroClasse.isEmpty && entry.value.isNotEmpty) {
        primeiroClasse = '${entry.key}:${entry.value.first.key}';
      }
    }
    final divs = BancoDeDivindades.todas;
    final magias = BancoDeMagias.todas;
    final armas = BancoDeArmas.todas;
    final armaduras = BancoDeArmaduras.todas;

    return '${gerais.length}|${gerais.isEmpty ? '' : gerais.first.key}|'
        '${porClasse.length}:$totalPorClasse:$primeiroClasse|'
        '${divs.length}|${divs.isEmpty ? '' : divs.first.id}|'
        '${magias.length}|${magias.isEmpty ? '' : magias.first.id}|'
        '${armas.length}|${armaduras.length}';
  }

  static void _garantirIndiceAtualizado() {
    final assinatura = _calcularAssinaturaCatalogos();
    if (_assinaturaCache == assinatura) return;

    _indicePoderes = _construirIndicePoderes();
    _indiceMagias = _construirIndiceMagias();
    _indiceItens = _construirIndiceItens();
    _assinaturaCache = assinatura;
  }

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

  /// Executa busca sobre o índice pré-normalizado em memória.
  static List<ResultadoBuscaRegra> buscar({
    String query = '',
    CategoriaBuscaRegra categoria = CategoriaBuscaRegra.todos,
    FiltroEfeitoRegra? efeito,
    Personagem? personagem,
    bool apenasElegiveis = false,
  }) {
    _garantirIndiceAtualizado();

    final tokens = normalizar(query)
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();

    final resultados = <ResultadoBuscaRegra>[];

    bool combina(String textoNorm) {
      if (efeito != null && !efeito.corresponde(textoNorm)) return false;
      for (final tok in tokens) {
        if (!textoNorm.contains(tok)) return false;
      }
      return true;
    }

    if (categoria == CategoriaBuscaRegra.todos ||
        categoria == CategoriaBuscaRegra.poderes) {
      for (final e in _indicePoderes) {
        if (!combina(e.textoNormalizado)) continue;
        final aval = e.idDivindade != null
            ? _avaliarPoderDivindade(
                personagem,
                e.poder!,
                idDivindade: e.idDivindade!,
                nomeDivindade: e.nomeDivindade!,
              )
            : _avaliarPoder(personagem, e.poder!, idClasseDona: e.idClasseDona);

        if (apenasElegiveis && !_ehElegivelOuDisponivel(aval.status)) continue;

        resultados.add(
          ResultadoBuscaRegra(
            id: e.id,
            titulo: e.titulo,
            categoria: e.categoria,
            subtituloFonte: e.subtituloFonte,
            descricao: e.descricao,
            statusRegra: aval.status,
            motivoRegra: aval.motivo,
            poder: e.poder,
          ),
        );
      }
    }

    if (categoria == CategoriaBuscaRegra.todos ||
        categoria == CategoriaBuscaRegra.magias) {
      for (final e in _indiceMagias) {
        if (!combina(e.textoNormalizado)) continue;
        final aval = _avaliarMagia(personagem, e.magia!);

        if (apenasElegiveis && !_ehElegivelOuDisponivel(aval.status)) continue;

        resultados.add(
          ResultadoBuscaRegra(
            id: e.id,
            titulo: e.titulo,
            categoria: e.categoria,
            subtituloFonte: e.subtituloFonte,
            descricao: e.descricao,
            statusRegra: aval.status,
            motivoRegra: aval.motivo,
            magia: e.magia,
          ),
        );
      }
    }

    if (categoria == CategoriaBuscaRegra.todos ||
        categoria == CategoriaBuscaRegra.itens) {
      for (final e in _indiceItens) {
        if (!combina(e.textoNormalizado)) continue;
        resultados.add(
          ResultadoBuscaRegra(
            id: e.id,
            titulo: e.titulo,
            categoria: e.categoria,
            subtituloFonte: e.subtituloFonte,
            descricao: e.descricao,
            statusRegra: StatusRegraItem.informativo,
            motivoRegra: e.motivoInformativo,
          ),
        );
      }
    }

    resultados.sort((a, b) {
      final ordA = _prioridadeStatus(a.statusRegra);
      final ordB = _prioridadeStatus(b.statusRegra);
      if (ordA != ordB) return ordA.compareTo(ordB);
      return a.titulo.compareTo(b.titulo);
    });

    return resultados;
  }

  static bool _ehElegivelOuDisponivel(StatusRegraItem s) =>
      s == StatusRegraItem.elegivel ||
      s == StatusRegraItem.jaPossui ||
      s == StatusRegraItem.informativo;

  static int _prioridadeStatus(StatusRegraItem s) => switch (s) {
    StatusRegraItem.elegivel => 0,
    StatusRegraItem.jaPossui => 1,
    StatusRegraItem.informativo => 2,
    StatusRegraItem.restrito => 3,
  };

  static List<_EntradaIndexada> _construirIndicePoderes() {
    final out = <_EntradaIndexada>[];
    final vistos = <String>{};

    // 1. Poderes Gerais (Combate, Destino, Magia, Tormenta)
    for (final p in BancoDePoderesGerais.todos) {
      final chave = 'geral_${p.key.toLowerCase()}';
      if (!vistos.add(chave)) continue;
      final fonte = _rotuloCategoriaPoderGeral(p.categoria);
      final textoBusca = '${p.nome} $fonte ${p.descricao} ${p.preRequisitoTexto}';
      out.add(
        _EntradaIndexada(
          id: chave,
          titulo: p.nome,
          categoria: CategoriaBuscaRegra.poderes,
          subtituloFonte: fonte,
          descricao: p.preRequisitoTexto.isNotEmpty
              ? '${p.descricao}\nPré-requisito: ${p.preRequisitoTexto}'
              : p.descricao,
          textoNormalizado: normalizar(textoBusca),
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
        out.add(
          _EntradaIndexada(
            id: chave,
            titulo: p.nome,
            categoria: CategoriaBuscaRegra.poderes,
            subtituloFonte: fonte,
            descricao: p.preRequisitoTexto.isNotEmpty
                ? '${p.descricao}\nPré-requisito: ${p.preRequisitoTexto}'
                : p.descricao,
            textoNormalizado: normalizar(textoBusca),
            poder: p,
            idClasseDona: idClasse,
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
        out.add(
          _EntradaIndexada(
            id: chave,
            titulo: p.nome,
            categoria: CategoriaBuscaRegra.poderes,
            subtituloFonte: fonte,
            descricao: p.descricao,
            textoNormalizado: normalizar(textoBusca),
            poder: p,
            idDivindade: div.id,
            nomeDivindade: div.nome,
          ),
        );
      }
    }

    return out;
  }

  static ({StatusRegraItem status, String? motivo}) _avaliarPoderDivindade(
    Personagem? personagem,
    Poder poder, {
    required String idDivindade,
    required String nomeDivindade,
  }) {
    if (personagem == null) {
      return (
        status: StatusRegraItem.informativo,
        motivo: 'Devoção: $nomeDivindade',
      );
    }
    if (personagem.chavesPoderesAtivos.contains(
      poder.key.trim().toLowerCase(),
    )) {
      return (status: StatusRegraItem.jaPossui, motivo: 'Já possui');
    }
    if (personagem.divindade?.id.toLowerCase() == idDivindade.toLowerCase()) {
      return (
        status: StatusRegraItem.elegivel,
        motivo: 'Devoto de $nomeDivindade',
      );
    }
    return (
      status: StatusRegraItem.restrito,
      motivo: 'Requer devoção a $nomeDivindade',
    );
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

  static List<_EntradaIndexada> _construirIndiceMagias() {
    final out = <_EntradaIndexada>[];
    for (final m in BancoDeMagias.todas) {
      final aprimTexto = m.aprimoramentos
          .map((a) => '+${a.custoAdicionalPM} PM: ${a.descricao}')
          .join(' | ');
      final fonte = 'Magia ${m.circulo}º Círculo • ${m.tipo} (${m.escola})';
      final textoBusca = '${m.nome} $fonte ${m.descricao} $aprimTexto';
      out.add(
        _EntradaIndexada(
          id: 'magia_${m.id}',
          titulo: m.nome,
          categoria: CategoriaBuscaRegra.magias,
          subtituloFonte: fonte,
          descricao: aprimTexto.isNotEmpty
              ? '${m.descricao}\nAprimoramentos: $aprimTexto'
              : m.descricao,
          textoNormalizado: normalizar(textoBusca),
          magia: m,
        ),
      );
    }
    return out;
  }

  static ({StatusRegraItem status, String? motivo}) _avaliarMagia(
    Personagem? personagem,
    Magia m,
  ) {
    if (personagem == null) {
      return (
        status: StatusRegraItem.informativo,
        motivo: '${m.circulo}º Círculo',
      );
    }
    if (personagem.magiasConhecidas.contains(m.id)) {
      return (status: StatusRegraItem.jaPossui, motivo: 'Já conhece');
    }
    if (AprendizadoMagiaService.podeAprenderMagiaNoPersonagem(personagem, m)) {
      return (
        status: StatusRegraItem.elegivel,
        motivo: 'Elegível (${m.circulo}º Círculo)',
      );
    }
    return (
      status: StatusRegraItem.restrito,
      motivo: 'Requer ${m.circulo}º Círculo ${m.tipo}',
    );
  }

  static List<_EntradaIndexada> _construirIndiceItens() {
    final out = <_EntradaIndexada>[];

    // 1. Melhorias e Encantos de Armas
    CatalogoItensGeraisEMelhorias.melhoriasArma.forEach((k, desc) {
      final titulo = desc.split('(').first.trim();
      out.add(
        _EntradaIndexada(
          id: 'melhoria_arma_$k',
          titulo: titulo,
          categoria: CategoriaBuscaRegra.itens,
          subtituloFonte: 'Melhoria de Arma (Item Superior)',
          descricao: desc,
          textoNormalizado: normalizar('melhoria arma $k $desc'),
          motivoInformativo: 'Item Superior',
        ),
      );
    });

    CatalogoItensGeraisEMelhorias.encantosArma.forEach((k, desc) {
      final titulo = desc.split('(').first.trim();
      out.add(
        _EntradaIndexada(
          id: 'encanto_arma_$k',
          titulo: titulo,
          categoria: CategoriaBuscaRegra.itens,
          subtituloFonte: 'Encanto de Arma (Item Mágico)',
          descricao: desc,
          textoNormalizado: normalizar('encanto arma magico $k $desc'),
          motivoInformativo: 'Item Mágico',
        ),
      );
    });

    // 2. Melhorias e Encantos de Proteções
    CatalogoItensGeraisEMelhorias.melhoriasProtecao.forEach((k, desc) {
      final titulo = desc.split('(').first.trim();
      out.add(
        _EntradaIndexada(
          id: 'melhoria_prot_$k',
          titulo: titulo,
          categoria: CategoriaBuscaRegra.itens,
          subtituloFonte: 'Melhoria de Proteção (Item Superior)',
          descricao: desc,
          textoNormalizado: normalizar(
            'melhoria armadura escudo protecao $k $desc',
          ),
          motivoInformativo: 'Item Superior',
        ),
      );
    });

    CatalogoItensGeraisEMelhorias.encantosProtecao.forEach((k, desc) {
      final titulo = desc.split('(').first.trim();
      out.add(
        _EntradaIndexada(
          id: 'encanto_prot_$k',
          titulo: titulo,
          categoria: CategoriaBuscaRegra.itens,
          subtituloFonte: 'Encanto de Proteção (Item Mágico)',
          descricao: desc,
          textoNormalizado: normalizar(
            'encanto armadura escudo protecao magico $k $desc',
          ),
          motivoInformativo: 'Item Mágico',
        ),
      );
    });

    // 3. Itens Gerais / Vestuário / Esotéricos
    for (final item in CatalogoItensGeraisEMelhorias.itensGerais) {
      final fonte = 'Item Geral • ${item.categoria.label}';
      out.add(
        _EntradaIndexada(
          id: 'item_${item.key}',
          titulo: item.nome,
          categoria: CategoriaBuscaRegra.itens,
          subtituloFonte: fonte,
          descricao: '${item.descricao} (${item.precoTibar} T\$)',
          textoNormalizado: normalizar('${item.nome} $fonte ${item.descricao}'),
          motivoInformativo: item.categoria.label,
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
      out.add(
        _EntradaIndexada(
          id: 'arma_${arma.key}',
          titulo: arma.nome,
          categoria: CategoriaBuscaRegra.itens,
          subtituloFonte: 'Arma ${arma.proficiencia.label}',
          descricao: desc,
          textoNormalizado: normalizar('${arma.nome} arma $desc'),
          motivoInformativo: 'Crítico $criticoTexto',
        ),
      );
    }

    // 5. Armaduras e Escudos
    for (final prot in BancoDeArmaduras.todas) {
      final desc =
          'Defesa +${prot.bonusDefesa} • Penalidade ${prot.penalidadeArmadura} • ${prot.tipo.label}';
      out.add(
        _EntradaIndexada(
          id: 'prot_${prot.key}',
          titulo: prot.nome,
          categoria: CategoriaBuscaRegra.itens,
          subtituloFonte: prot.tipo.label,
          descricao: desc,
          textoNormalizado: normalizar(
            '${prot.nome} armadura escudo protecao $desc',
          ),
          motivoInformativo: '+${prot.bonusDefesa} Defesa',
        ),
      );
    }

    return out;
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
