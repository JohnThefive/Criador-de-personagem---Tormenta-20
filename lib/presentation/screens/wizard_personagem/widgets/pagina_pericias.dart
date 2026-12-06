import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../domain/entities/personagem/pericias.dart';
import '../../../../domain/services/data_services/call_pericias.dart';
import '../../../controllers/ficha_controller/personagem_cubit.dart';
import '../../../widgets/app_safe_scaffold.dart';

const List<({String sigla, String nome, Color cor})> _ordemAtributosPericia = [
  (sigla: 'FOR', nome: 'Força', cor: Color(0xFFB91C1C)),
  (sigla: 'DES', nome: 'Destreza', cor: Color(0xFF047857)),
  (sigla: 'CON', nome: 'Constituição', cor: Color(0xFFB45309)),
  (sigla: 'INT', nome: 'Inteligência', cor: Color(0xFF1D4ED8)),
  (sigla: 'SAB', nome: 'Sabedoria', cor: Color(0xFF6D28D9)),
  (sigla: 'CAR', nome: 'Carisma', cor: Color(0xFFBE185D)),
];

class PaginaSelecaoPericias extends StatelessWidget {
  final PersonagemState state;

  const PaginaSelecaoPericias({super.key, required this.state});

  static const _gridDelegate = SliverGridDelegateWithMaxCrossAxisExtent(
    maxCrossAxisExtent: 230,
    mainAxisExtent: 56,
    crossAxisSpacing: 8,
    mainAxisSpacing: 8,
  );

