# Relatório de Auditoria do Banco — Sábio de Arton (`tormenta20.sqlite3`)

## 1. Resumo Geral

- **Livros incluídos (`livro_id`):** `t20_eja`
- **Tamanho original (todos os livros):** `5.75 MB`
- **Tamanho final após filtro + compilação de Hooks + `VACUUM`:** `2.33 MB`
- **`PRAGMA integrity_check`:** `ok`
- **Erros de validação JSON / `livro_id`:** `0`
- **Correções de JSON raiz → Lista em `poderes`:** `{'effects': 387, 'costs': 8, 'prerequisites': 4}`
- **Pré-requisitos 1ª ed. → JdA convertidos:** `57`

## 2. Contagem Completa por Tabela

| Tabela | Original (5 livros) | Final (`t20_eja`) |
| :--- | ---: | ---: |
| `acessorios_magicos` | 137 | **65** |
| `ameacas` | 564 | **80** |
| `armaduras` | 23 | **10** |
| `armaduras_magicas_especificas` | 25 | **13** |
| `armas` | 96 | **40** |
| `armas_magicas_especificas` | 38 | **18** |
| `artefatos` | 32 | **5** |
| `bases_tipos` | 6 | **0** |
| `classes` | 16 | **14** |
| `classes_variantes` | 14 | **0** |
| `comodos` | 41 | **0** |
| `complicacoes` | 54 | **0** |
| `condicoes` | 35 | **35** |
| `construcoes_dominio` | 80 | **0** |
| `distincoes` | 59 | **0** |
| `divindades` | 23 | **20** |
| `encantamentos` | 161 | **53** |
| `escudos` | 7 | **2** |
| `esotericos_magicos` | 4 | **0** |
| `indice_remissivo` | 1098 | **1098** |
| `itens` | 388 | **115** |
| `itens_liturgicos` | 35 | **0** |
| `livros` | 5 | **1** |
| `magias` | 252 | **198** |
| `materiais_especiais` | 14 | **6** |
| `melhorias` | 48 | **29** |
| `mobilias` | 25 | **0** |
| `origens` | 131 | **35** |
| `pericias` | 29 | **29** |
| `pocoes` | 38 | **38** |
| `poderes` | 1841 | **780** |
| `racas` | 50 | **18** |
| `regras` | 77 | **31** |
| `subsistemas_classe` | 5 | **5** |
| `tabelas` | 51 | **14** |

## 3. Compilação dos Hooks (Arquitetura em 3 Camadas)

| Camada (`hook_tier`) | Quantidade | Significado |
| :--- | ---: | :--- |
| `declarative` | **9** | Bônus/toggles 100% automáticos e seguros |
| `custom_handler` | **32** | Regras com exceções/subsistemas tratados por handler Dart dedicado |
| `manual_only` | **739** | Exibidos com descrição + badge Manual (158 com botão de gastar PM) |

### Distribuição por Tipo de Hook Canônico

| `hook` | Ocorrências |
| :--- | ---: |
| `manual_only` | 581 |
| `pm_action_manual` | 158 |
| `custom_handler` | 32 |
| `stat_bonus` | 6 |
| `skill_bonus` | 5 |
| `combat_toggle` | 2 |

### Camada 1 — Poderes `declarative` (Revisão Completa)

