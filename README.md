# Sábio de Arton (`t20_creator`)

Aplicativo Android *offline-first* em Flutter para criação de fichas, combate tático em grid 2D e sessões presenciais via rede local (LAN) no sistema **Tormenta20 — Edição Jogo do Ano**, com agentes de suporte à decisão sob demanda (*human-in-the-loop*).

---

## 1. Funcionalidades

- **Criação e Ficha de Personagem ([ADR-001](./documentation/ADR/ADR-001-painel-do-personagem-e-integracao-de-arquitetura.md)):** wizard guiado e ficha viva com cálculo determinístico de atributos, perícias, defesas, multiclasse, poderes (`PoderValidadorService`), grimório de magias (incluindo regras especiais como *Teurgista Místico* e poderes da Tormenta) e inventário.
- **Modo Arena Solo ([ADR-002](./documentation/ADR/ADR-002%20%28rev.%202%29%20N%C3%BAcleo%20de%20Combate%20T%C3%A1tico%20e%20Modo%20Arena%20%28solo%20offline%29.md)):** combate tático offline em grid 2D com iniciativa, economia de ações, alcance/linha de efeito (`GeometriaGrid`), gasto de PM (`PMService`), áreas persistentes e condições de T20.
- **Painel do Mestre e VTT ([ADR-003](./documentation/ADR/ADR-003%20Painel%20do%20Mestre,%20Aventuras,%20Besti%C3%A1rio,%20Mapa%20com%20Visibilidade%20e%20Handouts.md)):** gestão de campanhas, bestiário, mapas táticos com *Fog of War*, medição de áreas e separação estrita `VisaoMestre` × `VisaoJogador`.
- **Sessão em Grupo via LAN ([ADR-004](./documentation/ADR/ADR-004%20CONEX%C3%83O%20com%20o%20mestre%20em%20grupo.md)):** servidor WebSocket + descoberta UDP embarcado (`dart:io`), `SnapshotMesa` sanitizado anti-metagaming (sem expor PV/Defesa exatos de ameaças), arbitragem com `commandId`/`turnRev` e *bind* por socket mantendo dados móveis livres.
- **Agentes de Suporte à Decisão ([ADR-005](./documentation/ADR/ADR-005-agentes-de-ia-sob-demanda.md)):**
  - **Agente Tático (`Dica Tática`):** *planner* 100% determinístico e offline (`< 5 ms`) na Arena Solo e na Mesa do Mestre (`VisaoMestre`).
  - **Mentor do Jogador (`Pedir ao Sábio` — RF-IA1):** sugestão de poderes no *Level Up* via *Rule-Gated Retrieval* (`PoderValidadorService` → Gemini → validação de IDs em conjunto fechado e regras de acúmulo T20).
  - **Co-Mestre de Campanha (RF-IA3 / RF-IA4):** gerador de encontros equilibrados no Bestiário (`CalculadoraNdT20` com reparo automático de ND, perigos ambientais/climáticos e tesouro) e rascunhos narrativos/handouts sempre privados (`SomenteMestre`) no Escudo de Notas.

---

## 2. Arquitetura

O projeto adota **Clean Architecture** pragmática com gerenciamento de estado em `flutter_bloc`, entidades imutáveis (`Equatable` / `copyWith`), persistência local em JSON e isolamento estrito do módulo vertical `lib/features/ia/`:

```mermaid
flowchart LR
  UI["Presentation (Screens / Sheets)"] --> Cubit["Cubits (Ficha / Combate / Mestre / AgenteCubit)"]
  Cubit --> Domain["Domain Determinístico (Regras T20, Grid, PM, Validador, ND)"]
  Cubit --> IA["Features/IA Domain (TaticoPlanner, MentorBuildService, CoMestreService)"]
  IA --> Port["AgentGateway (Porta Pura)"]
  Port --> Firebase["Firebase AI Logic + App Check + Auth Anônima"]
```

Princípio central (**ADR-005**): **nenhum agente escreve estado**. Todo agente retorna `PropostaAgente<T>` atrelada a um `baseStateHash`; tocar em **Aplicar** valida se o estado não ficou obsoleto e aciona o **mesmo método manual** existente no Cubit.

