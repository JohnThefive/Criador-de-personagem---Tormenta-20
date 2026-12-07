import 'dart:math';

import 'package:flutter/material.dart';

import '../../../../domain/entities/equipamento/arma.dart';
import '../../../../domain/entities/habilidades_complexas/engenhoca.dart';
import '../../../../domain/entities/habilidades_complexas/forma_selvagem.dart';
import '../../../../domain/entities/habilidades_complexas/golpe_pessoal.dart';
import '../../../../domain/entities/personagem/classe_do_personagem.dart';
import '../../../../domain/entities/personagem/personagem.dart';
import '../../../../domain/services/data_services/call_efeitos_golpe_pessoal.dart';
import '../../../../domain/services/data_services/call_formas_selvagens.dart';
import '../../../../domain/services/data_services/call_magias.dart';
import '../../../../domain/services/data_services/call_pericias.dart';
import '../../../../domain/services/data_services/call_regras_engenhocas.dart';
import '../../../controllers/ficha_controller/ficha_cubit.dart';
import '../../../widgets/rpg_icon.dart';
import 'dialogo_rolagem_dado.dart';
import 'dialogos_ficha.dart';
import 'ficha_tokens.dart';
import 'modal_loja_inventario.dart';

/// Painel modular de recursos em destaque na aba inicial (Ficha) para as classes
/// que o personagem possui (suporta multiclasse sem duplicar UI).
/// Etapa 1: Bárbaro, Guerreiro, Lutador, Caçador, Cavaleiro e Ladino.
class PainelDestaqueClasses extends StatelessWidget {
  final Personagem personagem;
  final FichaCubit cubit;

  const PainelDestaqueClasses({
    super.key,
    required this.personagem,
    required this.cubit,
  });

  @override
  Widget build(BuildContext context) {
    final cards = <Widget>[];
    for (final cl in personagem.classes) {
      final id = cl.classeDefinicao.idClasse.trim().toLowerCase();
      switch (id) {
        case 'barbaro':
          cards.add(_CardBarbaro(personagem: personagem, classe: cl, cubit: cubit));
          if (personagem.temPoderTotemEspiritual) {
            cards.add(
              _CardBarbaroTotemEspiritual(
                personagem: personagem,
                classe: cl,
                cubit: cubit,
              ),
            );
          }
        case 'guerreiro':
          cards.add(_CardGuerreiro(personagem: personagem, classe: cl, cubit: cubit));
        case 'lutador':
          cards.add(_CardLutador(personagem: personagem, classe: cl, cubit: cubit));
        case 'cacador':
        case 'caçador':
          cards.add(_CardCacador(personagem: personagem, classe: cl, cubit: cubit));
        case 'cavaleiro':
          cards.add(_CardCavaleiro(personagem: personagem, classe: cl, cubit: cubit));
        case 'ladino':
          cards.add(_CardLadino(personagem: personagem, classe: cl, cubit: cubit));
        case 'bardo':
          cards.add(_CardBardo(personagem: personagem, classe: cl, cubit: cubit));
        case 'bucaneiro':
          cards.add(_CardBucaneiro(personagem: personagem, classe: cl, cubit: cubit));
        case 'nobre':
          cards.add(_CardNobre(personagem: personagem, classe: cl, cubit: cubit));
        case 'paladino':
          cards.add(_CardPaladino(personagem: personagem, classe: cl, cubit: cubit));
        case 'clerigo':
        case 'clérigo':
          cards.add(_CardClerigo(personagem: personagem, classe: cl, cubit: cubit));
        case 'druida':
          cards.add(_CardDruida(personagem: personagem, classe: cl, cubit: cubit));
          if (personagem.temPoderFormaSelvagem ||
              personagem.estaEmFormaSelvagem) {
            cards.add(
              _CardDruidaFormaSelvagem(
                personagem: personagem,
                classe: cl,
                cubit: cubit,
              ),
            );
          }
          if (personagem.temPoderCompanheiroAnimal ||
              personagem.tipoCompanheiroAnimal != null) {
            cards.add(
              _CardDruidaCompanheiroAnimal(
                personagem: personagem,
                classe: cl,
                cubit: cubit,
              ),
            );
          }
        case 'inventor':
          cards.add(_CardInventor(personagem: personagem, classe: cl, cubit: cubit));
      }
    }

    if (cards.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Icon(
                Icons.shield_rounded,
                size: 16,
                color: FichaTokens.brandPrimary(context),
              ),
              const SizedBox(width: 6),
              Text(
                'Recursos de Classe',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: FichaTokens.textPrimary(context),
                ),
              ),
            ],
          ),
        ),
        for (int i = 0; i < cards.length; i++) ...[
          cards[i],
          if (i < cards.length - 1) const SizedBox(height: 8),
        ],
        const SizedBox(height: 12),
      ],
    );
  }
}

/// Container padronizado e visualmente marcante dos cards de destaque de classe.
class _ClassCardShell extends StatelessWidget {
  final Key? cardKey;
  final String iconName;
  final String titulo;
  final String subtitulo;
  final Color accentColor;
  final bool ativoDestaque;
  final Widget? trailing;
  final List<Widget> children;

  const _ClassCardShell({
    this.cardKey,
    required this.iconName,
    required this.titulo,
    required this.subtitulo,
    required this.accentColor,
    this.ativoDestaque = false,
    this.trailing,
    required this.children,
  });

  static const Map<String, List<({String nome, String detalhe})>>
      _guiaInatasPorClasse = {
    'barbaro': [
      (nome: 'Fúria (Nv. 1)', detalhe: '2 PM (ação livre): +2 a +5 em ataque e dano corpo a corpo. Sem ações que exijam calma/concentração.'),
      (nome: 'Instinto Selvagem (Nv. 3)', detalhe: '+1 em Percepção e Reflexos (+1 a cada 6 níveis).'),
      (nome: 'Redução de Dano (Nv. 5)', detalhe: 'RD 2 (+2 a cada 3 níveis, até RD 10 no 17º).'),
      (nome: 'Fúria Titânica (Nv. 20)', detalhe: 'Bônus de Fúria dobra (+10 ataque e dano) e reduz custo de poderes em Fúria.'),
    ],
    'guerreiro': [
      (nome: 'Ataque Especial (Nv. 1)', detalhe: '1 a 5 PM: +4 a +20 divisível entre ataque e dano.'),
      (nome: 'Durão (Nv. 3)', detalhe: '3 PM (reação): reduz o dano sofrido de um ataque/efeito à metade.'),
      (nome: 'Ataque Extra (Nv. 6)', detalhe: '2 PM ao usar ação agredir: realiza um ataque adicional.'),
      (nome: 'Campeão (Nv. 20)', detalhe: 'Dano de ataques dobra o multiplicador de crítico e recupera 5 PM em críticos.'),
    ],
    'lutador': [
      (nome: 'Briga (Nv. 1)', detalhe: 'Ataques desarmados causam dano letal escalonado (1d6 → 2d6; 2d10 no Nv. 20).'),
      (nome: 'Golpe Relâmpago (Nv. 1)', detalhe: '1 PM ao agredir desarmado: faz um ataque desarmado extra.'),
      (nome: 'Casca Grossa (Nv. 3)', detalhe: 'Soma CON na Defesa sem armadura pesada (+1 a cada 4 níveis a partir do 7º).'),
      (nome: 'Golpe Cruel / Violento (Nv. 5 / 9)', detalhe: 'Margem de ameaça 19 (Nv. 5) e crítico ×3 (Nv. 9) em ataques desarmados.'),
      (nome: 'Dono da Rua (Nv. 20)', detalhe: 'Dano desarmado sobe para 2d10 e Golpe Relâmpago custa 0 PM.'),
    ],
    'cacador': [
      (nome: 'Marca da Presa (Nv. 1)', detalhe: '1 PM (movimento): +1d4 a +2d8 de dano contra a criatura marcada.'),
      (nome: 'Rastreador (Nv. 1)', detalhe: '+2 em Sobrevivência e rastreia sem penalidade em deslocamento normal.'),
      (nome: 'Explorador (Nv. 3)', detalhe: 'Escolha terrenos para receber +SAB em perícias de exploração.'),
      (nome: 'Caminho do Explorador (Nv. 5)', detalhe: 'Atravessa terreno difícil natural sem redução de deslocamento.'),
      (nome: 'Mestre Caçador (Nv. 20)', detalhe: 'Pode usar Marca da Presa como ação livre e causa dano dobrado em críticos na presa.'),
    ],
    'cavaleiro': [
      (nome: 'Código de Honra (Nv. 1)', detalhe: 'Não ataca oponentes pela retaguarda, caídos, desprevenidos ou incapazes.'),
      (nome: 'Baluarte (Nv. 1)', detalhe: '1 PM (reação/livre): +2 (+2 a cada 4 níveis) em Defesa e Resistências.'),
      (nome: 'Duelo (Nv. 2)', detalhe: '2 PM (livre): +2 (+1 a cada 5 níveis) em ataque e dano contra 1 oponente.'),
      (nome: 'Caminho do Cavaleiro (Nv. 5)', detalhe: 'Bastião (RD 5 em armadura pesada) ou Montaria (parceiro montaria).'),
      (nome: 'Resoluto / Bravura Final (Nv. 11 / 20)', detalhe: '1 PM para repetir resistência mental; no Nv. 20 continua lutando mesmo com 0 PV.'),
    ],
    'ladino': [
      (nome: 'Ataque Furtivo (Nv. 1)', detalhe: '+1d6 (+1d6 a cada 2 níveis) ao flanquear ou contra alvo desprevenido.'),
      (nome: 'Especialista (Nv. 1)', detalhe: 'Escolha INT perícias treinadas: 1 PM para dobrar o bônus de treinamento.'),
      (nome: 'Evasão / Aprimorada (Nv. 2 / 10)', detalhe: '0 dano ao passar em Reflexos; no Nv. 10 sofre metade mesmo se falhar.'),
      (nome: 'Esquiva Sobrenatural / Olhos nas Costas (Nv. 4 / 8)', detalhe: 'Nunca fica desprevenido (Nv. 4) e não pode ser flanqueado (Nv. 8).'),
      (nome: 'A Pessoa Certa para o Trabalho (Nv. 20)', detalhe: '5 PM para somar +10 em qualquer teste de perícia.'),
    ],
    'bardo': [
      (nome: 'Inspiração (Nv. 1)', detalhe: '2 PM (padrão): +1 (+1 a cada 4 níveis) em perícias para si e aliados em alcance curto.'),
      (nome: 'Magias (Nv. 1)', detalhe: 'Conjura magias arcanas de 3 escolas escolhidas (atributo-chave CAR).'),
      (nome: 'Eclético (Nv. 2)', detalhe: '1 PM para usar qualquer perícia como se fosse treinado.'),
      (nome: 'Artista Completo (Nv. 20)', detalhe: 'Inspiração dobra bônus e pode ser usada como ação livre.'),
    ],
    'bucaneiro': [
      (nome: 'Audácia (Nv. 1)', detalhe: '2 PM: soma CAR em um teste de perícia (exceto ataque).'),
      (nome: 'Insolência (Nv. 1)', detalhe: 'Soma CAR na Defesa (limitado pelo nível) sem armadura pesada.'),
      (nome: 'Evasão / Aprimorada (Nv. 2 / 10)', detalhe: '0 dano ao passar em Reflexos; no Nv. 10 metade mesmo falhando.'),
      (nome: 'Esquiva Sagaz (Nv. 3)', detalhe: '+1 na Defesa (+1 a cada 4 níveis) sem armadura pesada.'),
      (nome: 'Panache (Nv. 5)', detalhe: 'Recupera 1 PM ao acertar crítico ou reduzir inimigo a 0 PV.'),
      (nome: 'Sorte de Nimb (Nv. 20)', detalhe: '2 PM para rolar novamente qualquer teste recém-realizado.'),
    ],
    'nobre': [
      (nome: 'Autoconfiança (Nv. 1)', detalhe: 'Usa CAR em vez de DES na Defesa (mesmo com armadura pesada).'),
      (nome: 'Espólio (Nv. 1)', detalhe: 'Recebe 1 item inicial gratuito de até T\$ 2.000.'),
      (nome: 'Orgulho (Nv. 1)', detalhe: 'Gasta 1 a 5 PM (limite CAR) para somar +2 por PM em testes de perícia.'),
      (nome: 'Palavras Afiadas (Nv. 2)', detalhe: '1 PM: 2d6 a 6d6 de dano psíquico (Vontade CD CAR reduz à metade).'),
      (nome: 'Gritar Ordens (Nv. 3)', detalhe: '1 a 5 PM: aliados em alcance curto ganham +1 por PM em perícias.'),
      (nome: 'Riqueza / Presença Aristocrática / Realeza (Nv. 5 / 20)', detalhe: 'Recebe TO por aventura, impõe respeito social e dobra autoridade no Nv. 20.'),
    ],
    'paladino': [
      (nome: 'Abençoado & Código do Herói (Nv. 1)', detalhe: 'Soma CAR nos PM; nunca mente, rouba ou recusa ajuda a inocentes.'),
      (nome: 'Golpe Divino (Nv. 1)', detalhe: '2 PM: +CAR no ataque e +1d8 (+1d8 a cada 4 níveis) de dano de luz.'),
      (nome: 'Cura pelas Mãos (Nv. 2)', detalhe: '1 a 5 PM: cura 1d8+1 PV por PM gasto.'),
      (nome: 'Aura Sagrada (Nv. 3)', detalhe: '1 PM (livre): +CAR em Resistências para si e aliados em alcance curto.'),
      (nome: 'Bênção da Justiça (Nv. 5)', detalhe: 'Escolha Égide Sagrada (Defesa/escudo) ou Montaria Sagrada.'),
      (nome: 'Vingador Sagrado (Nv. 20)', detalhe: '10 PM: assume forma celestial com voo, RD e Golpe Divino aprimorado.'),
    ],
    'clerigo': [
      (nome: 'Devoto Fiel / Panteão (Nv. 1)', detalhe: '2 Poderes Concedidos da divindade (ou cultua o Panteão com Maça e sem corte/perfuração).'),
      (nome: 'Magias (Nv. 1)', detalhe: 'Conjura magias divinas de 1º a 5º círculo (atributo-chave SAB).'),
      (nome: 'Mão da Divindade (Nv. 20)', detalhe: 'Lança 3 magias divinas sem pagar PM uma vez por cena.'),
    ],
    'druida': [
      (nome: 'Devoto Fiel (Nv. 1)', detalhe: 'Devoto de Allihanna, Megalokk, Oceano ou Aharadak (2 Poderes Concedidos).'),
      (nome: 'Empatia Selvagem (Nv. 1)', detalhe: 'Comunica-se com animais usando Adestramento como Diplomacia.'),
      (nome: 'Magias (Nv. 1)', detalhe: 'Conjura magias divinas de 3 escolas escolhidas (+1 magia em cada nível par).'),
    ],
    'inventor': [
      (nome: 'Engenhosidade (Nv. 1)', detalhe: '2 PM: soma INT em um teste de perícia (exceto ataque).'),
      (nome: 'Protótipo (Nv. 1)', detalhe: '1 item superior (+1 melhoria) ou 10 alquímicos até T\$ 500.'),
      (nome: 'Fabricar Item Superior (Nv. 2+)', detalhe: 'Fabrica itens com 1 a 4 melhorias (Nv. 2, 5, 8, 11) por 1/3 do preço.'),
      (nome: 'Comerciante (Nv. 3)', detalhe: 'Compra itens com 10% de desconto e vende por +10% (60%).'),
      (nome: 'Encontrar Fraqueza / Item Mágico / Olho do Dragão / Obra-Prima', detalhe: 'Ignora RD (Nv. 7), fabrica itens mágicos (Nv. 9+), analisa itens (Nv. 10) e cria Obra-Prima (Nv. 20).'),
    ],
  };

