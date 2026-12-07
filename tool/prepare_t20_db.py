#!/usr/bin/env python3
"""
Prepara o banco SQLite de Tormenta20 para o app Sábio de Arton.

Etapas executadas:
  1. Copia a base fonte (sem modificar a original) para um arquivo temporário.
  2. Filtra todas as tabelas pelo(s) livro_id(s) informado(s) em --books (padrão: t20_eja).
  3. Padroniza `effects`, `costs` e `prerequisites` de `poderes` sempre como listas JSON,
     normaliza nomes de atributos/typos (`forca`->`for`, `cos`->`con`, tipos de nível) e
     converte pré-requisitos legados da 1ª edição (attr_value >= 10 -> (val - 10) // 2).
  4. Compila as colunas `hook_tier` ('declarative' | 'custom_handler' | 'manual_only') e
     `hooks` (JSON canônico) aplicando `tool/hooks_overrides.json` + compilador conservador.
  5. Compacta com VACUUM, valida integridade SQLite + JSONs e grava atomicamente em assets/db/,
     gerando o relatório completo em tool/db_audit_report.md.
"""

from __future__ import annotations

import argparse
from collections import Counter, defaultdict
import json
import os
from pathlib import Path
import shutil
import sqlite3
import sys
import unicodedata
from typing import Any


PROJECT_ROOT = Path(__file__).resolve().parent.parent
_SIBLING_SOURCE = PROJECT_ROOT.parent / "tormenta20_source" / "db" / "tormenta20.sqlite3"
_HOME_SOURCE = Path.home() / "Documentos" / "projetos" / "tormenta20_source" / "db" / "tormenta20.sqlite3"
DEFAULT_SOURCE = _SIBLING_SOURCE if _SIBLING_SOURCE.exists() else _HOME_SOURCE
DEFAULT_OUTPUT = PROJECT_ROOT / "assets" / "db" / "tormenta20.sqlite3"
DEFAULT_REPORT = PROJECT_ROOT / "tool" / "db_audit_report.md"
DEFAULT_OVERRIDES = PROJECT_ROOT / "tool" / "hooks_overrides.json"
DEFAULT_SUBSISTEMAS = PROJECT_ROOT / "tool" / "subsistemas_classe_seed.json"

ATTR_ALIASES = {
    "for": "for",
    "forca": "for",
    "des": "des",
    "destreza": "des",
    "con": "con",
    "cos": "con",
    "constituicao": "con",
    "int": "int",
    "inteligencia": "int",
    "sab": "sab",
    "sabedoria": "sab",
    "car": "car",
    "carisma": "car",
}

LEVEL_PREREQ_ALIASES = {
    "character_lvl",
    "character_level",
    "level",
    "lvl_de_personagem",
}


def slugify(text: str) -> str:
    nfkd = unicodedata.normalize("NFKD", text.strip().lower())
    without_accents = "".join(ch for ch in nfkd if not unicodedata.combining(ch))
    return without_accents.replace(" ", "_")


def normalize_attr_value(raw: Any) -> Any:
    if isinstance(raw, str):
        key = slugify(raw)
        return ATTR_ALIASES.get(key, key)
    if isinstance(raw, list):
        return [normalize_attr_value(item) for item in raw]
    return raw


def format_bytes(num_bytes: int) -> str:
    if num_bytes < 1024:
        return f"{num_bytes} B"
    if num_bytes < 1024 * 1024:
        return f"{num_bytes / 1024:.1f} KB"
    return f"{num_bytes / (1024 * 1024):.2f} MB"


def list_user_tables(conn: sqlite3.Connection) -> list[str]:
    rows = conn.execute(
        """
        SELECT name FROM sqlite_master
        WHERE type = 'table' AND name NOT LIKE 'sqlite_%'
        ORDER BY name
        """
    ).fetchall()
    return [row[0] for row in rows]


def get_table_columns(conn: sqlite3.Connection, table: str) -> list[tuple[str, str]]:
    rows = conn.execute(f'PRAGMA table_info("{table}")').fetchall()
    return [(row[1], (row[2] or "").upper()) for row in rows]


def ensure_json_list(raw: Any) -> tuple[list[Any], bool]:
    """Garante que o valor decodificado seja uma lista JSON. Retorna (lista, foi_corrigido)."""
    if raw is None or raw == "":
        return [], False
    parsed = json.loads(raw) if isinstance(raw, str) else raw
    if isinstance(parsed, list):
        return parsed, False
    if isinstance(parsed, dict):
        return [parsed], True
    return [parsed], True


