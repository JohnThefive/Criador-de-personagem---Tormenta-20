import 'dart:async';
import 'dart:math';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../domain/entities/equipamento/arma.dart';
import '../../../domain/entities/equipamento/item_geral.dart';
import '../../../domain/entities/equipamento/item_vestido.dart';
import '../../../domain/entities/equipamento/municao.dart';
import '../../../domain/entities/equipamento/protecao.dart';
import '../../../domain/entities/habilidades_complexas/engenhoca.dart';
import '../../../domain/entities/habilidades_complexas/golpe_pessoal.dart';
import '../../../domain/entities/habilidades_complexas/linhagem_arcanista.dart';
import '../../../domain/entities/personagem/atributos.dart';
import '../../../domain/entities/personagem/classe.dart';
import '../../../domain/entities/personagem/classe_do_personagem.dart';
import '../../../domain/entities/personagem/divindade.dart';
import '../../../domain/entities/personagem/efeito_temporario.dart';
import '../../../domain/entities/personagem/personagem.dart';
import '../../../domain/entities/personagem/poder.dart';
import '../../../domain/repositories/i_personagem_repository.dart';
import '../../../domain/services/ficha_services/calculo_ficha_service.dart';
import '../../../domain/services/data_services/call_magias.dart';
import '../../../domain/services/ficha_services/motor_multiclasse_service.dart';
import '../../../domain/services/ficha_services/personagem_storage_service.dart';
import '../../../domain/services/powers_service/aprendizado_magia_service.dart';
import '../../../domain/entities/personagem/resumo_level_up.dart';
import '../../../domain/services/powers_service/effect_engine.dart';
import 'ficha_state.dart';

class FichaCubit extends Cubit<FichaState> {
  final IPersonagemRepository _repository;
  final Duration _debounceDuration;
  Timer? _debounceTimer;
  Personagem? _personagemPendentePersistir;
  Completer<void>? _salvarCompleter;

  FichaCubit({
    required Personagem personagemInicial,
    IPersonagemRepository? repository,
    Duration debounceDuration = const Duration(milliseconds: 250),
  }) : _repository = repository ?? const PersonagemStorageService(),
       _debounceDuration = debounceDuration,
       super(FichaState(personagem: personagemInicial));

  Personagem get personagem => state.personagem;

  /// Atualiza o personagem no estado e persiste automaticamente no repositório (com debounce)
  Future<void> atualizarPersonagem(
    Personagem novo, {
    bool salvar = true,
    String? mensagemSucesso,
  }) async {
    emit(
      state.copyWith(
        personagem: novo,
        anularErro: true,
        anularSucesso: mensagemSucesso == null,
        mensagemSucesso: mensagemSucesso,
      ),
    );
    if (salvar) {
      await _persistir(novo);
    }
  }

  Future<void> _persistir(Personagem p) async {
    _personagemPendentePersistir = p;

    if (_debounceDuration == Duration.zero) {
      await _executarPersistenciaImediata();
      return;
    }

    _debounceTimer?.cancel();
    _salvarCompleter ??= Completer<void>();
    _debounceTimer = Timer(_debounceDuration, () {
      _executarPersistenciaImediata();
    });
  }

  Future<void> _executarPersistenciaImediata() async {
    final p = _personagemPendentePersistir;
    _personagemPendentePersistir = null;
    _debounceTimer?.cancel();
    _debounceTimer = null;

    final completer = _salvarCompleter;
    _salvarCompleter = null;

    if (p == null) {
      completer?.complete();
      return;
    }

    try {
      await _repository.salvar(p);
      completer?.complete();
    } catch (e) {
      emit(state.copyWith(mensagemErro: 'Erro ao salvar alterações: $e'));
      completer?.completeError(e);
    }
  }

  /// Força a gravação imediata no repositório caso haja alguma alteração pendente de debounce
  Future<void> flush() async {
    if (_personagemPendentePersistir != null) {
      await _executarPersistenciaImediata();
    }
  }

  @override
  Future<void> close() async {
    await flush();
    return super.close();
  }

  /// RF01 / RN01 / RV01 / RV04 — Sobe o nível da classe principal (+delta) dentro do limite total de 1 a 20.
  /// A redução de nível foi desabilitada permanentemente para manter a consistência de magias e poderes.
  Future<bool> alterarNivel(int delta) async {
    if (delta < 0) {
      emit(
        state.copyWith(
          mensagemErro:
              'A redução de nível não é permitida. A evolução do personagem em Tormenta 20 é permanente.',
          anularSucesso: true,
        ),
      );
      return false;
    }
    return alterarNivelClasse(0, delta);
  }

  /// RF01 / RN01 / RV01 / RV04 — Sobe 1 nível de personagem atribuindo-o explicitamente à `classeEscolhida`
  /// (seja uma classe já registrada ou uma nova classe via multiclasse).
  Future<bool> subirNivelSelecionandoClasse(
    Classe classeEscolhida, {
    CaminhoDeClasse? caminho,
    Linhagem? linhagem,
    Map<String, dynamic>? escolhasHooksExtras,
    List<String>? magiasBonusIds,
    Poder? poderBonusExtra,
    Divindade? divindadeBonus,
    TipoEnergia? canalizacaoEnergiaBonus,
  }) async {
    try {
      if (state.personagem.modoTabletopAtivo &&
          !state.personagem.podeSubirDeNivel) {
        emit(
          state.copyWith(
            mensagemErro:
                'No modo de mesa (Tabletop), você precisa de XP suficiente ou da permissão do mestre para subir de nível.',
            anularSucesso: true,
          ),
        );
        return false;
      }

      final tinhaClasse = state.personagem.classes.any(
        (c) =>
            c.classeDefinicao.idClasse.toLowerCase() ==
            classeEscolhida.idClasse.toLowerCase(),
      );
      final antes = state.personagem;
      var evoluido = MotorMulticlasseService.adquirirNivelEmClasse(
        personagem: antes,
        classeEscolhida: classeEscolhida,
        caminhoInicial: caminho,
        linhagemInicial: linhagem,
      );

      if (escolhasHooksExtras != null && escolhasHooksExtras.isNotEmpty) {
        final hooks = Map<String, dynamic>.from(evoluido.escolhasHooks)
          ..addAll(escolhasHooksExtras);
        evoluido = evoluido.copyWith(escolhasHooks: hooks);
      }
      if (magiasBonusIds != null && magiasBonusIds.isNotEmpty) {
        final magias = List<String>.from(evoluido.magiasConhecidas);
        for (final id in magiasBonusIds) {
          if (id.trim().isNotEmpty && !magias.contains(id)) {
            magias.add(id);
          }
        }
        evoluido = evoluido.copyWith(magiasConhecidas: magias);
      }
      if (poderBonusExtra != null &&
          !evoluido.poderesGerais.any((p) => p.key == poderBonusExtra.key)) {
        evoluido = evoluido.copyWith(
          poderesGerais: [...evoluido.poderesGerais, poderBonusExtra],
        );
      }
      if (divindadeBonus != null && evoluido.divindade == null) {
        evoluido = evoluido.copyWith(divindade: divindadeBonus);
      }
      if (canalizacaoEnergiaBonus != null &&
          evoluido.canalizacaoEnergia == null) {
        evoluido = evoluido.copyWith(
          canalizacaoEnergia: canalizacaoEnergiaBonus,
        );
      }

      final atualizado = _anexarSnapshotNivelAnterior(antes, evoluido);
      final nvIndividual = atualizado.nivelNaClasse(classeEscolhida.idClasse);
      final msg = tinhaClasse
          ? 'Nível adquirido: ${classeEscolhida.nome} Nv. $nvIndividual (Total ${atualizado.nivelPersonagem} • ${atualizado.nomePatamar})!'
          : 'Nova classe adquirida: ${classeEscolhida.nome} Nv. 1 (Total ${atualizado.nivelPersonagem} • ${atualizado.nomePatamar})!';
      await atualizarPersonagem(atualizado, mensagemSucesso: msg);
      return true;
    } on ExcecaoValidacaoMulticlasse catch (e) {
      emit(state.copyWith(mensagemErro: e.mensagem, anularSucesso: true));
      return false;
    }
  }

