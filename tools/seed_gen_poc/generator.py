#!/usr/bin/env python3
"""
eevo 「6 积木迷你飞船」Seed 程序化生成器（exp-09 最小概念验证 PoC）

核心对齐铁律：
- D-04 / D-18：单周目单 Seed（禁止中途手改种子），使用确定性 RNG 生成拓扑、落点与任务角色。
- D-23 / D-24：能力/道具/任务随地图变化（同一任务不同周目可互换 MAIN/SIDE），NPC 双轨命名且名如其人。
- D-25 / D-26 / D-40：关键舱室禁坏白名单、太空边界线强制存在、黑铁球落点安全缓冲。
"""

from __future__ import annotations

import argparse
import hashlib
import json
import random
from typing import Any

# 开局自带基础能力（对齐 docs/03-player-abilities.md §3 & §4.3：撞墙三态开局就有）
STARTING_ABILITIES: tuple[str, ...] = (
    "base",
    "iron_ball",
    "orange_bounce",
    "umbrella_glide",
    "bell_chime",
    "dash",
)

# 6 积木固定核心舱室池（跨周目名称与重力带不变）
CORE_MODULES: dict[str, dict[str, Any]] = {
    "jade_greenhouse": {
        "name": "翡翠温室",
        "ring": "outer",
        "gravity_g": 1.00,
        "atmosphere": "pressurized",
        "critical_whitelist": True,
        "role": "出生点 / 气闸安全枢纽",
    },
    "steam_furnace": {
        "name": "蒸汽熔炉",
        "ring": "mid",
        "gravity_g": 0.55,
        "atmosphere": "pressurized",
        "critical_whitelist": False,
        "role": "供热与电力核心",
    },
    "ocean_simulator": {
        "name": "海洋模拟舱",
        "ring": "mid",
        "gravity_g": 0.50,
        "atmosphere": "pressurized",
        "critical_whitelist": False,
        "role": "可选流体生态区",
    },
    "ice_vault": {
        "name": "冰封库房",
        "ring": "inner",
        "gravity_g": 0.25,
        "atmosphere": "switchable_vacuum",
        "critical_whitelist": False,
        "role": "可抽真空低温生态区",
    },
    "control_room": {
        "name": "控制室",
        "ring": "inner",
        "gravity_g": 0.20,
        "atmosphere": "pressurized",
        "critical_whitelist": True,
        "role": "船体拼图重组操作台",
    },
    "core_sanctum": {
        "name": "核心圣堂",
        "ring": "core",
        "gravity_g": 0.00,
        "atmosphere": "pressurized",
        "critical_whitelist": True,
        "role": "终局失重圣堂 / 通关目标",
    },
}

# 各重力环在 9x9 网格（中心 (4, 4)）上的候选槽位，确保不同 Seed 呈现明显不同的空间布局
RING_SLOTS: dict[str, list[tuple[int, int]]] = {
    "core": [(4, 4)],
    "inner": [(4, 3), (5, 4), (4, 5), (3, 4)],
    "mid": [(4, 2), (6, 2), (6, 4), (6, 6), (4, 6), (2, 6), (2, 4), (2, 2)],
    "outer": [(4, 0), (7, 1), (8, 4), (7, 7), (4, 8), (1, 7), (0, 4), (1, 1)],
}

# D-24 居民 NPC 外观-名字严格匹配池（视觉特征词与名字一一对应）
RESIDENT_NPC_POOL: list[dict[str, str]] = [
    {"name": "铜锈灯匠·青耳", "visual_trait": "teal_lantern_ears", "visual_desc": "青铜灯罩双耳 / 铜绿提灯"},
    {"name": "霜瓷织工·银羽", "visual_trait": "silver_feather_scarf", "visual_desc": "银白羽毛披肩 / 冰纹瓷冠"},
    {"name": "深海测绘师·琥珀眸", "visual_trait": "amber_pendulum_eye", "visual_desc": "琥珀色单摆义眼 / 珊瑚罗盘"},
    {"name": "熔炉鼓手·朱砂带", "visual_trait": "vermilion_ribbon_arms", "visual_desc": "朱砂长绸绑臂 / 锻铁小鼓"},
    {"name": "星轨补丁匠·金缮纹", "visual_trait": "kintsugi_gold_seams", "visual_desc": "全身金缮裂纹 / 焊锡背囊"},
    {"name": "风道守门人·风铃冠", "visual_trait": "windchime_brass_crown", "visual_desc": "黄铜风铃头冠 / 导风披风"},
]


def _rng_from_seed(seed: str) -> random.Random:
    """用 SHA-256 把任意字符串种子转成跨平台完全一致的确定性随机数生成器。"""
    digest = hashlib.sha256(seed.encode("utf-8")).digest()
    return random.Random(int.from_bytes(digest, "big"))