def filter_by_books(conn: sqlite3.Connection, books: list[str]) -> dict[str, tuple[int, int]]:
    placeholders = ",".join("?" for _ in books)
    counts_before_after: dict[str, tuple[int, int]] = {}

    conn.execute("PRAGMA foreign_keys = OFF")
    try:
        for table in list_user_tables(conn):
            cols = {col for col, _ in get_table_columns(conn, table)}
            before = conn.execute(f'SELECT COUNT(*) FROM "{table}"').fetchone()[0]

            if "livro_id" in cols:
                conn.execute(
                    f'DELETE FROM "{table}" WHERE livro_id NOT IN ({placeholders})',
                    books,
                )
            elif table == "livros":
                conn.execute(
                    f'DELETE FROM "livros" WHERE id NOT IN ({placeholders})',
                    books,
                )

            after = conn.execute(f'SELECT COUNT(*) FROM "{table}"').fetchone()[0]
            counts_before_after[table] = (before, after)

        conn.commit()
    finally:
        conn.execute("PRAGMA foreign_keys = ON")

    return counts_before_after


def normalize_prereq_node(
    node: Any,
    poder_id: str,
    poder_name: str,
    conversions: list[dict[str, Any]],
) -> bool:
    changed = False
    if isinstance(node, list):
        for item in node:
            if normalize_prereq_node(item, poder_id, poder_name, conversions):
                changed = True
    elif isinstance(node, dict):
        req_type = node.get("type")
        if isinstance(req_type, str) and req_type in LEVEL_PREREQ_ALIASES and req_type != "character_lvl":
            node["type"] = "character_lvl"
            changed = True

        if "attr" in node:
            norm_attr = normalize_attr_value(node["attr"])
            if norm_attr != node["attr"]:
                node["attr"] = norm_attr
                changed = True

        val = node.get("value")
        if (
            node.get("type") == "attr_value"
            and isinstance(val, (int, float))
            and not isinstance(val, bool)
            and val >= 10
        ):
            old_val = int(val)
            new_val = (old_val - 10) // 2
            node["value"] = new_val
            conversions.append(
                {
                    "poder_id": poder_id,
                    "poder_name": poder_name,
                    "attr": node.get("attr"),
                    "old_value": old_val,
                    "new_value": new_val,
                }
            )
            changed = True

        for v in node.values():
            if isinstance(v, (dict, list)):
                if normalize_prereq_node(v, poder_id, poder_name, conversions):
                    changed = True
    return changed


def normalize_effect_node(node: Any) -> bool:
    changed = False
    if isinstance(node, list):
        for item in node:
            if normalize_effect_node(item):
                changed = True
    elif isinstance(node, dict):
        if "attr" in node:
            norm_attr = normalize_attr_value(node["attr"])
            if norm_attr != node["attr"]:
                node["attr"] = norm_attr
                changed = True
        for v in node.values():
            if isinstance(v, (dict, list)):
                if normalize_effect_node(v):
                    changed = True
    return changed


def extract_pm_cost(costs: list[Any]) -> int | None:
    """Extrai o custo numérico em PM quando explícito e simples."""
    for c in costs:
        if not isinstance(c, dict):
            continue
        ctype = str(c.get("type", "")).strip().upper()
        val = c.get("value")
        if ctype == "PM" and isinstance(val, (int, float)) and not isinstance(val, bool):
            return int(val)
    return None


def has_blocking_condition(ef: dict[str, Any]) -> bool:
    """
    Retorna True se o efeito tiver requisito/condição textual ou duração temporária
    que impeça aplicá-lo automaticamente como bônus passivo permanente.
    """
    for key in ("requirement", "requirements", "Requirement", "condition", "trigger"):
        val = ef.get(key)
        if val not in (None, "", [], {}):
            return True

    duration = ef.get("duration")
    if duration not in (None, "", "permanente", "passivo", "sempre"):
        return True

    if ef.get("costs") not in (None, "", []):
        return True

    return False


