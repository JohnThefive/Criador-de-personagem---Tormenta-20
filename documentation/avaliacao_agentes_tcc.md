# Avaliação Experimental dos Agentes — Sábio de Arton (TCC)

> **Arquivo gerado automaticamente** pela suíte determinística de benchmark:
> `flutter test test/ia/avaliacao_metricas_tcc_test.dart`

## 1. Agente Tático Determinístico (`TaticoPlanner` — RF-IA5 / RF-IA6)

Avaliado sobre **12 cenários** de combate tático em grids de `10×10` a `30×30` (incluindo obstáculos de linha de efeito, terreno difícil, zonas hostis persistentes, habilidades em recarga e escassez de PM):

| Métrica | Valor Aferido | Meta Arquitetural (ADR-005) |
|---|---|---|
| Cenários avaliados / opções geradas | 12 cenários / 36 opções | Top-3 por turno |
| Latência mediana (**p50**) | **4.73 ms** | `< 100 ms` |
| Latência **p95** | **7.06 ms** | `< 100 ms` |
| Latência máxima | **9.77 ms** | `< 100 ms` |
| Ações ilegais (PM excedido ou obstáculo) | **0 (0,0%)** | `0%` |
| Custo de rede / dependência online | **0 chamadas (100% offline)** | Offline-first |

---

## 2. Mentor do Jogador — Level Up (`ContextoMentorBuilder` + `MentorBuildService` — RF-IA1)

Avaliado sobre **8 cenários** (3 objetivos legítimos, 1 tentativa de *prompt injection* via `<objetivo_jogador>`, 1 resposta mista com ID alucinado, 1 resposta 100% alucinada/ilegal e 2 consultas repetidas em cache):

| Métrica | Valor Aferido | Observação |
|---|---|---|
| Latência local de filtragem (`PoderValidadorService` + poda) **p50 / p95** | **3.71 ms / 41.47 ms** | Pré-filtragem determinística no aparelho |
| Latência em *cache hit* (TTL 5 min por `baseStateHash + objetivo`) | **7.077 ms** | 0 chamadas à API em toques repetidos |
| Tamanho médio do prompt enviado (`instrucao + contexto`) | **3991 caracteres (~998 tokens)** | Redução > 99% frente ao catálogo bruto (~1 MB) |
| Taxa de validade das propostas aceitas | **100% (0 IDs fora do conjunto legal)** | IDs inventados descartados com `AvisoValidacao` |
| Bloqueio de resposta 100% alucinada/ilegal | **100% (1/1 bloqueada com `ErroAgente`)** | Impede sugestão sem pré-requisito ou já possuída |
| Vazamento do canário de privacidade (`anotacoes`) | **0 ocorrências** | Isolamento `ContextoMentorLevelUp` |
| Modelo configurado em produção/teste | `gemini-3.5-flash-lite` (`ThinkingLevel.low`) | Latência típica em rede móvel: ~1,5–3,5 s; Free Tier ~15 RPM / ~500 RPD |

---

## 3. Co-Mestre de Campanha (`ContextoCoMestreBuilder` + `CoMestreService` — RF-IA3 / RF-IA4)

Avaliado sobre **6 cenários** (4 encontros RF-IA3 incluindo composição superlotada com ID alucinado + *cache hit*, e 2 rascunhos privados RF-IA4):

| Métrica | Valor Aferido | Observação |
|---|---|---|
| Latência local de filtragem de bestiário (`BancoDeAmeacas` + ND) **p50 / p95** | **0.85 ms / 12.51 ms** | Pré-filtragem determinística por região e ND |
| Tamanho médio do prompt enviado | **1334 caracteres (~334 tokens)** | Redução drástica frente ao bestiário completo (~2 MB) |
| Encontros dentro da tolerância de ND (`±1,5 ND`) | **4/4 (100%)** | Reparo automático acionado em 1 cenário(s) superlotado(s) |
| IDs fora do bestiário que chegaram à UI | **0 (0,0%)** | Descartados com `ID_FORA_DO_BESTIARIO` |
| Rascunhos RF-IA4 gerados com `somenteMestre == true` | **2/2 (100%)** | Invariante I5 (nunca publicados na LAN) |
