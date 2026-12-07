import 'dart:math';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:t20_creator/domain/entities/personagem/classe.dart';
import 'package:t20_creator/domain/entities/personagem/classe_do_personagem.dart';
import 'package:t20_creator/domain/entities/personagem/proficiencias.dart';
import 'package:t20_creator/domain/entities/habilidades_complexas/linhagem_arcanista.dart';
import 'package:t20_creator/domain/entities/equipamento/arma.dart';
import 'package:t20_creator/domain/entities/equipamento/protecao.dart';
import 'package:t20_creator/domain/services/ficha_services/regras_carga_service.dart';
import 'package:t20_creator/domain/services/ficha_services/personagem_storage_service.dart';
import '../../../domain/repositories/i_personagem_repository.dart';
import '../../../domain/entities/personagem/atributos.dart';
import '../../../domain/entities/personagem/personagem.dart';
import '../../../domain/services/ficha_services/regras_atributos.dart';
import '../../../domain/entities/personagem/raca.dart';
import '../../../domain/entities/personagem/origem.dart';
import '../../../domain/entities/personagem/poder.dart';
import '../../../domain/entities/personagem/divindade.dart';
import '../../../domain/validators/validador_divindade.dart';
import '../../../domain/services/data_services/call_magias.dart';
import '../../../domain/services/data_services/call_poderes.dart';
import '../../../domain/services/powers_service/aprendizado_magia_service.dart';

// Enum para saber qual método o usuário escolheu nesta etapa
enum MetodoAtributos { nenhum, compra, rolagem }

// Estado expandido
class PersonagemState extends Equatable {
  final Personagem personagem;
  final int etapaAtual; // 0: Atributos, 1: Raça, 2: Classe...
  final MetodoAtributos metodoAtributos; // Controla a UI da etapa 0

  // metodos relacionados a origem
  final Origem? origemSelecionada;
  final List<String> periciasEscolhidasOrigem; // Siglas de perícia selecionadas
  final List<Poder> poderesEscolhidosOrigem; // Poderes selecionados

  // metodos relacionados a divindade e devocao
  final Divindade? divindadeSelecionada;
  final List<Poder> poderesConcedidosSelecionados;
  final TipoEnergia? canalizacaoSelecionada;
  final bool modoEstritoDevocao;

  Poder? get poderConcedidoSelecionado =>
      poderesConcedidosSelecionados.isNotEmpty
      ? poderesConcedidosSelecionados.first
      : null;

  // Mantemos os dados específicos de rolagem aqui também
  final List<int> valoresRolados;
  final Map<String, int> alocacaoIndices;
  final int pontosRestantesCompra;
  final List<String>
  atributosVariaveisRaca; // atributos escolhidos em raças complexas

  // Atributos de pericias
  final List<String> selecoesPericiaClasse; // As escolhas restritas (2)
  final List<String>
  selecoesPericiaInteligencia; // As escolhas livres (Mod. INT)

  // Magias aprendidas na etapa de magias
  final List<String> magiasSelecionadas;

  // Equipamento inicial (Nível 1)
  final Arma? armaSimplesInicial;
  final Arma? armaMarcialInicial;
  final Protecao? armaduraInicial;
  final Protecao? escudoInicial;
  final int? tibaresIniciais;

  PersonagemState({
    required this.personagem,
    this.etapaAtual = 0,
    this.metodoAtributos = MetodoAtributos.nenhum,
    this.origemSelecionada,
    this.periciasEscolhidasOrigem = const [],
    this.poderesEscolhidosOrigem = const [],
    this.divindadeSelecionada,
    List<Poder>? poderesConcedidosSelecionados,
    Poder? poderConcedidoSelecionado,
    this.canalizacaoSelecionada,
    this.modoEstritoDevocao = true,
    this.valoresRolados = const [],
    this.alocacaoIndices = const {},
    this.pontosRestantesCompra = 10,
    this.atributosVariaveisRaca = const [],
    this.selecoesPericiaClasse = const [],
    this.selecoesPericiaInteligencia = const [],
    this.magiasSelecionadas = const [],
    this.armaSimplesInicial,
    this.armaMarcialInicial,
    this.armaduraInicial,
    this.escudoInicial,
    this.tibaresIniciais,
  }) : poderesConcedidosSelecionados =
           poderesConcedidosSelecionados ??
           (poderConcedidoSelecionado != null
               ? [poderConcedidoSelecionado]
               : const []);

  int get metaBeneficiosOrigem {
    if (origemSelecionada == null) return 2;
    final alvo = origemSelecionada!.qtdBeneficiosEscolha;
    final opcoesDisponiveis =
        origemSelecionada!.periciasOpcoes.length +
        origemSelecionada!.poderesGeraisOpcoes.length +
        (origemSelecionada!.poderUnico.key.isNotEmpty ? 1 : 0);
    return opcoesDisponiveis < alvo ? opcoesDisponiveis : alvo;
  }

  int get totalBeneficiosOrigem =>
      periciasEscolhidasOrigem.length + poderesEscolhidosOrigem.length;

  bool get ehGolem => personagem.raca?.id.toLowerCase() == 'golem';

  bool get concluiuOrigem =>
      ehGolem ||
      (origemSelecionada != null &&
          totalBeneficiosOrigem == metaBeneficiosOrigem);

  Set<String> get todasPericiasTreinadasAteOrigem {
    final fixas = personagem.classes.isNotEmpty
        ? personagem.classes[0].classeDefinicao.periciasFixas
        : const <String>[];
    final exclusivas = personagem.classes.isNotEmpty
        ? personagem.classes[0].periciasExclusivasEscolhidas.values
        : const <String>[];
    final hooks = personagem.escolhasHooks;
    final periciasHooks = <String>[
      for (final k in const [
        'versatil_pericia_1',
        'versatil_pericia_2',
        'memoria_postuma_pericia',
        'hibrido_pericia',
      ])
        if (hooks[k] is String && (hooks[k] as String).isNotEmpty)
          (hooks[k] as String).trim().toUpperCase(),
      if (personagem.classes.isNotEmpty &&
          personagem.classes[0].linhagemEscolhida is LinhagemFeerica)
        'ENGANACAO',
    ];
    return {
      ...personagem.periciasTreinadas,
      ...periciasHooks,
      ...selecoesPericiaClasse,
      ...selecoesPericiaInteligencia,
      ...fixas,
      ...exclusivas,
    };
  }

  bool periciaJaTreinada(String sigla) =>
      todasPericiasTreinadasAteOrigem.contains(sigla);

  int get cotaPoderesConcedidos {
    if (divindadeSelecionada?.ehDevocaoSemPoderConcedido ?? false) return 0;
    return ValidadorDivindade.ehDevotoFiel(personagem) ? 2 : 1;
  }

  bool get etapaDivindadeConcluida {
    final precisaDevocao = ValidadorDivindade.exigeDevocao(
      personagem,
      modoEstrito: modoEstritoDevocao,
    );

    // Se não escolheu divindade (Não Devoto)
    if (divindadeSelecionada == null) {
      return !precisaDevocao;
    }

    // Valida elegibilidade com base na classe/regras
    final elegibilidade = ValidadorDivindade.validarElegibilidade(
      personagem: personagem,
      divindade: divindadeSelecionada,
      modoEstrito: modoEstritoDevocao,
    );
    if (!elegibilidade.ehElegivel) return false;

    // Se a divindade permite qualquer canalização, exige escolha expressa
    if (divindadeSelecionada!.canalizacaoPermitida ==
        CanalizacaoOpcao.qualquer) {
      if (canalizacaoSelecionada == null) return false;
    }

    // Devoto Fiel (Clérigo, Druida, Paladino) escolhe 2 poderes; Devoto Comum escolhe 1
    return poderesConcedidosSelecionados.length == cotaPoderesConcedidos;
  }

  // --- REGRAS E CONCLUSÃO DE MAGIAS INICIAIS ---
  RegrasConjuracaoClasse get regrasConjuracao {
    if (personagem.classes.isEmpty) {
      return const RegrasConjuracaoClasse(isConjurador: false);
    }
    final classeAtual = personagem.classes[0];
    return AprendizadoMagiaService.obterRegrasIniciais(
      classeAtual.classeDefinicao.idClasse,
      caminhoId: classeAtual.caminhoEscolhido?.nome,
    );
  }