def compile_declarative_hooks_conservatively(
    effects: list[Any],
    costs: list[Any],
    prereqs: list[Any],
    valid_skill_ids: set[str],
) -> tuple[str, list[dict[str, Any]]]:
    """
    Compilador conservador: só promove para `declarative` efeitos 100% passivos,
    numéricos, sem pré-requisitos situacionais (`sub_type == 'soft'`) e com
    `duration == 'permanente'`. Caso contrário retorna `manual_only` (com
    `pm_action_manual` se houver custo em PM claro).
    """
    pm_cost = extract_pm_cost(costs)

    # Se o poder tem custo em PM e não foi curado manualmente em hooks_overrides.json,
    # nunca aplicamos passivamente — expomos botão de gastar PM + aplicação manual.
    if pm_cost is not None:
        return "manual_only", [{"hook": "pm_action_manual", "pmCost": pm_cost}]

    # Se possui condição situacional (`sub_type: soft`) em prerequisites, não promover como passivo fixo.
    has_soft_prereq = any(
        isinstance(pr, dict) and str(pr.get("sub_type", "")).lower() == "soft"
        for pr in prereqs
    )
    if has_soft_prereq or not effects:
        return "manual_only", [{"hook": "manual_only"}]

    compiled: list[dict[str, Any]] = []
    all_converted = True

    for ef in effects:
        if not isinstance(ef, dict):
            all_converted = False
            continue
        if has_blocking_condition(ef):
            all_converted = False
            continue
        if str(ef.get("duration", "")).strip().lower() != "permanente":
            all_converted = False
            continue

        ef_type = slugify(str(ef.get("type", "")))
        val = ef.get("value")
        int_val = int(val) if isinstance(val, (int, float)) and not isinstance(val, bool) else None

        if ef_type in ("defense_improvement", "defense_improvment") and int_val is not None:
            compiled.append({"hook": "stat_bonus", "target": "defesa", "value": int_val})
            continue

        if ef_type in (
            "expertise_improvement",
            "skill_improvement",
            "skill_improvment",
            "skill_test_improvement",
            "skill_test_improvment",
        ) and int_val is not None:
            raw_skills = ef.get("expertise") or ef.get("skill")
            skill_list = raw_skills if isinstance(raw_skills, list) else ([raw_skills] if raw_skills else [])
            normalized_skills = [slugify(str(s)) for s in skill_list if s]
            if normalized_skills and all(s in valid_skill_ids for s in normalized_skills):
                compiled.append(
                    {"hook": "skill_bonus", "skills": normalized_skills, "value": int_val}
                )
                continue

        if ef_type in (
            "rd_improvement",
            "damage_resistance",
            "damage_resistence_improvement",
            "damage_resitence_improvement",
            "damage_resist_improvement",
        ) and int_val is not None:
            compiled.append({"hook": "stat_bonus", "target": "rd", "value": int_val})
            continue

        if ef_type == "inventory_improvement" and int_val is not None:
            compiled.append({"hook": "stat_bonus", "target": "carga", "value": int_val})
            continue

        if ef_type in ("cd_improvement", "cd_magic_improvement", "dc_improvement") and int_val is not None:
            compiled.append({"hook": "stat_bonus", "target": "cd_magia", "value": int_val})
            continue

        if ef_type in ("attr_bonus_improvement", "attribute_improvement") and int_val is not None:
            attr = normalize_attr_value(ef.get("attr"))
            if isinstance(attr, str) and attr in ("for", "des", "con", "int", "sab", "car"):
                compiled.append({"hook": "attr_bonus", "attr": attr, "value": int_val})
                continue

        if ef_type in ("skill_training", "skill_traing", "skill_traning"):
            raw_skills = ef.get("skill")
            skill_list = raw_skills if isinstance(raw_skills, list) else ([raw_skills] if raw_skills else [])
            normalized_skills = [slugify(str(s)) for s in skill_list if s]
            if normalized_skills and all(s in valid_skill_ids for s in normalized_skills):
                compiled.append({"hook": "grant_skill_training", "skills": normalized_skills})
                continue

        all_converted = False

    if compiled and all_converted:
        return "declarative", compiled

    return "manual_only", [{"hook": "manual_only"}]


