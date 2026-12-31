#!/usr/bin/env python3
"""
eevo 「6 积木迷你飞船」防软锁与设计铁律自动校验器（Validator PoC）

对应校验红线：
1. 图连通性 & 渐进式能力推进可达（防鸡生蛋死锁）
2. D-05 零错失：模拟中段破船（损毁捷径失效 + 破损舱室转真空）后，全 6 舱室与主/支线依然 100% 可达
3. 禁出现已删除旧标签（lantern_hang / glue_gel）
4. D-13 双面可逆气闸与抽真空开关（is_dual_reversible == True）
5. D-25 关键舱室禁坏白名单（翡翠温室 / 控制室 / 核心圣堂绝不可损坏）
6. D-26 太空外围通道必须有边界线（has_boundary_line == True）
7. D-40 黑铁球 / 橙墙落点安全规则（iron_ball_landing_safe == True）
8. D-24 NPC 双轨命名 + 反攻略多样性辅助检测
"""

from __future__ import annotations

from collections import deque
from typing import Any

from generator import RESIDENT_NPC_POOL

# 必须列入禁坏白名单的核心舱室
CRITICAL_WHITELIST_IDS: frozenset[str] = frozenset(
    {"jade_greenhouse", "control_room", "core_sanctum"}
)

# 已在 v2.0 / D-20 / D-25 中废除的旧机制标签（严禁重新混入 Seed 生成数据）
BANNED_LEGACY_TAGS: frozenset[str] = frozenset({"lantern_hang", "glue_gel"})

# 合法居民 NPC 名字与外观特征的对照表（D-24 名如其人）
VALID_NPC_TRAIT_BY_NAME: dict[str, str] = {
    item["name"]: item["visual_trait"] for item in RESIDENT_NPC_POOL
}


def _clause_satisfied(
    clause: list[str],
    abilities: set[str],
    u_damaged: bool,
    v_damaged: bool,
) -> bool:
    """判断单条 AND 能力条件是否满足；若舱室已破损漏气，依赖气压/风力的条件会失效。"""
    for tag in clause:
        if tag in ("pressurized", "wind"):
            if u_damaged or v_damaged:
                return False
            continue
        if tag not in abilities:
            return False
    return True


def _edge_passable(
    edge: dict[str, Any],
    abilities: set[str],
    damaged_set: set[str],
    simulate_hull_damage: bool,
) -> bool:
    """判断在当前能力与船体状态下，通道是否可通行。"""
    if simulate_hull_damage and edge.get("breaks_on_hull_damage", False):
        return False

    u, v = edge["from"], edge["to"]
    u_dmg = simulate_hull_damage and (u in damaged_set)
    v_dmg = simulate_hull_damage and (v in damaged_set)

    clauses = edge.get("required_capabilities", [])
    if not clauses:
        return True
    return any(_clause_satisfied(c, abilities, u_dmg, v_dmg) for c in clauses)


def _run_progressive_bfs(
    ship: dict[str, Any],
    simulate_hull_damage: bool,
) -> tuple[set[str], set[str], set[str]]:
    """
    模拟真实玩家从出生点出发，边探索边捡能力道具直至不动点。
    返回：(可达舱室集合, 最终获得能力集合, 可达任务 ID 集合)
    """
    spawn = ship["spawn_module"]
    modules = ship["modules"]
    if spawn not in modules:
        return set(), set(), set()

    damaged_set = set(ship.get("damaged_modules", []))
    abilities = set(ship.get("starting_abilities", []))
    items_by_mod: dict[str, list[dict[str, Any]]] = {}
    for item in ship.get("items", []):
        items_by_mod.setdefault(item["module"], []).append(item)

    # 构建邻接表（所有边按双向连通处理）
    adj: dict[str, list[tuple[str, dict[str, Any]]]] = {mid: [] for mid in modules}
    for edge in ship.get("edges", []):
        u, v = edge["from"], edge["to"]
        if u in adj and v in adj:
            adj[u].append((v, edge))
            adj[v].append((u, edge))

    # 反复 BFS：每当新捡到能力道具，就继续解锁原本过不去的路径
    visited: set[str] = set()
    changed = True
    while changed:
        changed = False
        visited = {spawn}
        queue = deque([spawn])
        while queue:
            cur = queue.popleft()
            for it in items_by_mod.get(cur, []):
                for g in it.get("grants", []):
                    if g not in abilities:
                        abilities.add(g)
                        changed = True
            for nxt, edge in adj[cur]:
                if nxt not in visited and _edge_passable(
                    edge, abilities, damaged_set, simulate_hull_damage
                ):
                    visited.add(nxt)
                    queue.append(nxt)

    reachable_quests = {
        qid
        for qid, q in ship.get("quests", {}).items()
        if q.get("module") in visited
    }
    return visited, abilities, reachable_quests