def _make_edge(
    src: str,
    dst: str,
    required_capabilities: list[list[str]],
    *,
    edge_type: str = "corridor",
    is_airlock: bool = False,
    is_vacuum_toggle: bool = False,
    is_dual_reversible: bool = True,
    is_outer_space_edge: bool = False,
    has_boundary_line: bool = False,
    iron_ball_landing_safe: bool = True,
    breaks_on_hull_damage: bool = False,
) -> dict[str, Any]:
    """构造带多解标签与安全校验标记的双向通道边。"""
    return {
        "from": src,
        "to": dst,
        "edge_type": edge_type,
        "required_capabilities": required_capabilities,
        "is_airlock": is_airlock,
        "is_vacuum_toggle": is_vacuum_toggle,
        "is_dual_reversible": is_dual_reversible,
        # D-40：只要允许黑铁球/橙墙弹射通行，落点必须留足缓冲台或挡边
        "iron_ball_landing_safe": iron_ball_landing_safe,
        "is_outer_space_edge": is_outer_space_edge,
        # D-26：外太空边界必须有明确约束边界线，防止玩家飞丢
        "has_boundary_line": True if is_outer_space_edge else has_boundary_line,
        "breaks_on_hull_damage": breaks_on_hull_damage,
    }


def derive_ship_name(seed_str: str) -> str:
    """将周目 Seed 映射为 D-50 正式船名与船号：Chime-000 ~ Chime-999（共 1,000 艘）。"""
    cleaned = seed_str.strip()
    if cleaned.lower().startswith("chime-"):
        num_part = cleaned[6:]
        if num_part.isdigit() and 0 <= int(num_part) <= 999:
            return f"Chime-{int(num_part):03d}"
    if cleaned.isdigit() and 0 <= int(cleaned) <= 999:
        return f"Chime-{int(cleaned):03d}"
    digest = hashlib.sha256(cleaned.encode("utf-8")).digest()
    hull_num = int.from_bytes(digest[:4], "big") % 1000
    return f"Chime-{hull_num:03d}"