  @override
  Widget build(BuildContext context) {
    if (state.personagem.classes.isEmpty) {
      return const Center(child: Text("Escolha uma classe primeiro"));
    }

    final classeAtual = state.personagem.classes[0];
    final classeDef = classeAtual.classeDefinicao;

    final modInt = state.personagem.getValorFinal('INT');
    final limiteInteligencia = modInt > 0 ? modInt : 0;

    final fixasUpper = classeDef.periciasFixas
        .map((e) => e.toUpperCase())
        .toSet();
    final exclusivasUpper = classeAtual.periciasExclusivasEscolhidas.values
        .map((e) => e.toUpperCase())
        .toSet();
    final treinadasPreviasUpper = state.personagem.periciasTreinadas
        .map((e) => e.toUpperCase())
        .toSet();

    final periciasFixas = classeDef.periciasFixas
        .map(_safeGetPericia)
        .whereType<Pericia>()
        .toList();

    // Perícias já treinadas em etapas anteriores (Raça, Linhagem Feérica, Origem, Divindade)
    final periciasPreviasExtras = state.personagem.periciasTreinadas
        .where((k) => !fixasUpper.contains(k.toUpperCase()))
        .map(_safeGetPericia)
        .whereType<Pericia>()
        .toList();

    final periciasOpcoes = classeDef.periciasOpcoes
        .map(_safeGetPericia)
        .whereType<Pericia>()
        .toList();

    final periciasExtrasDisponiveis = BancoDePericias.todas
        .where((p) => !fixasUpper.contains(p.key.toUpperCase()))
        .toList();

    final classeCompleta =
        state.selecoesPericiaClasse.length == classeDef.qtdPericiasEscolha;
    final intCompleta =
        state.selecoesPericiaInteligencia.length == limiteInteligencia;

    return CustomScrollView(
      slivers: [
        if (classeDef.idClasse.toLowerCase() == 'ladino')
          SliverToBoxAdapter(
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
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
            padding: EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Perícias Fixas da Classe",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: Color(0xFF111827),
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  "Treinadas automaticamente. Toque no ⓘ em qualquer perícia para ver detalhes.",
                  style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverGrid(
            gridDelegate: _gridDelegate,
            delegate: SliverChildBuilderDelegate((context, index) {
              final pericia = periciasFixas[index];
              return _PericiaCard(
                pericia: pericia,
                isFixed: true,
                isSelected: true,
                activeColor: const Color(0xFF15803D),
                onInfoTap: () => _mostrarDetalhePericia(context, pericia),
              );
            }, childCount: periciasFixas.length),
          ),
        ),

        // Perícias já treinadas de Raça / Linhagem / Origem / Divindade
        if (periciasPreviasExtras.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFBBF7D0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.verified_rounded,
                          size: 16,
                          color: Color(0xFF15803D),
                        ),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Já treinadas (Raça / Linhagem / Origem / Divindade)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF166534),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: periciasPreviasExtras
                          .map(
                            (p) => ActionChip(
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              backgroundColor: Colors.white,
                              side: const BorderSide(color: Color(0xFF86EFAC)),
                              avatar: const Icon(
                                Icons.check_circle,
                                size: 15,
                                color: Color(0xFF15803D),
                              ),
                              label: Text(
                                '${p.label} (${p.atributoChave})',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF14532D),
                                ),
                              ),
                              onPressed: () =>
                                  _mostrarDetalhePericia(context, p),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ),
              ),
            ),
          ),

        // Escolha obrigatória exclusiva da classe (ex.: Luta ou Pontaria)
        if (classeDef.periciasEscolhaExclusiva.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Escolha Obrigatória da Classe',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15.5,
                      color: Color(0xFF111827),
                    ),
                  ),
                  const SizedBox(height: 6),
                  ...classeDef.periciasEscolhaExclusiva.asMap().entries.map((
                    entry,
                  ) {
                    final idx = entry.key;
                    final opcoes = entry.value;
                    final escolhida =
                        classeAtual.periciasExclusivasEscolhidas['grupo_$idx'];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: GridView.builder(
                        padding: EdgeInsets.zero,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: _gridDelegate,
                        itemCount: opcoes.length,
                        itemBuilder: (context, opIdx) {
                          final sigla = opcoes[opIdx];
                          final per = BancoDePericias.getByKey(sigla);
                          final sel = escolhida == sigla;
                          return _PericiaCard(
                            pericia: per,
                            isSelected: sel,
                            activeColor: const Color(0xFFB71C1C),
                            onTap: () => context
                                .read<PersonagemCubit>()
                                .selecionarPericiaExclusiva(idx, sigla),
                            onInfoTap: () =>
                                _mostrarDetalhePericia(context, per),
                          );
                        },
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),

        // --- 2. ESCOLHAS DA CLASSE (AGRUPADAS POR ATRIBUTO) ---
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Divider(height: 16),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        "Escolhas da Classe",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16.5,
                          color: Color(0xFF111827),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _ContadorPill(
                      atual: state.selecoesPericiaClasse.length,
                      meta: classeDef.qtdPericiasEscolha,
                      completo: classeCompleta,
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                const Text(
                  "Opções da sua classe separadas por atributo-chave:",
                  style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
              ],
            ),
          ),
        ),
        ..._buildSliversPorAtributo(
          context: context,
          pericias: periciasOpcoes,
          activeColor: const Color(0xFFB71C1C),
          isSelectedFn: (key) => state.selecoesPericiaClasse.contains(key),
          isAlreadyTrainedFn: (key) {
            final up = key.toUpperCase();
            return (!state.selecoesPericiaClasse.contains(key) &&
                    (treinadasPreviasUpper.contains(up) ||
                        exclusivasUpper.contains(up))) ||
                state.selecoesPericiaInteligencia.contains(key);
          },
          onToggle: (key) =>
              context.read<PersonagemCubit>().togglePericiaClasse(key),
        ),

        // --- 3. ESCOLHAS DE INTELIGÊNCIA (AGRUPADAS POR ATRIBUTO) ---
        if (limiteInteligencia > 0) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Divider(height: 16),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          "Perícias Extras (Inteligência)",
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16.5,
                            color: Color(0xFF111827),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _ContadorPill(
                        atual: state.selecoesPericiaInteligencia.length,
                        meta: limiteInteligencia,
                        completo: intCompleta,
                        corPendente: const Color(0xFF1D4ED8),
                        corFundoPendente: const Color(0xFFEFF6FF),
                        corBordaPendente: const Color(0xFF93C5FD),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    "Bônus do modificador de INT — qualquer perícia livre separada por atributo:",
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                ],
              ),
            ),
          ),
          ..._buildSliversPorAtributo(
            context: context,
            pericias: periciasExtrasDisponiveis,
            activeColor: const Color(0xFF1D4ED8),
            isSelectedFn: (key) =>
                state.selecoesPericiaInteligencia.contains(key),
            isAlreadyTrainedFn: (key) {
              final up = key.toUpperCase();
              return (!state.selecoesPericiaInteligencia.contains(key) &&
                      (treinadasPreviasUpper.contains(up) ||
                          exclusivasUpper.contains(up))) ||
                  state.selecoesPericiaClasse.contains(key);
            },
            onToggle: (key) =>
                context.read<PersonagemCubit>().togglePericiaInteligencia(key),
          ),
        ],

        const SliverToBoxAdapter(child: SizedBox(height: 28)),
      ],
    );
  }

  List<Widget> _buildSliversPorAtributo({
    required BuildContext context,
    required List<Pericia> pericias,
    required Color activeColor,
    required bool Function(String key) isSelectedFn,
    required bool Function(String key) isAlreadyTrainedFn,
    required void Function(String key) onToggle,
  }) {
    final slivers = <Widget>[];
    final porAtributo = <String, List<Pericia>>{};
    for (final p in pericias) {
      final attr = p.atributoChave.toUpperCase();
      porAtributo.putIfAbsent(attr, () => []).add(p);
    }

    for (final grupo in _ordemAtributosPericia) {
      final lista = porAtributo[grupo.sigla];
      if (lista == null || lista.isEmpty) continue;

      slivers.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: grupo.cor,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    grupo.sigla,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    grupo.nome,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: grupo.cor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      slivers.add(
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverGrid(
            gridDelegate: _gridDelegate,
            delegate: SliverChildBuilderDelegate((context, index) {
              final pericia = lista[index];
              final key = pericia.key;
              final isSelected = isSelectedFn(key);
              final isAlreadyTrained = isAlreadyTrainedFn(key);
              return _PericiaCard(
                pericia: pericia,
                isSelected: isSelected,
                isBlocked: isAlreadyTrained,
                activeColor: activeColor,
                onTap: isAlreadyTrained ? null : () => onToggle(key),
                onInfoTap: () => _mostrarDetalhePericia(context, pericia),
              );
            }, childCount: lista.length),
          ),
        ),
      );
    }

    return slivers;
  }

  Pericia? _safeGetPericia(String key) {
    try {
      final p = BancoDePericias.getByKey(key);
      return p.key == 'UNKNOWN' ? null : p;
    } catch (_) {
      return null;
    }
  }
}

