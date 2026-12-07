import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../domain/entities/personagem/classe.dart';
import '../../../../domain/entities/personagem/classe_do_personagem.dart';
import '../../../../domain/entities/personagem/divindade.dart';
import '../../../../domain/entities/habilidades_complexas/companheiro_animal.dart';
import '../../../../domain/entities/habilidades_complexas/montaria_sagrada.dart';
import '../../../../domain/services/data_services/call_formas_selvagens.dart';
import '../../../../domain/services/data_services/call_companheiros.dart';
import '../../../../domain/services/data_services/call_montaria_sagrada.dart';
import '../../../../domain/services/powers_service/classificador_automacao_poder.dart';
import 'modal_escolha_companheiro.dart';
import '../../../controllers/ficha_controller/ficha_cubit.dart';
import '../../../controllers/ficha_controller/ficha_state.dart';
import '../../../../helpers/deuses_jpeg.dart';
import '../../../widgets/app_safe_scaffold.dart';
import '../../../widgets/rpg_icon.dart';
import '../../../widgets/selo_automacao_poder.dart';
import '../../wizard_personagem/selecao_poderes_screen.dart';
import 'secoes_habilidades_progressao.dart';

class AbaHabilidadesView extends StatefulWidget {
  const AbaHabilidadesView({super.key});

  @override
  State<AbaHabilidadesView> createState() => _AbaHabilidadesViewState();
}

class _AbaHabilidadesViewState extends State<AbaHabilidadesView> {
  static final _regexGastarPM = RegExp(
    r'(?:gastar|gasta|pagar|paga|custa|gastando)\s+(?:\d+|X)\s*PM',
    caseSensitive: false,
  );

  static bool _ehAtivaPorPM(String descricao) =>
      _regexGastarPM.hasMatch(descricao);

  int _secaoSelecionada =
      0; // 0: Poderes | 1: Inatas | 2: Resumo | 3: Progresso
  StatusAutomacaoPoder? _filtroAutomacao;

  bool _passaFiltroAutomacao(StatusAutomacaoPoder status) =>
      _filtroAutomacao == null || _filtroAutomacao == status;