| `id` | Nome | Origem | Hooks Compilados |
| :--- | :--- | :--- | :--- |
| `ataque_poderoso` | Ataque Poderoso | `override_id` | `[{"hook": "combat_toggle", "pmCost": 0, "action": "livre", "attackBonus": -2, "damageBonus": 5, "defenseBonus": 0, "duration": "ataque", "condition": "corpo_a_corpo"}]` |
| `atletico` | Atlético | `override_id` | `[{"hook": "skill_bonus", "skills": ["atletismo"], "value": 2}, {"hook": "stat_bonus", "target": "deslocamento", "value": 3}]` |
| `combate_defensivo` | Combate Defensivo | `override_id` | `[{"hook": "combat_toggle", "pmCost": 0, "action": "livre", "attackBonus": -2, "damageBonus": 0, "defenseBonus": 5, "duration": "turno"}]` |
| `costas_largas` | Costas Largas | `override_id` | `[{"hook": "stat_bonus", "target": "carga", "value": 5}]` |
| `esquiva` | Esquiva | `override_id` | `[{"hook": "stat_bonus", "target": "defesa", "value": 2}, {"hook": "skill_bonus", "skills": ["reflexos"], "value": 2}]` |
| `estilo_de_arma_e_escudo` | Estilo de Arma e Escudo | `override_id` | `[{"hook": "stat_bonus", "target": "defesa", "value": 2, "condition": "escudo_equipado"}]` |
| `investigador` | Investigador | `override_id` | `[{"hook": "skill_bonus", "skills": ["investigacao"], "value": 2}]` |
| `vitalidade` | Vitalidade | `override_id` | `[{"hook": "stat_bonus", "target": "pv_por_nivel", "value": 1}, {"hook": "skill_bonus", "skills": ["fortitude"], "value": 2}]` |
| `vontade_de_ferro` | Vontade de Ferro | `override_id` | `[{"hook": "stat_bonus", "target": "pm_cada_2_niveis", "value": 1}, {"hook": "skill_bonus", "skills": ["vontade"], "value": 2}]` |

### Camada 2 — Poderes `custom_handler` (Revisão Completa)

