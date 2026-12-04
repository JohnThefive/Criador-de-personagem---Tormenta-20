import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

/// Identificador das áreas principais do app que possuem dica contextual e guia rápido.
enum ChaveDicaTela {
  ficha('ficha'),
  mestre('mestre'),
  arena('arena');

  final String key;
  const ChaveDicaTela(this.key);
}

class ItemAjudaTela {
  final IconData icone;
  final String titulo;
  final String descricao;

  const ItemAjudaTela({
    required this.icone,
    required this.titulo,
    required this.descricao,
  });
}

class GuiaTelaInfo {
  final String titulo;
  final String resumoBanner;
  final List<ItemAjudaTela> itens;

  const GuiaTelaInfo({
    required this.titulo,
    required this.resumoBanner,
    required this.itens,
  });
}

/// Catálogo enxuto de dicas por tela (Ficha, Modo Mestre e Arena).
class CatalogoAjudaApp {
  CatalogoAjudaApp._();

  static GuiaTelaInfo para(ChaveDicaTela chave) {
    switch (chave) {
      case ChaveDicaTela.ficha:
        return const GuiaTelaInfo(
          titulo: 'Guia Rápido — Ficha',
          resumoBanner:
              'Toque nos valores de PV, PM, perícias e ataques para rolar ou ajustar. Use o ícone ? no topo para ver o que cada botão faz.',
          itens: [
            ItemAjudaTela(
              icone: Icons.favorite_outline,
              titulo: 'PV, PM e Combate',
              descricao:
                  'Ajuste pontos atuais rapidamente, role ataques/perícias com 1 toque e edite bônus "Outros" ou deslocamento livremente.',
            ),
            ItemAjudaTela(
              icone: Icons.search,
              titulo: 'Buscar nas Regras (Lupa)',
              descricao:
                  'Filtre poderes, magias e itens por efeito (ex.: crítico, defesa, deslocamento) sem sair da ficha.',
            ),
            ItemAjudaTela(
              icone: Icons.lock_open_outlined,
              titulo: 'Pós-Criação Livre',
              descricao:
                  'Ative o modo livre na aba de poderes para adicionar poderes fora dos pré-requisitos ou criar poderes customizados.',
            ),
            ItemAjudaTela(
              icone: Icons.wifi,
              titulo: 'Conectar à Mesa LAN',
              descricao:
                  'Entre na sala do Mestre para sincronizar PV/PM, enviar sua foto/ícone da raça e mover seu token no mapa.',
            ),
          ],
        );
      case ChaveDicaTela.mestre:
        return const GuiaTelaInfo(
          titulo: 'Guia Rápido — Modo Mestre',
          resumoBanner:
              'Toque em um token para abrir a mini-ficha arrastável e controlar PV, PM e buffs/debuffs. Use o ícone ? no topo para o resumo completo.',
          itens: [
            ItemAjudaTela(
              icone: Icons.near_me_outlined,
              titulo: 'Mover e Selecionar Tokens',
              descricao:
                  'Toque em um combatente no grid para mover respeitando deslocamento ou abrir a mini-ficha flutuante.',
            ),
            ItemAjudaTela(
              icone: Icons.timer_outlined,
              titulo: 'Buffs/Debuffs com Rodadas',
              descricao:
                  'Na mini-ficha, adicione efeitos com duração em rodadas ou Cena. Ao virar a rodada eles diminuem e apagam sozinhos ao zerar.',
            ),
            ItemAjudaTela(
              icone: Icons.warning_amber_rounded,
              titulo: 'Terrenos e Bloco de Perigo (⚠)',
              descricao:
                  'No editor do mapa, pinte Obstáculos, Terreno Difícil ou Perigo com condição do Escudo T20 (gera alerta no log sem auto-aplicar).',
            ),
            ItemAjudaTela(
              icone: Icons.cloud_outlined,
              titulo: 'Névoa de Guerra e Sala LAN',
              descricao:
                  'Revele/oculte células antes de enviar o mapa aos jogadores. Os buffs/debuffs de inimigos ficam visíveis só para o Mestre.',
            ),
          ],
        );
      case ChaveDicaTela.arena:
        return const GuiaTelaInfo(
          titulo: 'Guia Rápido — Arena Tática',
          resumoBanner:
              'Teste seu personagem em combate tático T20. Acompanhe o turno no topo, mova pelo grid e use suas ações no painel inferior.',
          itens: [
            ItemAjudaTela(
              icone: Icons.play_arrow_rounded,
              titulo: 'Turno e Iniciativa',
              descricao:
                  'O indicador superior mostra quem age agora e quantas ações (Padrão e Movimento) ainda restam no turno.',
            ),
            ItemAjudaTela(
              icone: Icons.directions_walk,
              titulo: 'Movimento no Grid',
              descricao:
                  'Toque nas células destacadas para deslocar seu personagem considerando terreno difícil e obstáculos.',
            ),
            ItemAjudaTela(
              icone: Icons.gavel_outlined,
              titulo: 'Ataques, Magias e Habilidades',
              descricao:
                  'Escolha a ação na barra inferior e selecione o alvo ou área para rolar ataque, dano e testes automaticamente.',
            ),
            ItemAjudaTela(
              icone: Icons.terminal,
              titulo: 'Log de Combate',
              descricao:
                  'Consulte rolagens de dados, críticos, custos de PM e efeitos aplicados em tempo real no terminal da arena.',
            ),
          ],
        );
    }
  }
}