  /// Altera o nível de uma classe específica (`indiceClasse`) exclusivamente de forma ascendente (delta > 0),
  /// respeitando o teto de Nível 20 (RV01) e mantendo histórico cronológico (RF02 / RF12).
  /// Reduções de nível são bloqueadas para garantir a consistência das escolhas e magias do personagem.
  Future<bool> alterarNivelClasse(int indiceClasse, int delta) async {
    if (delta <= 0) {
      if (delta < 0) {
        emit(
          state.copyWith(
            mensagemErro:
                'A redução de nível não é permitida. A evolução do personagem em Tormenta 20 é permanente.',
            anularSucesso: true,
          ),
        );
      }
      return false;
    }

    if (state.personagem.modoTabletopAtivo &&
        !state.personagem.podeSubirDeNivel) {
      emit(
        state.copyWith(
          mensagemErro:
              'No modo de mesa (Tabletop), você precisa de XP suficiente ou da permissão do mestre para subir de nível.',
          anularSucesso: true,
        ),
      );
      return false;
    }

    if (indiceClasse < 0 || indiceClasse >= state.personagem.classes.length) {
      return false;
    }

    final novoNivelTotal = state.personagem.nivelPersonagem + delta;
    if (novoNivelTotal > MotorMulticlasseService.nivelMaximoPersonagem) {
      emit(
        state.copyWith(
          mensagemErro: 'O personagem já atingiu o nível máximo (20).',
          anularSucesso: true,
        ),
      );
      return false;
    }

    final cl = state.personagem.classes[indiceClasse];
    if (indiceClasse == 0 && cl.nivel + delta <= 0) {
      return false; // Classe inicial não pode ir abaixo de 1
    }
    if (cl.nivel + delta < 0) {
      return false;
    }

    Personagem atualizado = state.personagem;
    if (delta > 0) {
      for (int i = 0; i < delta; i++) {
        final antesPasso = atualizado;
        atualizado = _anexarSnapshotNivelAnterior(
          antesPasso,
          MotorMulticlasseService.adquirirNivelEmClasse(
            personagem: antesPasso,
            classeEscolhida: cl.classeDefinicao,
          ),
        );
      }
    } else {
      for (int i = 0; i < delta.abs(); i++) {
        atualizado = MotorMulticlasseService.removerNivelDeClasse(
          personagem: atualizado,
          indiceClasse: indiceClasse,
        );
      }
    }

    await atualizarPersonagem(atualizado);
    return true;
  }

  Personagem _anexarSnapshotNivelAnterior(
    Personagem antes,
    Personagem depois,
  ) {
    final hooksSemSnap = Map<String, dynamic>.from(antes.escolhasHooks)
      ..remove('snapshots_por_nivel');
    final mapaSnap = PersonagemStorageService.personagemToMap(
      antes.copyWith(escolhasHooks: hooksSemSnap),
    );
    final hooksDepois = Map<String, dynamic>.from(depois.escolhasHooks);
    final snaps = hooksDepois['snapshots_por_nivel'] is Map
        ? Map<String, dynamic>.from(hooksDepois['snapshots_por_nivel'] as Map)
        : <String, dynamic>{};
    snaps['${antes.nivelPersonagem}'] = mapaSnap;
    hooksDepois['snapshots_por_nivel'] = snaps;
    return depois.copyWith(escolhasHooks: hooksDepois);
  }

  /// Retrocede 1 nível do personagem, restaurando PV, PM, poderes, magias e ajustes
  /// feitos no nível anterior (via snapshot salvo ao subir de nível ou fallback estrutural).
  Future<bool> retrocederUltimoNivel() async {
    final atual = state.personagem;
    final nivelAtual = atual.nivelPersonagem;
    if (nivelAtual <= 1 || atual.classes.isEmpty) return false;

    final nivelAlvo = nivelAtual - 1;
    final rawSnaps = atual.escolhasHooks['snapshots_por_nivel'];
    if (rawSnaps is Map && rawSnaps['$nivelAlvo'] is Map) {
      final snapMap = Map<String, dynamic>.from(rawSnaps['$nivelAlvo'] as Map);
      final restaurado = PersonagemStorageService.mapToPersonagem(snapMap);
      final snapsRestantes = Map<String, dynamic>.from(rawSnaps)
        ..removeWhere((k, _) => (int.tryParse(k.toString()) ?? 0) >= nivelAlvo);
      final hooksRestaurados = Map<String, dynamic>.from(
        restaurado.escolhasHooks,
      );
      if (snapsRestantes.isEmpty) {
        hooksRestaurados.remove('snapshots_por_nivel');
      } else {
        hooksRestaurados['snapshots_por_nivel'] = snapsRestantes;
      }
      if (atual.escolhasHooks['aviso_inicial_ficha_visto'] == true) {
        hooksRestaurados['aviso_inicial_ficha_visto'] = true;
      }
      await atualizarPersonagem(
        restaurado.copyWith(
          escolhasHooks: hooksRestaurados,
          // Preserva carteira e inventário físicos atuais caso tenha comprado itens na sessão
          tibares: atual.tibares,
          tibaresCobre: atual.tibaresCobre,
          tibaresOuro: atual.tibaresOuro,
        ),
      );
      return true;
    }

    // Fallback para fichas antigas sem snapshot prévio: remove último nível da classe mais recente
    final historico = MotorMulticlasseService.normalizarHistoricoClasses(atual);
    final ultimaClasseId = historico.isNotEmpty
        ? historico.last.toLowerCase()
        : atual.classes.last.classeDefinicao.idClasse.toLowerCase();
    var idx = atual.classes.lastIndexWhere(
      (c) => c.classeDefinicao.idClasse.toLowerCase() == ultimaClasseId,
    );
    if (idx < 0) idx = atual.classes.length - 1;

    var reduzido = MotorMulticlasseService.removerNivelDeClasse(
      personagem: atual,
      indiceClasse: idx,
    );
    final novasNotas = Map<int, String>.from(reduzido.notasProgressaoPorNivel)
      ..remove(nivelAtual);
    reduzido = reduzido.copyWith(notasProgressaoPorNivel: novasNotas);
    reduzido = reduzido.copyWith(
      pvAtual: reduzido.pvAtual.clamp(0, reduzido.pvTotal),
      pmAtual: reduzido.pmAtual.clamp(0, reduzido.pmTotal),
    );
    await atualizarPersonagem(reduzido);
    return true;
  }
  Future<bool> adicionarMulticlasse(
    Classe novaClasseDefinicao, {
    CaminhoDeClasse? caminho,
    Linhagem? linhagem,
    Map<String, dynamic>? escolhasHooksExtras,
    List<String>? magiasBonusIds,
    Poder? poderBonusExtra,
    Divindade? divindadeBonus,
    TipoEnergia? canalizacaoEnergiaBonus,
  }) async {
    return subirNivelSelecionandoClasse(
      novaClasseDefinicao,
      caminho: caminho,
      linhagem: linhagem,
      escolhasHooksExtras: escolhasHooksExtras,
      magiasBonusIds: magiasBonusIds,
      poderBonusExtra: poderBonusExtra,
      divindadeBonus: divindadeBonus,
      canalizacaoEnergiaBonus: canalizacaoEnergiaBonus,
    );
  }

  /// Sobe 1 nível na classe do índice informado e retorna o [ResumoLevelUp] completo para o fluxo guiado.
  Future<ResumoLevelUp?> subirNivelComResumo(int indiceClasse) async {
    final anterior = state.personagem;
    final sucesso = await alterarNivelClasse(indiceClasse, 1);
    if (!sucesso) return null;
    return ResumoLevelUp.calcular(
      anterior: anterior,
      atualizado: state.personagem,
      indiceClasse: indiceClasse,
    );
  }

  /// Adiciona uma nova multiclasse e retorna o [ResumoLevelUp] completo para o fluxo guiado.
  Future<ResumoLevelUp?> adicionarMulticlasseComResumo(
    Classe novaClasseDefinicao, {
    CaminhoDeClasse? caminho,
    Linhagem? linhagem,
    Map<String, dynamic>? escolhasHooksExtras,
    List<String>? magiasBonusIds,
    Poder? poderBonusExtra,
    Divindade? divindadeBonus,
    TipoEnergia? canalizacaoEnergiaBonus,
  }) async {
    final anterior = state.personagem;
    final sucesso = await adicionarMulticlasse(
      novaClasseDefinicao,
      caminho: caminho,
      linhagem: linhagem,
      escolhasHooksExtras: escolhasHooksExtras,
      magiasBonusIds: magiasBonusIds,
      poderBonusExtra: poderBonusExtra,
      divindadeBonus: divindadeBonus,
      canalizacaoEnergiaBonus: canalizacaoEnergiaBonus,
    );
    if (!sucesso) return null;
    final idx = state.personagem.classes.indexWhere(
      (c) =>
          c.classeDefinicao.idClasse.toLowerCase() ==
          novaClasseDefinicao.idClasse.toLowerCase(),
    );
    final indiceEfetivo = idx >= 0 ? idx : state.personagem.classes.length - 1;
    return ResumoLevelUp.calcular(
      anterior: anterior,
      atualizado: state.personagem,
      indiceClasse: indiceEfetivo,
    );
  }

  /// Define ou altera o caminho de classe (ex: Mago / Bruxo / Feiticeiro em Arcanista multiclasse)
  Future<void> definirCaminhoClasse(
    int indiceClasse,
    CaminhoDeClasse caminho,
  ) async {
    if (indiceClasse < 0 || indiceClasse >= state.personagem.classes.length) {
      return;
    }
    final novasClasses = List<ClasseDoPersonagem>.from(
      state.personagem.classes,
    );
    novasClasses[indiceClasse] = novasClasses[indiceClasse].copyWith(
      caminhoEscolhido: caminho,
    );
    final atualizado = state.personagem.copyWith(
      classe_do_personagem: novasClasses,
    );
    await atualizarPersonagem(
      atualizado.copyWith(
        pmAtual: state.personagem.pmAtual.clamp(0, atualizado.pmTotal),
      ),
      mensagemSucesso:
          'Caminho de ${novasClasses[indiceClasse].classeDefinicao.nome} alterado para ${caminho.nome}.',
    );
  }

