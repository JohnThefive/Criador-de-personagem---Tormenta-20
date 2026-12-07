import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../domain/entities/personagem/pericias.dart';
import '../../../../domain/entities/personagem/poder.dart';
import '../../../../domain/entities/personagem/raca.dart';
import '../../../controllers/ficha_controller/personagem_cubit.dart';
import '../../../../domain/services/data_services/call_magias.dart';
import '../../../../domain/services/data_services/call_pericias.dart';
import '../../../../domain/services/data_services/call_poderes.dart';
import '../../../../domain/services/data_services/call_racas.dart';
import '../../../widgets/app_safe_scaffold.dart';
import '../../../widgets/rpg_icon.dart';
import '../../../widgets/seletor_mestre_detalhe_responsivo.dart';
import 'pagina_selecao_magias.dart';

class PaginaSelecaoRaca extends StatefulWidget {
  final PersonagemState state;

  const PaginaSelecaoRaca({super.key, required this.state});

  @override
  State<PaginaSelecaoRaca> createState() => _PaginaSelecaoRacaState();
}

class _PaginaSelecaoRacaState extends State<PaginaSelecaoRaca> {
  String _resumoAtributosRaca(Raca raca) {
    final partes = <String>[];
    if (raca.ehFlexivel) {
      partes.add('+1 em 3 atributos à escolha');
    }
    for (final e in raca.modificadores.entries) {
      if (e.value == 0) continue;
      partes.add('${e.value > 0 ? "+${e.value}" : "${e.value}"} ${e.key}');
    }
    return partes.isEmpty ? 'Versátil' : partes.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final racaSelecionada = widget.state.personagem.raca;

    return SeletorMestreDetalheResponsivo(
      temSelecaoInicial: racaSelecionada != null,
      labelVoltarLista: 'Todas as Raças',
      resumoSelecionado: racaSelecionada?.nome,
      corListaWide: Colors.red[600]!,
      corAlcaWide: Colors.red[800]!,
      listaBuilder: (context, {required modoCompacto, required onItemSelecionado}) {
        return Column(
          children: [
            if (!modoCompacto) ...[
              const Padding(
                padding: EdgeInsets.all(10),
                child: Text(
                  'Raças',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              const Divider(color: Colors.white54, height: 1),
            ],
            Expanded(
              child: ListView.builder(
                padding: appListPaddingWithBottomInset(
                  context,
                  EdgeInsets.symmetric(
                    horizontal: modoCompacto ? 12 : 8,
                    vertical: modoCompacto ? 10 : 4,
                  ),
                ),
                itemCount: BancoDeRacas.todas.length,
                itemBuilder: (context, index) {
                  final raca = BancoDeRacas.todas[index];
                  final isSelected = racaSelecionada?.nome == raca.nome;

                  void selecionar() {
                    final cubit = this.context.read<PersonagemCubit>();
                    final mesmaRaca =
                        racaSelecionada?.id.toLowerCase() ==
                        raca.id.toLowerCase();
                    cubit.selecionarRaca(raca);
                    onItemSelecionado();
                    if (raca.ehFlexivel &&
                        (!mesmaRaca ||
                            cubit.state.atributosVariaveisRaca.length < 3)) {
                      _mostrarSeletorDeAtributos(this.context, raca);
                    }
                  }

                  if (modoCompacto) {
                    return Card(
                      elevation: isSelected ? 2 : 0.5,
                      margin: const EdgeInsets.only(bottom: 8),
                      color: isSelected ? Colors.red[50] : Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: isSelected
                              ? Colors.red[700]!
                              : Colors.grey.shade300,
                          width: isSelected ? 1.8 : 1,
                        ),
                      ),
                      child: InkWell(
                        onTap: selecionar,
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor: isSelected
                                    ? Colors.brown.shade900
                                    : Colors.red.shade700,
                                child: RpgIcon(
                                  iconName: raca.icone,
                                  size: 18,
                                  color: isSelected
                                      ? Colors.amber
                                      : Colors.white,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      raca.nome,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                        color: isSelected
                                            ? Colors.red[900]
                                            : Colors.black87,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _resumoAtributosRaca(raca),
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey[700],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (isSelected)
                                Icon(
                                  Icons.check_circle,
                                  color: Colors.red[700],
                                  size: 20,
                                )
                              else
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: Colors.grey[500],
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }

                  return GestureDetector(
                    onTap: selecionar,
                    child: Container(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                      padding: const EdgeInsets.symmetric(
                        vertical: 8,
                        horizontal: 6,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? Colors.grey[400]
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 12,
                            backgroundColor: isSelected
                                ? Colors.brown.shade900
                                : Colors.red.shade900,
                            child: RpgIcon(
                              iconName: raca.icone,
                              size: 14,
                              color: isSelected ? Colors.amber : Colors.white,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              raca.nome,
                              style: TextStyle(
                                color: isSelected ? Colors.black : Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
      detalheBuilder: (context, {required modoCompacto, required onVoltarLista}) {
        return Container(
          color: Colors.white,
          child: racaSelecionada == null
              ? const Center(child: Text("Selecione uma raça na lista."))
              : ListView(
                  padding: appListPaddingWithBottomInset(
                    context,
                    const EdgeInsets.all(16),
                  ),
                  children: [
                            // Ícone da Raça
                            Center(
                              child: Container(
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  color: Colors.red[50],
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.red.shade200,
                                    width: 2,
                                  ),
                                ),
                                child: RpgIcon(
                                  iconName: racaSelecionada.icone,
                                  size: 64,
                                  color: Colors.red[800],
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),

                            // História / Lore
                            Text(
                              racaSelecionada.descricaoRaca,
                              style: const TextStyle(
                                fontSize: 14,
                                color: Colors.black87,
                                height: 1.3,
                              ),
                              textAlign: TextAlign.justify,
                            ),
                            const SizedBox(height: 16),
                            const Divider(),

                            // Modificadores de Atributo da Raça
                            const Text(
                              "Modificadores de Atributo",
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (racaSelecionada.modificadores.isNotEmpty ||
                                racaSelecionada.ehFlexivel)
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  ...racaSelecionada.modificadores.entries.map(
                                    (e) => Chip(
                                      label: Text(
                                        "${e.key} ${e.value > 0 ? '+' : ''}${e.value}",
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      backgroundColor: e.value > 0
                                          ? Colors.green[100]
                                          : Colors.red[100],
                                    ),
                                  ),
                                  if (racaSelecionada.ehFlexivel) ...[
                                    ...widget.state.atributosVariaveisRaca.map(
                                      (sigla) => Chip(
                                        label: Text(
                                          "$sigla +1",
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        backgroundColor: Colors.green[100],
                                      ),
                                    ),
                                    ActionChip(
                                      key: const Key(
                                        'btn_escolher_atributos_raca',
                                      ),
                                      onPressed: () =>
                                          _mostrarSeletorDeAtributos(
                                            this.context,
                                            racaSelecionada,
                                          ),
                                      label: Text(
                                        widget
                                                    .state
                                                    .atributosVariaveisRaca
                                                    .length ==
                                                3
                                            ? "Alterar atributos (+1)"
                                            : "Escolher +1 em 3 atributos (${widget.state.atributosVariaveisRaca.length}/3)",
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      backgroundColor:
                                          widget
                                                  .state
                                                  .atributosVariaveisRaca
                                                  .length ==
                                              3
                                          ? Colors.blue[50]
                                          : Colors.blue[100],
                                      avatar: const Icon(
                                        Icons.touch_app,
                                        size: 16,
                                      ),
                                    ),
                                  ],
                                ],
                              ),

                            if (racaSelecionada.id.toLowerCase() ==
                                'lefou') ...[
                              const SizedBox(height: 16),
                              _buildCardDeformidadeLefou(context),
                            ] else if (const {
                              'humano',
                              'osteon',
                              'golem',
                              'kliren',
                              'qareen',
                              'silfide',
                              'sereia_tritao',
                            }.contains(racaSelecionada.id.toLowerCase())) ...[
                              const SizedBox(height: 16),
                              _buildCardEscolhasRaciais(
                                context,
                                racaSelecionada,
                              ),
                            ],

                            const SizedBox(height: 16),

                            // Sanfona (ExpansionTile) das Habilidades da Raça
                            if (racaSelecionada.habilidadesRaca.isNotEmpty)
                              ExpansionTile(
                                title: const Text(
                                  "Habilidades da Raça",
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                                subtitle: const Text(
                                  "Características únicas da sua espécie",
                                ),
                                iconColor: Colors.red[900],
                                collapsedIconColor: Colors.grey,
                                initiallyExpanded:
                                    true, // Já começa aberto para o usuário ver
                                children: racaSelecionada
                                    .habilidadesRaca
                                    .entries
                                    .map((entry) {
                                      return ListTile(
                                        title: Text(
                                          entry.key,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                          ),
                                        ),
                                        subtitle: Text(
                                          entry.value,
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 16,
                                              vertical: 4,
                                            ),
                                      );
                                    })
                                    .toList(),
                              ),
                          ],
                        ),
        );
      },
    );
  }

  Widget _buildCardEscolhasRaciais(BuildContext context, Raca raca) {
    final id = raca.id.toLowerCase();
    final hooks = widget.state.personagem.escolhasHooks;

    final String titulo;
    final String resumo;
    final List<String> chips = [];

    switch (id) {
      case 'humano':
        titulo = 'Versátil (Humano)';
        resumo =
            'Escolha 1 perícia + 1 Poder Geral (ou 2 perícias treinadas).';
        final p1 = hooks['versatil_pericia_1']?.toString();
        final p2 = hooks['versatil_pericia_2']?.toString();
        final pod = hooks['versatil_poder']?.toString();
        if (p1 != null && p1.isNotEmpty) {
          chips.add('Perícia: ${BancoDePericias.getByKey(p1).label}');
        }
        if (p2 != null && p2.isNotEmpty) {
          chips.add('Perícia: ${BancoDePericias.getByKey(p2).label}');
        }
        if (pod != null && pod.isNotEmpty) {
          final nome = BancoDePoderesGerais.getByKey(pod)?.nome ?? pod;
          chips.add('Poder Geral: $nome');
        }
      case 'osteon':
        titulo = 'Memória Póstuma (Osteon)';
        resumo =
            'Escolha 1 perícia treinada, 1 Poder Geral ou 1 habilidade racial humanoide.';
        final per = hooks['memoria_postuma_pericia']?.toString();
        final pod = hooks['memoria_postuma_poder']?.toString();
        final hab = hooks['memoria_postuma_habilidade']?.toString();
        if (per != null && per.isNotEmpty) {
          chips.add('Perícia: ${BancoDePericias.getByKey(per).label}');
        }
        if (pod != null && pod.isNotEmpty) {
          final nome = BancoDePoderesGerais.getByKey(pod)?.nome ?? pod;
          chips.add('Poder Geral: $nome');
        }
        if (hab != null && hab.isNotEmpty) {
          chips.add('Habilidade Racial: $hab');
        }
      case 'golem':
        titulo = 'Propósito de Criação & Fonte Elemental (Golem)';
        resumo =
            'Golems não possuem Origem: escolha 1 Poder Geral e sua Fonte Elemental.';
        final elem = hooks['golem_fonte_elemental']?.toString();
        final pod = hooks['golem_proposito_poder']?.toString();
        if (elem != null && elem.isNotEmpty) chips.add('Fonte: $elem');
        if (pod != null && pod.isNotEmpty) {
          final nome = BancoDePoderesGerais.getByKey(pod)?.nome ?? pod;
          chips.add('Poder Geral: $nome');
        }
      case 'kliren':
        titulo = 'Híbrido & Vanguardista (Kliren)';
        resumo =
            'Escolha 1 perícia treinada extra (Híbrido) e o Ofício de +2 (Vanguardista).';
        final per = hooks['hibrido_pericia']?.toString();
        final ofi = hooks['kliren_vanguardista_oficio']?.toString();
        if (per != null && per.isNotEmpty) {
          chips.add('Perícia: ${BancoDePericias.getByKey(per).label}');
        }
        chips.add(
          'Vanguardista: +2 ${ofi != null && ofi.isNotEmpty ? BancoDePericias.getByKey(ofi).label : "Ofício"}',
        );
      case 'qareen':
        titulo = 'Resistência Elemental & Tatuagem Mística (Qareen)';
        resumo = 'Escolha seu elemento (RD 10) e 1 magia de 1º círculo.';
        final elem = hooks['qareen_elemento']?.toString();
        final mag = hooks['qareen_tatuagem_magia']?.toString();
        if (elem != null && elem.isNotEmpty) chips.add('RD 10: $elem');
        if (mag != null && mag.isNotEmpty) {
          chips.add('Magia: ${BancoDeMagias.getById(mag).nome}');
        }
      case 'silfide':
        titulo = 'Magia das Fadas (Sílfide)';
        resumo = 'Escolha 2 magias de 1º círculo.';
        final list = (hooks['silfide_magias'] as List?) ?? const [];
        for (final m in list) {
          chips.add('Magia: ${BancoDeMagias.getById(m.toString()).nome}');
        }
      case 'sereia_tritao':
        titulo = 'Canção dos Mares (Sereia/Tritão)';
        resumo = 'Escolha 2 magias de 1º círculo.';
        final list = (hooks['sereia_magias'] as List?) ?? const [];
        for (final m in list) {
          chips.add('Magia: ${BancoDeMagias.getById(m.toString()).nome}');
        }
      default:
        return const SizedBox.shrink();
    }

    return Card(
      color: Colors.amber.shade50,
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.amber.shade400),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.tune_rounded, color: Colors.amber.shade900, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    titulo,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: Colors.amber.shade900,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              resumo,
              style: const TextStyle(fontSize: 12, color: Colors.black87),
            ),
            if (chips.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: chips
                    .map(
                      (c) => Chip(
                        label: Text(
                          c,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        backgroundColor: Colors.white,
                        visualDensity: VisualDensity.compact,
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: Key('btn_configurar_raca_$id'),
                onPressed: () => _mostrarModalEscolhasRaciais(context, raca),
                icon: const Icon(Icons.tune, size: 16),
                label: const Text('Configurar Escolhas Raciais'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.amber.shade900,
                  side: BorderSide(color: Colors.amber.shade700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCardDeformidadeLefou(BuildContext context) {
    final p = widget.state.personagem;
    final pericias = p.periciasDeformidadeLefou;
    final poder = p.poderTormentaDeformidade;
    final totalEscolhido = pericias.length + (poder != null ? 1 : 0);

    return Card(
      color: Colors.red.shade50,
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.red.shade300),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.coronavirus, color: Colors.red.shade900, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "Deformidade (Lefou)",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: Colors.red.shade900,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: totalEscolhido == 2
                        ? Colors.green.shade700
                        : Colors.orange.shade800,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    "$totalEscolhido/2",
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              "Receba +2 em duas perícias (ou +2 em uma perícia e um Poder da Tormenta). Cada bônus conta como um Poder da Tormenta, sem perda de Carisma.",
              style: TextStyle(fontSize: 12, color: Colors.black87),
            ),
            if (pericias.isNotEmpty || poder != null) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  ...pericias.map((k) {
                    final label = BancoDePericias.getByKey(k).label;
                    return Chip(
                      label: Text(
                        "+2 $label",
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      backgroundColor: Colors.white,
                      visualDensity: VisualDensity.compact,
                    );
                  }),
                  if (poder != null)
                    Chip(
                      avatar: Icon(
                        Icons.coronavirus,
                        size: 14,
                        color: Colors.red.shade900,
                      ),
                      label: Text(
                        "Tormenta: ${poder.nome}",
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.red.shade900,
                        ),
                      ),
                      backgroundColor: Colors.red.shade100,
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _mostrarModalDeformidadeLefou(context),
                icon: const Icon(Icons.tune, size: 16),
                label: const Text("Configurar Deformidade"),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red.shade900,
                  side: BorderSide(color: Colors.red.shade700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void _mostrarModalDeformidadeLefou(BuildContext parentContext) {
  final cubit = parentContext.read<PersonagemCubit>();
  showModalBottomSheet(
    context: parentContext,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (context) {
      return BlocBuilder<PersonagemCubit, PersonagemState>(
        bloc: cubit,
        builder: (context, state) {
          final p = state.personagem;
          final periciasEscolhidas = p.periciasDeformidadeLefou;
          final poderTormenta = p.poderTormentaDeformidade;
          final maxPericias = poderTormenta != null ? 1 : 2;
          final todasPericias = BancoDePericias.todas;
          final poderesTormenta = BancoDePoderesGerais.poderesTormenta.where((
            pod,
          ) {
            return pod.poderesTormentaMinimos <= 1 &&
                pod.poderesExigidos.isEmpty &&
                pod.atributosExigidos.isEmpty;
          }).toList();

          final prontoLefou =
              periciasEscolhidas.length >= maxPericias;
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.85,
            maxChildSize: 0.94,
            minChildSize: 0.55,
            builder: (context, scrollController) {
              return Column(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: ListView(
                        controller: scrollController,
                        padding: const EdgeInsets.only(bottom: 16),
                        children: [
                          Row(
                            children: [
                              Icon(Icons.coronavirus, color: Colors.red.shade900),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  "Deformidade do Lefou",
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            "Escolha $maxPericias perícia(s) para receber +2. Você pode trocar 1 bônus de perícia por 1 Poder da Tormenta (sem perda de Carisma).",
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.black54,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            "1. Perícias com +2 (${periciasEscolhidas.length}/$maxPericias)",
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 8),
                          _SeletorPericiaDetalhado(
                            pericias: todasPericias,
                            selecionadasKeys: periciasEscolhidas.toSet(),
                            accentColor: Colors.red.shade900,
                            onToggle: (key) =>
                                cubit.togglePericiaDeformidadeLefou(key),
                          ),
                          const Divider(height: 24),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Expanded(
                                child: Text(
                                  "2. Opcional: Trocar 1 bônus por Poder da Tormenta",
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              if (poderTormenta != null)
                                TextButton(
                                  onPressed: () =>
                                      cubit.selecionarPoderTormentaDeformidade(
                                        null,
                                      ),
                                  child: const Text("Remover poder"),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ...poderesTormenta.map((Poder pod) {
                            final isSelected = poderTormenta?.key == pod.key;
                            return Card(
                              color: isSelected
                                  ? Colors.red.shade50
                                  : Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                                side: BorderSide(
                                  color: isSelected
                                      ? Colors.red.shade700
                                      : Colors.grey.shade300,
                                ),
                              ),
                              child: ListTile(
                                dense: true,
                                title: Text(
                                  pod.nome,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: isSelected
                                        ? Colors.red.shade900
                                        : Colors.black87,
                                  ),
                                ),
                                subtitle: Text(
                                  pod.descricao,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                trailing: Icon(
                                  isSelected
                                      ? Icons.check_circle
                                      : Icons.radio_button_unchecked,
                                  color: isSelected
                                      ? Colors.red.shade900
                                      : Colors.grey,
                                ),
                                onTap: () =>
                                    cubit.selecionarPoderTormentaDeformidade(
                                      isSelected ? null : pod,
                                    ),
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  ),
                  if (prontoLefou)
                    SafeArea(
                      top: false,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border(
                            top: BorderSide(color: Colors.grey.shade300),
                          ),
                        ),
                        child: FilledButton.icon(
                          key: const Key('btn_confirmar_deformidade_lefou'),
                          onPressed: () => Navigator.pop(context),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF15803D),
                            minimumSize: const Size(double.infinity, 48),
                          ),
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text(
                            "SELECIONAR E CONTINUAR",
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          );
        },
      );
    },
  );
}

// Funções relacionadas a atributos
void _mostrarSeletorDeAtributos(BuildContext parentContext, Raca raca) {
  final cubit = parentContext.read<PersonagemCubit>();
  showModalBottomSheet(
    context: parentContext,
    isScrollControlled: true,
    isDismissible: true,
    enableDrag: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (context) {
      return BlocBuilder<PersonagemCubit, PersonagemState>(
        bloc: cubit,
        builder: (context, state) {
          final selecoes = state.atributosVariaveisRaca;
          final faltam = 3 - selecoes.length;

          //Tela de seleção de atributos
          return AppBottomSheetContainer(
            scrollable: true,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "Bônus de ${raca.nome}",
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 8),

                Text(
                  faltam > 0
                      ? "Escolha mais $faltam ${faltam == 1 ? 'atributo' : 'atributos'} (+1)"
                      : "Seleção Completa!",
                  style: TextStyle(
                    color: faltam > 0 ? Colors.red[700] : Colors.green[700],
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 20),

                // GRID DE BOTÕES (CHIPS)
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: state.personagem.atributos.keys.map((sigla) {
                    final estaSelecionado = selecoes.contains(sigla);
                    // Verifica se a raça proíbe este atributo (Ex: Lefou proíbe Carisma)
                    final estaBloqueado = raca.atributosBloqueados.contains(
                      sigla,
                    );

                    return FilterChip(
                      label: Text(sigla),
                      selected: estaSelecionado,
                      // Se bloqueado, onSelected é null (desabilita o botão)
                      onSelected: estaBloqueado
                          ? null
                          : (bool selected) {
                              cubit.toggleAtributoRacial(sigla);
                            },
                      selectedColor: Colors.green[200],
                      checkmarkColor: Colors.green[900],
                      // Visual de "Bloqueado/Proibido"
                      labelStyle: TextStyle(
                        color: estaBloqueado ? Colors.grey : Colors.black,
                        decoration: estaBloqueado
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                      backgroundColor: estaBloqueado ? Colors.grey[200] : null,
                    );
                  }).toList(),
                ),

                const SizedBox(height: 24),

                // Botão de confirmar escolha
                ElevatedButton(
                  onPressed: faltam == 0
                      ? () =>
                            Navigator.pop(context) // Fecha o modal se acabou
                      : null, // Botão cinza se ainda faltam escolhas
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 50),
                    backgroundColor: Colors.red[900],
                  ),
                  child: const Text(
                    "CONFIRMAR BÔNUS",
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

void _mostrarModalEscolhasRaciais(BuildContext parentContext, Raca raca) {
  final id = raca.id.toLowerCase();
  final cubit = parentContext.read<PersonagemCubit>();
  showModalBottomSheet(
    context: parentContext,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (context) {
      return BlocBuilder<PersonagemCubit, PersonagemState>(
        bloc: cubit,
        builder: (context, state) {
          final hooks = state.personagem.escolhasHooks;
          final todasPericias = BancoDePericias.todas;
          final todosPoderesGerais = BancoDePoderesGerais.todos;
          final magias1 = BancoDeMagias.todas
              .where((m) => m.circulo == 1)
              .toList();

          bool escolhasConcluidas() {
            if (id == 'humano') {
              final p1 = hooks['versatil_pericia_1']?.toString() ?? '';
              final p2 = hooks['versatil_pericia_2']?.toString() ?? '';
              final pod = hooks['versatil_poder']?.toString() ?? '';
              return p1.isNotEmpty && (p2.isNotEmpty || pod.isNotEmpty);
            }
            if (id == 'osteon') {
              return (hooks['memoria_postuma_pericia']?.toString().isNotEmpty ??
                      false) ||
                  (hooks['memoria_postuma_poder']?.toString().isNotEmpty ??
                      false) ||
                  (hooks['memoria_postuma_habilidade']?.toString().isNotEmpty ??
                      false);
            }
            if (id == 'kliren') {
              return hooks['hibrido_pericia']?.toString().isNotEmpty ?? false;
            }
            return true;
          }

          final prontoEscolhas = escolhasConcluidas();

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.85,
            maxChildSize: 0.94,
            minChildSize: 0.55,
            builder: (context, scrollController) {
              return Column(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: ListView(
                        controller: scrollController,
                        padding: const EdgeInsets.only(bottom: 16),
                        children: [
                          Text(
                            'Escolhas Raciais — ${raca.nome}',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (id == 'humano') ...[
                            const Text(
                              '1. Perícia Obrigatória (Versátil)',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 8),
                            _SeletorPericiaDetalhado(
                              pericias: todasPericias,
                              selecionadasKeys:
                                  hooks['versatil_pericia_1'] != null
                                      ? {hooks['versatil_pericia_1'].toString()}
                                      : const {},
                              accentColor: const Color(0xFFB71C1C),
                              onToggle: (key) {
                                final sel = hooks['versatil_pericia_1'] == key;
                                if (!sel &&
                                    hooks['versatil_pericia_2'] == key) {
                                  cubit.atualizarEscolhaHook(
                                    'versatil_pericia_2',
                                    null,
                                  );
                                }
                                cubit.atualizarEscolhaHook(
                                  'versatil_pericia_1',
                                  sel ? null : key,
                                );
                              },
                            ),
                            const Divider(height: 24),
                            const Text(
                              '2. Escolha 2ª Perícia OU 1 Poder Geral',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 8),
                            _SeletorPericiaDetalhado(
                              pericias: todasPericias,
                              selecionadasKeys:
                                  hooks['versatil_pericia_2'] != null
                                      ? {hooks['versatil_pericia_2'].toString()}
                                      : const {},
                              desabilitadasKeys:
                                  hooks['versatil_pericia_1'] != null
                                      ? {hooks['versatil_pericia_1'].toString()}
                                      : const {},
                              accentColor: const Color(0xFFB71C1C),
                              onToggle: (key) {
                                final sel = hooks['versatil_pericia_2'] == key;
                                cubit.atualizarEscolhaHook(
                                  'versatil_poder',
                                  null,
                                );
                                cubit.atualizarEscolhaHook(
                                  'versatil_pericia_2',
                                  sel ? null : key,
                                );
                              },
                            ),
                            const SizedBox(height: 14),
                            const Text(
                              'Ou escolha 1 Poder Geral:',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 6),
                            _SeletorPoderGeralDetalhado(
                              poderes: todosPoderesGerais,
                              poderSelecionadoKey:
                                  hooks['versatil_poder']?.toString(),
                              onSelecionar: (podKey) {
                                final sel = hooks['versatil_poder'] == podKey;
                                cubit.atualizarEscolhaHook(
                                  'versatil_pericia_2',
                                  null,
                                );
                                cubit.atualizarEscolhaHook(
                                  'versatil_poder',
                                  sel ? null : podKey,
                                );
                              },
                            ),
                          ] else if (id == 'osteon') ...[
                            const Text(
                              'Memória Póstuma: escolha 1 Perícia, 1 Poder Geral ou 1 Habilidade Racial',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 8),
                            _SeletorPericiaDetalhado(
                              pericias: todasPericias,
                              selecionadasKeys:
                                  hooks['memoria_postuma_pericia'] != null
                                      ? {
                                          hooks['memoria_postuma_pericia']
                                              .toString(),
                                        }
                                      : const {},
                              accentColor: const Color(0xFFB71C1C),
                              onToggle: (key) {
                                final sel =
                                    hooks['memoria_postuma_pericia'] == key;
                                cubit.atualizarEscolhaHook(
                                  'memoria_postuma_poder',
                                  null,
                                );
                                cubit.atualizarEscolhaHook(
                                  'memoria_postuma_habilidade',
                                  null,
                                );
                                cubit.atualizarEscolhaHook(
                                  'memoria_postuma_pericia',
                                  sel ? null : key,
                                );
                              },
                            ),
                            const Divider(height: 24),
                            const Text(
                              'Ou escolha 1 Habilidade Racial de outra raça:',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: BancoDeRacas.todas
                            .where(
                              (r) => const {
                                'humano',
                                'anao',
                                'dahllan',
                                'elfo',
                                'goblin',
                                'hynne',
                                'kliren',
                                'minotauro',
                                'qareen',
                                'sereia_tritao',
                              }.contains(r.id.toLowerCase()),
                            )
                            .expand((r) => r.habilidadesRaca.keys)
                            .toSet()
                            .map((habNome) {
                              final sel =
                                  hooks['memoria_postuma_habilidade'] == habNome;
                              return ChoiceChip(
                                label: Text(
                                  habNome,
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                selected: sel,
                                onSelected: (_) {
                                  cubit.atualizarEscolhaHook(
                                    'memoria_postuma_pericia',
                                    null,
                                  );
                                  cubit.atualizarEscolhaHook(
                                    'memoria_postuma_poder',
                                    null,
                                  );
                                  cubit.atualizarEscolhaHook(
                                    'memoria_postuma_habilidade',
                                    sel ? null : habNome,
                                  );
                                },
                              );
                            })
                            .toList(),
                      ),
                      const Divider(height: 24),
                      const Text(
                        'Ou escolha 1 Poder Geral:',
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                      ...todosPoderesGerais.map((pod) {
                        final sel = hooks['memoria_postuma_poder'] == pod.key;
                        return ListTile(
                          dense: true,
                          selected: sel,
                          title: Text(pod.nome),
                          subtitle: pod.preRequisitoTexto.isNotEmpty
                              ? Text(
                                  'Req: ${pod.preRequisitoTexto}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                )
                              : null,
                          trailing: sel
                              ? const Icon(Icons.check_circle, color: Colors.green)
                              : null,
                          onTap: () {
                            cubit.atualizarEscolhaHook('memoria_postuma_pericia', null);
                            cubit.atualizarEscolhaHook('memoria_postuma_habilidade', null);
                            cubit.atualizarEscolhaHook(
                              'memoria_postuma_poder',
                              sel ? null : pod.key,
                            );
                          },
                        );
                      }),
                    ] else if (id == 'golem') ...[
                      const Text(
                        '1. Fonte Elemental',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: const ['Água', 'Ar', 'Fogo', 'Terra'].map((e) {
                          final sel = hooks['golem_fonte_elemental'] == e;
                          return ChoiceChip(
                            label: Text(e),
                            selected: sel,
                            onSelected: (_) => cubit.atualizarEscolhaHook(
                              'golem_fonte_elemental',
                              sel ? null : e,
                            ),
                          );
                        }).toList(),
                      ),
                      const Divider(height: 24),
                      const Text(
                        '2. Propósito de Criação (1 Poder Geral)',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      ...todosPoderesGerais.map((pod) {
                        final sel = hooks['golem_proposito_poder'] == pod.key;
                        return ListTile(
                          dense: true,
                          selected: sel,
                          title: Text(pod.nome),
                          subtitle: pod.preRequisitoTexto.isNotEmpty
                              ? Text(
                                  'Req: ${pod.preRequisitoTexto}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                )
                              : null,
                          trailing: sel
                              ? const Icon(Icons.check_circle, color: Colors.green)
                              : null,
                          onTap: () => cubit.atualizarEscolhaHook(
                            'golem_proposito_poder',
                            sel ? null : pod.key,
                          ),
                        );
                      }),
                    ] else if (id == 'kliren') ...[
                      const Text(
                        '1. Híbrido: escolha 1 perícia treinada extra',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: todasPericias.map((p) {
                          final sel = hooks['hibrido_pericia'] == p.key;
                          return ChoiceChip(
                            label: Text(p.label, style: const TextStyle(fontSize: 12)),
                            selected: sel,
                            onSelected: (_) => cubit.atualizarEscolhaHook(
                              'hibrido_pericia',
                              sel ? null : p.key,
                            ),
                          );
                        }).toList(),
                      ),
                      const Divider(height: 24),
                      const Text(
                        '2. Vanguardista: +2 em Ofício (e proficiência em Armas de Fogo)',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: todasPericias
                            .where(
                              (p) =>
                                  p.key.toUpperCase().startsWith('OFICIO') ||
                                  p.label.toLowerCase().contains('ofício'),
                            )
                            .map((p) {
                              final atual =
                                  hooks['kliren_vanguardista_oficio']
                                      ?.toString() ??
                                  'OFICIO';
                              final sel = atual == p.key;
                              return ChoiceChip(
                                label: Text(
                                  p.label,
                                  style: const TextStyle(fontSize: 12),
                                ),
                                selected: sel,
                                onSelected: (_) => cubit.atualizarEscolhaHook(
                                  'kliren_vanguardista_oficio',
                                  p.key,
                                ),
                              );
                            })
                            .toList(),
                      ),
                    ] else if (id == 'qareen') ...[
                      const Text(
                        '1. Resistência Elemental (RD 10)',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: const [
                          'Fogo',
                          'Frio',
                          'Eletricidade',
                          'Ácido',
                          'Luz',
                          'Trevas',
                        ].map((e) {
                          final sel = hooks['qareen_elemento'] == e;
                          return ChoiceChip(
                            label: Text(e),
                            selected: sel,
                            onSelected: (_) => cubit.atualizarEscolhaHook(
                              'qareen_elemento',
                              sel ? null : e,
                            ),
                          );
                        }).toList(),
                      ),
                      const Divider(height: 24),
                      const Text(
                        '2. Tatuagem Mística (1 Magia de 1º Círculo)',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      ...magias1.map((m) {
                        final sel = hooks['qareen_tatuagem_magia'] == m.id;
                        return ListTile(
                          dense: true,
                          selected: sel,
                          leading: Icon(
                            sel
                                ? Icons.check_circle
                                : Icons.radio_button_unchecked,
                            size: 20,
                            color: sel ? Colors.green : Colors.grey,
                          ),
                          title: Text(m.nome),
                          subtitle: Text(
                            m.descricao,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11),
                          ),
                          trailing: IconButton(
                            icon: const Icon(
                              Icons.info_outline_rounded,
                              size: 20,
                              color: Color(0xFF2563EB),
                            ),
                            tooltip: 'Ver detalhes e aprimoramentos',
                            onPressed: () =>
                                mostrarModalDetalheMagia(context, m),
                          ),
                          onTap: () => cubit.atualizarEscolhaHook(
                            'qareen_tatuagem_magia',
                            sel ? null : m.id,
                          ),
                        );
                      }),
                    ] else if (id == 'silfide' || id == 'sereia_tritao') ...[
                      Text(
                        id == 'silfide'
                            ? 'Magia das Fadas (escolha 2: Criar Ilusão, Enfeitiçar, Luz ou Sono)'
                            : 'Canção dos Mares (escolha 2: Amedrontar, Comando, Despedaçar, Enfeitiçar, Hipnotismo ou Sono)',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      ...() {
                        final permitidasIds = id == 'silfide'
                            ? const {
                                'criar_ilusao',
                                'enfeiticar',
                                'luz',
                                'sono',
                              }
                            : const {
                                'amedrontar',
                                'comando',
                                'despedacar',
                                'enfeiticar',
                                'hipnotismo',
                                'sono',
                              };
                        final filtradas = magias1
                            .where(
                              (m) => permitidasIds.contains(
                                m.id.trim().toLowerCase(),
                              ),
                            )
                            .toList();
                        final lista = filtradas.isNotEmpty ? filtradas : magias1;
                        return lista.map((m) {
                          final chave = id == 'silfide'
                              ? 'silfide_magias'
                              : 'sereia_magias';
                          final atuais = List<String>.from(
                            (hooks[chave] as List?) ?? const [],
                          );
                          final sel = atuais.contains(m.id);
                          return ListTile(
                            dense: true,
                            leading: Checkbox(
                              value: sel,
                              onChanged: (_) {
                                if (sel) {
                                  atuais.remove(m.id);
                                } else if (atuais.length < 2) {
                                  atuais.add(m.id);
                                }
                                cubit.atualizarEscolhaHook(chave, atuais);
                              },
                            ),
                            title: Text(m.nome),
                            subtitle: Text(
                              m.descricao,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11),
                            ),
                            trailing: IconButton(
                              icon: const Icon(
                                Icons.info_outline_rounded,
                                size: 20,
                                color: Color(0xFF2563EB),
                              ),
                              tooltip: 'Ver detalhes e aprimoramentos',
                              onPressed: () =>
                                  mostrarModalDetalheMagia(context, m),
                            ),
                            onTap: () {
                              if (sel) {
                                atuais.remove(m.id);
                              } else if (atuais.length < 2) {
                                atuais.add(m.id);
                              }
                              cubit.atualizarEscolhaHook(chave, atuais);
                            },
                          );
                        });
                      }(),
                    ],
                  ],
                ),
              ),
            ),
            if (prontoEscolhas)
              SafeArea(
                top: false,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      top: BorderSide(color: Colors.grey.shade300),
                    ),
                  ),
                  child: FilledButton.icon(
                    key: const Key('btn_confirmar_escolhas_raciais'),
                    onPressed: () => Navigator.pop(context),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF15803D),
                      minimumSize: const Size(double.infinity, 48),
                    ),
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text(
                      'SELECIONAR E CONTINUAR',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
        },
      );
    },
  );
}

class _SeletorPericiaDetalhado extends StatefulWidget {
  final List<Pericia> pericias;
  final Set<String> selecionadasKeys;
  final Set<String> desabilitadasKeys;
  final Color accentColor;
  final ValueChanged<String> onToggle;

  const _SeletorPericiaDetalhado({
    required this.pericias,
    required this.selecionadasKeys,
    required this.accentColor,
    required this.onToggle,
    this.desabilitadasKeys = const {},
  });

  @override
  State<_SeletorPericiaDetalhado> createState() =>
      _SeletorPericiaDetalhadoState();
}

class _SeletorPericiaDetalhadoState extends State<_SeletorPericiaDetalhado> {
  final _buscaCtrl = TextEditingController();

  @override
  void dispose() {
    _buscaCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _buscaCtrl.text.trim().toLowerCase();
    final filtradas = widget.pericias.where((p) {
      if (q.isEmpty) return true;
      return p.label.toLowerCase().contains(q) ||
          p.atributoChave.toLowerCase().contains(q) ||
          p.descricao.toLowerCase().contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _buscaCtrl,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: 'Buscar perícia ou atributo (ex.: DES, Furtividade)...',
            prefixIcon: Icon(Icons.search, size: 18),
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 260),
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: filtradas.length,
            separatorBuilder: (_, _) => const SizedBox(height: 6),
            itemBuilder: (_, idx) {
              final p = filtradas[idx];
              final sel = widget.selecionadasKeys.contains(p.key);
              final desab = widget.desabilitadasKeys.contains(p.key);
              return InkWell(
                key: Key('item_pericia_racial_${p.key.toLowerCase()}'),
                borderRadius: BorderRadius.circular(10),
                onTap: desab ? null : () => widget.onToggle(p.key),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: sel
                        ? widget.accentColor.withValues(alpha: 0.08)
                        : (desab ? Colors.grey.shade100 : Colors.white),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: sel
                          ? widget.accentColor
                          : Colors.grey.shade300,
                      width: sel ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  p.label,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: desab
                                        ? Colors.grey
                                        : (sel
                                              ? widget.accentColor
                                              : Colors.black87),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.indigo.shade50,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    p.atributoChave,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.indigo.shade800,
                                    ),
                                  ),
                                ),
                                if (p.somenteTreinada)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 1.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.amber.shade50,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      'Somente Treinada',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.amber.shade900,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if (p.descricao.trim().isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                p.descricao,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.grey.shade700,
                                  height: 1.25,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        sel
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked,
                        size: 20,
                        color: sel ? widget.accentColor : Colors.grey.shade400,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SeletorPoderGeralDetalhado extends StatefulWidget {
  final List<Poder> poderes;
  final String? poderSelecionadoKey;
  final ValueChanged<String> onSelecionar;

  const _SeletorPoderGeralDetalhado({
    required this.poderes,
    required this.poderSelecionadoKey,
    required this.onSelecionar,
  });

  @override
  State<_SeletorPoderGeralDetalhado> createState() =>
      _SeletorPoderGeralDetalhadoState();
}

class _SeletorPoderGeralDetalhadoState
    extends State<_SeletorPoderGeralDetalhado> {
  final _buscaCtrl = TextEditingController();
  String _categoria = 'Todos';

  static const _categorias = [
    'Todos',
    'Combate',
    'Destino',
    'Magia',
    'Tormenta',
  ];

  @override
  void dispose() {
    _buscaCtrl.dispose();
    super.dispose();
  }

  bool _bateCategoria(Poder pod) {
    if (_categoria == 'Todos') return true;
    final cat = _categoria.toLowerCase();
    final tipo = (pod.tipo ?? '').toLowerCase();
    return tipo.contains(cat);
  }

  @override
  Widget build(BuildContext context) {
    final q = _buscaCtrl.text.trim().toLowerCase();
    final filtrados = widget.poderes.where((pod) {
      if (!_bateCategoria(pod)) return false;
      if (q.isEmpty) return true;
      return pod.nome.toLowerCase().contains(q) ||
          pod.descricao.toLowerCase().contains(q) ||
          pod.preRequisitoTexto.toLowerCase().contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('input_busca_poder_geral_racial'),
          controller: _buscaCtrl,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: 'Buscar poder geral...',
            prefixIcon: Icon(Icons.search, size: 18),
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: _categorias.map((c) {
            final sel = _categoria == c;
            return ChoiceChip(
              key: Key('filtro_poder_racial_${c.toLowerCase()}'),
              visualDensity: VisualDensity.compact,
              label: Text(
                c,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
              selected: sel,
              onSelected: (_) => setState(() => _categoria = c),
            );
          }).toList(),
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 260),
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: filtrados.length,
            separatorBuilder: (_, _) => const SizedBox(height: 6),
            itemBuilder: (_, idx) {
              final pod = filtrados[idx];
              final sel = widget.poderSelecionadoKey == pod.key;
              return InkWell(
                key: Key('item_poder_racial_${pod.key.toLowerCase()}'),
                borderRadius: BorderRadius.circular(10),
                onTap: () => widget.onSelecionar(pod.key),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: sel ? Colors.green.shade50 : Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: sel ? Colors.green.shade700 : Colors.grey.shade300,
                      width: sel ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              pod.nome,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: sel
                                    ? Colors.green.shade900
                                    : Colors.black87,
                              ),
                            ),
                            if (pod.preRequisitoTexto.isNotEmpty)
                              Text(
                                'Req: ${pod.preRequisitoTexto}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.amber.shade900,
                                ),
                              ),
                            const SizedBox(height: 2),
                            Text(
                              pod.descricao,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Colors.grey.shade700,
                                height: 1.25,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        sel
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked,
                        size: 20,
                        color: sel ? Colors.green.shade700 : Colors.grey.shade400,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
