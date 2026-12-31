#!/usr/bin/env python3
"""
eevo 「6 积木迷你飞船」Seed 生成器与校验器自动化测试（仅使用 Python 标准库 unittest）
"""

from __future__ import annotations

import copy
import json
import sys
import unittest
from pathlib import Path

# 确保从仓库任意目录运行本测试脚本都能直接导入同级模块
sys.path.insert(0, str(Path(__file__).resolve().parent))

from generator import generate_ship
from validator import check_seed_diversity, validate_ship


class TestSeedGeneratorPoC(unittest.TestCase):
    def test_fuzz_200_seeds_all_valid(self) -> None:
        """200 个不同 Seed 压测：必须 100% 通过零软锁与全部设计铁律校验。"""
        for i in range(200):
            seed = f"eevo-fuzz-{i:03d}"
            ship = generate_ship(seed)
            is_valid, errors, report = validate_ship(ship)
            self.assertTrue(
                is_valid,
                f"Seed {seed} 校验失败: {errors} | report={report}",
            )

    def test_determinism_same_seed_identical_json(self) -> None:
        """确定性校验：同一个 Seed 重复生成必须产出逐字节一致的 JSON。"""
        ship_a = generate_ship("eevo-determinism-42")
        ship_b = generate_ship("eevo-determinism-42")
        json_a = json.dumps(ship_a, ensure_ascii=False, sort_keys=True)
        json_b = json.dumps(ship_b, ensure_ascii=False, sort_keys=True)
        self.assertEqual(json_a, json_b)
        self.assertFalse(ship_a["allow_mid_run_seed_mutation"])

    def test_diversity_across_50_seeds(self) -> None:
        """反攻略多样性校验（D-04 / D-23 / D-24 / D-25）：50 个 Seed 必须在布局、破损、任务角色、NPC 上充分变化。"""
        ships = [generate_ship(f"eevo-div-{i}") for i in range(50)]
        ok, summary = check_seed_diversity(ships)
        self.assertTrue(ok, f"多样性不足: {summary}")
        self.assertGreaterEqual(summary["distinct_damage_sets"], 2)
        self.assertGreaterEqual(summary["distinct_quest_swaps"], 2)
        self.assertGreaterEqual(summary["distinct_npc_sets"], 2)
        self.assertGreaterEqual(summary["distinct_layouts"], 2)

    def test_negative_cut_side_branch_caught(self) -> None:
        """反向测试 1：切断任意非出生点分支（如 core_sanctum 或支线舱室），校验器必须拦截。"""
        ship = copy.deepcopy(generate_ship("eevo-demo-1"))
        side_mod = next(
            q["module"] for q in ship["quests"].values() if q["role"] == "SIDE"
        )
        ship["edges"] = [
            e for e in ship["edges"] if e["from"] != side_mod and e["to"] != side_mod
        ]
        is_valid, errors, _ = validate_ship(ship)
        self.assertFalse(is_valid)
        self.assertTrue(any("连通失败" in err or "D-05" in err for err in errors), errors)

    def test_negative_post_damage_missable_caught(self) -> None:
        """反向测试 1b：平常可通，但中段破船后支线断连（模拟 D-05 隐蔽软锁），校验器必须拦截。"""
        ship = copy.deepcopy(generate_ship("eevo-demo-1"))
        target_mod = "core_sanctum"
        for e in ship["edges"]:
            if e["from"] == target_mod or e["to"] == target_mod:
                e["breaks_on_hull_damage"] = True
        is_valid, errors, _ = validate_ship(ship)
        self.assertFalse(is_valid)
        self.assertTrue(any("D-05" in err for err in errors), errors)

    def test_negative_damage_whitelisted_module_caught(self) -> None:
        """反向测试 2（D-25）：把控制室或翡翠温室加入中段破损列表，校验器必须拦截。"""
        for wl_mod in ("jade_greenhouse", "control_room", "core_sanctum"):
            ship = copy.deepcopy(generate_ship("eevo-demo-1"))
            ship["damaged_modules"] = [wl_mod]
            is_valid, errors, _ = validate_ship(ship)
            self.assertFalse(is_valid)
            self.assertTrue(any("D-25" in err for err in errors), errors)

    def test_negative_inject_banned_legacy_tags_caught(self) -> None:
        """反向测试 3：注入已删除旧标签 lantern_hang 或 glue_gel，校验器必须拦截。"""
        for legacy_tag in ("lantern_hang", "glue_gel"):
            ship = copy.deepcopy(generate_ship("eevo-demo-1"))
            ship["edges"][0]["required_capabilities"].append([legacy_tag])
            is_valid, errors, _ = validate_ship(ship)
            self.assertFalse(is_valid)
            self.assertTrue(any(legacy_tag in err for err in errors), errors)

    def test_negative_irreversible_airlock_caught(self) -> None:
        """反向测试 4：将气闸/抽真空通道设为单向不可逆 is_dual_reversible=False，校验器必须拦截。"""
        ship = copy.deepcopy(generate_ship("eevo-demo-1"))
        airlock_edge = next(
            e for e in ship["edges"] if e["is_airlock"] or e["is_vacuum_toggle"]
        )
        airlock_edge["is_dual_reversible"] = False
        is_valid, errors, _ = validate_ship(ship)
        self.assertFalse(is_valid)
        self.assertTrue(any("is_dual_reversible" in err for err in errors), errors)

    def test_negative_missing_outer_space_boundary_line_caught(self) -> None:
        """反向测试 5（D-26）：外太空边缺少边界线 has_boundary_line=False，校验器必须拦截。"""
        ship = copy.deepcopy(generate_ship("eevo-demo-1"))
        eva_edge = next(e for e in ship["edges"] if e["is_outer_space_edge"])
        eva_edge["has_boundary_line"] = False
        is_valid, errors, _ = validate_ship(ship)
        self.assertFalse(is_valid)
        self.assertTrue(any("D-26" in err for err in errors), errors)

    def test_negative_unsafe_iron_ball_landing_caught(self) -> None:
        """反向测试 6（D-40）：允许黑铁球/橙墙弹射的边缺少落点缓冲保护，校验器必须拦截。"""
        ship = copy.deepcopy(generate_ship("eevo-demo-1"))
        ball_edge = next(
            e
            for e in ship["edges"]
            if any("iron_ball" in c or "orange_bounce" in c for c in e["required_capabilities"])
        )
        ball_edge["iron_ball_landing_safe"] = False
        is_valid, errors, _ = validate_ship(ship)
        self.assertFalse(is_valid)
        self.assertTrue(any("D-40" in err for err in errors), errors)


if __name__ == "__main__":
    unittest.main()
