import 'package:flutter/material.dart';
import '../../../../domain/entities/personagem/personagem.dart';
import '../../../../domain/entities/personagem/resumo_level_up.dart';
import '../../../../domain/services/powers_service/aprendizado_magia_service.dart';
import '../../../controllers/ficha_controller/ficha_cubit.dart';
import '../../wizard_personagem/selecao_poderes_screen.dart';
import 'ficha_tokens.dart';
import 'modal_catalogo_magias.dart';

/// Modal interativo guiado de Level Up para Tormenta 20.
/// Apresenta o resumo do nível alcançado, PV/PM ganhos, novo círculo de magia desbloqueado
/// e guia o jogador passo a passo para escolher seus poderes e magias pendentes.
class DialogLevelUpWizard extends StatefulWidget {
  final ResumoLevelUp resumoInicial;
  final FichaCubit cubit;

  const DialogLevelUpWizard({
    super.key,
    required this.resumoInicial,
    required this.cubit,
  });

  @override
  State<DialogLevelUpWizard> createState() => _DialogLevelUpWizardState();
}

class _DialogLevelUpWizardState extends State<DialogLevelUpWizard> {
  late ResumoLevelUp _resumo;

  @override
  void initState() {
    super.initState();
    _resumo = widget.resumoInicial;
  }

  void _recalcularResumo(Personagem personagemAtualizado) {
    setState(() {
      _resumo = ResumoLevelUp.calcular(
        anterior: _resumo.personagemAnterior,
        atualizado: personagemAtualizado,
        indiceClasse: _resumo.indiceClasse < personagemAtualizado.classes.length
            ? _resumo.indiceClasse
            : 0,
      );
    });
  }

  Future<void> _abrirEscolhaPoder() async {
    final pAtual = widget.cubit.personagem;
    final atualizado = await Navigator.push<Personagem>(
      context,
      MaterialPageRoute(
        builder: (_) => SelecaoPoderesScreen(
          personagem: pAtual,
          indiceClasse: _resumo.indiceClasse,
        ),
      ),
    );

    if (atualizado != null && mounted) {
      await widget.cubit.atualizarPersonagem(atualizado);
      _recalcularResumo(widget.cubit.personagem);
    }
  }

  Future<void> _abrirEscolhaMagia() async {
    final pAtual = widget.cubit.personagem;
    final magiaAprendida = await abrirModalCatalogoMagias(
      context: context,
      personagem: pAtual,
      cubit: widget.cubit,
      circuloInicial: _resumo.novoCirculoDesbloqueado ?? 0,
      filtroTipoInicial: _resumo.tipoMagiaDesbloqueada,
      modoEstritoLevelUp: true,
    );

    if (magiaAprendida != null && mounted) {
      _recalcularResumo(widget.cubit.personagem);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cl = widget.cubit.personagem.classes.isNotEmpty &&
            _resumo.indiceClasse < widget.cubit.personagem.classes.length
        ? widget.cubit.personagem.classes[_resumo.indiceClasse]
        : null;

    final poderesPendentes = cl?.poderesPendentes ?? 0;
    final magiasPendentes = AprendizadoMagiaService.calcularMagiasPendentesPersonagem(
      widget.cubit.personagem,
    );
    final ehConjurador = _resumo.tipoMagiaDesbloqueada != null;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 640),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: FichaTokens.card(context),
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.28),
              blurRadius: 24,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Cabeçalho de celebração em gradiente rubi-dourado
            _buildCabecalho(context),

            // Conteúdo Rolável
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Ganhos Básicos (PV, PM, Patamar)
                    _buildCardsGanhosBasicos(),

                    const SizedBox(height: 12),

                    // Destaque de Novo Círculo de Magia (se houver)
                    if (_resumo.desbloqueouNovoCirculo) ...[
                      _buildCardNovoCirculoMagico(),
                      const SizedBox(height: 12),
                    ],

                    // Características ganhas da classe
                    if (_resumo.caracteristicasNovas.isNotEmpty) ...[
                      _buildSecaoCaracteristicas(),
                      const SizedBox(height: 12),
                    ],

                    // Etapas de Ação Guiada
                    Text(
                      'AÇÕES DA EVOLUÇÃO',
                      style: TextStyle(
                        color: FichaTokens.textSecondary(context),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.9,
                      ),
                    ),
                    const SizedBox(height: 8),

                    // 1. Escolha de Poder
                    _buildCardAcaoPoder(
                      poderesPendentes,
                      ehNivel1Classe: (cl?.nivel ?? 1) < 2,
                    ),

                    const SizedBox(height: 8),

