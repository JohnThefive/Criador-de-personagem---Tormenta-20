import '../../entities/combate/efeito_ativo_combate.dart';
import '../../entities/habilidades/modelos_habilidade_duracao.dart';
import '../../entities/magia/magia.dart';
import 'resolver_magia_service.dart';

/// Modos genéricos de aplicação de qualquer magia em combate (Arena e LAN).
/// O jogador lê a descrição da magia e escolhe (ou aceita a sugestão inicial)
/// como aplicar o efeito no motor de combate.
enum ModoAplicacaoMagia {
  danoOuCura,
  efeitoStat,
  invocacaoOuArea,
  utilidadeLog,
}

/// Sugestão inicial extraída dos metadados e descrição da magia.
class SugestaoMagiaCombate {
  final ModoAplicacaoMagia modoInicial;
  final bool ehCura;
  final bool ehPessoalSemArea;
  final List<ModificadorStatEfeito> modificadoresSugeridos;
  final String? condicaoSugerida;
  final TipoDuracao duracaoTipo;
  final UnidadeDuracao unidadeDuracao;
  final int duracaoRodadas;

  const SugestaoMagiaCombate({
    required this.modoInicial,
    this.ehCura = false,
    this.ehPessoalSemArea = false,
    this.modificadoresSugeridos = const [],
    this.condicaoSugerida,
    this.duracaoTipo = TipoDuracao.cena,
    this.unidadeDuracao = UnidadeDuracao.outra,
    this.duracaoRodadas = 10,
  });
}

/// Analisa qualquer magia de Tormenta 20 para sugerir o modo de aplicação
/// mais fiel às regras (sem forçar dano em magias de buff, cura, invocação ou utilidade).
class ClassificadorMagiaCombate {
  const ClassificadorMagiaCombate._();

  static final RegExp _regexDado = RegExp(
    r'(\d+)\s*d\s*(2|4|6|8|10|12|20|100)(?:\s*([+-])\s*(\d+))?\b',
    caseSensitive: false,
  );

  static const List<String> condicoesComunsT20 = [
    'Abalado',
    'Agarrado',
    'Apavorado',
    'Atordoado',
    'Caído',
    'Cego',
    'Confuso',
    'Desprevenido',
    'Enfeitiçado',
    'Enjoado',
    'Enredado',
    'Envenenado',
    'Fatigado',
    'Fraco',
    'Imóvel',
    'Lento',
    'Ofuscado',
    'Paralisado',
    'Pasmo',
    'Sangrando',
    'Surdo',
    'Vulnerável',
  ];