  bool get concluiuMagias {
    final regras = regrasConjuracao;
    if (!regras.isConjurador) return true;
    return magiasSelecionadas.length == regras.qtdMagiasIniciais;
  }

  // Getters para Equipamento Inicial e Carga
  OpcoesArmasIniciais get opcoesArmasIniciais =>
      RegrasCargaService.obterArmasIniciaisDisponiveis(personagem);

  OpcoesProtecoesIniciais get opcoesProtecoesIniciais =>
      RegrasCargaService.obterProtecoesIniciaisDisponiveis(personagem);

  StatusCarga get statusCarga {
    final armasAtuais = <Arma>[...personagem.armas];
    if (armaSimplesInicial != null &&
        !armasAtuais.any((a) => a.key == armaSimplesInicial!.key)) {
      armasAtuais.add(armaSimplesInicial!);
    }
    if (armaMarcialInicial != null &&
        !armasAtuais.any((a) => a.key == armaMarcialInicial!.key)) {
      armasAtuais.add(armaMarcialInicial!);
    }

    final itensAtuais = List<String>.from(personagem.itensInventario);
    const kitPadrao = ['Mochila', 'Saco de Dormir', 'Traje de Viajante'];
    for (final item in kitPadrao) {
      if (!itensAtuais.contains(item)) {
        itensAtuais.add(item);
      }
    }

    final armaduraAtual = armaduraInicial ?? personagem.armaduraEquipada;
    final escudoAtual = escudoInicial ?? personagem.escudoEquipado;

    final limite = personagem.limiteCarga;
    final atual = RegrasCargaService.calcularEspacosOcupados(
      armas: armasAtuais,
      itensInventario: itensAtuais,
      armadura: armaduraAtual,
      escudo: escudoAtual,
    );

    return StatusCarga(
      cargaAtual: atual,
      limiteCarga: limite,
      sobrecarregado: atual > limite,
      espacosRestantes: limite - atual,
    );
  }

  bool get concluiuEquipamentoInicial {
    if (armaSimplesInicial == null) return false;
    if (personagem.temProficienciaMarcial && armaMarcialInicial == null) {
      return false;
    }
    // Arcanistas e Golens (Chassi) não vestem armadura inicial por regra. Outras classes escolhem 1 armadura.
    if (!personagem.ehArcanista &&
        !personagem.ehGolem &&
        armaduraInicial == null) {
      return false;
    }
    return true;
  }

  bool _hookVazio(String chave) {
    final v = personagem.escolhasHooks[chave];
    return v is! String || v.trim().isEmpty;
  }

  bool get classeExigeEscolasMagia {
    if (personagem.classes.isEmpty) return false;
    final id = personagem.classes[0].classeDefinicao.idClasse.toLowerCase();
    return id == 'bardo' || id == 'druida';
  }

  List<String> get escolasMagiaEscolhidas {
    final raw = personagem.escolhasHooks['escolas_magia_classe'];
    if (raw is List) return raw.map((e) => e.toString()).toList();
    return const [];
  }

  /// Retorna a mensagem de pendência da [etapa] atual segundo as regras do T20 JdA,
  /// ou `null` quando a etapa está completa e pronta para avançar.
  String? validarEtapa(int etapa) {
    switch (etapa) {
      case 0:
        final r = personagem.raca;
        if (r == null) return 'Escolha uma raça para avançar.';
        if (r.ehFlexivel && atributosVariaveisRaca.length < 3) {
          return 'Escolha +1 em 3 atributos para ${r.nome} (${atributosVariaveisRaca.length}/3).';
        }
        final rid = r.id.toLowerCase();
        switch (rid) {
          case 'humano':
            if (_hookVazio('versatil_pericia_1') ||
                (_hookVazio('versatil_pericia_2') &&
                    _hookVazio('versatil_poder'))) {
              return 'Complete Versátil (Humano): 1 perícia + 2ª perícia ou 1 Poder Geral.';
            }
          case 'lefou':
            final totalDef =
                personagem.periciasDeformidadeLefou.length +
                (personagem.poderTormentaDeformidade != null ? 1 : 0);
            if (totalDef < 2) {
              return 'Complete Deformidade (Lefou): escolha 2 perícias (+2) ou 1 perícia + 1 Poder da Tormenta ($totalDef/2).';
            }
          case 'osteon':
            if (_hookVazio('memoria_postuma_pericia') &&
                _hookVazio('memoria_postuma_poder') &&
                _hookVazio('memoria_postuma_habilidade')) {
              return 'Escolha o benefício de Memória Póstuma (Osteon): perícia, Poder Geral ou habilidade racial.';
            }
          case 'golem':
            if (_hookVazio('golem_fonte_elemental') ||
                _hookVazio('golem_proposito_poder')) {
              return 'Complete Golem: escolha a Fonte Elemental e 1 Poder Geral (Propósito de Criação).';
            }
          case 'kliren':
            if (_hookVazio('hibrido_pericia')) {
              return 'Escolha 1 perícia treinada extra de Híbrido (Kliren).';
            }
          case 'qareen':
            if (_hookVazio('qareen_elemento') ||
                _hookVazio('qareen_tatuagem_magia')) {
              return 'Complete Qareen: escolha o elemento (RD 10) e 1 magia de Tatuagem Mística.';
            }
          case 'silfide':
            final mags = (personagem.escolhasHooks['silfide_magias'] as List?) ?? const [];
            if (mags.length < 2) {
              return 'Escolha 2 magias para Magia das Fadas (Sílfide) (${mags.length}/2).';
            }
          case 'sereia_tritao':
            final mags = (personagem.escolhasHooks['sereia_magias'] as List?) ?? const [];
            if (mags.length < 2) {
              return 'Escolha 2 magias para Canção dos Mares (Sereia/Tritão) (${mags.length}/2).';
            }
        }
        return null;
      case 1:
        if (personagem.classes.isEmpty) return 'Escolha uma classe para avançar.';
        final c = personagem.classes[0];
        if (c.classeDefinicao.caminhosNivel1.isNotEmpty) {
          if (c.caminhoEscolhido == null) {
            return 'Escolha o caminho de ${c.classeDefinicao.nome} antes de avançar.';
          }
          if (c.caminhoEscolhido!.nome == 'Feiticeiro') {
            if (c.linhagemEscolhida == null) {
              return 'Escolha a Linhagem Sobrenatural do Feiticeiro.';
            }
            if (c.linhagemEscolhida is LinhagemRubra &&
                _hookVazio('linhagem_rubra_poder')) {
              return 'Escolha 1 Poder da Tormenta para a Linhagem Rubra.';
            }
            if (c.linhagemEscolhida is LinhagemFeerica &&
                _hookVazio('linhagem_feerica_magia')) {
              return 'Escolha 1 magia de Encantamento ou Ilusão para a Linhagem Feérica.';
            }
          }
        }
        if (classeExigeEscolasMagia && escolasMagiaEscolhidas.length < 3) {
          return 'Escolha 3 escolas de magia para ${c.classeDefinicao.nome} (${escolasMagiaEscolhidas.length}/3).';
        }
        return null;
      case 2:
        if (metodoAtributos == MetodoAtributos.compra) {
          if (pontosRestantesCompra != 0) {
            return 'Distribua todos os 10 pontos de atributos (restam $pontosRestantesCompra).';
          }
          return null;
        }
        if (metodoAtributos == MetodoAtributos.rolagem) {
          if (alocacaoIndices.length < 6) {
            return 'Aloque todos os 6 valores rolados nos atributos (${alocacaoIndices.length}/6).';
          }
          return null;
        }
        return 'Escolha o método de atributos (Compra de Pontos ou Rolagem).';
      case 3:
        if (ehGolem) return null;
        if (origemSelecionada == null) return 'Escolha uma origem para avançar.';
        if (!concluiuOrigem) {
          return 'Escolha os benefícios da origem ($totalBeneficiosOrigem/$metaBeneficiosOrigem).';
        }
        return null;
      case 4:
        if (!etapaDivindadeConcluida) {
          return 'Complete a etapa de Divindade e poderes concedidos.';
        }
        if (poderesConcedidosSelecionados.any(
              (p) => p.key.toLowerCase() == 'conhecimento_enciclopedico',
            ) &&
            (_hookVazio('conhecimento_enciclopedico_1') ||
                _hookVazio('conhecimento_enciclopedico_2'))) {
          return 'Escolha as 2 perícias de Conhecimento Enciclopédico.';
        }
        if (poderesConcedidosSelecionados.any(
              (p) => p.key.toLowerCase() == 'centelha_magica',
            ) &&
            _hookVazio('centelha_magica')) {
          return 'Escolha 1 magia de 1º círculo para Centelha Mágica.';
        }
        return null;
      case 5:
        if (personagem.classes.isEmpty) return 'Escolha uma classe primeiro.';
        final c = personagem.classes[0];
        final def = c.classeDefinicao;
        if (def.periciasEscolhaExclusiva.isNotEmpty &&
            c.periciasExclusivasEscolhidas.length <
                def.periciasEscolhaExclusiva.length) {
          return 'Escolha a perícia obrigatória da classe (ex.: Luta ou Pontaria).';
        }
        if (selecoesPericiaClasse.length < def.qtdPericiasEscolha) {
          return 'Escolha todas as perícias da classe (${selecoesPericiaClasse.length}/${def.qtdPericiasEscolha}).';
        }
        final modInt = personagem.getValorFinal('INT');
        final limiteInt = modInt > 0 ? modInt : 0;
        if (selecoesPericiaInteligencia.length != limiteInt) {
          return 'Ajuste as perícias extras por Inteligência (${selecoesPericiaInteligencia.length}/$limiteInt).';
        }
        return null;
      case 6:
        if (!concluiuEquipamentoInicial) {
          return 'Escolha suas armas e armadura iniciais antes de avançar.';
        }
        return null;
      case 7:
        if (!concluiuMagias) {
          return 'Escolha todas as magias iniciais (${magiasSelecionadas.length}/${regrasConjuracao.qtdMagiasIniciais}).';
        }
        return null;
      default:
        return null;
    }
  }

