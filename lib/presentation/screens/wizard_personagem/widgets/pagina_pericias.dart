import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../domain/services/data_services/call_pericias.dart';
import '../../../../domain/entities/personagem/pericias.dart'; // Importe a entidade Pericia
import '../../../controllers/ficha_controller/personagem_cubit.dart';

class PaginaSelecaoPericias extends StatelessWidget {
  final PersonagemState state;

  const PaginaSelecaoPericias({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    if (state.personagem.classes.isEmpty) {
      return const Center(child: Text("Escolha uma classe primeiro"));
    }

    final classeDef = state.personagem.classes[0].classeDefinicao;

    // Calcula quantas perícias de Inteligência o jogador tem direito
    final modInt = state.personagem.getValorFinal('INT');
    final limiteInteligencia = modInt > 0 ? modInt : 0;

    final periciasFixas = classeDef.periciasFixas
        .map(_safeGetPericia)
        .whereType<Pericia>()
        .toList();

    final periciasOpcoes = classeDef.periciasOpcoes
        .map(_safeGetPericia)
        .whereType<Pericia>()
        .toList();

    final periciasExtrasDisponiveis = BancoDePericias.todas
        .where((p) => !classeDef.periciasFixas.contains(p.key))
        .toList();

    const gridDelegate = SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: 190,
      mainAxisExtent: 132,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
    );

    return CustomScrollView(
      slivers: [
        if (classeDef.idClasse.toLowerCase() == 'ladino')
          SliverToBoxAdapter(
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFCD34D)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.notifications_active_outlined,
                    color: Color(0xFFB45309),
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Especialista (Ladino): assim que finalizar a criação da ficha, um lembrete de uso único permitirá escolher ${modInt > 1 ? modInt : 1} perícia(s) treinada(s) para dobrar o bônus de treino por 1 PM.',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF78350F),
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

        // --- 1. PERÍCIAS FIXAS DA CLASSE ---
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Perícias Fixas da Classe",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
                Text(
                  "Você já recebe treinamento nestas perícias automaticamente:",
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverGrid(
            gridDelegate: gridDelegate,
            delegate: SliverChildBuilderDelegate((context, index) {
              final pericia = periciasFixas[index];
              return _PericiaCard(
                pericia: pericia,
                isFixed: true,
                isSelected: true,
                activeColor: const Color.fromARGB(255, 238, 255, 1),
              );
            }, childCount: periciasFixas.length),
          ),
        ),

        if (classeDef.periciasEscolhaExclusiva.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Escolha Obrigatória da Classe',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 6),
                  ...classeDef.periciasEscolhaExclusiva.asMap().entries.map((
                    entry,
                  ) {
                    final idx = entry.key;
                    final opcoes = entry.value;
                    final escolhida = state
                        .personagem
                        .classes[0]
                        .periciasExclusivasEscolhidas['grupo_$idx'];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: GridView.builder(
                        padding: EdgeInsets.zero,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: gridDelegate,
                        itemCount: opcoes.length,
                        itemBuilder: (context, opIdx) {
                          final sigla = opcoes[opIdx];
                          final per = BancoDePericias.getByKey(sigla);
                          final sel = escolhida == sigla;
                          return _PericiaCard(
                            pericia: per,
                            isSelected: sel,
                            activeColor: Colors.red.shade700,
                            onTap: () => context
                                .read<PersonagemCubit>()
                                .selecionarPericiaExclusiva(idx, sigla),
                          );
                        },
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),

        // --- 2. ESCOLHAS DA CLASSE ---
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Divider(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      "Escolhas da Classe",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    Text(
                      "${state.selecoesPericiaClasse.length} / ${classeDef.qtdPericiasEscolha}",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color:
                            state.selecoesPericiaClasse.length ==
                                classeDef.qtdPericiasEscolha
                            ? Colors.green
                            : const Color.fromARGB(255, 255, 230, 0),
                      ),
                    ),
                  ],
                ),
                const Text(
                  "Escolha entre as opções fornecidas pela sua classe:",
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverGrid(
            gridDelegate: gridDelegate,
            delegate: SliverChildBuilderDelegate((context, index) {
              final pericia = periciasOpcoes[index];
              final key = pericia.key;
              final isSelected = state.selecoesPericiaClasse.contains(key);
              final jaTreinadaAntes =
                  state.personagem.periciasTreinadas.any(
                    (p) => p.toUpperCase() == key.toUpperCase(),
                  ) ||
                  state.personagem.classes[0].periciasExclusivasEscolhidas.values
                      .any((p) => p.toUpperCase() == key.toUpperCase());
              final isBlocked =
                  state.selecoesPericiaInteligencia.contains(key) ||
                  (!isSelected && jaTreinadaAntes);

              return _PericiaCard(
                pericia: pericia,
                isSelected: isSelected,
                isBlocked: isBlocked,
                activeColor: const Color.fromARGB(255, 255, 251, 0),
                onTap: isBlocked
                    ? null
                    : () => context.read<PersonagemCubit>().togglePericiaClasse(
                        key,
                      ),
              );
            }, childCount: periciasOpcoes.length),
          ),
        ),

        // --- 3. ESCOLHAS DE INTELIGÊNCIA ---
        if (limiteInteligencia > 0) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Divider(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        "Perícias Extras (Inteligência)",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                      Text(
                        "${state.selecoesPericiaInteligencia.length} / $limiteInteligencia",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color:
                              state.selecoesPericiaInteligencia.length ==
                                  limiteInteligencia
                              ? Colors.green
                              : const Color.fromARGB(255, 255, 230, 0),
                        ),
                      ),
                    ],
                  ),
                  const Text(
                    "Graças a sua Inteligência, escolha perícias adicionais livres:",
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            sliver: SliverGrid(
              gridDelegate: gridDelegate,
              delegate: SliverChildBuilderDelegate((context, index) {
                final pericia = periciasExtrasDisponiveis[index];
                final key = pericia.key;
                final isSelected = state.selecoesPericiaInteligencia.contains(
                  key,
                );
                final jaTreinadaAntes =
                    state.personagem.periciasTreinadas.any(
                      (p) => p.toUpperCase() == key.toUpperCase(),
                    ) ||
                    state.personagem.classes[0].periciasExclusivasEscolhidas
                        .values
                        .any((p) => p.toUpperCase() == key.toUpperCase());
                final isBlocked =
                    state.selecoesPericiaClasse.contains(key) ||
                    (!isSelected && jaTreinadaAntes);

                return _PericiaCard(
                  pericia: pericia,
                  isSelected: isSelected,
                  isBlocked: isBlocked,
                  activeColor: const Color.fromARGB(255, 255, 255, 0),
                  onTap: isBlocked
                      ? null
                      : () => context
                            .read<PersonagemCubit>()
                            .togglePericiaInteligencia(key),
                );
              }, childCount: periciasExtrasDisponiveis.length),
            ),
          ),
        ] else ...[
          const SliverToBoxAdapter(child: SizedBox(height: 32)),
        ],
      ],
    );
  }

  Pericia? _safeGetPericia(String key) {
    try {
      return BancoDePericias.getByKey(key);
    } catch (e) {
      return null;
    }
  }
}

