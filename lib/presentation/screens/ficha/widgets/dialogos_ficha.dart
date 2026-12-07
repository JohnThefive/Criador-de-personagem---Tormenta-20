import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../domain/entities/personagem/personagem.dart';
import '../../../controllers/ficha_controller/ficha_cubit.dart';
import '../../../widgets/app_safe_scaffold.dart';
import 'dialog_level_up_wizard.dart';
import 'ficha_tokens.dart';
import 'modal_progressao_multiclasse.dart';

/// Diálogo com ciclo de vida seguro para entrada de texto
class CampoTextoDialog extends StatefulWidget {
  final String titulo;
  final String valorInicial;
  final String? label;
  final String? hint;
  final TextInputType keyboardType;
  final String textoBotaoConfirmar;
  final Color corBotaoConfirmar;

  const CampoTextoDialog({
    super.key,
    required this.titulo,
    this.valorInicial = '',
    this.label,
    this.hint,
    this.keyboardType = TextInputType.text,
    this.textoBotaoConfirmar = 'SALVAR',
    this.corBotaoConfirmar = const Color(0xFFD32F2F),
  });

  @override
  State<CampoTextoDialog> createState() => _CampoTextoDialogState();
}

class _CampoTextoDialogState extends State<CampoTextoDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.valorInicial);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _confirmar() {
    final texto = _controller.text.trim();
    Navigator.of(context).pop(texto.isNotEmpty ? texto : null);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.titulo),
      content: TextField(
        controller: _controller,
        keyboardType: widget.keyboardType,
        autofocus: true,
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: widget.hint,
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (_) => _confirmar(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('CANCELAR'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: widget.corBotaoConfirmar,
          ),
          onPressed: _confirmar,
          child: Text(
            widget.textoBotaoConfirmar,
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ],
    );
  }
}

/// Diálogo com ciclo de vida seguro para ajuste de recursos (PV / PM)
class AjusteRecursoDialog extends StatefulWidget {
  final String titulo;
  final String labelRecurso;
  final int valorAtual;
  final int valorTotal;
  final String labelReducao;
  final Color corReducao;
  final String labelAumento;
  final Color corAumento;
  final int? bonusMaximoAtual;
  final String? motivoBonusMaximo;
  final VoidCallback? onEditarBonusMaximo;

  const AjusteRecursoDialog({
    super.key,
    required this.titulo,
    required this.labelRecurso,
    required this.valorAtual,
    required this.valorTotal,
    required this.labelReducao,
    required this.corReducao,
    required this.labelAumento,
    required this.corAumento,
    this.bonusMaximoAtual,
    this.motivoBonusMaximo,
    this.onEditarBonusMaximo,
  });

  @override
  State<AjusteRecursoDialog> createState() => _AjusteRecursoDialogState();
}

class _AjusteRecursoDialogState extends State<AjusteRecursoDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _aplicar(bool ehAumento) {
    final valor = int.tryParse(_controller.text) ?? 0;
    if (valor <= 0) {
      Navigator.of(context).pop(null);
      return;
    }
    Navigator.of(context).pop(ehAumento ? valor : -valor);
  }

  @override
  Widget build(BuildContext context) {
    final bonusMax = widget.bonusMaximoAtual ?? 0;
    return AlertDialog(
      title: Text(widget.titulo),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${widget.labelRecurso}: ${widget.valorAtual} / ${widget.valorTotal}',
          ),
          if (widget.onEditarBonusMaximo != null) ...[
            const SizedBox(height: 6),
            TextButton.icon(
              key: const Key('btn_editar_outros_recurso'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () {
                Navigator.of(context).pop(null);
                widget.onEditarBonusMaximo!();
              },
              icon: const Icon(Icons.tune_rounded, size: 16),
              label: Text(
                bonusMax == 0
                    ? 'Ajustar Bônus no Máximo (Outros)'
                    : 'Bônus no Máximo: ${bonusMax > 0 ? '+$bonusMax' : '$bonusMax'} (editar)',
                style: const TextStyle(fontSize: 12),
              ),
            ),
            if (bonusMax != 0 &&
                widget.motivoBonusMaximo != null &&
                widget.motivoBonusMaximo!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Motivo: ${widget.motivoBonusMaximo!}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontStyle: FontStyle.italic,
                    color: FichaTokens.textSecondary(context),
                  ),
                ),
              ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            keyboardType: TextInputType.number,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Quantidade',
              hintText: 'Ex: 5',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _aplicar(true),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('CANCELAR'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: widget.corReducao),
          onPressed: () => _aplicar(false),
          child: Text(
            widget.labelReducao,
            style: const TextStyle(color: Colors.white),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: widget.corAumento),
          onPressed: () => _aplicar(true),
          child: Text(
            widget.labelAumento,
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ],
    );
  }
}