def normalize_and_compile_poderes(
    conn: sqlite3.Connection,
    overrides_path: Path,
) -> dict[str, Any]:
    existing_cols = {col for col, _ in get_table_columns(conn, "poderes")}
    if "hook_tier" not in existing_cols:
        conn.execute(
            "ALTER TABLE poderes ADD COLUMN hook_tier TEXT NOT NULL DEFAULT 'manual_only'"
        )
    if "hooks" not in existing_cols:
        conn.execute(
            "ALTER TABLE poderes ADD COLUMN hooks JSON NOT NULL DEFAULT '[]'"
        )
    conn.execute(
        "CREATE INDEX IF NOT EXISTS idx_poderes_hook_tier ON poderes(hook_tier)"
    )

    valid_skill_ids = {
        slugify(row[0]) for row in conn.execute("SELECT id FROM pericias").fetchall()
    }

    overrides_by_id: dict[str, Any] = {}
    overrides_by_prefix: dict[str, Any] = {}
    if overrides_path.exists():
        raw_ov = json.loads(overrides_path.read_text(encoding="utf-8"))
        overrides_by_id = raw_ov.get("by_id", {})
        overrides_by_prefix = raw_ov.get("by_prefix", {})

    rows = conn.execute(
        "SELECT id, name, type, effects, costs, prerequisites FROM poderes ORDER BY id"
    ).fetchall()
    existing_ids = {row[0] for row in rows}

    missing_overrides = sorted(set(overrides_by_id.keys()) - existing_ids)
    if missing_overrides:
        raise ValueError(
            f"IDs em hooks_overrides.json não encontrados no banco: {missing_overrides}"
        )

    conversions: list[dict[str, Any]] = []
    root_list_fixes = Counter()
    tier_counts = Counter()
    hook_kind_counts = Counter()
    declarative_list: list[dict[str, Any]] = []
    custom_handler_list: list[dict[str, Any]] = []
    pm_manual_count = 0

    for poder_id, poder_name, ptype, raw_effects, raw_costs, raw_prereqs in rows:
        effects, ef_fixed = ensure_json_list(raw_effects)
        costs, cost_fixed = ensure_json_list(raw_costs)
        prereqs, pr_fixed = ensure_json_list(raw_prereqs)

        if ef_fixed:
            root_list_fixes["effects"] += 1
        if cost_fixed:
            root_list_fixes["costs"] += 1
        if pr_fixed:
            root_list_fixes["prerequisites"] += 1

        normalize_prereq_node(prereqs, poder_id, poder_name, conversions)
        normalize_effect_node(effects)

        # Prioridade 1: Override explícito (por id ou prefixo)
        override_entry = overrides_by_id.get(poder_id)
        source = "auto"
        if override_entry is not None:
            source = "override_id"
        else:
            for prefix, entry in overrides_by_prefix.items():
                if poder_id.startswith(prefix):
                    override_entry = entry
                    source = f"override_prefix:{prefix}"
                    break

        if override_entry is not None:
            hook_tier = override_entry["hook_tier"]
            hooks = override_entry["hooks"]
        else:
            hook_tier, hooks = compile_declarative_hooks_conservatively(
                effects=effects,
                costs=costs,
                prereqs=prereqs,
                valid_skill_ids=valid_skill_ids,
            )

        tier_counts[hook_tier] += 1
        for h in hooks:
            hook_kind_counts[str(h.get("hook", "unknown"))] += 1
            if h.get("hook") == "pm_action_manual":
                pm_manual_count += 1

        if hook_tier == "declarative":
            declarative_list.append(
                {
                    "id": poder_id,
                    "name": poder_name,
                    "type": ptype,
                    "source": source,
                    "hooks": hooks,
                }
            )
        elif hook_tier == "custom_handler":
            custom_handler_list.append(
                {
                    "id": poder_id,
                    "name": poder_name,
                    "type": ptype,
                    "source": source,
                    "hooks": hooks,
                }
            )

        conn.execute(
            """
            UPDATE poderes
            SET effects = ?, costs = ?, prerequisites = ?, hook_tier = ?, hooks = ?
            WHERE id = ?
            """,
            (
                json.dumps(effects, ensure_ascii=False),
                json.dumps(costs, ensure_ascii=False),
                json.dumps(prereqs, ensure_ascii=False),
                hook_tier,
                json.dumps(hooks, ensure_ascii=False),
                poder_id,
            ),
        )

    conn.commit()
    return {
        "total_poderes": len(rows),
        "conversions": conversions,
        "root_list_fixes": root_list_fixes,
        "tier_counts": tier_counts,
        "hook_kind_counts": hook_kind_counts,
        "declarative_list": declarative_list,
        "custom_handler_list": custom_handler_list,
        "pm_manual_count": pm_manual_count,
    }