  // --- PONTOS DE VIDA E MANA ---

  /// Aplica dano aos Pontos de Vida (PV)
  Future<void> aplicarDano(int dano) async {
    if (dano <= 0) return;
    final atualizado = state.personagem.aplicarDano(dano);
    await atualizarPersonagem(atualizado);
  }

  /// Calcula o preço oficial T20 de 1 pacote (20 un.) de munição incluindo melhorias (metade do preço de arma).
  static double calcularPrecoPacoteMunicao(
    TipoMunicao tipo, {
    List<String> melhorias = const [],
  }) {
    const custosMelhoriaArma = [0.0, 300.0, 3000.0, 9000.0, 18000.0];
    final idx = melhorias.length.clamp(0, custosMelhoriaArma.length - 1);
    return tipo.precoPacoteTibares +
        Municao.precoMelhoriaMunicao(custosMelhoriaArma[idx]);
  }

  /// Adiciona um pacote de munição (padrão 20 unidades = 1 espaço) ao inventário.
  /// Quando [descontarTibares] é `true`, valida e debita o preço oficial (incluindo melhorias pela metade).
  Future<bool> adicionarPacoteMunicao(
    TipoMunicao tipo, {
    String? nomeCustomizado,
    List<String> melhorias = const [],
    List<String> encantos = const [],
    int quantidade = 20,
    bool descontarTibares = false,
  }) async {
    final p = state.personagem;
    int tc = p.tibaresCobre;
    int tp = p.tibares;
    int to = p.tibaresOuro;
    final precoTotal = calcularPrecoPacoteMunicao(tipo, melhorias: melhorias);

    if (descontarTibares && precoTotal > 0) {
      final custoEmCobre = (precoTotal * 10).round();
      final totalCobreAtual = tc + (tp * 10) + (to * 100);
      if (totalCobreAtual < custoEmCobre) {
        final precoFmt = precoTotal % 1 == 0
            ? precoTotal.toInt().toString()
            : precoTotal.toStringAsFixed(1);
        emit(
          state.copyWith(
            mensagemErro:
                'Tibares insuficientes para comprar ${tipo.nome} (custa T\$ $precoFmt).',
            anularSucesso: true,
          ),
        );
        return false;
      }
      final restante = totalCobreAtual - custoEmCobre;
      to = restante ~/ 100;
      tp = (restante % 100) ~/ 10;
      tc = restante % 10;
    }

    final melhKey = ([...melhorias]..sort()).join(',');
    final encKey = ([...encantos]..sort()).join(',');
    final existente = p.municoes.where((m) {
      final mk = ([...m.melhorias]..sort()).join(',');
      final ek = ([...m.encantos]..sort()).join(',');
      return m.tipo == tipo &&
          mk == melhKey &&
          ek == encKey &&
          (m.nomeCustomizado ?? '') == (nomeCustomizado ?? '');
    }).firstOrNull;

    final List<Municao> novas;
    if (existente != null) {
      novas = p.municoes
          .map(
            (m) => m.id == existente.id
                ? m.copyWith(quantidade: m.quantidade + quantidade)
                : m,
          )
          .toList();
    } else {
      final nova = Municao(
        id: 'mun_${tipo.name}_${DateTime.now().microsecondsSinceEpoch}',
        tipo: tipo,
        nomeCustomizado: nomeCustomizado,
        quantidade: quantidade,
        melhorias: melhorias,
        encantos: encantos,
      );
      novas = [...p.municoes, nova];
    }
    final precoFmt = precoTotal % 1 == 0
        ? precoTotal.toInt().toString()
        : precoTotal.toStringAsFixed(1);
    await atualizarPersonagem(
      p.copyWith(
        municoes: novas,
        tibaresCobre: tc,
        tibares: tp,
        tibaresOuro: to,
      ),
      mensagemSucesso: descontarTibares
          ? '+$quantidade ${tipo.nome} compradas (-T\$ $precoFmt).'
          : '+$quantidade ${tipo.nome} adicionadas ao inventário.',
    );
    return true;
  }

  /// Ajusta a quantidade de um lote de munição (+20, -1, etc.). Remove se chegar a 0.
  Future<void> alterarQuantidadeMunicao(String municaoId, int delta) async {
    final p = state.personagem;
    final novas = <Municao>[];
    for (final m in p.municoes) {
      if (m.id != municaoId) {
        novas.add(m);
      } else {
        final q = m.quantidade + delta;
        if (q > 0) {
          novas.add(m.copyWith(quantidade: q));
        }
      }
    }
    await atualizarPersonagem(p.copyWith(municoes: novas));
  }

  /// Equipa um lote específico de munição em uma arma de disparo (ex.: Flechas Certeiras no Arco Longo).
  Future<void> equiparMunicaoNaArma(String armaKey, String municaoId) async {
    final p = state.personagem;
    final novoMapa = Map<String, String>.from(p.municaoEquipadaPorArma)
      ..[armaKey] = municaoId;
    final mun = p.municoes.where((m) => m.id == municaoId).firstOrNull;
    await atualizarPersonagem(
      p.copyWith(municaoEquipadaPorArma: novoMapa),
      mensagemSucesso: mun != null
          ? '${mun.nomeExibicao} equipada!'
          : 'Munição equipada!',
    );
  }

  /// Consome 1 unidade da munição equipada na arma de disparo (Seção 8.1).
  /// Para armas corpo a corpo ou de arremesso, retorna `true` sem consumir munição.
  Future<bool> consumirMunicaoArma(Arma arma, {int qtd = 1}) async {
    final tipo = arma.tipoMunicaoAssociada;
    if (tipo == null) return true;
    final p = state.personagem;
    final mun = p.municaoEquipadaPara(arma);
    if (mun == null || mun.quantidade < qtd) {
      emit(
        state.copyWith(
          mensagemErro:
              'Sem ${tipo.nome} disponíveis para disparar ${arma.nome}!',
          anularSucesso: true,
        ),
      );
      return false;
    }
    final atualizado = p.consumirMunicaoParaArma(arma, qtd: qtd);
    if (atualizado == null) return false;
    await atualizarPersonagem(
      atualizado,
      mensagemSucesso:
          '-${qtd}x ${mun.nomeExibicao} (restam ${mun.quantidade - qtd})',
    );
    return true;
  }

  /// Cura Pontos de Vida (PV)
  Future<void> curarPV(int cura) async {
    if (cura <= 0) return;
    final atualizado = state.personagem.curarPV(cura);
    await atualizarPersonagem(atualizado);
  }

  /// Consome Pontos de Mana (PM) diretamente (com trava contra valores negativos no domínio)
  Future<void> gastarPM(int gasto) async {
    if (gasto <= 0) return;
    final atualizado = state.personagem.gastarPM(gasto);
    await atualizarPersonagem(atualizado);
  }

  /// Valida e consome PM para ativar poder ou lançar magia, impedindo PM negativo
  Future<bool> tentarAtivarComPM(int custoPM, {String? nomeAcao}) async {
    final resultado = CalculoFichaService.tentarGastarPM(
      state.personagem,
      custoPM,
    );
    if (!resultado.sucesso) {
      emit(
        state.copyWith(
          mensagemErro: resultado.mensagemErro ?? 'PM insuficiente.',
          anularSucesso: true,
        ),
      );
      return false;
    }

    final feedback = nomeAcao != null
        ? (custoPM == 0
              ? '$nomeAcao lançado como Truque (0 PM)!'
              : '$nomeAcao ativado (-$custoPM PM)')
        : null;
    await atualizarPersonagem(
      resultado.personagemAtualizado,
      mensagemSucesso: feedback,
    );
    return true;
  }

  Future<void> ativarHook(String id, {int? danoRecebido}) async {
    final p = personagem;
    final hook = EffectEngine.avaliar(p).togglesCombate.where((t) => t.id == id).firstOrNull;
    if (hook == null) return;
    final ativos = {...p.togglesCombateAtivos};
    if (hook.ativo && id != 'durao') {
      ativos.remove(id);
      await atualizarPersonagem(p.copyWith(togglesCombateAtivos: ativos));
      return;
    }
    if (id == 'durao' && (danoRecebido == null || danoRecebido <= 0)) return;
    final gasto = CalculoFichaService.tentarGastarPM(p, hook.pmCost);
    if (!gasto.sucesso) {
      emit(state.copyWith(mensagemErro: gasto.mensagemErro, anularSucesso: true));
      return;
    }
    var atualizado = gasto.personagemAtualizado;
    if (id == 'durao') {
      ativos.remove(id);
      atualizado = atualizado.aplicarDano(danoRecebido! ~/ 2);
    } else {
      ativos.add(id);
    }
    await atualizarPersonagem(atualizado.copyWith(togglesCombateAtivos: ativos));
  }

  ({int ataque, int dano}) iniciarRolagemComArma(Arma arma) {
    final p = personagem;
    final resultado = EffectEngine.prepararAtaque(p, corpoACorpo: arma.ehCorpoACorpo);
    final ativos = resultado.ativos;
    if (ativos.length != p.togglesCombateAtivos.length) {
      unawaited(atualizarPersonagem(p.copyWith(togglesCombateAtivos: ativos)));
    }
    return (ataque: resultado.ataque, dano: resultado.dano);
  }