  // CopyWith para facilitar atualizações
  PersonagemState copyWith({
    Personagem? personagem,
    int? etapaAtual,
    MetodoAtributos? metodoAtributos,
    Origem? origemSelecionada,
    List<String>? periciasEscolhidasOrigem,
    List<Poder>? poderesEscolhidosOrigem,
    Divindade? divindadeSelecionada,
    List<Poder>? poderesConcedidosSelecionados,
    Poder? poderConcedidoSelecionado,
    TipoEnergia? canalizacaoSelecionada,
    bool anularCanalizacao = false,
    bool? modoEstritoDevocao,
    bool anularDivindade = false,
    List<int>? valoresRolados,
    Map<String, int>? alocacaoIndices,
    int? pontosRestantesCompra,
    List<String>? atributosVariaveisRaca,
    List<String>? selecoesPericiaClasse,
    List<String>? selecoesPericiaInteligencia,
    List<String>? magiasSelecionadas,
    Arma? armaSimplesInicial,
    bool anularArmaSimples = false,
    Arma? armaMarcialInicial,
    bool anularArmaMarcial = false,
    Protecao? armaduraInicial,
    bool anularArmadura = false,
    Protecao? escudoInicial,
    bool anularEscudo = false,
    int? tibaresIniciais,
  }) {
    return PersonagemState(
      personagem: personagem ?? this.personagem,
      etapaAtual: etapaAtual ?? this.etapaAtual,
      metodoAtributos: metodoAtributos ?? this.metodoAtributos,
      origemSelecionada: origemSelecionada ?? this.origemSelecionada,
      periciasEscolhidasOrigem:
          periciasEscolhidasOrigem ?? this.periciasEscolhidasOrigem,
      poderesEscolhidosOrigem:
          poderesEscolhidosOrigem ?? this.poderesEscolhidosOrigem,
      divindadeSelecionada: anularDivindade
          ? null
          : (divindadeSelecionada ?? this.divindadeSelecionada),
      poderesConcedidosSelecionados: anularDivindade
          ? const []
          : (poderesConcedidosSelecionados ??
                (poderConcedidoSelecionado != null
                    ? [poderConcedidoSelecionado]
                    : this.poderesConcedidosSelecionados)),
      canalizacaoSelecionada: (anularDivindade || anularCanalizacao)
          ? null
          : (canalizacaoSelecionada ?? this.canalizacaoSelecionada),
      modoEstritoDevocao: modoEstritoDevocao ?? this.modoEstritoDevocao,
      valoresRolados: valoresRolados ?? this.valoresRolados,
      alocacaoIndices: alocacaoIndices ?? this.alocacaoIndices,
      pontosRestantesCompra:
          pontosRestantesCompra ?? this.pontosRestantesCompra,
      atributosVariaveisRaca:
          atributosVariaveisRaca ?? this.atributosVariaveisRaca,
      selecoesPericiaClasse:
          selecoesPericiaClasse ?? this.selecoesPericiaClasse,
      selecoesPericiaInteligencia:
          selecoesPericiaInteligencia ?? this.selecoesPericiaInteligencia,
      magiasSelecionadas: magiasSelecionadas ?? this.magiasSelecionadas,
      armaSimplesInicial: anularArmaSimples
          ? null
          : (armaSimplesInicial ?? this.armaSimplesInicial),
      armaMarcialInicial: anularArmaMarcial
          ? null
          : (armaMarcialInicial ?? this.armaMarcialInicial),
      armaduraInicial: anularArmadura
          ? null
          : (armaduraInicial ?? this.armaduraInicial),
      escudoInicial: anularEscudo
          ? null
          : (escudoInicial ?? this.escudoInicial),
      tibaresIniciais: tibaresIniciais ?? this.tibaresIniciais,
    );
  }

  @override
  List<Object?> get props => [
    personagem,
    etapaAtual,
    metodoAtributos,
    origemSelecionada,
    periciasEscolhidasOrigem,
    poderesEscolhidosOrigem,
    divindadeSelecionada,
    poderesConcedidosSelecionados,
    canalizacaoSelecionada,
    modoEstritoDevocao,
    valoresRolados,
    alocacaoIndices,
    pontosRestantesCompra,
    atributosVariaveisRaca,
    selecoesPericiaClasse,
    selecoesPericiaInteligencia,
    magiasSelecionadas,
    armaSimplesInicial,
    armaMarcialInicial,
    armaduraInicial,
    escudoInicial,
    tibaresIniciais,
  ];
}

class PersonagemCubit extends Cubit<PersonagemState> {
  final IPersonagemRepository _repository;

  PersonagemCubit({IPersonagemRepository? repository})
    : _repository = repository ?? const PersonagemStorageService(),
      super(PersonagemState(personagem: Personagem.inicial()));

  // --- CONTROLE DE FLUXO (WIZARD) ---

  //  reset de criação de personagem
  void resetarCriacao() {
    emit(
      PersonagemState(personagem: Personagem.inicial()),
    ); // Zera tudo para o estado original
  }

  static Map<String, Atributo> _atributosZerados() => {
    'FOR': const Atributo(nome: 'Força', valor: 0),
    'DES': const Atributo(nome: 'Destreza', valor: 0),
    'CON': const Atributo(nome: 'Constituição', valor: 0),
    'INT': const Atributo(nome: 'Inteligência', valor: 0),
    'SAB': const Atributo(nome: 'Sabedoria', valor: 0),
    'CAR': const Atributo(nome: 'Carisma', valor: 0),
  };

  void escolherMetodoAtributos(MetodoAtributos metodo) {
    // Reseta apenas os atributos base preservando Raça, Classe e escolhas anteriores
    emit(
      state.copyWith(
        metodoAtributos: metodo,
        personagem: state.personagem.copyWith(atributos: _atributosZerados()),
        pontosRestantesCompra: 10,
        valoresRolados: [],
        alocacaoIndices: {},
      ),
    );
  }

