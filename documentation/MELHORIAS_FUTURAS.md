# Lista de Melhorias Futuras — Sábio de Arton (`t20_creator`)

Este documento registra as melhorias técnicas planejadas para versões futuras do aplicativo, organizadas por subsistema e prioridade, servindo tanto como *backlog* de engenharia quanto como referência para limitações conhecidas e trabalhos futuros do TCC.

---

## 1. Criação de Personagem (Wizard)

### 1.1. Reordenar Perícias antes de Origem `[Prioridade Alta]`
* **Estado atual:** a sequência do Wizard segue `Raça → Classe → Atributos → Origem → Divindade → Perícias → Equipamento → Magias → Finalização`.
* **Limitação identificada:** poderes de Origem que exigem treinamento em uma perícia específica ficam indisponíveis durante a Etapa 3, pois as perícias de classe e extras por Inteligência só são escolhidas na Etapa 5.
* **Melhoria proposta:** alterar a ordem para **`Raça → Classe → Atributos → Perícias → Origem → Divindade → Equipamento → Magias → Finalização`**. Manter `Atributos` antes de `Perícias` preserva o cálculo de perícias extras por `INT` (`max(0, modINT)`) e garante que todos os pré-requisitos de atributos e perícias já estejam resolvidos ao chegar na Origem.

### 1.2. Navegação Bidirecional no Wizard (Padrão *Memento*) `[Prioridade Alta]`
* **Estado atual:** o fluxo é estritamente unidirecional (com modal de confirmação bloqueando retorno a cada etapa) para evitar inconsistências nos métodos `consolidar*()` do `PersonagemCubit`.
* **Melhoria proposta:** manter uma pilha de snapshots imutáveis (`List<PersonagemState> _historicoEtapas`) no `PersonagemCubit`:
  * Em `avancarEtapa()`: empilhar o estado antes de executar o `consolidar*()` da etapa.
  * Em `voltarEtapa()`: restaurar o snapshot anterior com `pop()`, descartando as escolhas da etapa atual e revertendo automaticamente a consolidação da etapa anterior sem vazar dados órfãos (`periciasTreinadas`, `poderesGerais`, `magiasConhecidas`, `itensInventario`, `escolhasHooks`).
  * Atualizar `CharacterCreatorScreen` (`listenWhen` para `current.etapaAtual != previous.etapaAtual`, `PopScope` e botão Voltar), `wizard_dialogs.dart` e a suíte `test/wizard_unidirectional_navigation_test.dart`.

### 1.3. Resolução Interativa de Pré-requisitos Pendentes na Finalização `[Prioridade Média]`
* **Estado atual:** poderes gerais escolhidos na Etapa 0 (*Versátil* do Humano, *Memória Póstuma* do Osteon, *Propósito de Criação* do Golem) antes da definição de Atributos (Etapa 2) passam por auditoria automática na Etapa 8 (`PaginaFinalizacao`), exibindo apenas um alerta informativo caso haja pendência.
* **Melhoria proposta:** permitir substituir o poder pendente diretamente na tela de conferência final (ou postergar a seleção do poder bônus racial para após Atributos/Perícias).

---

## 2. Motor de Regras e Compêndio

### 2.1. Expansão da Cobertura Automática do `EffectEngine` `[Prioridade Média]`
* **Estado atual:** dos 780 poderes de *Tormenta20 — Edição Jogo do Ano* no banco `tormenta20.sqlite3`, 41 possuem automação completa (`9 declarative` + `32 custom_handler`) e 739 operam em modo transparente (`manual_only` / `pm_action_manual`).
* **Melhoria proposta:** migrar progressivamente os poderes de classe e combate mais utilizados para hooks declarativos ou handlers dedicados, preservando o selo visual de transparência (`SeloAutomacaoPoder`).

### 2.2. Suporte Opcional a Suplementos Oficiais `[Prioridade Baixa]`
* **Estado atual:** o banco embarcado está filtrado para o livro básico (`t20_eja`), embora `CompendiumDatabase.queryByBooks()` já aceite múltiplos identificadores de livro.
* **Melhoria proposta:** permitir ativar suplementos adicionais (ex.: *Ameaças de Arton*, *Heróis de Arton*, classes variantes e distinções) por campanha ou mesa.

---

## 3. Combate Tático (Arena) e Sessão LAN

### 3.1. Ampliação da Automação de Magias Complexas no Grid `[Prioridade Média]`
* **Estado atual:** dano/cura, alcance, áreas geométricas (`GeometriaGrid`) e efeitos básicos funcionam automaticamente; magias de círculos altos ou altamente narrativas utilizam arbitragem manual.
* **Melhoria proposta:** expandir `ResolverMagiaService` para contemplar mais condições encadeadas, efeitos sustentados e magias avançadas, mantendo sempre o fallback explícito de aplicação manual.

### 3.2. Evolução de Segurança e Resiliência na Rede Local (LAN) `[Prioridade Baixa]`
* **Estado atual:** a comunicação presencial em LAN utiliza HTTP/WebSocket embarcado (`dart:io`) em redes locais privadas sem TLS.
* **Melhoria proposta:** adicionar suporte futuro a TLS local (`wss://`/`https://`) e aprimorar a reconexão automática após suspensão agressiva de processos em segundo plano no Android.

