import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../domain/entities/equipamento/arma.dart';
import '../../../../domain/entities/equipamento/item_geral.dart';
import '../../../../domain/entities/equipamento/item_vestido.dart';
import '../../../../domain/entities/equipamento/protecao.dart';
import '../../../../domain/services/data_services/call_armaduras.dart';
import '../../../../domain/services/data_services/call_armas.dart';
import '../../../../domain/services/data_services/call_itens.dart';
import '../../../controllers/ficha_controller/ficha_cubit.dart';
import '../../../controllers/ficha_controller/ficha_state.dart';
import '../../../widgets/app_safe_scaffold.dart';
import 'dialogos_ficha.dart';
import 'ficha_tokens.dart';

enum ModoCatalogoInventario {
  lojaCompleta,
  armas,
  mochila,
  armaduras,
  escudos,
  vestidos,
}

enum _OrdenacaoLoja { az, za, menorPreco, maiorPreco, menorPeso }

class _BadgeAtributo {
  final String texto;
  final Color corTexto;
  final Color corFundo;

  const _BadgeAtributo(
    this.texto, {
    this.corTexto = const Color(0xFF334155),
    this.corFundo = const Color(0xFFF1F5F9),
  });
}

class _EntradaLoja {
  final String id;
  final String nome;
  final String tipo; // armas, armaduras, escudos, aventura, alquimico, ...
  final String tipoLabel;
  final double precoTibar;
  final num espacos;
  final List<_BadgeAtributo> atributos;
  final String descricao;
  final Arma? arma;
  final Protecao? protecao;
  final ItemGeral? itemVestidoCatalogo;

  const _EntradaLoja({
    required this.id,
    required this.nome,
    required this.tipo,
    required this.tipoLabel,
    required this.precoTibar,
    required this.espacos,
    required this.atributos,
    required this.descricao,
    this.arma,
    this.protecao,
    this.itemVestidoCatalogo,
  });
}

Future<void> abrirModalLojaInventario({
  required BuildContext context,
  required FichaCubit cubit,
  ModoCatalogoInventario modo = ModoCatalogoInventario.lojaCompleta,
}) async {
  if (!BancoDeItens.estaCarregado) {
    await BancoDeItens.carregar();
  }
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: FichaTokens.card(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => BlocProvider<FichaCubit>.value(
      value: cubit,
      child: _ModalLojaInventarioBody(modo: modo),
    ),
  );
}

class _ModalLojaInventarioBody extends StatefulWidget {
  final ModoCatalogoInventario modo;

  const _ModalLojaInventarioBody({required this.modo});

  @override
  State<_ModalLojaInventarioBody> createState() =>
      _ModalLojaInventarioBodyState();
}

class _ModalLojaInventarioBodyState extends State<_ModalLojaInventarioBody> {
  static const List<({String id, String label})> _categoriasLoja = [
    (id: 'todos', label: 'Todos'),
    (id: 'armas', label: 'Armas'),
    (id: 'armaduras', label: 'Armaduras'),
    (id: 'escudos', label: 'Escudos'),
    (id: 'aventura', label: 'Aventura'),
    (id: 'alquimico', label: 'Alquímicos'),
    (id: 'vestuario', label: 'Vestuário'),
    (id: 'ferramenta', label: 'Ferramentas'),
    (id: 'esoterico', label: 'Esotéricos'),
    (id: 'alimentacao', label: 'Alimentação'),
    (id: 'outros', label: 'Montarias & Serviços'),
  ];

  static const List<({String id, String label})> _filtrosArmas = [
    (id: 'todos', label: 'Todas'),
    (id: 'simples', label: 'Simples'),
    (id: 'marcial', label: 'Marciais'),
    (id: 'exotica', label: 'Exóticas'),
    (id: 'fogo', label: 'De Fogo'),
    (id: 'corpo', label: 'Corpo a Corpo'),
    (id: 'distancia', label: 'À Distância'),
  ];

  static const List<({String id, String label})> _filtrosMochila = [
    (id: 'todos', label: 'Todos'),
    (id: 'aventura', label: 'Aventura'),
    (id: 'alquimico', label: 'Alquímicos'),
    (id: 'ferramenta', label: 'Ferramentas'),
    (id: 'esoterico', label: 'Esotéricos'),
    (id: 'alimentacao', label: 'Alimentação'),
    (id: 'vestuario', label: 'Vestuário'),
    (id: 'outros', label: 'Montarias & Serviços'),
  ];