// --- NOVO WIDGET: O Card da Perícia ---
class _PericiaCard extends StatelessWidget {
  final Pericia pericia;
  final bool isSelected;
  final bool isBlocked;
  final bool isFixed;
  final Color activeColor;
  final VoidCallback? onTap;

  const _PericiaCard({
    required this.pericia,
    this.isSelected = false,
    this.isBlocked = false,
    this.isFixed = false,
    required this.activeColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // Define o fundo do card com base no estado
    final bgColor = isFixed
        ? activeColor.withValues(alpha: 0.05)
        : isSelected
        ? activeColor.withValues(alpha: 0.1)
        : isBlocked
        ? Colors.grey[200]
        : Colors.white;

    final borderColor = (isFixed || isSelected)
        ? activeColor
        : Colors.grey[300]!;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: bgColor,
          border: Border.all(
            color: borderColor,
            width: isSelected || isFixed ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Linha do Título e Ícone
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    pericia.label,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: isBlocked ? Colors.grey : Colors.black,
                      decoration: isBlocked ? TextDecoration.lineThrough : null,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (isFixed)
                  Icon(Icons.lock, size: 16, color: activeColor)
                else if (isSelected)
                  Icon(Icons.check_circle, size: 18, color: activeColor),
              ],
            ),

            const SizedBox(height: 6),

            // Badge do Atributo Chave (ex: INT, DES)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: isBlocked ? Colors.grey[300] : Colors.grey[800],
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                pericia.atributoChave,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),

            const SizedBox(height: 8),

            // Descrição (Limitada a 3 linhas para o card não esticar muito)
            Expanded(
              child: Text(
                pericia.descricao,
                style: TextStyle(
                  fontSize: 11,
                  color: isBlocked ? Colors.grey : Colors.black87,
                  height: 1.2,
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