/// Persistência leve em arquivo JSON (`dicas_vistas.json`) via `path_provider`,
/// com cache em memória e fallback seguro em web/testes.
class DicasVistasStore {
  static Set<String>? _cache;
  static Future<Set<String>>? _carregamento;

  static Future<File?> _obterArquivo() async {
    if (kIsWeb) return null;
    try {
      final dir = await getApplicationDocumentsDirectory();
      return File('${dir.path}${Platform.pathSeparator}dicas_vistas.json');
    } catch (_) {
      return null;
    }
  }

  static Future<Set<String>> _carregar() {
    if (_cache != null) return Future.value(_cache!);
    return _carregamento ??= () async {
      final vistas = <String>{};
      final arq = await _obterArquivo();
      if (arq != null && await arq.exists()) {
        try {
          final decoded = jsonDecode(await arq.readAsString());
          if (decoded is List) {
            vistas.addAll(decoded.whereType<String>());
          }
        } catch (_) {
          // Arquivo corrompido: ignora e recomeça limpo.
        }
      }
      _cache = vistas;
      _carregamento = null;
      return vistas;
    }();
  }

  static Future<bool> jaFoiVista(ChaveDicaTela chave) async {
    final set = await _carregar();
    return set.contains(chave.key);
  }

  static Future<void> marcarComoVista(ChaveDicaTela chave) async {
    final set = await _carregar();
    if (!set.add(chave.key)) return;
    final arq = await _obterArquivo();
    if (arq != null) {
      try {
        await arq.writeAsString(jsonEncode(set.toList()));
      } catch (_) {
        // Sem bloqueio caso filesystem não esteja disponível (ex.: testes).
      }
    }
  }

  @visibleForTesting
  static void resetarParaTeste({Set<String>? inicial}) {
    _cache = inicial == null ? <String>{} : Set<String>.from(inicial);
    _carregamento = null;
  }
}

/// Abre o Bottom Sheet de Guia Rápido da tela informada.
void exibirGuiaRapidoTela(BuildContext context, ChaveDicaTela chave) {
  final info = CatalogoAjudaApp.para(chave);
  final theme = Theme.of(context);
  final cs = theme.colorScheme;

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: cs.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (ctx) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.72,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.help_outline, color: cs.primary, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        info.titulo,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Fechar guia',
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: info.itens.length,
                    separatorBuilder: (_, _) => const Divider(height: 12),
                    itemBuilder: (_, idx) {
                      final item = info.itens[idx];
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(7),
                            decoration: BoxDecoration(
                              color: cs.primary.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              item.icone,
                              size: 18,
                              color: cs.primary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.titulo,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item.descricao,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: cs.onSurfaceVariant,
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Dica: segure o dedo (ou passe o mouse) em qualquer botão de ícone para ver o que ele faz.',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Botão `?` discreto para barra superior, com Tooltip nativo.
class BotaoAjudaTela extends StatelessWidget {
  final ChaveDicaTela chave;
  final Color? corIcone;
  final double tamanhoIcone;

  const BotaoAjudaTela({
    super.key,
    required this.chave,
    this.corIcone,
    this.tamanhoIcone = 22,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: Key('botao_ajuda_${chave.key}'),
      tooltip: 'Guia rápido desta tela',
      icon: Icon(Icons.help_outline, color: corIcone, size: tamanhoIcone),
      onPressed: () => exibirGuiaRapidoTela(context, chave),
    );
  }
}

/// Mini-banner inline não bloqueante exibido apenas na primeira visita de cada área.
class MiniBannerDicaWidget extends StatefulWidget {
  final ChaveDicaTela chave;
  final EdgeInsetsGeometry margin;

  const MiniBannerDicaWidget({
    super.key,
    required this.chave,
    this.margin = const EdgeInsets.fromLTRB(12, 8, 12, 4),
  });

  @override
  State<MiniBannerDicaWidget> createState() => _MiniBannerDicaWidgetState();
}

class _MiniBannerDicaWidgetState extends State<MiniBannerDicaWidget> {
  bool _visivel = false;

  @override
  void initState() {
    super.initState();
    _verificarVisibilidade();
  }

  Future<void> _verificarVisibilidade() async {
    final jaVista = await DicasVistasStore.jaFoiVista(widget.chave);
    if (!mounted) return;
    if (!jaVista) {
      setState(() => _visivel = true);
    }
  }

  Future<void> _dispensar() async {
    setState(() => _visivel = false);
    await DicasVistasStore.marcarComoVista(widget.chave);
  }

  @override
  Widget build(BuildContext context) {
    if (!_visivel) return const SizedBox.shrink();

    final info = CatalogoAjudaApp.para(widget.chave);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Container(
      key: Key('mini_banner_dica_${widget.chave.key}'),
      margin: widget.margin,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.primary.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(Icons.lightbulb_outline, size: 18, color: cs.primary),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  info.resumoBanner,
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.3),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      key: Key('btn_ver_botoes_${widget.chave.key}'),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 28),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () =>
                          exibirGuiaRapidoTela(context, widget.chave),
                      child: const Text(
                        'Ver botões',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    FilledButton.tonal(
                      key: Key('btn_entendi_${widget.chave.key}'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        minimumSize: const Size(0, 28),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: _dispensar,
                      child: const Text(
                        'Entendi',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
