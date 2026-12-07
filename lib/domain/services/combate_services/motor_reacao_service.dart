import 'dart:math';
import 'package:equatable/equatable.dart';
import '../../entities/personagem/personagem.dart';

enum TipoEfeitoReacao {
  bonusDefesa, // +X na Defesa contra o ataque (pode anular o acerto!)
  reducaoDanoFixa, // RD X contra o ataque (ex: Campo de Força RD 30, Bloqueio com Escudo)
  metadeDano, // Reduz dano à metade (ex: Durão, Rolamento Defensivo)
  evitarTotal, // Evita completamente o golpe (ex: Salto Dimensional reação)
  apararOposto, // Teste de ataque oposto contra o ataque inimigo (Aparar)
}

/// Opção de reação defensiva disponível para um personagem conforme sua ficha.
class OpcaoReacaoDefensiva extends Equatable {
  final String id;
  final String nome;
  final String resumo;
  final int custoPm;
  final TipoEfeitoReacao tipo;
  final int valor; // bônus de Defesa ou RD
  final bool aplicaCaido;

  const OpcaoReacaoDefensiva({
    required this.id,
    required this.nome,
    required this.resumo,
    required this.custoPm,
    required this.tipo,
    this.valor = 0,
    this.aplicaCaido = false,
  });

  @override
  List<Object?> get props => [id, nome, resumo, custoPm, tipo, valor, aplicaCaido];
}

/// Resultado da resolução de uma reação defensiva contra um golpe.
class ResultadoReacaoDefensiva {
  final bool evitouAcerto;
  final int danoFinal;
  final int custoPm;
  final bool ficouCaido;
  final String logResumo;

  const ResultadoReacaoDefensiva({
    required this.evitouAcerto,
    required this.danoFinal,
    required this.custoPm,
    this.ficouCaido = false,
    required this.logResumo,
  });
}

/// Detector e resolvedor genérico de Reações Defensivas de Tormenta 20.
///
/// Em T20, reações são infinitas enquanto o personagem tiver PM/recursos.
/// Só retorna opções que o personagem REALMENTE possui na ficha e pode pagar.
class MotorReacaoService {
  const MotorReacaoService._();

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

  static bool _temMagia(Personagem p, String termo) {
    final alvo = _norm(termo);
    return p.magiasConhecidas.any((m) => _norm(m).contains(alvo));
  }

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