/// Modal compartilhado de Descanso & Recuperação (Ruim, Normal, Confortável, Luxuoso, 100%).
Future<void> mostrarModalDescanso(
  BuildContext context,
  FichaCubit cubit,
  Personagem p,
) async {
  final niv = p.nivelPersonagem > 0 ? p.nivelPersonagem : 1;
  final recRuim = (niv / 2).floor().clamp(1, 99);
  bool dormiuDeArmaduraPesada = p.usaArmaduraPesada;

  Future<void> aplicar(BuildContext ctx, int rec, String rotulo) async {
    await cubit.encerrarDia(dormirComArmaduraPesada: dormiuDeArmaduraPesada);
    await cubit.curarPV(rec);
    await cubit.recuperarPM(rec);
    if (ctx.mounted) Navigator.pop(ctx);
  }

  Widget opcao(
    BuildContext ctx, {
    required IconData icone,
    required Color cor,
    required String titulo,
    required String subtitulo,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: FichaTokens.surface(ctx),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: FichaTokens.border(ctx)),
      ),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        leading: CircleAvatar(
          backgroundColor: cor.withValues(alpha: 0.14),
          child: Icon(icone, color: cor, size: 20),
        ),
        title: Text(
          titulo,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 14.5,
            color: FichaTokens.textPrimary(ctx),
          ),
        ),
        subtitle: Text(
          subtitulo,
          style: TextStyle(
            fontSize: 12.5,
            color: FichaTokens.textSecondary(ctx),
          ),
        ),
        trailing: Icon(
          Icons.chevron_right_rounded,
          color: FichaTokens.textSecondary(ctx),
        ),
        onTap: onTap,
      ),
    );
  }

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: FichaTokens.card(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => AppBottomSheetContainer(
      scrollable: true,
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.nightlight_round,
                color: FichaTokens.mana(ctx),
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Descanso & Recuperação',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: FichaTokens.textPrimary(ctx),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Escolha a condição do descanso (Nível $niv) para recuperar PV e PM:',
            style: TextStyle(
              fontSize: 13,
              color: FichaTokens.textSecondary(ctx),
            ),
          ),
          const SizedBox(height: 10),
          if (p.usaArmaduraPesada) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFB45309).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFFB45309).withValues(alpha: 0.5),
                ),
              ),
              child: SwitchListTile(
                key: const Key('switch_dormiu_armadura_pesada'),
                dense: true,
                title: Text(
                  'Dormiu vestindo ${p.armaduraEquipada!.nome}?',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                subtitle: const Text(
                  'Seção 2.2: aplica condição Fatigado durante o dia.',
                  style: TextStyle(fontSize: 11.5),
                ),
                value: dormiuDeArmaduraPesada,
                onChanged: (v) =>
                    setModalState(() => dormiuDeArmaduraPesada = v),
              ),
            ),
          ],
          const SizedBox(height: 4),
          opcao(
            ctx,
            icone: Icons.terrain_rounded,
            cor: const Color(0xFFB45309),
            titulo: 'Ruim (½ Nível)',
            subtitulo: '+$recRuim PV e +$recRuim PM • Ao relento ou desconfortável',
            onTap: () => aplicar(ctx, recRuim, 'Ruim'),
          ),
          opcao(
            ctx,
            icone: Icons.bed_rounded,
            cor: const Color(0xFF1D4ED8),
            titulo: 'Normal (Nível)',
            subtitulo: '+$niv PV e +$niv PM • Estalagem simples ou acampamento',
            onTap: () => aplicar(ctx, niv, 'Normal'),
          ),
          opcao(
            ctx,
            icone: Icons.hotel_rounded,
            cor: const Color(0xFF047857),
            titulo: 'Confortável (2× Nível)',
            subtitulo: '+${niv * 2} PV e +${niv * 2} PM • Boa pousada ou quarto privado',
            onTap: () => aplicar(ctx, niv * 2, 'Confortável'),
          ),
          opcao(
            ctx,
            icone: Icons.king_bed_rounded,
            cor: const Color(0xFF7E22CE),
            titulo: 'Luxuoso (3× Nível)',
            subtitulo: '+${niv * 3} PV e +${niv * 3} PM • Estadia nobre ou banquete',
            onTap: () => aplicar(ctx, niv * 3, 'Luxuoso'),
          ),
          const SizedBox(height: 6),
          FilledButton.tonalIcon(
            onPressed: () async {
              await cubit.encerrarDia(
                dormirComArmaduraPesada: dormiuDeArmaduraPesada,
              );
              await cubit.atualizarPersonagem(
                cubit.personagem.restaurarRecursos(),
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Restaurar 100% PV e PM'),
          ),
        ],
      ),
    ),
    ),
  );
}

