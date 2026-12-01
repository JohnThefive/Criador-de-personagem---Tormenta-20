# ADR-005: Agentes de IA sob Demanda (Suporte à Decisão sem Escrita de Estado)

## Status
**Aceito**

## Data
2026-12-01

## Relacionado a
- [ADR-001: Painel do Personagem](./ADR-001-painel-do-personagem-e-integracao-de-arquitetura.md)
- [ADR-002 (rev. 2): Núcleo de Combate Tático e Modo Arena](./ADR-002%20%28rev.%202%29%20N%C3%BAcleo%20de%20Combate%20T%C3%A1tico%20e%20Modo%20Arena%20%28solo%20offline%29.md)
- [ADR-003: Painel do Mestre, Visibilidade e Handouts](./ADR-003%20Painel%20do%20Mestre,%20Aventuras,%20Besti%C3%A1rio,%20Mapa%20com%20Visibilidade%20e%20Handouts.md)
- [ADR-004: Conexão LAN entre Mestre e Jogadores](./ADR-004%20CONEX%C3%83O%20com%20o%20mestre%20em%20grupo.md)

---

## 1. Contexto

O aplicativo **Sábio de Arton (`t20_creator`)** é uma ferramenta mobile offline-first para criação de fichas, condução de combates táticos em grid 2D (Arena Solo) e sessões presenciais via rede local (Painel do Mestre + Fichas via LAN), segundo as regras de *Tormenta20 — Edição Jogo do Ano*.

Em mesa, três gargalos cognitivos recorrentes afetam jogadores e mestres:
1. **Progressão de personagem (Level Up):** filtrar dezenas de poderes de classe, poderes gerais e magias elegíveis para um papel desejado.
2. **Condução tática de ameaças em combate:** decidir rapidamente posicionamento, uso de habilidades com custo em PM, recargas e alvos no grid sem atrasar a rodada.
3. **Preparação e condução pelo Mestre:** compor encontros equilibrados por ND e redigir notas/handouts sem expor segredos aos jogadores conectados na LAN.

O uso ingênuo de modelos de linguagem (LLM) diretamente no cliente introduziria riscos graves: extração de chaves de API no APK, alucinação de regras/aritmética de T20, mutação indevida de estado por *function calling*, vazamento de dados `SomenteMestre` em sessões LAN e latência incompatível com combate por turnos.

---

## 2. Decisão

Adotamos uma arquitetura de **três agentes de suporte à decisão sob demanda** (**Mentor do Jogador**, **Co-Mestre** e **Agente Tático**), isolados no módulo vertical `lib/features/ia/`, regidos por **8 invariantes inegociáveis** e pelo princípio **"o motor determinístico decide a legalidade; o agente apenas sugere"**.

### 2.1 Invariantes Arquiteturais (I1–I8)

| ID | Invariante |
|----|------------|
| **I1** | **Pull-only:** nenhum agente executa em segundo plano, timer ou reação automática; toda execução nasce de toque explícito do usuário. |
| **I2** | **Zero poder de escrita:** a camada de agentes não recebe repositórios nem Cubits mutáveis; retorna exclusivamente `PropostaAgente<T>`. |
| **I3** | **Motor decide legalidade e cálculo:** regras de pré-requisito (`PoderValidadorService`), geometria (`GeometriaGrid`), PM (`PMService`), deslocamento (`MovimentoEngine`) e matemática tática (`CalculadoraTaticaT20`) são calculadas em código determinístico. |
| **I4** | **Saída estruturada e validada:** respostas de LLM usam `responseSchema` restrito aos IDs candidatos pré-validados; qualquer ID fora do conjunto legal é descartado. Nenhum *function calling* de escrita é permitido. |
| **I5** | **Privacidade garantida por tipo:** portas do jogador aceitam apenas `ContextoJogador` (construído sobre visão já filtrada); dados `SomenteMestre` jamais entram em contexto de jogador ou trafegam pela LAN. |
| **I6** | **IA 100% opcional:** sem rede, sem consentimento ou com IA desativada, todos os fluxos manuais e o Tático determinístico continuam operando normalmente. |
| **I7** | **Nenhum segredo embutido no APK:** proibido embutir chaves de API em código-fonte ou `--dart-define`. |
| **I8** | **Transparência e controle:** propostas originadas de LLM exibem o rótulo *"Gerado por IA"* e opção de **Reportar**, além de exigir consentimento prévio explícito. |