  String _classeIdNorm() {
    return iconName
        .replaceAll('assets/icons/classes/', '')
        .replaceAll('.svg', '')
        .trim()
        .toLowerCase();
  }

  void _mostrarGuiaInatas(
    BuildContext context,
    List<({String nome, String detalhe})> itens,
  ) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: FichaTokens.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: accentColor.withValues(alpha: 0.14),
                    child: RpgIcon(
                      iconName: iconName,
                      size: 17,
                      color: accentColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Habilidades Inatas — $titulo',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (final item in itens)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: FichaTokens.surface(ctx),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: accentColor.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.nome,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: accentColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.detalhe,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: FichaTokens.textSecondary(ctx),
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final guia = _guiaInatasPorClasse[_classeIdNorm()];

    return Container(
      key: cardKey,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: FichaTokens.card(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: ativoDestaque
              ? accentColor
              : accentColor.withValues(alpha: 0.42),
          width: ativoDestaque ? 1.8 : 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: ativoDestaque ? 0.14 : 0.06),
            blurRadius: ativoDestaque ? 10 : 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        accentColor.withValues(
                          alpha: ativoDestaque ? 0.18 : 0.11,
                        ),
                        accentColor.withValues(alpha: 0.02),
                      ],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: FichaTokens.card(context),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: accentColor.withValues(alpha: 0.55),
                            width: 1.4,
                          ),
                        ),
                        child: Center(
                          child: RpgIcon(
                            iconName: iconName,
                            size: 18,
                            color: accentColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              titulo,
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 14,
                                color: accentColor,
                              ),
                            ),
                            Text(
                              subtitulo,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                color: FichaTokens.textSecondary(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (guia != null)
                        IconButton(
                          tooltip: 'Ver habilidades inatas',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                          onPressed: () => _mostrarGuiaInatas(context, guia),
                          icon: Icon(
                            Icons.info_outline_rounded,
                            size: 18,
                            color: accentColor.withValues(alpha: 0.8),
                          ),
                        ),
                      ?trailing,
                    ],
                  ),
                ),
                if (children.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: children,
                    ),
                  ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 4.5,
            child: Container(color: accentColor),
          ),
        ],
      ),
    );
  }
}

Widget _pillInfo(String texto, Color corTexto, Color corFundo) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: corFundo,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      texto,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: corTexto,
      ),
    ),
  );
}

// ============================================================================
// 1. BÁRBARO — FÚRIA DETALHADA & CARD PRÓPRIO DE TOTEM ESPIRITUAL
// ============================================================================
class _CardBarbaro extends StatefulWidget {
  final Personagem personagem;
  final ClasseDoPersonagem classe;
  final FichaCubit cubit;

  const _CardBarbaro({
    required this.personagem,
    required this.classe,
    required this.cubit,
  });

  @override
  State<_CardBarbaro> createState() => _CardBarbaroState();
}

class _CardBarbaroState extends State<_CardBarbaro> {
  bool _mostrarDetalhes = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.personagem;
    final niv = widget.classe.nivel;
    final bonusFuria = niv >= 16
        ? 5
        : niv >= 11
            ? 4
            : niv >= 6
                ? 3
                : 2;
    final emFuria = p.togglesCombateAtivos.contains('furia');
    final podeAtivar = !p.punicaoDivinaAtiva && p.pmAtual >= 2;

    return _ClassCardShell(
      cardKey: const Key('card_barbaro_furia'),
      iconName: widget.classe.classeDefinicao.iconeSvg,
      titulo: emFuria ? 'Bárbaro • EM FÚRIA!' : 'Bárbaro • Fúria',
      subtitulo:
          '+$bonusFuria Ataque e Dano corpo a corpo (2 PM • Ação livre)',
      accentColor: const Color(0xFFB91C1C),
      ativoDestaque: emFuria,
      trailing: Switch.adaptive(
        key: const Key('toggle_barbaro_furia'),
        activeTrackColor: const Color(0xFFB91C1C),
        value: emFuria,
        onChanged: (emFuria || podeAtivar)
            ? (_) => widget.cubit.alternarToggleClasse(
                'furia',
                custoPmAoAtivar: 2,
                nomeAcao: 'Fúria',
              )
            : null,
      ),
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _MiniBadge(
              texto: 'Escala: +2 (Nv.1) • +3 (Nv.6) • +4 (Nv.11) • +5 (Nv.16)',
              cor: const Color(0xFFB91C1C),
            ),
            TextButton.icon(
              key: const Key('btn_barbaro_detalhes_furia'),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: () =>
                  setState(() => _mostrarDetalhes = !_mostrarDetalhes),
              icon: Icon(
                _mostrarDetalhes
                    ? Icons.expand_less_rounded
                    : Icons.info_outline_rounded,
                size: 15,
              ),
              label: Text(
                _mostrarDetalhes ? 'Ocultar regras' : 'Regras da Fúria',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        if (emFuria || _mostrarDetalhes) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: emFuria
                  ? const Color(0xFFFEE2E2)
                  : FichaTokens.surface(context),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: const Color(0xFFB91C1C).withValues(alpha: 0.30),
              ),
            ),
            child: Text(
              '• Custo: 2 PM (ação livre) para receber +$bonusFuria em testes de ataque e rolagens de dano corpo a corpo.\n'
              '• Restrição: não pode fazer ações que exijam calma e concentração (como usar Furtividade ou lançar magias, exceto a magia do Totem Espiritual).\n'
              '• Duração: termina ao fim da cena, ou se você terminar um turno sem atacar nem ser alvo de um ataque ou efeito hostil.',
              style: TextStyle(
                fontSize: 11.5,
                height: 1.35,
                fontWeight: FontWeight.w600,
                color: emFuria
                    ? const Color(0xFF991B1B)
                    : FichaTokens.textSecondary(context),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _CardBarbaroTotemEspiritual extends StatefulWidget {
  final Personagem personagem;
  final ClasseDoPersonagem classe;
  final FichaCubit cubit;

  const _CardBarbaroTotemEspiritual({
    required this.personagem,
    required this.classe,
    required this.cubit,
  });

  @override
  State<_CardBarbaroTotemEspiritual> createState() =>
      _CardBarbaroTotemEspiritualState();
}

class _CardBarbaroTotemEspiritualState
    extends State<_CardBarbaroTotemEspiritual> {
  String? _ultimoLancamento;

  static const _animaisTotemicos = [
    (
      nome: 'Coruja',
      magia: 'Orientação',
      desc: 'A sábia coruja guia seus discípulos.',
    ),
    (
      nome: 'Corvo',
      magia: 'Visão Mística',
      desc: 'Um seguidor do corvo enxerga além do véu.',
    ),
    (
      nome: 'Falcão',
      magia: 'Detectar Ameaças',
      desc: 'Sempre atento aos perigos ao redor.',
    ),
    (
      nome: 'Grifo',
      magia: 'Primor Atlético',
      desc: 'O mais veloz dos animais totêmicos.',
    ),
    (
      nome: 'Lobo',
      magia: 'Concentração de Combate',
      desc: 'O lobo é feroz e letal em batalha.',
    ),
    (
      nome: 'Raposa',
      magia: 'Imagem Espelhada',
      desc: 'A sagaz raposa nunca está onde se espera.',
    ),
    (
      nome: 'Tartaruga',
      magia: 'Armadura Arcana',
      desc: 'A tartaruga protege os seus.',
    ),
    (
      nome: 'Urso',
      magia: 'Vitalidade Fantasma',
      desc: 'Aprimoramentos como se tivesse círculos de druida do mesmo nível.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final p = widget.personagem;
    final sab = max(0, p.getValorFinal('SAB'));
    final animalAtual =
        p.escolhasHooks['barbaro_animal_totemico']?.toString() ?? '';
    final magiaAtual = p.escolhasHooks['barbaro_totem_magia']?.toString() ?? '';
    final selecionado = _animaisTotemicos.where((a) => a.nome == animalAtual);

    return _ClassCardShell(
      cardKey: const Key('card_barbaro_totem_espiritual'),
      iconName: 'barbaro',
      titulo: 'Totem Espiritual',
      subtitulo: animalAtual.isNotEmpty
          ? '$animalAtual → $magiaAtual (Atrib. SAB • funciona em Fúria) • +$sab PM Máx'
          : 'Soma SAB (+$sab) ao PM Máximo • Escolha seu Animal Totêmico',
      accentColor: const Color(0xFF0F766E),
      ativoDestaque: animalAtual.isNotEmpty,
      trailing: animalAtual.isNotEmpty
          ? FilledButton.tonal(
              key: const Key('btn_lancar_magia_totem'),
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              onPressed: p.pmAtual >= 1
                  ? () {
                      widget.cubit.gastarPM(1);
                      setState(() {
                        _ultimoLancamento =
                            '$magiaAtual lançada (-1 PM • permitida mesmo em Fúria).';
                      });
                    }
                  : null,
              child: const Text(
                'Lançar -1 PM',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
              ),
            )
          : null,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: _animaisTotemicos.map((a) {
            final sel = a.nome == animalAtual;
            return ChoiceChip(
              key: Key('chip_totem_${a.nome.toLowerCase()}'),
              visualDensity: VisualDensity.compact,
              selected: sel,
              label: Text(
                '${a.nome} (${a.magia})',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
              onSelected: (_) => widget.cubit.definirTotemEspiritual(
                animal: a.nome,
                magiaNome: a.magia,
              ),
            );
          }).toList(),
        ),
        if (selecionado.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            '${selecionado.first.nome}: ${selecionado.first.desc}',
            style: TextStyle(
              fontSize: 11.5,
              color: FichaTokens.textSecondary(context),
            ),
          ),
        ],
        if (_ultimoLancamento != null) ...[
          const SizedBox(height: 6),
          Text(
            _ultimoLancamento!,
            key: const Key('texto_totem_lancamento'),
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F766E),
            ),
          ),
        ],
      ],
    );
  }
}

// ============================================================================
// 2. GUERREIRO — ATAQUE ESPECIAL DIVISÍVEL & GOLPE PESSOAL
// ============================================================================
class _CardGuerreiro extends StatefulWidget {
  final Personagem personagem;
  final ClasseDoPersonagem classe;
  final FichaCubit cubit;