  /// Atualiza uma escolha de hook racial/classe/divindade (ex.: Versátil, Memória Póstuma, Propósito de Criação).
  void atualizarEscolhaHook(String chave, dynamic valor) {
    final novosHooks = Map<String, dynamic>.from(state.personagem.escolhasHooks);
    if (valor == null || (valor is String && valor.isEmpty)) {
      novosHooks.remove(chave);
    } else {
      novosHooks[chave] = valor;
    }
    emit(
      state.copyWith(
        personagem: state.personagem.copyWith(escolhasHooks: novosHooks),
      ),
    );
  }

  /// Ordem canônica T20 JdA:
  /// 0: Raça → 1: Classe → 2: Atributos → 3: Origem → 4: Divindade → 5: Perícias → 6: Equipamento → 7: Magias → 8: Finalização
  void avancarEtapa() {
    if (state.etapaAtual == 0) {
      consolidarRaca();
    } else if (state.etapaAtual == 1) {
      consolidarClasse();
    } else if (state.etapaAtual == 3) {
      consolidarOrigem();
    } else if (state.etapaAtual == 4) {
      consolidarDivindade();
    } else if (state.etapaAtual == 5) {
      consolidarPericias();
    } else if (state.etapaAtual == 6) {
      consolidarEquipamentoInicial();
    } else if (state.etapaAtual == 7) {
      consolidarMagias();
    }
    // Golem não possui Origem (etapa 3): pula direto da etapa 2 (Atributos) para a 4 (Divindade)
    var proximaEtapa = state.etapaAtual + 1;
    if (proximaEtapa == 3 && state.ehGolem) {
      proximaEtapa = 4;
    }
    emit(state.copyWith(etapaAtual: proximaEtapa));
  }

  void voltarEtapa() {
    if (state.etapaAtual == 2 && state.metodoAtributos != MetodoAtributos.nenhum) {
      escolherMetodoAtributos(MetodoAtributos.nenhum);
      return;
    }
    if (state.etapaAtual >= 1) {
      var anterior = state.etapaAtual - 1;
      if (anterior == 3 && state.ehGolem) {
        anterior = 2;
      }
      emit(state.copyWith(etapaAtual: anterior));
    }
  }

  /// Consolida poderes gerais, perícias e magias provenientes de habilidades raciais (Versátil, Memória Póstuma,
  /// Propósito de Criação, Híbrido, Tatuagem Mística, Magia das Fadas, Canção dos Mares).
  void consolidarRaca() {
    final hooks = state.personagem.escolhasHooks;
    final poderes = List<Poder>.from(state.personagem.poderesGerais);
    final pericias = List<String>.from(state.personagem.periciasTreinadas);
    final magias = List<String>.from(state.personagem.magiasConhecidas);

    void addPoderPorId(dynamic rawId) {
      if (rawId is! String || rawId.isEmpty) return;
      final pod =
          BancoDePoderesGerais.getByKey(rawId) ?? BancoDePoderes.getByKey(rawId);
      if (pod != null &&
          !poderes.any((p) => p.key.toLowerCase() == pod.key.toLowerCase())) {
        poderes.add(pod);
      }
    }

    void addPericia(dynamic rawKey) {
      if (rawKey is! String || rawKey.isEmpty) return;
      final k = rawKey.trim().toUpperCase();
      if (!pericias.contains(k)) pericias.add(k);
    }

    void addMagia(dynamic rawId) {
      if (rawId is! String || rawId.isEmpty) return;
      if (!magias.contains(rawId)) magias.add(rawId);
    }

    addPoderPorId(hooks['versatil_poder']);
    addPoderPorId(hooks['memoria_postuma_poder']);
    addPoderPorId(hooks['golem_proposito_poder']);

    addPericia(hooks['versatil_pericia_1']);
    addPericia(hooks['versatil_pericia_2']);
    addPericia(hooks['memoria_postuma_pericia']);
    addPericia(hooks['hibrido_pericia']);

    addMagia(hooks['qareen_tatuagem_magia']);
    for (final k in const ['silfide_magias', 'sereia_magias']) {
      final list = hooks[k];
      if (list is List) {
        for (final m in list) {
          addMagia(m);
        }
      }
    }

    // Magias fixas raciais automáticas (T20 JdA)
    final rId = state.personagem.raca?.id.toLowerCase() ?? '';
    if (rId == 'aggelus' || rId == 'suraggel_aggelus') addMagia('luz');
    if (rId == 'dahllan') addMagia('controlar_plantas');
    if (rId == 'sulfure' || rId == 'suraggel_sulfure') addMagia('escuridao');

    final profsExtras = List<String>.from(state.personagem.proficienciasExtras);
    if (rId == 'kliren' &&
        !profsExtras.any((p) => p.toLowerCase().contains('fogo'))) {
      profsExtras.add('Armas de Fogo');
    }

    emit(
      state.copyWith(
        personagem: state.personagem.copyWith(
          poderesGerais: poderes,
          periciasTreinadas: pericias,
          magiasConhecidas: magias,
          proficienciasExtras: profsExtras,
        ),
      ),
    );
  }

  /// Consolida escolhas de Nível 1 da classe (Linhagem Rubra, Linhagem Feérica).
  void consolidarClasse() {
    final hooks = state.personagem.escolhasHooks;
    final poderes = List<Poder>.from(state.personagem.poderesGerais);
    final pericias = List<String>.from(state.personagem.periciasTreinadas);
    final magias = List<String>.from(state.personagem.magiasConhecidas);
    var alterou = false;

    final linhagem = state.personagem.classes.isNotEmpty
        ? state.personagem.classes[0].linhagemEscolhida
        : null;

    if (linhagem is LinhagemRubra) {
      final rubraId = hooks['linhagem_rubra_poder'];
      if (rubraId is String && rubraId.isNotEmpty) {
        final pod =
            BancoDePoderesGerais.getByKey(rubraId) ??
            BancoDePoderes.getByKey(rubraId);
        if (pod != null &&
            !poderes.any((p) => p.key.toLowerCase() == pod.key.toLowerCase())) {
          poderes.add(pod);
          alterou = true;
        }
      }
    }

    if (linhagem is LinhagemFeerica) {
      if (!pericias.contains('ENGANACAO')) {
        pericias.add('ENGANACAO');
        alterou = true;
      }
      final feericaMagia = hooks['linhagem_feerica_magia'];
      if (feericaMagia is String &&
          feericaMagia.isNotEmpty &&
          !magias.contains(feericaMagia)) {
        magias.add(feericaMagia);
        alterou = true;
      }
    }

    if (alterou) {
      emit(
        state.copyWith(
          personagem: state.personagem.copyWith(
            poderesGerais: poderes,
            periciasTreinadas: pericias,
            magiasConhecidas: magias,
          ),
        ),
      );
    }
  }

  // --- LÓGICA DE ATRIBUTOS (Atualizada para o novo State) ---

  void alterarAtributoCompra(String chave, int delta) {
    final atualValor = state.personagem.atributos[chave]!.valor;
    final novoValor = atualValor + delta;

    if (!RegrasAtributos.valorEhValidoParaCompra(novoValor)) return;

    final custoAtual = RegrasAtributos.custoPontos[atualValor]!;
    final custoNovo = RegrasAtributos.custoPontos[novoValor]!;
    final diferenca = custoNovo - custoAtual;

    if (state.pontosRestantesCompra - diferenca < 0) return;

    final novoPersonagem = _atualizarPersonagem(chave, novoValor);
    final novoModInt = novoPersonagem.getValorFinal('INT');
    final novoLimiteInt = novoModInt > 0 ? novoModInt : 0;
    final periciasIntAparadas =
        state.selecoesPericiaInteligencia.length > novoLimiteInt
        ? state.selecoesPericiaInteligencia.sublist(0, novoLimiteInt)
        : state.selecoesPericiaInteligencia;

    emit(
      state.copyWith(
        personagem: novoPersonagem,
        pontosRestantesCompra: state.pontosRestantesCompra - diferenca,
        selecoesPericiaInteligencia: periciasIntAparadas,
      ),
    );
  }