  /// Lista apenas as reações defensivas que [p] possui na ficha e consegue pagar com [pmAtual].
  static List<OpcaoReacaoDefensiva> opcoesParaHeroi(
    Personagem p, {
    required int pmAtual,
    bool ehCorpoACorpo = true,
  }) {
    final opcoes = <OpcaoReacaoDefensiva>[];

    void addSePuder(OpcaoReacaoDefensiva op) {
      if (pmAtual >= op.custoPm) opcoes.add(op);
    }

    // === MAGIAS DE REAÇÃO ===
    if (_temMagia(p, 'campo_de_forca') || _temMagia(p, 'campo de forca')) {
      addSePuder(
        const OpcaoReacaoDefensiva(
          id: 'reacao_campo_de_forca',
          nome: 'Campo de Força (RD 30)',
          resumo: '4 PM • reação: reduz o dano deste golpe em 30 (RD 30)',
          custoPm: 4,
          tipo: TipoEfeitoReacao.reducaoDanoFixa,
          valor: 30,
        ),
      );
    }

    if (_temMagia(p, 'armadura_arcana') || _temMagia(p, 'armadura arcana')) {
      addSePuder(
        const OpcaoReacaoDefensiva(
          id: 'reacao_armadura_arcana',
          nome: 'Armadura Arcana (+6 Def)',
          resumo: '2 PM • reação (+1 PM): +6 na Defesa contra este ataque',
          custoPm: 2,
          tipo: TipoEfeitoReacao.bonusDefesa,
          valor: 6,
        ),
      );
    }

    if (_temMagia(p, 'escudo_da_fe') || _temMagia(p, 'escudo da fe')) {
      addSePuder(
        const OpcaoReacaoDefensiva(
          id: 'reacao_escudo_da_fe',
          nome: 'Escudo da Fé (+2 Def)',
          resumo: '1 PM • reação: +2 na Defesa contra este ataque',
          custoPm: 1,
          tipo: TipoEfeitoReacao.bonusDefesa,
          valor: 2,
        ),
      );
    }

    if (_temMagia(p, 'salto_dimensional') || _temMagia(p, 'salto dimensional')) {
      addSePuder(
        const OpcaoReacaoDefensiva(
          id: 'reacao_salto_dimensional',
          nome: 'Salto Dimensional (Evitar)',
          resumo: '4 PM • reação (+1 PM): teleporta para fora do golpe',
          custoPm: 4,
          tipo: TipoEfeitoReacao.evitarTotal,
        ),
      );
    }

    if (_temMagia(p, 'alterar_destino') || _temMagia(p, 'alterar destino')) {
      addSePuder(
        const OpcaoReacaoDefensiva(
          id: 'reacao_alterar_destino',
          nome: 'Alterar Destino (+10 Def)',
          resumo: '15 PM • reação: +10 na Defesa contra este ataque',
          custoPm: 15,
          tipo: TipoEfeitoReacao.bonusDefesa,
          valor: 10,
        ),
      );
    }

    // === PODERES DE CLASSE E GERAIS DE REAÇÃO ===
    if (_nivelClasse(p, 'guerreiro') >= 3 || _temPoder(p, 'durao')) {
      addSePuder(
        const OpcaoReacaoDefensiva(
          id: 'reacao_durao',
          nome: 'Durão (Metade do dano)',
          resumo: '3 PM • Guerreiro: reduz o dano sofrido à metade',
          custoPm: 3,
          tipo: TipoEfeitoReacao.metadeDano,
        ),
      );
    }

    if (_temPoder(p, 'rolamento defensivo')) {
      addSePuder(
        const OpcaoReacaoDefensiva(
          id: 'reacao_rolamento_defensivo',
          nome: 'Rolamento Defensivo (Metade)',
          resumo: '2 PM • Ladino: reduz dano à metade e fica Caído',
          custoPm: 2,
          tipo: TipoEfeitoReacao.metadeDano,
          aplicaCaido: true,
        ),
      );
    }

    if (ehCorpoACorpo && _temPoder(p, 'aparar')) {
      addSePuder(
        const OpcaoReacaoDefensiva(
          id: 'reacao_aparar',
          nome: 'Aparar (Teste Oposto)',
          resumo: '1 PM • Bucaneiro: rola ataque contra o golpe para bloqueá-lo',
          custoPm: 1,
          tipo: TipoEfeitoReacao.apararOposto,
        ),
      );
    }

    if (_temPoder(p, 'bloqueio com escudo') && p.escudoEquipado != null) {
      final rdEscudo = max(1, p.bonusEscudo);
      addSePuder(
        OpcaoReacaoDefensiva(
          id: 'reacao_bloqueio_escudo',
          nome: 'Bloqueio com Escudo (RD $rdEscudo)',
          resumo: '1 PM • recebe RD $rdEscudo contra este ataque',
          custoPm: 1,
          tipo: TipoEfeitoReacao.reducaoDanoFixa,
          valor: rdEscudo,
        ),
      );
    }

    if (_temPoder(p, 'forca dos penhascos')) {
      addSePuder(
        const OpcaoReacaoDefensiva(
          id: 'reacao_forca_penhascos',
          nome: 'Força dos Penhascos (RD 10)',
          resumo: '1 PM • Druida: recebe RD 10 contra este ataque',
          custoPm: 1,
          tipo: TipoEfeitoReacao.reducaoDanoFixa,
          valor: 10,
        ),
      );
    }

    if (_nivelClasse(p, 'cavaleiro') >= 1 || _temPoder(p, 'baluarte')) {
      addSePuder(
        const OpcaoReacaoDefensiva(
          id: 'reacao_baluarte',
          nome: 'Baluarte (+2 Def)',
          resumo: '1 PM • Cavaleiro: +2 na Defesa contra este ataque',
          custoPm: 1,
          tipo: TipoEfeitoReacao.bonusDefesa,
          valor: 2,
        ),
      );
    }

    return opcoes;
  }

