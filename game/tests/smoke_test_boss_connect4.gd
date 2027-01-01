extends SceneTree

## A1「算筹翻盘柜 · 垂直四子棋 × 整厅重力 90°/180° 旋转连消」Headless 冒烟测试
## 运行方式：
## /opt/homebrew/bin/godot --headless --path /Users/tgeng/dev/eevo/.worktrees/wt-connect4/game --script res://tests/smoke_test_boss_connect4.gd

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("CONNECT4 SMOKE FAIL: " + msg)


func _init() -> void:
	call_deferred("_run_checks")


func _clear_inputs() -> void:
	for a in [&"move_left", &"move_right", &"move_up", &"move_down", &"jump_glide", &"iron_ball", &"bell_tuck", &"dash_jet", &"chime", &"attack", &"ultimate", &"tether_magnet"]:
		if InputMap.has_action(a):
			Input.action_release(a)


func _find_brittle_walls(node: Node, out_names: Array[String]) -> void:
	if node is WallSurface and (node as WallSurface).surface_kind == WallSurface.SurfaceKind.BRITTLE:
		out_names.append(String(node.get_path()))
	for c in node.get_children():
		_find_brittle_walls(c, out_names)


func _run_checks() -> void:
	var packed := load("res://scenes/proto_boss_connect4.tscn") as PackedScene
	_assert(packed != null, "proto_boss_connect4.tscn failed to load")
	if packed == null:
		quit(1)
		return

	var scene := packed.instantiate()
	root.add_child(scene)
	for _i in range(4):
		await physics_frame

	var player := scene.get_node_or_null("EevoPlayer") as EevoPlayer
	var boss := scene.get_node_or_null("BossConnect4") as BossConnect4
	var cam := scene.get_node_or_null("Camera3D") as Camera3D
	var audio := scene.get_node_or_null("AudioChime") as AudioChime
	var hall_pivot := scene.get_node_or_null("HallPivot") as Node3D
	_assert(player != null and boss != null and cam != null and audio != null and hall_pivot != null, "Core A1 nodes missing")
	var boss_node: Node = boss
	_assert(not (boss_node is TestEnemy), "BossConnect4 must NOT extend TestEnemy")
	_assert(get_nodes_in_group(&"spike_hazards").is_empty(), "A1 arena must have zero spikes (D-40)")

	# 1. SOLID(0) 承重边界、厚度 >= 1.5m、零 BRITTLE 承重墙、D-72 高位退门
	for wname in ["Floor", "Ceiling", "LeftWall", "RightWall"]:
		var ws := scene.get_node_or_null("HallPivot/" + wname) as WallSurface
		_assert(ws != null and ws.surface_kind == WallSurface.SurfaceKind.SOLID, wname + " MUST be SOLID (0)")
		var col := scene.get_node_or_null("HallPivot/" + wname + "/CollisionShape3D") as CollisionShape3D
		_assert(col != null and col.shape is BoxShape3D, wname + " collider missing")
		var sz := (col.shape as BoxShape3D).size
		if wname == "Floor" or wname == "Ceiling":
			_assert(sz.y >= 1.5 and sz.x >= 25.0, wname + " thickness/width invalid: %s" % str(sz))
		else:
			_assert(sz.x >= 1.5 and sz.y >= 25.0, wname + " thickness/height invalid: %s" % str(sz))
	var brittle_found: Array[String] = []
	_find_brittle_walls(hall_pivot, brittle_found)
	_assert(brittle_found.is_empty(), "HallPivot must have ZERO BRITTLE walls, found: %s" % str(brittle_found))

	var escape_zone := scene.get_node_or_null("EscapeZone") as Area3D
	_assert(escape_zone != null and escape_zone.position.y > 5.0, "EscapeZone must be elevated (D-72)")
	_assert(scene.get_node_or_null("EscapeGuardCurb") != null, "EscapeGuardCurb missing (D-72)")
	_assert(is_equal_approx(float(scene.get("BOARD_WIDTH")), 14.7) and is_equal_approx(float(scene.get("BOARD_HEIGHT")), 12.6), "Board must be 14.7m x 12.6m (7x6 x 2.1m)")

	# 暂停 Boss AI 以便精确确定性测试
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)

	# 2. 横向 4 连炸消 -> 12 HP + 回蓝 + +1 爆槽
	scene.call("clear_board")
	boss.reset_boss(Vector3(0.0, 8.25, 0.0))
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	player.normal_energy = 30.0
	player.overcharge_energy = 0.0
	scene.call("drop_piece", 0, 1, true)
	scene.call("drop_piece", 1, 1, true)
	scene.call("drop_piece", 2, 1, true)
	var h_res: Dictionary = scene.call("drop_piece", 3, 1, true)
	_assert(int(h_res.get("total_damage", 0)) == 12, "Horizontal 4-match must deal 12 HP (got %d)" % int(h_res.get("total_damage", 0)))
	_assert(boss.hp == 68, "Boss HP must drop 80 -> 68 after horizontal 4-match (got %d)" % boss.hp)
	_assert(player.normal_energy >= 74.0, "4-match must refill player energy (+45)")
	_assert(player.overcharge_energy >= 100.0, "4-match must grant +1 overcharge slot")

	# 3. 竖向 4 连炸消 -> 12 HP
	scene.call("clear_board")
	boss.reset_boss(Vector3(0.0, 8.25, 0.0))
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	scene.call("drop_piece", 4, 1, true)
	scene.call("drop_piece", 4, 1, true)
	scene.call("drop_piece", 4, 1, true)
	var v_res: Dictionary = scene.call("drop_piece", 4, 1, true)
	_assert(int(v_res.get("total_damage", 0)) == 12 and boss.hp == 68, "Vertical 4-match must deal 12 HP")

	# 4. 斜向 (/) 4 连炸消 -> 12 HP（底层垫稳防重力提前滑落，且不凑出赤珠 4 连）
	scene.call("clear_board")
	boss.reset_boss(Vector3(0.0, 8.25, 0.0))
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	scene.call("set_cell", 0, 0, 1)
	scene.call("set_cell", 1, 0, 2)
	scene.call("set_cell", 1, 1, 1)
	scene.call("set_cell", 2, 0, 1)
	scene.call("set_cell", 2, 1, 2)
	scene.call("set_cell", 2, 2, 1)
	scene.call("set_cell", 3, 0, 2)
	scene.call("set_cell", 3, 1, 1)
	scene.call("set_cell", 3, 2, 2)
	var d_res: Dictionary = scene.call("drop_piece", 3, 1, true)
	_assert(int(d_res.get("total_damage", 0)) == 12 and boss.hp == 68, "Diagonal (/) 4-match must deal 12 HP (got %s, hp=%d)" % [str(d_res), boss.hp])

	# 4b. 斜向 (\) 4 连炸消 -> 12 HP
	scene.call("clear_board")
	boss.reset_boss(Vector3(0.0, 8.25, 0.0))
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	scene.call("set_cell", 6, 0, 1)
	scene.call("set_cell", 5, 0, 2)
	scene.call("set_cell", 5, 1, 1)
	scene.call("set_cell", 4, 0, 1)
	scene.call("set_cell", 4, 1, 2)
	scene.call("set_cell", 4, 2, 1)
	scene.call("set_cell", 3, 0, 2)
	scene.call("set_cell", 3, 1, 1)
	scene.call("set_cell", 3, 2, 2)
	var d2_res: Dictionary = scene.call("drop_piece", 3, 1, true)
	_assert(int(d2_res.get("total_damage", 0)) == 12 and boss.hp == 68, "Diagonal (\\) 4-match must deal 12 HP (got %s, hp=%d)" % [str(d2_res), boss.hp])

	# 5. ★ 核心名场面：+90° 旋转重力重落 → 触发 2 连多米诺连消爆炸（12 + 16 = 28 HP！）
	scene.call("clear_board")
	boss.reset_boss(Vector3(0.0, 8.25, 0.0))
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	# r=0: c0=P
	scene.call("set_cell", 0, 0, 1)
	# r=1: c1=P, c3=B, c5=P
	scene.call("set_cell", 1, 1, 1)
	scene.call("set_cell", 3, 1, 2)
	scene.call("set_cell", 5, 1, 1)
	# r=2: c2=P, c4=B, c6=P
	scene.call("set_cell", 2, 2, 1)
	scene.call("set_cell", 4, 2, 2)
	scene.call("set_cell", 6, 2, 1)
	# r=3: c0=P, c3=B, c5=P
	scene.call("set_cell", 0, 3, 1)
	scene.call("set_cell", 3, 3, 2)
	scene.call("set_cell", 5, 3, 1)
	# r=4: c2=B, c6=P
	scene.call("set_cell", 2, 4, 2)
	scene.call("set_cell", 6, 4, 1)

	var pre_check: Dictionary = scene.call("check_all_four_in_a_row", 1)
	_assert(int(pre_check["line_count"]) == 0, "Setup must have zero pre-existing 4-in-a-row")

	var rot_ok: bool = bool(scene.call("rotate_board", 90.0, true, "test_domino"))
	_assert(rot_ok, "rotate_board(+90, instant) must succeed")
	_assert(scene.call("get_board_gravity_local") == Vector2i(-1, 0), "+90 CCW gravity must be (-1, 0)")
	_assert(player.gravity_dir == Vector3(0.0, -1.0, 0.0), "D-18: player.gravity_dir must stay screen-down (0,-1,0)")
	_assert(int(scene.call("get_active_lane_count")) == 6, "At 90 deg, active lane count must be 6")
	var cas: Dictionary = scene.get("last_cascade_summary")
	_assert(int(cas.get("chains", 0)) == 2, "Rotation must trigger 2-step domino cascade (got %s)" % str(cas))
	_assert(int(cas.get("total_damage", 0)) == 28, "2-step domino must deal 12 + 16 = 28 HP (got %d)" % int(cas.get("total_damage", 0)))
	_assert(boss.hp == 52, "Boss HP must drop 80 -> 52 after 28 HP domino (got %d)" % boss.hp)

	# 6. -90° (回 0°) 与 180° 旋转重力方向校验 & 棋子落底校验
	scene.call("clear_board")
	scene.call("set_cell", 0, 0, 1)
	scene.call("rotate_board", 90.0, true, "test_180") # 90 -> 180
	_assert(scene.call("get_board_gravity_local") == Vector2i(0, 1), "At 180 deg, gravity must be (0, +1)")
	_assert(int(scene.call("get_cell", 0, 5)) == 1 and int(scene.call("get_cell", 0, 0)) == 0, "Piece must fall to r=5 at 180 deg")
	scene.call("rotate_board", 90.0, true, "test_270") # 180 -> 270 (-90 CW)
	_assert(scene.call("get_board_gravity_local") == Vector2i(1, 0), "At 270 deg (-90 CW), gravity must be (+1, 0)")
	_assert(int(scene.call("get_cell", 6, 5)) == 1, "Piece must fall to c=6 at 270 deg")
	scene.call("rotate_board", 90.0, true, "test_0") # 270 -> 0
	_assert(scene.call("get_board_gravity_local") == Vector2i(0, -1), "At 0 deg, gravity must be (0, -1)")
	_assert(int(scene.call("get_cell", 6, 0)) == 1, "Piece must fall back to (6, 0) at 0 deg")

	# 6b. 180° 倒翻触发重落 4 连爆炸（12 HP）
	scene.call("clear_board")
	boss.reset_boss(Vector3(0.0, 8.25, 0.0))
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	scene.call("set_cell", 0, 0, 1) # 翻 180° 后落至 (0,5)
	scene.call("set_cell", 1, 0, 1) # -> (1,5)
	scene.call("set_cell", 2, 1, 1) # -> (2,5)
	scene.call("set_cell", 2, 0, 2) # 垫在 (2,5) 下的 (2,4)
	scene.call("set_cell", 3, 2, 1) # -> (3,5)
	scene.call("set_cell", 3, 1, 2)
	scene.call("set_cell", 3, 0, 2)
	scene.call("rotate_board", 180.0, true, "test_180_match")
	var cas180: Dictionary = scene.get("last_cascade_summary")
	_assert(int(cas180.get("total_damage", 0)) == 12 and boss.hp == 68, "180 deg gravity drop must trigger 4-match (got %s, hp=%d)" % [str(cas180), boss.hp])
	scene.call("rotate_board", 180.0, true, "back_to_0")

	# 7. 平滑动画旋转（0.90s）+ Camera3D 落定朝下 + 主角不穿墙
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	var anim_ok: bool = bool(scene.call("rotate_board", 90.0, false, "test_anim"))
	_assert(anim_ok and scene.get("is_rotating") == true, "Animated rotate_board must set is_rotating=true")
	for _f in range(75): # ~1.25s at 60Hz > 0.90s flip duration
		await physics_frame
	_assert(scene.get("is_rotating") == false, "Animated rotate_board must finish within 1.25s")
	_assert(is_equal_approx(float(scene.get("board_angle_deg")), 90.0), "Animated board angle must settle at 90 deg")
	_assert(absf(cam.rotation.z) < 0.02, "Camera must settle upright with gravity straight down (D-18)")
	_assert(absf(player.global_position.x) < 10.6 and absf(player.global_position.y) < 10.6, "Player must remain safely inside chamber after rotation")

	# 8. 满槽自动清最底行防死局
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	scene.call("clear_board")
	for c in range(7):
		for r in range(6):
			var kind: int = 1 if ((c + r * 2) % 3 == 0) else 2
			# 交替破坏 4 连保证纯粹填满 42 格
			if (c + r) % 2 == 0:
				kind = 1
			else:
				kind = 2
			# 每 3 列对换防斜 4 连
			if (c / 2 + r) % 2 == 1:
				kind = 3 - kind
			scene.call("set_cell", c, r, kind)
	_assert(int(scene.call("get_piece_count")) == 42, "Board should be full (42 pieces)")
	var clears_before: int = int(scene.get("bottom_clear_count"))
	var overflow_res: Dictionary = scene.call("drop_piece", 2, 1, true)
	_assert(bool(overflow_res.get("ok", false)), "Drop onto full board must succeed after auto bottom clear")
	_assert(int(scene.get("bottom_clear_count")) > clears_before, "Full board must trigger clear_bottom_lane")
	_assert(int(scene.call("get_piece_count")) < 42, "Piece count must drop below 42 after bottom clear")

	# 9. Boss 4 连赤珠（D-31 / D-68）：0 HP 伤自身 + 发出可躲/可弹反预警金波
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	scene.call("clear_board")
	var waves_before: int = int(scene.get("boss_waves_spawned"))
	scene.call("drop_piece", 0, 2, false)
	scene.call("drop_piece", 1, 2, false)
	scene.call("drop_piece", 2, 2, false)
	scene.call("drop_piece", 3, 2, false)
	_assert(boss.hp == 80, "Boss 4-in-a-row MUST deal 0 HP to Boss (D-68)")
	_assert(int(scene.get("boss_waves_spawned")) == waves_before + 1, "Boss 4-in-a-row must spawn 1 warning wave")

	# 10. Boss 本体直接被 X/J 抽中 -> 固定 2 HP 直伤
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	var whip_hit: bool = boss.take_damage(1, Vector3.RIGHT, false, false, &"whip")
	_assert(whip_hit and boss.hp == 78, "X/J whip on Boss cabinet must deal exact 2 HP (got hp=%d)" % boss.hp)

	# 11. 赤铜扫算波 + 轻 LB 弹反 -> 震晕 + 把赤珠染青投入玩家列！
	scene.call("clear_board")
	boss.force_state_for_test(BossConnect4.BossState.SWEEP_TELEGRAPH, 0.8)
	var count_before_dye: int = int(scene.call("get_piece_count"))
	boss.on_parried(Vector3(-2.1, -10.0, 0.0), &"light")
	_assert(boss.state == BossConnect4.BossState.STUNNED and boss.stun_timer > 1.0, "Light LB parry must stun Boss")
	_assert(boss.sweep_dyed_count == 1, "Light LB parry must dye copper bead cyan")
	_assert(int(scene.call("get_piece_count")) == count_before_dye + 1, "Dyed cyan bead must drop onto board")
	_assert(int(scene.call("get_cell", 2, 0)) == 1, "Dyed cyan bead must land in player lane 2 (x=-2.1)")

	# 12. 蓄力重推算盘 + B+LB 重钟弹反 -> 撞开翻盘闸并触发 90° 翻盘！
	scene.call("full_retry_reset")
	boss.global_position = Vector3(0.0, -9.6, 0.0)
	boss.force_state_for_test(BossConnect4.BossState.HEAVY_TELEGRAPH, 1.0)
	boss.on_heavy_parried(Vector3(-2.0, -9.6, 0.0), Vector3.RIGHT)
	_assert(boss.state == BossConnect4.BossState.GATE_KNOCKBACK, "B+LB parry must launch Boss into GATE_KNOCKBACK")
	for _f in range(35):
		await physics_frame
	_assert(boss.heavy_slam_count >= 1, "Launched Boss must slam the Brass Flip Gate")
	_assert(int(scene.get("gates_triggered_count")) >= 1, "Gate slam must increment gates_triggered_count")
	_assert(scene.get("is_rotating") == true or int(scene.get("rotation_count")) >= 1, "Gate slam must trigger 90 deg rotation")
	for _f in range(65):
		await physics_frame
	_assert(int(scene.get("rotation_count")) >= 1, "Rotation from gate slam must complete")

	# 13. 半血 40 HP 硬锁转 P2 + 主动触发 180° 大翻盘
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	boss.hp = 46
	boss.take_damage(12, Vector3.UP, true, true, &"connect4_match")
	_assert(boss.hp == 40 and boss.phase == 2, "P1->P2 transition must hard-lock at 40 HP and enter Phase 2 (got hp=%d, phase=%d)" % [boss.hp, boss.phase])
	_assert(boss.state == BossConnect4.BossState.PHASE_FLIP_WINDUP, "Phase 2 transition must wind up 180 deg flip")
	for _f in range(135): # 0.9s windup + 0.9s flip
		await physics_frame
	_assert(is_equal_approx(float(scene.get("board_angle_deg")), 180.0), "Phase 2 flip must rotate hall to 180 deg (got %.1f)" % float(scene.get("board_angle_deg")))

	# 14. 击败设置 permanently_defeated + R 秒重打完整复位 + time_scale 复原
	boss.take_damage(40, Vector3.UP, true, true, &"connect4_match")
	_assert(boss.is_defeated and boss.permanently_defeated, "Defeating Boss must set permanently_defeated=true")
	scene.call("full_retry_reset")
	_assert(boss.hp == 80 and boss.phase == 1 and not boss.is_defeated, "R reset must restore Boss 80 HP / P1")
	_assert(is_equal_approx(float(scene.get("board_angle_deg")), 0.0) and scene.get("is_rotating") == false, "R reset must restore angle 0 deg")
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale must remain 1.0")

	_clear_inputs()
	scene.queue_free()
	await physics_frame
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale must be 1.0 after scene exit")

	if _failures.is_empty():
		print("CONNECT4 SMOKE TEST: ALL CHECKS PASSED (16/16)")
		quit(0)
	else:
		print("CONNECT4 SMOKE TEST FAILED (%d): %s" % [_failures.size(), str(_failures)])
		quit(1)