  static const List<({String id, String label})> _filtrosArmaduras = [
    (id: 'todos', label: 'Todas'),
    (id: 'leve', label: 'Leves'),
    (id: 'pesada', label: 'Pesadas'),
  ];

  static const List<({String id, String label})> _filtrosEscudos = [
    (id: 'todos', label: 'Todos'),
    (id: 'leve', label: 'Escudo Leve'),
    (id: 'pesada', label: 'Escudo Pesado'),
  ];

  static String _labelCategoriaItem(String cat) => switch (cat) {
    'aventura' => 'Aventura',
    'alquimico' => 'Alquímico',
    'vestuario' => 'Vestuário',
    'ferramenta' => 'Ferramenta',
    'esoterico' => 'Esotérico',
    'alimentacao' => 'Alimentação',
    'animal' => 'Animal / Montaria',
    'veiculo' => 'Veículo',
    'servico' => 'Serviço',
    _ => 'Item Geral',
  };

  late final List<_EntradaLoja> _catalogo;
  String _busca = '';
  String _filtroSelecionado = 'todos';
  _OrdenacaoLoja _ordenacao = _OrdenacaoLoja.az;
  bool _somenteAcessiveis = false;
  late bool _descontarTibares;
  String? _ultimoAdicionadoId;
  String _modoEconomia = 'padrao'; // 'padrao' | 'fabrica' | 'comerciante' | 'espolio'

  double _precoEfetivo(double precoBase) {
    if (precoBase <= 0) return 0;
    return switch (_modoEconomia) {
      'espolio' when precoBase <= 2000 => 0.0,
      'fabrica' => double.parse((precoBase / 3).toStringAsFixed(1)),
      'comerciante' => double.parse((precoBase * 0.9).toStringAsFixed(1)),
      _ => precoBase,
    };
  }

  int _nivelClasse(FichaCubit cubit, String idAlvo) {
    for (final c in cubit.personagem.classes) {
      if (c.classeDefinicao.idClasse.trim().toLowerCase() == idAlvo) {
        return c.nivel;
      }
    }
    return 0;
  }

  @override
  void initState() {
    super.initState();
    _descontarTibares = widget.modo == ModoCatalogoInventario.lojaCompleta;
    _catalogo = _construirCatalogo();
  }