  static SugestaoMagiaCombate analisar(
    Magia magia, {
    ConjuracaoResolvida? resolucao,
    TipoArea? tipoAreaDetectada,
  }) {
    final nomeLower = magia.nome.toLowerCase();
    final descLower = magia.descricao.toLowerCase();
    final alcanceLower = magia.alcance.tipo.toLowerCase();
    final duracaoParsed = ConjuracaoResolvida.interpretarDuracao(
      resolucao?.duracao ?? magia.duracao.tipo,
    );

    final ehPessoalSemArea =
        alcanceLower.contains('pessoal') && tipoAreaDetectada == null;

    // 1. Invocação / Área Persistente
    final temInvocacao =
        resolucao?.invocacaoResolvida != null ||
        nomeLower.startsWith('conjurar ') ||
        nomeLower.startsWith('invocar ') ||
        nomeLower.contains('servo invisível') ||
        (descLower.contains('você conjura') &&
            (descLower.contains('criatura') ||
                descLower.contains('monstro') ||
                descLower.contains('esqueleto')));
    if (temInvocacao || (resolucao?.areaMovel ?? false)) {
      return SugestaoMagiaCombate(
        modoInicial: ModoAplicacaoMagia.invocacaoOuArea,
        ehPessoalSemArea: false,
        duracaoTipo: duracaoParsed.tipo,
        unidadeDuracao: duracaoParsed.unidade,
        duracaoRodadas: duracaoParsed.rodadas > 0 ? duracaoParsed.rodadas : 10,
      );
    }

    // 2. Cura / PV
    final ehCura =
        (resolucao?.ehCura ?? false) ||
        nomeLower.contains('curar') ||
        descLower.contains('cura ') ||
        descLower.contains('recupera ') && descLower.contains('pv') ||
        descLower.contains('pontos de vida temporários');
    if (ehCura && _regexDado.hasMatch(descLower)) {
      return SugestaoMagiaCombate(
        modoInicial: ModoAplicacaoMagia.danoOuCura,
        ehCura: true,
        ehPessoalSemArea: ehPessoalSemArea,
        duracaoTipo: duracaoParsed.tipo,
        unidadeDuracao: duracaoParsed.unidade,
        duracaoRodadas: duracaoParsed.rodadas > 0 ? duracaoParsed.rodadas : 10,
      );
    }

    // 3. Modificadores de estatísticas (do ResolverMagiaService ou extraídos do texto)
    final mods = <ModificadorStatEfeito>[
      ...?resolucao?.modificadores,
    ];
    if (mods.isEmpty) {
      mods.addAll(extrairModificadoresDaDescricao(magia.descricao));
    }

    // 4. Condição sugerida
    String? condicaoSugerida;
    for (final c in condicoesComunsT20) {
      if (descLower.contains(c.toLowerCase())) {
        condicaoSugerida = c;
        break;
      }
    }

    // 5. Dano explícito na descrição
    final temDadoDano =
        _regexDado.hasMatch(descLower) &&
        (descLower.contains('dano') ||
            descLower.contains('sofre') ||
            descLower.contains('perde'));

    // Se tem dano explícito e não é puramente buff pessoal, prioriza Dano/Cura
    if (temDadoDano && !ehPessoalSemArea && mods.isEmpty) {
      return SugestaoMagiaCombate(
        modoInicial: ModoAplicacaoMagia.danoOuCura,
        ehCura: false,
        ehPessoalSemArea: false,
        condicaoSugerida: condicaoSugerida,
        duracaoTipo: duracaoParsed.tipo,
        unidadeDuracao: duracaoParsed.unidade,
        duracaoRodadas: duracaoParsed.rodadas > 0 ? duracaoParsed.rodadas : 10,
      );
    }

    // Se tem modificadores (ex: Armadura Arcana +4 Def, Bênção +1 Atq/Dano, Escudo da Fé +2 Def)
    if (mods.isNotEmpty) {
      return SugestaoMagiaCombate(
        modoInicial: ModoAplicacaoMagia.efeitoStat,
        ehCura: false,
        ehPessoalSemArea: ehPessoalSemArea,
        modificadoresSugeridos: mods,
        condicaoSugerida: condicaoSugerida,
        duracaoTipo: duracaoParsed.tipo,
        unidadeDuracao: duracaoParsed.unidade,
        duracaoRodadas: duracaoParsed.rodadas > 0 ? duracaoParsed.rodadas : 10,
      );
    }

    // Dano explícito mesmo com alcance pessoal (ex: Leque Cromático em cone)
    if (temDadoDano) {
      return SugestaoMagiaCombate(
        modoInicial: ModoAplicacaoMagia.danoOuCura,
        ehCura: false,
        ehPessoalSemArea: ehPessoalSemArea,
        condicaoSugerida: condicaoSugerida,
        duracaoTipo: duracaoParsed.tipo,
        unidadeDuracao: duracaoParsed.unidade,
        duracaoRodadas: duracaoParsed.rodadas > 0 ? duracaoParsed.rodadas : 10,
      );
    }

    // Condição sem dano (ex: Amedrontar, Comando, Sono, Teia, Paralisar)
    if (condicaoSugerida != null) {
      return SugestaoMagiaCombate(
        modoInicial: ModoAplicacaoMagia.efeitoStat,
        ehCura: false,
        ehPessoalSemArea: ehPessoalSemArea,
        condicaoSugerida: condicaoSugerida,
        duracaoTipo: duracaoParsed.tipo,
        unidadeDuracao: duracaoParsed.unidade,
        duracaoRodadas: duracaoParsed.rodadas > 0 ? duracaoParsed.rodadas : 10,
      );
    }

    // Cura sem dados (ex: PV fixo) -> Dano/Cura
    if (ehCura) {
      return SugestaoMagiaCombate(
        modoInicial: ModoAplicacaoMagia.danoOuCura,
        ehCura: true,
        ehPessoalSemArea: ehPessoalSemArea,
        duracaoTipo: duracaoParsed.tipo,
        unidadeDuracao: duracaoParsed.unidade,
        duracaoRodadas: duracaoParsed.rodadas > 0 ? duracaoParsed.rodadas : 10,
      );
    }

    // 6. Fallback honesto: Utilidade / Narrativa (gasta PM + log)
    return SugestaoMagiaCombate(
      modoInicial: ModoAplicacaoMagia.utilidadeLog,
      ehPessoalSemArea: ehPessoalSemArea,
      duracaoTipo: duracaoParsed.tipo,
      unidadeDuracao: duracaoParsed.unidade,
      duracaoRodadas: duracaoParsed.rodadas > 0 ? duracaoParsed.rodadas : 10,
    );
  }