  const _CardGuerreiro({
    required this.personagem,
    required this.classe,
    required this.cubit,
  });

  @override
  State<_CardGuerreiro> createState() => _CardGuerreiroState();
}

class _CardGuerreiroState extends State<_CardGuerreiro> {
  int _degraus = 1;
  int _modoDivisao = 0; // 0 = Ataque, 1 = Dividido 50/50, 2 = Dano

  int get _degrausMax {
    final niv = widget.classe.nivel;
    if (niv >= 17) return 5;
    if (niv >= 13) return 4;
    if (niv >= 9) return 3;
    if (niv >= 5) return 2;
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    final maxDeg = _degrausMax;
    final deg = _degraus.clamp(1, maxDeg);
    final totalBonus = deg * 4;
    final bonusAtk = _modoDivisao == 0
        ? totalBonus
        : (_modoDivisao == 1 ? totalBonus ~/ 2 : 0);
    final bonusDano = _modoDivisao == 2
        ? totalBonus
        : (_modoDivisao == 1 ? totalBonus ~/ 2 : 0);

    final p = widget.personagem;
    final temPm = !p.punicaoDivinaAtiva && p.pmAtual >= deg;
    final temGolpePessoal =
        widget.classe.nivel >= 5 ||
        p.chavesPoderesAtivos.contains('golpe_pessoal') ||
        p.golpesPessoais.isNotEmpty;

    return _ClassCardShell(
      cardKey: const Key('card_guerreiro_ataque_especial'),
      iconName: widget.classe.classeDefinicao.iconeSvg,
      titulo: 'Guerreiro • Ataque Especial',
      subtitulo: 'Até +${maxDeg * 4} ($maxDeg PM máx.) • Divida entre Ataque e Dano',
      accentColor: const Color(0xFF991B1B),
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              'Gasto:',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
            for (int d = 1; d <= maxDeg; d++)
              ChoiceChip(
                key: Key('chip_atk_esp_${d}pm'),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                label: Text('$d PM (+${d * 4})', style: const TextStyle(fontSize: 11)),
                selected: deg == d,
                onSelected: (_) => setState(() => _degraus = d),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ChoiceChip(
              key: const Key('chip_atk_esp_modo_ataque'),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              label: Text('+$totalBonus Ataque', style: const TextStyle(fontSize: 11)),
              selected: _modoDivisao == 0,
              onSelected: (_) => setState(() => _modoDivisao = 0),
            ),
            ChoiceChip(
              key: const Key('chip_atk_esp_modo_dividido'),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              label: Text(
                '+${totalBonus ~/ 2} Atk / +${totalBonus ~/ 2} Dano',
                style: const TextStyle(fontSize: 11),
              ),
              selected: _modoDivisao == 1,
              onSelected: (_) => setState(() => _modoDivisao = 1),
            ),
            ChoiceChip(
              key: const Key('chip_atk_esp_modo_dano'),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              label: Text('+$totalBonus Dano', style: const TextStyle(fontSize: 11)),
              selected: _modoDivisao == 2,
              onSelected: (_) => setState(() => _modoDivisao = 2),
            ),
          ],
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          key: const Key('btn_usar_ataque_especial'),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF991B1B),
            foregroundColor: Colors.white,
            visualDensity: VisualDensity.compact,
          ),
          onPressed: temPm
              ? () async {
                  final ok = await widget.cubit.tentarAtivarComPM(
                    deg,
                    nomeAcao: 'Ataque Especial',
                  );
                  if (!ok || !context.mounted) return;
                  if (p.armas.isNotEmpty) {
                    mostrarDialogoAtaqueArma(
                      context,
                      personagem: widget.cubit.personagem,
                      arma: p.armas.first,
                      bonusAtaqueInicial: bonusAtk,
                      bonusDanoInicial: bonusDano,
                    );
                  }
                }
              : null,
          icon: const Icon(Icons.flash_on_rounded, size: 16),
          label: Text(
            'Ataque Especial (+$bonusAtk Atk / +$bonusDano Dano • -$deg PM)',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
          ),
        ),

        if (temGolpePessoal) ...[
          const Divider(height: 18),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Golpes Pessoais',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ),
              TextButton.icon(
                key: const Key('btn_criar_golpe_pessoal'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => _abrirConstrutorGolpePessoal(context),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('Criar Golpe'),
              ),
            ],
          ),
          if (p.golpesPessoais.isEmpty)
            Text(
              'Nenhum golpe pessoal criado ainda. Toque em "Criar Golpe" para montar seus efeitos.',
              style: TextStyle(
                fontSize: 11.5,
                color: FichaTokens.textSecondary(context),
              ),
            )
          else
            ...p.golpesPessoais.map((gp) {
              final efeitosNomes = gp.efeitosKeys
                  .map((k) => BancoDeEfeitosGolpePessoal.getByKey(k)?.nome ?? k)
                  .join(', ');
              final podeUsarGp =
                  !p.punicaoDivinaAtiva && p.pmAtual >= gp.custoPmTotal;
              return Card(
                margin: const EdgeInsets.only(bottom: 6),
                color: FichaTokens.surface(context),
                child: ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 2,
                  ),
                  title: Text(
                    gp.nome,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                  subtitle: Text(
                    '${gp.armaNome != null ? "${gp.armaNome} • " : ""}$efeitosNomes',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        onPressed: podeUsarGp
                            ? () => widget.cubit.tentarAtivarComPM(
                                gp.custoPmTotal,
                                nomeAcao: gp.nome,
                              )
                            : null,
                        child: Text(
                          '-${gp.custoPmTotal} PM',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.delete_outline, size: 18),
                        onPressed: () =>
                            widget.cubit.removerGolpePessoal(gp.id),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ],
    );
  }

  Future<void> _abrirConstrutorGolpePessoal(BuildContext context) async {
    if (BancoDeEfeitosGolpePessoal.todos.isEmpty) {
      await BancoDeEfeitosGolpePessoal.carregar();
    }
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: FichaTokens.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _SheetConstrutorGolpePessoal(
        cubit: widget.cubit,
        personagem: widget.personagem,
      ),
    );
  }
}

class _SheetConstrutorGolpePessoal extends StatefulWidget {
  final FichaCubit cubit;
  final Personagem personagem;

  const _SheetConstrutorGolpePessoal({
    required this.cubit,
    required this.personagem,
  });

  @override
  State<_SheetConstrutorGolpePessoal> createState() =>
      _SheetConstrutorGolpePessoalState();
}

