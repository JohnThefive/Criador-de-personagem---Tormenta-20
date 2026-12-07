import 'dart:math';
import '../../entities/combate/combatente.dart';
import '../../entities/combate/efeito_ativo_combate.dart';
import '../ficha_services/calculo_ficha_service.dart';

/// Detalhe de alteração de uma estatística para indicação na UI (▲ buff / ▼ debuff).
class DetalheStatAlterado {
  final int valorBase;
  final int valorFinal;
  final List<String> fontes;

  const DetalheStatAlterado({
    required this.valorBase,
    required this.valorFinal,
    this.fontes = const [],
  });

  int get delta => valorFinal - valorBase;
  bool get alterado => delta != 0;
  bool get ehBuff => delta > 0;
  bool get ehDebuff => delta < 0;
}

/// Resultado imutável de base + modificadores ativos sem sobrescrever o [Combatente] original.
class StatsCombatenteResolvido {
  final Combatente base;
  final int defesa;
  final double deslocamentoMetros;
  final int cdMagias;
  final int bonusAtaque;
  final int bonusDano;
  final int rdExtra;
  final int modForca;
  final int modDestreza;
  final int modConstituicao;
  final int modInteligencia;
  final int modSabedoria;
  final int modCarisma;
  final int modLuta;
  final int modPontaria;
  final int modFortitude;
  final int modReflexos;
  final int modVontade;
  final Map<String, DetalheStatAlterado> detalhes;
  final Map<String, int> _deltasPericiaArbitraria;

  const StatsCombatenteResolvido({
    required this.base,
    required this.defesa,
    required this.deslocamentoMetros,
    required this.cdMagias,
    required this.bonusAtaque,
    required this.bonusDano,
    required this.rdExtra,
    required this.modForca,
    required this.modDestreza,
    required this.modConstituicao,
    required this.modInteligencia,
    required this.modSabedoria,
    required this.modCarisma,
    required this.modLuta,
    required this.modPontaria,
    required this.modFortitude,
    required this.modReflexos,
    required this.modVontade,
    required this.detalhes,
    Map<String, int> deltasPericiaArbitraria = const {},
  }) : _deltasPericiaArbitraria = deltasPericiaArbitraria;

  /// Retorna o valor efetivo de uma perícia pelo nome (considerando buffs de atributo e perícia).
  int pericia(String chave, {String? atributoChave}) {
    final norm = chave.trim().toUpperCase();
    final baseVal = switch (norm) {
      'LUTA' => returnValueOrBase(modLuta),
      'PONTARIA' => returnValueOrBase(modPontaria),
      'FORTITUDE' => returnValueOrBase(modFortitude),
      'REFLEXOS' => returnValueOrBase(modReflexos),
      'VONTADE' => returnValueOrBase(modVontade),
      _ => base is CombatenteJogador
          ? (base as CombatenteJogador).ficha.getValorPericia(norm)
          : 0,
    };
    if (norm == 'LUTA' ||
        norm == 'PONTARIA' ||
        norm == 'FORTITUDE' ||
        norm == 'REFLEXOS' ||
        norm == 'VONTADE') {
      return baseVal;
    }
    final deltaAttr = switch (atributoChave?.trim().toUpperCase()) {
      'FOR' => modForca - base.modForca,
      'DES' => modDestreza - base.modDestreza,
      'CON' => modConstituicao - base.modConstituicao,
      'INT' => modInteligencia - _baseAtributo(base, 'INT'),
      'SAB' => modSabedoria - _baseAtributo(base, 'SAB'),
      'CAR' => modCarisma - _baseAtributo(base, 'CAR'),
      _ => 0,
    };
    return baseVal + deltaAttr + (_deltasPericiaArbitraria[norm] ?? 0);
  }

  static int returnValueOrBase(int v) => v;

  static int _baseAtributo(Combatente base, String sigla) {
    if (base is CombatenteJogador) {
      return base.ficha.getValorFinal(sigla);
    }
    return 0;
  }

  DetalheStatAlterado? detalhe(String chave) => detalhes[chave];
}

/// Motor puro de recálculo de estatísticas (valor base + modificadores ativos).
class CalcularStatsCombatente {
  const CalcularStatsCombatente._();