  List<_EntradaLoja> _construirCatalogo() {
    final entradasArmas = BancoDeArmas.todas.map(
      (a) => _EntradaLoja(
        id: 'arma_${a.key}',
        nome: a.nome,
        tipo: 'armas',
        tipoLabel: a.proficiencia.label,
        precoTibar: a.precoTibar.toDouble(),
        espacos: a.espacos,
        atributos: [
          _BadgeAtributo(
            'Dano ${a.dano} (${a.criticoFormatado})',
            corTexto: const Color(0xFF991B1B),
            corFundo: const Color(0xFFFEE2E2),
          ),
          _BadgeAtributo(
            a.tipoDano.label,
            corTexto: const Color(0xFF9A3412),
            corFundo: const Color(0xFFFFEDD5),
          ),
          _BadgeAtributo(
            'Alcance: ${a.alcance}',
            corTexto: const Color(0xFF1E40AF),
            corFundo: const Color(0xFFDBEAFE),
          ),
          _BadgeAtributo(a.empunhadura.label),
          _BadgeAtributo(a.proficiencia.label),
          _BadgeAtributo('${a.espacos} esp.'),
        ],
        descricao: a.descricao.isNotEmpty
            ? a.descricao
            : '${a.proposito.label} • Empunhadura ${a.empunhadura.label}.',
        arma: a,
      ),
    );

    final entradasProtecoes = BancoDeArmaduras.todas.map((p) {
      final ehEscudo =
          p.tipo == TipoProtecao.escudoLeve ||
          p.tipo == TipoProtecao.escudoPesado;
      return _EntradaLoja(
        id: 'prot_${p.key}',
        nome: p.nome,
        tipo: ehEscudo ? 'escudos' : 'armaduras',
        tipoLabel: p.tipo.label,
        precoTibar: p.precoEmTibares.toDouble(),
        espacos: p.espacos,
        atributos: [
          _BadgeAtributo(
            'Defesa +${p.bonusDefesa}',
            corTexto: const Color(0xFF166534),
            corFundo: const Color(0xFFDCFCE7),
          ),
          _BadgeAtributo(
            'Penalidade -${p.penalidadeArmadura.abs()}',
            corTexto: p.penalidadeArmadura == 0
                ? const Color(0xFF475569)
                : const Color(0xFF991B1B),
            corFundo: p.penalidadeArmadura == 0
                ? const Color(0xFFF1F5F9)
                : const Color(0xFFFEE2E2),
          ),
          _BadgeAtributo(p.tipo.label),
          _BadgeAtributo('${p.espacos} esp.'),
        ],
        descricao: p.descricao.isNotEmpty
            ? p.descricao
            : 'Concede +${p.bonusDefesa} na Defesa (Penalidade -${p.penalidadeArmadura.abs()}).',
        protecao: p,
      );
    });

    final entradasItens = BancoDeItens.todos.map((i) {
      final labelCat = _labelCategoriaItem(i.categoria);
      return _EntradaLoja(
        id: 'item_${i.id}',
        nome: i.nome,
        tipo: i.categoria,
        tipoLabel: labelCat,
        precoTibar: i.precoTibar,
        espacos: i.espacos,
        atributos: [
          _BadgeAtributo(
            labelCat,
            corTexto: const Color(0xFF0F766E),
            corFundo: const Color(0xFFCCFBF1),
          ),
          _BadgeAtributo('${i.espacos} esp.'),
        ],
        descricao: i.descricao,
      );
    });

    switch (widget.modo) {
      case ModoCatalogoInventario.armas:
        return entradasArmas.toList();
      case ModoCatalogoInventario.mochila:
        return entradasItens.toList();
      case ModoCatalogoInventario.armaduras:
        return entradasProtecoes.where((e) => e.tipo == 'armaduras').toList();
      case ModoCatalogoInventario.escudos:
        return entradasProtecoes.where((e) => e.tipo == 'escudos').toList();
      case ModoCatalogoInventario.vestidos:
        final vistos = <String>{};
        final listaVestidos = <_EntradaLoja>[];
        for (final it in CatalogoItensGeraisEMelhorias.itensGerais.where(
          (x) => x.categoria == CategoriaItemGeral.vestuario,
        )) {
          vistos.add(it.nome.toLowerCase().trim());
          listaVestidos.add(
            _EntradaLoja(
              id: 'vest_${it.key}',
              nome: it.nome,
              tipo: 'vestuario',
              tipoLabel: 'Vestido',
              precoTibar: it.precoTibar.toDouble(),
              espacos: it.espacos,
              atributos: [
                const _BadgeAtributo(
                  'Item Vestido',
                  corTexto: Color(0xFF6D28D9),
                  corFundo: Color(0xFFEDE9FE),
                ),
                if (it.bonusDefesa != 0)
                  _BadgeAtributo(
                    'Defesa +${it.bonusDefesa}',
                    corTexto: const Color(0xFF166534),
                    corFundo: const Color(0xFFDCFCE7),
                  ),
                if (it.bonusCDMagia != 0)
                  _BadgeAtributo(
                    'CD Magia +${it.bonusCDMagia}',
                    corTexto: const Color(0xFF1D4ED8),
                    corFundo: const Color(0xFFDBEAFE),
                  ),
                if (it.bonusPericias.isNotEmpty)
                  _BadgeAtributo(
                    it.bonusPericias.entries
                        .map((e) => '+${e.value} ${e.key}')
                        .join(', '),
                    corTexto: const Color(0xFF0F766E),
                    corFundo: const Color(0xFFCCFBF1),
                  ),
                _BadgeAtributo('${it.espacos} esp.'),
              ],
              descricao: it.descricao,
              itemVestidoCatalogo: it,
            ),
          );
        }
        for (final it in BancoDeItens.todos.where(
          (x) => x.categoria == 'vestuario',
        )) {
          if (vistos.add(it.nome.toLowerCase().trim())) {
            listaVestidos.add(
              _EntradaLoja(
                id: 'vest_db_${it.id}',
                nome: it.nome,
                tipo: 'vestuario',
                tipoLabel: 'Vestuário',
                precoTibar: it.precoTibar,
                espacos: it.espacos,
                atributos: [
                  const _BadgeAtributo(
                    'Vestuário',
                    corTexto: Color(0xFF6D28D9),
                    corFundo: Color(0xFFEDE9FE),
                  ),
                  _BadgeAtributo('${it.espacos} esp.'),
                ],
                descricao: it.descricao,
              ),
            );
          }
        }
        return listaVestidos;
      case ModoCatalogoInventario.lojaCompleta:
        return [
          ...entradasArmas,
          ...entradasProtecoes,
          ...entradasItens,
        ];
    }
  }

