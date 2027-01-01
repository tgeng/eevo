extends SceneTree

## C-06 / W-1 合体版实时扫雷 Boss「测绘铜蟹」Headless 冒烟测试
## 运行方式：
## /opt/homebrew/bin/godot --headless --path /Users/tgeng/dev/eevo/.worktrees/wt-minesweeper/game --script res://tests/smoke_test_boss_minesweeper.gd

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("MINESWEEPER SMOKE FAIL: " + msg)


func _init() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	var packed := load("res://scenes/proto_boss_minesweeper.tscn") as PackedScene
	_assert(packed != null, "proto_boss_minesweeper.tscn failed to load")
	if packed == null:
		quit(1)
		return

	var scene := packed.instantiate()
	root.add_child(scene)

	for _i in range(4):
		await physics_frame

	var player := scene.get_node_or_null("EevoPlayer") as EevoPlayer
	var boss := scene.get_node_or_null("BossMinesweeper") as BossMinesweeper
	var audio := scene.get_node_or_null("AudioChime") as AudioChime
	var cam := scene.get_node_or_null("Camera3D") as Camera3D
	var esc_door := scene.get_node_or_null("Triggers/EscapeDoorTrigger") as Area3D
	var guardrail := scene.get_node_or_null("Geometry/EscapeGuardrail") as WallSurface

	_assert(player != null and boss != null and audio != null and cam != null, "Core player/boss/audio/camera missing")
	var boss_node: Node = boss
	_assert(not (boss_node is TestEnemy), "BossMinesweeper must NOT extend TestEnemy")
	_assert(cam.position.is_equal_approx(Vector3(0.0, 7.6, 23.5)), "Camera must be fixed at (0, 7.6, 23.5)")
	_assert(is_equal_approx(cam.fov, 42.0), "Camera fov must be 42.0")

	# 1. SOLID(0) 边界墙（1.5m 厚，内净 28.0×16.0m），严禁 BRITTLE(1) 与尖刺！
	var wl := scene.get_node_or_null("Geometry/WallLeft") as WallSurface
	var wr := scene.get_node_or_null("Geometry/WallRight") as WallSurface
	var fl := scene.get_node_or_null("Geometry/Floor") as WallSurface
	var cl := scene.get_node_or_null("Geometry/Ceiling") as WallSurface
	_assert(wl != null and wr != null and fl != null and cl != null, "Outer boundary walls missing")
	for wall_item in [wl, wr, fl, cl]:
		_assert(wall_item.surface_kind == WallSurface.SurfaceKind.SOLID, "%s must be SOLID(0)" % wall_item.name)
	_assert(is_equal_approx(wl.block_size.x, 1.5) and is_equal_approx(wr.block_size.x, 1.5), "Side walls must be 1.5m thick")
	_assert(is_equal_approx(fl.block_size.y, 1.5) and is_equal_approx(cl.block_size.y, 1.5), "Floor/Ceiling must be 1.5m thick")
	var inner_w: float = (wr.position.x - wr.block_size.x * 0.5) - (wl.position.x + wl.block_size.x * 0.5)
	var inner_h: float = (cl.position.y - cl.block_size.y * 0.5) - (fl.position.y + fl.block_size.y * 0.5)
	_assert(absf(inner_w - 28.0) < 0.05 and absf(inner_h - 16.0) < 0.05, "Inner arena must be 28.0x16.0m (got %.2fx%.2f)" % [inner_w, inner_h])

	for n in scene.find_children("*", "WallSurface", true, false):
		var ws := n as WallSurface
		_assert(ws.surface_kind != WallSurface.SurfaceKind.BRITTLE, "No BRITTLE(1) wall allowed: %s" % ws.name)
	_assert(get_nodes_in_group(&"spike_hazards").is_empty(), "No spike hazards allowed in Minesweeper hall")

	# 2. D-72 高位带护栏退门检查
	_assert(esc_door != null and guardrail != null, "D-72 EscapeDoorTrigger / EscapeGuardrail missing")
	_assert(esc_door.position.distance_to(Vector3(-12.8, 13.8, 0.0)) < 0.25, "EscapeDoorTrigger must sit near (-12.8, 13.8)")
	_assert(guardrail.surface_kind == WallSurface.SurfaceKind.SOLID and guardrail.block_size.y >= 0.7, "EscapeGuardrail must be solid curb barrier")

	# 3. 10×6 棋盘、首砸安全、真实 BFS 连锁掀开 >= 2 格 & 100% 准确邻居数字校验
	_assert(scene.tiles.size() == 60, "Board must have 10x6 = 60 tiles (got %d)" % scene.tiles.size())
	_assert(boss.hp == 76 and boss.max_hp == 76 and boss.phase == 1, "Boss must start at 76/76 P1")

	var first_res: Dictionary = scene.call("dig_tile", 4, 2, true)
	var first_tile: Dictionary = scene.call("get_tile_data", 4, 2)
	_assert(String(first_res.get("action", "")) == "revealed", "First dig must safely reveal")
	_assert(not bool(first_tile["has_mine"]) and int(first_tile["adj_mines"]) == 0, "First dig tile must be 0 with no mine")
	_assert(int(first_res.get("flipped", 0)) >= 2, "First dig BFS must cascade reveal >= 2 tiles (got %d)" % int(first_res.get("flipped", 0)))
	_assert(int(scene.call("get_remaining_active_mines")) == 12, "Board must have exact 12 mines placed")
	_assert(boss.hp < 76, "BFS cascade must deal small bonus wave damage to Boss (hp=%d)" % boss.hp)

	# 暴力交叉验证全部 60 格邻居数字计算 100% 准确
	var total_mines_found: int = 0
	var adj_mismatch: int = 0
	for cy in range(6):
		for cx in range(10):
			var td: Dictionary = scene.call("get_tile_data", cx, cy)
			if bool(td["has_mine"]):
				total_mines_found += 1
			var expected_adj: int = 0
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					if dx == 0 and dy == 0:
						continue
					var nx: int = cx + dx
					var ny: int = cy + dy
					if nx >= 0 and nx < 10 and ny >= 0 and ny < 6:
						var ntd: Dictionary = scene.call("get_tile_data", nx, ny)
						if bool(ntd["has_mine"]):
							expected_adj += 1
			if int(td["adj_mines"]) != expected_adj:
				adj_mismatch += 1
	_assert(total_mines_found == 12, "Exact mine count must be 12 (got %d)" % total_mines_found)
	_assert(adj_mismatch == 0, "All 60 tiles must have 100%% accurate neighbor counts (mismatches=%d)" % adj_mismatch)

	# 4. Y 插/拔红旗 + 友军安全雷保护
	scene.call("full_retry_reset")
	await physics_frame
	scene.call("place_mines_safe", 0, 0, 42)
	var mine_cell := _find_first_mine(scene)
	_assert(mine_cell.x >= 0, "Must find a placed mine for flag test")
	var flagged_ok: bool = bool(scene.call("toggle_flag_tile", mine_cell.x, mine_cell.y))
	var mtd: Dictionary = scene.call("get_tile_data", mine_cell.x, mine_cell.y)
	_assert(flagged_ok and int(mtd["state"]) == 2, "toggle_flag_tile must flag tile as FLAGGED(2)")
	var dig_flagged: Dictionary = scene.call("dig_tile", mine_cell.x, mine_cell.y, true)
	_assert(String(dig_flagged.get("action", "")) == "blocked_by_flag", "Digging a FLAGGED mine must be safely blocked")
	scene.call("toggle_flag_tile", mine_cell.x, mine_cell.y)
	mtd = scene.call("get_tile_data", mine_cell.x, mine_cell.y)
	_assert(int(mtd["state"]) == 0, "Second Y toggle must unflag back to COVERED(0)")

	# 5. Y 真空声呐骨传导透亮周围 1 格暗雷 1.2s
	scene.vacuum_active = true
	var mine_wp: Vector3 = scene.call("grid_to_world", mine_cell.x, mine_cell.y)
	var lit: int = int(scene.call("emit_sonar_wave", mine_wp))
	mtd = scene.call("get_tile_data", mine_cell.x, mine_cell.y)
	_assert(lit >= 1 and absf(float(mtd["sonar_timer"]) - 1.20) < 0.05, "Vacuum sonar must illuminate hidden mines within 1 tile for 1.2s (lit=%d timer=%.2f)" % [lit, float(mtd["sonar_timer"])])

	# 6. LB 哑钟拆雷 + D-60 真时停
	var arm_ok: bool = bool(scene.call("trigger_mine_arming", mine_cell.x, mine_cell.y))
	_assert(arm_ok, "trigger_mine_arming must arm an unflagged mine")
	var hp_before_defuse: int = player.hp
	var defused: bool = bool(scene.call("try_defuse_mine_with_mute_bell", mine_wp))
	mtd = scene.call("get_tile_data", mine_cell.x, mine_cell.y)
	_assert(defused and int(mtd["state"]) == 4, "LB mute bell must disarm ARMING mine to DISARMED(4)")
	_assert(player.hp == hp_before_defuse, "Defused mine must deal 0 damage to player")
	_assert(player.has_swallowed_projectile and is_equal_approx(Engine.time_scale, 0.0), "Defusing must enter D-60 true time freeze (time_scale=0.0)")
	player._clear_swallow_state()
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Clearing swallow state must restore Engine.time_scale=1.0")

	# 7. X/J 挥鞭固定 2 HP + D-68 未插旗雷平时不炸 Boss
	scene.call("full_retry_reset")
	await physics_frame
	boss.take_damage(1, Vector3.RIGHT, false, true, &"whip")
	_assert(boss.hp == 74, "X/J whip must deal exact 2 HP (76->74, got %d)" % boss.hp)

	# 人工布设测试雷阵校验 D-68 与 9 + 6*n 精确公式
	scene.call("full_retry_reset")
	await physics_frame
	_clear_all_mines(scene)
	scene.tiles[2 * 10 + 4]["has_mine"] = true # (4,2) 孤立单雷
	scene.call("recompute_all_adj_counts")
	scene.mines_placed = true
	# D-68：Boss 非踹飞态巡逻压过未插旗雷 -> 0 伤！
	boss.player_launched = false
	boss.global_position = scene.call("grid_to_world", 4, 2)
	boss.global_position.y -= BossMinesweeper.HIT_CENTER_OFFSET_Y
	boss.global_position.z = 0.0
	scene.call("_check_boss_mine_collisions")
	_assert(boss.hp == 76, "D-68: Unflagged mine must NOT damage un-launched Boss (hp=%d)" % boss.hp)

	# 8. B+LB 重钟踹入单雷 (n=0 -> 9 HP) 与 3 颗相邻雷阵 (n=2 -> 21 HP)
	boss.on_heavy_parried(Vector3(0.0, 1.0, 0.0), Vector3.RIGHT)
	_assert(boss.player_launched and boss.state == BossMinesweeper.BossState.KICKED_INTO_MINES, "on_heavy_parried must set player_launched=true")
	var single_dmg: int = int(scene.call("trigger_mine_chain", 4, 2, &"b_lb_kick"))
	_assert(single_dmg == 9 and boss.hp == 67, "Single mine must deal 9 HP (76->67, got dmg=%d hp=%d)" % [single_dmg, boss.hp])

	scene.call("full_retry_reset")
	await physics_frame
	_clear_all_mines(scene)
	# 在 (3,2), (4,2), (5,2) 放 3 颗相邻连雷 (n=2 -> 9 + 6*2 = 21 HP!)
	for cx in [3, 4, 5]:
		scene.tiles[2 * 10 + cx]["has_mine"] = true
	# 再补 4 颗远雷防止立刻触发 <=3 洗盘
	for cx in [0, 1, 8, 9]:
		scene.tiles[5 * 10 + cx]["has_mine"] = true
	scene.call("recompute_all_adj_counts")
	scene.mines_placed = true
	boss.on_heavy_parried(Vector3(0.0, 1.0, 0.0), Vector3.RIGHT)
	var chain_dmg: int = int(scene.call("trigger_mine_chain", 4, 2, &"b_lb_kick"))
	_assert(chain_dmg == 21 and boss.hp == 55, "3-mine chain must deal 9+6*2=21 HP (76->55, got dmg=%d hp=%d)" % [chain_dmg, boss.hp])

	# 9. 硬锁 38 HP 转阶段 P2 + 真空海雾开启
	boss.hp = 42
	boss.phase = 1
	boss.state = BossMinesweeper.BossState.PATROL
	var locked_dealt: int = boss.apply_damage_with_phase_lock(9, &"b_lb_kick")
	_assert(locked_dealt == 4 and boss.hp == 38 and boss.phase == 2 and scene.vacuum_active, "Phase lock must clamp at 38 HP and activate P2 vacuum alarm")

	# 10. 剩雷 <= 3 或所有安全格翻完 -> 自动洗盘
	scene.call("full_retry_reset")
	await physics_frame
	_clear_all_mines(scene)
	for cx in [2, 5, 8]:
		scene.tiles[2 * 10 + cx]["has_mine"] = true
	scene.call("recompute_all_adj_counts")
	scene.mines_placed = true
	var before_reshuffle: int = scene.reshuffle_count
	scene.call("_check_auto_reshuffle")
	_assert(scene.reshuffle_count == before_reshuffle + 1 and not scene.mines_placed, "Remaining mines <= 3 must trigger auto reshuffle")

	# 安全格全部翻开也必须触发自动洗盘，且不得残留未完成的翻砖 Tween
	_clear_all_mines(scene)
	for cx in [0, 2, 4, 6]:
		scene.tiles[0 * 10 + cx]["has_mine"] = true
	scene.call("recompute_all_adj_counts")
	scene.mines_placed = true
	for i in range(scene.tiles.size()):
		if not bool(scene.tiles[i]["has_mine"]):
			scene.tiles[i]["state"] = 1 # REVEALED
	var before_safe_reshuffle: int = scene.reshuffle_count
	scene.call("_check_auto_reshuffle")
	_assert(scene.reshuffle_count == before_safe_reshuffle + 1 and not scene.mines_placed, "Revealing all safe tiles must trigger auto reshuffle")

	# 11. 败北 permanently_defeated 持久化与 R 彻底重打复位
	boss.phase = 2
	boss.state = BossMinesweeper.BossState.PATROL
	boss.hp = 5
	boss.apply_damage_with_phase_lock(10, &"b_lb_kick")
	_assert(boss.is_defeated and boss.permanently_defeated, "Defeating Boss must set permanently_defeated=true")
	scene.call("escape_reset")
	_assert(boss.permanently_defeated and boss.is_defeated, "escape_reset (T) must preserve permanently_defeated")

	scene.call("full_retry_reset")
	_assert(not boss.permanently_defeated and not boss.is_defeated, "full_retry_reset (R) must clear permanently_defeated")
	_assert(boss.hp == 76 and boss.phase == 1 and not scene.vacuum_active, "full_retry_reset (R) must restore 76/76 P1 air state")
	_assert(is_equal_approx(Engine.time_scale, 1.0), "full_retry_reset (R) must keep Engine.time_scale=1.0")

	if _failures.is_empty():
		print("MINESWEEPER SMOKE TEST PASSED (all assertions green)")
		quit(0)
	else:
		print("MINESWEEPER SMOKE TEST FAILED: %d failure(s)" % _failures.size())
		quit(1)


func _find_first_mine(scene: Node) -> Vector2i:
	for cy in range(6):
		for cx in range(10):
			var td: Dictionary = scene.call("get_tile_data", cx, cy)
			if bool(td["has_mine"]):
				return Vector2i(cx, cy)
	return Vector2i(-1, -1)


func _clear_all_mines(scene: Node) -> void:
	for i in range(scene.tiles.size()):
		scene.tiles[i]["has_mine"] = false
		scene.tiles[i]["adj_mines"] = 0
		scene.tiles[i]["state"] = 0
