import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/erro_agente.dart';
import '../../domain/entities/proposta_agente.dart';

/// Máquina de estados do [AgenteCubit]:
/// `ocioso -> carregando -> proposta | erro | obsoleta`.
sealed class AgenteState<T> extends Equatable {
  const AgenteState();
}

final class AgenteOcioso<T> extends AgenteState<T> {
  const AgenteOcioso();

  @override
  List<Object?> get props => const [];
}

final class AgenteCarregando<T> extends AgenteState<T> {
  const AgenteCarregando();

  @override
  List<Object?> get props => const [];
}

final class AgenteComProposta<T> extends AgenteState<T> {
  final PropostaAgente<T> proposta;

  const AgenteComProposta(this.proposta);

  @override
  List<Object?> get props => [proposta];
}

final class AgenteObsoleta<T> extends AgenteState<T> {
  final PropostaAgente<T> proposta;
  final String motivo;

  const AgenteObsoleta(this.proposta, {required this.motivo});

  @override
  List<Object?> get props => [proposta, motivo];
}

final class AgenteErro<T> extends AgenteState<T> {
  final ErroAgente erro;

  const AgenteErro(this.erro);

  @override
  List<Object?> get props => [erro];
}

/// Cubit genérico pull-only para qualquer um dos 3 agentes (Invariantes I1 e I2).
/// Nunca recebe repositórios ou Cubits de escrita: apenas gerencia o ciclo da
/// [PropostaAgente] e valida `baseStateHash` antes de autorizar "Aplicar".
class AgenteCubit<T> extends Cubit<AgenteState<T>> {
  int _geracaoAtiva = 0;

  AgenteCubit() : super(AgenteOcioso<T>());

  Future<void> gerar(FutureOr<PropostaAgente<T>> Function() executar) async {
    final token = ++_geracaoAtiva;
    emit(AgenteCarregando<T>());
    try {
      final proposta = await executar();
      if (isClosed || token != _geracaoAtiva) return;
      emit(AgenteComProposta<T>(proposta));
    } on ErroAgente catch (e) {
      if (isClosed || token != _geracaoAtiva) return;
      emit(AgenteErro<T>(e));
    } catch (e) {
      if (isClosed || token != _geracaoAtiva) return;
      emit(
        AgenteErro<T>(
          ErroAgente(
            tipo: TipoErroAgente.desconhecido,
            mensagemUsuario: 'Não foi possível gerar a sugestão.',
            detalheTecnico: e.toString(),
            tentavelNovamente: true,
          ),
        ),
      );
    }
  }

  /// Valida se a proposta exibida ainda corresponde ao estado atual.
  /// Se divergir de `baseStateHash` ou expirar, transita para [AgenteObsoleta]
  /// e retorna `null`, bloqueando a aplicação.
  PropostaAgente<T>? validarParaAplicar(
    String hashEstadoAtual, {
    DateTime? agora,
  }) {
    final atual = state;
    if (atual is! AgenteComProposta<T>) return null;
    if (atual.proposta.estaObsoleta(hashEstadoAtual, agora: agora)) {
      final expirou = atual.proposta.estaExpirada(agora: agora);
      emit(
        AgenteObsoleta<T>(
          atual.proposta,
          motivo: expirou
              ? 'A sugestão expirou. Gere uma nova antes de aplicar.'
              : 'O estado mudou desde que a sugestão foi gerada. Gere novamente.',
        ),
      );
      return null;
    }
    return atual.proposta;
  }

  /// Opcional: marca imediatamente como obsoleta quando o listener da tela
  /// detecta mudança no estado base.
  void sincronizarHashAtual(String hashEstadoAtual, {DateTime? agora}) {
    final atual = state;
    if (atual is! AgenteComProposta<T>) return;
    if (atual.proposta.estaObsoleta(hashEstadoAtual, agora: agora)) {
      emit(
        AgenteObsoleta<T>(
          atual.proposta,
          motivo: 'O estado mudou após gerar a sugestão. Gere novamente.',
        ),
      );
    }
  }

  void descartar() {
    _geracaoAtiva++;
    if (!isClosed) emit(AgenteOcioso<T>());
  }
}