| `id` | Nome | Origem | Handler |
| :--- | :--- | :--- | :--- |
| `antenas` | Antenas | `override_id` | `[{"hook": "custom_handler", "handler": "poder_tormenta_escalavel", "params": {"skills": ["iniciativa", "percepcao", "vontade"], "base": 1, "step_every_two_others": 1}}]` |
| `articulacoes_flexiveis` | Articulações Flexíveis | `override_id` | `[{"hook": "custom_handler", "handler": "poder_tormenta_escalavel", "params": {"skills": ["acrobacia", "furtividade", "reflexos"], "base": 1, "step_every_two_others": 1}}]` |
| `ataque_especial` | Ataque Especial | `override_id` | `[{"hook": "custom_handler", "handler": "ataque_especial", "params": {"pm_per_step": 1, "bonus_per_step": 4, "upgrade_levels": [1, 5, 9, 13, 17]}}]` |
| `aumento_de_atributo` | Aumento de Atributo | `override_prefix:aumento_de_atributo` | `[{"hook": "custom_handler", "handler": "aumento_de_atributo", "params": {"value": 1, "max_per_tier": 1}}]` |
| `aumento_de_atributo_arcanista` | Aumento de Atributo | `override_prefix:aumento_de_atributo` | `[{"hook": "custom_handler", "handler": "aumento_de_atributo", "params": {"value": 1, "max_per_tier": 1}}]` |
| `aumento_de_atributo_barbaro` | Aumento de Atributo | `override_prefix:aumento_de_atributo` | `[{"hook": "custom_handler", "handler": "aumento_de_atributo", "params": {"value": 1, "max_per_tier": 1}}]` |
| `aumento_de_atributo_bardo` | Aumento de Atributo | `override_prefix:aumento_de_atributo` | `[{"hook": "custom_handler", "handler": "aumento_de_atributo", "params": {"value": 1, "max_per_tier": 1}}]` |
| `aumento_de_atributo_bucaneiro` | Aumento de Atributo | `override_prefix:aumento_de_atributo` | `[{"hook": "custom_handler", "handler": "aumento_de_atributo", "params": {"value": 1, "max_per_tier": 1}}]` |
| `aumento_de_atributo_cacador` | Aumento de Atributo | `override_prefix:aumento_de_atributo` | `[{"hook": "custom_handler", "handler": "aumento_de_atributo", "params": {"value": 1, "max_per_tier": 1}}]` |
| `aumento_de_atributo_cavaleiro` | Aumento de Atributo | `override_prefix:aumento_de_atributo` | `[{"hook": "custom_handler", "handler": "aumento_de_atributo", "params": {"value": 1, "max_per_tier": 1}}]` |
| `aumento_de_atributo_clerigo` | Aumento de Atributo | `override_prefix:aumento_de_atributo` | `[{"hook": "custom_handler", "handler": "aumento_de_atributo", "params": {"value": 1, "max_per_tier": 1}}]` |
| `aumento_de_atributo_druida` | Aumento de Atributo | `override_prefix:aumento_de_atributo` | `[{"hook": "custom_handler", "handler": "aumento_de_atributo", "params": {"value": 1, "max_per_tier": 1}}]` |
| `aumento_de_atributo_guerreiro` | Aumento de Atributo | `override_prefix:aumento_de_atributo` | `[{"hook": "custom_handler", "handler": "aumento_de_atributo", "params": {"value": 1, "max_per_tier": 1}}]` |
| `aumento_de_atributo_inventor` | Aumento de Atributo | `override_prefix:aumento_de_atributo` | `[{"hook": "custom_handler", "handler": "aumento_de_atributo", "params": {"value": 1, "max_per_tier": 1}}]` |
| `aumento_de_atributo_ladino` | Aumento de Atributo | `override_prefix:aumento_de_atributo` | `[{"hook": "custom_handler", "handler": "aumento_de_atributo", "params": {"value": 1, "max_per_tier": 1}}]` |
| `aumento_de_atributo_lutador` | Aumento de Atributo | `override_prefix:aumento_de_atributo` | `[{"hook": "custom_handler", "handler": "aumento_de_atributo", "params": {"value": 1, "max_per_tier": 1}}]` |
| `aumento_de_atributo_nobre` | Aumento de Atributo | `override_prefix:aumento_de_atributo` | `[{"hook": "custom_handler", "handler": "aumento_de_atributo", "params": {"value": 1, "max_per_tier": 1}}]` |
| `aumento_de_atributo_paladino` | Aumento de Atributo | `override_prefix:aumento_de_atributo` | `[{"hook": "custom_handler", "handler": "aumento_de_atributo", "params": {"value": 1, "max_per_tier": 1}}]` |
| `carapaca` | Carapaça | `override_id` | `[{"hook": "custom_handler", "handler": "poder_tormenta_escalavel", "params": {"target": "defesa", "base": 1, "step_every_two_others": 1}}]` |
| `deformidade` | Deformidade | `override_id` | `[{"hook": "custom_handler", "handler": "deformidade_lefou", "params": {"slots": 2, "skill_bonus": 2, "allow_tormenta_power_swap": true, "exempt_from_charisma_loss": true}}]` |
| `durao` | Durão | `override_id` | `[{"hook": "custom_handler", "handler": "durao_guerreiro", "params": {"pm_cost": 3, "action": "reacao", "damage_multiplier": 0.5}}]` |
| `encouracado` | Encouraçado | `override_id` | `[{"hook": "custom_handler", "handler": "linha_encouracado", "params": {"role": "base"}}]` |
| `engenhoqueiro` | Engenhoqueiro | `override_id` | `[{"hook": "custom_handler", "handler": "engenhoqueiro", "params": {}}]` |
| `fanatico` | Fanático | `override_id` | `[{"hook": "custom_handler", "handler": "linha_encouracado", "params": {"role": "fanatico"}}]` |
| `forma_selvagem` | Forma Selvagem | `override_id` | `[{"hook": "custom_handler", "handler": "forma_selvagem", "params": {}}]` |
| `furia` | Fúria | `override_id` | `[{"hook": "custom_handler", "handler": "furia_barbaro", "params": {"pm_cost": 2, "upgrade_levels": [1, 6, 11, 16]}}]` |
| `golpe_pessoal` | Golpe Pessoal | `override_id` | `[{"hook": "custom_handler", "handler": "golpe_pessoal", "params": {}}]` |
| `inexpugnavel` | Inexpugnável | `override_id` | `[{"hook": "custom_handler", "handler": "linha_encouracado", "params": {"role": "inexpugnavel"}}]` |
| `maos_membranosas` | Mãos Membranosas | `override_id` | `[{"hook": "custom_handler", "handler": "poder_tormenta_escalavel", "params": {"skills": ["atletismo", "fortitude"], "base": 1, "step_every_two_others": 1}}]` |
| `memoria_postuma` | Memória Póstuma | `override_id` | `[{"hook": "custom_handler", "handler": "memoria_postuma_osteon", "params": {}}]` |
| `olhos_vermelhos` | Olhos Vermelhos | `override_id` | `[{"hook": "custom_handler", "handler": "poder_tormenta_escalavel", "params": {"skills": ["intimidacao"], "base": 1, "step_every_two_others": 1}}]` |
| `versatil` | Versátil | `override_id` | `[{"hook": "custom_handler", "handler": "versatil_humano", "params": {"mandatory_skills": 1, "flexible_skill_or_general_power": 1}}]` |