  void rolarDados() {
    final valores = RegrasAtributos.gerarKitRolagem();
    valores.sort((a, b) => b.compareTo(a));

    emit(
      state.copyWith(
        valoresRolados: valores,
        personagem: state.personagem.copyWith(atributos: _atributosZerados()),
        alocacaoIndices: {}, // Reseta alocação
      ),
    );
  }

  void alocarDado(String atributoKey, int indexDoDado) {
    final valorReal = state.valoresRolados[indexDoDado];
    final novaAlocacao = Map<String, int>.from(state.alocacaoIndices);

    // Remove quem estava usando esse índice antes
    novaAlocacao.removeWhere((key, value) => value == indexDoDado);
    novaAlocacao[atributoKey] = indexDoDado;

    final novoPersonagem = _atualizarPersonagem(atributoKey, valorReal);
    final novoModInt = novoPersonagem.getValorFinal('INT');
    final novoLimiteInt = novoModInt > 0 ? novoModInt : 0;
    final periciasIntAparadas =
        state.selecoesPericiaInteligencia.length > novoLimiteInt
        ? state.selecoesPericiaInteligencia.sublist(0, novoLimiteInt)
        : state.selecoesPericiaInteligencia;

    emit(
      state.copyWith(
        personagem: novoPersonagem,
        alocacaoIndices: novaAlocacao,
        selecoesPericiaInteligencia: periciasIntAparadas,
      ),
    );
  }

  // metodo para auxiliar o map de atributos
  Personagem _atualizarPersonagem(String chave, int valor) {
    final novosAtributos = Map<String, dynamic>.from(
      state.personagem.atributos,
    );

    // muda o valor dentro do map
    if (novosAtributos.containsKey(chave)) {
      novosAtributos[chave] = novosAtributos[chave]!.copyWith(valor: valor);
    }
    // retorna o personagem atualizado
    return state.personagem.copyWith(atributos: novosAtributos.cast());
  }

  // logica de selecionar raca
  // Quando o usuário seleciona a raça e confirma os atributos flexíveis no modal:
  static const Set<String> _chavesHooksRaciais = {
    'versatil_pericia_1',
    'versatil_pericia_2',
    'versatil_poder',
    'memoria_postuma_pericia',
    'memoria_postuma_poder',
    'memoria_postuma_habilidade',
    'golem_fonte_elemental',
    'golem_proposito_poder',
    'hibrido_pericia',
    'kliren_vanguardista_oficio',
    'qareen_elemento',
    'qareen_tatuagem_magia',
    'silfide_magias',
    'sereia_magias',
  };

  void selecionarRaca(
    Raca novaRaca, {
    List<String> atributosVariaveis = const [],
  }) {
    final rIdNovo = novaRaca.id.toLowerCase();
    final rIdAnterior = state.personagem.raca?.id.toLowerCase();
    final mudouDeRaca = rIdAnterior != null && rIdAnterior != rIdNovo;
    final ehLefou = rIdNovo == 'lefou';
    final ehGolem = rIdNovo == 'golem';

    final hooksAtualizados = Map<String, dynamic>.from(
      state.personagem.escolhasHooks,
    );
    if (mudouDeRaca) {
      hooksAtualizados.removeWhere((k, _) => _chavesHooksRaciais.contains(k));
    }

    final atributosEfetivos = !novaRaca.ehFlexivel
        ? const <String>[]
        : (atributosVariaveis.isNotEmpty
              ? atributosVariaveis
              : (mudouDeRaca ? const <String>[] : state.atributosVariaveisRaca));

    final personagemAtualizado = state.personagem.copyWith(
      raca: novaRaca,
      tamanho: novaRaca.tamanhoPadrao,
      atributosVariaveisRaca: atributosEfetivos,
      escolhasHooks: hooksAtualizados,
      periciasDeformidadeLefou: ehLefou
          ? state.personagem.periciasDeformidadeLefou
          : const [],
      anularPoderTormentaDeformidade: !ehLefou,
      anularArmadura: ehGolem,
    );

    emit(
      state.copyWith(
        personagem: personagemAtualizado,
        atributosVariaveisRaca: atributosEfetivos,
        anularArmadura: ehGolem,
      ),
    );
  }

  // Ou caso exista um método separado apenas para atualizar os bônus variáveis:
  void atualizarAtributosVariaveisRaca(List<String> selecionados) {
    final personagemAtualizado = state.personagem.copyWith(
      atributosVariaveisRaca: selecionados,
    );

    emit(
      state.copyWith(
        personagem: personagemAtualizado,
        atributosVariaveisRaca: selecionados,
      ),
    );
  }

  void toggleAtributoRacial(String sigla) {
    final raca = state.personagem.raca;
    if (raca == null || !raca.ehFlexivel) {
      return;
    }

    // Verifica a penalidade de raca
    if (raca.atributosBloqueados.contains(sigla)) {
      return;
    }

    final listaAtual = List<String>.from(state.atributosVariaveisRaca);

    // se já tem, remove. se não tem, adicione.
    if (listaAtual.contains(sigla)) {
      listaAtual.remove(sigla);
    } else {
      if (listaAtual.length < 3) {
        listaAtual.add(sigla);
      }
    }

    final personagemAtualizado = state.personagem.copyWith(
      atributosVariaveisRaca: listaAtual,
    );

    emit(
      state.copyWith(
        personagem: personagemAtualizado,
        atributosVariaveisRaca: listaAtual,
      ),
    );
  }

  // --- DEFORMIDADE DO LEFOU ---
  void togglePericiaDeformidadeLefou(String nomePericia) {
    final raca = state.personagem.raca;
    if (raca == null || raca.id.toLowerCase() != 'lefou') return;

    final maxPericias = state.personagem.poderTormentaDeformidade != null
        ? 1
        : 2;
    final atuais = List<String>.from(state.personagem.periciasDeformidadeLefou);

    if (atuais.contains(nomePericia)) {
      atuais.remove(nomePericia);
    } else {
      if (atuais.length < maxPericias) {
        atuais.add(nomePericia);
      } else if (maxPericias == 1) {
        atuais
          ..clear()
          ..add(nomePericia);
      }
    }

    emit(
      state.copyWith(
        personagem: state.personagem.copyWith(periciasDeformidadeLefou: atuais),
      ),
    );
  }

  void selecionarPoderTormentaDeformidade(Poder? poder) {
    final raca = state.personagem.raca;
    if (raca == null || raca.id.toLowerCase() != 'lefou') return;

    final periciasAtuais = List<String>.from(
      state.personagem.periciasDeformidadeLefou,
    );
    if (poder != null && periciasAtuais.length > 1) {
      periciasAtuais.removeRange(1, periciasAtuais.length);
    }

    emit(
      state.copyWith(
        personagem: state.personagem.copyWith(
          periciasDeformidadeLefou: periciasAtuais,
          poderTormentaDeformidade: poder,
          anularPoderTormentaDeformidade: poder == null,
        ),
      ),
    );
  }

  // Vamos começar a logica de seleção de classe