### 3.3. Movimentação Avançada no Grid: Obstáculos Transponíveis, Voo e Efeitos Especiais `[Prioridade Média]`
* **Estado atual:** `MovimentoEngine` e `TaticoPlanner` tratam `TipoTerreno.obstaculo` como bloqueio total (incluindo impedimento de corte de quina na diagonal), atendendo à regra padrão de movimento terrestre em *Tormenta20*.
* **Melhorias propostas:**
  * **Diferenciação de obstáculos (parede sólida vs. obstáculo baixo/fosso):** introduzir metadados ou subtipos de terreno (ex.: *mureta*, *fosso*, *barreira baixa*) que permitam travessia mediante gasto de deslocamento e disparo automático de teste de **Atletismo** (saltar ou escalar, conforme o capítulo de Perícias), com CD configurável pelo Mestre no editor de mapas.
  * **Deslocamentos especiais e eixo vertical (Voo, Escalada, Natação, Escavação):** estender `MovimentoEngine` e `GridMapa` para considerar tipos alternativos de deslocamento já presentes nos modelos de `Monstro`/ficha. Para **Voo**, adicionar controle de altitude (`elevacaoMetros`) por token, aplicando custo dobrado de movimento ao subir na vertical e permitindo sobrevoar obstáculos desde que haja espaço livre acima da célula.
  * **Magias e habilidades que ignoram barreiras:** adicionar flags contextuais de movimentação (ex.: `ignorarObstaculosSolidos`, `teletransporte`) para suportar efeitos como *Salto Dimensional*, *Forma Etérea*, criaturas incorpóreas ou poderes que atravessam obstáculos sólidos sem precisar contorná-los.

### 3.4. Clareza Visual de Terrenos e Pré-visualização de Rota no Grid `[Prioridade Alta]`
* **Estado atual:** ao ativar o modo de movimento, o destaque colorido de avaliação tática (*Zona Segura*, *Cobertura*, *Flanco*) substitui a cor de fundo de `TipoTerreno.dificil`, dificultando perceber por que certas células saltam +3,0m; além disso, o jogador vê apenas o custo final em metros, sem visualizar o trajeto calculado.
* **Melhorias propostas:**
  * **Pré-visualização de rota (path preview):** ao selecionar/tocar em uma célula alcançável, desenhar uma linha/setas passo a passo (usando `obterCaminhoAte`) mostrando exatamente o contorno ao redor de obstáculos e terrenos difíceis antes da confirmação do movimento.
  * **Indicador persistente de terreno difícil e obstáculos:** manter um ícone/padrão visual (ex.: hachura ou ícone de terreno acidentado) sobre células de `TipoTerreno.dificil` mesmo quando alcançáveis, e reforçar o contraste visual das células intransponíveis (`TipoTerreno.obstaculo`) na Arena e no Mapa LAN.

### 3.5. Recarga de Armas de Longo Alcance (Bestas, Armas de Fogo, etc.) `[Prioridade Média]`
* **Estado atual:** no modo de combate (tanto no **Modo Arena** quanto no **Combate LAN**), não existe ação nem controle de estado para recarregar armas de disparo que exigem recarga entre tiros (como bestas leves, bestas pesadas e armas de fogo). Além disso, o **agente determinístico** (`TaticoPlanner`) hoje só modela recarga de habilidades especiais (`recarregarHabilidade`) e não prevê estado de carga nem ação de recarga para armas.
* **Melhorias propostas:**
  * **Estado de carga por arma:** rastrear se a arma equipada está carregada ou descarregada após cada disparo (e, opcionalmente, consumir a munição correspondente do inventário).
  * **Ação de recarga no painel de combate:** disponibilizar o botão/ação **Recarregar** na Arena e no Combate LAN consumindo o tipo de ação adequado conforme as regras de *Tormenta20* (ex.: *ação de movimento* para besta leve; *ação padrão* para besta pesada, pistola e mosquete), respeitando reduções concedidas por poderes como *Saque Rápido*.
  * **Feedback visual:** impedir ou sinalizar visualmente ataques com arma descarregada no painel de turno.
  * **Integração no agente determinístico (`TaticoPlanner` / `ContextoTatico`):** incluir o estado de carga da arma no contexto tático e adicionar a ação de recarga de arma no planejador determinístico, para que ele valide se a arma está carregada antes de sugerir disparos e planeje combinações de turno envolvendo recarga (ex.: recarregar com ação de movimento + disparar, ou recarregar com ação padrão + reposicionar/buscar cobertura).

---

## 4. Compartilhamento e Portabilidade de Fichas

### 4.1. Exportação e Envio de Personagens para Outros Jogadores `[Prioridade Média]`
* **Estado atual:** cada personagem é salvo localmente em `personagens/personagem_{id}.json` com a foto referenciada por caminho local (`fotos/{id}.jpg`), sem fluxo de exportação/importação direta entre dispositivos fora da visualização de sessão LAN.
* **Melhoria proposta:** implementar exportação e importação portável de fichas (empacotando o JSON da ficha e, opcionalmente, o retrato em Base64 ou arquivo compacto, com geração de novo `id` na importação para evitar colisões), permitindo compartilhar personagens via menu nativo de compartilhamento do sistema (WhatsApp, e-mail, arquivos) ou transferência direta pela LAN.