  /// Recupera Pontos de Mana (PM), respeitando regras de Punição Divina
  Future<bool> recuperarPM(int recuperado) async {
    if (recuperado <= 0) return false;
    if (state.personagem.punicaoDivinaAtiva) {
      emit(
        state.copyWith(
          mensagemErro:
              'O personagem está sob Punição Divina e não pode recuperar Pontos de Mana!',
        ),
      );
      return false;
    }
    final atualizado = state.personagem.recuperarPM(recuperado);
    await atualizarPersonagem(atualizado);
    return true;
  }

  /// Aplica punição divina (Zera PM e desativa recuperação)
  Future<void> aplicarPunicaoDivina() async {
    final atualizado = state.personagem.aplicarPunicaoDivina();
    await atualizarPersonagem(atualizado);
  }

  /// Revoga punição divina após penitência
  Future<void> removerPunicaoDivina() async {
    final atualizado = state.personagem.removerPunicaoDivina();
    await atualizarPersonagem(atualizado);
  }

  static const int maxXpPorAdicao = 100000;
  static const int maxXpTotal = 300000;

  /// Adiciona Pontos de Experiência (XP) com validação de limites lógicos
  Future<void> adicionarXP(int valor) async {
    if (valor <= 0) {
      emit(
        state.copyWith(
          mensagemErro: 'Informe um valor de XP positivo maior que zero.',
        ),
      );
      return;
    }
    if (valor > maxXpPorAdicao) {
      emit(
        state.copyWith(
          mensagemErro:
              'Valor muito alto! Adicione no máximo $maxXpPorAdicao XP por vez.',
        ),
      );
      return;
    }
    final anterior = state.personagem;
    final novoTotal = (anterior.experienciaAtual + valor).clamp(0, maxXpTotal);
    final ganhoReal = novoTotal - anterior.experienciaAtual;
    if (ganhoReal <= 0) {
      emit(
        state.copyWith(
          mensagemErro: 'Limite máximo de $maxXpTotal XP já atingido.',
        ),
      );
      return;
    }
    final atualizado = anterior.adicionarXP(ganhoReal);
    String? feedback = '+$ganhoReal XP adicionados!';
    if (!anterior.temXpSuficienteParaSubirNivel &&
        atualizado.temXpSuficienteParaSubirNivel) {
      feedback =
          '+$ganhoReal XP adicionados! Você acumulou XP suficiente para subir para o nível ${atualizado.nivelPersonagem + 1}!';
    }
    await atualizarPersonagem(atualizado, mensagemSucesso: feedback);
  }

  /// Define um valor exato para os Pontos de Experiência (XP) acumulados
  Future<void> definirXP(int novoTotal) async {
    if (novoTotal < 0 || novoTotal > maxXpTotal) {
      emit(
        state.copyWith(
          mensagemErro: 'XP total deve estar entre 0 e $maxXpTotal.',
        ),
      );
      return;
    }
    final atualizado = state.personagem.definirXP(novoTotal);
    await atualizarPersonagem(
      atualizado,
      mensagemSucesso: 'XP total ajustado para ${atualizado.experienciaAtual}.',
    );
  }

  /// Concede ou revoga a autorização do mestre para subir de nível no modo Tabletop
  Future<void> definirPermissaoMestre(bool permitida) async {
    final atualizado = state.personagem.definirPermissaoMestre(permitida);
    await atualizarPersonagem(
      atualizado,
      mensagemSucesso: permitida
          ? 'O mestre autorizou a evolução de nível!'
          : 'A evolução de nível depende de XP ou nova autorização.',
    );
  }

  /// Alterna o modo de mesa (Tabletop) com mestre presente
  Future<void> alternarModoTabletop(bool ativo) async {
    final atualizado = state.personagem.alternarModoTabletop(ativo);
    await atualizarPersonagem(
      atualizado,
      mensagemSucesso: ativo
          ? 'Modo Tabletop ativado: subida de nível controlada por XP / Mestre.'
          : 'Modo Solo ativado: subida de nível livre.',
    );
  }

  // --- DESCANSOS ---

  /// Realiza descanso normal (recupera Nível + CON em PV e Nível em PM)
  Future<void> descansoNormal() async {
    var atualizado = state.personagem.curarPV(
      state.personagem.curaDescansoNormalPV,
    );
    if (!state.personagem.punicaoDivinaAtiva) {
      atualizado = atualizado.recuperarPM(
        state.personagem.curaDescansoNormalPM,
      );
    }
    await atualizarPersonagem(atualizado);
  }

  /// Realiza descanso confortável (o dobro do descanso normal)
  Future<void> descansoConfortavel() async {
    var atualizado = state.personagem.curarPV(
      state.personagem.curaDescansoNormalPV * 2,
    );
    if (!state.personagem.punicaoDivinaAtiva) {
      atualizado = atualizado.recuperarPM(
        state.personagem.curaDescansoNormalPM * 2,
      );
    }
    await atualizarPersonagem(atualizado);
  }

  /// Realiza descanso completo (restaura 100% dos recursos)
  Future<void> descansoCompleto() async {
    var atualizado = state.personagem.restaurarRecursos();
    if (state.personagem.punicaoDivinaAtiva) {
      atualizado = atualizado.copyWith(pmAtual: 0);
    }
    await atualizarPersonagem(atualizado);
  }

  // --- PERÍCIAS (TREINO E BÔNUS "OUTROS") ---

  /// Alterna o treinamento manual em uma perícia (mantendo perícias fixas de classe protegidas)
  Future<bool> alternarTreinoPericia(String periciaKey) async {
    if (state.personagem.ehPericiaTreinadaFixaDeClasse(periciaKey)) {
      emit(
        state.copyWith(
          mensagemErro:
              'Esta perícia é concedida pela sua classe e permanece treinada.',
          anularSucesso: true,
        ),
      );
      return false;
    }

    final upper = periciaKey.toUpperCase();
    final atual = List<String>.from(state.personagem.periciasTreinadas);
    final idx = atual.indexWhere((k) => k.toUpperCase() == upper);
    if (idx >= 0) {
      atual.removeAt(idx);
    } else {
      atual.add(periciaKey);
    }

    await atualizarPersonagem(
      state.personagem.copyWith(periciasTreinadas: atual),
    );
    return true;
  }

  /// Define o valor exato do campo "Outros" (bônus diversos) de uma perícia
  Future<void> definirOutrosBonusPericia(
    String periciaKey,
    int valor, {
    String? motivo,
  }) async {
    final mapa = Map<String, int>.from(state.personagem.outrosBonusPericias);
    final upper = periciaKey.trim().toUpperCase();
    final chaveExistente = mapa.keys.firstWhere(
      (k) => k.toUpperCase() == upper,
      orElse: () => periciaKey,
    );

    final hooks = Map<String, dynamic>.from(state.personagem.escolhasHooks);
    final motivos = hooks['motivos_outros_pericias'] is Map
        ? Map<String, dynamic>.from(hooks['motivos_outros_pericias'] as Map)
        : <String, dynamic>{};

    if (valor == 0) {
      mapa.remove(chaveExistente);
      motivos.remove(upper);
      motivos.remove(periciaKey);
    } else {
      mapa[chaveExistente] = valor.clamp(-20, 30);
      if (motivo != null) {
        final m = motivo.trim();
        if (m.isEmpty) {
          motivos.remove(upper);
        } else {
          motivos[upper] = m;
        }
      }
    }

    if (motivos.isEmpty) {
      hooks.remove('motivos_outros_pericias');
    } else {
      hooks['motivos_outros_pericias'] = motivos;
    }

    await atualizarPersonagem(
      state.personagem.copyWith(
        outrosBonusPericias: mapa,
        escolhasHooks: hooks,
      ),
    );
  }

  // --- EFEITOS TEMPORÁRIOS (BUFFS, DEBUFFS, CONDIÇÕES E NOTAS) ---

  Future<void> adicionarEfeitoTemporario(EfeitoTemporario efeito) async {
    final lista = List<EfeitoTemporario>.from(
      state.personagem.efeitosTemporarios,
    );
    final idx = lista.indexWhere((e) => e.id == efeito.id);
    if (idx >= 0) {
      lista[idx] = efeito;
    } else {
      lista.add(efeito);
    }
    await atualizarPersonagem(
      state.personagem.copyWith(efeitosTemporarios: lista),
    );
  }

  Future<void> atualizarEfeitoTemporario(EfeitoTemporario efeito) async {
    final lista = state.personagem.efeitosTemporarios
        .map((e) => e.id == efeito.id ? efeito : e)
        .toList();
    await atualizarPersonagem(
      state.personagem.copyWith(efeitosTemporarios: lista),
    );
  }

  Future<void> alternarAtivacaoEfeitoTemporario(String efeitoId) async {
    final lista = state.personagem.efeitosTemporarios
        .map((e) => e.id == efeitoId ? e.copyWith(ativo: !e.ativo) : e)
        .toList();
    await atualizarPersonagem(
      state.personagem.copyWith(efeitosTemporarios: lista),
    );
  }