def generate_ship(seed: str) -> dict[str, Any]:
    """根据单周目 Seed 生成 6 积木迷你飞船数据结构（纯内存可序列化字典）。"""
    seed_str = str(seed)
    ship_name = derive_ship_name(seed_str)
    # D-50：船号即 Seed（如 Chime-053），确保同船号内部布局完全一致
    rng = _rng_from_seed(ship_name)

    # 1. 为 6 个舱室分配对应重力环上的 2D 网格槽位
    slots_by_ring = {ring: list(coords) for ring, coords in RING_SLOTS.items()}
    for coords in slots_by_ring.values():
        rng.shuffle(coords)

    modules: dict[str, dict[str, Any]] = {}
    for mod_id, meta in CORE_MODULES.items():
        x, y = slots_by_ring[meta["ring"]].pop()
        modules[mod_id] = {**meta, "id": mod_id, "slot": [x, y]}

    # 2. 随机排列 3 个非白名单生态舱的推进顺序，驱动不同周目路线与任务主/支互换（D-23）
    biome_order = ["steam_furnace", "ocean_simulator", "ice_vault"]
    rng.shuffle(biome_order)
    m_early_a, m_early_b, m_deep = biome_order

    # 让两个任务在每个 Seed 里随机扮演 MAIN 或 SIDE，并绑定到合理且可达的舱室
    main_quest_id = rng.choice(["quest_boiler_valves", "quest_frozen_archive"])
    side_quest_id = (
        "quest_frozen_archive" if main_quest_id == "quest_boiler_valves" else "quest_boiler_valves"
    )
    quest_meta = {
        "quest_boiler_valves": {"title": "锅炉阀门检修", "preferred_room": "steam_furnace"},
        "quest_frozen_archive": {"title": "冰封档案回收", "preferred_room": "ice_vault"},
    }

    # 为避免“主线任务锁在更深处而钥石也在深处”的死锁，主线任务优先落在前中段或中段枢纽
    main_room = rng.choice([m_early_a, m_early_b])
    side_candidates = [r for r in (m_early_b, m_deep, "ocean_simulator") if r != main_room]
    side_room = rng.choice(side_candidates)

    quests = {
        main_quest_id: {
            "id": main_quest_id,
            "title": quest_meta[main_quest_id]["title"],
            "role": "MAIN",
            "module": main_room,
            "reward": "ship_key",
        },
        side_quest_id: {
            "id": side_quest_id,
            "title": quest_meta[side_quest_id]["title"],
            "role": "SIDE",
            "module": side_room,
            "reward": "kintsugi_charm",
        },
    }

    # 3. 能力与关键道具落点（20% 红围巾、70% 脚踝黄铜环、船钥）
    scarf_room = m_early_a
    rings_room = rng.choice([m_early_b, m_deep])
    key_room = main_room
    items = [
        {"id": "red_scarf", "name": "旧朱砂红围巾", "progression_pct": 20, "module": scarf_room, "grants": ["scarf_hook"]},
        {"id": "brass_ankle_rings", "name": "脚踝黄铜环", "progression_pct": 70, "module": rings_room, "grants": ["mag_walk", "vacuum_rail_chime"]},
        {"id": "ship_key", "name": "核心气闸船钥", "progression_pct": 85, "module": key_room, "grants": ["key_airlock"]},
    ]

    # 4. 构造多解连通图（含气压通道、双面可逆气闸、外太空边界线 EVA、以及破损后仍保底连通的冗余环路）
    edges: list[dict[str, Any]] = [
        _make_edge(
            "jade_greenhouse",
            m_early_a,
            [["iron_ball", "orange_bounce"], ["scarf_hook"], ["base"]],
            edge_type="airlock",
            is_airlock=True,
        ),
        _make_edge(
            "jade_greenhouse",
            m_early_b,
            [["iron_ball", "orange_bounce"], ["scarf_hook"], ["mag_walk"]],
            edge_type="airlock",
            is_airlock=True,
        ),
        _make_edge(
            m_early_a,
            m_deep,
            [["scarf_hook"], ["iron_ball", "orange_bounce"], ["mag_walk"]],
            edge_type="vacuum_toggle",
            is_airlock=True,
            is_vacuum_toggle=True,
        ),
        _make_edge(
            m_early_b,
            m_deep,
            [["scarf_hook"], ["mag_walk"], ["dash", "iron_ball"]],
            edge_type="outer_space_eva",
            is_outer_space_edge=True,
            has_boundary_line=True,
        ),
        _make_edge(
            m_early_a,
            "control_room",
            [["scarf_hook", "bell_chime"], ["mag_walk"], ["vacuum_rail_chime"]],
            edge_type="vacuum_toggle",
            is_vacuum_toggle=True,
        ),
        _make_edge(
            m_deep,
            "control_room",
            [["scarf_hook"], ["mag_walk"], ["pressurized", "umbrella_glide"]],
            edge_type="airlock",
            is_airlock=True,
        ),
        _make_edge(
            "control_room",
            "core_sanctum",
            [["key_airlock", "mag_walk"], ["key_airlock", "scarf_hook"]],
            edge_type="airlock",
            is_airlock=True,
        ),
        # 中段船壳破损时会断裂的玻璃脆桥（验证 D-05：即便此捷径损毁，全部舱室与支线依然可达）
        _make_edge(
            m_early_b,
            "control_room",
            [["pressurized", "umbrella_glide"], ["scarf_hook"]],
            edge_type="fragile_skybridge",
            breaks_on_hull_damage=True,
        ),
    ]
    if rng.random() < 0.65:
        edges.append(
            _make_edge(
                "jade_greenhouse",
                "ice_vault",
                [["scarf_hook"], ["mag_walk"]],
                edge_type="outer_space_eva",
                is_outer_space_edge=True,
                has_boundary_line=True,
            )
        )

    # 5. D-25 剧情中段 Seed 决定船体损坏：仅从非白名单舱室里挑 1~2 个
    damageable = [mid for mid, m in modules.items() if not m["critical_whitelist"]]
    damaged_modules = sorted(rng.sample(damageable, rng.choice([1, 2])))

    # 6. D-24 双轨 NPC 命名：固定系统管理员 + 2 位名如其人的随机居民
    resident_choices = rng.sample(RESIDENT_NPC_POOL, 2)
    resident_rooms = rng.sample(["steam_furnace", "ocean_simulator", "ice_vault", "control_room"], 2)
    npcs = [
        {
            "id": "npc_admin_zero",
            "name": "司钟员·零",
            "track": "fixed_admin",
            "role": "系统管理员 / 锚点引导",
            "module": "jade_greenhouse",
            "visual_trait": "fixed_porcelain_bell_steward",
            "visual_desc": "纯白高钟罩常驻管理者",
        }
    ]
    for idx, (npc_tpl, room_id) in enumerate(zip(resident_choices, resident_rooms), start=1):
        npcs.append(
            {
                "id": f"npc_resident_{idx}",
                "track": "procedural_resident",
                "name": npc_tpl["name"],
                "role": "舱室常驻技师",
                "module": room_id,
                "visual_trait": npc_tpl["visual_trait"],
                "visual_desc": npc_tpl["visual_desc"],
            }
        )

    return {
        "ship_name": ship_name,
        "seed": seed_str,
        "allow_mid_run_seed_mutation": False,
        "spawn_module": "jade_greenhouse",
        "goal_module": "core_sanctum",
        "starting_abilities": list(STARTING_ABILITIES),
        "modules": modules,
        "edges": edges,
        "items": items,
        "quests": quests,
        "damaged_modules": damaged_modules,
        "npcs": npcs,
    }


