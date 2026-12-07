import 'dart:math';
import '../../entities/equipamento/arma.dart';
import '../../entities/personagem/personagem.dart';

/// Opção tática de ataque derivada automaticamente das classes, poderes gerais,
/// raça ou arma do personagem (ex: Ataque Especial, Ataque Extra, Ataque Furtivo,
/// Golpe Divino, Fúria, Frenesi, Golpe Relâmpago, Chifres, Estilo de Duas Armas).
class OpcaoModificadorAtaque {
  final String id;
  final String nome;
  final String resumo;
  final int custoPm;
  final int bonusAtaque;
  final int bonusDano;
  final int bonusMargemAmeaca; // ex: +2 reduz margem de 19 para 17
  final int bonusMultiplicadorCritico; // ex: +1 aumenta x2 para x3
  final String? dadoExtra; // ex: '2d6', '1d8', '1d4'
  final bool ataqueAdicional; // true = não consome Ação Padrão
  final bool ativoPorPadrao;

  const OpcaoModificadorAtaque({
    required this.id,
    required this.nome,
    required this.resumo,
    this.custoPm = 0,
    this.bonusAtaque = 0,
    this.bonusDano = 0,
    this.bonusMargemAmeaca = 0,
    this.bonusMultiplicadorCritico = 0,
    this.dadoExtra,
    this.ataqueAdicional = false,
    this.ativoPorPadrao = false,
  });
}

/// Resultado consolidado da margem de ameaça e do multiplicador de crítico efetivos
/// combinando a arma base + melhorias/encantos + poderes do personagem (T20 JdA).
class CriticoEfetivoArma {
  final int margemAmeaca;
  final int multiplicadorCritico;
  final List<String> fontes;

  const CriticoEfetivoArma({
    required this.margemAmeaca,
    required this.multiplicadorCritico,
    this.fontes = const [],
  });

  String get formatado {
    final m = margemAmeaca < 20 ? '$margemAmeaca/' : '';
    return '${m}x$multiplicadorCritico';
  }
}

/// Motor genérico de ataques com armas (Arena, LAN e Ficha) cobrindo:
/// - Armas naturais raciais/poderes (Chifres, Mordida, Cauda, Presas Primordiais, Dentes Afiados)
/// - Combate desarmado do Lutador (Briga: 1d6/1d8/1d10/2d6) e Estilo Desarmado
/// - Substituição de atributo no ataque/dano (Acuidade com Arma, Esgrima Mágica, Armeiro, Balística, Abençoar Arma)
/// - Poderes de ataque das 13 classes T20 + Poderes Gerais de Combate
class MotorAtaqueGenericoService {
  const MotorAtaqueGenericoService._();