                    // 2. Escolha de Magia (se conjurador)
                    if (ehConjurador) _buildCardAcaoMagia(magiasPendentes),
                  ],
                ),
              ),
            ),

            // Rodapé com Botão Concluir
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFB71C1C),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.check_circle_outline_rounded),
                  label: const Text(
                    'CONCLUIR EVOLUÇÃO',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCabecalho(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 12, 16),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF991B1B), Color(0xFFD97706)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.2),
            ),
            child: const Icon(
              Icons.workspace_premium_rounded,
              color: Colors.white,
              size: 28,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'SUBIU DE NÍVEL!',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 17,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_resumo.nomeClasse} Nível ${_resumo.nivelIndividualClasse} • Nível Total ${_resumo.nivelTotalPersonagem}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close_rounded, color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _buildCardsGanhosBasicos() {
    return Row(
      children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
            decoration: BoxDecoration(
              color: FichaTokens.brandSurface(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: FichaTokens.brandPrimary(context).withValues(alpha: 0.3),
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.favorite_rounded,
                    color: FichaTokens.brandPrimary(context),
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '+${_resumo.deltaPV} PV Máx',
                    style: TextStyle(
                      color: FichaTokens.textPrimary(context),
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
            decoration: BoxDecoration(
              color: FichaTokens.manaSurface(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: FichaTokens.mana(context).withValues(alpha: 0.3),
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.water_drop_rounded,
                    color: FichaTokens.mana(context),
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '+${_resumo.deltaPM} PM Máx',
                    style: TextStyle(
                      color: FichaTokens.textPrimary(context),
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_resumo.novoPatamarAlcancado) ...[
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              decoration: BoxDecoration(
                color: FichaTokens.conditionSurface(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: FichaTokens.condition(context).withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.workspace_premium_rounded,
                    color: FichaTokens.condition(context),
                    size: 18,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      _resumo.patamar.label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: FichaTokens.condition(context),
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCardNovoCirculoMagico() {
    final circ = _resumo.novoCirculoDesbloqueado!;
    final tipo = _resumo.tipoMagiaDesbloqueada?.toUpperCase() ?? 'MÁGICO';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF4C1D95), // Roxo místico
            const Color(0xFF1E1B4B),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.purpleAccent, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.purple.withValues(alpha: 0.3),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.purple.shade900.withValues(alpha: 0.6),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.auto_awesome, color: Colors.amber, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'NOVO CÍRCULO DESBLOQUEADO!',
                      style: TextStyle(
                        color: Colors.amber.shade300,
                        fontWeight: FontWeight.w900,
                        fontSize: 12,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Magias de $circº Círculo ($tipo) já estão liberadas no grimório!',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Acesse magias mais poderosas com novos aprimoramentos e efeitos devastadores.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.8),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSecaoCaracteristicas() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: FichaTokens.surface(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: FichaTokens.border(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Habilidades de Classe Adquiridas:',
            style: TextStyle(
              color: FichaTokens.textSecondary(context),
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: _resumo.caracteristicasNovas.map((hab) {
              return Chip(
                backgroundColor: FichaTokens.conditionSurface(context),
                side: BorderSide(
                  color: FichaTokens.condition(context).withValues(alpha: 0.45),
                ),
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                label: Text(
                  hab,
                  style: TextStyle(
                    color: FichaTokens.condition(context),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildCardAcaoPoder(
    int poderesPendentes, {
    bool ehNivel1Classe = false,
  }) {
    final temPendente = poderesPendentes > 0;
    final cor = temPendente
        ? FichaTokens.condition(context)
        : FichaTokens.trained(context);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: FichaTokens.surface(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cor.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Icon(
            temPendente ? Icons.military_tech_rounded : Icons.check_circle_rounded,
            color: cor,
            size: 26,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Poder de Classe / Geral',
                  style: TextStyle(
                    color: FichaTokens.textPrimary(context),
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                Text(
                  temPendente
                      ? '$poderesPendentes ${poderesPendentes == 1 ? "vaga pendente" : "vagas pendentes"}'
                      : (ehNivel1Classe
                            ? 'Nv. 1 na classe: poderes liberados a partir do Nv. 2'
                            : 'Poderes em dia'),
                  style: TextStyle(
                    color: cor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: temPendente ? cor : FichaTokens.border(context),
              foregroundColor: temPendente
                  ? Colors.white
                  : FichaTokens.textPrimary(context),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: ehNivel1Classe && !temPendente ? null : _abrirEscolhaPoder,
            child: Text(
              temPendente
                  ? 'Escolher'
                  : (ehNivel1Classe ? 'Nv. 2+' : 'Gerenciar'),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCardAcaoMagia(int magiasPendentes) {
    final temPendente = magiasPendentes > 0;
    final cor = temPendente
        ? FichaTokens.mana(context)
        : FichaTokens.trained(context);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: FichaTokens.surface(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cor.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Icon(
            temPendente ? Icons.auto_stories_rounded : Icons.check_circle_rounded,
            color: cor,
            size: 26,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Grimório de Magias',
                  style: TextStyle(
                    color: FichaTokens.textPrimary(context),
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                Text(
                  temPendente
                      ? '$magiasPendentes ${magiasPendentes == 1 ? "magia para aprender" : "magias para aprender"}'
                      : 'Grimório em dia',
                  style: TextStyle(
                    color: cor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          FilledButton(
            key: const Key('btn_acao_magia_level_up'),
            style: FilledButton.styleFrom(
              backgroundColor: temPendente ? cor : FichaTokens.border(context),
              foregroundColor: temPendente
                  ? Colors.white
                  : FichaTokens.textSecondary(context),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: temPendente ? _abrirEscolhaMagia : null,
            child: Text(
              temPendente ? 'Aprender' : 'Em dia',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

/// Helper para abrir o modal guiado de Level Up
Future<void> mostrarDialogLevelUpWizard({
  required BuildContext context,
  required ResumoLevelUp resumo,
  required FichaCubit cubit,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => DialogLevelUpWizard(
      resumoInicial: resumo,
      cubit: cubit,
    ),
  );
}