  List<({String id, String label})> get _opcoesFiltro => switch (widget.modo) {
    ModoCatalogoInventario.lojaCompleta => _categoriasLoja,
    ModoCatalogoInventario.armas => _filtrosArmas,
    ModoCatalogoInventario.mochila => _filtrosMochila,
    ModoCatalogoInventario.armaduras => _filtrosArmaduras,
    ModoCatalogoInventario.escudos => _filtrosEscudos,
    ModoCatalogoInventario.vestidos => const [],
  };

  bool _passaNoFiltro(_EntradaLoja e) {
    if (_filtroSelecionado == 'todos') return true;
    switch (widget.modo) {
      case ModoCatalogoInventario.lojaCompleta:
      case ModoCatalogoInventario.mochila:
        if (_filtroSelecionado == 'outros') {
          return e.tipo == 'animal' ||
              e.tipo == 'veiculo' ||
              e.tipo == 'servico';
        }
        return e.tipo == _filtroSelecionado;
      case ModoCatalogoInventario.armas:
        final a = e.arma;
        if (a == null) return false;
        return switch (_filtroSelecionado) {
          'simples' => a.proficiencia == ProficienciaArma.simples,
          'marcial' => a.proficiencia == ProficienciaArma.marcial,
          'exotica' => a.proficiencia == ProficienciaArma.exotica,
          'fogo' => a.proficiencia == ProficienciaArma.fogo,
          'corpo' => a.proposito == PropositoArma.corpoACorpo,
          'distancia' => a.proposito != PropositoArma.corpoACorpo,
          _ => true,
        };
      case ModoCatalogoInventario.armaduras:
        return _filtroSelecionado == 'leve'
            ? e.protecao?.tipo == TipoProtecao.armaduraLeve
            : e.protecao?.tipo == TipoProtecao.armaduraPesada;
      case ModoCatalogoInventario.escudos:
        return _filtroSelecionado == 'leve'
            ? e.protecao?.tipo == TipoProtecao.escudoLeve
            : e.protecao?.tipo == TipoProtecao.escudoPesado;
      case ModoCatalogoInventario.vestidos:
        return true;
    }
  }

  String get _tituloModal => switch (widget.modo) {
    ModoCatalogoInventario.lojaCompleta => 'Loja de Arton (T20 JdA)',
    ModoCatalogoInventario.armas => 'Arsenal de Armas',
    ModoCatalogoInventario.mochila => 'Mochila & Equipamentos',
    ModoCatalogoInventario.armaduras => 'Armaduras (Slot Vestido)',
    ModoCatalogoInventario.escudos => 'Escudos Empunhados',
    ModoCatalogoInventario.vestidos => 'Itens Vestidos & Acessórios',
  };

  IconData get _iconeModal => switch (widget.modo) {
    ModoCatalogoInventario.lojaCompleta => Icons.storefront_rounded,
    ModoCatalogoInventario.armas => Icons.gavel_rounded,
    ModoCatalogoInventario.mochila => Icons.backpack_outlined,
    ModoCatalogoInventario.armaduras => Icons.shield_outlined,
    ModoCatalogoInventario.escudos => Icons.security_rounded,
    ModoCatalogoInventario.vestidos => Icons.checkroom_rounded,
  };

  String _fmtPreco(double preco) {
    if (preco <= 0) return 'Grátis';
    return preco % 1 == 0
        ? 'T\$ ${preco.toInt()}'
        : 'T\$ ${preco.toStringAsFixed(1)}';
  }