class _SheetConstrutorGolpePessoalState
    extends State<_SheetConstrutorGolpePessoal> {
  late final TextEditingController _nomeCtrl;
  Arma? _armaSel;
  final List<String> _efeitosKeys = [];

  @override
  void initState() {
    super.initState();
    _nomeCtrl = TextEditingController();
    if (widget.personagem.armas.isNotEmpty) {
      _armaSel = widget.personagem.armas.first;
    }
  }

  @override
  void dispose() {
    _nomeCtrl.dispose();
    super.dispose();
  }

  int get _custoPmCalculado {
    int total = 0;
    for (final k in _efeitosKeys) {
      total += BancoDeEfeitosGolpePessoal.getByKey(k)?.modificadorPm ?? 0;
    }
    return max(1, total);
  }

  @override
  Widget build(BuildContext context) {
    final vantagens = BancoDeEfeitosGolpePessoal.vantagens;
    final desvantagens = BancoDeEfeitosGolpePessoal.desvantagens;
    final custo = _custoPmCalculado;

    return AnimatedPadding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      duration: const Duration(milliseconds: 120),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (_, ctrl) => ListView(
          controller: ctrl,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Construtor de Golpe Pessoal',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDBEAFE),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Custo: $custo PM',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF1D4ED8),
                      fontSize: 12,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('input_nome_golpe_pessoal'),
              controller: _nomeCtrl,
              decoration: const InputDecoration(
                labelText: 'Nome do Golpe Pessoal',
                hintText: 'Ex: Corte Devastador, Estocada Relâmpago',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            if (widget.personagem.armas.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Text(
                'Arma vinculada:',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: widget.personagem.armas.map((a) {
                  return ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(a.nome, style: const TextStyle(fontSize: 12)),
                    selected: _armaSel?.key == a.key,
                    onSelected: (_) => setState(() => _armaSel = a),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 12),
            const Text(
              'Efeitos (Vantagens)',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
            ),
            const SizedBox(height: 6),
            ...vantagens.map(_buildEfeitoTile),
            if (desvantagens.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                'Limitações (Desvantagens — reduzem custo em PM)',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
              ),
              const SizedBox(height: 6),
              ...desvantagens.map(_buildEfeitoTile),
            ],
            const SizedBox(height: 14),
            FilledButton.icon(
              key: const Key('btn_salvar_golpe_pessoal'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFB71C1C),
                foregroundColor: Colors.white,
              ),
              onPressed: _efeitosKeys.isEmpty
                  ? null
                  : () async {
                      final nome = _nomeCtrl.text.trim().isEmpty
                          ? 'Golpe Pessoal (${_efeitosKeys.length} efeitos)'
                          : _nomeCtrl.text.trim();
                      final golpe = GolpePessoal(
                        id: 'gp_${DateTime.now().microsecondsSinceEpoch}',
                        nome: nome,
                        armaKey: _armaSel?.key,
                        armaNome: _armaSel?.nome,
                        efeitosKeys: List<String>.from(_efeitosKeys),
                        custoPmTotal: custo,
                      );
                      await widget.cubit.adicionarGolpePessoal(golpe);
                      if (context.mounted) Navigator.pop(context);
                    },
              icon: const Icon(Icons.save_outlined, size: 18),
              label: Text('Salvar Golpe Pessoal ($custo PM)'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEfeitoTile(EfeitoGolpePessoal ef) {
    final qtd = _efeitosKeys.where((k) => k == ef.key).length;
    final sel = qtd > 0;
    final custoLabel = ef.modificadorPm >= 0
        ? '+${ef.modificadorPm} PM'
        : '${ef.modificadorPm} PM';
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      color: sel ? const Color(0xFFFEF2F2) : FichaTokens.surface(context),
      child: ListTile(
        dense: true,
        title: Text(
          '${ef.nome} ($custoLabel)${qtd > 1 ? " x$qtd" : ""}',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
        ),
        subtitle: Text(
          ef.descricao,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11.5),
        ),
        trailing: Icon(
          sel ? Icons.check_circle : Icons.add_circle_outline,
          color: sel ? const Color(0xFFB71C1C) : Colors.grey,
          size: 20,
        ),
        onTap: () {
          setState(() {
            if (sel && !ef.cumulativo) {
              _efeitosKeys.remove(ef.key);
            } else if (ef.cumulativo &&
                ef.limiteEscolhas != null &&
                qtd >= ef.limiteEscolhas!) {
              _efeitosKeys.removeWhere((k) => k == ef.key);
            } else {
              _efeitosKeys.add(ef.key);
            }
          });
        },
      ),
    );
  }
}

// ============================================================================
// 3. LUTADOR — BRIGA, GOLPE RELÂMPAGO, CASCA GROSSA, CRUEL/VIOLENTO, DONO DA RUA
// ============================================================================
class _CardLutador extends StatelessWidget {
  final Personagem personagem;
  final ClasseDoPersonagem classe;
  final FichaCubit cubit;

  const _CardLutador({
    required this.personagem,
    required this.classe,
    required this.cubit,
  });

  String _dadoBriga(int nivel) {
    if (nivel >= 20) return '2d10'; // Dono da Rua
    if (nivel >= 17) return '2d6';
    if (nivel >= 13) return '1d12';
    if (nivel >= 9) return '1d10';
    if (nivel >= 5) return '1d8';
    return '1d6';
  }

  Arma _criarArmaBriga() {
    final niv = classe.nivel;
    final dano = _dadoBriga(niv);
    final margem = niv >= 5 ? 19 : 20; // Golpe Cruel (Nv. 5)
    final mult = niv >= 9 ? 3 : 2; // Golpe Violento (Nv. 9)
    return Arma(
      key: 'ataque_desarmado_briga',
      nome: 'Ataque Desarmado (Briga)',
      descricao: 'Golpe desarmado de Lutador (escala com o nível).',
      proficiencia: ProficienciaArma.simples,
      proposito: PropositoArma.corpoACorpo,
      empunhadura: EmpunhaduraArma.leve,
      dano: dano,
      margemAmeaca: margem,
      multiplicadorCritico: mult,
      tipoDano: TipoDanoArma.impacto,
      espacos: 0,
      precoTibar: 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final niv = classe.nivel;
    final armaBriga = _criarArmaBriga();
    final temPmRelampago = !personagem.punicaoDivinaAtiva && personagem.pmAtual >= 1;
    final cascaAtiva = niv >= 3 && !personagem.usaArmaduraPesada;

    return _ClassCardShell(
      cardKey: const Key('card_lutador_briga'),
      iconName: classe.classeDefinicao.iconeSvg,
      titulo: 'Lutador • Briga (${armaBriga.dano})',
      subtitulo:
          'Crítico ${armaBriga.criticoFormatado}${niv >= 20 ? " • Dono da Rua" : ""}',
      accentColor: const Color(0xFFC2410C),
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (niv >= 3)
              _pillInfo(
                cascaAtiva
                    ? 'Casca Grossa ativa (+CON na Def)'
                    : 'Casca Grossa (sem armadura pesada)',
                cascaAtiva ? const Color(0xFF166534) : const Color(0xFF64748B),
                cascaAtiva ? const Color(0xFFDCFCE7) : const Color(0xFFF1F5F9),
              ),
            if (niv >= 5)
              _pillInfo(
                'Golpe Cruel (Margem 19)',
                const Color(0xFF9A3412),
                const Color(0xFFFFEDD5),
              ),
            if (niv >= 9)
              _pillInfo(
                'Golpe Violento (Crítico x3)',
                const Color(0xFF991B1B),
                const Color(0xFFFEE2E2),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            FilledButton.icon(
              key: const Key('btn_lutador_atacar_briga'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFC2410C),
                foregroundColor: Colors.white,
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () => mostrarDialogoAtaqueArma(
                context,
                personagem: personagem,
                arma: armaBriga,
              ),
              icon: const Icon(Icons.sports_mma_rounded, size: 16),
              label: Text('Atacar (${armaBriga.dano})'),
            ),
            FilledButton.tonalIcon(
              key: const Key('btn_lutador_golpe_relampago'),
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              onPressed: temPmRelampago
                  ? () async {
                      final ok = await cubit.tentarAtivarComPM(
                        1,
                        nomeAcao: 'Golpe Relâmpago',
                      );
                      if (ok && context.mounted) {
                        mostrarDialogoAtaqueArma(
                          context,
                          personagem: cubit.personagem,
                          arma: armaBriga,
                        );
                      }
                    }
                  : null,
              icon: const Icon(Icons.bolt_rounded, size: 16),
              label: const Text('Golpe Relâmpago (-1 PM)'),
            ),
          ],
        ),
      ],
    );
  }
}

// ============================================================================
// 4. CAÇADOR — MARCA DA PRESA, RASTREADOR, EXPLORADOR, CAMINHO & MESTRE CAÇADOR
// ============================================================================
class _CardCacador extends StatelessWidget {
  final Personagem personagem;
  final ClasseDoPersonagem classe;
  final FichaCubit cubit;

  const _CardCacador({
    required this.personagem,
    required this.classe,
    required this.cubit,
  });

  static const _terrenos = [
    'Ártico',
    'Colina',
    'Deserto',
    'Floresta',
    'Montanha',
    'Pântano',
    'Planície',
    'Subterrâneo',
    'Aquático',
  ];

  @override
  Widget build(BuildContext context) {
    final niv = classe.nivel;
    final dadoPresa = niv >= 17
        ? '2d8'
        : niv >= 13
            ? '1d12'
            : niv >= 9
                ? '1d10'
                : niv >= 5
                    ? '1d8'
                    : '1d4';
    final marcaAtiva = personagem.togglesCombateAtivos.contains(
      'marca_da_presa',
    );
    final podeMarcar = !personagem.punicaoDivinaAtiva && personagem.pmAtual >= 1;
    final terreno = personagem.escolhasHooks['cacador_terreno']?.toString();

    return _ClassCardShell(
      cardKey: const Key('card_cacador_destaque'),
      iconName: classe.classeDefinicao.iconeSvg,
      titulo: marcaAtiva
          ? 'Caçador • Presa Marcada (+$dadoPresa)'
          : 'Caçador • Marca da Presa',
      subtitulo: '+$dadoPresa de dano contra o alvo (1 PM • Movimento)',
      accentColor: const Color(0xFF15803D),
      ativoDestaque: marcaAtiva,
      trailing: Switch.adaptive(
        key: const Key('toggle_cacador_marca_presa'),
        activeTrackColor: const Color(0xFF15803D),
        value: marcaAtiva,
        onChanged: (marcaAtiva || podeMarcar)
            ? (_) => cubit.alternarToggleClasse(
                'marca_da_presa',
                custoPmAoAtivar: 1,
                nomeAcao: 'Marca da Presa',
              )
            : null,
      ),
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _pillInfo(
              'Rastreador (+2 Sobrevivência)',
              const Color(0xFF166534),
              const Color(0xFFDCFCE7),
            ),
            if (niv >= 3)
              ActionChip(
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                label: Text(
                  terreno != null
                      ? 'Explorador: $terreno (+SAB)'
                      : 'Explorador: Escolher terreno',
                  style: const TextStyle(fontSize: 11),
                ),
                onPressed: () => _escolherTerreno(context),
              ),
            if (niv >= 5)
              _pillInfo(
                'Caminho do Explorador',
                const Color(0xFF0F766E),
                const Color(0xFFCCFBF1),
              ),
            if (niv >= 20)
              _pillInfo(
                'Mestre Caçador (Crítico x2 / Presa)',
                const Color(0xFF92400E),
                const Color(0xFFFEF3C7),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _escolherTerreno(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: FichaTokens.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          const Text(
            'Terreno Favorito — Explorador',
            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          ..._terrenos.map(
            (t) => ListTile(
              dense: true,
              title: Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
              onTap: () {
                cubit.definirEscolhaHookFicha('cacador_terreno', t);
                Navigator.pop(ctx);
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// 5. CAVALEIRO — CÓDIGO DE HONRA, BALUARTE, DUELO, CAMINHO, RESOLUTO, BRAVURA
// ============================================================================
class _CardCavaleiro extends StatelessWidget {
  final Personagem personagem;
  final ClasseDoPersonagem classe;
  final FichaCubit cubit;

  const _CardCavaleiro({
    required this.personagem,
    required this.classe,
    required this.cubit,
  });

  @override
  Widget build(BuildContext context) {
    final niv = classe.nivel;
    final bonusBaluarte = 2 + 2 * ((niv - 1) ~/ 4);
    final bonusDuelo = 2 + ((niv - 1) ~/ 5);
    final baluarteAtivo = personagem.togglesCombateAtivos.contains('baluarte');
    final dueloAtivo = personagem.togglesCombateAtivos.contains('duelo');
    final podePm1 = !personagem.punicaoDivinaAtiva && personagem.pmAtual >= 1;
    final podePm2 = !personagem.punicaoDivinaAtiva && personagem.pmAtual >= 2;

    return _ClassCardShell(
      cardKey: const Key('card_cavaleiro_destaque'),
      iconName: classe.classeDefinicao.iconeSvg,
      titulo: 'Cavaleiro • Honra & Baluarte',
      subtitulo: classe.caminhoEscolhido != null
          ? 'Caminho: ${classe.caminhoEscolhido!.nome}'
          : (niv >= 5
                ? 'Caminho do Cavaleiro disponível (Bastião / Montaria)'
                : 'Código de Honra ativo'),
      accentColor: const Color(0xFF1D4ED8),
      ativoDestaque: baluarteAtivo || dueloAtivo,
      trailing: IconButton(
        tooltip: 'Código de Honra',
        icon: const Icon(Icons.info_outline_rounded, size: 19),
        onPressed: () => FichaInfoSheet.mostrar(
          context,
          titulo: 'Código de Honra (Cavaleiro)',
          resumo:
              'Você não pode atacar um oponente pelas costas (em termos de regra, não pode se beneficiar do bônus de flanquear), caído, desprevenido ou incapaz de lutar. Se violar o código, perde todos os seus PM e só pode recuperá-los a partir do próximo dia.',
        ),
      ),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            FilterChip(
              key: const Key('toggle_cavaleiro_baluarte'),
              visualDensity: VisualDensity.compact,
              label: Text(
                'Baluarte +$bonusBaluarte Def/Res (1 PM)',
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
              selected: baluarteAtivo,
              onSelected: (baluarteAtivo || podePm1)
                  ? (_) => cubit.alternarToggleClasse(
                      'baluarte',
                      custoPmAoAtivar: 1,
                      nomeAcao: 'Baluarte',
                    )
                  : null,
            ),
            FilterChip(
              key: const Key('toggle_cavaleiro_duelo'),
              visualDensity: VisualDensity.compact,
              label: Text(
                'Duelo +$bonusDuelo Atk/Dano (2 PM)',
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
              selected: dueloAtivo,
              onSelected: (dueloAtivo || podePm2)
                  ? (_) => cubit.alternarToggleClasse(
                      'duelo',
                      custoPmAoAtivar: 2,
                      nomeAcao: 'Duelo',
                    )
                  : null,
            ),
            if (niv >= 11)
              ActionChip(
                visualDensity: VisualDensity.compact,
                label: const Text(
                  'Resoluto (-1 PM • Refazer Vontade)',
                  style: TextStyle(fontSize: 11),
                ),
                onPressed: podePm1
                    ? () => cubit.tentarAtivarComPM(1, nomeAcao: 'Resoluto')
                    : null,
              ),
            if (niv >= 20)
              _pillInfo(
                'Bravura Final',
                const Color(0xFF92400E),
                const Color(0xFFFEF3C7),
              ),
          ],
        ),
      ],
    );
  }
}

// ============================================================================
// 6. LADINO — ATAQUE FURTIVO, ESPECIALISTA, EVASÃO, ESQUIVA, OLHOS NAS COSTAS
// ============================================================================
class _CardLadino extends StatelessWidget {
  final Personagem personagem;
  final ClasseDoPersonagem classe;
  final FichaCubit cubit;

  const _CardLadino({
    required this.personagem,
    required this.classe,
    required this.cubit,
  });

  @override
  Widget build(BuildContext context) {
    final niv = classe.nivel;
    final dadosFurtivo = '${(niv + 1) ~/ 2}d6';
    final furtivoAtivo = personagem.togglesCombateAtivos.contains(
      'ataque_furtivo',
    );
    final rawEsp = personagem.escolhasHooks['ladino_especialista'];
    final espList = rawEsp is List
        ? rawEsp.map((e) => e.toString()).toList()
        : const <String>[];
    final maxEsp = max(1, personagem.getValorFinal('INT'));

    return _ClassCardShell(
      cardKey: const Key('card_ladino_destaque'),
      iconName: classe.classeDefinicao.iconeSvg,
      titulo: furtivoAtivo
          ? 'Ladino • Ataque Furtivo (+$dadosFurtivo)'
          : 'Ladino • Ataque Furtivo',
      subtitulo: '+$dadosFurtivo contra alvos desprevenidos ou flanqueados',
      accentColor: const Color(0xFF475569),
      ativoDestaque: furtivoAtivo,
      trailing: Switch.adaptive(
        key: const Key('toggle_ladino_furtivo'),
        activeTrackColor: const Color(0xFF334155),
        value: furtivoAtivo,
        onChanged: (_) => cubit.alternarToggleClasse('ataque_furtivo'),
      ),
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ActionChip(
              key: const Key('btn_ladino_especialista'),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              label: Text(
                espList.isEmpty
                    ? 'Especialista (0/$maxEsp perícias • 1 PM dobra treino)'
                    : 'Especialista: ${espList.join(", ")}',
                style: const TextStyle(fontSize: 11),
              ),
              onPressed: () => _selecionarEspecialista(context, espList, maxEsp),
            ),
            if (niv >= 10)
              _pillInfo(
                'Evasão Aprimorada (Reflexos)',
                const Color(0xFF1E40AF),
                const Color(0xFFDBEAFE),
              )
            else if (niv >= 2)
              _pillInfo(
                'Evasão (Reflexos)',
                const Color(0xFF1E40AF),
                const Color(0xFFDBEAFE),
              ),
            if (niv >= 4)
              _pillInfo(
                'Esquiva Sobrenatural (Nunca desprevenido)',
                const Color(0xFF334155),
                const Color(0xFFF1F5F9),
              ),
            if (niv >= 8)
              _pillInfo(
                'Olhos nas Costas (Imune a flanquear)',
                const Color(0xFF334155),
                const Color(0xFFF1F5F9),
              ),
            if (niv >= 20)
              _pillInfo(
                'A Pessoa Certa para o Trabalho',
                const Color(0xFF92400E),
                const Color(0xFFFEF3C7),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _selecionarEspecialista(
    BuildContext context,
    List<String> atuais,
    int maxEsp,
  ) async {
    final selecionadas = List<String>.from(atuais);
    final treinadas = BancoDePericias.todas
        .where((per) => personagem.ehPericiaTreinada(per.key))
        .toList();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: FichaTokens.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          maxChildSize: 0.9,
          builder: (_, ctrl) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Especialista (${selecionadas.length}/$maxEsp)',
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    FilledButton(
                      onPressed: () {
                        cubit.definirEscolhaHookFicha(
                          'ladino_especialista',
                          selecionadas,
                        );
                        Navigator.pop(ctx);
                      },
                      child: const Text('Salvar'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  controller: ctrl,
                  children: treinadas.map((per) {
                    final sel = selecionadas.contains(per.label);
                    return CheckboxListTile(
                      dense: true,
                      value: sel,
                      title: Text(per.label),
                      onChanged: (v) {
                        setSheetState(() {
                          if (v == true && selecionadas.length < maxEsp) {
                            selecionadas.add(per.label);
                          } else if (v == false) {
                            selecionadas.remove(per.label);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// 7. BARDO — Inspiração (aplicada automaticamente em todas as perícias)
// ============================================================================

class _MiniBadge extends StatelessWidget {
  final String texto;
  final Color cor;

  const _MiniBadge({required this.texto, required this.cor});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: cor.withValues(alpha: 0.30)),
      ),
      child: Text(
        texto,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: cor,
        ),
      ),
    );
  }
}

class _CardBardo extends StatelessWidget {
  final Personagem personagem;
  final ClasseDoPersonagem classe;
  final FichaCubit cubit;

  const _CardBardo({
    required this.personagem,
    required this.classe,
    required this.cubit,
  });

  @override
  Widget build(BuildContext context) {
    final nivel = classe.nivel;
    final bonus = 1 + ((nivel - 1) ~/ 4);
    final ativa = personagem.togglesCombateAtivos.contains('inspiracao');

    return _ClassCardShell(
      cardKey: const Key('card_bardo_inspiracao'),
      iconName: 'bardo',
      titulo: 'Bardo • Inspiração',
      subtitulo: ativa
          ? 'Ativa: +$bonus em testes de perícia (si e aliados em alcance curto)'
          : 'Ação padrão • 2 PM • +$bonus em testes de perícia na cena',
      accentColor: const Color(0xFFDB2777),
      ativoDestaque: ativa,
      trailing: Switch(
        key: const Key('toggle_bardo_inspiracao'),
        value: ativa,
        activeTrackColor: const Color(0xFFDB2777),
        onChanged: (_) => cubit.alternarToggleClasse(
          'inspiracao',
          custoPmAoAtivar: 2,
          nomeAcao: 'Inspiração',
        ),
      ),
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _MiniBadge(
              texto: ativa
                  ? '+$bonus já aplicado nas perícias'
                  : 'Gatilho disponível nas rolagens de perícia',
              cor: const Color(0xFFDB2777),
            ),
            if (nivel >= 2)
              const _MiniBadge(
                texto: 'Eclético (usa perícias sem treino por 1 PM)',
                cor: Color(0xFF64748B),
              ),
          ],
        ),
      ],
    );
  }
}

// ============================================================================
// 8. BUCANEIRO — Insolência, Audácia, Panache e Evasão
// ============================================================================

class _CardBucaneiro extends StatelessWidget {
  final Personagem personagem;
  final ClasseDoPersonagem classe;
  final FichaCubit cubit;

  const _CardBucaneiro({
    required this.personagem,
    required this.classe,
    required this.cubit,
  });

  @override
  Widget build(BuildContext context) {
    final nivel = classe.nivel;
    final car = max(0, personagem.getValorFinal('CAR'));
    final insolencia = personagem.usaArmaduraPesada ? 0 : min(nivel, car);

    return _ClassCardShell(
      cardKey: const Key('card_bucaneiro_destaque'),
      iconName: 'bucaneiro',
      titulo: 'Bucaneiro • Audácia & Panache',
      subtitulo: insolencia > 0
          ? 'Insolência (+$insolencia Defesa) ativa • Audácia (+$car) nas rolagens'
          : 'Audácia (+$car • 2 PM) disponível nas rolagens de perícia',
      accentColor: const Color(0xFF0F766E),
      trailing: nivel >= 5
          ? FilledButton.tonal(
              key: const Key('btn_bucaneiro_panache'),
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              onPressed: () => cubit.recuperarPM(1),
              child: const Text(
                'Panache +1 PM',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
              ),
            )
          : null,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _MiniBadge(
              texto: personagem.usaArmaduraPesada
                  ? 'Insolência inativa (armadura pesada)'
                  : 'Insolência: +$insolencia Defesa',
              cor: const Color(0xFF0F766E),
            ),
            if (nivel >= 10)
              const _MiniBadge(
                texto: 'Evasão Aprimorada (0 dano / ½ na falha)',
                cor: Color(0xFF1D4ED8),
              )
            else if (nivel >= 2)
              const _MiniBadge(
                texto: 'Evasão (0 dano ao passar em Reflexos)',
                cor: Color(0xFF1D4ED8),
              ),
            if (nivel >= 5)
              const _MiniBadge(
                texto: 'Panache: +1 PM em crítico ou abate',
                cor: Color(0xFFB45309),
              ),
          ],
        ),
      ],
    );
  }
}

// ============================================================================
// 9. NOBRE — Autoconfiança, Orgulho, Gritar Ordens, Palavras Afiadas
// ============================================================================

class _CardNobre extends StatefulWidget {
  final Personagem personagem;
  final ClasseDoPersonagem classe;
  final FichaCubit cubit;

  const _CardNobre({
    required this.personagem,
    required this.classe,
    required this.cubit,
  });

  @override
  State<_CardNobre> createState() => _CardNobreState();
}

class _CardNobreState extends State<_CardNobre> {
  static final _rng = Random();
  int _pmOrdens = 1;
  String? _ultimaAcao;

  @override
  Widget build(BuildContext context) {
    final p = widget.personagem;
    final nivel = widget.classe.nivel;
    final car = max(1, p.getValorFinal('CAR'));
    final pmAtual = p.pmAtual;
    final maxPmOrdens = min(5, max(1, 1 + ((nivel - 1) ~/ 4)));
    final pmOrdens = _pmOrdens.clamp(1, maxPmOrdens);
    final dadosPalavras = nivel >= 18
        ? 6
        : nivel >= 14
            ? 5
            : nivel >= 10
                ? 4
                : nivel >= 6
                    ? 3
                    : 2;
    final cdCar = 10 + (p.nivelPersonagem ~/ 2) + p.getValorFinal('CAR');

    return _ClassCardShell(
      cardKey: const Key('card_nobre_destaque'),
      iconName: 'nobre',
      titulo: 'Nobre • Autoridade & Orgulho',
      subtitulo:
          'Autoconfiança (CAR na Defesa) • Orgulho (+2/PM) nas rolagens de perícia',
      accentColor: const Color(0xFF7C3AED),
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (nivel >= 2)
              FilledButton.tonalIcon(
                key: const Key('btn_nobre_palavras_afiadas'),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: pmAtual >= 1
                    ? () {
                        widget.cubit.gastarPM(1);
                        final rols = List.generate(
                          dadosPalavras,
                          (_) => _rng.nextInt(6) + 1,
                        );
                        final total = rols.fold(0, (a, b) => a + b);
                        setState(() {
                          _ultimaAcao =
                              'Palavras Afiadas: $total psíquico (${dadosPalavras}d6: ${rols.join("+")}) • Vontade CD $cdCar ½';
                        });
                      }
                    : null,
                icon: const Icon(Icons.record_voice_over_rounded, size: 15),
                label: Text(
                  'Palavras Afiadas (${dadosPalavras}d6 • -1 PM)',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            if (nivel >= 3)
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                children: [
                  if (maxPmOrdens > 1)
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: pmOrdens > 1
                          ? () => setState(() => _pmOrdens = pmOrdens - 1)
                          : null,
                      child: const Padding(
                        padding: EdgeInsets.all(3),
                        child: Icon(Icons.remove_circle_outline, size: 17),
                      ),
                    ),
                  OutlinedButton(
                    key: const Key('btn_nobre_gritar_ordens'),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: pmAtual >= pmOrdens
                        ? () {
                            widget.cubit.gastarPM(pmOrdens);
                            setState(() {
                              _ultimaAcao =
                                  'Gritar Ordens: aliados em alcance curto recebem +$pmOrdens em perícias até seu próximo turno.';
                            });
                          }
                        : null,
                    child: Text(
                      'Gritar Ordens (+$pmOrdens • -$pmOrdens PM)',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (maxPmOrdens > 1)
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: pmOrdens < maxPmOrdens
                          ? () => setState(() => _pmOrdens = pmOrdens + 1)
                          : null,
                      child: const Padding(
                        padding: EdgeInsets.all(3),
                        child: Icon(Icons.add_circle_outline, size: 17),
                      ),
                    ),
                ],
              ),
            if (nivel >= 5)
              OutlinedButton.icon(
                key: const Key('btn_nobre_riqueza'),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                onPressed: () {
                  final d20 = _rng.nextInt(20) + 1;
                  final ganhoTo = max(1, d20 + p.getValorFinal('CAR') + nivel);
                  widget.cubit.definirTibares(ouro: p.tibaresOuro + ganhoTo);
                  setState(() {
                    _ultimaAcao =
                        'Riqueza: +$ganhoTo TO (d20:$d20 + CAR:${p.getValorFinal('CAR')} + Nv:$nivel) adicionados à bolsa!';
                  });
                },
                icon: const Icon(Icons.monetization_on_outlined, size: 15),
                label: const Text(
                  'Riqueza (+TO)',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ),
          ],
        ),
        if (_ultimaAcao != null) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F3FF),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: const Color(0xFF7C3AED).withValues(alpha: 0.35),
              ),
            ),
            child: Text(
              _ultimaAcao!,
              key: const Key('texto_nobre_ultima_acao'),
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF5B21B6),
              ),
            ),
          ),
        ],
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _MiniBadge(
              texto: 'Orgulho: até +${min(5, car) * 2} em perícias',
              cor: const Color(0xFF7C3AED),
            ),
            _MiniBadge(
              texto: p.escolhasHooks['nobre_espolio_usado'] == true
                  ? 'Espólio já resgatado'
                  : 'Espólio: 1 item grátis até T\$ 2.000 na Loja',
              cor: const Color(0xFF0F766E),
            ),
            if (nivel >= 5)
              const _MiniBadge(
                texto: 'Presença Aristocrática',
                cor: Color(0xFFB45309),
              ),
            if (nivel >= 20)
              const _MiniBadge(
                texto: 'Realeza (CD +5 / dobra bônus)',
                cor: Color(0xFF9A3412),
              ),
          ],
        ),
      ],
    );
  }
}

// ============================================================================
// 10. PALADINO — Abençoado, Golpe Divino, Cura pelas Mãos, Aura, Julgamentos
// ============================================================================

class _CardPaladino extends StatefulWidget {
  final Personagem personagem;
  final ClasseDoPersonagem classe;
  final FichaCubit cubit;

  const _CardPaladino({
    required this.personagem,
    required this.classe,
    required this.cubit,
  });

  @override
  State<_CardPaladino> createState() => _CardPaladinoState();
}

class _CardPaladinoState extends State<_CardPaladino> {
  static final _rng = Random();
  int _pmCura = 1;
  int? _ultimaCuraRolada;
  String? _ultimaMensagem;

  @override
  Widget build(BuildContext context) {
    final p = widget.personagem;
    final nivel = widget.classe.nivel;
    final car = max(0, p.getValorFinal('CAR'));
    final pmAtual = p.pmAtual;
    final dadosGolpeDivino = 1 + ((nivel - 1) ~/ 4);
    final maxPmCura = min(5, 1 + ((nivel - 1) ~/ 4));
    final pmCura = _pmCura.clamp(1, maxPmCura);
    final auraAtiva = p.togglesCombateAtivos.contains('aura_sagrada');
    final bencao = p.escolhasHooks['paladino_bencao_justica']?.toString() ?? '';

    final julgamentos = widget.classe.poderesEscolhidos
        .where((pd) => pd.nome.toLowerCase().contains('julgamento'))
        .toList();

    final divNome = p.divindade?.id == 'o_bem'
        ? 'Segue o Bem'
        : (p.divindade?.nome ?? 'Sem Divindade');

    return _ClassCardShell(
      cardKey: const Key('card_paladino_destaque'),
      iconName: 'paladino',
      titulo: 'Paladino • Luz & Julgamento',
      subtitulo:
          'Abençoado ($divNome) • Golpe Divino (+$car Atq / +${dadosGolpeDivino}d8)',
      accentColor: const Color(0xFFB45309),
      ativoDestaque: auraAtiva,
      trailing: nivel >= 3
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Aura',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: auraAtiva
                        ? const Color(0xFFB45309)
                        : FichaTokens.textSecondary(context),
                  ),
                ),
                Switch(
                  key: const Key('toggle_paladino_aura_sagrada'),
                  value: auraAtiva,
                  activeTrackColor: const Color(0xFFB45309),
                  onChanged: (_) => widget.cubit.alternarToggleClasse(
                    'aura_sagrada',
                    custoPmAoAtivar: 1,
                    nomeAcao: 'Aura Sagrada',
                  ),
                ),
              ],
            )
          : null,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.tonalIcon(
              key: const Key('btn_paladino_golpe_divino'),
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                backgroundColor: const Color(0xFFFEF3C7),
                foregroundColor: const Color(0xFF92400E),
              ),
              onPressed: pmAtual >= 2
                  ? () {
                      widget.cubit.gastarPM(2);
                      final rols = List.generate(
                        dadosGolpeDivino,
                        (_) => _rng.nextInt(8) + 1,
                      );
                      final danoExtra = rols.fold(0, (a, b) => a + b);
                      setState(() {
                        _ultimaCuraRolada = null;
                        _ultimaMensagem =
                            'Golpe Divino (-2 PM): +$car no ataque e +$danoExtra de dano de luz (${dadosGolpeDivino}d8: ${rols.join("+")}).';
                      });
                      if (p.armas.isNotEmpty) {
                        mostrarDialogoAtaqueArma(
                          context,
                          personagem: widget.cubit.personagem,
                          arma: p.armas.first,
                          bonusAtaqueInicial: car,
                          bonusDanoInicial: danoExtra,
                        );
                      }
                    }
                  : null,
              icon: const Icon(Icons.bolt_rounded, size: 15),
              label: Text(
                'Golpe Divino (+$car / +${dadosGolpeDivino}d8 • -2 PM)',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (nivel >= 2)
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 2,
                children: [
                  if (maxPmCura > 1)
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: pmCura > 1
                          ? () => setState(() => _pmCura = pmCura - 1)
                          : null,
                      child: const Padding(
                        padding: EdgeInsets.all(3),
                        child: Icon(Icons.remove_circle_outline, size: 17),
                      ),
                    ),
                  OutlinedButton.icon(
                    key: const Key('btn_paladino_cura_maos'),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: pmAtual >= pmCura
                        ? () {
                            widget.cubit.gastarPM(pmCura);
                            final rols = List.generate(
                              pmCura,
                              (_) => _rng.nextInt(8) + 1,
                            );
                            final total = rols.fold(0, (a, b) => a + b) + pmCura;
                            setState(() {
                              _ultimaCuraRolada = total;
                              _ultimaMensagem =
                                  'Cura pelas Mãos (-$pmCura PM): curou $total PV (${pmCura}d8+$pmCura).';
                            });
                          }
                        : null,
                    icon: const Icon(Icons.favorite_outline_rounded, size: 15),
                    label: Text(
                      'Cura (${pmCura}d8+$pmCura • -$pmCura PM)',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (maxPmCura > 1)
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: pmCura < maxPmCura
                          ? () => setState(() => _pmCura = pmCura + 1)
                          : null,
                      child: const Padding(
                        padding: EdgeInsets.all(3),
                        child: Icon(Icons.add_circle_outline, size: 17),
                      ),
                    ),
                ],
              ),
            TextButton(
              key: const Key('btn_paladino_codigo_heroi'),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: () => _mostrarCodigoHeroi(context),
              child: const Text(
                'Código do Herói',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        if (_ultimaMensagem != null) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: const Color(0xFFB45309).withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _ultimaMensagem!,
                    key: const Key('texto_paladino_ultima_acao'),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
                if (_ultimaCuraRolada != null)
                  TextButton(
                    key: const Key('btn_paladino_aplicar_cura_pv'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () {
                      final cura = _ultimaCuraRolada!;
                      widget.cubit.curarPV(cura);
                      setState(() => _ultimaCuraRolada = null);
                    },
                    child: Text(
                      '+$_ultimaCuraRolada PV',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (nivel >= 5) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Bênção da Justiça:',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
              ChoiceChip(
                key: const Key('chip_paladino_egide'),
                visualDensity: VisualDensity.compact,
                label: const Text('Égide Sagrada', style: TextStyle(fontSize: 11)),
                selected: bencao == 'egide',
                onSelected: (_) => widget.cubit.definirEscolhaHookFicha(
                  'paladino_bencao_justica',
                  'egide',
                ),
              ),
              ChoiceChip(
                key: const Key('chip_paladino_montaria'),
                visualDensity: VisualDensity.compact,
                label: const Text('Montaria Sagrada', style: TextStyle(fontSize: 11)),
                selected: bencao == 'montaria',
                onSelected: (_) => widget.cubit.definirEscolhaHookFicha(
                  'paladino_bencao_justica',
                  'montaria',
                ),
              ),
            ],
          ),
        ],
        if (julgamentos.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: FichaTokens.surface(context),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: FichaTokens.border(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Julgamentos Divinos (Ação de mov. • Cena • Diferentes acumulam)',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF92400E),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: julgamentos.map((j) {
                    final toggleId = 'julgamento_${j.key}';
                    final ativo = p.togglesCombateAtivos.contains(toggleId);
                    final rotulo = j.nome.replaceFirst(
                      RegExp(r'^Julgamento Divino:\s*', caseSensitive: false),
                      '',
                    );
                    return FilterChip(
                      key: Key('chip_julgamento_${j.key}'),
                      visualDensity: VisualDensity.compact,
                      selected: ativo,
                      label: Text(
                        rotulo,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onSelected: (_) => widget.cubit.alternarToggleClasse(
                        toggleId,
                        custoPmAoAtivar: 1,
                        nomeAcao: j.nome,
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ],
        if (nivel >= 3 || nivel >= 20) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (nivel >= 3)
                _MiniBadge(
                  texto: auraAtiva
                      ? 'Aura Sagrada: +$car em Resistências ativo'
                      : 'Aura Sagrada: +$car em Resistências (1 PM)',
                  cor: const Color(0xFFB45309),
                ),
              if (nivel >= 20)
                const _MiniBadge(
                  texto: 'Vingador Sagrado (10 PM • Transformação)',
                  cor: Color(0xFF9A3412),
                ),
            ],
          ),
        ],
      ],
    );
  }

  void _mostrarCodigoHeroi(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Código do Herói (Paladino)'),
        content: const Text(
          'Você deve sempre manter sua palavra e nunca pode recusar um pedido de ajuda de alguém inocente. '
          'Além disso, nunca pode mentir, trapacear ou roubar. Se violar o código, você perde todos os seus PM '
          'e só pode recuperá-los a partir do próximo dia.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Entendi'),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// 11. CLÉRIGO — Devoto Fiel / Panteão, Missas e Mão da Divindade
// ============================================================================

class _CardClerigo extends StatefulWidget {
  final Personagem personagem;
  final ClasseDoPersonagem classe;
  final FichaCubit cubit;

  const _CardClerigo({
    required this.personagem,
    required this.classe,
    required this.cubit,
  });

  @override
  State<_CardClerigo> createState() => _CardClerigoState();
}

class _CardClerigoState extends State<_CardClerigo> {
  String? _missaCelebrada;

  @override
  Widget build(BuildContext context) {
    final p = widget.personagem;
    final nivel = widget.classe.nivel;
    final ehPanteao = p.divindade?.id == 'panteao';
    final energia = p.canalizacaoEnergia?.name.toUpperCase() ?? 'POSITIVA';
    final missas = widget.classe.poderesEscolhidos
        .where((pd) => pd.nome.toLowerCase().contains('missa'))
        .toList();

    return _ClassCardShell(
      cardKey: const Key('card_clerigo_destaque'),
      iconName: 'clerigo',
      titulo: ehPanteao ? 'Clérigo do Panteão' : 'Clérigo • Devoto Fiel',
      subtitulo: ehPanteao
          ? 'Sem armas cortantes/perfurantes • Maça • Energia $energia'
          : 'Devoto de ${p.divindade?.nome ?? "Divindade"} (2 Poderes Concedidos) • Energia $energia',
      accentColor: const Color(0xFF1D4ED8),
      children: [
        if (missas.isNotEmpty) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: missas.map((m) {
              return ActionChip(
                key: Key('btn_missa_${m.key}'),
                visualDensity: VisualDensity.compact,
                avatar: const Icon(
                  Icons.church_outlined,
                  size: 15,
                  color: Color(0xFF1D4ED8),
                ),
                label: Text(
                  '${m.nome} (-1 PM)',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onPressed: p.pmAtual >= 1
                    ? () {
                        widget.cubit.gastarPM(1);
                        setState(() {
                          _missaCelebrada =
                              '${m.nome} celebrada (-1 PM, duração 1 dia).';
                        });
                      }
                    : null,
              );
            }).toList(),
          ),
          if (_missaCelebrada != null) ...[
            const SizedBox(height: 6),
            Text(
              _missaCelebrada!,
              key: const Key('texto_clerigo_missa'),
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1D4ED8),
              ),
            ),
          ],
          const SizedBox(height: 6),
        ],
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _MiniBadge(
              texto: ehPanteao
                  ? 'Restrição: proibido corte/perfuração'
                  : 'Devoto Fiel (2 poderes concedidos)',
              cor: const Color(0xFF1D4ED8),
            ),
            if (nivel >= 20)
              const _MiniBadge(
                texto: 'Mão da Divindade (3 magias divinas grátis/cena)',
                cor: Color(0xFFB45309),
              ),
          ],
        ),
      ],
    );
  }
}