def verify_database(conn: sqlite3.Connection, books: list[str]) -> tuple[str, list[str]]:
    integrity = conn.execute("PRAGMA integrity_check").fetchone()[0]
    errors: list[str] = []

    if integrity != "ok":
        errors.append(f"PRAGMA integrity_check retornou: {integrity}")

    allowed = set(books)
    for table in list_user_tables(conn):
        columns = get_table_columns(conn, table)
        col_names = [c for c, _ in columns]

        if "livro_id" in col_names:
            found_books = {
                row[0]
                for row in conn.execute(
                    f'SELECT DISTINCT livro_id FROM "{table}"'
                ).fetchall()
            }
            unexpected = found_books - allowed
            if unexpected:
                errors.append(
                    f"Tabela {table} contém livro_id inesperado: {sorted(unexpected)}"
                )

        json_cols = [c for c, ctype in columns if "JSON" in ctype]
        if json_cols:
            id_col = "id" if "id" in col_names else "rowid"
            select_cols = ", ".join(f'"{c}"' for c in [id_col, *json_cols])
            for row in conn.execute(f'SELECT {select_cols} FROM "{table}"'):
                rec_id = row[0]
                for idx, col in enumerate(json_cols, start=1):
                    raw = row[idx]
                    if raw is None or raw == "" or isinstance(raw, (int, float)):
                        continue
                    try:
                        parsed = json.loads(raw)
                    except Exception as exc:
                        errors.append(
                            f"JSON inválido em {table}.{col} (id={rec_id}): {exc}"
                        )
                        continue

                    if table == "poderes" and col in ("effects", "costs", "prerequisites", "hooks"):
                        if not isinstance(parsed, list):
                            errors.append(
                                f"poderes.{col} (id={rec_id}) não é lista JSON!"
                            )

    return integrity, errors


def audit_condicoes(conn: sqlite3.Connection) -> list[dict[str, Any]]:
    rows = conn.execute(
        "SELECT id, name, condition_type, escalates_to, effects FROM condicoes ORDER BY id"
    ).fetchall()
    return [
        {
            "id": cid,
            "name": name,
            "condition_type": ctype,
            "escalates_to": escalates,
            "effects": json.loads(raw_effects) if raw_effects else [],
        }
        for cid, name, ctype, escalates, raw_effects in rows
    ]