def format_ship_summary(ship: dict[str, Any]) -> str:
    """将飞船拓扑、重力环 ASCII 图、道具/任务/损毁/NPC 格式化为大白话中文报告。"""
    grid = [["  ·  " for _ in range(9)] for _ in range(9)]
    short_tag = {
        "jade_greenhouse": "[翠]",
        "steam_furnace": "[炉]",
        "ocean_simulator": "[海]",
        "ice_vault": "[冰]",
        "control_room": "[控]",
        "core_sanctum": "[核]",
    }
    damaged = set(ship["damaged_modules"])
    for mid, m in ship["modules"].items():
        x, y = m["slot"]
        tag = short_tag[mid] + ("!" if mid in damaged else " ")
        grid[y][x] = f" {tag}"

    lines = [
        f"=== eevo 6 积木迷你飞船生成报告 ({ship['ship_name']} | 输入 Seed: {ship['seed']}) ===",
        f"船号即 Seed (Chime-000~Chime-999): {ship['ship_name']} | 单周目锁死种子: {'是' if not ship['allow_mid_run_seed_mutation'] else '否'} | 出生点: 翡翠温室 | 终点: 核心圣堂",
        "",
        "【9x9 径向重力环 ASCII 示意图】([翠]温室 [炉]熔炉 [海]海洋 [冰]冰库 [控]控制 [核]圣堂；后缀 ! 表示中段破损)",
    ]
    for y, row in enumerate(grid):
        lines.append(f"  y={y} | " + "".join(row))

    lines.append("\n【6 大舱室与重力分区】")
    for mid, m in ship["modules"].items():
        dmg_flag = " [中段破损→转真空]" if mid in damaged else ""
        wl_flag = " [白名单禁坏]" if m["critical_whitelist"] else ""
        lines.append(
            f"  - {m['name']}({mid}) | {m['ring']} {m['gravity_g']:.2f}g | 槽位={m['slot']} | {m['atmosphere']}{wl_flag}{dmg_flag}"
        )

    lines.append("\n【通道与多解门禁】")
    for e in ship["edges"]:
        clauses = " OR ".join("+".join(c) for c in e["required_capabilities"])
        tags = [e["edge_type"]]
        if e["is_airlock"] or e["is_vacuum_toggle"]:
            tags.append(f"双面可逆={e['is_dual_reversible']}")
        if e["is_outer_space_edge"]:
            tags.append(f"太空边界线={e['has_boundary_line']}")
        if e["breaks_on_hull_damage"]:
            tags.append("破船时断裂")
        lines.append(f"  - {e['from']} <-> {e['to']} | 解法: ({clauses}) | {', '.join(tags)}")

    lines.append("\n【动态道具与能力落点 (D-23)】")
    for it in ship["items"]:
        lines.append(f"  - {it['name']}({it['id']}, ~{it['progression_pct']}%) -> 放在 {it['module']} (解锁 {', '.join(it['grants'])})")

    lines.append("\n【主线 / 支线动态互换任务 (D-23)】")
    for q in ship["quests"].values():
        lines.append(f"  - [{q['role']}] {q['title']}({q['id']}) -> 位于 {q['module']} | 奖励: {q['reward']}")

    lines.append(f"\n【中段剧情破损舱室 (D-25)】: {', '.join(ship['damaged_modules'])}")
    lines.append("\n【双轨 NPC 名录 (D-24)】")
    for n in ship["npcs"]:
        lines.append(f"  - [{n['track']}] {n['name']} @ {n['module']} | 外观={n['visual_trait']} ({n['visual_desc']})")

    return "\n".join(lines)


def main() -> None:
    parser = argparse.ArgumentParser(description="eevo 6 积木迷你飞船 Seed 生成器 PoC")
    parser.add_argument("--seed", default="eevo-demo-1", help="周目随机种子字符串")
    parser.add_argument("--json", action="store_true", help="以 JSON 格式输出完整生成数据")
    args = parser.parse_args()

    ship = generate_ship(args.seed)
    if args.json:
        print(json.dumps(ship, ensure_ascii=False, indent=2))
    else:
        print(format_ship_summary(ship))


if __name__ == "__main__":
    main()