  void selecionarClasse(Classe classeDefinicao) {
    final classeAnterior = state.personagem.classes.isNotEmpty
        ? state.personagem.classes[0].classeDefinicao
        : null;
    final mudouDeClasse =
        classeAnterior != null &&
        classeAnterior.idClasse != classeDefinicao.idClasse;

    // Cria a instância da classe no Nível 1
    final novaClasse = ClasseDoPersonagem(
      classeDefinicao: classeDefinicao,
      nivel: 1,
    );

    if (mudouDeClasse) {
      final temProfMarcial = classeDefinicao.proficiencias.contains(
        TipoProficiencia.armasMarciais,
      );
      final ehArcanista = classeDefinicao.idClasse.toLowerCase() == 'arcanista';
      final temProfEscudo = classeDefinicao.proficiencias.contains(
        TipoProficiencia.escudos,
      );

      final novasArmas = List<Arma>.from(state.personagem.armas);
      if (!temProfMarcial) {
        novasArmas.removeWhere(
          (a) => a.proficiencia == ProficienciaArma.marcial,
        );
      }

      // Preserva perícias e magias vindas de Raça, Origem e Divindade (remove apenas as da classe anterior)
      final periciasPreviasDaClasse = <String>{
        ...classeAnterior.periciasFixas.map((e) => e.toUpperCase()),
        ...state.personagem.classes[0].periciasExclusivasEscolhidas.values.map(
          (e) => e.toUpperCase(),
        ),
        ...state.selecoesPericiaClasse.map((e) => e.toUpperCase()),
        ...state.selecoesPericiaInteligencia.map((e) => e.toUpperCase()),
      };
      final periciasPreservadas = state.personagem.periciasTreinadas
          .where((k) => !periciasPreviasDaClasse.contains(k.toUpperCase()))
          .toList();
      final magiasPreservadas = state.personagem.magiasConhecidas
          .where((id) => !state.magiasSelecionadas.contains(id))
          .toList();

      final hooksAtualizados = Map<String, dynamic>.from(
        state.personagem.escolhasHooks,
      )
        ..remove('escolas_magia_classe')
        ..remove('linhagem_rubra_poder')
        ..remove('linhagem_feerica_magia');

      final novoPersonagem = state.personagem.copyWith(
        classe_do_personagem: [novaClasse],
        periciasTreinadas: periciasPreservadas,
        magiasConhecidas: magiasPreservadas,
        armas: novasArmas,
        escolhasHooks: hooksAtualizados,
        anularArmadura: ehArcanista,
        anularEscudo: !temProfEscudo,
      );

      final novaCotaDiv = ValidadorDivindade.ehDevotoFiel(novoPersonagem) ? 2 : 1;
      final poderesDivAjustados =
          state.poderesConcedidosSelecionados.length > novaCotaDiv
          ? state.poderesConcedidosSelecionados.sublist(0, novaCotaDiv)
          : state.poderesConcedidosSelecionados;

      emit(
        state.copyWith(
          personagem: novoPersonagem,
          poderesConcedidosSelecionados: poderesDivAjustados,
          selecoesPericiaClasse: const [],
          selecoesPericiaInteligencia: const [],
          magiasSelecionadas: const [],
          anularArmaMarcial: !temProfMarcial,
          anularArmadura: ehArcanista,
          anularEscudo: !temProfEscudo,
        ),
      );
    } else {
      // Como estamos na criação do personagem, esta será a classe principal (índice 0)
      final novoPersonagem = state.personagem.copyWith(
        classe_do_personagem: [novaClasse],
      );
      emit(state.copyWith(personagem: novoPersonagem));
    }
  }

  // para classes com subclasses/caminhos
  void selecionarCaminhoDaClasse(CaminhoDeClasse caminho) {
    if (state.personagem.classes.isEmpty) return;

    // Pega a classe atual e atualiza com o caminho escolhido
    final classeAtual = state.personagem.classes[0];
    final mudouCaminho = classeAtual.caminhoEscolhido?.nome != caminho.nome;
    final classeAtualizada = classeAtual.copyWith(
      caminhoEscolhido: caminho,
      anularLinhagem: mudouCaminho,
    );

    final magiasPreservadas = mudouCaminho
        ? state.personagem.magiasConhecidas
              .where((id) => !state.magiasSelecionadas.contains(id))
              .toList()
        : state.personagem.magiasConhecidas;

    final hooksAtualizados = mudouCaminho
        ? (Map<String, dynamic>.from(state.personagem.escolhasHooks)
            ..remove('linhagem_rubra_poder')
            ..remove('linhagem_feerica_magia'))
        : state.personagem.escolhasHooks;

    final novoPersonagem = state.personagem.copyWith(
      classe_do_personagem: [classeAtualizada],
      magiasConhecidas: magiasPreservadas,
      escolhasHooks: hooksAtualizados,
    );
    emit(
      state.copyWith(
        personagem: novoPersonagem,
        magiasSelecionadas: mudouCaminho ? const [] : state.magiasSelecionadas,
      ),
    );
  }

  // Seleção de linhagem de feiticeiro - classe mais complexa
  void selecionarLinhagem(Linhagem linhagem) {
    if (state.personagem.classes.isEmpty) return;

    final classeAtual = state.personagem.classes[0];
    final hooksAtualizados = Map<String, dynamic>.from(
      state.personagem.escolhasHooks,
    );
    if (linhagem is! LinhagemRubra) {
      hooksAtualizados.remove('linhagem_rubra_poder');
    }
    if (linhagem is! LinhagemFeerica) {
      hooksAtualizados.remove('linhagem_feerica_magia');
    }

    // Atualiza a classe com a linhagem escolhida
    final classeAtualizada = classeAtual.copyWith(linhagemEscolhida: linhagem);

    final novoPersonagem = state.personagem.copyWith(
      classe_do_personagem: [classeAtualizada],
      escolhasHooks: hooksAtualizados,
    );
    emit(state.copyWith(personagem: novoPersonagem));
  }

  // estapas de pericias
  void togglePericiaClasse(String siglaPericia) {
    if (state.personagem.classes.isEmpty) return;

    final classeAtual = state.personagem.classes[0];
    final classe = classeAtual.classeDefinicao;
    final upper = siglaPericia.trim().toUpperCase();

    // 1. Bloqueia se já for fixa, exclusiva, ou já treinada na Raça/Origem/Divindade
    if (classe.periciasFixas.any((p) => p.toUpperCase() == upper)) return;
    if (classeAtual.periciasExclusivasEscolhidas.values.any(
      (p) => p.toUpperCase() == upper,
    )) {
      return;
    }
    if (state.personagem.periciasTreinadas.any((p) => p.toUpperCase() == upper) &&
        !state.selecoesPericiaClasse.contains(siglaPericia)) {
      return;
    }

    // 2. Bloqueia se já escolheu essa perícia na lista de Inteligência
    if (state.selecoesPericiaInteligencia.contains(siglaPericia)) return;

    final listaAtual = List<String>.from(state.selecoesPericiaClasse);

    // 3. Marca/Desmarca com limite
    if (listaAtual.contains(siglaPericia)) {
      listaAtual.remove(siglaPericia);
    } else {
      if (listaAtual.length < classe.qtdPericiasEscolha) {
        listaAtual.add(siglaPericia);
      }
    }

    emit(state.copyWith(selecoesPericiaClasse: listaAtual));
  }

  void togglePericiaInteligencia(String siglaPericia) {
    if (state.personagem.classes.isEmpty) return;

    final classeAtual = state.personagem.classes[0];
    final classe = classeAtual.classeDefinicao;
    final upper = siglaPericia.trim().toUpperCase();

    // 1. Bloqueia se já for fixa, exclusiva, ou já treinada na Raça/Origem/Divindade
    if (classe.periciasFixas.any((p) => p.toUpperCase() == upper)) return;
    if (classeAtual.periciasExclusivasEscolhidas.values.any(
      (p) => p.toUpperCase() == upper,
    )) {
      return;
    }
    if (state.personagem.periciasTreinadas.any((p) => p.toUpperCase() == upper) &&
        !state.selecoesPericiaInteligencia.contains(siglaPericia)) {
      return;
    }

    // 2. Bloqueia se já escolheu essa perícia na lista da Classe
    if (state.selecoesPericiaClasse.contains(siglaPericia)) return;

    // 3. Calcula o limite de INT (Mínimo de 0, caso o jogador tenha INT negativa)
    final modificadorInt = state.personagem.getValorFinal('INT');
    final limiteInteligencia = modificadorInt > 0 ? modificadorInt : 0;

    final listaAtual = List<String>.from(state.selecoesPericiaInteligencia);

    // 4. Marca/Desmarca com limite
    if (listaAtual.contains(siglaPericia)) {
      listaAtual.remove(siglaPericia);
    } else {
      if (listaAtual.length < limiteInteligencia) {
        listaAtual.add(siglaPericia);
      }
    }

    emit(state.copyWith(selecoesPericiaInteligencia: listaAtual));
  }

  /// Seleciona uma perícia obrigatória exclusiva da classe (ex.: Luta ou Pontaria do Guerreiro).
  void selecionarPericiaExclusiva(int grupoIndex, String sigla) {
    if (state.personagem.classes.isEmpty) return;
    final classeAtual = state.personagem.classes[0];
    final novasExclusivas = Map<String, String>.from(
      classeAtual.periciasExclusivasEscolhidas,
    );
    novasExclusivas['grupo_$grupoIndex'] = sigla.trim().toUpperCase();
    final classeAtualizada = classeAtual.copyWith(
      periciasExclusivasEscolhidas: novasExclusivas,
    );
    emit(
      state.copyWith(
        personagem: state.personagem.copyWith(
          classe_do_personagem: [classeAtualizada],
        ),
      ),
    );
  }