/// Confirma com o usuário ("Você tem certeza que quer subir de nível?") e
/// executa a evolução de nível abrindo o assistente de Level Up.
Future<void> confirmarESubirDeNivel(
  BuildContext context,
  FichaCubit cubit,
  Personagem p,
) async {
  if (p.nivelPersonagem >= 20 || !p.podeSubirDeNivel) return;

  final confirmar = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text(
        'Subir de Nível',
        style: TextStyle(fontWeight: FontWeight.w800),
      ),
      content: Text(
        'Você tem certeza que quer subir de nível? '
        '(${p.nome} avançará do Nível ${p.nivelPersonagem} para o Nível ${p.nivelPersonagem + 1}.)',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('btn_confirmar_subir_nivel'),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFB71C1C),
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Subir de Nível'),
        ),
      ],
    ),
  );

  if (confirmar != true || !context.mounted) return;

  int indiceClasse = 0;
  if (p.classes.length > 1) {
    final escolhido = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: FichaTokens.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => AppBottomSheetContainer(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Evoluir qual classe?',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: FichaTokens.textPrimary(ctx),
              ),
            ),
            const SizedBox(height: 10),
            ...p.classes.asMap().entries.map(
              (e) => ListTile(
                leading: Icon(
                  Icons.upgrade_rounded,
                  color: FichaTokens.brandPrimary(ctx),
                ),
                title: Text(
                  '${e.value.classeDefinicao.nome} (Nv. ${e.value.nivel} → ${e.value.nivel + 1})',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                onTap: () => Navigator.pop(ctx, e.key),
              ),
            ),
          ],
        ),
      ),
    );
    if (escolhido == null || !context.mounted) return;
    indiceClasse = escolhido;
  }

  final resumo = await cubit.subirNivelComResumo(indiceClasse);
  if (!context.mounted) return;
  if (resumo != null) {
    await mostrarDialogLevelUpWizard(
      context: context,
      resumo: resumo,
      cubit: cubit,
    );
  }
}


/// Diálogo seguro (StatefulWidget) para somar XP sem descartar o controller antes da animação.
class _DialogoAdicionarXP extends StatefulWidget {
  final FichaCubit cubit;

  const _DialogoAdicionarXP({required this.cubit});

  @override
  State<_DialogoAdicionarXP> createState() => _DialogoAdicionarXPState();
}

class _DialogoAdicionarXPState extends State<_DialogoAdicionarXP> {
  late final TextEditingController _ctrl;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Adicionar XP'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _ctrl,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: 'Pontos de XP a somar',
              hintText: 'Ex: 500 (máx. ${FichaCubit.maxXpPorAdicao})',
              errorText: _erro,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Apenas valores inteiros positivos até ${FichaCubit.maxXpPorAdicao} XP por operação.',
            style: TextStyle(
              fontSize: 12,
              color: FichaTokens.textSecondary(context),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('CANCELAR'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: FichaTokens.brandPrimary(context),
          ),
          onPressed: () {
            final val = int.tryParse(_ctrl.text.trim());
            if (val == null || val <= 0) {
              setState(
                () => _erro = 'Digite um número inteiro maior que zero.',
              );
              return;
            }
            if (val > FichaCubit.maxXpPorAdicao) {
              setState(
                () => _erro =
                    'Valor absurdo! Máximo ${FichaCubit.maxXpPorAdicao} XP por vez.',
              );
              return;
            }
            if (widget.cubit.personagem.experienciaAtual + val >
                FichaCubit.maxXpTotal) {
              setState(
                () => _erro =
                    'Ultrapassa o limite máximo de ${FichaCubit.maxXpTotal} XP.',
              );
              return;
            }
            Navigator.pop(context);
            widget.cubit.adicionarXP(val);
          },
          child: const Text('ADICIONAR'),
        ),
      ],
    );
  }
}