// ============================================================================
// 12. DRUIDA — Resumo, Card Próprio de Forma Selvagem e Companheiro Animal
// ============================================================================

class _CardDruida extends StatelessWidget {
  final Personagem personagem;
  final ClasseDoPersonagem classe;
  final FichaCubit cubit;

  const _CardDruida({
    required this.personagem,
    required this.classe,
    required this.cubit,
  });

  @override
  Widget build(BuildContext context) {
    final p = personagem;
    final nivel = classe.nivel;

    return _ClassCardShell(
      cardKey: const Key('card_druida_destaque'),
      iconName: 'druida',
      titulo: 'Druida • Devoto Fiel da Natureza',
      subtitulo:
          'Devoção: ${p.divindade?.nome ?? "Natureza"} (2 Poderes Concedidos) • +1 magia a cada nível par',
      accentColor: const Color(0xFF15803D),
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _MiniBadge(
              texto: 'Nível $nivel: ${nivel ~/ 2} magia(s) de níveis pares',
              cor: const Color(0xFF0F766E),
            ),
            if (p.tipoCompanheiroAnimal != null &&
                p.tipoCompanheiroAnimal!.isNotEmpty)
              _MiniBadge(
                texto: 'Companheiro Animal: ${p.tipoCompanheiroAnimal}',
                cor: const Color(0xFF15803D),
              ),
          ],
        ),
      ],
    );
  }
}