  Future<void> removerEfeitoTemporario(String efeitoId) async {
    final lista = state.personagem.efeitosTemporarios
        .where((e) => e.id != efeitoId)
        .toList();
    await atualizarPersonagem(
      state.personagem.copyWith(efeitosTemporarios: lista),
    );
  }

  Future<void> limparEfeitosTemporarios() async {
    await atualizarPersonagem(
      state.personagem.copyWith(efeitosTemporarios: const []),
    );
  }

  /// Fim de Cena na Ficha: remove efeitos de cena, sustentados e rodadas; MANTÉM efeitos de 1 Dia e permanentes.
  Future<void> encerrarCena() async {
    final restantes = state.personagem.efeitosTemporarios
        .where(
          (e) =>
              e.duracao == DuracaoEfeito.dia ||
              e.duracao == DuracaoEfeito.permanente,
        )
        .toList();
    await atualizarPersonagem(
      state.personagem.copyWith(efeitosTemporarios: restantes),
    );
  }

  /// Fim de Dia (Descanso) na Ficha: remove efeitos de cena e de 1 Dia; MANTÉM apenas permanentes.
  Future<void> encerrarDia({bool dormirComArmaduraPesada = false}) async {
    final restantes = state.personagem.efeitosTemporarios
        .where((e) => e.duracao == DuracaoEfeito.permanente)
        .toList();
    // Seção 2.2: dormir vestindo armadura pesada aplica a condição Fatigado durante o dia.
    if (dormirComArmaduraPesada && state.personagem.usaArmaduraPesada) {
      restantes.add(
        const EfeitoTemporario(
          id: 'cond_fatigado_armadura_pesada',
          nome: 'Fatigado (Dormiu de Armadura Pesada)',
          tipo: TipoEfeitoTemporario.condicao,
          descricao:
              'Dormiu vestindo armadura pesada: sofre condição Fatigado durante o dia (-2 em testes de FOR/DES/CON).',
          modPericias: -2,
          duracao: DuracaoEfeito.dia,
        ),
      );
    }
    await atualizarPersonagem(
      state.personagem.copyWith(efeitosTemporarios: restantes),
      mensagemSucesso:
          dormirComArmaduraPesada && state.personagem.usaArmaduraPesada
              ? 'Dia encerrado — condição Fatigado aplicada por dormir de armadura pesada.'
              : null,
    );
  }

  /// Seção 3.2: ao golpear com escudo, suspende o bônus de Defesa do escudo até o próximo turno.
  Future<void> suspenderDefesaEscudoAteProximoTurno() async {
    final esc = state.personagem.escudoEquipado;
    if (esc == null) return;
    final semAntigo = state.personagem.efeitosTemporarios
        .where((e) => e.id != 'escudo_defesa_suspensa')
        .toList();
    semAntigo.add(
      EfeitoTemporario(
        id: 'escudo_defesa_suspensa',
        nome: 'Escudo sem Defesa (Golpe com ${esc.nome})',
        tipo: TipoEfeitoTemporario.debuff,
        descricao:
            'Bônus defensivo do escudo (+${esc.bonusDefesaEfetivo} Def) suspenso até o seu próximo turno.',
        duracao: DuracaoEfeito.rodadas,
        rodadasRestantes: 1,
      ),
    );
    await atualizarPersonagem(
      state.personagem.copyWith(efeitosTemporarios: semAntigo),
      mensagemSucesso:
          'Golpe com ${esc.nome}: bônus de Defesa do escudo suspenso até o próximo turno.',
    );
  }

  // --- DEFESA, RD PADRÃO, RDs DIVERSAS E PROFICIÊNCIAS EXTRAS ---

  Future<void> definirOutrosBonusDefesa(int valor) async {
    await atualizarPersonagem(
      state.personagem.copyWith(outrosBonusDefesa: valor.clamp(-50, 99)),
    );
  }

  /// Define um deslocamento base personalizado em metros (null restaura a sugestão racial)
  Future<void> definirDeslocamentoCustom(double? metros) async {
    if (metros == null) {
      await atualizarPersonagem(
        state.personagem.copyWith(usarDeslocamentoRacial: true),
        mensagemSucesso:
            'Deslocamento restaurado para a sugestão racial (${state.personagem.deslocamentoRacialSugeridoFormatado}).',
      );
      return;
    }
    final ajustado = metros.clamp(1.5, 99.0);
    await atualizarPersonagem(
      state.personagem.copyWith(deslocamentoCustomMetros: ajustado),
      mensagemSucesso:
          'Deslocamento base ajustado para ${Personagem.formatarMetros(ajustado)}.',
    );
  }

  /// Define o bônus manual ("Outros") de um atributo na ficha (ex: itens mágicos, Aumento de Atributo)
  Future<void> definirOutrosBonusAtributo(String sigla, int valor) async {
    final upper = sigla.toUpperCase();
    final mapa = Map<String, int>.from(state.personagem.outrosBonusAtributos);
    if (valor == 0) {
      mapa.remove(upper);
      mapa.remove(sigla);
    } else {
      mapa[upper] = valor.clamp(-20, 30);
    }
    final atualizado = state.personagem.copyWith(outrosBonusAtributos: mapa);
    await atualizarPersonagem(
      atualizado.copyWith(
        pvAtual: state.personagem.pvAtual.clamp(-999, atualizado.pvTotal),
        pmAtual: state.personagem.pmAtual.clamp(0, atualizado.pmTotal),
      ),
    );
  }

  /// Ajusta diretamente o valor base de um atributo (ex.: Aumento de Atributo).
  Future<void> definirAtributoBase(String sigla, int novoValor) async {
    final upper = sigla.toUpperCase();
    final atualMap = Map<String, Atributo>.from(state.personagem.atributos);
    final existente = atualMap[upper];
    if (existente == null) return;
    atualMap[upper] = existente.copyWith(valor: novoValor.clamp(-5, 30));
    final atualizado = state.personagem.copyWith(atributos: atualMap);
    await atualizarPersonagem(
      atualizado.copyWith(
        pvAtual: state.personagem.pvAtual.clamp(-999, atualizado.pvTotal),
        pmAtual: state.personagem.pmAtual.clamp(0, atualizado.pmTotal),
      ),
    );
  }

  /// Define o tipo (e espécie opcional) do Companheiro Animal do Druida.
  Future<void> definirCompanheiroAnimal(
    String? tipo, {
    String? especie,
  }) async {
    final hooks = Map<String, dynamic>.from(state.personagem.escolhasHooks);
    if (especie != null) {
      if (especie.trim().isEmpty) {
        hooks.remove('druida_companheiro_especie');
      } else {
        hooks['druida_companheiro_especie'] = especie.trim();
      }
    }
    await atualizarPersonagem(
      state.personagem.copyWith(
        tipoCompanheiroAnimal: tipo,
        anularCompanheiro: tipo == null,
        escolhasHooks: hooks,
      ),
    );
  }

  /// Define o Animal Totêmico do Bárbaro (Totem Espiritual) e registra a magia correspondente.
  Future<void> definirTotemEspiritual({
    required String animal,
    required String magiaNome,
  }) async {
    final hooks = Map<String, dynamic>.from(state.personagem.escolhasHooks);
    hooks['barbaro_animal_totemico'] = animal;
    hooks['barbaro_totem_magia'] = magiaNome;

    final magias = List<String>.from(state.personagem.magiasConhecidas);
    final normAlvo = magiaNome.trim().toLowerCase();
    final encontrada = BancoDeMagias.todas.where(
      (m) => m.nome.trim().toLowerCase() == normAlvo,
    );
    if (encontrada.isNotEmpty && !magias.contains(encontrada.first.id)) {
      magias.add(encontrada.first.id);
    }

    await atualizarPersonagem(
      state.personagem.copyWith(
        escolhasHooks: hooks,
        magiasConhecidas: magias,
      ),
    );
  }

  /// Salva uma escolha de classe/habilidade em `escolhasHooks` diretamente pela ficha.
  Future<void> definirEscolhaHookFicha(String chave, dynamic valor) async {
    final hooks = Map<String, dynamic>.from(state.personagem.escolhasHooks);
    if (valor == null) {
      hooks.remove(chave);
    } else {
      hooks[chave] = valor;
    }
    await atualizarPersonagem(state.personagem.copyWith(escolhasHooks: hooks));
  }

  /// Alterna um toggle de combate/classe (ex.: Fúria, Baluarte, Duelo, Marca da Presa, Ataque Furtivo),
  /// descontando PM apenas quando ativado (se custoPmAoAtivar > 0).
  Future<bool> alternarToggleClasse(
    String toggleId, {
    int custoPmAoAtivar = 0,
    String? nomeAcao,
  }) async {
    final p = state.personagem;
    final ativos = Set<String>.from(p.togglesCombateAtivos);
    if (ativos.contains(toggleId)) {
      ativos.remove(toggleId);
      await atualizarPersonagem(p.copyWith(togglesCombateAtivos: ativos));
      return true;
    }
    var atualizado = p;
    if (custoPmAoAtivar > 0) {
      if (p.punicaoDivinaAtiva || p.pmAtual < custoPmAoAtivar) return false;
      atualizado = p.gastarPM(custoPmAoAtivar);
    }
    ativos.add(toggleId);
    await atualizarPersonagem(
      atualizado.copyWith(togglesCombateAtivos: ativos),
    );
    return true;
  }