def validate_ship(ship: dict[str, Any]) -> tuple[bool, list[str], dict[str, Any]]:
    """
    对生成的飞船数据执行全套防软锁与设计铁律体检。
    返回: (is_valid, errors, report)
    """
    errors: list[str] = []
    modules = ship.get("modules", {})
    edges = ship.get("edges", [])
    damaged = ship.get("damaged_modules", [])
    quests = ship.get("quests", {})

    # 0. 单周目锁死种子检查（D-18）
    if ship.get("allow_mid_run_seed_mutation") is not False:
        errors.append("D-18 违规：禁止周目中途篡改 Seed（allow_mid_run_seed_mutation 必须为 False）")
    if not ship.get("seed"):
        errors.append("D-04 违规：缺少有效的周目 Seed 标识")

    # 1. D-25 关键舱室禁坏白名单检查
    for mid in CRITICAL_WHITELIST_IDS:
        if mid not in modules:
            errors.append(f"缺少核心白名单舱室: {mid}")
        elif not modules[mid].get("critical_whitelist", False):
            errors.append(f"D-25 违规：核心舱室 {mid} 必须标记 critical_whitelist=True")
    for dmg_id in damaged:
        if dmg_id not in modules:
            errors.append(f"D-25 违规：损坏列表包含不存在的舱室 {dmg_id}")
        elif dmg_id in CRITICAL_WHITELIST_IDS or modules[dmg_id].get("critical_whitelist"):
            errors.append(f"D-25 违规：白名单舱室 {dmg_id} 绝对不允许发生中段损坏")
    if not (1 <= len(damaged) <= 2):
        errors.append(f"D-25 违规：中段破损舱室数量应为 1~2 个，当前为 {len(damaged)}")

    # 2. 逐边检查：禁止旧标签、双面可逆气闸、D-26 外太空边界线、D-40 黑铁球安全规则
    for idx, edge in enumerate(edges):
        label = f"边[{idx}] {edge.get('from')} <-> {edge.get('to')}"
        clauses = edge.get("required_capabilities", [])
        flat_tags = {tag for clause in clauses for tag in clause}

        bad_tags = flat_tags & BANNED_LEGACY_TAGS
        if bad_tags:
            errors.append(f"禁用旧标签违规 ({label}): 发现已废除标签 {sorted(bad_tags)}")

        if (
            edge.get("is_airlock")
            or edge.get("is_vacuum_toggle")
            or edge.get("edge_type") in ("airlock", "vacuum_toggle")
        ) and edge.get("is_dual_reversible") is not True:
            errors.append(f"D-05/D-13 违规 ({label}): 气闸或抽真空通道必须 is_dual_reversible=True")

        if edge.get("is_outer_space_edge") and edge.get("has_boundary_line") is not True:
            errors.append(f"D-26 违规 ({label}): 外太空通道必须设置边界线 has_boundary_line=True")

        if ("iron_ball" in flat_tags or "orange_bounce" in flat_tags) and edge.get(
            "iron_ball_landing_safe"
        ) is not True:
            errors.append(f"D-40 违规 ({label}): 允许黑铁球/橙墙弹射的路线必须满足 iron_ball_landing_safe=True")

    # 检查道具与初始能力是否误混入旧标签
    for it in ship.get("items", []):
        bad_item_tags = set(it.get("grants", [])) & BANNED_LEGACY_TAGS
        if bad_item_tags:
            errors.append(f"禁用旧标签违规 (道具 {it.get('id')}): {sorted(bad_item_tags)}")
    bad_start_tags = set(ship.get("starting_abilities", [])) & BANNED_LEGACY_TAGS
    if bad_start_tags:
        errors.append(f"禁用旧标签违规 (初始能力): {sorted(bad_start_tags)}")

    # 3. D-24 双轨 NPC 命名一致性检查
    npcs = ship.get("npcs", [])
    admins = [n for n in npcs if n.get("track") == "fixed_admin"]
    residents = [n for n in npcs if n.get("track") == "procedural_resident"]
    if not any(n.get("name") == "司钟员·零" for n in admins):
        errors.append("D-24 违规：缺少固定系统管理员 NPC「司钟员·零」")
    if len(residents) < 2:
        errors.append(f"D-24 违规：随机居民 NPC 数量不足 2 名（当前 {len(residents)}）")
    for res in residents:
        expected_trait = VALID_NPC_TRAIT_BY_NAME.get(res.get("name", ""))
        if expected_trait != res.get("visual_trait"):
            errors.append(
                f"D-24 违规：居民 NPC「{res.get('name')}」与外观特征 {res.get('visual_trait')} 不匹配"
            )

    # 4. 渐进式图连通性 + D-05 中段破船零错失模拟
    all_module_ids = set(modules.keys())
    all_quest_ids = set(quests.keys())

    pre_visited, pre_caps, pre_quests = _run_progressive_bfs(ship, simulate_hull_damage=False)
    if pre_visited != all_module_ids:
        errors.append(f"主图连通失败：无法到达舱室 {sorted(all_module_ids - pre_visited)}")
    if pre_quests != all_quest_ids:
        errors.append(f"主图任务不可达：{sorted(all_quest_ids - pre_quests)}")

    post_visited, post_caps, post_quests = _run_progressive_bfs(ship, simulate_hull_damage=True)
    if post_visited != all_module_ids:
        errors.append(f"D-05 零错失违规：中段破船后无法到达舱室 {sorted(all_module_ids - post_visited)}")
    if post_quests != all_quest_ids:
        errors.append(f"D-05 零错失违规：中段破船后主/支线任务失联 {sorted(all_quest_ids - post_quests)}")

    report = {
        "seed": ship.get("seed"),
        "module_count": len(all_module_ids),
        "edge_count": len(edges),
        "pre_damage_reachable": sorted(pre_visited),
        "post_damage_reachable": sorted(post_visited),
        "post_damage_quests": sorted(post_quests),
        "final_abilities": sorted(post_caps),
        "damaged_modules": list(damaged),
    }
    return (len(errors) == 0, errors, report)


def check_seed_diversity(ships: list[dict[str, Any]]) -> tuple[bool, dict[str, Any]]:
    """D-04 反攻略多样性检测：统计多局 Seed 在布局、破损、任务主支线与 NPC 上的变化量。"""
    layouts = {
        tuple((mid, tuple(m["slot"])) for mid, m in sorted(s["modules"].items()))
        for s in ships
    }
    damage_sets = {tuple(sorted(s["damaged_modules"])) for s in ships}
    quest_roles = {
        tuple((qid, q["role"]) for qid, q in sorted(s["quests"].items()))
        for s in ships
    }
    npc_names = {
        tuple(sorted(n["name"] for n in s["npcs"] if n["track"] == "procedural_resident"))
        for s in ships
    }

    summary = {
        "sample_size": len(ships),
        "distinct_layouts": len(layouts),
        "distinct_damage_sets": len(damage_sets),
        "distinct_quest_swaps": len(quest_roles),
        "distinct_npc_sets": len(npc_names),
    }
    ok = (
        len(layouts) >= 2
        and len(damage_sets) >= 2
        and len(quest_roles) >= 2
        and len(npc_names) >= 2
    )
    return ok, summary