  static String _norm(String s) => s
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('à', 'a')
      .replaceAll('â', 'a')
      .replaceAll('ã', 'a')
      .replaceAll('é', 'e')
      .replaceAll('ê', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ô', 'o')
      .replaceAll('õ', 'o')
      .replaceAll('ú', 'u')
      .replaceAll('ç', 'c');

  static bool _temPoder(Personagem p, String termo) {
    final alvo = _norm(termo);
    return p.poderesAtivos.any((pod) => _norm(pod.nome).contains(alvo)) ||
        p.chavesPoderesAtivos.any((k) => _norm(k).contains(alvo));
  }

  static int _nivelClasse(Personagem p, String termoClasse) {
    final alvo = _norm(termoClasse);
    int total = 0;
    for (final c in p.classes) {
      if (_norm(c.classeDefinicao.nome).contains(alvo) ||
          _norm(c.classeDefinicao.idClasse).contains(alvo)) {
        total += c.nivel;
      }
    }
    return total;
  }

  /// Calcula a margem de ameaça e o multiplicador de crítico efetivos
  /// somando características inatas da arma + melhorias/encantos + poderes do personagem:
  /// - Crítico Brutal (Bárbaro nv 6+): +1 no multiplicador de crítico
  /// - Ataque Preciso (Geral, arma corpo a corpo de uma mão ou leve, sem escudo): +2 margem, +1 multiplicador
  /// - Bravata Imprudente (Bucaneiro): +2 margem de ameaça
  /// - Mira Apurada (Geral, à distância quando mirando): +2 margem de ameaça
  /// - Ponto Fraco (Caçador, contra presa marcada): +2 margem de ameaça
  /// - Aumento de Crítico / Precisão / Letalidade (poderes/efeitos extras passados nos chips)
  static CriticoEfetivoArma calcularCriticoEfetivo(
    Personagem p,
    Arma arma, {
    bool mirou = false,
    bool presaMarcada = false,
    int bonusMargemExtra = 0,
    int bonusMultiplicadorExtra = 0,
  }) {
    int margem = arma.margemAmeacaEfetiva;
    int mult = arma.multiplicadorCriticoEfetivo;
    final fontes = <String>[];

    if (arma.encantos.contains('AMEACADORA')) fontes.add('Ameaçadora');
    if (arma.melhorias.contains('PRECISA')) fontes.add('Precisa');
    if (arma.melhorias.contains('MATERIAL_MITRAL')) fontes.add('Mitral');
    if (arma.melhorias.contains('MACICA')) fontes.add('Maciça');

    // Bárbaro nv 6+ — Crítico Brutal (+1 no multiplicador de crítico; +2 se também tiver poder/efeito adicional explícito)
    final nvBarbaro = _nivelClasse(p, 'barbaro');
    if (nvBarbaro >= 6 || _temPoder(p, 'critico brutal')) {
      mult += 1;
      fontes.add('Crítico Brutal (+1x)');
    }

    // Poder Geral — Ataque Preciso (+2 margem e +1 multiplicador com arma empunhada de 1 mão ou leve, sem escudo)
    if (_temPoder(p, 'ataque preciso') &&
        !arma.ehNaturalOuDesarmada &&
        arma.ehCorpoACorpo &&
        arma.empunhadura != EmpunhaduraArma.duasMaos &&
        p.escudoEquipado == null) {
      margem -= 2;
      mult += 1;
      fontes.add('Ataque Preciso (+2 margem, +1x)');
    }

    // Bucaneiro — Bravata Imprudente (+2 margem de ameaça)
    if (_temPoder(p, 'bravata imprudente')) {
      margem -= 2;
      fontes.add('Bravata Imprudente (+2 margem)');
    }

    // Geral — Mira Apurada (+2 margem de ameaça ao mirar com arma à distância)
    if (mirou && arma.ehADistancia && _temPoder(p, 'mira apurada')) {
      margem -= 2;
      fontes.add('Mira Apurada (+2 margem)');
    }

    // Caçador — Ponto Fraco (+2 margem de ameaça contra presa marcada)
    if (presaMarcada && _temPoder(p, 'ponto fraco')) {
      margem -= 2;
      fontes.add('Ponto Fraco (+2 margem)');
    }

    if (bonusMargemExtra > 0) {
      margem -= bonusMargemExtra;
    }
    if (bonusMultiplicadorExtra > 0) {
      mult += bonusMultiplicadorExtra;
    }

    return CriticoEfetivoArma(
      margemAmeaca: margem.clamp(1, 20),
      multiplicadorCritico: max(2, mult),
      fontes: List.unmodifiable(fontes),
    );
  }

  /// Gera as armas naturais raciais e o ataque desarmado (Briga / Estilo Desarmado)
  /// automaticamente para exibir na Ficha e usar em combate (Arena e LAN).
  static List<Arma> armasInatasDoPersonagem(Personagem p) {
    final resultado = <Arma>[];
    final racaId = _norm(p.raca?.id ?? '');
    final racaNome = _norm(p.raca?.nome ?? '');
    final chaves = p.chavesPoderesAtivos;

    // 1. Armas naturais raciais e de poderes
    if (racaId == 'minotauro' ||
        racaNome.contains('minotauro') ||
        chaves.contains('chifres') ||
        _temPoder(p, 'chifres')) {
      resultado.add(
        const Arma(
          key: 'natural_chifres',
          nome: 'Chifres (Natural)',
          proficiencia: ProficienciaArma.simples,
          empunhadura: EmpunhaduraArma.leve,
          proposito: PropositoArma.corpoACorpo,
          dano: '1d6',
          alcance: '1,5m',
          tipoDano: TipoDanoArma.perfuracao,
          espacos: 0,
          descricao:
              'Arma natural (Minotauro). 1x/rodada, ao usar Agredir com outra arma, pode gastar 1 PM para ataque extra.',
        ),
      );
    }

    if (racaId == 'trog' ||
        racaNome.contains('trog') ||
        chaves.contains('mordida') ||
        _temPoder(p, 'mordida')) {
      resultado.add(
        const Arma(
          key: 'natural_mordida',
          nome: 'Mordida (Natural)',
          proficiencia: ProficienciaArma.simples,
          empunhadura: EmpunhaduraArma.leve,
          proposito: PropositoArma.corpoACorpo,
          dano: '1d6',
          alcance: '1,5m',
          tipoDano: TipoDanoArma.perfuracao,
          espacos: 0,
          descricao:
              'Arma natural (Trog). 1x/rodada, ao usar Agredir com outra arma, pode gastar 1 PM para ataque extra.',
        ),
      );
    }

    if (racaId.contains('nagah') ||
        racaNome.contains('nagah') ||
        chaves.contains('cauda_nagah')) {
      resultado.add(
        const Arma(
          key: 'natural_cauda',
          nome: 'Cauda (Natural)',
          proficiencia: ProficienciaArma.simples,
          empunhadura: EmpunhaduraArma.leve,
          proposito: PropositoArma.corpoACorpo,
          dano: '1d6',
          alcance: '1,5m',
          tipoDano: TipoDanoArma.impacto,
          espacos: 0,
          descricao:
              'Arma natural (Nagah). 1x/rodada, ao usar Agredir com outra arma, pode gastar 1 PM para ataque extra.',
        ),
      );
    }

    if (chaves.contains('presas_primordiais') ||
        _temPoder(p, 'presas primordiais')) {
      resultado.add(
        const Arma(
          key: 'natural_presas_primordiais',
          nome: 'Presas Primordiais (Natural)',
          proficiencia: ProficienciaArma.simples,
          empunhadura: EmpunhaduraArma.leve,
          proposito: PropositoArma.corpoACorpo,
          dano: '1d6',
          alcance: '1,5m',
          tipoDano: TipoDanoArma.perfuracao,
          espacos: 0,
          descricao:
              'Arma natural (Presas Primordiais). 1 PM por cena; 1x/rodada pode gastar 1 PM para ataque extra.',
        ),
      );
    }

    if (chaves.contains('dentes_afiados') || _temPoder(p, 'dentes afiados')) {
      resultado.add(
        const Arma(
          key: 'natural_dentes_afiados',
          nome: 'Dentes Afiados (Natural)',
          proficiencia: ProficienciaArma.simples,
          empunhadura: EmpunhaduraArma.leve,
          proposito: PropositoArma.corpoACorpo,
          dano: '1d4',
          alcance: '1,5m',
          tipoDano: TipoDanoArma.corte,
          espacos: 0,
          descricao:
              'Arma natural (Dentes Afiados). 1x/rodada pode gastar 1 PM para ataque extra.',
        ),
      );
    }

    // 2. Combate Desarmado (Lutador: Briga; Estilo Desarmado; ou Ataque Desarmado básico 1d3 não letal para qualquer criatura)
    final nvLutador = _nivelClasse(p, 'lutador');
    final temEstiloDesarmado = _temPoder(p, 'estilo desarmado');
    if (nvLutador > 0 || temEstiloDesarmado) {
      final danoBriga = nvLutador >= 13
          ? '2d6'
          : nvLutador >= 9
          ? '1d10'
          : nvLutador >= 5
          ? '1d8'
          : '1d6';
      resultado.add(
        Arma(
          key: 'natural_ataque_desarmado',
          nome: nvLutador > 0
              ? 'Ataque Desarmado (Briga $danoBriga)'
              : 'Ataque Desarmado (Estilo)',
          proficiencia: ProficienciaArma.simples,
          empunhadura: EmpunhaduraArma.leve,
          proposito: PropositoArma.corpoACorpo,
          dano: danoBriga,
          alcance: '1,5m',
          tipoDano: TipoDanoArma.impacto,
          espacos: 0,
          propriedades: const ['desarmado'],
          descricao: nvLutador > 0
              ? 'Briga (Lutador nv $nvLutador): dano desarmado letal escalonado.'
              : 'Estilo Desarmado: ataques desarmados causam 1d6 de dano letal.',
        ),
      );
    } else if (p.formaSelvagemAtiva == null) {
      // Todo personagem possui um único ataque desarmado (1d3 impacto não letal)
      resultado.add(
        const Arma(
          key: 'natural_ataque_desarmado',
          nome: 'Ataque Desarmado',
          proficiencia: ProficienciaArma.simples,
          empunhadura: EmpunhaduraArma.leve,
          proposito: PropositoArma.corpoACorpo,
          dano: '1d3',
          alcance: '1,5m',
          tipoDano: TipoDanoArma.impacto,
          espacos: 0,
          propriedades: ['desarmado', 'nao_letal'],
          descricao:
              'Soco, chute ou golpe com o próprio corpo. Arma leve corpo a corpo, dano de impacto não letal (1d3). Não afetado por efeitos de objetos/armas empunhadas.',
        ),
      );
    }

    return resultado;
  }

  /// Delta extra no teste de ataque por poderes que substituem FOR por outro atributo
  /// (Acuidade com Arma -> DES, Esgrima Mágica -> CAR, Armeiro/Balística -> INT, Abençoar Arma -> SAB).
  static ({int deltaAtaque, int deltaDano, String? fonte})
  calcularSubstituicaoAtributo(Personagem p, Arma arma) {
    final modFor = p.getValorFinal('FOR');
    final modDes = p.getValorFinal('DES');
    final modInt = p.getValorFinal('INT');
    final modSab = p.getValorFinal('SAB');
    final modCar = p.getValorFinal('CAR');

    int melhorAtq = 0;
    int melhorDano = 0;
    String? fonte;

    // 1. Acuidade com Arma (arma leve, ágil ou arremesso -> usa DES no ataque e dano)
    if (_temPoder(p, 'acuidade com arma') &&
        arma.ehCorpoACorpo &&
        (arma.empunhadura == EmpunhaduraArma.leve ||
            arma.ehAgil ||
            arma.proposito == PropositoArma.arremesso) &&
        modDes > modFor) {
      melhorAtq = modDes - modFor;
      melhorDano = modDes - modFor;
      fonte = 'Acuidade com Arma (DES)';
    }

    // 2. Esgrima Mágica (Bardo): usa Atuação (CAR) no ataque corpo a corpo
    if (_temPoder(p, 'esgrima magica') && arma.ehCorpoACorpo && modCar > modFor) {
      final diff = modCar - modFor;
      if (diff > melhorAtq) {
        melhorAtq = diff;
        fonte = 'Esgrima Mágica (CAR)';
      }
    }

    // 3. Armeiro (Inventor): usa INT no ataque e dano corpo a corpo
    if (_temPoder(p, 'armeiro') && arma.ehCorpoACorpo && modInt > modFor) {
      final diff = modInt - modFor;
      if (diff > melhorAtq) {
        melhorAtq = diff;
        melhorDano = diff;
        fonte = 'Armeiro (INT)';
      }
    }

    // 4. Balística (Inventor): usa INT no ataque/dano à distância
    if (_temPoder(p, 'balistica') && !arma.ehCorpoACorpo && modInt > modDes) {
      final diff = modInt - modDes;
      if (diff > melhorAtq) {
        melhorAtq = diff;
        melhorDano = max(melhorDano, diff);
        fonte = 'Balística (INT)';
      }
    }

    // 5. Abençoar Arma (Clérigo): usa SAB no ataque e dano
    if (_temPoder(p, 'abencoar arma') && arma.ehCorpoACorpo && modSab > modFor) {
      final diff = modSab - modFor;
      if (diff > melhorAtq) {
        melhorAtq = diff;
        melhorDano = diff;
        fonte = 'Abençoar Arma (SAB)';
      }
    }

    return (deltaAtaque: melhorAtq, deltaDano: melhorDano, fonte: fonte);
  }

  /// Retorna todas as opções táticas de ataque disponíveis para o personagem com [arma],
  /// cobrindo as 13 classes T20, poderes gerais e armas naturais.
  static List<OpcaoModificadorAtaque> opcoesPara(Personagem p, Arma arma) {
    final opcoes = <OpcaoModificadorAtaque>[];
    final modFor = p.getValorFinal('FOR');
    final modInt = p.getValorFinal('INT');
    final modSab = p.getValorFinal('SAB');
    final modCar = p.getValorFinal('CAR');

    // === ARMA NATURAL EXTRA (Chifres, Mordida, Cauda, Presas, Dentes) ===
    if (arma.key.startsWith('natural_') &&
        arma.key != 'natural_ataque_desarmado') {
      opcoes.add(
        const OpcaoModificadorAtaque(
          id: 'arma_natural_extra',
          nome: 'Ataque Extra (Arma Natural)',
          resumo: '1 PM • ataque extra após Agredir (sem Ação Padrão)',
          custoPm: 1,
          ataqueAdicional: true,
        ),
      );
    }

    // === GUERREIRO ===
    final nvGuer = _nivelClasse(p, 'guerreiro');
    if (nvGuer > 0 || _temPoder(p, 'ataque especial')) {
      final degrau = nvGuer >= 17
          ? 5
          : nvGuer >= 13
          ? 4
          : nvGuer >= 9
          ? 3
          : nvGuer >= 5
          ? 2
          : 1;
      final bonusAtqEsp = degrau * 4;
      opcoes.add(
        OpcaoModificadorAtaque(
          id: 'guerreiro_ataque_especial_atq',
          nome: 'Ataque Especial (+$bonusAtqEsp Atq)',
          resumo: '$degrau PM • +$bonusAtqEsp no teste de ataque',
          custoPm: degrau,
          bonusAtaque: bonusAtqEsp,
        ),
      );
      opcoes.add(
        OpcaoModificadorAtaque(
          id: 'guerreiro_ataque_especial_dano',
          nome: 'Ataque Especial (+$bonusAtqEsp Dano)',
          resumo: '$degrau PM • +$bonusAtqEsp na rolagem de dano',
          custoPm: degrau,
          bonusDano: bonusAtqEsp,
        ),
      );
      if (degrau >= 2) {
        final metade = bonusAtqEsp ~/ 2;
        opcoes.add(
          OpcaoModificadorAtaque(
            id: 'guerreiro_ataque_especial_div',
            nome: 'Ataque Especial (+$metade/+${bonusAtqEsp - metade})',
            resumo: '$degrau PM • +$metade Atq e +${bonusAtqEsp - metade} Dano',
            custoPm: degrau,
            bonusAtaque: metade,
            bonusDano: bonusAtqEsp - metade,
          ),
        );
      }
    }
    if (nvGuer >= 6 || _temPoder(p, 'ataque extra')) {
      opcoes.add(
        const OpcaoModificadorAtaque(
          id: 'guerreiro_ataque_extra',
          nome: 'Ataque Extra',
          resumo: '2 PM • ataque adicional (sem Ação Padrão)',
          custoPm: 2,
          ataqueAdicional: true,
        ),
      );
    }
    if (_temPoder(p, 'especializacao em arma')) {
      opcoes.add(
        const OpcaoModificadorAtaque(
          id: 'guerreiro_especializacao_arma',
          nome: 'Especialização em Arma',
          resumo: '+2 Dano',
          bonusDano: 2,
          ativoPorPadrao: true,
        ),
      );
    }

    // === BÁRBARO ===
    final nvBarb = _nivelClasse(p, 'barbaro');
    if (nvBarb > 0 || _temPoder(p, 'furia')) {
      final bonusFuria = nvBarb >= 16
          ? 5
          : nvBarb >= 11
          ? 4
          : nvBarb >= 6
          ? 3
          : 2;
      opcoes.add(
        OpcaoModificadorAtaque(
          id: 'barbaro_furia',
          nome: 'Fúria (+$bonusFuria Atq/Dano)',
          resumo: '2 PM • +$bonusFuria ataque e dano corpo a corpo',
          custoPm: 2,
          bonusAtaque: bonusFuria,
          bonusDano: bonusFuria,
        ),
      );
    }
    if (_temPoder(p, 'frenesi')) {
      opcoes.add(
        const OpcaoModificadorAtaque(
          id: 'barbaro_frenesi',
          nome: 'Frenesi',
          resumo: '2 PM • ataque extra em fúria (sem Ação Padrão)',
          custoPm: 2,
          ataqueAdicional: true,
        ),
      );
    }
    if (_temPoder(p, 'golpe poderoso')) {
      opcoes.add(
        OpcaoModificadorAtaque(
          id: 'barbaro_golpe_poderoso',
          nome: 'Golpe Poderoso',
          resumo: '1 PM • +${arma.dano} de dano extra',
          custoPm: 1,
          dadoExtra: arma.dano,
        ),
      );
    }

    // === PALADINO ===
    final nvPal = _nivelClasse(p, 'paladino');
    if (nvPal > 0 || _temPoder(p, 'golpe divino')) {
      final dadosLuz = 1 + ((nvPal - 1).clamp(0, 19) ~/ 4);
      final bonusCar = max(0, modCar);
      opcoes.add(
        OpcaoModificadorAtaque(
          id: 'paladino_golpe_divino',
          nome: 'Golpe Divino (+$bonusCar Atq, +${dadosLuz}d8)',
          resumo: '2 PM • +CAR no ataque e +${dadosLuz}d8 dano de luz',
          custoPm: 2,
          bonusAtaque: bonusCar,
          dadoExtra: '${dadosLuz}d8',
        ),
      );
    }
    if (_temPoder(p, 'vindicacao')) {
      opcoes.add(
        const OpcaoModificadorAtaque(
          id: 'paladino_vindicacao',
          nome: 'Julgamento: Vindicação',
          resumo: '2 PM • +1 Atq e +1d8 Dano',
          custoPm: 2,
          bonusAtaque: 1,
          dadoExtra: '1d8',
        ),
      );
    }

    // === LADINO ===
    final nvLad = _nivelClasse(p, 'ladino');
    if (nvLad > 0 || _temPoder(p, 'ataque furtivo')) {
      final dadosFurtivo = 1 + ((nvLad - 1).clamp(0, 19) ~/ 2);
      opcoes.add(
        OpcaoModificadorAtaque(
          id: 'ladino_ataque_furtivo',
          nome: 'Ataque Furtivo (+${dadosFurtivo}d6)',
          resumo: '0 PM • alvo desprevenido ou flanqueado',
          dadoExtra: '${dadosFurtivo}d6',
        ),
      );
    }
    if (_temPoder(p, 'assassinar')) {
      final dadosFurtivo = 1 + ((nvLad - 1).clamp(0, 19) ~/ 2);
      opcoes.add(
        OpcaoModificadorAtaque(
          id: 'ladino_assassinar',
          nome: 'Assassinar (+${dadosFurtivo}d6 extra)',
          resumo: '3 PM • dobra os dados de Ataque Furtivo',
          custoPm: 3,
          dadoExtra: '${dadosFurtivo}d6',
        ),
      );
    }

    // === LUTADOR ===
    final nvLut = _nivelClasse(p, 'lutador');
    if (nvLut > 0 || _temPoder(p, 'golpe relampago')) {
      opcoes.add(
        const OpcaoModificadorAtaque(
          id: 'lutador_golpe_relampago',
          nome: 'Golpe Relâmpago',
          resumo: '1 PM • ataque desarmado extra (sem Ação Padrão)',
          custoPm: 1,
          ataqueAdicional: true,
        ),
      );
    }
    if (_temPoder(p, 'trocacao')) {
      opcoes.add(
        const OpcaoModificadorAtaque(
          id: 'lutador_trocacao',
          nome: 'Trocação',
          resumo: '1 PM • ataque desarmado adicional consecutivo',
          custoPm: 1,
          ataqueAdicional: true,
        ),
      );
    }
    if (_temPoder(p, 'golpe imprudente')) {
      opcoes.add(
        const OpcaoModificadorAtaque(
          id: 'lutador_golpe_imprudente',
          nome: 'Golpe Imprudente',
          resumo: '+2 Atq (você fica -2 Defesa até próximo turno)',
          bonusAtaque: 2,
        ),
      );
    }

    // === CAÇADOR ===
    final nvCac = _nivelClasse(p, 'cacador');
    if (nvCac > 0 || _temPoder(p, 'marca da presa')) {
      final dadoMarca = nvCac >= 17
          ? '1d12'
          : nvCac >= 13
          ? '1d10'
          : nvCac >= 9
          ? '1d8'
          : nvCac >= 5
          ? '1d6'
          : '1d4';
      opcoes.add(
        OpcaoModificadorAtaque(
          id: 'cacador_marca_presa',
          nome: 'Marca da Presa (+$dadoMarca)',
          resumo: '1 PM • +$dadoMarca dano contra a presa marcada',
          custoPm: 1,
          dadoExtra: dadoMarca,
        ),
      );
    }
    if (_temPoder(p, 'arqueiro') && !arma.ehCorpoACorpo && modSab > 0) {
      opcoes.add(
        OpcaoModificadorAtaque(
          id: 'cacador_arqueiro',
          nome: 'Arqueiro (+$modSab Dano)',
          resumo: '+SAB no dano à distância',
          bonusDano: modSab,
          ativoPorPadrao: true,
        ),
      );
    }
    if (_temPoder(p, 'escaramuca')) {
      opcoes.add(
        const OpcaoModificadorAtaque(
          id: 'cacador_escaramuca',
          nome: 'Escaramuça (+1d8)',
          resumo: '+1d8 dano após mover 6m+',
          dadoExtra: '1d8',
        ),
      );
    }
    if (_temPoder(p, 'bote')) {
      opcoes.add(
        const OpcaoModificadorAtaque(
          id: 'cacador_bote',
          nome: 'Bote (Ataque Extra)',
          resumo: 'Ataque extra na investida (sem Ação Padrão)',
          ataqueAdicional: true,
        ),
      );
    }

    // === BUCANEIRO ===
    if (_temPoder(p, 'audacia') && modCar > 0) {
      opcoes.add(
        OpcaoModificadorAtaque(
          id: 'bucaneiro_audacia',
          nome: 'Audácia (+$modCar Atq)',
          resumo: '2 PM • soma Carisma no teste',
          custoPm: 2,
          bonusAtaque: modCar,
        ),
      );
    }
    if (_temPoder(p, 'esgrimista') &&
        arma.ehCorpoACorpo &&
        (arma.empunhadura == EmpunhaduraArma.leve || arma.ehAgil) &&
        modInt > 0) {
      opcoes.add(
        OpcaoModificadorAtaque(
          id: 'bucaneiro_esgrimista',
          nome: 'Esgrimista (+$modInt Dano)',
          resumo: '+INT no dano com arma leve/ágil',
          bonusDano: modInt,
          ativoPorPadrao: true,
        ),
      );
    }
    if (_temPoder(p, 'pistoleiro') && !arma.ehCorpoACorpo) {
      opcoes.add(
        const OpcaoModificadorAtaque(
          id: 'bucaneiro_pistoleiro',
          nome: 'Pistoleiro (+2 Dano)',
          resumo: '+2 dano com arma de fogo',
          bonusDano: 2,
        ),
      );
    }

    // === CAVALEIRO ===
    final nvCav = _nivelClasse(p, 'cavaleiro');
    if (nvCav > 0 || _temPoder(p, 'duelo')) {
      final bDuelo = nvCav >= 16
          ? 5
          : nvCav >= 11
          ? 4
          : nvCav >= 6
          ? 3
          : 2;
      opcoes.add(
        OpcaoModificadorAtaque(
          id: 'cavaleiro_duelo',
          nome: 'Duelo (+$bDuelo Atq/Dano)',
          resumo: '2 PM • +$bDuelo em ataque e dano contra o oponente',
          custoPm: 2,
          bonusAtaque: bDuelo,
          bonusDano: bDuelo,
        ),
      );
    }
    if (_temPoder(p, 'investida destruidora')) {
      opcoes.add(
        const OpcaoModificadorAtaque(
          id: 'cavaleiro_investida_destruidora',
          nome: 'Investida Destruidora (+2d8)',
          resumo: '2 PM • +2d8 dano na investida',
          custoPm: 2,
          dadoExtra: '2d8',
        ),
      );
    }

    // === BARDO ===
    if (_temPoder(p, 'golpe elemental')) {
      opcoes.add(
        const OpcaoModificadorAtaque(
          id: 'bardo_golpe_elemental',
          nome: 'Golpe Elemental (+1d6)',
          resumo: '2 PM • +1d6 dano elemental',
          custoPm: 2,
          dadoExtra: '1d6',
        ),
      );
    }

    // === INVENTOR ===
    if ((_nivelClasse(p, 'inventor') > 0 || _temPoder(p, 'engenhosidade')) &&
        modInt > 0) {
      opcoes.add(
        OpcaoModificadorAtaque(
          id: 'inventor_engenhosidade',
          nome: 'Engenhosidade (+$modInt Atq)',
          resumo: '2 PM • soma Inteligência no teste',
          custoPm: 2,
          bonusAtaque: modInt,
        ),
      );
    }
    if (_temPoder(p, 'ajuste de mira') && !arma.ehCorpoACorpo && modInt > 0) {
      opcoes.add(
        OpcaoModificadorAtaque(
          id: 'inventor_ajuste_mira',
          nome: 'Ajuste de Mira (+$modInt Dano)',
          resumo: '+INT no dano à distância',
          bonusDano: modInt,
        ),
      );
    }

    // === NOBRE ===
    if (_nivelClasse(p, 'nobre') > 0 || _temPoder(p, 'orgulho')) {
      opcoes.add(
        const OpcaoModificadorAtaque(
          id: 'nobre_orgulho',
          nome: 'Orgulho (+2 Atq)',
          resumo: '1 PM • +2 no teste (cumulável até Carisma)',
          custoPm: 1,
          bonusAtaque: 2,
        ),
      );
    }

    // === DRUIDA ===
    if (_temPoder(p, 'aspecto do verao')) {
      opcoes.add(
        const OpcaoModificadorAtaque(
          id: 'druida_aspecto_verao',
          nome: 'Aspecto do Verão (+1d6 fogo)',
          resumo: '1 PM • +1d6 dano de fogo',
          custoPm: 1,
          dadoExtra: '1d6',
        ),
      );
    }

    // === PODERES GERAIS DE COMBATE ===
    // Seção 6.5: Armas Duplas contam como 1 mão + leve para Estilo de Duas Armas
    // Armas naturais/desarmadas não são empunhadas, portanto não acionam Estilo de Duas Armas
    final compativelDuasArmas = !arma.ehNaturalOuDesarmada &&
        (arma.ehDupla || arma.empunhadura != EmpunhaduraArma.duasMaos);
    if (_temPoder(p, 'estilo de duas armas') && compativelDuasArmas) {
      final temAmbidestria = _temPoder(p, 'ambidestria');
      final sufixoDupla = arma.ehDupla ? ' • Arma Dupla' : '';
      opcoes.add(
        OpcaoModificadorAtaque(
          id: 'geral_duas_armas',
          nome: temAmbidestria
              ? 'Ambidestria (2º Ataque$sufixoDupla)'
              : 'Estilo de Duas Armas (-2 Atq$sufixoDupla)',
          resumo: temAmbidestria
              ? '0 PM • ataque com arma secundária sem penalidade'
              : '0 PM • ataque secundário (-2 nos ataques)',
          bonusAtaque: temAmbidestria ? 0 : -2,
          ataqueAdicional: true,
        ),
      );
    }
    if (_temPoder(p, 'disparo rapido') && !arma.ehCorpoACorpo) {
      opcoes.add(
        const OpcaoModificadorAtaque(
          id: 'geral_disparo_rapido',
          nome: 'Disparo Rápido (-2 Atq)',
          resumo: '0 PM • disparo adicional (sem Ação Padrão)',
          bonusAtaque: -2,
          ataqueAdicional: true,
        ),
      );
    }
    if (_temPoder(p, 'ataque poderoso') && arma.ehCorpoACorpo) {
      opcoes.add(
        const OpcaoModificadorAtaque(
          id: 'geral_ataque_poderoso',
          nome: 'Ataque Poderoso (-2 Atq, +5 Dano)',
          resumo: '0 PM • troca -2 no ataque por +5 no dano',
          bonusAtaque: -2,
          bonusDano: 5,
        ),
      );
    }
    if (_temPoder(p, 'estilo de uma arma') &&
        arma.ehCorpoACorpo &&
        arma.empunhadura != EmpunhaduraArma.duasMaos) {
      opcoes.add(
        const OpcaoModificadorAtaque(
          id: 'geral_uma_arma',
          nome: 'Estilo de Uma Arma (+2 Atq)',
          resumo: '+2 no ataque com 1 arma e mão livre',
          bonusAtaque: 2,
          ativoPorPadrao: true,
        ),
      );
    }
    if (_temPoder(p, 'estilo de duas maos') &&
        arma.empunhadura == EmpunhaduraArma.duasMaos) {
      opcoes.add(
        const OpcaoModificadorAtaque(
          id: 'geral_duas_maos',
          nome: 'Estilo de Duas Mãos (+5 Dano)',
          resumo: '+5 no dano com arma de duas mãos',
          bonusDano: 5,
          ativoPorPadrao: true,
        ),
      );
    }
    if (_temPoder(p, 'foco em arma')) {
      opcoes.add(
        const OpcaoModificadorAtaque(
          id: 'geral_foco_arma',
          nome: 'Foco em Arma (+2 Atq)',
          resumo: '+2 no ataque com arma escolhida',
          bonusAtaque: 2,
        ),
      );
    }

    // Evita warning de unused variable quando FOR não é necessário em todas as branches
    if (modFor < -999) return opcoes;
    return opcoes;
  }
}
