import 'package:t20_creator/presentation/controllers/mestre_controller/mestre_cubit.dart';

import '../../data/builders/contexto_tatico_builder.dart';
import '../../domain/entities/contexto_tatico.dart';

/// Aplica uma [AcaoTaticaSugerida] na Mesa do Mestre usando EXCLUSIVAMENTE os
/// métodos manuais que o Mestre já usa na UI (`aoClicarTokenNoMapa` +
/// `aoClicarCelulaMapa`, `executarAtaqueMonstroNoMapa`, `alternarRecargaHabilidadeToken`,
/// `avancarTurno`). Nenhuma regra nova de validação vive aqui (ADR-005, I2/I3).
///
/// Retorna avisos de passos que o Mestre deve resolver manualmente.
// ponytail: `usarHabilidade` não muta estado (efeito/resistência são narrativos na mesa);
// automatizar PM + recarga + dano quando houver use case manual único para habilidades de ameaça.
List<String> aplicarOpcaoTaticaNoMestre(
  MestreCubit cubit,
  String atorId,
  AcaoTaticaSugerida opcao,
) {
  final avisos = <String>[];

  for (final passo in opcao.passos) {
    final mapa = cubit.state.mapaAtual;
    final ator = mapa?.tokens.where((t) => t.id == atorId).firstOrNull;
    if (mapa == null || ator == null) break;

    switch (passo.tipo) {
      case TipoPassoTatico.mover:
        final destino = passo.destinoMovimento;
        if (destino == null) break;
        // Mesmo caminho do toque manual: selecionar o token calcula o alcance
        // oficial (MovimentoEngine); tocar na célula valida e consome a ação.
        if (cubit.state.tokenSelecionadoParaMoverId != ator.id) {
          cubit.aoClicarTokenNoMapa(ator);
        }
        cubit.aoClicarCelulaMapa(destino);
        break;

      case TipoPassoTatico.atacar:
        final monstro = ator.monstro;
        final ataque = monstro?.ataques
            .where(
              (a) =>
                  ContextoTaticoBuilder.idAtaqueMonstro(monstro, a) ==
                  passo.ataqueId,
            )
            .firstOrNull;
        final alvoId = passo.alvoId;
        if (ataque != null && alvoId != null) {
          cubit.executarAtaqueMonstroNoMapa(
            atacanteId: ator.id,
            alvoId: alvoId,
            ataque: ataque,
          );
        }
        break;

      case TipoPassoTatico.recarregarHabilidade:
        final nome = passo.habilidadeId;
        if (nome != null && ator.habilidadesGastas.contains(nome)) {
          cubit.alternarRecargaHabilidadeToken(ator.id, nome);
        }
        break;

      case TipoPassoTatico.usarHabilidade:
        avisos.add(
          'Resolva "${passo.habilidadeId}" manualmente na ficha do token '
          '(${passo.custoPm} PM, alvos: ${passo.alvosAfetadosIds.length}).',
        );
        break;

      case TipoPassoTatico.manobra:
        avisos.add(
          'Resolva a manobra "${passo.descricaoCurta}" manualmente no painel de combate.',
        );
        break;

      case TipoPassoTatico.mirar:
        break;

      case TipoPassoTatico.encerrarTurno:
        cubit.avancarTurno();
        break;
    }
  }
  return avisos;
}