---

## 3. IA Opcional, Privacidade e Governança

- **100% opcional:** com a IA desligada, sem consentimento ou sem internet, toda a ficha, a Arena, a Mesa LAN e o **Agente Tático** funcionam normalmente.
- **O que é enviado (quando ativada):** apenas resumo mínimo (ficha/candidatos legais no Mentor; resumo do grupo e candidatos do bestiário no Co-Mestre) para o **Firebase AI Logic** (`gemini-3.5-flash-lite`), protegido por **Firebase App Check** e **Auth anônima** — sem chaves secretas no código/APK e sem enviar anotações pessoais (`anotacoes`) ou vazar dados `SomenteMestre` pela LAN.
- **Transparência e controle:** diálogo de consentimento explícito na primeira ativação, rótulo **"Gerado por IA"**, botão **Reportar**, cota diária local, cache em memória de 5 minutos e botão **✨** na tela inicial para desligar a qualquer momento.

---

## 4. Como Rodar

Pré-requisitos: **Flutter SDK** (Dart `^3.10.8`).

```bash
flutter pub get
flutter run
```

> **Firebase opcional:** o app inicia e funciona offline mesmo sem rede. Para usar os agentes generativos na nuvem em um novo ambiente, configure um projeto Firebase com `flutterfire configure`, habilite *Anonymous Auth*, *Firebase AI Logic* (`firebase init ailogic`) e *App Check* (veja [ADR-005](./documentation/ADR/ADR-005-agentes-de-ia-sob-demanda.md)).

---

## 5. Testes e Métricas Verificadas

Contagem atual verificada por script (`find test -name '*_test.dart' | wc -l`): **67 arquivos de teste** (sendo **15 em `test/ia/`** cobrindo pureza arquitetural de `domain/`, planner tático, Mentor, Co-Mestre RF-IA3/RF-IA4, estado obsoleto, gateway/consentimento, privacidade canário e UI).

```bash
# Rodar toda a suíte de IA e segurança LAN
flutter test test/ia test/sessao_lan_agentes_seguranca_test.dart

# Regenerar o relatório experimental de latência e validade (TCC)
flutter test test/ia/avaliacao_metricas_tcc_test.dart

# Conferir contagem de arquivos de teste
find test -name '*_test.dart' | wc -l
```

Os resultados experimentais aferidos automaticamente estão em [`documentation/avaliacao_agentes_tcc.md`](./documentation/avaliacao_agentes_tcc.md).

---

## 6. Documentação Técnica

- [Índice Geral de Documentação e ADRs](./documentation/README.md)
- [ADR-001 — Painel do Personagem](./documentation/ADR/ADR-001-painel-do-personagem-e-integracao-de-arquitetura.md)
- [ADR-002 (rev. 2) — Combate Tático e Arena Solo](./documentation/ADR/ADR-002%20%28rev.%202%29%20N%C3%BAcleo%20de%20Combate%20T%C3%A1tico%20e%20Modo%20Arena%20%28solo%20offline%29.md)
- [ADR-003 — Painel do Mestre, Visibilidade e Handouts](./documentation/ADR/ADR-003%20Painel%20do%20Mestre,%20Aventuras,%20Besti%C3%A1rio,%20Mapa%20com%20Visibilidade%20e%20Handouts.md)
- [ADR-004 — Conexão LAN entre Mestre e Jogadores](./documentation/ADR/ADR-004%20CONEX%C3%83O%20com%20o%20mestre%20em%20grupo.md)
- [ADR-005 — Agentes de IA sob Demanda (Aceito)](./documentation/ADR/ADR-005-agentes-de-ia-sob-demanda.md)
- [Avaliação Experimental dos Agentes (TCC)](./documentation/avaliacao_agentes_tcc.md)

---

## 7. Aviso Legal

Este é um projeto acadêmico (TCC) e de fã, **não oficial** e sem fins comerciais. *Tormenta20*, Arton e todos os nomes, regras e conceitos associados são propriedade intelectual da **Jambô Editora** e de seus respectivos autores. Antes de qualquer distribuição pública (como Google Play Store), confira e cumpra integralmente a política vigente de conteúdo de fãs da Jambô Editora.