class _CardDruidaFormaSelvagem extends StatelessWidget {
  final Personagem personagem;
  final ClasseDoPersonagem classe;
  final FichaCubit cubit;

  const _CardDruidaFormaSelvagem({
    required this.personagem,
    required this.classe,
    required this.cubit,
  });

  /// Fallback completo das 5 Formas Selvagens oficiais de T20 JdA caso o SQLite não tenha carregado.
  static List<FormaSelvagem> _obterFormasDisponiveis() {
    if (BancoDeFormasSelvagens.todas.isNotEmpty) {
      return BancoDeFormasSelvagens.todas;
    }
    return const [
      FormaSelvagem(
        key: 'forma_agil',
        nome: 'Forma Ágil',
        descricaoGeral:
            'DES +6, 2 armas naturais 1d6 (19). Aprimorada (6 PM): DES +10, +3m, 1d8, Grande. Superior (10 PM): DES +20, +6m, 1d10, Grande.',
        niveis: {
          'padrao': NivelFormaSelvagem(
            custoPm: 3,
            nivelMinimo: 1,
            modificadores: {'DES': 6},
            armasNaturais: [
              ArmaNaturalForma(tipo: 'duas_armas', dano: '1d6', critico: '19/x2'),
            ],
          ),
          'aprimorada': NivelFormaSelvagem(
            custoPm: 6,
            nivelMinimo: 6,
            tamanho: 'Grande',
            modificadores: {'DES': 10},
            armasNaturais: [
              ArmaNaturalForma(tipo: 'duas_armas', dano: '1d8', critico: '19/x2'),
            ],
          ),
          'superior': NivelFormaSelvagem(
            custoPm: 10,
            nivelMinimo: 12,
            tamanho: 'Grande',
            modificadores: {'DES': 20},
            armasNaturais: [
              ArmaNaturalForma(tipo: 'duas_armas', dano: '1d10', critico: '19/x2'),
            ],
          ),
        },
      ),
      FormaSelvagem(
        key: 'forma_feroz',
        nome: 'Forma Feroz',
        descricaoGeral:
            'FOR +6, Def +2, 1d8. Aprimorada (6 PM): FOR +10, Def +5, 2d6, Grande. Superior (10 PM): FOR +20, Def +10, 4d6, Enorme.',
        niveis: {
          'padrao': NivelFormaSelvagem(
            custoPm: 3,
            nivelMinimo: 1,
            modificadores: {'FOR': 6, 'DEFESA': 2},
            armasNaturais: [
              ArmaNaturalForma(tipo: 'arma_natural', dano: '1d8', critico: '20/x2'),
            ],
          ),
          'aprimorada': NivelFormaSelvagem(
            custoPm: 6,
            nivelMinimo: 6,
            tamanho: 'Grande',
            modificadores: {'FOR': 10, 'DEFESA': 5},
            armasNaturais: [
              ArmaNaturalForma(tipo: 'arma_natural', dano: '2d6', critico: '20/x2'),
            ],
          ),
          'superior': NivelFormaSelvagem(
            custoPm: 10,
            nivelMinimo: 12,
            tamanho: 'Enorme',
            modificadores: {'FOR': 20, 'DEFESA': 10},
            armasNaturais: [
              ArmaNaturalForma(tipo: 'arma_natural', dano: '4d6', critico: '20/x2'),
            ],
          ),
        },
      ),
      FormaSelvagem(
        key: 'forma_resistente',
        nome: 'Forma Resistente',
        descricaoGeral:
            'Def +5, RD 5, 1d6. Aprimorada (6 PM): FOR +6, Def +10, RD 10, 1d8, Grande. Superior (10 PM): FOR +10, Def +15, RD 15, 2d6, Enorme.',
        niveis: {
          'padrao': NivelFormaSelvagem(
            custoPm: 3,
            nivelMinimo: 1,
            modificadores: {'DEFESA': 5, 'RD': 5},
            armasNaturais: [
              ArmaNaturalForma(tipo: 'arma_natural', dano: '1d6', critico: '20/x2'),
            ],
          ),
          'aprimorada': NivelFormaSelvagem(
            custoPm: 6,
            nivelMinimo: 6,
            tamanho: 'Grande',
            modificadores: {'FOR': 6, 'DEFESA': 10, 'RD': 10},
            armasNaturais: [
              ArmaNaturalForma(tipo: 'arma_natural', dano: '1d8', critico: '20/x2'),
            ],
          ),
          'superior': NivelFormaSelvagem(
            custoPm: 10,
            nivelMinimo: 12,
            tamanho: 'Enorme',
            modificadores: {'FOR': 10, 'DEFESA': 15, 'RD': 15},
            armasNaturais: [
              ArmaNaturalForma(tipo: 'arma_natural', dano: '2d6', critico: '20/x2'),
            ],
          ),
        },
      ),
      FormaSelvagem(
        key: 'forma_sorrateira',
        nome: 'Forma Sorrateira',
        descricaoGeral:
            'DES +6, 1d4, Pequeno. Aprimorada (6 PM): DES +10, Minúsculo. Superior (10 PM): DES +20, Voo 18m, Minúsculo.',
        niveis: {
          'padrao': NivelFormaSelvagem(
            custoPm: 3,
            nivelMinimo: 1,
            tamanho: 'Pequeno',
            modificadores: {'DES': 6},
            armasNaturais: [
              ArmaNaturalForma(tipo: 'arma_natural', dano: '1d4', critico: '20/x2'),
            ],
          ),
          'aprimorada': NivelFormaSelvagem(
            custoPm: 6,
            nivelMinimo: 6,
            tamanho: 'Minúsculo',
            modificadores: {'DES': 10},
          ),
          'superior': NivelFormaSelvagem(
            custoPm: 10,
            nivelMinimo: 12,
            tamanho: 'Minúsculo',
            modificadores: {'DES': 20},
          ),
        },
      ),
      FormaSelvagem(
        key: 'forma_veloz',
        nome: 'Forma Veloz',
        descricaoGeral:
            'DES +6, 1d6, Desl. 15m / Esc. ou Nat. 9m. Aprimorada (6 PM): DES +10, 18m / 12m. Superior (10 PM): DES +20, Nat. 18m ou Voo 24m.',
        niveis: {
          'padrao': NivelFormaSelvagem(
            custoPm: 3,
            nivelMinimo: 1,
            modificadores: {'DES': 6},
            armasNaturais: [
              ArmaNaturalForma(tipo: 'arma_natural', dano: '1d6', critico: '20/x2'),
            ],
          ),
          'aprimorada': NivelFormaSelvagem(
            custoPm: 6,
            nivelMinimo: 6,
            modificadores: {'DES': 10},
            armasNaturais: [
              ArmaNaturalForma(tipo: 'arma_natural', dano: '1d6', critico: '20/x2'),
            ],
          ),
          'superior': NivelFormaSelvagem(
            custoPm: 10,
            nivelMinimo: 12,
            modificadores: {'DES': 20},
            armasNaturais: [
              ArmaNaturalForma(tipo: 'arma_natural', dano: '1d6', critico: '20/x2'),
            ],
          ),
        },
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = personagem;
    final nivel = classe.nivel;
    final emForma = p.estaEmFormaSelvagem;
    final formaAtiva = p.formaSelvagemAtiva;
    final tierLabel = nivel >= 12
        ? 'Superior (10 PM)'
        : nivel >= 6
            ? 'Aprimorada (6 PM)'
            : 'Padrão (3 PM)';
    final formas = _obterFormasDisponiveis();

    return _ClassCardShell(
      cardKey: const Key('card_druida_forma_selvagem'),
      iconName: 'druida',
      titulo: emForma && formaAtiva != null
          ? 'Forma Selvagem • ${formaAtiva.nome}'
          : 'Forma Selvagem ($tierLabel)',
      subtitulo: emForma && formaAtiva != null
          ? 'Ativa: Def +${p.bonusFormaDefesa} • RD ${formaAtiva.rd} • Sem falar/armas/magias (+10 Enganação)'
          : 'Ação completa • Escolha uma das 5 formas para assumir na cena',
      accentColor: const Color(0xFF15803D),
      ativoDestaque: emForma,
      trailing: emForma
          ? FilledButton.tonal(
              key: const Key('btn_druida_reverter_forma'),
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              onPressed: () =>
                  cubit.atualizarPersonagem(p.reverterFormaSelvagem()),
              child: const Text(
                'Reverter',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
              ),
            )
          : null,
      children: [
        if (!emForma)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: formas.map((f) {
              final nf = f.getNivelParaDruida(nivel);
              return ActionChip(
                key: Key('btn_assumir_${f.key.toLowerCase()}'),
                visualDensity: VisualDensity.compact,
                avatar: const Icon(
                  Icons.pets_rounded,
                  size: 15,
                  color: Color(0xFF15803D),
                ),
                label: Text(
                  '${f.nome.replaceFirst("Forma ", "")} (-${nf.custoPm} PM)',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onPressed: p.pmAtual >= nf.custoPm
                    ? () => cubit.atualizarPersonagem(
                          p.assumirFormaSelvagem(f),
                        )
                    : null,
              );
            }).toList(),
          ),
        const SizedBox(height: 6),
        Text(
          'Regras: equipamento desaparece enquanto transformado; +10 em Enganação para se passar por animal comum; reverte se ficar inconsciente.',
          style: TextStyle(
            fontSize: 11,
            color: FichaTokens.textSecondary(context),
          ),
        ),
      ],
    );
  }
}

class _CardDruidaCompanheiroAnimal extends StatelessWidget {
  final Personagem personagem;
  final ClasseDoPersonagem classe;
  final FichaCubit cubit;

  const _CardDruidaCompanheiroAnimal({
    required this.personagem,
    required this.classe,
    required this.cubit,
  });

  static const _tiposAliado = [
    (
      key: 'AJUDANTE',
      nome: 'Ajudante',
      exemplos: 'Raposa, corvo, macaco, serpente, gato',
      beneficioIniciante: '+2 em duas perícias escolhidas',
      beneficioVeterano: '+2 em duas perícias (ou +4 em uma)',
      beneficioMestre: '+4 em duas perícias',
    ),
    (
      key: 'ASSASSINO',
      nome: 'Assassino',
      exemplos: 'Onça, lince',
      beneficioIniciante: '+1d6 em ataques furtivos / flanqueando',
      beneficioVeterano: '+2d6 em ataques furtivos / flanqueando',
      beneficioMestre: '+3d6 em ataques furtivos / flanqueando',
    ),
    (
      key: 'ATIRADOR',
      nome: 'Atirador',
      exemplos: 'Falcão, águia',
      beneficioIniciante: '+1d6 dano 1×/rodada à distância',
      beneficioVeterano: '+1d10 dano 1×/rodada à distância',
      beneficioMestre: '+2d8 dano 1×/rodada à distância',
    ),
    (
      key: 'FORTAO',
      nome: 'Fortão',
      exemplos: 'Lobo, javali, crocodilo',
      beneficioIniciante: '+1d8 dano corpo a corpo (1×/rodada)',
      beneficioVeterano: '+1d12 dano corpo a corpo (1×/rodada)',
      beneficioMestre: '+3d6 dano corpo a corpo (1×/rodada)',
    ),
    (
      key: 'GUARDIAO',
      nome: 'Guardião',
      exemplos: 'Alce, coruja, urso, tartaruga gigante, cão',
      beneficioIniciante: '+1 Defesa (automático na ficha)',
      beneficioVeterano: '+2 Defesa (automático na ficha)',
      beneficioMestre: '+3 Defesa (automático na ficha)',
    ),
    (
      key: 'MONTARIA',
      nome: 'Montaria',
      exemplos: 'Cavalo, lobo grande, urso',
      beneficioIniciante: 'Deslocamento 12m + ação de movimento extra',
      beneficioVeterano: 'Deslocamento 15m + ação de movimento extra',
      beneficioMestre: 'Deslocamento 15m + 2 ações de movimento',
    ),
    (
      key: 'PERSEGUIDOR',
      nome: 'Perseguidor',
      exemplos: 'Gambá, sabujo',
      beneficioIniciante: '+2 Percepção e Sobrevivência',
      beneficioVeterano: '+2 Percepção/Sobrevivência + Faro',
      beneficioMestre: '+4 Percepção/Sobrevivência + Faro',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final p = personagem;
    final nivel = classe.nivel;
    final patamar = nivel >= 12
        ? 'Mestre'
        : nivel >= 6
            ? 'Veterano'
            : 'Iniciante';
    final tipoAtual = (p.tipoCompanheiroAnimal ?? '').trim().toUpperCase();
    final especie =
        p.escolhasHooks['druida_companheiro_especie']?.toString() ?? '';
    final selecionado = _tiposAliado.where((t) => t.key == tipoAtual);

    String beneficioAtual(({
      String key,
      String nome,
      String exemplos,
      String beneficioIniciante,
      String beneficioVeterano,
      String beneficioMestre,
    }) t) {
      if (nivel >= 12) return t.beneficioMestre;
      if (nivel >= 6) return t.beneficioVeterano;
      return t.beneficioIniciante;
    }

    return _ClassCardShell(
      cardKey: const Key('card_druida_companheiro_animal'),
      iconName: 'druida',
      titulo: 'Companheiro Animal • $patamar',
      subtitulo: selecionado.isNotEmpty
          ? '${selecionado.first.nome}${especie.isNotEmpty ? " ($especie)" : ""} • ${beneficioAtual(selecionado.first)}'
          : 'Escolha o tipo de aliado do seu companheiro animal',
      accentColor: const Color(0xFF0F766E),
      ativoDestaque: selecionado.isNotEmpty,
      trailing: TextButton(
        key: const Key('btn_druida_especie_companheiro'),
        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
        onPressed: () async {
          final res = await showDialog<String>(
            context: context,
            builder: (_) => CampoTextoDialog(
              titulo: 'Espécie / Nome do Companheiro',
              valorInicial: especie,
              label: 'Ex.: Lobo Branco, Falcão Dourado',
              hint: 'Lobo',
            ),
          );
          if (res != null) {
            cubit.definirCompanheiroAnimal(
              tipoAtual.isNotEmpty ? tipoAtual : 'FORTAO',
              especie: res,
            );
          }
        },
        child: Text(
          especie.isNotEmpty ? 'Editar' : 'Espécie',
          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
        ),
      ),
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: _tiposAliado.map((t) {
            final sel = t.key == tipoAtual;
            return ChoiceChip(
              key: Key('chip_companheiro_${t.key.toLowerCase()}'),
              visualDensity: VisualDensity.compact,
              selected: sel,
              label: Text(
                t.nome,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
              onSelected: (_) => cubit.definirCompanheiroAnimal(t.key),
            );
          }).toList(),
        ),
        if (selecionado.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            'Exemplos: ${selecionado.first.exemplos}. Patamar automático: Iniciante (Nv.1–5), Veterano (Nv.6–11), Mestre (Nv.12+).',
            style: TextStyle(
              fontSize: 11,
              color: FichaTokens.textSecondary(context),
            ),
          ),
        ],
      ],
    );
  }
}

// ============================================================================
// 13. INVENTOR — Oficina de Engenhocas, Protótipo, Fábrica, Item Superior e Comerciante
// ============================================================================

class _CardInventor extends StatefulWidget {
  final Personagem personagem;
  final ClasseDoPersonagem classe;
  final FichaCubit cubit;