  String _labelOrdenacao(_OrdenacaoLoja ord) => switch (ord) {
    _OrdenacaoLoja.az => 'A → Z',
    _OrdenacaoLoja.za => 'Z → A',
    _OrdenacaoLoja.menorPreco => 'Menor Preço',
    _OrdenacaoLoja.maiorPreco => 'Maior Preço',
    _OrdenacaoLoja.menorPeso => 'Menor Peso',
  };

  Future<void> _adicionarPersonalizado(
    BuildContext context,
    FichaCubit cubit,
  ) async {
    if (widget.modo == ModoCatalogoInventario.mochila) {
      final res = await showDialog<String>(
        context: context,
        builder: (_) => const CampoTextoDialog(
          titulo: 'Item Personalizado na Mochila',
          label: 'Nome do item (opcional: "(2 esp)" ou "(0 esp)")',
          hint: 'Ex: Chave da Masmorra (0 esp)',
        ),
      );
      if (res != null && res.trim().isNotEmpty && context.mounted) {
        cubit.adicionarItemMochila(res.trim());
        Navigator.pop(context);
      }
    } else if (widget.modo == ModoCatalogoInventario.vestidos) {
      final res = await showDialog<String>(
        context: context,
        builder: (_) => const CampoTextoDialog(
          titulo: 'Item Vestido Personalizado',
          label: 'Nome do item vestido',
          hint: 'Ex: Capa Élfica, Botas Velozes',
        ),
      );
      if (res != null && res.trim().isNotEmpty && context.mounted) {
        final usados = cubit.personagem.itensVestidosExtras
            .map((e) => e.slotIndex)
            .toSet();
        final proximoSlot = [2, 3, 4].firstWhere(
          (s) => !usados.contains(s),
          orElse: () => 2,
        );
        cubit.salvarItemVestidoExtra(
          ItemVestido(
            slotIndex: proximoSlot,
            nome: res.trim(),
            espacos: 1,
          ),
        );
        Navigator.pop(context);
      }
    }
  }