### 2.2 Decisões Técnicas Principais (D1–D7)

- **D1 — Topologia de execução:** `domain` define portas puras (sem depender de `flutter` nem `firebase_*`). Para agentes baseados em LLM (Mentor e Co-Mestre), a infraestrutura usa **Firebase AI Logic (`firebase_ai`)** com **App Check** (`AndroidDebugProvider` em desenvolvimento, `AndroidPlayIntegrityProvider` em release) e **Firebase Auth anônima**, acompanhado de `FakeAgentGateway` nos testes determinísticos.
- **D2 — Pipeline "Motor Decide, Agente Propõe":**
  1. Usuário toca no botão do agente (`Dica Tática` / `Pedir ao Sábio`).
  2. `ContextoBuilder` extrai o contexto mínimo tipado e calcula `baseStateHash`.
  3. Serviços determinísticos enumeram apenas candidatos legais.
  4. Planner determinístico (no Tático) ou Gateway LLM + Validador (no Mentor/Co-Mestre) ordena e justifica as opções.
  5. UI exibe `PropostaAgente<T>` com ações **Aplicar** / **Fechar** (e selo *"Gerado por IA"* + **Reportar** quando `OrigemProposta.ia`).
  6. **Aplicar** invoca o **mesmo use case / método de Cubit manual já existente**, abortando com estado `obsoleta` se o hash atual divergir de `baseStateHash`.
- **D3 — Agente Tático 100% determinístico no núcleo:** enumera movimentos (Dijkstra com terreno e zonas hostis), ataques, habilidades com custo em PM, recargas e áreas usando os motores já existentes no domínio e pontua por utilidade esperada em `< 5 ms` (meta `< 100 ms`) offline.
- **D4 — Isolamento em sessões LAN:** cada aparelho executa seus próprios agentes localmente; propostas nunca cruzam o WebSocket LAN (que trafega apenas intenções confirmadas com `commandId`/`turnRev` e `SnapshotMesa` sanitizado sem stats exatos de inimigos). Jogadores na LAN podem consultar o Tático local usando apenas sua ficha + `SnapshotMesa` sanitizado.
- **D5 — Defesa contra Prompt Injection e fidelidade às regras de T20:** campos textuais livres (`<objetivo_jogador>`) são sanitizados, limitados em tamanho e delimitados como dado; a instrução de sistema codifica explicitamente as **regras de acúmulo de bônus de Tormenta20** (mesma fonte não acumula, habilidades/perícias vs. itens/magias/parceiros/ambiente, mesmo atributo na mesma característica); e a validação pós-LLM descarta qualquer ID fora do conjunto fechado de candidatos legais.
- **D6 — Latência, custo e resiliência empírica:**
  - *Modelo adotado:* **`gemini-3.5-flash-lite`** via Gemini Developer API com `ThinkingConfig.withThinkingLevel(ThinkingLevel.low)` e `maxOutputTokens: 1024` (após verificação empírica de que modelos com *thinking* profundo padrão excediam 25 s de latência e tinham cota gratuita restrita a 20 req/dia, contra ~15 RPM / ~500 RPD e ~1,5–3,5 s no `gemini-3.5-flash-lite`).
  - *Compressão de contexto (*Rule-Gated Retrieval*):* `ContextoMentorBuilder` filtra via `PoderValidadorService`, prioriza por classe e palavras-chave do objetivo (teto padrão de 35 candidatos, resumos `≤ 120` caracteres), reduzindo o catálogo de ~1 MB para ~1.000 tokens por consulta.
  - *Cache e cota local:* cache em memória de **5 minutos** chaveado por `baseStateHash + objetivo` (0 ms / 0 chamadas em consultas repetidas) + cota diária local persistida em `PreferenciasIaRepository`.
- **D7 — Escopo faseado de implementação:**
  - *Implementado e verificado:* Fundação de domínio/consentimento/App Check + **Agente Tático determinístico (RF-IA5 Arena Solo / RF-IA6 Mesa do Mestre / cliente LAN sanitizado)** + **Mentor de Level Up — "Pedir ao Sábio" (RF-IA1)** + **Co-Mestre de Encontros com `CalculadoraNdT20`, perigos ambientais e tesouro (RF-IA3)** + **Co-Mestre de Notas/Handouts `SomenteMestre` (RF-IA4)**. Métricas aferidas em [`../avaliacao_agentes_tcc.md`](../avaliacao_agentes_tcc.md).
  - *Extensões futuras:* Tira-dúvidas com citação `fonteId` (RF-IA2), *server prompt templates* e *kill-switch* via Remote Config.

