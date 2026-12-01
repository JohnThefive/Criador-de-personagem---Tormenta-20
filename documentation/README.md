# Documentação Técnica do Projeto (T20 Creator — Sábio de Arton)

Este diretório centraliza a documentação arquitetural, diagramas, identidade visual e registros de decisões de engenharia (*Architecture Decision Records*) do aplicativo **T20 Creator** (*Tormenta20 — Edição Jogo do Ano*).

---

## Índice de ADRs (`ADR/`)

- **[ADR-001](./ADR/ADR-001-painel-do-personagem-e-integracao-de-arquitetura.md)** — *Painel do Personagem e Integração de Arquitetura:* separa UI responsiva mobile-first, `FichaCubit` com persistência contínua e serviços puros de cálculo da ficha.
- **[ADR-002 (rev. 2)](./ADR/ADR-002%20%28rev.%202%29%20N%C3%BAcleo%20de%20Combate%20T%C3%A1tico%20e%20Modo%20Arena%20%28solo%20offline%29.md)** — *Núcleo de Combate Tático e Modo Arena (Solo Offline):* define o motor determinístico de combate em grid 2D, economia de ações, iniciativa, alcance, áreas e modo treino offline.
- **[ADR-003](./ADR/ADR-003%20Painel%20do%20Mestre,%20Aventuras,%20Besti%C3%A1rio,%20Mapa%20com%20Visibilidade%20e%20Handouts.md)** — *Painel do Mestre, Aventuras, Bestiário, Mapa com Visibilidade e Handouts:* estabelece a gestão de campanhas, bestiário, Fog of War e projeção de visibilidade (`VisaoMestre` vs. `VisaoJogador`).
- **[ADR-004](./ADR/ADR-004%20CONEX%C3%83O%20com%20o%20mestre%20em%20grupo.md)** — *Conexão LAN entre Mestre e Jogadores:* especifica o servidor WebSocket/UDP embarcado (`dart:io`), projeção segura `SnapshotMesa` anti-metagaming, `commandId`/`turnRev` e bind por socket no cliente.
- **[ADR-005](./ADR/ADR-005-agentes-de-ia-sob-demanda.md)** — *Agentes de IA sob Demanda (Aceito):* define a arquitetura dos 3 agentes (`Mentor`, `Co-Mestre`, `Tático`) pull-only sem poder de escrita (`PropostaAgente<T>`), planner tático determinístico, *rule-gated retrieval* no Level Up e integração segura via Firebase AI Logic.

---

## Outros Artefatos

- **[`avaliacao_agentes_tcc.md`](./avaliacao_agentes_tcc.md)** — Relatório experimental gerado automaticamente (latência p50/p95, compressão de prompt e taxa de validade dos agentes).
- **[`diagrams/arquitetura-combate-vtt-mestre.html`](./diagrams/arquitetura-combate-vtt-mestre.html)** — Diagrama interativo (HTML + SVG) da arquitetura de combate VTT e sessão LAN.
- **[`Branding/BRAND_GUIDELINES.md`](./Branding/BRAND_GUIDELINES.md)** — Diretrizes visuais, paleta e ativos oficiais da marca *Sábio de Arton*.

---

## Padrões Adotados

1. **Separação UI vs. Domínio**: widgets de apresentação não contêm fórmulas ou validações de regras de *Tormenta20*.
2. **Imutabilidade**: entidades e estados utilizam estruturas imutáveis com `copyWith` e igualdade por valor.
3. **Agentes sem Escrita de Estado**: agentes retornam apenas `PropostaAgente<T>` validada contra `baseStateHash`; aplicar uma sugestão sempre aciona o fluxo manual existente.
4. **Persistência Contínua e Offline-First**: todos os módulos essenciais funcionam integralmente sem conexão à internet.