  /// Resolve matematicamente a reação escolhida contra um ataque que acertou.
  static ResultadoReacaoDefensiva aplicarReacao({
    required OpcaoReacaoDefensiva opcao,
    required String defensorNome,
    required int totalAtaqueInimigo,
    required int defesaOriginal,
    required int danoOriginal,
    int bonusAtaqueDefensor = 0,
    Random? rng,
  }) {
    switch (opcao.tipo) {
      case TipoEfeitoReacao.bonusDefesa:
        final novaDef = defesaOriginal + opcao.valor;
        if (totalAtaqueInimigo < novaDef) {
          return ResultadoReacaoDefensiva(
            evitouAcerto: true,
            danoFinal: 0,
            custoPm: opcao.custoPm,
            logResumo:
                '🛡️ $defensorNome reagiu com ${opcao.nome} (-${opcao.custoPm} PM): Defesa subiu para $novaDef (vs Atq $totalAtaqueInimigo) — GOLPE BLOQUEADO!',
          );
        }
        return ResultadoReacaoDefensiva(
          evitouAcerto: false,
          danoFinal: danoOriginal,
          custoPm: opcao.custoPm,
          logResumo:
              '🛡️ $defensorNome reagiu com ${opcao.nome} (-${opcao.custoPm} PM, DEF $novaDef), mas o ataque ($totalAtaqueInimigo) ainda acertou!',
        );

      case TipoEfeitoReacao.reducaoDanoFixa:
        final reduzido = max(0, danoOriginal - opcao.valor);
        return ResultadoReacaoDefensiva(
          evitouAcerto: reduzido == 0,
          danoFinal: reduzido,
          custoPm: opcao.custoPm,
          logResumo:
              '🛡️ $defensorNome reagiu com ${opcao.nome} (-${opcao.custoPm} PM): dano reduzido de $danoOriginal para $reduzido!',
        );

      case TipoEfeitoReacao.metadeDano:
        final metade = danoOriginal ~/ 2;
        return ResultadoReacaoDefensiva(
          evitouAcerto: false,
          danoFinal: metade,
          custoPm: opcao.custoPm,
          ficouCaido: opcao.aplicaCaido,
          logResumo:
              '🛡️ $defensorNome reagiu com ${opcao.nome} (-${opcao.custoPm} PM): dano reduzido à metade ($danoOriginal → $metade)${opcao.aplicaCaido ? " e ficou CAÍDO" : ""}!',
        );

      case TipoEfeitoReacao.evitarTotal:
        return ResultadoReacaoDefensiva(
          evitouAcerto: true,
          danoFinal: 0,
          custoPm: opcao.custoPm,
          logResumo:
              '✨ $defensorNome reagiu com ${opcao.nome} (-${opcao.custoPm} PM) e evitou completamente o ataque!',
        );

      case TipoEfeitoReacao.apararOposto:
        final d20 = (rng ?? Random()).nextInt(20) + 1;
        final totalAparar = d20 + bonusAtaqueDefensor;
        if (totalAparar > totalAtaqueInimigo) {
          return ResultadoReacaoDefensiva(
            evitouAcerto: true,
            danoFinal: 0,
            custoPm: opcao.custoPm,
            logResumo:
                '⚔️ $defensorNome APAROU o golpe (-${opcao.custoPm} PM: d20 $d20 + $bonusAtaqueDefensor = $totalAparar vs $totalAtaqueInimigo) — dano anulado!',
          );
        }
        return ResultadoReacaoDefensiva(
          evitouAcerto: false,
          danoFinal: danoOriginal,
          custoPm: opcao.custoPm,
          logResumo:
              '⚔️ $defensorNome tentou Aparar (-${opcao.custoPm} PM: $totalAparar vs $totalAtaqueInimigo), mas não superou o ataque!',
        );
    }
  }
}