  /// Extrai sugestões iniciais de modificadores numéricos a partir do texto da magia.
  /// Sempre editável pelo jogador antes de aplicar.
  static List<ModificadorStatEfeito> extrairModificadoresDaDescricao(
    String descricao,
  ) {
    final texto = descricao.toLowerCase();
    final resultado = <ModificadorStatEfeito>[];
    final vistos = <AlvoStatEfeito>{};

    void adicionar(AlvoStatEfeito alvo, int valor) {
      if (valor == 0 || vistos.contains(alvo)) return;
      vistos.add(alvo);
      resultado.add(ModificadorStatEfeito(alvo: alvo, valor: valor));
    }

    int? primeiroValor(RegExp rx) {
      final m = rx.firstMatch(texto);
      if (m == null) return null;
      return int.tryParse(m.group(1)!);
    }

    // Defesa (+4 na Defesa, +2 em Defesa, -2 na Defesa)
    final def = primeiroValor(RegExp(r'([+-]\d+)\s+(?:na|em)\s+defesa'));
    if (def != null) adicionar(AlvoStatEfeito.defesa, def);

    // RD (RD 5, redução de dano 5)
    final rd = primeiroValor(RegExp(r'(?:rd|redução de dano)\s+(\d+)'));
    if (rd != null) adicionar(AlvoStatEfeito.rd, rd);

    // Ataque e Dano juntos (+1 nos testes de ataque e rolagens de dano)
    final atqDano = primeiroValor(
      RegExp(
        r'([+-]\d+)\s+(?:nos?\s+testes?\s+de\s+|em\s+)ataque\s+e\s+(?:nas?\s+)?(?:rolagens?\s+de\s+)?dano',
      ),
    );
    if (atqDano != null) {
      adicionar(AlvoStatEfeito.ataque, atqDano);
      adicionar(AlvoStatEfeito.dano, atqDano);
    } else {
      final atq = primeiroValor(
        RegExp(r'([+-]\d+)\s+(?:nos?\s+testes?\s+de\s+|em\s+)ataque'),
      );
      if (atq != null) adicionar(AlvoStatEfeito.ataque, atq);

      final dano = primeiroValor(
        RegExp(r'([+-]\d+)\s+(?:nas?\s+rolagens?\s+de\s+|em\s+)dano'),
      );
      if (dano != null) adicionar(AlvoStatEfeito.dano, dano);
    }

    // Atributos
    final mapaAtributos = <AlvoStatEfeito, String>{
      AlvoStatEfeito.forca: 'força',
      AlvoStatEfeito.destreza: 'destreza',
      AlvoStatEfeito.constituicao: 'constituição',
      AlvoStatEfeito.inteligencia: 'inteligência',
      AlvoStatEfeito.sabedoria: 'sabedoria',
      AlvoStatEfeito.carisma: 'carisma',
      AlvoStatEfeito.fortitude: 'fortitude',
      AlvoStatEfeito.reflexos: 'reflexos',
      AlvoStatEfeito.vontade: 'vontade',
    };
    for (final entry in mapaAtributos.entries) {
      final v = primeiroValor(
        RegExp('([+-]\\d+)\\s+(?:em|na|no|de)\\s+${entry.value}'),
      );
      if (v != null) adicionar(entry.key, v);
    }

    // Deslocamento (+3m no deslocamento)
    final desl = primeiroValor(
      RegExp(r'([+-]\d+)\s*m\s+(?:no|em|de)\s+deslocamento'),
    );
    if (desl != null) adicionar(AlvoStatEfeito.deslocamento, desl);

    return resultado;
  }