  const _CardInventor({
    required this.personagem,
    required this.classe,
    required this.cubit,
  });

  @override
  State<_CardInventor> createState() => _CardInventorState();
}

class _CardInventorState extends State<_CardInventor> {
  static final _rng = Random();
  String? _ultimoTeste;

  @override
  Widget build(BuildContext context) {
    final p = widget.personagem;
    final nivel = widget.classe.nivel;
    final intVal = p.getValorFinal('INT');
    final temManutencao = widget.classe.poderesEscolhidos.any(
      (pd) => pd.nome.toLowerCase().contains('manuten'),
    );
    final limite = BancoDeRegrasEngenhocas.calcularLimiteEngenhocas(
      inteligencia: intVal,
      temManutencaoEficiente: temManutencao,
    );
    final circuloMax = BancoDeRegrasEngenhocas.circuloMaximoParaNivel(nivel);
    final melhoriasSuperior = nivel >= 11
        ? 4
        : nivel >= 8
            ? 3
            : nivel >= 5
                ? 2
                : nivel >= 2
                    ? 1
                    : 0;
    final temUsosHoje = p.engenhocas.any((e) => e.usosHoje > 0);

    return _ClassCardShell(
      cardKey: const Key('card_inventor_destaque'),
      iconName: 'inventor',
      titulo: 'Inventor • Oficina & Economia',
      subtitulo:
          'Engenhocas: ${p.engenhocas.length}/$limite (até $circuloMaxº círculo) • Engenhosidade (+${max(1, intVal)}) nas rolagens',
      accentColor: const Color(0xFFB45309),
      trailing: FilledButton.tonalIcon(
        key: const Key('btn_nova_engenhoca'),
        style: FilledButton.styleFrom(
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 10),
        ),
        onPressed: () => _abrirConstrutorEngenhoca(
          context,
          circuloMax: circuloMax,
          temManutencaoEficiente: temManutencao,
        ),
        icon: const Icon(Icons.add_rounded, size: 16),
        label: const Text(
          'Engenhoca',
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
        ),
      ),
      children: [
        if (p.engenhocas.isNotEmpty) ...[
          for (final eng in p.engenhocas)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: eng.enguicado
                    ? const Color(0xFFFEF2F2)
                    : FichaTokens.surface(context),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: eng.enguicado
                      ? const Color(0xFFEF4444).withValues(alpha: 0.45)
                      : FichaTokens.border(context),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          eng.nomeCustomizado,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '${eng.circulo}º Círc. • CD ${eng.cdAtivacaoAtual} (${eng.usosHoje} uso(s) hoje) • ${eng.modoUso}',
                          style: TextStyle(
                            fontSize: 11,
                            color: FichaTokens.textSecondary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (eng.enguicado)
                    TextButton(
                      key: Key('btn_reparar_engenhoca_${eng.id}'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () =>
                          widget.cubit.definirEnguicoEngenhoca(eng.id, false),
                      child: const Text(
                        'Reparar',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    )
                  else
                    FilledButton.tonal(
                      key: Key('btn_ativar_engenhoca_${eng.id}'),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: () {
                        final cdAntes = eng.cdAtivacaoAtual;
                        final bonusOficio = p.getValorPericia(
                          'OFICIO_ENGENHOQUEIRO',
                        );
                        final d20 = _rng.nextInt(20) + 1;
                        final total = d20 + bonusOficio;
                        final sucesso = total >= cdAntes;
                        widget.cubit.ativarEngenhoca(eng.id);
                        setState(() {
                          _ultimoTeste =
                              '${eng.nomeCustomizado}: $total (d20:$d20 + Ofício:$bonusOficio) vs CD $cdAntes → ${sucesso ? "ATIVADA!" : "Falhou (próxima CD ${cdAntes + 5})"}';
                        });
                      },
                      child: const Text(
                        'Ativar',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  IconButton(
                    tooltip: 'Remover engenhoca',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => widget.cubit.removerEngenhoca(eng.id),
                    icon: const Icon(Icons.delete_outline, size: 17),
                  ),
                ],
              ),
            ),
        ],
        if (_ultimoTeste != null) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: const Color(0xFFB45309).withValues(alpha: 0.35),
              ),
            ),
            child: Text(
              _ultimoTeste!,
              key: const Key('texto_inventor_teste_engenhoca'),
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF92400E),
              ),
            ),
          ),
        ],
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              key: const Key('btn_inventor_abrir_loja'),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              onPressed: () => abrirModalLojaInventario(
                context: context,
                cubit: widget.cubit,
                modo: ModoCatalogoInventario.lojaCompleta,
              ),
              icon: const Icon(Icons.storefront_outlined, size: 15),
              label: Text(
                nivel >= 3
                    ? 'Loja (Fábrica 1/3 • Comerciante -10%)'
                    : 'Loja (Fábrica 1/3 do preço)',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (temUsosHoje)
              TextButton(
                key: const Key('btn_resetar_engenhocas'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: widget.cubit.resetarUsosDiariosEngenhocas,
                child: const Text(
                  'Novo Dia (zerar CDs)',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            const _MiniBadge(
              texto: 'Protótipo (1 item superior ou 10 alquímicos ≤ T\$ 500)',
              cor: Color(0xFFB45309),
            ),
            if (melhoriasSuperior > 0)
              _MiniBadge(
                texto: 'Criar Item Superior (até $melhoriasSuperior melhoria(s))',
                cor: const Color(0xFF0F766E),
              ),
            if (nivel >= 3)
              const _MiniBadge(
                texto: 'Comerciante (-10% compra / +10% venda)',
                cor: Color(0xFF1D4ED8),
              ),
          ],
        ),
      ],
    );
  }

  void _abrirConstrutorEngenhoca(
    BuildContext context, {
    required int circuloMax,
    required bool temManutencaoEficiente,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _SheetConstrutorEngenhoca(
        cubit: widget.cubit,
        circuloMax: circuloMax,
        temManutencaoEficiente: temManutencaoEficiente,
      ),
    );
  }
}

