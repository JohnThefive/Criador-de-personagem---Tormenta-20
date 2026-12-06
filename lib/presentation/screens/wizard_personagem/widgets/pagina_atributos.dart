import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../domain/entities/personagem/personagem.dart';
import '../../../controllers/ficha_controller/personagem_cubit.dart';
import 'atributo_card_compra.dart';

const Map<String, String> _dicasAtributosT20 = {
  'FOR': 'Ataque e dano corpo a corpo, Atletismo e limite de carga.',
  'DES': 'Defesa, Reflexos, Iniciativa, Furtividade e ataques à distância.',
  'CON': 'Pontos de Vida (PV) e testes de Fortitude contra venenos/doenças.',
  'INT': 'Perícias treinadas extras (se positiva) e magias de Mago/Bruxo.',
  'SAB': 'Percepção, Vontade, Intuição e magias de Clérigo/Druida.',
  'CAR': 'Diplomacia, Enganação, Intimidação e magias de Feiticeiro/Bardo.',
};

Set<String> _atributosRecomendadosClasse(Personagem p) {
  if (p.classes.isEmpty) return const {};
  final c = p.classes.first;
  final id = c.classeDefinicao.idClasse.toLowerCase();
  final cam = c.caminhoEscolhido?.nome.toLowerCase() ?? '';
  return switch (id) {
    'arcanista' => cam == 'feiticeiro' ? const {'CAR', 'CON'} : const {'INT', 'CON'},
    'barbaro' || 'bárbaro' => const {'FOR', 'CON'},
    'bardo' => const {'CAR', 'DES'},
    'bucaneiro' => const {'DES', 'CAR'},
    'cacador' || 'caçador' => const {'DES', 'SAB'},
    'cavaleiro' => const {'FOR', 'CON', 'CAR'},
    'clerigo' || 'clérigo' => const {'SAB', 'CON'},
    'druida' => const {'SAB', 'CON'},
    'guerreiro' => const {'FOR', 'CON'},
    'inventor' => const {'INT', 'DES'},
    'ladino' => const {'DES', 'INT'},
    'lutador' => const {'FOR', 'CON', 'DES'},
    'nobre' => const {'CAR', 'CON'},
    'paladino' => const {'FOR', 'CAR', 'CON'},
    _ => const {},
  };
}

/// Etapa 2 do Wizard: Definição dos atributos por Compra de Pontos ou Rolagem 4d6,
/// com guia visual para novatos e prévia ao vivo dos modificadores raciais.
class PaginaAtributos extends StatelessWidget {
  final PersonagemState state;

  const PaginaAtributos({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final p = state.personagem;
    final recomendados = _atributosRecomendadosClasse(p);
    final nomeClasse = p.classes.isNotEmpty
        ? p.classes.first.classeDefinicao.nome
        : null;

    if (state.metodoAtributos == MetodoAtributos.nenhum) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildGuiaNovato(nomeClasse: nomeClasse, recomendados: recomendados),
            const SizedBox(height: 20),
            const Text(
              "Como você quer definir seus atributos?",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Center(
              child: BotaoSelecaoMetodo(
                icon: Icons.shopping_cart,
                titulo: "Compra de Pontos",
                descricao:
                    "Recomendado para iniciantes: distribua 10 pontos (de -1 a +4) com controle total.",
                onTap: () => context
                    .read<PersonagemCubit>()
                    .escolherMetodoAtributos(MetodoAtributos.compra),
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: BotaoSelecaoMetodo(
                icon: Icons.casino,
                titulo: "Rolagem de Dados",
                descricao:
                    "Clássico 4d6 descartando o menor (soma mínima +6 garantida pela regra oficial).",
                onTap: () => context
                    .read<PersonagemCubit>()
                    .escolherMetodoAtributos(MetodoAtributos.rolagem),
              ),
            ),
          ],
        ),
      );
    }