  /// Catálogo fiel de todas as magias de invocação do banco T20 (características da descrição).
  static InvocacaoSpec? invocacaoPadraoParaMagia(String magiaId, String nome) {
    final id = magiaId.toLowerCase().trim();
    final n = nome.toLowerCase().trim();
    if (id == 'conjurar_monstro' || n == 'conjurar monstro') {
      return const InvocacaoSpec(
        nome: 'Monstro Conjurado (Pequeno)',
        pvMax: 20,
        defesa: 0, // Em T20, ataques contra o monstro conjurado acertam automaticamente
        deslocamentoMetros: 9.0,
        bonusAtaque: 6,
        dano: '2d4+2',
        tamanhoQuadrados: 1,
      );
    }
    if (id == 'conjurar_mortos_vivos' || n == 'conjurar mortos-vivos') {
      return const InvocacaoSpec(
        nome: 'Esqueletos Conjurados',
        pvMax: 18,
        defesa: 12,
        deslocamentoMetros: 9.0,
        bonusAtaque: 6,
        dano: '1d6+2',
        tamanhoQuadrados: 1,
      );
    }
    if (id == 'conjurar_elemental' || n == 'conjurar elemental') {
      return const InvocacaoSpec(
        nome: 'Elemental Conjurado (Grande)',
        pvMax: 60,
        defesa: 20,
        deslocamentoMetros: 12.0,
        bonusAtaque: 12,
        dano: '2d8+8',
        tamanhoQuadrados: 2,
      );
    }
    if (id == 'enxames_de_peste' || n == 'enxames de peste') {
      return const InvocacaoSpec(
        nome: 'Enxame de Peste',
        pvMax: 30,
        defesa: 12,
        deslocamentoMetros: 9.0,
        bonusAtaque: 8,
        dano: '2d12',
        tamanhoQuadrados: 1,
      );
    }
    if (id == 'enxame_rubro_de_ichabod' || n == 'enxame rubro de ichabod') {
      return const InvocacaoSpec(
        nome: 'Enxame Rubro de Ichabod',
        pvMax: 50,
        defesa: 14,
        deslocamentoMetros: 9.0,
        bonusAtaque: 10,
        dano: '4d12',
        tamanhoQuadrados: 2,
      );
    }
    if (id == 'guardiao_divino' || n == 'guardião divino') {
      return const InvocacaoSpec(
        nome: 'Guardião Divino (Orbe de Luz)',
        pvMax: 100,
        defesa: 30,
        deslocamentoMetros: 18.0,
        bonusAtaque: 0,
        dano: '0',
        tamanhoQuadrados: 1,
      );
    }
    if (id == 'mao_poderosa_de_talude' || n == 'mão poderosa de talude') {
      return const InvocacaoSpec(
        nome: 'Mão Poderosa de Talude',
        pvMax: 40,
        defesa: 20,
        deslocamentoMetros: 12.0,
        bonusAtaque: 12,
        dano: '2d6+6',
        tamanhoQuadrados: 2,
      );
    }
    if (id == 'servo_morto_vivo' || n == 'servo morto-vivo') {
      return const InvocacaoSpec(
        nome: 'Servo Morto-Vivo',
        pvMax: 30,
        defesa: 14,
        deslocamentoMetros: 9.0,
        bonusAtaque: 6,
        dano: '1d6+3',
        tamanhoQuadrados: 1,
      );
    }
    if (id == 'servo_divino' || n == 'servo divino') {
      return const InvocacaoSpec(
        nome: 'Servo Divino',
        pvMax: 30,
        defesa: 16,
        deslocamentoMetros: 18.0,
        bonusAtaque: 8,
        dano: '1d8+4',
        tamanhoQuadrados: 1,
      );
    }
    if (id == 'servos_invisiveis' || n == 'servos invisíveis') {
      return const InvocacaoSpec(
        nome: 'Servos Invisíveis',
        pvMax: 10,
        defesa: 14,
        deslocamentoMetros: 9.0,
        bonusAtaque: 0,
        dano: '0',
        tamanhoQuadrados: 1,
      );
    }
    return null;
  }