  /// Adiciona um Golpe Pessoal criado pelo Guerreiro à ficha.
  Future<void> adicionarGolpePessoal(GolpePessoal golpe) async {
    await atualizarPersonagem(
      state.personagem.copyWith(
        golpesPessoais: [...state.personagem.golpesPessoais, golpe],
      ),
    );
  }

  /// Remove um Golpe Pessoal pelo seu `id`.
  Future<void> removerGolpePessoal(String golpeId) async {
    await atualizarPersonagem(
      state.personagem.copyWith(
        golpesPessoais: state.personagem.golpesPessoais
            .where((g) => g.id != golpeId)
            .toList(),
      ),
    );
  }

  /// Adiciona uma Engenhoca à Oficina do Inventor.
  Future<void> adicionarEngenhoca(Engenhoca engenhoca) async {
    await atualizarPersonagem(
      state.personagem.copyWith(
        engenhocas: [...state.personagem.engenhocas, engenhoca],
      ),
    );
  }

  /// Remove uma Engenhoca pelo seu `id`.
  Future<void> removerEngenhoca(String engenhocaId) async {
    await atualizarPersonagem(
      state.personagem.copyWith(
        engenhocas: state.personagem.engenhocas
            .where((e) => e.id != engenhocaId)
            .toList(),
      ),
    );
  }

  /// Registra uma ativação diária da Engenhoca (eleva CD em +5 para o próximo uso hoje).
  Future<void> ativarEngenhoca(String engenhocaId) async {
    final atualizadas = state.personagem.engenhocas.map((e) {
      if (e.id != engenhocaId) return e;
      return e.copyWith(usosHoje: e.usosHoje + 1);
    }).toList();
    await atualizarPersonagem(
      state.personagem.copyWith(engenhocas: atualizadas),
    );
  }

  /// Alterna o estado de enguiço (enguiçada/reparada) de uma Engenhoca.
  Future<void> definirEnguicoEngenhoca(
    String engenhocaId,
    bool enguicado,
  ) async {
    final atualizadas = state.personagem.engenhocas.map((e) {
      if (e.id != engenhocaId) return e;
      return e.copyWith(enguicado: enguicado);
    }).toList();
    await atualizarPersonagem(
      state.personagem.copyWith(engenhocas: atualizadas),
    );
  }

  /// Zera os usos diários de todas as Engenhocas (novo dia / descanso).
  Future<void> resetarUsosDiariosEngenhocas() async {
    final atualizadas = state.personagem.engenhocas
        .map((e) => e.copyWith(usosHoje: 0))
        .toList();
    await atualizarPersonagem(
      state.personagem.copyWith(engenhocas: atualizadas),
    );
  }

  /// Define o bônus manual ("Outros") de PV Máximo
  Future<void> definirOutrosBonusPV(int valor, {String? motivo}) async {
    final clamped = valor.clamp(-200, 999);
    final hooks = Map<String, dynamic>.from(state.personagem.escolhasHooks);
    if (clamped == 0) {
      hooks.remove('motivo_outros_pv');
    } else if (motivo != null) {
      final limpo = motivo.trim();
      if (limpo.isEmpty) {
        hooks.remove('motivo_outros_pv');
      } else {
        hooks['motivo_outros_pv'] = limpo;
      }
    }
    final atualizado = state.personagem.copyWith(
      outrosBonusPV: clamped,
      escolhasHooks: hooks,
    );
    await atualizarPersonagem(
      atualizado.copyWith(
        pvAtual: state.personagem.pvAtual.clamp(-999, atualizado.pvTotal),
      ),
    );
  }

  /// Define o bônus manual ("Outros") de PM Máximo
  Future<void> definirOutrosBonusPM(int valor, {String? motivo}) async {
    final clamped = valor.clamp(-200, 999);
    final hooks = Map<String, dynamic>.from(state.personagem.escolhasHooks);
    if (clamped == 0) {
      hooks.remove('motivo_outros_pm');
    } else if (motivo != null) {
      final limpo = motivo.trim();
      if (limpo.isEmpty) {
        hooks.remove('motivo_outros_pm');
      } else {
        hooks['motivo_outros_pm'] = limpo;
      }
    }
    final atualizado = state.personagem.copyWith(
      outrosBonusPM: clamped,
      escolhasHooks: hooks,
    );
    await atualizarPersonagem(
      atualizado.copyWith(
        pmAtual: state.personagem.pmAtual.clamp(0, atualizado.pmTotal),
      ),
    );
  }

  /// Adiciona um poder extra/livre ou customizado diretamente em `poderesGerais`
  Future<bool> adicionarPoderExtra(Poder poder) async {
    final k = poder.key.trim().toLowerCase();
    if (k.isEmpty || state.personagem.chavesPoderesAtivos.contains(k)) {
      return false;
    }
    final lista = [...state.personagem.poderesGerais, poder];
    await atualizarPersonagem(
      state.personagem.copyWith(poderesGerais: lista),
      mensagemSucesso: 'Poder "${poder.nome}" adicionado à ficha!',
    );
    return true;
  }

  /// Remove um poder extra/customizado de `poderesGerais`
  Future<void> removerPoderExtra(String poderKey) async {
    final upper = poderKey.trim().toUpperCase();
    final lista = state.personagem.poderesGerais
        .where((p) => p.key.trim().toUpperCase() != upper)
        .toList();
    await atualizarPersonagem(
      state.personagem.copyWith(poderesGerais: lista),
      mensagemSucesso: 'Poder removido da ficha.',
    );
  }

  Future<void> definirRdPadrao(int valor) async {
    await atualizarPersonagem(
      state.personagem.copyWith(rdPadrao: valor.clamp(0, 99)),
    );
  }

  Future<void> ajustarRdPadrao(int delta) async {
    await definirRdPadrao(state.personagem.rdPadrao + delta);
  }

  Future<void> adicionarRdDiversa(String descricao) async {
    final texto = descricao.trim();
    if (texto.isEmpty) return;
    final lista = [...state.personagem.rdsDiversas, texto];
    await atualizarPersonagem(state.personagem.copyWith(rdsDiversas: lista));
  }

  Future<void> removerRdDiversa(int index) async {
    final lista = List<String>.from(state.personagem.rdsDiversas);
    if (index < 0 || index >= lista.length) return;
    lista.removeAt(index);
    await atualizarPersonagem(state.personagem.copyWith(rdsDiversas: lista));
  }

  Future<void> adicionarRdEspecifica({
    required String tipo,
    required int valor,
    String origem = '',
  }) async {
    final t = tipo.trim();
    final v = valor.clamp(1, 50);
    if (t.isEmpty) return;
    final hooks = Map<String, dynamic>.from(state.personagem.escolhasHooks);
    final atuais = hooks['rds_especificas'] is List
        ? List<dynamic>.from(hooks['rds_especificas'] as List)
        : <dynamic>[];
    atuais.add({'tipo': t, 'valor': v, 'origem': origem.trim()});
    hooks['rds_especificas'] = atuais;
    await atualizarPersonagem(state.personagem.copyWith(escolhasHooks: hooks));
  }

  Future<void> removerRdEspecifica(int index) async {
    final hooks = Map<String, dynamic>.from(state.personagem.escolhasHooks);
    if (hooks['rds_especificas'] is! List) return;
    final atuais = List<dynamic>.from(hooks['rds_especificas'] as List);
    if (index < 0 || index >= atuais.length) return;
    atuais.removeAt(index);
    if (atuais.isEmpty) {
      hooks.remove('rds_especificas');
    } else {
      hooks['rds_especificas'] = atuais;
    }
    await atualizarPersonagem(state.personagem.copyWith(escolhasHooks: hooks));
  }

  Future<void> marcarAvisoInicialFichaVisto() async {
    if (state.personagem.escolhasHooks['aviso_inicial_ficha_visto'] == true) {
      return;
    }
    final hooks = Map<String, dynamic>.from(state.personagem.escolhasHooks)
      ..['aviso_inicial_ficha_visto'] = true;
    await atualizarPersonagem(state.personagem.copyWith(escolhasHooks: hooks));
  }

  Future<void> adicionarProficienciaExtra(String descricao) async {
    final texto = descricao.trim();
    if (texto.isEmpty) return;
    final lista = [...state.personagem.proficienciasExtras, texto];
    await atualizarPersonagem(
      state.personagem.copyWith(proficienciasExtras: lista),
    );
  }

  Future<void> removerProficienciaExtra(int index) async {
    final lista = List<String>.from(state.personagem.proficienciasExtras);
    if (index < 0 || index >= lista.length) return;
    lista.removeAt(index);
    await atualizarPersonagem(
      state.personagem.copyWith(proficienciasExtras: lista),
    );
  }

  // --- MAGIAS E CD DE RESISTÊNCIA ---

  Future<void> definirOutrosBonusCDMagia(int valor) async {
    await atualizarPersonagem(
      state.personagem.copyWith(outrosBonusCDMagia: valor.clamp(-20, 30)),
    );
  }