  // Quando o jogador clicar em "Próximo" na tela de perícias, mescla sem sobrescrever
  // perícias já ganhas na Raça, Origem ou Divindade.
  void consolidarPericias() {
    if (state.personagem.classes.isEmpty) return;

    final classeAtual = state.personagem.classes[0];
    final classe = classeAtual.classeDefinicao;

    final todasPericias = <String>{
      ...state.personagem.periciasTreinadas,
      ...classe.periciasFixas,
      ...classeAtual.periciasExclusivasEscolhidas.values,
      ...state.selecoesPericiaClasse,
      ...state.selecoesPericiaInteligencia,
    }.toList();

    final novoPersonagem = state.personagem.copyWith(
      periciasTreinadas: todasPericias,
    );
    emit(state.copyWith(personagem: novoPersonagem));
  }

  // --- MÉTODOS DE ORIGEM ---

  void selecionarOrigem(Origem origem) {
    emit(
      state.copyWith(
        origemSelecionada: origem,
        periciasEscolhidasOrigem: const [],
        poderesEscolhidosOrigem: const [],
      ),
    );
  }

  void togglePericiaOrigem(String siglaPericia) {
    if (state.periciaJaTreinada(siglaPericia) &&
        !state.periciasEscolhidasOrigem.contains(siglaPericia)) {
      return;
    }
    final pericias = List<String>.from(state.periciasEscolhidasOrigem);
    if (pericias.contains(siglaPericia)) {
      pericias.remove(siglaPericia);
    } else {
      if (state.totalBeneficiosOrigem < state.metaBeneficiosOrigem) {
        pericias.add(siglaPericia);
      }
    }
    emit(state.copyWith(periciasEscolhidasOrigem: pericias));
  }

  void togglePoderOrigem(Poder poder) {
    final poderes = List<Poder>.from(state.poderesEscolhidosOrigem);
    final index = poderes.indexWhere((p) => p.key == poder.key);
    if (index >= 0) {
      poderes.removeAt(index);
    } else {
      if (state.totalBeneficiosOrigem < state.metaBeneficiosOrigem) {
        poderes.add(poder);
      }
    }
    emit(state.copyWith(poderesEscolhidosOrigem: poderes));
  }

  void consolidarOrigem() {
    if (state.ehGolem || !state.concluiuOrigem || state.origemSelecionada == null) {
      return;
    }

    final novaListaPericias = <String>{
      ...state.personagem.periciasTreinadas,
      ...state.periciasEscolhidasOrigem,
    }.toList();

    // Preserva poderes gerais de Raça/Classe (Versátil, Memória Póstuma, Propósito de Criação, Linhagem Rubra)
    final poderesMesclados = List<Poder>.from(state.personagem.poderesGerais);
    for (final pod in state.poderesEscolhidosOrigem) {
      if (!poderesMesclados.any(
        (p) => p.key.toLowerCase() == pod.key.toLowerCase(),
      )) {
        poderesMesclados.add(pod);
      }
    }

    final itensMesclados = <String>{
      ...state.personagem.itensInventario,
      ...state.origemSelecionada!.itensIniciais,
    }.toList();

    final novoPersonagem = state.personagem.copyWith(
      origem: state.origemSelecionada,
      periciasTreinadas: novaListaPericias,
      poderesGerais: poderesMesclados,
      itensInventario: itensMesclados,
    );
    emit(state.copyWith(personagem: novoPersonagem));
  }

  // --- MÉTODOS DE DIVINDADE / DEVOÇÃO ---

  void alternarModoEstritoDevocao(bool estrito) {
    emit(state.copyWith(modoEstritoDevocao: estrito));
  }

  void selecionarDivindade(Divindade? divindade) {
    if (divindade == null) {
      // Optou por não ser devoto / desmarcou
      emit(
        state.copyWith(
          anularDivindade: true,
          poderesConcedidosSelecionados: const [],
          anularCanalizacao: true,
        ),
      );
      return;
    }

    // Define canalização inicial se a divindade for de canalização exclusiva
    TipoEnergia? canalizacao;
    if (divindade.canalizacaoPermitida == CanalizacaoOpcao.apenasPositiva) {
      canalizacao = TipoEnergia.positiva;
    } else if (divindade.canalizacaoPermitida ==
        CanalizacaoOpcao.apenasNegativa) {
      canalizacao = TipoEnergia.negativa;
    }

    emit(
      state.copyWith(
        divindadeSelecionada: divindade,
        poderesConcedidosSelecionados: const [],
        canalizacaoSelecionada: canalizacao,
        anularCanalizacao: canalizacao == null,
      ),
    );
  }

  void selecionarCanalizacao(TipoEnergia energia) {
    emit(state.copyWith(canalizacaoSelecionada: energia));
  }

  void selecionarPoderConcedido(Poder poder) {
    final cota = state.cotaPoderesConcedidos;
    final atuais = List<Poder>.from(state.poderesConcedidosSelecionados);
    final index = atuais.indexWhere((p) => p.key == poder.key);

    if (index >= 0) {
      // Desmarca o poder caso já esteja selecionado
      atuais.removeAt(index);
    } else {
      if (cota == 1) {
        // Devoto comum: seleciona 1
        atuais.clear();
        atuais.add(poder);
      } else {
        // Devoto fiel: escolhe até 2 poderes
        if (atuais.length < cota) {
          atuais.add(poder);
        } else {
          // Já tem 2 poderes: substitui o mais antigo
          atuais.removeAt(0);
          atuais.add(poder);
        }
      }
    }

    emit(state.copyWith(poderesConcedidosSelecionados: atuais));
  }

  void consolidarDivindade() {
    if (!state.etapaDivindadeConcluida) return;

    if (state.divindadeSelecionada == null) {
      final novoPersonagem = state.personagem.copyWith(
        anularDivindade: true,
        anularCanalizacao: true,
      );
      emit(state.copyWith(personagem: novoPersonagem));
    } else {
      final energiaFinal =
          state.canalizacaoSelecionada ??
          state.divindadeSelecionada!.energiaCanalizada;

      final hooks = state.personagem.escolhasHooks;
      final periciasMescladas = List<String>.from(
        state.personagem.periciasTreinadas,
      );
      for (final k in const [
        'conhecimento_enciclopedico_1',
        'conhecimento_enciclopedico_2',
      ]) {
        final v = hooks[k]?.toString();
        if (v != null && v.isNotEmpty && !periciasMescladas.contains(v.toUpperCase())) {
          periciasMescladas.add(v.toUpperCase());
        }
      }
      final magiasMescladas = List<String>.from(
        state.personagem.magiasConhecidas,
      );
      final centelha = hooks['centelha_magica']?.toString();
      if (centelha != null &&
          centelha.isNotEmpty &&
          !magiasMescladas.contains(centelha)) {
        magiasMescladas.add(centelha);
      }

      // Magias fixas concedidas automaticamente por Poderes Concedidos (T20 JdA)
      const magiasPorPoderConcedido = <String, String>{
        'dedo_verde': 'controlar_plantas',
        'dom_da_profecia': 'augurio',
        'farsa_do_fingidor': 'criar_ilusao',
        'manto_da_penumbra': 'escuridao',
        'mestre_dos_mares': 'acalmar_animal',
        'olhar_amedrontador': 'amedrontar',
        'palavras_de_bondade': 'enfeiticar',
        'transmissao_da_loucura': 'sussurros_insanos',
        'voz_da_natureza': 'acalmar_animal',
      };
      for (final pod in state.poderesConcedidosSelecionados) {
        final magiaAuto = magiasPorPoderConcedido[pod.key.trim().toLowerCase()];
        if (magiaAuto != null && !magiasMescladas.contains(magiaAuto)) {
          magiasMescladas.add(magiaAuto);
        }
      }

      final novoPersonagem = state.personagem.copyWith(
        divindade: state.divindadeSelecionada,
        poderesConcedidos: state.poderesConcedidosSelecionados,
        canalizacaoEnergia: energiaFinal,
        periciasTreinadas: periciasMescladas,
        magiasConhecidas: magiasMescladas,
      );
      emit(state.copyWith(personagem: novoPersonagem));
    }
  }