  /// Extrai operações estruturadas e regra de repetição/pré-requisito de um aprimoramento T20.
  static ({
    List<OperacaoAprimoramento> operacoes,
    int? maxAplicacoes,
    int? circuloMinimo,
    bool isTruque,
  }) analisarAprimoramento({
    required String descricao,
    required int custoPm,
    required String tipo,
    String? preRequisito,
    Map<String, dynamic>? extraDetails,
  }) {
    final descLower = descricao.toLowerCase().trim();
    final tipoLower = tipo.toLowerCase().trim();
    final isTruque = tipoLower == 'truque' ||
        (custoPm == 0 && (tipoLower == 'muda' || tipoLower == 'outro'));

    // Em T20, apenas aprimoramentos que "aumentam" algo podem ser comprados múltiplas vezes.
    final repetivel = !isTruque &&
        (tipoLower == 'aumenta' || descLower.startsWith('aumenta')) &&
        !descLower.contains('aumenta o tamanho para');
    final int? maxAplicacoes = repetivel ? null : 1;

    // Pré-requisito de círculo (ex: "Requer 2º círculo", "2_circulo")
    int? circuloMinimo;
    final textoReq =
        '$descricao ${preRequisito ?? ''} ${extraDetails?['requirement'] ?? ''} ${extraDetails?['requirements'] ?? ''}'
            .toLowerCase();
    final matchCirc =
        RegExp(r'(\d)\s*(?:º|°|_)\s*c[ií]rculo').firstMatch(textoReq);
    if (matchCirc != null) {
      circuloMinimo = int.tryParse(matchCirc.group(1)!);
    }

    final ops = <OperacaoAprimoramento>[];

    // 1. Aumenta dano/cura em +NdX(+M)
    final matchDado = RegExp(
      r'aumenta.*?em\s*\+?(\d+d\d+(?:\s*[+-]\s*\d+)?)',
    ).firstMatch(descLower);
    if (matchDado != null) {
      ops.add(
        OperacaoAprimoramento(
          tipo: TipoOperacaoAprimoramento.somarDados,
          valorTexto: matchDado.group(1)!.replaceAll(' ', ''),
        ),
      );
    }

    // 2. Aumenta bônus na Defesa (+N)
    final matchDef = RegExp(
      r'aumenta.*?(?:defesa|bônus).*?em\s*\+?(\d+)',
    ).firstMatch(descLower);
    if (matchDef != null && descLower.contains('defesa')) {
      final v = int.tryParse(matchDef.group(1)!) ?? 0;
      if (v > 0) {
        ops.add(
          OperacaoAprimoramento(
            tipo: TipoOperacaoAprimoramento.adicionarModificador,
            modificador: ModificadorStatEfeito(
              alvo: AlvoStatEfeito.defesa,
              valor: v,
            ),
          ),
        );
      }
    }

    // 3. Invocação: aumenta PV (+10 PV) ou muda/aumenta tamanho (Médio/Grande/Enorme/Colossal)
    if (descLower.contains('aumenta os pv') && descLower.contains('+10')) {
      ops.add(
        const OperacaoAprimoramento(
          tipo: TipoOperacaoAprimoramento.alterarInvocacao,
          deltaPvInvocacao: 10,
        ),
      );
    } else if (descLower.contains('tamanho') && descLower.contains('médio')) {
      ops.add(
        const OperacaoAprimoramento(
          tipo: TipoOperacaoAprimoramento.alterarInvocacao,
          novoNomeInvocacao: 'Monstro Conjurado (Médio)',
          deltaPvInvocacao: 25, // 20 -> 45 PV
          novaFormulaDanoInvocacao: '2d6+4',
        ),
      );
    } else if (descLower.contains('tamanho') && descLower.contains('grande')) {
      ops.add(
        const OperacaoAprimoramento(
          tipo: TipoOperacaoAprimoramento.alterarInvocacao,
          novoNomeInvocacao: 'Monstro Conjurado (Grande)',
          deltaPvInvocacao: 55, // 20 -> 75 PV
          novaFormulaDanoInvocacao: '3d6+7',
        ),
      );
    } else if (descLower.contains('tamanho') && descLower.contains('enorme')) {
      ops.add(
        const OperacaoAprimoramento(
          tipo: TipoOperacaoAprimoramento.alterarInvocacao,
          novoNomeInvocacao: 'Monstro Conjurado (Enorme)',
          deltaPvInvocacao: 90, // 20 -> 110 PV
          novaFormulaDanoInvocacao: '4d6+11',
        ),
      );
    } else if (descLower.contains('tamanho') && descLower.contains('colossal')) {
      ops.add(
        const OperacaoAprimoramento(
          tipo: TipoOperacaoAprimoramento.alterarInvocacao,
          novoNomeInvocacao: 'Monstro Conjurado (Colossal)',
          deltaPvInvocacao: 160, // 20 -> 180 PV
          novaFormulaDanoInvocacao: '6d6+15',
        ),
      );
    }

    // 4. Muda alcance (curto/médio/longo/toque)
    final rangeExtra = extraDetails?['range']?.toString().toLowerCase();
    final matchAlcance = RegExp(
      r'muda o alcance para\s+(pessoal|toque|curto|m[eé]dio|longo)',
    ).firstMatch(descLower);
    final novoAlc = matchAlcance?.group(1) ??
        (rangeExtra != null
            ? (rangeExtra.startsWith('curto')
                  ? 'curto'
                  : rangeExtra.startsWith('medio')
                  ? 'medio'
                  : rangeExtra.startsWith('longo')
                  ? 'longo'
                  : rangeExtra.startsWith('toque')
                  ? 'toque'
                  : null)
            : null);
    if (novoAlc != null) {
      ops.add(
        OperacaoAprimoramento(
          tipo: TipoOperacaoAprimoramento.substituirAlcance,
          valorTexto: novoAlc.replaceAll('é', 'e'),
        ),
      );
    }

    // 5. Muda duração (cena/dia/sustentada)
    final matchDur = RegExp(
      r'muda a dura[çc][aã]o para\s+(cena|dia|sustentada|permanente)',
    ).firstMatch(descLower);
    if (matchDur != null) {
      ops.add(
        OperacaoAprimoramento(
          tipo: TipoOperacaoAprimoramento.substituirDuracao,
          valorTexto: matchDur.group(1)!,
        ),
      );
    }

    // 6. Muda execução (reação/movimento/livre)
    final matchExec = RegExp(
      r'muda a execu[çc][aã]o para\s+(rea[çc][aã]o|movimento|livre|padr[aã]o)',
    ).firstMatch(descLower);
    if (matchExec != null) {
      ops.add(
        OperacaoAprimoramento(
          tipo: TipoOperacaoAprimoramento.substituirExecucao,
          valorTexto: matchExec.group(1)!,
        ),
      );
    }

    return (
      operacoes: ops,
      maxAplicacoes: maxAplicacoes,
      circuloMinimo: circuloMinimo,
      isTruque: isTruque,
    );
  }
}