  Future<void> _selecionarItem(
    BuildContext context,
    FichaCubit cubit,
    _EntradaLoja item,
  ) async {
    final usandoEspolio =
        _modoEconomia == 'espolio' && item.precoTibar <= 2000;
    final precoFinal = _precoEfetivo(item.precoTibar);

    Future<void> concluirEspolioSeUsado() async {
      if (usandoEspolio) {
        await cubit.definirEscolhaHookFicha('nobre_espolio_usado', true);
        if (mounted) setState(() => _modoEconomia = 'padrao');
      }
    }

    if (widget.modo == ModoCatalogoInventario.armaduras &&
        item.protecao != null) {
      if (_descontarTibares && precoFinal > 0) {
        final ok = await cubit.comprarItemLoja(
          nome: item.nome,
          precoTibar: precoFinal,
          espacos: 0,
          descontarTibares: true,
        );
        if (!ok || !context.mounted) return;
        // Remove o item genérico adicionado pela cobrança e equipa a armadura
        final idx = cubit.personagem.itensInventario.lastIndexWhere(
          (x) => x.startsWith(item.nome),
        );
        if (idx >= 0) cubit.removerItemMochila(idx);
      }
      await concluirEspolioSeUsado();
      cubit.equiparArmadura(item.protecao);
      if (context.mounted) Navigator.pop(context);
      return;
    }

    if (widget.modo == ModoCatalogoInventario.escudos &&
        item.protecao != null) {
      if (_descontarTibares && precoFinal > 0) {
        final ok = await cubit.comprarItemLoja(
          nome: item.nome,
          precoTibar: precoFinal,
          espacos: 0,
          descontarTibares: true,
        );
        if (!ok || !context.mounted) return;
        final idx = cubit.personagem.itensInventario.lastIndexWhere(
          (x) => x.startsWith(item.nome),
        );
        if (idx >= 0) cubit.removerItemMochila(idx);
      }
      await concluirEspolioSeUsado();
      cubit.equiparEscudo(item.protecao);
      if (context.mounted) Navigator.pop(context);
      return;
    }

    if (widget.modo == ModoCatalogoInventario.vestidos) {
      if (_descontarTibares && precoFinal > 0) {
        final ok = await cubit.comprarItemLoja(
          nome: item.nome,
          precoTibar: precoFinal,
          espacos: 0,
          descontarTibares: true,
        );
        if (!ok || !context.mounted) return;
        final idx = cubit.personagem.itensInventario.lastIndexWhere(
          (x) => x.startsWith(item.nome),
        );
        if (idx >= 0) cubit.removerItemMochila(idx);
      }
      await concluirEspolioSeUsado();
      final usados = cubit.personagem.itensVestidosExtras
          .map((e) => e.slotIndex)
          .toSet();
      final proximoSlot = [2, 3, 4].firstWhere(
        (s) => !usados.contains(s),
        orElse: () => 2,
      );
      final cat = item.itemVestidoCatalogo;
      cubit.salvarItemVestidoExtra(
        ItemVestido(
          slotIndex: proximoSlot,
          nome: item.nome,
          espacos: item.espacos.round(),
          bonusDefesa: cat?.bonusDefesa ?? 0,
          bonusPericias: cat?.bonusPericias ?? const {},
          bonusCDMagia: cat?.bonusCDMagia ?? 0,
        ),
      );
      if (context.mounted) Navigator.pop(context);
      return;
    }

    final ok = await cubit.comprarItemLoja(
      nome: item.nome,
      precoTibar: precoFinal,
      espacos: item.espacos,
      arma: item.arma,
      protecao: item.protecao,
      descontarTibares: _descontarTibares && !usandoEspolio,
    );
    if (!mounted || !ok) return;
    await concluirEspolioSeUsado();
    setState(() => _ultimoAdicionadoId = item.id);
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FichaCubit, FichaState>(
      buildWhen: (prev, curr) => prev.personagem != curr.personagem,
      builder: (context, state) {
        final cubit = context.read<FichaCubit>();
        final p = state.personagem;
        final saldo = p.patrimonioTotalTibares;

        final filtrados = _catalogo.where((e) {
          if (!_passaNoFiltro(e)) return false;
          if (_modoEconomia == 'espolio' && e.precoTibar > 2000) return false;
          if (_somenteAcessiveis && _precoEfetivo(e.precoTibar) > saldo) {
            return false;
          }
          if (_busca.trim().isNotEmpty) {
            final q = _busca.toLowerCase();
            return e.nome.toLowerCase().contains(q) ||
                e.tipoLabel.toLowerCase().contains(q) ||
                e.atributos.any((a) => a.texto.toLowerCase().contains(q)) ||
                e.descricao.toLowerCase().contains(q);
          }
          return true;
        }).toList();

        filtrados.sort((a, b) => switch (_ordenacao) {
          _OrdenacaoLoja.az => a.nome.toLowerCase().compareTo(
            b.nome.toLowerCase(),
          ),
          _OrdenacaoLoja.za => b.nome.toLowerCase().compareTo(
            a.nome.toLowerCase(),
          ),
          _OrdenacaoLoja.menorPreco => a.precoTibar.compareTo(b.precoTibar),
          _OrdenacaoLoja.maiorPreco => b.precoTibar.compareTo(a.precoTibar),
          _OrdenacaoLoja.menorPeso => a.espacos.compareTo(b.espacos),
        });

        final filtros = _opcoesFiltro;
        final permitePersonalizado =
            widget.modo == ModoCatalogoInventario.mochila ||
            widget.modo == ModoCatalogoInventario.vestidos;
        final mostrarDesequipar =
            (widget.modo == ModoCatalogoInventario.armaduras &&
                p.armaduraEquipada != null) ||
            (widget.modo == ModoCatalogoInventario.escudos &&
                p.escudoEquipado != null);

        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.88,
          minChildSize: 0.55,
          maxChildSize: 0.96,
          builder: (_, scrollCtrl) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 12, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          _iconeModal,
                          color: const Color(0xFFB45309),
                          size: 21,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _tituloModal,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFBEB),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: const Color(0xFFFCD34D),
                            ),
                          ),
                          child: Text(
                            'Saldo: T\$ ${saldo % 1 == 0 ? saldo.toInt() : saldo.toStringAsFixed(1)}',
                            key: const Key('saldo_loja_tibares'),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF92400E),
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 38,
                      child: TextField(
                        key: const Key('input_busca_loja'),
                        style: const TextStyle(fontSize: 13),
                        decoration: InputDecoration(
                          hintText: 'Buscar por nome, alcance, tipo de dano...',
                          prefixIcon: const Icon(Icons.search, size: 18),
                          isDense: true,
                          filled: true,
                          fillColor: FichaTokens.surface(context),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onChanged: (v) => setState(() => _busca = v),
                      ),
                    ),
                    if (filtros.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 32,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: filtros.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 6),
                          itemBuilder: (_, idx) {
                            final cat = filtros[idx];
                            final sel = _filtroSelecionado == cat.id;
                            return ChoiceChip(
                              key: Key('filtro_loja_${cat.id}'),
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              label: Text(
                                cat.label,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: sel
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                ),
                              ),
                              selected: sel,
                              onSelected: (_) => setState(
                                () => _filtroSelecionado = cat.id,
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        PopupMenuButton<_OrdenacaoLoja>(
                          key: const Key('btn_ordenar_loja'),
                          initialValue: _ordenacao,
                          onSelected: (ord) =>
                              setState(() => _ordenacao = ord),
                          itemBuilder: (_) => _OrdenacaoLoja.values
                              .map(
                                (o) => PopupMenuItem(
                                  value: o,
                                  child: Text(_labelOrdenacao(o)),
                                ),
                              )
                              .toList(),
                          child: Chip(
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            avatar: const Icon(Icons.sort_rounded, size: 15),
                            label: Text(
                              'Ordem: ${_labelOrdenacao(_ordenacao)}',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                        ),
                        FilterChip(
                          key: const Key('filtro_loja_acessiveis'),
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          label: const Text(
                            'Cabe no bolso',
                            style: TextStyle(fontSize: 11),
                          ),
                          selected: _somenteAcessiveis,
                          onSelected: (v) =>
                              setState(() => _somenteAcessiveis = v),
                        ),
                        FilterChip(
                          key: const Key('toggle_loja_descontar_tibares'),
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          label: Text(
                            _descontarTibares ? 'Descontar T\$' : 'Grátis',
                            style: const TextStyle(fontSize: 11),
                          ),
                          selected: _descontarTibares,
                          onSelected: (v) =>
                              setState(() => _descontarTibares = v),
                        ),
                        if (_nivelClasse(cubit, 'inventor') > 0) ...[
                          FilterChip(
                            key: const Key('chip_loja_modo_fabrica'),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            label: const Text(
                              'Fábrica (1/3)',
                              style: TextStyle(fontSize: 11),
                            ),
                            selected: _modoEconomia == 'fabrica',
                            onSelected: (v) => setState(
                              () => _modoEconomia = v ? 'fabrica' : 'padrao',
                            ),
                          ),
                          if (_nivelClasse(cubit, 'inventor') >= 3)
                            FilterChip(
                              key: const Key('chip_loja_modo_comerciante'),
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              label: const Text(
                                'Comerciante (-10%)',
                                style: TextStyle(fontSize: 11),
                              ),
                              selected: _modoEconomia == 'comerciante',
                              onSelected: (v) => setState(
                                () => _modoEconomia =
                                    v ? 'comerciante' : 'padrao',
                              ),
                            ),
                        ],
                        if (_nivelClasse(cubit, 'nobre') > 0 &&
                            p.escolhasHooks['nobre_espolio_usado'] != true)
                          FilterChip(
                            key: const Key('chip_loja_nobre_espolio'),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            label: const Text(
                              'Espólio (≤ T\$ 2.000)',
                              style: TextStyle(fontSize: 11),
                            ),
                            selected: _modoEconomia == 'espolio',
                            onSelected: (v) => setState(
                              () => _modoEconomia = v ? 'espolio' : 'padrao',
                            ),
                          ),
                        if (permitePersonalizado)
                          ActionChip(
                            key: const Key('btn_catalogo_item_personalizado'),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            avatar: const Icon(Icons.edit_outlined, size: 14),
                            label: const Text(
                              '+ Personalizado',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            onPressed: () =>
                                _adicionarPersonalizado(context, cubit),
                          ),
                        if (mostrarDesequipar)
                          ActionChip(
                            key: const Key('btn_catalogo_desequipar'),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            backgroundColor: const Color(0xFFFEE2E2),
                            label: const Text(
                              'Desequipar atual',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFFB91C1C),
                              ),
                            ),
                            onPressed: () {
                              if (widget.modo ==
                                  ModoCatalogoInventario.armaduras) {
                                cubit.equiparArmadura(null);
                              } else {
                                cubit.equiparEscudo(null);
                              }
                              Navigator.pop(context);
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: filtrados.isEmpty
                    ? Center(
                        child: Text(
                          'Nenhum item encontrado para este filtro.',
                          style: TextStyle(color: Colors.grey.shade600),
                        ),
                      )
                    : ListView.builder(
                        controller: scrollCtrl,
                        padding: appListPaddingWithBottomInset(
                          context,
                          const EdgeInsets.fromLTRB(12, 8, 12, 24),
                        ),
                        itemCount: filtrados.length,
                        itemBuilder: (_, idx) {
                          final item = filtrados[idx];
                          final precoFinal = _precoEfetivo(item.precoTibar);
                          final podePagar =
                              !_descontarTibares || precoFinal <= saldo;
                          final jaEquipado =
                              (widget.modo ==
                                      ModoCatalogoInventario.armaduras &&
                                  p.armaduraEquipada?.key ==
                                      item.protecao?.key) ||
                              (widget.modo == ModoCatalogoInventario.escudos &&
                                  p.escudoEquipado?.key == item.protecao?.key);
                          final recemAdicionado =
                              _ultimoAdicionadoId == item.id;

                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            color: FichaTokens.card(context),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: jaEquipado || recemAdicionado
                                    ? const Color(0xFF15803D)
                                    : FichaTokens.border(context),
                                width: jaEquipado || recemAdicionado ? 1.4 : 1,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          item.nome,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 14.5,
                                            color: FichaTokens.textPrimary(
                                              context,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: podePagar
                                              ? const Color(0xFFFFFBEB)
                                              : const Color(0xFFF1F5F9),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          border: Border.all(
                                            color: podePagar
                                                ? const Color(0xFFFCD34D)
                                                : const Color(0xFFCBD5E1),
                                          ),
                                        ),
                                        child: Text(
                                          _modoEconomia == 'espolio' &&
                                                  item.precoTibar <= 2000
                                              ? 'Espólio (Grátis)'
                                              : _fmtPreco(precoFinal),
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w900,
                                            color: podePagar
                                                ? const Color(0xFF92400E)
                                                : Colors.grey.shade600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 5,
                                    runSpacing: 5,
                                    children: item.atributos
                                        .map(
                                          (b) => Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 2.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: b.corFundo,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              b.texto,
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: b.corTexto,
                                              ),
                                            ),
                                          ),
                                        )
                                        .toList(),
                                  ),
                                  if (item.descricao.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      item.descricao,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        height: 1.35,
                                        color: FichaTokens.textSecondary(
                                          context,
                                        ),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                  SizedBox(
                                    height: 36,
                                    child: FilledButton.icon(
                                      key: Key('btn_comprar_${item.id}'),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: !podePagar
                                            ? Colors.grey.shade400
                                            : (recemAdicionado || jaEquipado
                                                  ? const Color(0xFF15803D)
                                                  : const Color(0xFFB45309)),
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                      ),
                                      onPressed: podePagar
                                          ? () => _selecionarItem(
                                              context,
                                              cubit,
                                              item,
                                            )
                                          : null,
                                      icon: Icon(
                                        recemAdicionado || jaEquipado
                                            ? Icons.check_circle_outline_rounded
                                            : (_descontarTibares
                                                  ? Icons
                                                        .shopping_cart_checkout_rounded
                                                  : Icons.add_circle_outline),
                                        size: 16,
                                      ),
                                      label: Text(
                                        !podePagar
                                            ? 'Saldo insuficiente (${_fmtPreco(item.precoTibar)})'
                                            : (jaEquipado
                                                  ? 'Equipado'
                                                  : (recemAdicionado
                                                        ? 'Adicionado ✓'
                                                        : (_descontarTibares &&
                                                                  item.precoTibar >
                                                                      0
                                                              ? 'Comprar (${_fmtPreco(item.precoTibar)})'
                                                              : 'Adicionar / Equipar'))),
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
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
          ),
        );
      },
    );
  }
}