void _mostrarDetalhePericia(BuildContext context, Pericia pericia) {
  final attrInfo = _ordemAtributosPericia
      .where((a) => a.sigla == pericia.atributoChave.toUpperCase())
      .firstOrNull;
  final corAttr = attrInfo?.cor ?? const Color(0xFF334155);

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => AppBottomSheetContainer(
      scrollable: true,
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  pericia.label,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF111827),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: corAttr,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  attrInfo != null
                      ? '${attrInfo.sigla} • ${attrInfo.nome}'
                      : pericia.atributoChave,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (pericia.somenteTreinada)
                _tagPericia(
                  'Somente treinada',
                  const Color(0xFFFEF3C7),
                  const Color(0xFF92400E),
                ),
              if (pericia.penalidadeArmadura)
                _tagPericia(
                  'Penalidade de armadura',
                  const Color(0xFFFEE2E2),
                  const Color(0xFF991B1B),
                ),
              if (pericia.exigeFerramenta)
                _tagPericia(
                  'Exige ferramentas',
                  const Color(0xFFE0E7FF),
                  const Color(0xFF3730A3),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            pericia.descricao,
            style: const TextStyle(
              fontSize: 14,
              height: 1.45,
              color: Color(0xFF1F2937),
            ),
          ),
          if (pericia.acoesExecutadas.trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              'Usos comuns:',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: Color(0xFF374151),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              pericia.acoesExecutadas,
              style: TextStyle(
                fontSize: 13,
                color: Colors.grey.shade700,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

Widget _tagPericia(String texto, Color bg, Color fg) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      texto,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg),
    ),
  );
}

class _ContadorPill extends StatelessWidget {
  final int atual;
  final int meta;
  final bool completo;
  final Color corPendente;
  final Color corFundoPendente;
  final Color corBordaPendente;

  const _ContadorPill({
    required this.atual,
    required this.meta,
    required this.completo,
    this.corPendente = const Color(0xFF991B1B),
    this.corFundoPendente = const Color(0xFFFEF2F2),
    this.corBordaPendente = const Color(0xFFFCA5A5),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: completo ? const Color(0xFFDCFCE7) : corFundoPendente,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: completo ? const Color(0xFF86EFAC) : corBordaPendente,
        ),
      ),
      child: Text(
        '$atual / $meta',
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w900,
          color: completo ? const Color(0xFF166534) : corPendente,
        ),
      ),
    );
  }
}

class _PericiaCard extends StatelessWidget {
  final Pericia pericia;
  final bool isSelected;
  final bool isBlocked;
  final bool isFixed;
  final Color activeColor;
  final VoidCallback? onTap;
  final VoidCallback onInfoTap;

  const _PericiaCard({
    required this.pericia,
    this.isSelected = false,
    this.isBlocked = false,
    this.isFixed = false,
    required this.activeColor,
    this.onTap,
    required this.onInfoTap,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = isFixed
        ? const Color(0xFFF0FDF4)
        : isSelected
        ? activeColor.withValues(alpha: 0.1)
        : isBlocked
        ? const Color(0xFFF1F5F9)
        : Colors.white;

    final borderColor = isFixed
        ? const Color(0xFF86EFAC)
        : isSelected
        ? activeColor
        : const Color(0xFFCBD5E1);

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 4, 2, 4),
          decoration: BoxDecoration(
            border: Border.all(
              color: borderColor,
              width: (isSelected || isFixed) ? 1.6 : 1,
            ),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Icon(
                isFixed
                    ? Icons.lock_rounded
                    : isSelected
                    ? Icons.check_circle_rounded
                    : isBlocked
                    ? Icons.check_circle_outline_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 18,
                color: isFixed
                    ? const Color(0xFF15803D)
                    : isSelected
                    ? activeColor
                    : isBlocked
                    ? const Color(0xFF15803D)
                    : const Color(0xFF94A3B8),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pericia.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: isBlocked
                            ? const Color(0xFF475569)
                            : const Color(0xFF0F172A),
                      ),
                    ),
                    if (isBlocked)
                      const Text(
                        'Já treinada',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF15803D),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                key: Key('btn_info_pericia_${pericia.key}'),
                tooltip: 'Detalhes de ${pericia.label}',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                icon: Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: Colors.blueGrey.shade500,
                ),
                onPressed: onInfoTap,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