  Widget _buildBarraFiltroAutomacao(List<StatusAutomacaoPoder> todosStatus) {
    if (todosStatus.isEmpty) return const SizedBox.shrink();
    final qtdAuto = todosStatus
        .where((s) => s == StatusAutomacaoPoder.automatico)
        .length;
    final qtdAtiv = todosStatus
        .where((s) => s == StatusAutomacaoPoder.ativavel)
        .length;
    final qtdManual = todosStatus
        .where((s) => s == StatusAutomacaoPoder.manual)
        .length;

    Widget chipFiltro({
      required Key key,
      required String rotulo,
      required bool ativo,
      required VoidCallback onTap,
    }) {
      return ChoiceChip(
        key: key,
        label: Text(
          rotulo,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: ativo ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
        selected: ativo,
        visualDensity: VisualDensity.compact,
        onSelected: (_) => onTap(),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            chipFiltro(
              key: const Key('filtro_automacao_todos'),
              rotulo: 'Todos (${todosStatus.length})',
              ativo: _filtroAutomacao == null,
              onTap: () => setState(() => _filtroAutomacao = null),
            ),
            const SizedBox(width: 6),
            chipFiltro(
              key: const Key('filtro_automacao_automatico'),
              rotulo: 'Auto na ficha ($qtdAuto)',
              ativo: _filtroAutomacao == StatusAutomacaoPoder.automatico,
              onTap: () => setState(
                () => _filtroAutomacao = StatusAutomacaoPoder.automatico,
              ),
            ),
            const SizedBox(width: 6),
            chipFiltro(
              key: const Key('filtro_automacao_ativavel'),
              rotulo: 'Ativar na ficha ($qtdAtiv)',
              ativo: _filtroAutomacao == StatusAutomacaoPoder.ativavel,
              onTap: () => setState(
                () => _filtroAutomacao = StatusAutomacaoPoder.ativavel,
              ),
            ),
            const SizedBox(width: 6),
            chipFiltro(
              key: const Key('filtro_automacao_manual'),
              rotulo: 'Ajuste manual ($qtdManual)',
              ativo: _filtroAutomacao == StatusAutomacaoPoder.manual,
              onTap: () => setState(
                () => _filtroAutomacao = StatusAutomacaoPoder.manual,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _abrirSelecaoPoderes(
    BuildContext context,
    FichaCubit cubit, {
    int indiceClasse = 0,
  }) async {
    final p = cubit.personagem;
    if (p.classes.isEmpty) return;
    final atualizado = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            SelecaoPoderesScreen(personagem: p, indiceClasse: indiceClasse),
      ),
    );
    if (!context.mounted) return;
    if (atualizado != null) {
      cubit.atualizarPersonagem(atualizado);
    }
  }

  void _mostrarModalEscolhaCaminho(
    BuildContext context,
    FichaCubit cubit,
    ClasseDoPersonagem classeDoPersonagem,
    List<CaminhoDeClasse> caminhos,
  ) {
    final p = cubit.personagem;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                classeDoPersonagem.classeDefinicao.idClasse == 'cavaleiro'
                    ? 'Caminho do Cavaleiro (5º Nível)'
                    : 'Escolha de Caminho / Especialização',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                  color: Color(0xFFD32F2F),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                classeDoPersonagem.classeDefinicao.idClasse == 'cavaleiro'
                    ? 'No 5º nível, o cavaleiro deve escolher entre Bastião ou Montaria:'
                    : 'Selecione o caminho para a sua classe:',
                style: const TextStyle(fontSize: 13, color: Colors.black54),
              ),
              const SizedBox(height: 12),
              ...caminhos.map((cam) {
                final selecionado =
                    classeDoPersonagem.caminhoEscolhido?.nome == cam.nome;
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  color: selecionado ? Colors.red.shade50 : Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: selecionado
                          ? const Color(0xFFD32F2F)
                          : Colors.grey.shade300,
                      width: selecionado ? 2 : 1,
                    ),
                  ),
                  child: ListTile(
                    leading: Icon(
                      selecionado
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      color: selecionado
                          ? const Color(0xFFD32F2F)
                          : Colors.grey,
                    ),
                    title: Text(
                      cam.nome,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(cam.descricao),
                    onTap: () async {
                      Navigator.pop(ctx);
                      final clAtualizada = classeDoPersonagem.copyWith(
                        caminhoEscolhido: cam,
                      );
                      final novasClasses = List<ClasseDoPersonagem>.from(
                        p.classes,
                      );
                      final idx = p.classes.indexOf(classeDoPersonagem);
                      if (idx >= 0) {
                        novasClasses[idx] = clAtualizada;
                      } else {
                        novasClasses[0] = clAtualizada;
                      }
                      final novoP = p.copyWith(
                        classe_do_personagem: novasClasses,
                      );
                      await cubit.atualizarPersonagem(novoP);
                    },
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  void _mostrarModalAssumirFormaSelvagem(
    BuildContext context,
    FichaCubit cubit,
  ) {
    final p = cubit.personagem;
    final nivelDruida = p.nivelDruida;
    final formas = BancoDeFormasSelvagens.todas;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.8,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, scrollController) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Assumir Forma Selvagem',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF33691E),
                      ),
                    ),
                    Text(
                      'Seu PM: ${p.pmAtual}/${p.pmTotal}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: Colors.blueGrey,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'Escolha a forma que deseja assumir nesta cena:',
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView.builder(
                    controller: scrollController,
                    padding: appListPaddingWithBottomInset(
                      context,
                      const EdgeInsets.only(bottom: 16),
                    ),
                    itemCount: formas.length,
                    itemBuilder: (_, index) {
                      final forma = formas[index];
                      final tier = forma.tierParaNivel(nivelDruida);
                      final nivelForma = forma.getNivelParaDruida(nivelDruida);
                      final temPm = p.pmAtual >= nivelForma.custoPm;
                      final modsTexto = nivelForma.modificadores.entries
                          .map((e) => '+${e.value} ${e.key}')
                          .join(', ');

                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: Colors.grey.shade300),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.pets,
                                    color: Color(0xFF33691E),
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      forma.nome,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFE8F5E9),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      tier.toUpperCase(),
                                      style: const TextStyle(
                                        color: Color(0xFF2E7D32),
                                        fontWeight: FontWeight.bold,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                forma.descricaoGeral,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.black87,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.grey.shade50,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (modsTexto.isNotEmpty)
                                      Text(
                                        'Bônus: $modsTexto',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 12,
                                          color: Color(0xFF1B5E20),
                                        ),
                                      ),
                                    if (nivelForma.armasNaturais.isNotEmpty)
                                      Text(
                                        'Armas Naturais: ${nivelForma.armasNaturais.map((a) => "${a.tipo == 'duas_armas' ? '2x ' : ''}${a.dano} (${a.critico})").join(", ")}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Colors.black87,
                                        ),
                                      ),
                                    if (nivelForma.tamanho != null)
                                      Text(
                                        'Tamanho: ${nivelForma.tamanho}${nivelForma.deslocamento != null ? ' | Deslocamento: ${nivelForma.deslocamento}' : ''}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Colors.black54,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: temPm
                                        ? const Color(0xFF2E7D32)
                                        : Colors.grey.shade400,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                  onPressed: temPm
                                      ? () {
                                          Navigator.pop(ctx);
                                          cubit.atualizarPersonagem(
                                            p.assumirFormaSelvagem(forma),
                                          );
                                        }
                                      : null,
                                  child: Text(
                                    temPm
                                        ? 'Assumir esta Forma (${nivelForma.custoPm} PM)'
                                        : 'PM Insuficiente (${nivelForma.custoPm} PM)',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _mostrarModalEscolhaCompanheiroPainel(
    BuildContext context,
    FichaCubit cubit,
  ) {
    final p = cubit.personagem;
    mostrarModalEscolhaCompanheiro(
      context: context,
      nivelDruida: p.nivelDruida,
      onSelecionado: (comp) {
        cubit.atualizarPersonagem(p.copyWith(tipoCompanheiroAnimal: comp.key));
      },
    );
  }

  void _mostrarDialogoEditarMontaria(
    BuildContext context,
    FichaCubit cubit,
    MontariaSagrada montariaAtual,
  ) {
    showDialog<void>(
      context: context,
      builder: (_) => _DialogoEditarMontaria(
        cubit: cubit,
        montariaAtual: montariaAtual,
      ),
    );
  }

  Widget _buildBannerFormaSelvagemAtiva(
    BuildContext context,
    FichaCubit cubit,
  ) {
    final p = cubit.personagem;
    final forma = p.formaSelvagemAtiva!;
    final modsTexto = forma.modificadores.entries
        .map((e) => '+${e.value} ${e.key}')
        .join(', ');

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1B4332),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF52B788), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.pets, color: Color(0xFF95D5B2), size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Transfigurado: ${forma.nome}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF2D6A4F),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  forma.tier.toUpperCase(),
                  style: const TextStyle(
                    color: Color(0xFFD8F3DC),
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Bônus ativos: $modsTexto${forma.rd > 0 ? " | RD ${forma.rd}" : ""}${forma.tamanho != null ? " | Tamanho ${forma.tamanho}" : ""}',
            style: const TextStyle(color: Color(0xFFD8F3DC), fontSize: 12),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD32F2F),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: () {
                cubit.atualizarPersonagem(p.reverterFormaSelvagem());
              },
              icon: const Icon(Icons.undo, size: 16),
              label: const Text(
                'Reverter Forma (Ação Livre)',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCardFormaSelvagem(BuildContext context, FichaCubit cubit) {
    final p = cubit.personagem;
    if (p.estaEmFormaSelvagem) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: _buildBannerFormaSelvagemAtiva(context, cubit),
      );
    }

    return Card(
      color: const Color(0xFFF1F8E9),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFAED581)),
      ),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.pets, color: Color(0xFF33691E), size: 22),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Poder: Forma Selvagem',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: Color(0xFF33691E),
                    ),
                  ),
                ),
                Text(
                  'Druida Nv. ${p.nivelDruida}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF558B2F),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Gaste uma ação completa e PM para transformar-se em uma fera que você conhece, alterando estatísticas e ganhando armas naturais.',
              style: TextStyle(fontSize: 12, color: Colors.black87),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF33691E),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: () =>
                    _mostrarModalAssumirFormaSelvagem(context, cubit),
                icon: const Icon(Icons.flash_on, size: 16),
                label: const Text(
                  'Assumir Forma Selvagem',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCardCompanheiroAnimal(BuildContext context, FichaCubit cubit) {
    final p = cubit.personagem;
    final tipoKey = p.tipoCompanheiroAnimal;
    final comp = tipoKey != null ? BancoDeCompanheiros.getByKey(tipoKey) : null;
    final nivelDruida = p.nivelDruida;

    return Card(
      color: Colors.amber.shade50,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.amber.shade300),
      ),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.pets, color: Colors.brown, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    comp != null
                        ? 'Companheiro Animal: ${comp.nome}'
                        : 'Companheiro Animal',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: Colors.brown,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade200,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    TipoCompanheiroAnimal.tierParaNivel(
                      nivelDruida,
                    ).toUpperCase(),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 10,
                      color: Colors.brown,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (comp != null) ...[
              Text(
                comp.descricao,
                style: const TextStyle(fontSize: 12, color: Colors.black87),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber.shade200),
                ),
                child: Text(
                  'Benefício: ${comp.getBeneficioParaNivel(nivelDruida)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                    color: Colors.brown.shade800,
                  ),
                ),
              ),
            ] else ...[
              const Text(
                'Você possui o poder Companheiro Animal, mas ainda não selecionou o tipo de animal parceiro.',
                style: TextStyle(fontSize: 12, color: Colors.black87),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.brown,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () =>
                      _mostrarModalEscolhaCompanheiroPainel(context, cubit),
                  child: const Text('Escolher Tipo de Companheiro'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCardMontariaSagrada(BuildContext context, FichaCubit cubit) {
    final p = cubit.personagem;
    final montaria =
        p.montariaSagrada ??
        MontariaSagrada(
          nomeCustomizado: BancoDeRegrasMontariaSagrada.animalPadraoParaTamanho(
            p.tamanho,
          ),
          especie: BancoDeRegrasMontariaSagrada.animalPadraoParaTamanho(
            p.tamanho,
          ),
        );
    final tier = p.tierMontariaSagrada;
    final deslocamento = p.deslocamentoMontadoMetros;
    final beneficios = BancoDeRegrasMontariaSagrada.beneficiosParaTier(tier);

    return Card(
      color: Colors.amber.shade50,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.amber.shade400),
      ),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.pets, color: Colors.brown, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Montaria Sagrada: ${montaria.nomeCustomizado}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: Colors.brown,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.edit, size: 18, color: Colors.brown),
                  tooltip: 'Personalizar Montaria',
                  onPressed: () =>
                      _mostrarDialogoEditarMontaria(context, cubit, montaria),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade200,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    tier.toUpperCase(),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 10,
                      color: Colors.brown,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Espécie: ${montaria.especie} • Deslocamento: ${deslocamento}m',
              style: const TextStyle(fontSize: 12, color: Colors.black87),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amber.shade200),
              ),
              child: Text(
                'Benefício ($tier): $beneficios',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                  color: Colors.brown.shade800,
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (montaria.isVarianteMundana) ...[
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green.shade300),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.check_circle,
                      color: Colors.green,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Variante Mundana Ativa: Animal físico permanente (sem custo de PM).',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.green.shade900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      montaria.invocada
                          ? 'Status: Invocada na Cena (Ativa)'
                          : 'Status: Em Repouso / Dispensada',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: montaria.invocada
                            ? Colors.green.shade800
                            : Colors.grey.shade700,
                      ),
                    ),
                  ),
                  if (montaria.invocada)
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFD32F2F),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                      ),
                      onPressed: () {
                        cubit.atualizarPersonagem(p.dispensarMontariaSagrada());
                      },
                      icon: const Icon(Icons.close, size: 14),
                      label: const Text(
                        'Dispensar',
                        style: TextStyle(fontSize: 11),
                      ),
                    )
                  else
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.brown,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                      ),
                      onPressed: p.pmAtual >= 2
                          ? () {
                              cubit.atualizarPersonagem(
                                p.invocarMontariaSagrada(),
                              );
                            }
                          : null,
                      icon: const Icon(Icons.bolt_rounded, size: 14),
                      label: const Text(
                        'Invocar (2 PM)',
                        style: TextStyle(fontSize: 11),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text(
                'Variante Mundana (animal físico)',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                montaria.isVarianteMundana
                    ? 'Animal permanente físico (sujeito a terreno e passagens).'
                    : 'Animal sagrado/espiritual invocado por 2 PM até o fim da cena.',
                style: const TextStyle(fontSize: 11, color: Colors.black54),
              ),
              value: montaria.isVarianteMundana,
              onChanged: (val) {
                cubit.atualizarPersonagem(
                  p.alternarVarianteMundanaMontaria(val),
                );
              },
            ),
            Theme(
              data: Theme.of(
                context,
              ).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.zero,
                title: const Text(
                  'Propriedades Sagradas',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.brown,
                  ),
                ),
                children: BancoDeRegrasMontariaSagrada.propriedades.map((prop) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '• ',
                          style: TextStyle(
                            color: Colors.brown,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            prop,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.black87,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSeletorSecao() {
    const abas = [
      (id: 0, label: 'Poderes', icon: Icons.bolt_rounded),
      (id: 1, label: 'Inatas', icon: Icons.fingerprint_rounded),
      (id: 2, label: 'Resumo', icon: Icons.shield_outlined),
      (id: 3, label: 'Progresso', icon: Icons.timeline_rounded),
    ];

    return Container(
      key: const Key('seletor_subabas_poderes'),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFE2E8F0),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: abas.map((aba) {
          final sel = _secaoSelecionada == aba.id;
          return Expanded(
            child: InkWell(
              key: Key('subaba_poderes_${aba.label.toLowerCase()}'),
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() => _secaoSelecionada = aba.id),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                decoration: BoxDecoration(
                  color: sel ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: sel
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        aba.icon,
                        size: 15,
                        color: sel
                            ? const Color(0xFFB71C1C)
                            : const Color(0xFF475569),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        aba.label,
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                          color: sel
                              ? const Color(0xFFB71C1C)
                              : const Color(0xFF334155),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildAcordeaoOrigemFonte({
    required Key key,
    required String tag,
    required String titulo,
    required Color cor,
    required IconData icone,
    required List<Widget> children,
    Widget? leadingWidget,
    bool initiallyExpanded = false,
  }) {
    return Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cor.withValues(alpha: 0.35)),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: initiallyExpanded,
          tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          leading:
              leadingWidget ??
              CircleAvatar(
                radius: 17,
                backgroundColor: cor.withValues(alpha: 0.12),
                child: Icon(icone, size: 17, color: cor),
              ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: cor,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  tag,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  titulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                    color: cor,
                  ),
                ),
              ),
            ],
          ),
          children: children,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<FichaCubit>();

    return BlocBuilder<FichaCubit, FichaState>(
      buildWhen: (prev, curr) => prev.personagem != curr.personagem,
      builder: (context, state) {
        final p = state.personagem;
        final habRaca = p.raca?.habilidadesRaca.entries.toList() ?? const [];

        return CustomScrollView(
          slivers: [
            appNestedOverlapInjector(context),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              sliver: SliverToBoxAdapter(child: _buildSeletorSecao()),
            ),
            if (_secaoSelecionada == 2)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 28),
                sliver: SliverToBoxAdapter(
                  child: SecaoProficienciasEGerais(personagem: p, cubit: cubit),
                ),
              )
            else if (_secaoSelecionada == 3)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 28),
                sliver: SliverToBoxAdapter(
                  child: SecaoProgressaoPersonagem(
                    personagem: p,
                    cubit: cubit,
                    onGerenciarPoderes: () =>
                        _abrirSelecaoPoderes(context, cubit),
                  ),
                ),
              )
            else if (_secaoSelecionada == 0) ...[
              // --- SUB-ABA 0: PODERES (CLASSE, GERAIS & CONCEDIDOS) ---
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 28),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildBarraFiltroAutomacao([
                        for (final cl in p.classes)
                          for (final pod in cl.poderesEscolhidos)
                            ClassificadorAutomacaoPoder.classificar(pod),
                        for (final pg in p.poderesGerais)
                          ClassificadorAutomacaoPoder.classificar(pg),
                        for (final pc in p.poderesConcedidos)
                          ClassificadorAutomacaoPoder.classificar(pc),
                      ]),
                      // Poderes de Classe por classe
                      for (int idxCl = 0; idxCl < p.classes.length; idxCl++)
                        Builder(
                          builder: (_) {
                            final cl = p.classes[idxCl];
                            final def = cl.classeDefinicao;
                            final poderesEscolhidos = cl.poderesEscolhidos;
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  margin: const EdgeInsets.only(bottom: 10),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: cl.temPoderPendente
                                          ? const Color(0xFFB71C1C)
                                          : const Color(0xFFE2E8F0),
                                      width: cl.temPoderPendente ? 1.5 : 1,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 15,
                                            backgroundColor: const Color(
                                              0xFFB71C1C,
                                            ).withValues(alpha: 0.1),
                                            child: RpgIcon(
                                              iconName: def.iconeSvg,
                                              size: 16,
                                              color: const Color(0xFFB71C1C),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              'Poderes de ${def.nome} (Nv ${cl.nivel})',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w900,
                                                fontSize: 15,
                                                color: Color(0xFFB71C1C),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          FilledButton.tonalIcon(
                                            key: Key(
                                              'btn_gerenciar_poderes_$idxCl',
                                            ),
                                            onPressed: () =>
                                                _abrirSelecaoPoderes(
                                                  context,
                                                  cubit,
                                                  indiceClasse: idxCl,
                                                ),
                                            style: FilledButton.styleFrom(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              backgroundColor:
                                                  cl.temPoderPendente
                                                  ? const Color(0xFFB71C1C)
                                                  : const Color(0xFFFEE2E2),
                                              foregroundColor:
                                                  cl.temPoderPendente
                                                  ? Colors.white
                                                  : const Color(0xFF991B1B),
                                            ),
                                            icon: Icon(
                                              cl.temPoderPendente
                                                  ? Icons.add_circle_outline
                                                  : Icons.tune,
                                              size: 16,
                                            ),
                                            label: Text(
                                              cl.temPoderPendente
                                                  ? 'Escolher (${cl.poderesPendentes})'
                                                  : 'Gerenciar',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (idxCl == 0 && p.temPoderFormaSelvagem)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 8,
                                          ),
                                          child: _buildCardFormaSelvagem(
                                            context,
                                            cubit,
                                          ),
                                        ),
                                      if (idxCl == 0 &&
                                          p.temPoderCompanheiroAnimal)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 8,
                                          ),
                                          child: _buildCardCompanheiroAnimal(
                                            context,
                                            cubit,
                                          ),
                                        ),
                                      if (idxCl == 0 && p.temMontariaSagrada)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 8,
                                          ),
                                          child: _buildCardMontariaSagrada(
                                            context,
                                            cubit,
                                          ),
                                        ),
                                      const SizedBox(height: 8),
                                      if (poderesEscolhidos.isEmpty)
                                        Text(
                                          cl.nivel >= 2
                                              ? 'Nenhum poder de classe escolhido ainda. Toque em "Escolher" acima.'
                                              : 'Poderes de classe são escolhidos a partir do 2º nível.',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: Colors.grey.shade700,
                                          ),
                                        )
                                      else ...[
                                        for (final poder in poderesEscolhidos)
                                          if (_passaFiltroAutomacao(
                                            ClassificadorAutomacaoPoder
                                                .classificar(poder),
                                          ))
                                            _CardHabilidadeItem(
                                              titulo: poder.nome,
                                              descricao: poder.descricao,
                                              consomePM: _ehAtivaPorPM(
                                                poder.descricao,
                                              ),
                                              badgeTextoPassiva:
                                                  poder.ehPoderTormenta
                                                  ? 'Tormenta • Passiva'
                                                  : 'Passiva',
                                              statusAutomacao:
                                                  ClassificadorAutomacaoPoder
                                                      .classificar(poder),
                                              corTitulo: const Color(
                                                0xFFB71C1C,
                                              ),
                                              cubit: cubit,
                                            ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            );
                          },
                        ),

                      // Poderes Gerais (Combate, Destino, Magia, Tormenta, Origem)
                      if (p.poderesGerais.isNotEmpty) ...[
                        const Padding(
                          padding: EdgeInsets.only(top: 4, bottom: 8),
                          child: Text(
                            'Poderes Gerais & de Origem',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 15,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        ),
                        for (final pg in p.poderesGerais)
                          if (_passaFiltroAutomacao(
                            ClassificadorAutomacaoPoder.classificar(pg),
                          ))
                            _CardHabilidadeItem(
                              titulo: pg.nome,
                              descricao: pg.descricao,
                              consomePM: _ehAtivaPorPM(pg.descricao),
                              badgeTextoPassiva: 'Passiva',
                              statusAutomacao:
                                  ClassificadorAutomacaoPoder.classificar(pg),
                              corTitulo: const Color(0xFF1D4ED8),
                              cubit: cubit,
                            ),
                      ],

                      // Poderes Concedidos (Devoção)
                      if (p.poderesConcedidos.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.only(top: 8, bottom: 8),
                          child: Row(
                            children: [
                              if (p.divindade != null) ...[
                                SimboloDivindade(
                                  idDivindade: p.divindade!.id,
                                  tamanho: 28,
                                ),
                                const SizedBox(width: 8),
                              ],
                              const Expanded(
                                child: Text(
                                  'Poderes Concedidos (Devoção)',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 15,
                                    color: Color(0xFF92400E),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        for (final pc in p.poderesConcedidos)
                          if (_passaFiltroAutomacao(
                            ClassificadorAutomacaoPoder.classificar(pc),
                          ))
                            _CardHabilidadeItem(
                              titulo: pc.nome,
                              descricao: pc.descricao,
                              consomePM:
                                  !p.punicaoDivinaAtiva &&
                                  _ehAtivaPorPM(pc.descricao),
                              badgeTextoPassiva: p.punicaoDivinaAtiva
                                  ? 'Bloqueado (Punição)'
                                  : 'Passiva • Concedido',
                              statusAutomacao:
                                  ClassificadorAutomacaoPoder.classificar(pc),
                              corTitulo: p.punicaoDivinaAtiva
                                  ? Colors.grey
                                  : const Color(0xFFB45309),
                              cubit: cubit,
                            ),
                      ],
                    ],
                  ),
                ),
              ),
            ] else ...[
              // --- SUB-ABA 1: INATAS (ACORDEÕES DE RAÇA, ORIGEM, DEVOÇÃO E CLASSE) ---
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 28),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (p.raca != null)
                        _buildAcordeaoOrigemFonte(
                          key: const Key('acordeao_inatas_raca'),
                          tag: 'RAÇA',
                          titulo: p.raca!.nome,
                          cor: const Color(0xFFB71C1C),
                          icone: Icons.face_retouching_natural,
                          leadingWidget: CircleAvatar(
                            radius: 17,
                            key: const Key('icone_inata_raca'),
                            backgroundColor: const Color(
                              0xFFB71C1C,
                            ).withValues(alpha: 0.12),
                            child: RpgIcon(
                              iconName: p.raca!.icone,
                              size: 19,
                              color: const Color(0xFFB71C1C),
                            ),
                          ),
                          initiallyExpanded: true,
                          children: [
                            ...habRaca.map(
                              (e) => _CardHabilidadeItem(
                                titulo: e.key,
                                descricao: e.value,
                                consomePM: _ehAtivaPorPM(e.value),
                                badgeTextoPassiva: 'Passiva • Inata',
                                cubit: cubit,
                              ),
                            ),
                            if (p.poderTormentaDeformidade != null)
                              _CardHabilidadeItem(
                                titulo:
                                    'Deformidade (Tormenta): ${p.poderTormentaDeformidade!.nome}',
                                descricao:
                                    p.poderTormentaDeformidade!.descricao,
                                consomePM: _ehAtivaPorPM(
                                  p.poderTormentaDeformidade!.descricao,
                                ),
                                badgeTextoPassiva:
                                    'Tormenta • Sem perda de CAR',
                                corTitulo: const Color(0xFFB91C1C),
                                cubit: cubit,
                              ),
                          ],
                        ),

                      if (p.origem != null)
                        _buildAcordeaoOrigemFonte(
                          key: const Key('acordeao_inatas_origem'),
                          tag: 'ORIGEM',
                          titulo: p.origem!.nome,
                          cor: const Color(0xFF0F766E),
                          icone: Icons.history_edu_rounded,
                          children: [
                            Text(
                              p.origem!.descricao,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: Color(0xFF475569),
                                height: 1.35,
                              ),
                            ),
                            if (p.origem!.poderUnico.key.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              _CardHabilidadeItem(
                                titulo: p.origem!.poderUnico.nome,
                                descricao: p.origem!.poderUnico.descricao,
                                consomePM: _ehAtivaPorPM(
                                  p.origem!.poderUnico.descricao,
                                ),
                                badgeTextoPassiva: 'Benefício de Origem',
                                corTitulo: const Color(0xFF0F766E),
                                cubit: cubit,
                              ),
                            ],
                          ],
                        ),

                      if (p.divindade != null)
                        _buildAcordeaoOrigemFonte(
                          key: const Key('acordeao_inatas_devocao'),
                          tag: 'DEVOÇÃO',
                          titulo: p.divindade!.nome,
                          cor: const Color(0xFFB45309),
                          icone: Icons.wb_sunny_rounded,
                          leadingWidget: SimboloDivindade(
                            key: const Key('icone_inata_divindade'),
                            idDivindade: p.divindade!.id,
                            tamanho: 34,
                          ),
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                p.divindade!.titulo,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (p.ehDevotoFiel)
                                  Chip(
                                    visualDensity: VisualDensity.compact,
                                    backgroundColor: Colors.amber.shade100,
                                    label: Text(
                                      'Devoto Fiel',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.amber.shade900,
                                      ),
                                    ),
                                  ),
                                Chip(
                                  visualDensity: VisualDensity.compact,
                                  backgroundColor: Colors.grey.shade100,
                                  avatar: const Icon(
                                    Icons.colorize,
                                    size: 14,
                                    color: Colors.brown,
                                  ),
                                  label: Text(
                                    'Arma: ${p.divindade!.armaPreferida}',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ),
                                if (p.canalizacaoEnergia != null)
                                  Chip(
                                    visualDensity: VisualDensity.compact,
                                    backgroundColor:
                                        p.canalizacaoEnergia ==
                                            TipoEnergia.positiva
                                        ? Colors.amber.shade50
                                        : Colors.deepPurple.shade50,
                                    label: Text(
                                      'Energia ${p.canalizacaoEnergia == TipoEnergia.positiva ? "Positiva" : "Negativa"}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color:
                                            p.canalizacaoEnergia ==
                                                TipoEnergia.positiva
                                            ? Colors.amber.shade900
                                            : Colors.deepPurple.shade900,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const Divider(height: 16),
                            const Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Obrigações & Restrições:',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            ...p.divindade!.obrigacoesERestricoes.map(
                              (regra) => Padding(
                                padding: const EdgeInsets.only(bottom: 3),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    '• $regra',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey.shade800,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),

                      // Habilidades Fixas de cada Classe
                      for (int idxCl = 0; idxCl < p.classes.length; idxCl++)
                        Builder(
                          builder: (_) {
                            final classeDoPersonagem = p.classes[idxCl];
                            final classe = classeDoPersonagem.classeDefinicao;
                            final nivel = classeDoPersonagem.nivel;
                            final ehArcanista =
                                classe.idClasse.toLowerCase() == 'arcanista';
                            final podeAlterarCaminho =
                                !ehArcanista &&
                                classe.caminhosParaNivel(nivel).length > 1;
                            final habClasse = classe.habilidadesFixas.entries
                                .toList();

                            return _buildAcordeaoOrigemFonte(
                              key: Key('acordeao_inatas_classe_$idxCl'),
                              tag: 'CLASSE',
                              titulo: '${classe.nome} (Nível $nivel)',
                              cor: const Color(0xFF1E3A8A),
                              icone: Icons.school_outlined,
                              leadingWidget: CircleAvatar(
                                radius: 17,
                                key: Key('icone_inata_classe_$idxCl'),
                                backgroundColor: const Color(
                                  0xFF1E3A8A,
                                ).withValues(alpha: 0.12),
                                child: RpgIcon(
                                  iconName: classe.iconeSvg,
                                  size: 19,
                                  color: const Color(0xFF1E3A8A),
                                ),
                              ),
                              children: [
                                if (classeDoPersonagem.caminhoEscolhido != null)
                                  Card(
                                    color: Colors.amber.shade50,
                                    margin: const EdgeInsets.only(bottom: 8),
                                    child: ListTile(
                                      leading: const Icon(
                                        Icons.star,
                                        color: Colors.amber,
                                      ),
                                      title: Text(
                                        'Caminho: ${classeDoPersonagem.caminhoEscolhido!.nome}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      subtitle: Text(
                                        ehArcanista
                                            ? '${classeDoPersonagem.caminhoEscolhido!.descricao}\n(Escolha permanente definida na criação)'
                                            : classeDoPersonagem
                                                  .caminhoEscolhido!
                                                  .descricao,
                                      ),
                                      trailing: podeAlterarCaminho
                                          ? IconButton(
                                              icon: const Icon(
                                                Icons.edit,
                                                size: 18,
                                                color: Colors.brown,
                                              ),
                                              tooltip: 'Alterar caminho',
                                              onPressed: () =>
                                                  _mostrarModalEscolhaCaminho(
                                                    context,
                                                    cubit,
                                                    classeDoPersonagem,
                                                    classe.caminhosParaNivel(
                                                      nivel,
                                                    ),
                                                  ),
                                            )
                                          : null,
                                    ),
                                  )
                                else if (classe
                                    .caminhosParaNivel(nivel)
                                    .isNotEmpty)
                                  Card(
                                    color: Colors.red.shade50,
                                    margin: const EdgeInsets.only(bottom: 8),
                                    child: ListTile(
                                      leading: const Icon(
                                        Icons.stars,
                                        color: Color(0xFFD32F2F),
                                      ),
                                      title: Text(
                                        classe.idClasse == 'cavaleiro'
                                            ? 'Caminho do Cavaleiro (5º Nível)'
                                            : 'Especialização / Caminho Disponível',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFFD32F2F),
                                        ),
                                      ),
                                      subtitle: const Text(
                                        'Toque para escolher seu caminho!',
                                      ),
                                      trailing: const Icon(
                                        Icons.chevron_right,
                                        color: Color(0xFFD32F2F),
                                      ),
                                      onTap: () => _mostrarModalEscolhaCaminho(
                                        context,
                                        cubit,
                                        classeDoPersonagem,
                                        classe.caminhosParaNivel(nivel),
                                      ),
                                    ),
                                  ),
                                ...habClasse.map(
                                  (e) => _CardHabilidadeItem(
                                    titulo: e.key,
                                    descricao: e.value,
                                    consomePM: _ehAtivaPorPM(e.value),
                                    badgeTextoPassiva: 'Passiva',
                                    corTitulo: const Color(0xFF1E3A8A),
                                    cubit: cubit,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ],
            appBottomSafeSliver(context, extra: 0),
          ],
        );
      },
    );
  }
}