def write_audit_report(
    report_path: Path,
    books: list[str],
    source_size: int,
    output_size: int,
    counts: dict[str, tuple[int, int]],
    poderes_info: dict[str, Any],
    condicoes_audit: list[dict[str, Any]],
    integrity: str,
    errors: list[str],
) -> None:
    lines: list[str] = []
    lines.append("# Relatório de Auditoria do Banco — Sábio de Arton (`tormenta20.sqlite3`)")
    lines.append("")
    lines.append("## 1. Resumo Geral")
    lines.append("")
    lines.append(f"- **Livros incluídos (`livro_id`):** `{', '.join(books)}`")
    lines.append(f"- **Tamanho original (todos os livros):** `{format_bytes(source_size)}`")
    lines.append(f"- **Tamanho final após filtro + compilação de Hooks + `VACUUM`:** `{format_bytes(output_size)}`")
    lines.append(f"- **`PRAGMA integrity_check`:** `{integrity}`")
    lines.append(f"- **Erros de validação JSON / `livro_id`:** `{len(errors)}`")
    lines.append(
        f"- **Correções de JSON raiz → Lista em `poderes`:** `{dict(poderes_info['root_list_fixes'])}`"
    )
    lines.append(
        f"- **Pré-requisitos 1ª ed. → JdA convertidos:** `{len(poderes_info['conversions'])}`"
    )
    lines.append("")

    lines.append("## 2. Contagem Completa por Tabela")
    lines.append("")
    lines.append("| Tabela | Original (5 livros) | Final (`t20_eja`) |")
    lines.append("| :--- | ---: | ---: |")
    for table, (before, after) in sorted(counts.items()):
        lines.append(f"| `{table}` | {before} | **{after}** |")
    lines.append("")

    lines.append("## 3. Compilação dos Hooks (Arquitetura em 3 Camadas)")
    lines.append("")
    tc = poderes_info["tier_counts"]
    lines.append("| Camada (`hook_tier`) | Quantidade | Significado |")
    lines.append("| :--- | ---: | :--- |")
    lines.append(
        f"| `declarative` | **{tc.get('declarative', 0)}** | Bônus/toggles 100% automáticos e seguros |"
    )
    lines.append(
        f"| `custom_handler` | **{tc.get('custom_handler', 0)}** | Regras com exceções/subsistemas tratados por handler Dart dedicado |"
    )
    lines.append(
        f"| `manual_only` | **{tc.get('manual_only', 0)}** | Exibidos com descrição + badge Manual ({poderes_info['pm_manual_count']} com botão de gastar PM) |"
    )
    lines.append("")

    lines.append("### Distribuição por Tipo de Hook Canônico")
    lines.append("")
    lines.append("| `hook` | Ocorrências |")
    lines.append("| :--- | ---: |")
    for hkind, qty in poderes_info["hook_kind_counts"].most_common():
        lines.append(f"| `{hkind}` | {qty} |")
    lines.append("")

    lines.append("### Camada 1 — Poderes `declarative` (Revisão Completa)")
    lines.append("")
    lines.append("| `id` | Nome | Origem | Hooks Compilados |")
    lines.append("| :--- | :--- | :--- | :--- |")
    for item in poderes_info["declarative_list"]:
        h_str = json.dumps(item["hooks"], ensure_ascii=False)
        lines.append(f"| `{item['id']}` | {item['name']} | `{item['source']}` | `{h_str}` |")
    lines.append("")

    lines.append("### Camada 2 — Poderes `custom_handler` (Revisão Completa)")
    lines.append("")
    lines.append("| `id` | Nome | Origem | Handler |")
    lines.append("| :--- | :--- | :--- | :--- |")
    for item in poderes_info["custom_handler_list"]:
        h_str = json.dumps(item["hooks"], ensure_ascii=False)
        lines.append(f"| `{item['id']}` | {item['name']} | `{item['source']}` | `{h_str}` |")
    lines.append("")

    lines.append("## 4. Pré-requisitos Normalizados (1ª Edição → Jogo do Ano)")
    lines.append("")
    lines.append(f"Total convertido: **{len(poderes_info['conversions'])}**")
    lines.append("")
    lines.append("| Poder (`id`) | Nome | Atributo | Antes | Depois (JdA) |")
    lines.append("| :--- | :--- | :---: | ---: | ---: |")
    for conv in poderes_info["conversions"]:
        lines.append(
            f"| `{conv['poder_id']}` | {conv['poder_name']} | `{conv['attr']}` | {conv['old_value']} | **{conv['new_value']}** |"
        )
    lines.append("")

    lines.append("## 5. Condições Oficiais (`condicoes` — 35)")
    lines.append("")
    lines.append("| `id` | Nome | Tipo | Escalona para | Efeitos |")
    lines.append("| :--- | :--- | :--- | :--- | :--- |")
    for c in condicoes_audit:
        ef_preview = "; ".join(str(e) for e in c["effects"]) if c["effects"] else "—"
        lines.append(
            f"| `{c['id']}` | {c['name']} | `{c['condition_type'] or '—'}` | `{c['escalates_to'] or '—'}` | {ef_preview} |"
        )
    lines.append("")

    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text("\n".join(lines), encoding="utf-8")


def seed_subsistemas_classe(conn: sqlite3.Connection, seed_path: Path) -> int:
    if not seed_path.exists():
        return 0
    seed = json.loads(seed_path.read_text(encoding="utf-8"))
    conn.execute(
        """
        CREATE TABLE IF NOT EXISTS subsistemas_classe (
            id TEXT PRIMARY KEY,
            livro_id TEXT NOT NULL,
            payload_json TEXT NOT NULL
        )
        """
    )
    conn.execute("DELETE FROM subsistemas_classe")
    for sub_id, payload in seed.items():
        conn.execute(
            "INSERT INTO subsistemas_classe (id, livro_id, payload_json) VALUES (?, 't20_eja', ?)",
            (sub_id, json.dumps(payload, ensure_ascii=False)),
        )
    return len(seed)


SOLO_PV_REF_POR_ND: dict[float, int] = {
    0.25: 14,
    0.5: 25,
    1.0: 35,
    2.0: 70,
    3.0: 105,
    4.0: 140,
    5.0: 200,
    6.0: 240,
    7.0: 280,
    8.0: 320,
    9.0: 360,
    10.0: 400,
    11.0: 440,
    12.0: 480,
    13.0: 520,
    14.0: 560,
    15.0: 600,
    16.0: 640,
    17.0: 680,
    18.0: 720,
    19.0: 760,
    20.0: 1000,
}