  // --- MÉTODOS DE MAGIAS INICIAIS ---

  void alternarMagia(String magiaId) {
    final regras = state.regrasConjuracao;
    if (!regras.isConjurador) return;

    final selecionadas = List<String>.from(state.magiasSelecionadas);
    if (selecionadas.contains(magiaId)) {
      selecionadas.remove(magiaId);
    } else {
      if (selecionadas.length >= regras.qtdMagiasIniciais) return;

      // Teurgista Místico: no máximo 1 magia de 1º círculo da tradição oposta
      final tipoClasse = regras.tipoMagia?.toLowerCase();
      if (tipoClasse == 'arcana' || tipoClasse == 'divina') {
        final tipoOposto = tipoClasse == 'arcana' ? 'divina' : 'arcana';
        final magia = BancoDeMagias.getById(magiaId);
        if (magia.id != 'UNKNOWN' && magia.tipo.toLowerCase() == tipoOposto) {
          final jaTemOposta = selecionadas.any((id) {
            final m = BancoDeMagias.getById(id);
            return m.id != 'UNKNOWN' && m.tipo.toLowerCase() == tipoOposto;
          });
          if (jaTemOposta) return;
        }
      }

      selecionadas.add(magiaId);
    }
    emit(state.copyWith(magiasSelecionadas: selecionadas));
  }

  void definirMagias(List<String> magias) {
    emit(state.copyWith(magiasSelecionadas: List<String>.from(magias)));
  }

  void consolidarMagias() {
    final mescladas = <String>{
      ...state.personagem.magiasConhecidas,
      ...state.magiasSelecionadas,
    }.toList();
    emit(
      state.copyWith(
        personagem: state.personagem.copyWith(magiasConhecidas: mescladas),
      ),
    );
  }

  // metodos de atualização e personalização de personagem
  // Atualizações da etapa de finalização
  void atualizarNome(String novoNome) {
    emit(state.copyWith(personagem: state.personagem.copyWith(nome: novoNome)));
  }

  void atualizarIdade(int novaIdade) {
    emit(
      state.copyWith(personagem: state.personagem.copyWith(idade: novaIdade)),
    );
  }

  void atualizarAlinhamento(String novoAlinhamento) {
    emit(
      state.copyWith(
        personagem: state.personagem.copyWith(alinhamento: novoAlinhamento),
      ),
    );
  }

  void atualizarDescricao(String novaDescricao) {
    emit(
      state.copyWith(
        personagem: state.personagem.copyWith(
          descricaoAparencia: novaDescricao,
        ),
      ),
    );
  }

  void atualizarPeso(String novoPeso) {
    emit(state.copyWith(personagem: state.personagem.copyWith(peso: novoPeso)));
  }

  void atualizarAltura(String novaAltura) {
    emit(
      state.copyWith(personagem: state.personagem.copyWith(altura: novaAltura)),
    );
  }

  void atualizarFoto(String caminhoFoto) {
    emit(
      state.copyWith(
        personagem: state.personagem.copyWith(caminhoFoto: caminhoFoto),
      ),
    );
  }

  void removerFoto() {
    emit(
      state.copyWith(personagem: state.personagem.copyWith(anularFoto: true)),
    );
  }

  // --- MÉTODOS DE EQUIPAMENTO INICIAL E CARGA (TORMENTA 20) ---

  /// Filtra quais armas são elegíveis como escolha gratuita no Nível 1
  List<Arma> obterArmasIniciaisDisponiveis(Personagem p) {
    final opcoes = RegrasCargaService.obterArmasIniciaisDisponiveis(p);
    final List<Arma> lista = [...opcoes.armasSimples];
    if (opcoes.podeEscolherMarcial) {
      lista.addAll(opcoes.armasMarciais);
    }
    return lista;
  }

  /// Verifica se o personagem está sobrecarregado com base na Força e carga
  bool verificarSobrecarga(Personagem p) {
    return p.estaSobrecarregado;
  }

  void selecionarArmaSimplesInicial(Arma arma) {
    emit(state.copyWith(armaSimplesInicial: arma));
  }

  void selecionarArmaMarcialInicial(Arma arma) {
    emit(state.copyWith(armaMarcialInicial: arma));
  }

  void removerArmaInicial({required bool ehMarcial}) {
    if (ehMarcial) {
      emit(state.copyWith(anularArmaMarcial: true));
    } else {
      emit(state.copyWith(anularArmaSimples: true));
    }
  }

  /// Retorna as opções de armaduras e escudos iniciais disponíveis para a classe do personagem
  OpcoesProtecoesIniciais obterProtecoesIniciaisDisponiveis(Personagem p) {
    return RegrasCargaService.obterProtecoesIniciaisDisponiveis(p);
  }

  void selecionarArmaduraInicial(Protecao armadura) {
    emit(state.copyWith(armaduraInicial: armadura));
  }

  void removerArmaduraInicial() {
    emit(state.copyWith(anularArmadura: true));
  }

  void selecionarEscudoInicial(Protecao escudo) {
    emit(state.copyWith(escudoInicial: escudo));
  }

  void removerEscudoInicial() {
    emit(state.copyWith(anularEscudo: true));
  }

  int rolarDinheiroInicial() {
    final rand = Random();
    int total = 0;
    for (int i = 0; i < 4; i++) {
      total += rand.nextInt(6) + 1;
    }
    emit(state.copyWith(tibaresIniciais: total));
    return total;
  }

  void consolidarEquipamentoInicial() {
    final armasIniciais = <Arma>[];
    if (state.armaSimplesInicial != null) {
      armasIniciais.add(state.armaSimplesInicial!);
    }
    if (state.armaMarcialInicial != null) {
      armasIniciais.add(state.armaMarcialInicial!);
    }

    // Kit de Aventureiro Inicial padrão de T20 + itens de classe/devoção de 1º nível
    final itensBase = List<String>.from(state.personagem.itensInventario);
    final itensIniciais = <String>[
      'Mochila',
      'Saco de Dormir',
      'Traje de Viajante',
      if (state.personagem.divindade != null)
        'Símbolo Sagrado (${state.personagem.divindade!.nome}) (0 esp)',
    ];
    if (state.personagem.classes.isNotEmpty) {
      final cl = state.personagem.classes[0];
      final idCl = cl.classeDefinicao.idClasse.toLowerCase();
      final cam = cl.caminhoEscolhido?.nome.toLowerCase() ?? '';
      if (idCl == 'arcanista' && cam == 'mago') {
        itensIniciais.add('Grimório');
      } else if (idCl == 'arcanista' && cam == 'bruxo') {
        itensIniciais.add('Foco Arcano');
      } else if (idCl == 'inventor') {
        itensIniciais.add('Protótipo (1 item superior ou 10 alquímicos até T\$ 500) (0 esp)');
      } else if (idCl == 'nobre') {
        itensIniciais.add('Espólio (item a definir até T\$ 2.000) (0 esp)');
      }
    }
    for (final item in itensIniciais) {
      if (!itensBase.contains(item)) {
        itensBase.add(item);
      }
    }

    // Se ainda não rolou tibares (4d6), rola agora
    final tibares = state.tibaresIniciais ?? rolarDinheiroInicial();

    final novoPersonagem = state.personagem.copyWith(
      armas: armasIniciais,
      itensInventario: itensBase,
      tibares: tibares,
      armaduraEquipada: state.armaduraInicial,
      escudoEquipado: state.escudoInicial,
    );

    emit(state.copyWith(personagem: novoPersonagem));
  }

  // MÉTODO PARA SALVAR A FICHA NO DISCO DO ANDROID
  Future<void> salvarPersonagemNoAparelho() async {
    await _repository.salvar(state.personagem);
  }

  @visibleForTesting
  void emitirEstadoParaTeste(PersonagemState novoEstado) {
    emit(novoEstado);
  }
}