  static StatsCombatenteResolvido calcular(
    Combatente base,
    List<EfeitoAtivoCombate> efeitosAtivos, {
    PoliticaEmpilhamentoEfeito politica =
        PoliticaEmpilhamentoEfeito.acumularTudo,
  }) {
    final doAlvo = efeitosAtivos
        .where((e) => e.combatenteId == base.id)
        .toList(growable: false);

    // Chave de agregação: (alvo, periciaChave) -> soma e fontes
    final somas = <String, int>{};
    final fontes = <String, List<String>>{};

    if (politica == PoliticaEmpilhamentoEfeito.acumularTudo) {
      for (final ef in doAlvo) {
        for (final m in ef.todosModificadores) {
          final k = _chaveMod(m.alvo, m.periciaChave);
          somas[k] = (somas[k] ?? 0) + m.valor;
          if (m.valor != 0) {
            fontes.putIfAbsent(k, () => []).add(ef.nome);
          }
        }
      }
    } else {
      // Maior bônus positivo por (fonteEmpilhamento, alvo, pericia) + todas as penalidades
      final melhorBuffPorFonte = <String, ({int valor, String nome})>{};
      for (final ef in doAlvo) {
        for (final m in ef.todosModificadores) {
          final k = _chaveMod(m.alvo, m.periciaChave);
          if (m.valor < 0) {
            somas[k] = (somas[k] ?? 0) + m.valor;
            fontes.putIfAbsent(k, () => []).add(ef.nome);
            continue;
          }
          if (m.valor == 0) continue;
          final fk = '${ef.fonteEmpilhamento}::$k';
          final atual = melhorBuffPorFonte[fk];
          if (atual == null || m.valor > atual.valor) {
            melhorBuffPorFonte[fk] = (valor: m.valor, nome: ef.nome);
          }
        }
      }
      for (final entry in melhorBuffPorFonte.entries) {
        final k = entry.key.split('::').sublist(1).join('::');
        somas[k] = (somas[k] ?? 0) + entry.value.valor;
        fontes.putIfAbsent(k, () => []).add(entry.value.nome);
      }
    }

    int d(AlvoStatEfeito a) => somas[_chaveMod(a, null)] ?? 0;

    final intBase = StatsCombatenteResolvido._baseAtributo(base, 'INT');
    final sabBase = StatsCombatenteResolvido._baseAtributo(base, 'SAB');
    final carBase = StatsCombatenteResolvido._baseAtributo(base, 'CAR');

    final modFor = base.modForca + d(AlvoStatEfeito.forca);
    final modDes = base.modDestreza + d(AlvoStatEfeito.destreza);
    final modCon = base.modConstituicao + d(AlvoStatEfeito.constituicao);
    final modInt = intBase + d(AlvoStatEfeito.inteligencia);
    final modSab = sabBase + d(AlvoStatEfeito.sabedoria);
    final modCar = carBase + d(AlvoStatEfeito.carisma);

    final dFor = d(AlvoStatEfeito.forca);
    final dDes = d(AlvoStatEfeito.destreza);
    final dCon = d(AlvoStatEfeito.constituicao);
    final dSab = d(AlvoStatEfeito.sabedoria);

    final defFinal = base.defesa + d(AlvoStatEfeito.defesa) + dDes;
    final deslFinal =
        max(0.0, base.deslocamentoMetros + d(AlvoStatEfeito.deslocamento));

    final int cdBase;
    final int cdEfetiva;
    if (base is CombatenteJogador) {
      final compCd = CalculoFichaService.detalharCDMagia(base.ficha);
      cdBase = compCd.cdTotal;
      final deltaAttrCd = switch (compCd.siglaAtributo) {
        'INT' => modInt - intBase,
        'SAB' => modSab - sabBase,
        'CAR' => modCar - carBase,
        _ => 0,
      };
      cdEfetiva = cdBase + deltaAttrCd + d(AlvoStatEfeito.cd);
    } else {
      cdBase = 12;
      cdEfetiva = cdBase + d(AlvoStatEfeito.cd);
    }

    final lutaFinal = base.modLuta + dFor + d(AlvoStatEfeito.luta);
    final pontFinal = base.modPontaria + dDes + d(AlvoStatEfeito.pontaria);
    final fortFinal = base.modFortitude + dCon + d(AlvoStatEfeito.fortitude);
    final refFinal = base.modReflexos + dDes + d(AlvoStatEfeito.reflexos);
    final vonFinal = base.modVontade + dSab + d(AlvoStatEfeito.vontade);

    final detalhes = <String, DetalheStatAlterado>{
      'defesa': DetalheStatAlterado(
        valorBase: base.defesa,
        valorFinal: defFinal,
        fontes: [
          ...?fontes[_chaveMod(AlvoStatEfeito.defesa, null)],
          ...?fontes[_chaveMod(AlvoStatEfeito.destreza, null)],
        ],
      ),
      'deslocamento': DetalheStatAlterado(
        valorBase: base.deslocamentoMetros.round(),
        valorFinal: deslFinal.round(),
        fontes: fontes[_chaveMod(AlvoStatEfeito.deslocamento, null)] ?? const [],
      ),
      'cd': DetalheStatAlterado(
        valorBase: cdBase,
        valorFinal: cdEfetiva,
        fontes: [
          ...?fontes[_chaveMod(AlvoStatEfeito.cd, null)],
          ...?fontes[_chaveMod(AlvoStatEfeito.inteligencia, null)],
          ...?fontes[_chaveMod(AlvoStatEfeito.sabedoria, null)],
          ...?fontes[_chaveMod(AlvoStatEfeito.carisma, null)],
        ],
      ),
      'luta': DetalheStatAlterado(
        valorBase: base.modLuta,
        valorFinal: lutaFinal,
        fontes: [
          ...?fontes[_chaveMod(AlvoStatEfeito.luta, null)],
          ...?fontes[_chaveMod(AlvoStatEfeito.forca, null)],
        ],
      ),
      'pontaria': DetalheStatAlterado(
        valorBase: base.modPontaria,
        valorFinal: pontFinal,
        fontes: [
          ...?fontes[_chaveMod(AlvoStatEfeito.pontaria, null)],
          ...?fontes[_chaveMod(AlvoStatEfeito.destreza, null)],
        ],
      ),
      'fortitude': DetalheStatAlterado(
        valorBase: base.modFortitude,
        valorFinal: fortFinal,
        fontes: [
          ...?fontes[_chaveMod(AlvoStatEfeito.fortitude, null)],
          ...?fontes[_chaveMod(AlvoStatEfeito.constituicao, null)],
        ],
      ),
      'reflexos': DetalheStatAlterado(
        valorBase: base.modReflexos,
        valorFinal: refFinal,
        fontes: [
          ...?fontes[_chaveMod(AlvoStatEfeito.reflexos, null)],
          ...?fontes[_chaveMod(AlvoStatEfeito.destreza, null)],
        ],
      ),
      'vontade': DetalheStatAlterado(
        valorBase: base.modVontade,
        valorFinal: vonFinal,
        fontes: [
          ...?fontes[_chaveMod(AlvoStatEfeito.vontade, null)],
          ...?fontes[_chaveMod(AlvoStatEfeito.sabedoria, null)],
        ],
      ),
    };

    final periciasArbitrarias = <String, int>{};
    for (final e in somas.entries) {
      if (e.key.startsWith('pericia:')) {
        periciasArbitrarias[e.key.substring('pericia:'.length)] = e.value;
      }
    }

    return StatsCombatenteResolvido(
      base: base,
      defesa: defFinal,
      deslocamentoMetros: deslFinal,
      cdMagias: cdEfetiva,
      bonusAtaque: d(AlvoStatEfeito.ataque),
      bonusDano: d(AlvoStatEfeito.dano),
      rdExtra: d(AlvoStatEfeito.rd),
      modForca: modFor,
      modDestreza: modDes,
      modConstituicao: modCon,
      modInteligencia: modInt,
      modSabedoria: modSab,
      modCarisma: modCar,
      modLuta: lutaFinal,
      modPontaria: pontFinal,
      modFortitude: fortFinal,
      modReflexos: refFinal,
      modVontade: vonFinal,
      detalhes: detalhes,
      deltasPericiaArbitraria: periciasArbitrarias,
    );
  }

  static String _chaveMod(AlvoStatEfeito alvo, String? periciaChave) {
    if (alvo == AlvoStatEfeito.pericia && periciaChave != null) {
      return 'pericia:${periciaChave.trim().toUpperCase()}';
    }
    return alvo.name;
  }
}