AMEACAS_PAPEL_OVERRIDES: dict[str, str] = {
    # Chefes e líderes icônicos de T20 JdA
    "chefe_bandido": "chefe",
    "orc_chefe": "chefe",
    "sargento_mor": "chefe",
    "arauto_de_thwor": "chefe",
    "tirano_do_terceiro": "chefe",
    "dragao_adulto": "chefe",
    "vampiro": "chefe",
    "lagash": "chefe",
    "colosso_supremo": "chefe",
    "dragao_veneravel": "chefe",
    "thuwarokk": "chefe",
    "dragao_rei": "chefe",
    # Especiais (conjuradores, furtivos, enxames, controle/suporte)
    "glop": "especial",
    "enxame_kobold": "especial",
    "aparicao": "especial",
    "capelao_de_guerra": "especial",
    "hobgoblin_mago_de_batalha": "especial",
    "finntroll_feitor": "especial",
    "nagah_mistica": "especial",
    "cultista_de_sszzaas": "especial",
    "necromante": "especial",
    "sombra_de_thwor": "especial",
    "sacerdote_de_aharadak": "especial",
    "goblin_engenhoqueiro": "especial",
    "xama_goblin": "especial",
    # Padrão (combatentes regulares / patrulha / tropas intermediárias)
    "jiboia": "padrao",
    "lobo": "padrao",
    "recruta_purista": "padrao",
    "gnoll_saqueador": "padrao",
    "sargento_da_guarda": "padrao",
    "soldado_purista": "padrao",
    "nagah_guardiao": "padrao",
    "uktril": "padrao",
    "esqueleto_de_elite": "padrao",
    "capitao_baluarte": "padrao",
    "sucuri": "padrao",
    "troll": "padrao",
    "cavaleiro_do_leopardo_sangrento": "padrao",
}


def _inferir_papel_ameaca(
    ameaca_id: str,
    name: str,
    nd: float,
    pv: int,
    pm: int,
    poderes_raw: Any,
) -> str:
    aid = ameaca_id.strip().lower()
    if aid in AMEACAS_PAPEL_OVERRIDES:
        return AMEACAS_PAPEL_OVERRIDES[aid]

    ref_pv = SOLO_PV_REF_POR_ND.get(nd, max(14, int(round(nd * 40))))
    ratio = pv / max(1, ref_pv)
    nome_low = slugify(name)
    poderes = json.loads(poderes_raw) if isinstance(poderes_raw, str) and poderes_raw else []
    desc_poderes = " ".join(
        str(p.get("nome", "")) + " " + str(p.get("descricao", ""))
        for p in poderes
        if isinstance(p, dict)
    ).lower()

    if ratio <= 0.42:
        return "lacaio"
    if (
        (nd >= 12 and ratio >= 1.10)
        or ratio >= 1.30
        or (
            ratio >= 0.85
            and any(k in nome_low for k in ("chefe", "rei", "tirano", "lorde", "avatar", "sumo"))
        )
    ):
        return "chefe"
    if (
        (pm > 0 and ratio < 0.90)
        or "enxame" in nome_low
        or "mago" in nome_low
        or "xama" in nome_low
        or "sacerdote" in nome_low
        or "necromante" in nome_low
        or "lança magias" in desc_poderes
        or "lanca magias" in desc_poderes
    ):
        return "especial"
    if ratio < 0.85:
        return "padrao"
    return "solo"


def populate_ameacas_papel(conn: sqlite3.Connection) -> Counter:
    existing_cols = {col for col, _ in get_table_columns(conn, "ameacas")}
    if "papel" not in existing_cols:
        conn.execute(
            "ALTER TABLE ameacas ADD COLUMN papel TEXT NOT NULL DEFAULT 'padrao'"
        )
    conn.execute("CREATE INDEX IF NOT EXISTS idx_ameacas_papel ON ameacas(papel)")

    rows = conn.execute(
        "SELECT id, name, nd, pv, pm, poderes_especiais FROM ameacas"
    ).fetchall()
    counts: Counter = Counter()
    for aid, name, nd, pv, pm, poderes_raw in rows:
        papel = _inferir_papel_ameaca(
            ameaca_id=str(aid or ""),
            name=str(name or ""),
            nd=float(nd or 1.0),
            pv=int(pv or 10),
            pm=int(pm or 0),
            poderes_raw=poderes_raw,
        )
        counts[papel] += 1
        conn.execute("UPDATE ameacas SET papel = ? WHERE id = ?", (papel, aid))
    conn.commit()
    return counts