    if (state.metodoAtributos == MetodoAtributos.compra) {
      final zerado = state.pontosRestantesCompra == 0;
      return Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: zerado ? const Color(0xFFDCFCE7) : Colors.blueGrey[50],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          const Flexible(
                            child: Text(
                              "Pontos Restantes:",
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            "${state.pontosRestantesCompra}",
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: zerado
                                  ? Colors.green[800]
                                  : Colors.blue[800],
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => context
                          .read<PersonagemCubit>()
                          .escolherMetodoAtributos(MetodoAtributos.nenhum),
                      icon: const Icon(Icons.swap_horiz, size: 16),
                      label: const Text('Trocar método'),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'Custo T20:  -1 (+1 pt) • 0 (0) • +1 (1 pt) • +2 (2 pts) • +3 (4 pts) • +4 (7 pts)',
                  style: TextStyle(fontSize: 11, color: Color(0xFF374151)),
                ),
                if (nomeClasse != null && recomendados.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Priorize para $nomeClasse: ${recomendados.join(", ")} (raça já entra no FINAL).',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF991B1B),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(top: 6, bottom: 20),
              children: p.atributos.entries.map((entry) {
                final sigla = entry.key;
                final bonusFixo = p.raca?.modificadores[sigla] ?? 0;
                final bonusVar =
                    state.atributosVariaveisRaca.contains(sigla) ? 1 : 0;
                final bonusRacial = bonusFixo + bonusVar;
                final valorFinal = p.getValorFinal(
                  sigla,
                  bonusVariaveis: state.atributosVariaveisRaca,
                );
                return AtributoCardCompra(
                  sigla: sigla,
                  atributo: entry.value,
                  bonusRacial: bonusRacial,
                  valorFinal: valorFinal,
                  pontosRestantes: state.pontosRestantesCompra,
                  recomendado: recomendados.contains(sigla),
                  dicaNovato: _dicasAtributosT20[sigla],
                  onIncrement: () => context
                      .read<PersonagemCubit>()
                      .alterarAtributoCompra(sigla, 1),
                  onDecrement: () => context
                      .read<PersonagemCubit>()
                      .alterarAtributoCompra(sigla, -1),
                );
              }).toList(),
            ),
          ),
        ],
      );
    }

    if (state.metodoAtributos == MetodoAtributos.rolagem) {
      return TelaRolagemAtributos(
        state: state,
        recomendados: recomendados,
        nomeClasse: nomeClasse,
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildGuiaNovato({
    required String? nomeClasse,
    required Set<String> recomendados,
  }) {
    return Container(
      key: const Key('accordion_guia_atributos'),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Theme(
        data: ThemeData(dividerColor: Colors.transparent),
        child: ExpansionTile(
          dense: true,
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          leading: const Icon(
            Icons.school_rounded,
            color: Color(0xFFB45309),
            size: 20,
          ),
          title: const Text(
            'Como funcionam os atributos?',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13.5,
              color: Color(0xFF92400E),
            ),
          ),
          subtitle: nomeClasse != null && recomendados.isNotEmpty
              ? Text(
                  'Dica p/ $nomeClasse: priorize ${recomendados.join(" e ")}.',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF991B1B),
                  ),
                )
              : null,
          children: const [
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '• O número do atributo já é o bônus somado nas rolagens (0 = média, +3/+4 = alto, -1 = fraco).\n'
                '• Na Compra de Pontos, você distribui 10 pontos (baixar para -1 devolve +1 ponto).\n'
                '• Os bônus da sua Raça são somados automaticamente no valor final.',
                style: TextStyle(
                  fontSize: 12,
                  color: Color(0xFF78350F),
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BotaoSelecaoMetodo extends StatelessWidget {
  final IconData icon;
  final String titulo;
  final String descricao;
  final VoidCallback onTap;

  const BotaoSelecaoMetodo({
    super.key,
    required this.icon,
    required this.titulo,
    required this.descricao,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: Colors.red[900]!),
          borderRadius: BorderRadius.circular(14),
          boxShadow: const [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 4,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Icon(icon, size: 38, color: Colors.red[900]),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titulo,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    descricao,
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TelaRolagemAtributos extends StatelessWidget {
  final PersonagemState state;
  final Set<String> recomendados;
  final String? nomeClasse;

  const TelaRolagemAtributos({
    super.key,
    required this.state,
    this.recomendados = const {},
    this.nomeClasse,
  });

  static String _fmt(int v) => v >= 0 ? '+$v' : '$v';

  @override
  Widget build(BuildContext context) {
    if (state.valoresRolados.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.casino, size: 64, color: Color(0xFFB71C1C)),
              const SizedBox(height: 16),
              const Text(
                "Role 4d6, descarte o menor.\nSoma >= 6 garantida.",
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                icon: const Icon(Icons.play_arrow),
                label: const Text("ROLAR DADOS"),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFB71C1C),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 16,
                  ),
                ),
                onPressed: () => context.read<PersonagemCubit>().rolarDados(),
              ),
              const SizedBox(height: 12),
              TextButton.icon(
                key: const Key('btn_trocar_metodo_rolagem_vazia'),
                onPressed: () => context
                    .read<PersonagemCubit>()
                    .escolherMetodoAtributos(MetodoAtributos.nenhum),
                icon: const Icon(Icons.swap_horiz, size: 18),
                label: const Text('Trocar método'),
              ),
            ],
          ),
        ),
      );
    }

    final p = state.personagem;

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          color: Colors.amber[50],
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      "Valores Disponíveis:",
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => context
                        .read<PersonagemCubit>()
                        .escolherMetodoAtributos(MetodoAtributos.nenhum),
                    icon: const Icon(Icons.swap_horiz, size: 16),
                    label: const Text('Trocar método'),
                  ),
                ],
              ),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: state.valoresRolados
                    .map(
                      (val) => Chip(
                        label: Text(
                          _fmt(val),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        backgroundColor: Colors.white,
                        elevation: 1,
                      ),
                    )
                    .toList(),
              ),
              TextButton.icon(
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text("Não gostou? Rolar Novamente"),
                style: TextButton.styleFrom(foregroundColor: Colors.red[700]),
                onPressed: () => context.read<PersonagemCubit>().rolarDados(),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(top: 6, bottom: 20),
            children: p.atributos.entries.map((entry) {
              final sigla = entry.key;
              final indiceAlocadoParaMim = state.alocacaoIndices[sigla];
              final bonusRacial =
                  (p.raca?.modificadores[sigla] ?? 0) +
                  (state.atributosVariaveisRaca.contains(sigla) ? 1 : 0);
              final totalFinal = p.getValorFinal(
                sigla,
                bonusVariaveis: state.atributosVariaveisRaca,
              );
              final ehChave = recomendados.contains(sigla);

              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: ehChave
                        ? const Color(0xFFB71C1C)
                        : Colors.grey.shade300,
                  ),
                ),
                child: ListTile(
                  title: Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '$sigla (${entry.value.nome})',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      if (bonusRacial != 0)
                        Text(
                          'Raça ${_fmt(bonusRacial)}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: bonusRacial > 0
                                ? Colors.green[800]
                                : Colors.red[800],
                          ),
                        ),
                    ],
                  ),
                  subtitle: Text(
                    _dicasAtributosT20[sigla] ?? entry.value.nome,
                    style: const TextStyle(fontSize: 11),
                  ),
                  leading: CircleAvatar(
                    backgroundColor: indiceAlocadoParaMim != null
                        ? Colors.indigo
                        : Colors.grey[300],
                    child: Text(
                      _fmt(totalFinal),
                      style: TextStyle(
                        color: indiceAlocadoParaMim != null
                            ? Colors.white
                            : Colors.black38,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  trailing: DropdownButton<int>(
                    hint: const Text("Escolher"),
                    value: indiceAlocadoParaMim,
                    underline: const SizedBox.shrink(),
                    items: state.valoresRolados
                        .asMap()
                        .entries
                        .map((mapEntry) {
                          final index = mapEntry.key;
                          final valor = mapEntry.value;
                          final estaLivre = !state.alocacaoIndices
                              .containsValue(index);
                          final ehMeu = state.alocacaoIndices[sigla] == index;
                          if (!estaLivre && !ehMeu) return null;
                          return DropdownMenuItem<int>(
                            value: index,
                            child: Text(
                              _fmt(valor),
                              style: TextStyle(
                                fontWeight: ehMeu
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                color: valor >= 2
                                    ? Colors.green[700]
                                    : Colors.black,
                              ),
                            ),
                          );
                        })
                        .whereType<DropdownMenuItem<int>>()
                        .toList(),
                    onChanged: (indexSelecionado) {
                      if (indexSelecionado != null) {
                        context.read<PersonagemCubit>().alocarDado(
                          sigla,
                          indexSelecionado,
                        );
                      }
                    },
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}