class _CardHabilidadeItem extends StatelessWidget {
  final String titulo;
  final String descricao;
  final bool consomePM;
  final String badgeTextoPassiva;
  final StatusAutomacaoPoder? statusAutomacao;
  final Color? corTitulo;
  final FichaCubit cubit;

  const _CardHabilidadeItem({
    required this.titulo,
    required this.descricao,
    required this.consomePM,
    required this.cubit,
    this.badgeTextoPassiva = 'Passiva',
    this.statusAutomacao,
    this.corTitulo,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          titulo,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: corTitulo,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: consomePM
                              ? const Color(0xFFE0F2FE)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: consomePM
                                ? const Color(0xFF7DD3FC)
                                : const Color(0xFFCBD5E1),
                          ),
                        ),
                        child: Text(
                          consomePM ? 'Gasta PM' : badgeTextoPassiva,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: consomePM
                                ? const Color(0xFF0369A1)
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (statusAutomacao != null) ...[
                    const SizedBox(height: 5),
                    SeloAutomacaoPoder(status: statusAutomacao!),
                  ],
                  const SizedBox(height: 4),
                  Text(descricao, style: const TextStyle(fontSize: 13)),
                ],
              ),
            ),
            if (consomePM) ...[
              const SizedBox(width: 8),
              BotaoAtivarPoderPM(nomePoder: titulo, cubit: cubit),
            ],
          ],
        ),
      ),
    );
  }
}