## 4. Pré-requisitos Normalizados (1ª Edição → Jogo do Ano)

Total convertido: **57**

| Poder (`id`) | Nome | Atributo | Antes | Depois (JdA) |
| :--- | :--- | :---: | ---: | ---: |
| `acrobatico` | Acrobático | `des` | 15 | **2** |
| `acuidade_com_arma` | Acuidade com Arma | `des` | 13 | **1** |
| `alquimista_iniciado` | Alquimista Iniciado | `['int', 'sab']` | 13 | **1** |
| `ambidestria` | Ambidestria | `des` | 15 | **2** |
| `amigos_do_porto` | Amigo do Porto | `car` | 13 | **1** |
| `aparencia_inofensiva` | Aparência Inofensiva | `car` | 13 | **1** |
| `arqueiro_cacador` | Arqueiro | `sab` | 13 | **1** |
| `arqueiro_guerreiro` | Arqueiro | `sab` | 13 | **1** |
| `arremeso_potente` | Arremesso Potente | `for` | 13 | **1** |
| `arremesso_multiplo` | Arremesso Múltiplo | `des` | 13 | **1** |
| `ataque_poderoso` | Ataque Poderoso | `for` | 13 | **1** |
| `ataque_reflexo` | Ataque Reflexo | `des` | 13 | **1** |
| `atletico` | Atlético | `for` | 15 | **2** |
| `atraente` | Atraente | `car` | 13 | **1** |
| `chave` | Chave | `int` | 13 | **1** |
| `chuva_de_laminas` | Chuva de Lâminas | `des` | 19 | **4** |
| `comandar` | Comandar | `car` | 13 | **1** |
| `combate_defensivo` | Combate Defensivo | `int` | 13 | **1** |
| `companheiro_animal_adicional` | Companheiro Animal Adicional | `car` | 15 | **2** |
| `costas_largas` | Costas Largas | `con` | 13 | **1** |
| `costas_largas` | Costas Largas | `for` | 13 | **1** |
| `destruidor_barbaro` | Destruidor | `for` | 13 | **1** |
| `destruidor_guerreiro` | Destruidor | `for` | 13 | **1** |
| `disparo_rapido` | Disparo Rápido | `des` | 13 | **1** |
| `elo_com_a_natureza` | Elo com a Natureza | `sab` | 13 | **1** |
| `empunhadura_poderosa` | Empunhadura Poderosa | `for` | 17 | **3** |
| `engenhoqueiro` | Engenhoqueiro | `int` | 17 | **3** |
| `escaramuca` | Escaramuça | `des` | 15 | **2** |
| `esgrimista` | Esgrimista | `int` | 13 | **1** |
| `esquiva` | Esquiva | `des` | 13 | **1** |
| `estilo_de_arma_longa` | Estilo de Arma Longa | `for` | 13 | **1** |
| `estilo_de_duas_armas` | Estilo de Duas Armas | `des` | 15 | **2** |
| `estilo_de_duas_maos` | Estilo de Duas Mãos | `for` | 15 | **2** |
| `estrategia` | Estratégia | `int` | 13 | **1** |
| `farmaceutico` | Farmacêutico | `sab` | 13 | **1** |
| `foliao` | Folião | `car` | 13 | **1** |
| `fuga_formidavel` | Fuga Formidável | `int` | 13 | **1** |
| `inventario_organizado` | Inventário Organizado | `int` | 13 | **1** |
| `investigador` | Investigador | `int` | 13 | **1** |
| `lendas_e_historias` | Lendas e Histórias | `int` | 13 | **1** |
| `lingua_dos_becos` | Língua dos Becos | `for` | 13 | **1** |
| `maos_rapidas` | Mãos Rápidas | `des` | 15 | **2** |
| `medicina` | Medicina | `sab` | 13 | **1** |
| `mente_criminosa` | Mente Criminosa | `int` | 13 | **1** |
| `mestre_alquimista` | Mestre Alquimista | `['int', 'sab']` | 17 | **3** |
| `mira_apurada` | Mira Apurada | `sab` | 13 | **1** |
| `presenca_paralisante` | Presença Paralisante | `car` | 13 | **1** |
| `reflexos_de_combate` | Reflexos de Combate | `des` | 13 | **1** |
| `sarado` | Sarado | `for` | 17 | **3** |
| `sentidos_agucados` | Sentidos Aguçados | `sab` | 13 | **1** |
| `torcida` | Torcida | `car` | 13 | **1** |
| `totem_espiritual` | Totem Espiritual | `sab` | 13 | **1** |
| `trincado` | Trincado | `con` | 17 | **3** |
| `truque_magico` | Truque Mágico | `int` | 13 | **1** |
| `velocidade_ladina` | Velocidade Ladina | `des` | 15 | **2** |
| `vitalidade` | Vitalidade | `con` | 13 | **1** |
| `vontade_de_ferro` | Vontade de Ferro | `sab` | 13 | **1** |