  Future<void> adicionarCdEspecificaMagia({
    required String categoria,
    required String alvo,
    required int bonus,
    String origem = '',
  }) async {
    final a = alvo.trim();
    final b = bonus.clamp(-20, 30);
    if (a.isEmpty || b == 0) return;
    final hooks = Map<String, dynamic>.from(state.personagem.escolhasHooks);
    final atuais = hooks['cds_especificas_magia'] is List
        ? List<dynamic>.from(hooks['cds_especificas_magia'] as List)
        : <dynamic>[];
    atuais.add({
      'categoria': categoria.trim(),
      'alvo': a,
      'bonus': b,
      'origem': origem.trim(),
    });
    hooks['cds_especificas_magia'] = atuais;
    await atualizarPersonagem(state.personagem.copyWith(escolhasHooks: hooks));
  }

  Future<void> removerCdEspecificaMagia(int index) async {
    final hooks = Map<String, dynamic>.from(state.personagem.escolhasHooks);
    if (hooks['cds_especificas_magia'] is! List) return;
    final atuais = List<dynamic>.from(hooks['cds_especificas_magia'] as List);
    if (index < 0 || index >= atuais.length) return;
    atuais.removeAt(index);
    if (atuais.isEmpty) {
      hooks.remove('cds_especificas_magia');
    } else {
      hooks['cds_especificas_magia'] = atuais;
    }
    await atualizarPersonagem(state.personagem.copyWith(escolhasHooks: hooks));
  }

  Future<bool> adicionarMagiaConhecida(
    String magiaId, {
    bool validarCirculoClasse = false,
  }) async {
    if (state.personagem.magiasConhecidas.contains(magiaId)) return false;

    if (validarCirculoClasse) {
      try {
        final magia = BancoDeMagias.getById(magiaId);
        if (!AprendizadoMagiaService.podeAprenderMagiaNoPersonagem(
          state.personagem,
          magia,
        )) {
          emit(
            state.copyWith(
              mensagemErro:
                  '[RV07] A magia "${magia.nome}" (${magia.circulo}º Círculo ${magia.tipo}) exige nível superior na classe conjuradora correspondente.',
              anularSucesso: true,
            ),
          );
          return false;
        }
      } catch (_) {}
    }

    final lista = [...state.personagem.magiasConhecidas, magiaId];
    await atualizarPersonagem(
      state.personagem.copyWith(magiasConhecidas: lista),
    );
    return true;
  }

  Future<void> removerMagiaConhecida(String magiaId) async {
    final lista = state.personagem.magiasConhecidas
        .where((id) => id != magiaId)
        .toList();
    final hooks = Map<String, dynamic>.from(state.personagem.escolhasHooks);
    final memRaw = hooks['mago_magias_memorizadas'];
    if (memRaw is List) {
      hooks['mago_magias_memorizadas'] = memRaw
          .map((e) => e.toString())
          .where((id) => id != magiaId)
          .toList();
    }
    await atualizarPersonagem(
      state.personagem.copyWith(magiasConhecidas: lista, escolhasHooks: hooks),
    );
  }

  /// Alterna uma magia no conjunto diário de magias memorizadas do Grimório (Arcanista — Mago).
  Future<bool> alternarMagiaMemorizadaMago(String magiaId) async {
    final p = state.personagem;
    if (!p.magiasConhecidas.contains(magiaId)) return false;
    final atuais = List<String>.from(p.magiasMemorizadasMago);
    if (atuais.contains(magiaId)) {
      atuais.remove(magiaId);
    } else {
      final limite = p.limiteMagiasMemorizadasMago;
      if (atuais.length >= limite) {
        emit(
          state.copyWith(
            mensagemErro:
                'Grimório: você já memorizou o limite diário de $limite magia(s) (metade do grimório).',
            anularSucesso: true,
          ),
        );
        return false;
      }
      atuais.add(magiaId);
    }
    final hooks = Map<String, dynamic>.from(p.escolhasHooks)
      ..['mago_magias_memorizadas'] = atuais;
    await atualizarPersonagem(p.copyWith(escolhasHooks: hooks));
    return true;
  }

  /// Limpa as magias memorizadas do Mago (ex.: após um descanso para preparar o grimório do dia).
  Future<void> limparMemorizacaoMago() async {
    final p = state.personagem;
    final hooks = Map<String, dynamic>.from(p.escolhasHooks)
      ..remove('mago_magias_memorizadas');
    await atualizarPersonagem(p.copyWith(escolhasHooks: hooks));
  }

  /// Compra (ou obtém livremente) um item, arma ou proteção da Loja T20.
  Future<bool> comprarItemLoja({
    required String nome,
    required double precoTibar,
    required num espacos,
    Arma? arma,
    Protecao? protecao,
    bool descontarTibares = true,
  }) async {
    final p = state.personagem;
    int tc = p.tibaresCobre;
    int tp = p.tibares;
    int to = p.tibaresOuro;

    if (descontarTibares && precoTibar > 0) {
      final custoEmCobre = (precoTibar * 10).round();
      final totalEmCobre = tc + (tp * 10) + (to * 100);
      if (totalEmCobre < custoEmCobre) {
        emit(
          state.copyWith(
            mensagemErro:
                'Tibares insuficientes para comprar "$nome" (custa T\$ ${precoTibar % 1 == 0 ? precoTibar.toInt() : precoTibar.toStringAsFixed(1)}).',
            anularSucesso: true,
          ),
        );
        return false;
      }
      // Preserva a divisão atual de moedas quando T$ (prata) cobre o preço inteiro
      if (custoEmCobre % 10 == 0 && tp >= custoEmCobre ~/ 10) {
        tp -= custoEmCobre ~/ 10;
      } else {
        final restante = totalEmCobre - custoEmCobre;
        to = restante ~/ 100;
        tp = (restante % 100) ~/ 10;
        tc = restante % 10;
      }
    }

    var atualizado = p.copyWith(
      tibaresCobre: tc,
      tibares: tp,
      tibaresOuro: to,
    );

    if (arma != null) {
      atualizado = atualizado.copyWith(armas: [...atualizado.armas, arma]);
    } else if (protecao != null) {
      final ehEscudo =
          protecao.tipo == TipoProtecao.escudoLeve ||
          protecao.tipo == TipoProtecao.escudoPesado;
      if (ehEscudo && atualizado.escudoEquipado == null) {
        atualizado = atualizado.copyWith(escudoEquipado: protecao);
      } else if (!ehEscudo &&
          !atualizado.ehGolem &&
          atualizado.armaduraEquipada == null) {
        atualizado = atualizado.copyWith(armaduraEquipada: protecao);
      } else {
        final espStr = espacos % 1 == 0 ? '${espacos.toInt()}' : '$espacos';
        atualizado = atualizado.copyWith(
          itensInventario: [
            ...atualizado.itensInventario,
            '${protecao.nome} ($espStr esp)',
          ],
        );
      }
    } else {
      final espStr = espacos % 1 == 0 ? '${espacos.toInt()}' : '$espacos';
      atualizado = atualizado.copyWith(
        itensInventario: [
          ...atualizado.itensInventario,
          '$nome ($espStr esp)',
        ],
      );
    }

    await atualizarPersonagem(
      atualizado,
      mensagemSucesso: descontarTibares && precoTibar > 0
          ? '$nome comprado!'
          : '$nome adicionado ao inventário!',
    );
    return true;
  }

  // --- INVENTÁRIO, SLOTS DE ITENS VESTIDOS E TIBARES ---

  /// Slot 1 de item vestido (Armadura)
  Future<void> equiparArmadura(Protecao? armadura) async {
    final atualizado = armadura == null
        ? state.personagem.copyWith(anularArmadura: true)
        : state.personagem.copyWith(armaduraEquipada: armadura);
    await atualizarPersonagem(atualizado);
  }

  /// Escudo empunhado
  Future<void> equiparEscudo(Protecao? escudo) async {
    final atualizado = escudo == null
        ? state.personagem.copyWith(anularEscudo: true)
        : state.personagem.copyWith(escudoEquipado: escudo);
    await atualizarPersonagem(atualizado);
  }

  /// Slots 2, 3 e 4 de itens vestidos (`slotIndex` de 1 a 3)
  Future<void> salvarItemVestidoExtra(ItemVestido item) async {
    if (item.nome.trim().isEmpty) {
      await removerItemVestidoExtra(item.slotIndex);
      return;
    }
    final lista = List<ItemVestido>.from(state.personagem.itensVestidosExtras);
    final idx = lista.indexWhere((i) => i.slotIndex == item.slotIndex);
    if (idx >= 0) {
      lista[idx] = item;
    } else {
      lista.add(item);
    }
    lista.sort((a, b) => a.slotIndex.compareTo(b.slotIndex));
    await atualizarPersonagem(
      state.personagem.copyWith(itensVestidosExtras: lista),
    );
  }

  Future<void> removerItemVestidoExtra(int slotIndex) async {
    final lista = state.personagem.itensVestidosExtras
        .where((i) => i.slotIndex != slotIndex)
        .toList();
    await atualizarPersonagem(
      state.personagem.copyWith(itensVestidosExtras: lista),
    );
  }