---

## 3. Alternativas Consideradas

- **(A) Chave da Gemini API direto no cliente (`--dart-define` / `.env`):** **Rejeitada.** Qualquer segredo no binário Android pode ser extraído via engenharia reversa, expondo a cota financeira a abuso irrestrito.
- **(B) Backend próprio dedicado (Cloud Run / Cloud Functions customizado):** **Adiada.** Aumenta custo operacional e manutenção para um app focado em uso offline/LAN; Firebase AI Logic + App Check atende o controle de acesso sem servidor próprio.
- **(C) Inferência local on-device (Gemini Nano / modelos locais):** **Evolução futura.** Fragmentação de hardware Android e consumo de RAM/armazenamento inviabilizam suporte uniforme no momento.
- **(D) Heurística/Planner determinístico sem LLM para combate tático:** **Adotada no Agente Tático (RF-IA5/RF-IA6).** Garante latência `< 100 ms`, custo zero por turno, funcionamento 100% offline e zero alucinação de regras espaciais ou de PM.

---

## 4. Consequências

### Positivas
- **Segurança por construção:** impossível um agente corromper a ficha, gastar PM ilegalmente ou vazar segredos do Mestre na LAN.
- **Alta testabilidade:** `lib/features/ia/domain/` é Dart puro, verificável em milissegundos com `flutter test` e testes de propriedade.
- **Zero regressão offline:** a Arena Solo e a Mesa do Mestre ganham suporte tático imediato mesmo em modo avião ou hotspot sem internet.

### Negativas e Trade-offs
- **Manutenção de builders de contexto:** como `domain/` do módulo de IA é desacoplado de `flutter` e das entidades legadas que importam `widgets.dart`, são necessários mapeadores explícitos em `lib/features/ia/data/builders/`.
- **Dependência de configuração Firebase para recursos generativos:** o Mentor (RF-IA1) exige projeto Firebase com App Check ativo para operar em produção (permanecendo desabilitado com aviso claro quando indisponível ou sem consentimento).

---

## 5. Riscos e Mitigações

| Risco | Mitigação |
|-------|-----------|
| Proposta aplicada sobre tabuleiro ou ficha já alterados | Verificação obrigatória de `baseStateHash` + validade temporal antes de delegar ao Cubit manual (`estado -> obsoleta`). |
| Vazamento acidental de dados `SomenteMestre` ou stats de monstros | Tipos distintos (`ContextoJogador` vs. `ContextoMestre`), mascaramento em `SnapshotMesa` e teste-canário automatizado. |
| Acoplamento acidental de `domain/` com Flutter ou Firebase | Teste automatizado de arquitetura (`arquitetura_ia_domain_test.dart`) inspecionando imports diretos e transitivos. |
| Direitos autorais de *Tormenta20* e LGPD | Envio mínimo de contexto (IDs e atributos essenciais, sem dados pessoais), diálogo de consentimento explícito e aviso legal no repositório. |

---

## 6. Requisitos Cobertos

- **RF-IA1 (Mentor — Build / Level Up):** sugestão ranqueada dentre poderes validados por `PoderValidadorService` *(implementado e verificado)*.
- **RF-IA2 (Mentor — Tira-dúvidas):** consulta fundamentada em `fonteId` local *(trabalho futuro)*.
- **RF-IA3 (Co-Mestre — Encontros, Perigos e Tesouro):** composição do bestiário validada e reparada por `CalculadoraNdT20`, com perigos ambientais e tesouro sugerido *(implementado e verificado)*.
- **RF-IA4 (Co-Mestre — Notas e Handouts):** rascunhos `SomenteMestre` salvos nas notas privadas da sessão sem transmissão automática via LAN *(implementado e verificado)*.
- **RF-IA5 (Tático — Arena Solo):** top-3 ações táticas determinísticas offline na Arena *(implementado e verificado)*.
- **RF-IA6 (Tático — Mesa do Mestre):** top-3 ações táticas determinísticas usando visão completa do Host, restrito a `VisaoMestre` *(implementado e verificado)*.