## 5. Condições Oficiais (`condicoes` — 35)

| `id` | Nome | Tipo | Escalona para | Efeitos |
| :--- | :--- | :--- | :--- | :--- |
| `abalado` | Abalado | `medo` | `—` | -2 em testes de perícia |
| `agarrado` | Agarrado | `—` | `—` | Fica desprevenido; Fica imóvel; -2 em jogadas de ataque; Só pode usar armas leves ou naturais |
| `alquebrado` | Alquebrado | `mental` | `—` | Custo em PM de todas as habilidades +1 |
| `apavorado` | Apavorado | `medo` | `—` | -5 em testes de perícia; Não pode se aproximar voluntariamente da fonte do medo |
| `atordoado` | Atordoado | `mental` | `—` | Fica desprevenido; Perde a ação no turno |
| `caido` | Caído | `—` | `—` | -5 na Defesa contra ataques corpo a corpo; +5 na Defesa contra ataques à distância; -5 em jogadas de ataque corpo a corpo; Deslocamento reduzido a 1,5m (rastejar) |
| `cego` | Cego | `sentidos` | `—` | Fica desprevenido; Fica lento; -5 em testes de perícias baseadas em Força ou Destreza; Todos os alvos têm cobertura total contra seus ataques |
| `confuso` | Confuso | `mental` | `—` | No início do turno role 1d6: 1-2 age normalmente, 3-4 fica pasmo, 5-6 ataca o alvo mais próximo |
| `debilitado` | Debilitado | `—` | `inconsciente` | -5 em testes de Força, Destreza e Constituição; Se ficar debilitado novamente → fica inconsciente |
| `desprevenido` | Desprevenido | `—` | `—` | -5 na Defesa; -5 em Reflexos |
| `doente` | Doente | `metabolismo` | `—` | Efeitos variam conforme a doença (veja a descrição da doença) |
| `em_chamas` | Em Chamas | `—` | `—` | 1d6 pontos de dano de fogo no início de cada turno; Ação padrão para apagar (jogar no chão e rolar) |
| `enfeiticado` | Enfeitiçado | `mental` | `—` | Considera a fonte do efeito como aliada; A fonte recebe +10 em testes de Diplomacia contra você |
| `enjoado` | Enjoado | `metabolismo` | `—` | Pode usar apenas uma ação padrão OU uma ação de movimento por rodada (não ambas) |
| `enredado` | Enredado | `movimento` | `—` | Fica lento; Fica vulnerável; -2 em jogadas de ataque |
| `envenenado` | Envenenado | `veneno` | `—` | Efeitos variam conforme o veneno (veja a descrição do veneno) |
| `esmorecido` | Esmorecido | `mental` | `—` | -5 em testes de Inteligência, Sabedoria e Carisma |
| `exausto` | Exausto | `cansaco` | `inconsciente` | Fica debilitado; Fica lento; Fica vulnerável; Se ficar exausto novamente → fica inconsciente |
| `fascinado` | Fascinado | `mental` | `—` | -5 em testes de Percepção; Só pode observar a fonte da fascinação; Não pode atacar, se mover ou realizar outras ações |
| `fatigado` | Fatigado | `cansaco` | `exausto` | Fica fraco; Fica vulnerável; Se ficar fatigado novamente → fica exausto |
| `fraco` | Fraco | `—` | `debilitado` | -2 em testes de Força, Destreza e Constituição; Se ficar fraco novamente → fica debilitado |
| `frustrado` | Frustrado | `mental` | `esmorecido` | -2 em testes de Inteligência, Sabedoria e Carisma; Se ficar frustrado novamente → fica esmorecido |
| `imovel` | Imóvel | `movimento` | `—` | Todos os deslocamentos reduzidos a 0m |
| `inconsciente` | Inconsciente | `—` | `—` | Fica indefeso; Não pode realizar nenhuma ação |
| `indefeso` | Indefeso | `—` | `—` | Fica desprevenido; -10 na Defesa; Falha automaticamente em testes de Reflexos; Pode sofrer golpe de misericórdia |
| `lento` | Lento | `movimento` | `—` | Deslocamento reduzido à metade; Não pode correr; Não pode fazer investidas |
| `ofuscado` | Ofuscado | `sentidos` | `—` | -2 em jogadas de ataque; -2 em testes de Percepção |
| `paralisado` | Paralisado | `—` | `—` | Fica imóvel; Fica indefeso; Só pode realizar ações mentais |
| `pasmo` | Pasmo | `mental` | `—` | Perde todas as ações no turno |
| `petrificado` | Petrificado | `metamorfose` | `—` | Fica inconsciente; Ganha RD 8 (todos os tipos de dano) |
| `sangrando` | Sangrando | `metabolismo` | `—` | No início de cada turno: teste de Constituição CD 15 ou sofre 1d6 de dano |
| `sobrecarregado` | Sobrecarregado | `—` | `—` | -5 na penalidade de armadura; Deslocamento reduzido em –3m |
| `surdo` | Surdo | `sentidos` | `—` | Falha automática em testes de Percepção auditiva; -5 em testes de Iniciativa; Chance de falha em magias com componente verbal |
| `surpreendido` | Surpreendido | `—` | `—` | Fica desprevenido; Não pode realizar ações no turno de surpresa |
| `vulneravel` | Vulnerável | `—` | `—` | -2 na Defesa |