class _DialogoEditarMontaria extends StatefulWidget {
  final FichaCubit cubit;
  final MontariaSagrada montariaAtual;

  const _DialogoEditarMontaria({
    required this.cubit,
    required this.montariaAtual,
  });

  @override
  State<_DialogoEditarMontaria> createState() => _DialogoEditarMontariaState();
}

class _DialogoEditarMontariaState extends State<_DialogoEditarMontaria> {
  late final TextEditingController _nomeController;
  late final TextEditingController _especieController;

  @override
  void initState() {
    super.initState();
    _nomeController = TextEditingController(
      text: widget.montariaAtual.nomeCustomizado,
    );
    _especieController = TextEditingController(
      text: widget.montariaAtual.especie,
    );
  }

  @override
  void dispose() {
    _nomeController.dispose();
    _especieController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.cubit.personagem;
    return AlertDialog(
      title: const Text('Personalizar Montaria Sagrada'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nomeController,
            decoration: const InputDecoration(
              labelText: 'Nome da Montaria',
              hintText: 'Ex: Brioso, Relâmpago',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _especieController,
            decoration: const InputDecoration(
              labelText: 'Espécie / Tipo de Animal',
              hintText: 'Ex: Cavalo de Guerra, Pônei, Grifo',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.brown,
            foregroundColor: Colors.white,
          ),
          onPressed: () {
            final novoNome = _nomeController.text.trim().isEmpty
                ? 'Cavalo de Guerra'
                : _nomeController.text.trim();
            final novaEspecie = _especieController.text.trim().isEmpty
                ? 'Cavalo de Guerra'
                : _especieController.text.trim();
            widget.cubit.atualizarPersonagem(
              p.atualizarMontariaSagrada(
                widget.montariaAtual.copyWith(
                  nomeCustomizado: novoNome,
                  especie: novaEspecie,
                ),
              ),
            );
            Navigator.pop(context);
          },
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}