  Future<void> adicionarItemMochila(String item) async {
    final texto = item.trim();
    if (texto.isEmpty) return;
    final lista = [...state.personagem.itensInventario, texto];
    await atualizarPersonagem(
      state.personagem.copyWith(itensInventario: lista),
    );
  }

  Future<void> editarItemMochila(int index, String novoNome) async {
    final texto = novoNome.trim();
    final lista = List<String>.from(state.personagem.itensInventario);
    if (index < 0 || index >= lista.length) return;
    if (texto.isEmpty) {
      lista.removeAt(index);
    } else {
      lista[index] = texto;
    }
    await atualizarPersonagem(
      state.personagem.copyWith(itensInventario: lista),
    );
  }

  Future<void> removerItemMochila(int index) async {
    final lista = List<String>.from(state.personagem.itensInventario);
    if (index < 0 || index >= lista.length) return;
    lista.removeAt(index);
    await atualizarPersonagem(
      state.personagem.copyWith(itensInventario: lista),
    );
  }

  Future<void> adicionarArmaInventario(Arma arma) async {
    final lista = [...state.personagem.armas, arma];
    await atualizarPersonagem(state.personagem.copyWith(armas: lista));
  }

  Future<void> atualizarArmaInventario(int index, Arma armaAtualizada) async {
    final lista = List<Arma>.from(state.personagem.armas);
    if (index < 0 || index >= lista.length) return;
    lista[index] = armaAtualizada;
    await atualizarPersonagem(state.personagem.copyWith(armas: lista));
  }

  Future<void> removerArmaInventario(int index) async {
    final lista = List<Arma>.from(state.personagem.armas);
    if (index < 0 || index >= lista.length) return;
    lista.removeAt(index);
    await atualizarPersonagem(state.personagem.copyWith(armas: lista));
  }

  Future<void> adicionarItemGeral(
    ItemGeral item, {
    bool vestirEmSlotLivre = false,
  }) async {
    if (vestirEmSlotLivre && item.ehVestido) {
      final ocupados = state.personagem.itensVestidosExtras
          .map((e) => e.slotIndex)
          .toSet();
      int? slotLivre;
      for (final s in [1, 2, 3]) {
        if (!ocupados.contains(s)) {
          slotLivre = s;
          break;
        }
      }
      if (slotLivre != null) {
        await salvarItemVestidoExtra(
          ItemVestido(
            slotIndex: slotLivre,
            nome: item.nome,
            beneficio: item.efeitoResumo,
            espacos: item.espacos,
            bonusDefesa: item.bonusDefesa,
            bonusCDMagia: item.bonusCDMagia,
            bonusPericias: item.bonusPericias,
          ),
        );
        return;
      }
    }
    await adicionarItemMochila(item.nome);
  }

  Future<void> definirTibares({int? cobre, int? prata, int? ouro}) async {
    await atualizarPersonagem(
      state.personagem.copyWith(
        tibaresCobre: cobre != null ? max(0, cobre) : null,
        tibares: prata != null ? max(0, prata) : null,
        tibaresOuro: ouro != null ? max(0, ouro) : null,
      ),
    );
  }

  Future<void> ajustarTibares({
    int deltaCobre = 0,
    int deltaPrata = 0,
    int deltaOuro = 0,
  }) async {
    await definirTibares(
      cobre: state.personagem.tibaresCobre + deltaCobre,
      prata: state.personagem.tibares + deltaPrata,
      ouro: state.personagem.tibaresOuro + deltaOuro,
    );
  }

  // --- IDENTIDADE, ANOTAÇÕES E PROGRESSÃO ---

  Future<void> atualizarCabecalhoIdentidade({
    String? nome,
    int? idade,
    String? alinhamento,
  }) async {
    await atualizarPersonagem(
      state.personagem.copyWith(
        nome: nome?.trim().isNotEmpty == true ? nome!.trim() : null,
        idade: idade != null ? max(1, idade) : null,
        alinhamento: alinhamento?.trim().isNotEmpty == true
            ? alinhamento!.trim()
            : null,
      ),
    );
  }

  Future<void> atualizarAnotacoes(String texto) async {
    if (texto == state.personagem.anotacoes) return;
    await atualizarPersonagem(state.personagem.copyWith(anotacoes: texto));
  }

  Future<void> atualizarBiografiaFisica({
    String? descricaoAparencia,
    String? tamanho,
    String? peso,
    String? altura,
  }) async {
    await atualizarPersonagem(
      state.personagem.copyWith(
        descricaoAparencia: descricaoAparencia,
        tamanho: tamanho,
        peso: peso,
        altura: altura,
      ),
    );
  }

  Future<void> salvarNotaProgressaoNivel(int nivel, String nota) async {
    final mapa = Map<int, String>.from(
      state.personagem.notasProgressaoPorNivel,
    );
    final texto = nota.trim();
    if (texto.isEmpty) {
      mapa.remove(nivel);
    } else {
      mapa[nivel] = texto;
    }
    await atualizarPersonagem(
      state.personagem.copyWith(notasProgressaoPorNivel: mapa),
    );
  }

  /// Atualiza o caminho da imagem de foto do herói
  Future<void> atualizarFoto(String caminho) async {
    final atualizado = state.personagem.copyWith(caminhoFoto: caminho);
    await atualizarPersonagem(atualizado);
  }

  /// Remove o retrato do herói
  Future<void> removerFoto() async {
    final atualizado = state.personagem.copyWith(anularFoto: true);
    await atualizarPersonagem(atualizado);
  }

  // --- RESGATES DE USO ÚNICO (BENEFÍCIOS DE 1º NÍVEL: ESPECIALISTA, PROTÓTIPO, ESPÓLIO) ---

  /// Resgate único de Especialista (Ladino): registra max(1, INT) perícias treinadas
  /// nas quais o Ladino pode gastar 1 PM para dobrar o bônus de treinamento.
  Future<void> resgatarEspecialistaLadino(List<String> periciasKeys) async {
    final p = state.personagem;
    final hooks = Map<String, dynamic>.from(p.escolhasHooks)
      ..['ladino_especialista_pericias'] = periciasKeys
          .map((k) => k.trim().toUpperCase())
          .toList()
      ..['ladino_especialista_concluido'] = true;

    await atualizarPersonagem(
      p.copyWith(escolhasHooks: hooks),
      mensagemSucesso: 'Especialista configurado com sucesso!',
    );
  }

  /// Resgate único de Protótipo (Inventor): item superior (+1 melhoria) ou 10 alquímicos até T$ 500.
  /// Garante que o item ocupe espaço real no inventário (`espacos`).
  Future<void> resgatarPrototipoInventor({
    required String descricaoItem,
    Arma? arma,
    int espacos = 1,
  }) async {
    final p = state.personagem;
    final itens = List<String>.from(p.itensInventario)
      ..removeWhere((i) => i.startsWith('Protótipo ('));
    final armas = List<Arma>.from(p.armas);

    if (arma != null) {
      armas.add(arma);
    } else if (descricaoItem.trim().isNotEmpty) {
      final texto = descricaoItem.trim();
      final jaTemEspaco = RegExp(r'\(\d+\s*esp', caseSensitive: false)
          .hasMatch(texto);
      itens.add(jaTemEspaco ? texto : '$texto ($espacos esp.)');
    }

    final hooks = Map<String, dynamic>.from(p.escolhasHooks)
      ..['inventor_prototipo_concluido'] = true
      ..['inventor_prototipo_item'] = descricaoItem.trim();

    await atualizarPersonagem(
      p.copyWith(armas: armas, itensInventario: itens, escolhasHooks: hooks),
      mensagemSucesso: 'Protótipo resgatado: ${descricaoItem.trim()}',
    );
  }

  /// Resgate único de Espólio (Nobre): item gratuito de até T$ 2.000.
  Future<void> resgatarEspolioNobre({
    required String descricaoItem,
    Arma? arma,
    Protecao? protecao,
  }) async {
    final p = state.personagem;
    final itens = List<String>.from(p.itensInventario)
      ..removeWhere((i) => i.startsWith('Espólio ('));
    final armas = List<Arma>.from(p.armas);
    var armaduraEq = p.armaduraEquipada;
    var escudoEq = p.escudoEquipado;

    if (arma != null) {
      armas.add(arma);
    } else if (protecao != null) {
      if (protecao.ehEscudo && escudoEq == null) {
        escudoEq = protecao;
      } else if (!protecao.ehEscudo && armaduraEq == null && !p.ehGolem) {
        armaduraEq = protecao;
      } else {
        itens.add('${protecao.nome} (Espólio)');
      }
    } else if (descricaoItem.trim().isNotEmpty) {
      itens.add(descricaoItem.trim());
    }

    final hooks = Map<String, dynamic>.from(p.escolhasHooks)
      ..['nobre_espolio_concluido'] = true
      ..['nobre_espolio_item'] = descricaoItem.trim();

    await atualizarPersonagem(
      p.copyWith(
        armas: armas,
        itensInventario: itens,
        armaduraEquipada: armaduraEq,
        escudoEquipado: escudoEq,
        escolhasHooks: hooks,
      ),
      mensagemSucesso: 'Espólio resgatado: ${descricaoItem.trim()}',
    );
  }
}