/// Card completo de Evolução, XP, Descanso, Multiclasse e Modo Solo/Tabletop.
/// Usado na aba inicial (Ficha) logo após Carga e também na aba Mais.
class CardEvolucaoNivel extends StatelessWidget {
  final Personagem personagem;
  final FichaCubit cubit;
  final Key? keyBotaoSubirNivel;
  final Key? keyTextoNivel;
  final Key? keyTextoXp;
  final Key? keyBotaoXp;

  const CardEvolucaoNivel({
    super.key,
    required this.personagem,
    required this.cubit,
    this.keyBotaoSubirNivel,
    this.keyTextoNivel,
    this.keyTextoXp,
    this.keyBotaoXp,
  });

  @override
  Widget build(BuildContext context) {
    final p = personagem;
    final prog = p.progressoXP;
    final podeSubir = p.podeSubirDeNivel;

    return Card(
      margin: EdgeInsets.zero,
      color: FichaTokens.card(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: podeSubir
              ? FichaTokens.condition(context).withValues(alpha: 0.6)
              : FichaTokens.border(context),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: FichaTokens.conditionSurface(context),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.auto_graph_rounded,
                    size: 20,
                    color: FichaTokens.condition(context),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Nível ${p.nivelPersonagem} • ${p.patamar.label}',
                        key: keyTextoNivel,
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                          color: FichaTokens.textPrimary(context),
                        ),
                      ),
                      Text(
                        p.nivelPersonagem >= 20
                            ? '${p.experienciaAtual} XP • Nível máximo atingido'
                            : '${p.experienciaAtual} / ${prog.xpNecessarioProximoNivel} XP para o Nível ${p.nivelPersonagem + 1}',
                        key: keyTextoXp,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: FichaTokens.textSecondary(context),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Explicar modo Solo vs Tabletop',
                  icon: const Icon(Icons.info_outline_rounded, size: 18),
                  onPressed: () => FichaInfoSheet.mostrar(
                    context,
                    titulo: 'Modo Solo vs Tabletop',
                    resumo:
                        'No modo Solo você pode subir de nível livremente a qualquer momento. No modo Tabletop, evoluir exige XP suficiente ou liberação do Mestre.',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: p.nivelPersonagem >= 20 ? 1.0 : prog.porcentagem,
                minHeight: 8,
                backgroundColor: FichaTokens.border(context),
                valueColor: AlwaysStoppedAnimation<Color>(
                  podeSubir
                      ? FichaTokens.condition(context)
                      : FichaTokens.brandPrimary(context),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Botão destacável SUBIR DE NÍVEL
            SizedBox(
              width: double.infinity,
              height: 46,
              child: FilledButton.icon(
                key: keyBotaoSubirNivel,
                style: FilledButton.styleFrom(
                  backgroundColor: podeSubir
                      ? const Color(0xFFB71C1C)
                      : FichaTokens.border(context),
                  foregroundColor: podeSubir
                      ? Colors.white
                      : FichaTokens.textSecondary(context),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: podeSubir
                    ? () => mostrarModalProgressaoEMulticlasse(context, cubit)
                    : null,
                icon: const Icon(Icons.upgrade_rounded, size: 22),
                label: const Text(
                  'SUBIR DE NÍVEL',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
            if (!podeSubir && p.nivelPersonagem < 20) ...[
              const SizedBox(height: 6),
              Text(
                'Modo Tabletop ativo: acumule ${prog.xpNecessarioProximoNivel} XP ou alterne para Modo Solo para evoluir.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: FichaTokens.textSecondary(context),
                ),
              ),
            ],
            const SizedBox(height: 10),

            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  key: keyBotaoXp,
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => _DialogoAdicionarXP(cubit: cubit),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('XP'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => mostrarModalDescanso(context, cubit, p),
                  icon: const Icon(Icons.hotel_outlined, size: 18),
                  label: const Text('Descansar'),
                ),
                ActionChip(
                  label: Text(
                    p.modoTabletopAtivo ? 'Modo: Tabletop' : 'Modo: Solo',
                  ),
                  onPressed: () =>
                      cubit.alternarModoTabletop(!p.modoTabletopAtivo),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}


/// Diálogo detalhado e seguro para editar o bônus "Outros" de PV ou PM com motivo.
class DialogoOutrosRecurso extends StatefulWidget {
  final String titulo;
  final int valorInicial;
  final String? motivoInicial;
  final String hintMotivo;

  const DialogoOutrosRecurso({
    super.key,
    required this.titulo,
    required this.valorInicial,
    this.motivoInicial,
    required this.hintMotivo,
  });

  @override
  State<DialogoOutrosRecurso> createState() => _DialogoOutrosRecursoState();
}

class _DialogoOutrosRecursoState extends State<DialogoOutrosRecurso> {
  static const int _min = -200;
  static const int _max = 999;

  late int _valorAtual;
  late final TextEditingController _valorCtrl;
  late final TextEditingController _motivoCtrl;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _valorAtual = widget.valorInicial.clamp(_min, _max);
    _valorCtrl = TextEditingController(text: '$_valorAtual');
    _motivoCtrl = TextEditingController(text: widget.motivoInicial ?? '');
  }

  @override
  void dispose() {
    _valorCtrl.dispose();
    _motivoCtrl.dispose();
    super.dispose();
  }

  void _ajustar(int delta) {
    final novo = (_valorAtual + delta).clamp(_min, _max);
    setState(() {
      _valorAtual = novo;
      _valorCtrl.text = '$novo';
      _erro = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.titulo,
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Informe o modificador extra no máximo e o motivo:',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFB91C1C),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(38, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => _ajustar(-5),
                  child: const Text('-5'),
                ),
                FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFFEE2E2),
                    foregroundColor: const Color(0xFFB91C1C),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(40, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => _ajustar(-1),
                  child: const Text('-1'),
                ),
                SizedBox(
                  width: 68,
                  child: TextField(
                    key: const Key('input_outros_recurso_valor'),
                    controller: _valorCtrl,
                    textAlign: TextAlign.center,
                    keyboardType: const TextInputType.numberWithOptions(
                      signed: true,
                    ),
                    decoration: const InputDecoration(
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 8,
                      ),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (txt) {
                      final parsed = int.tryParse(txt.trim());
                      setState(() {
                        if (parsed == null) {
                          _erro = 'Digite um número inteiro válido.';
                        } else if (parsed < _min || parsed > _max) {
                          _erro = 'Informe um valor entre $_min e +$_max.';
                        } else {
                          _valorAtual = parsed;
                          _erro = null;
                        }
                      });
                    },
                  ),
                ),
                FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFDCFCE7),
                    foregroundColor: const Color(0xFF15803D),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(40, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => _ajustar(1),
                  child: const Text('+1'),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF15803D),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(38, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => _ajustar(5),
                  child: const Text('+5'),
                ),
              ],
            ),
            if (_erro != null) ...[
              const SizedBox(height: 6),
              Text(
                _erro!,
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFFB91C1C),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              key: const Key('input_outros_recurso_motivo'),
              controller: _motivoCtrl,
              decoration: InputDecoration(
                labelText: 'Motivo / Origem',
                hintText: widget.hintMotivo,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        if (widget.valorInicial != 0)
          TextButton(
            onPressed: () =>
                Navigator.pop(context, (valor: 0, motivo: '')),
            child: const Text('Zerar'),
          ),
        FilledButton(
          key: const Key('btn_salvar_outros_recurso'),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFB71C1C),
            foregroundColor: Colors.white,
          ),
          onPressed: _erro != null
              ? null
              : () {
                  final parsed = int.tryParse(_valorCtrl.text.trim());
                  if (parsed == null || parsed < _min || parsed > _max) {
                    setState(
                      () => _erro = 'Informe um valor entre $_min e +$_max.',
                    );
                    return;
                  }
                  Navigator.pop(
                    context,
                    (valor: parsed, motivo: _motivoCtrl.text.trim()),
                  );
                },
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}