def fix_magias_anomalies(conn: sqlite3.Connection) -> int:
    fixed = 0
    # Corrige placeholders remanescentes da base fonte
    has_controlar_agua = conn.execute(
        "SELECT 1 FROM magias WHERE id = 'controlar_agua'"
    ).fetchone()
    row_snake = conn.execute(
        "SELECT id FROM magias WHERE id = 'nome_em_snake_case'"
    ).fetchone()
    if row_snake and not has_controlar_agua:
        conn.execute(
            "UPDATE magias SET id = 'controlar_agua', name = 'Controlar Água' WHERE id = 'nome_em_snake_case'"
        )
        fixed += 1
    cur = conn.execute(
        "UPDATE magias SET name = 'Controlar o Clima' WHERE id = 'controlar_o_clima' AND name LIKE '%Maiúsculas%'"
    )
    fixed += cur.rowcount
    cur = conn.execute(
        "UPDATE magias SET resistence_skill = 'reflexos' WHERE LOWER(resistence_skill) = 'reflaxos'"
    )
    fixed += cur.rowcount
    conn.commit()
    return fixed


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Filtra, normaliza, compila Hooks e audita tormenta20.sqlite3."
    )
    parser.add_argument("--source", type=Path, default=DEFAULT_SOURCE)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument("--report", type=Path, default=DEFAULT_REPORT)
    parser.add_argument("--overrides", type=Path, default=DEFAULT_OVERRIDES)
    parser.add_argument("--books", type=str, default="t20_eja")
    args = parser.parse_args()

    books = [b.strip() for b in args.books.split(",") if b.strip()]
    if not books:
        print("Erro: informe pelo menos um livro em --books.", file=sys.stderr)
        return 1
    if not args.source.exists():
        print(f"Erro: banco fonte não encontrado em {args.source}", file=sys.stderr)
        return 1

    args.output.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = args.output.with_suffix(".sqlite3.tmp")
    if tmp_path.exists():
        tmp_path.unlink()

    source_size = args.source.stat().st_size
    shutil.copy2(args.source, tmp_path)

    conn = sqlite3.connect(tmp_path)
    try:
        counts = filter_by_books(conn, books)
        poderes_info = normalize_and_compile_poderes(conn, args.overrides)
        ameacas_papeis = populate_ameacas_papel(conn)
        magias_fixed = fix_magias_anomalies(conn)
        sub_count = seed_subsistemas_classe(conn, DEFAULT_SUBSISTEMAS)
        if sub_count:
            counts["subsistemas_classe"] = (sub_count, sub_count)
        condicoes_audit = audit_condicoes(conn)
        integrity, errors = verify_database(conn, books)

        conn.commit()
        conn.execute("PRAGMA journal_mode = DELETE")
        conn.execute("VACUUM")
        conn.commit()
    finally:
        conn.close()

    if errors:
        tmp_path.unlink(missing_ok=True)
        print("Falha na validação do banco:", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    os.replace(tmp_path, args.output)
    output_size = args.output.stat().st_size

    write_audit_report(
        report_path=args.report,
        books=books,
        source_size=source_size,
        output_size=output_size,
        counts=counts,
        poderes_info=poderes_info,
        condicoes_audit=condicoes_audit,
        integrity=integrity,
        errors=errors,
    )

    tc = poderes_info["tier_counts"]
    print(f"Banco gerado com sucesso em: {args.output}")
    print(f"Tamanho: {format_bytes(source_size)} -> {format_bytes(output_size)}")
    print(f"Listas JSON corrigidas em poderes: {dict(poderes_info['root_list_fixes'])}")
    print(f"Pré-requisitos 1ª ed. -> JdA: {len(poderes_info['conversions'])}")
    print(
        f"Hooks (780): declarative={tc.get('declarative', 0)}, "
        f"custom_handler={tc.get('custom_handler', 0)}, "
        f"manual_only={tc.get('manual_only', 0)} "
        f"(sendo {poderes_info['pm_manual_count']} com botão gastar PM)"
    )
    print(f"Papéis em ameaças: {dict(ameacas_papeis)}")
    print(f"Correções em magias: {magias_fixed}")
    print(f"Relatório salvo em: {args.report}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
