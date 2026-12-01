import 'dart:async';
import 'dart:math';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../domain/entities/equipamento/arma.dart';
import '../../../domain/entities/equipamento/item_geral.dart';
import '../../../domain/entities/equipamento/item_vestido.dart';
import '../../../domain/entities/equipamento/protecao.dart';
import '../../../domain/entities/habilidades_complexas/linhagem_arcanista.dart';
import '../../../domain/entities/personagem/classe.dart';
import '../../../domain/entities/personagem/classe_do_personagem.dart';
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
      final atualizado = MotorMulticlasseService.adquirirNivelEmClasse(
        personagem: state.personagem,
        classeEscolhida: classeEscolhida,
        caminhoInicial: caminho,
        linhagemInicial: linhagem,
      );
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
        atualizado = MotorMulticlasseService.adquirirNivelEmClasse(
          personagem: atualizado,
          classeEscolhida: cl.classeDefinicao,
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

  /// Adiciona uma nova classe (Multiclasse) no Nível 1 ou sobe +1 nível caso já possua a classe.
  Future<bool> adicionarMulticlasse(
    Classe novaClasseDefinicao, {
    CaminhoDeClasse? caminho,
    Linhagem? linhagem,
  }) async {
    return subirNivelSelecionandoClasse(
      novaClasseDefinicao,
      caminho: caminho,
      linhagem: linhagem,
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
  }) async {
    final anterior = state.personagem;
    final sucesso = await adicionarMulticlasse(
      novaClasseDefinicao,
      caminho: caminho,
      linhagem: linhagem,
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

  /// Adiciona Pontos de Experiência (XP)
  Future<void> adicionarXP(int valor) async {
    if (valor <= 0) return;
    final anterior = state.personagem;
    final atualizado = anterior.adicionarXP(valor);
    String? feedback = '+$valor XP adicionados!';
    if (!anterior.temXpSuficienteParaSubirNivel &&
        atualizado.temXpSuficienteParaSubirNivel) {
      feedback =
          '+$valor XP adicionados! Você acumulou XP suficiente para subir para o nível ${atualizado.nivelPersonagem + 1}!';
    }
    await atualizarPersonagem(atualizado, mensagemSucesso: feedback);
  }

  /// Define um valor exato para os Pontos de Experiência (XP) acumulados
  Future<void> definirXP(int novoTotal) async {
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
  Future<void> definirOutrosBonusPericia(String periciaKey, int valor) async {
    final mapa = Map<String, int>.from(state.personagem.outrosBonusPericias);
    final chaveExistente = mapa.keys.firstWhere(
      (k) => k.toUpperCase() == periciaKey.toUpperCase(),
      orElse: () => periciaKey,
    );

    if (valor == 0) {
      mapa.remove(chaveExistente);
    } else {
      mapa[chaveExistente] = valor.clamp(-50, 99);
    }

    await atualizarPersonagem(
      state.personagem.copyWith(outrosBonusPericias: mapa),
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

  /// Define o bônus manual ("Outros") de PV Máximo
  Future<void> definirOutrosBonusPV(int valor) async {
    final atualizado = state.personagem.copyWith(
      outrosBonusPV: valor.clamp(-200, 999),
    );
    await atualizarPersonagem(
      atualizado.copyWith(
        pvAtual: state.personagem.pvAtual.clamp(-999, atualizado.pvTotal),
      ),
    );
  }

  /// Define o bônus manual ("Outros") de PM Máximo
  Future<void> definirOutrosBonusPM(int valor) async {
    final atualizado = state.personagem.copyWith(
      outrosBonusPM: valor.clamp(-200, 999),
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
      state.personagem.copyWith(outrosBonusCDMagia: valor.clamp(-50, 99)),
    );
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
    await atualizarPersonagem(
      state.personagem.copyWith(magiasConhecidas: lista),
    );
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
}