class _SheetConstrutorEngenhoca extends StatefulWidget {
  final FichaCubit cubit;
  final int circuloMax;
  final bool temManutencaoEficiente;

  const _SheetConstrutorEngenhoca({
    required this.cubit,
    required this.circuloMax,
    required this.temManutencaoEficiente,
  });

  @override
  State<_SheetConstrutorEngenhoca> createState() =>
      _SheetConstrutorEngenhocaState();
}

class _SheetConstrutorEngenhocaState extends State<_SheetConstrutorEngenhoca> {
  final _nomeCtrl = TextEditingController();
  final _buscaCtrl = TextEditingController();
  String _modoUso = 'empunhada';
  String? _magiaKey;
  String? _magiaNome;
  int _circuloSelecionado = 1;

  @override
  void dispose() {
    _nomeCtrl.dispose();
    _buscaCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _buscaCtrl.text.trim().toLowerCase();
    final magiasDisponiveis = BancoDeMagias.todas
        .where(
          (m) =>
              m.circulo <= widget.circuloMax &&
              (q.isEmpty || m.nome.toLowerCase().contains(q)),
        )
        .take(25)
        .toList();

    final custoPm = BancoDeRegrasEngenhocas.custoPmBaseParaCirculo(
      _circuloSelecionado,
    );
    final cdAtiv = BancoDeRegrasEngenhocas.calcularCdAtivacaoBase(custoPm);
    final cdFab = BancoDeRegrasEngenhocas.calcularCdFabricacao(custoPm);
    final custoT = BancoDeRegrasEngenhocas.calcularCustoFabricacaoTibares(
      custoPm,
    );

    return AnimatedPadding(
      duration: const Duration(milliseconds: 150),
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Nova Engenhoca',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('input_nome_engenhoca'),
                controller: _nomeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nome da Engenhoca',
                  hintText: 'Ex: Canhão de Faíscas (Curar Ferimentos)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Empunhada'),
                    selected: _modoUso == 'empunhada',
                    onSelected: (_) => setState(() => _modoUso = 'empunhada'),
                  ),
                  ChoiceChip(
                    label: const Text('Vestida'),
                    selected: _modoUso == 'vestida',
                    onSelected: (_) => setState(() => _modoUso = 'vestida'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('input_busca_magia_engenhoca'),
                controller: _buscaCtrl,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText:
                      'Magia simulada (até ${widget.circuloMax}º círculo)',
                  prefixIcon: const Icon(Icons.search, size: 18),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: magiasDisponiveis.length,
                  itemBuilder: (_, i) {
                    final m = magiasDisponiveis[i];
                    final sel = _magiaKey == m.id;
                    return ListTile(
                      dense: true,
                      selected: sel,
                      title: Text(
                        m.nome,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text('${m.circulo}º Círculo • ${m.escola}'),
                      trailing: sel
                          ? const Icon(
                              Icons.check_circle,
                              color: Color(0xFF15803D),
                            )
                          : null,
                      onTap: () => setState(() {
                        _magiaKey = m.id;
                        _magiaNome = m.nome;
                        _circuloSelecionado = m.circulo;
                        if (_nomeCtrl.text.trim().isEmpty) {
                          _nomeCtrl.text = 'Engenhoca: ${m.nome}';
                        }
                      }),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFFB45309).withValues(alpha: 0.3),
                  ),
                ),
                child: Text(
                  'Custo de Fabricação: T\$ $custoT • CD Fabricação: $cdFab • CD Ativação Base: $cdAtiv',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF92400E),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              FilledButton(
                key: const Key('btn_salvar_engenhoca'),
                onPressed: _magiaKey == null
                    ? null
                    : () {
                        final nome = _nomeCtrl.text.trim().isNotEmpty
                            ? _nomeCtrl.text.trim()
                            : 'Engenhoca: ${_magiaNome ?? _magiaKey}';
                        final eng = Engenhoca(
                          id: 'eng_${DateTime.now().millisecondsSinceEpoch}',
                          nomeCustomizado: nome,
                          magiaSimuladaKey: _magiaKey!,
                          circulo: _circuloSelecionado,
                          custoPmBase: custoPm,
                          modoUso: _modoUso,
                          cdAtivacaoBase: cdAtiv,
                          espacosOcupados:
                              BancoDeRegrasEngenhocas.espacoOcupadoPorEngenhoca(
                                temManutencaoEficiente:
                                    widget.temManutencaoEficiente,
                              ),
                        );
                        widget.cubit.adicionarEngenhoca(eng);
                        Navigator.pop(context);
                      },
                child: const Text('Adicionar Engenhoca à Oficina'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
