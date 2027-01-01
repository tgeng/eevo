extends SceneTree

## 03 · 翻房电箱 Boss（F9 · 铁枢柜匠 · D-75 去皮肤化重做）Headless 冒烟测试
## 运行方式：
## godot --headless --path game -s res://tests/smoke_test_boss_connect4.gd

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("BALLAST BOSS SMOKE FAIL: " + msg)


func _init() -> void:
	call_deferred("_run_checks")


func _clear_inputs() -> void:
	for a in [&"move_left", &"move_right", &"move_up", &"move_down", &"jump_glide", &"iron_ball", &"bell_tuck", &"dash_jet", &"chime", &"attack", &"ultimate", &"tether_magnet"]:
		if InputMap.has_action(a):
			Input.action_release(a)


func _collect_label_texts(node: Node, out: Array[String]) -> void:
	if node is Label:
		out.append((node as Label).text)
	elif node is Label3D:
		out.append((node as Label3D).text)
	elif node is Button:
		out.append((node as Button).text)
	for c in node.get_children():
		_collect_label_texts(c, out)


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
	var hall_pivot := scene.get_node_or_null("HallPivot") as Node3D
	var c_ring := scene.get_node_or_null("CentralGrappleRing") as GrappleAnchor
	var u_ring := scene.get_node_or_null("UpperGrappleRing") as GrappleAnchor
	_assert(player != null and boss != null and cam != null and hall_pivot != null, "Core ballast arena nodes missing")
	_assert(c_ring != null and u_ring != null, "Central & Upper RT grapple rings must exist for Top 180° reachability")
	_assert(not ((boss as Node) is TestEnemy), "BossConnect4 must NOT extend TestEnemy")
	_assert(get_nodes_in_group(&"spike_hazards").is_empty(), "Arena must have zero spikes (D-40)")

	# 1. 去皮肤化校验：彻底清除 7x6 / 四子棋 / 算筹 / 青珠 / 赤珠 / Connect-4 棋子残留！
	_assert(scene.get_node_or_null("HallPivot/BoardRoot") == null, "Legacy BoardRoot must be removed")
	_assert(scene.get_node_or_null("HallPivot/BoardRoot/BeadsRoot") == null, "Legacy BeadsRoot must be removed")
	_assert(scene.get("BOARD_COLS") == null and scene.get("BOARD_ROWS") == null, "Legacy 7x6 grid constants must be removed")
	var texts: Array[String] = []
	_collect_label_texts(scene, texts)
	var joined := " | ".join(texts)
	for forbidden in ["四子棋", "算筹", "算珠", "青珠", "赤珠", "7×6", "four-in-a-row", "连消"]:
		_assert(joined.find(forbidden) == -1, "Forbidden Connect-4 label found: %s" % forbidden)
	_assert(joined.find("03 · 翻房电箱 Boss") >= 0, "HUD must show clean title '03 · 翻房电箱 Boss'")

	# 2. 22m x 22m SOLID(0) 承重边界、厚度 >= 1.5m、零脆墙、D-72 高位退门
	for wname in ["Floor", "Ceiling", "LeftWall", "RightWall"]:
		var ws := scene.get_node_or_null("HallPivot/" + wname) as WallSurface
		_assert(ws != null and ws.surface_kind == WallSurface.SurfaceKind.SOLID, wname + " must be SOLID(0)")
		var col := scene.get_node_or_null("HallPivot/" + wname + "/CollisionShape3D") as CollisionShape3D
		_assert(col != null and col.shape is BoxShape3D, wname + " collider missing")
		var sz := (col.shape as BoxShape3D).size
		if wname == "Floor" or wname == "Ceiling":
			_assert(sz.y >= 1.5 and sz.x >= 25.0, wname + " size invalid: %s" % str(sz))
		else:
			_assert(sz.x >= 1.5 and sz.y >= 25.0, wname + " size invalid: %s" % str(sz))
	var brittle: Array[String] = []
	_find_brittle_walls(hall_pivot, brittle)
	_assert(brittle.is_empty(), "HallPivot must have zero BRITTLE walls")
	_assert(scene.get_node_or_null("EscapeZone") != null and (scene.get_node_or_null("EscapeZone") as Node3D).position.y > 5.0, "Elevated EscapeZone required (D-72)")
	_assert(scene.get_node_or_null("EscapeGuardCurb") != null, "EscapeGuardCurb required (D-72)")

	# 3. 初始数值：Boss 100 HP (50+50) & P1 4 块中性电容箱（零开局误爆）
	_assert(boss.hp == 100 and boss.max_hp == 100 and boss.phase == 1, "Boss must start at 100 HP / P1")
	_assert(int(scene.call("get_total_crate_count")) == 4, "P1 must start with 4 ballast crates")
	_assert(int(scene.get("arc_detonation_count")) == 0, "Zero premature arc detonation on spawn")

	# 暂停 Boss AI 以便确定性逐项测试
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)

	# 4. 3 枚黄铜翻舱开关校验：X/J 只迸火花绝不翻舱！
	var sw_before: int = int(scene.get("switches_triggered_count"))
	var sp_before: int = int(scene.get("switch_spark_count"))
	player.global_position = Vector3(-9.2, -6.5, 0.0)
	Input.action_press(&"attack")
	await physics_frame
	Input.action_release(&"attack")
	await physics_frame
	_assert(int(scene.get("switch_spark_count")) > sp_before, "X/J near brass switch must spark")
	_assert(int(scene.get("switches_triggered_count")) == sw_before, "X/J MUST NOT flip brass switch")
	_assert(not bool(scene.get("is_warning")) and not bool(scene.get("is_rotating")), "X/J must not start rotation")

	# 5. D-60 吞弹反吐远程轰开 Top 180° 开关！（零喷气远程翻舱）
	var sw_shot_before: int = int(scene.get("switches_triggered_count"))
	var shot := EnemyProjectile.new()
	var s_col := CollisionShape3D.new()
	var s_sph := SphereShape3D.new()
	s_sph.radius = 0.32
	s_col.shape = s_sph
	shot.add_child(s_col)
	scene.add_child(shot)
	shot.global_position = Vector3(0.0, 9.25, 0.0)
	shot.hit_source = &"swallow_shot"
	shot.setup_player_reflected(Vector3.UP, 17.5)
	await physics_frame
	_assert(int(scene.get("switches_triggered_count")) == sw_shot_before + 1, "D-60 shot must trigger Top 180° switch")
	_assert(bool(scene.get("is_warning")), "Rotation must enter 0.7s gear warning first (D-40)")
	_assert(is_equal_approx(float(scene.get("_rot_deg_step")), 180.0), "Top switch must queue 180° rotation")

	# 等待 0.7s 警告 + 0.8s 旋转完整结束，确认 180° 落定与屏幕下方重力铁律（D-18）
	for _f in range(105): # ~1.75s > 0.70 + 0.80 = 1.50s
		await physics_frame
	_assert(not bool(scene.get("is_warning")) and not bool(scene.get("is_rotating")), "180° warning+rotation must finish cleanly")
	_assert(is_equal_approx(float(scene.get("chamber_angle_deg")), 180.0), "Top switch must settle chamber at 180° (got %.1f)" % float(scene.get("chamber_angle_deg")))
	_assert(player.gravity_dir == Vector3(0.0, -1.0, 0.0), "D-18: gravity_dir must stay screen-down")
	_assert(absf(cam.rotation.z) < 0.02, "Camera must settle upright")

	# 5b. 验证 0°->+90° / 0°->180° 真实翻转后，4 块壁龛电容箱受 38° 分流斜楔引导自然聚拢引爆 3+ 短路电弧！
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	scene.call("request_chamber_rotation", 90.0, true, "test_funnel_90")
	for _f in range(120):
		await physics_frame
	_assert(int(scene.get("arc_detonation_count")) >= 1, "Organic +90° flip must funnel 3+ crates and detonate arc (detonations=%d, crates=%s)" % [int(scene.get("arc_detonation_count")), str(scene.get("crates"))])

	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	scene.call("request_chamber_rotation", 180.0, true, "test_funnel_180")
	for _f in range(120):
		await physics_frame
	_assert(int(scene.get("arc_detonation_count")) >= 1, "Organic 180° flip must funnel 3+ crates and detonate arc (detonations=%d, crates=%s)" % [int(scene.get("arc_detonation_count")), str(scene.get("crates"))])

	# 6. B 铁球猛撞 (>= 5.5 m/s) 触发左 +90° 开关
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	player.global_position = Vector3(-9.5, -6.5, 0.0)
	player.current_state = EevoPlayer.MoveState.IRON_BALL
	player.velocity = Vector3(-8.0, 0.0, 0.0) # >= 5.5 m/s!
	await physics_frame
	_assert(int(scene.get("switches_triggered_count")) == 1 and bool(scene.get("is_warning")), "B iron ball (>=5.5 m/s) must trigger switch")
	_assert(is_equal_approx(float(scene.get("_rot_deg_step")), 90.0), "Left switch must queue +90°")

	# 7. ★ 核心高爆：3 / 4 / 5+ 箱近距 (<=6.5m) 短路引爆 = 16 / 19 / 22 HP + 2.4s 眩晕！
	# 3 箱近距 -> 16 HP
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	boss.global_position = Vector3(0.0, -7.0, 0.0) # 距箱簇 ~2.9m <= 6.5m
	player.global_position = Vector3(9.0, -10.1, 0.0)
	scene.call("set_crate_local_pos_for_test", 0, Vector2(-2.6, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 1, Vector2(0.0, -9.9), true)  # gap = 0.4 <= 1.4
	scene.call("set_crate_local_pos_for_test", 2, Vector2(2.6, -9.9), true)  # gap = 0.4 <= 1.4
	var r3: Dictionary = scene.call("check_and_detonate_arc_clusters")
	_assert(int(r3.get("damage", 0)) == 16 and bool(r3.get("is_close", false)), "3-crate close arc must deal 16 HP (got %s)" % str(r3))
	_assert(boss.hp == 84 and boss.stun_timer >= 2.3, "Boss must drop 100->84 with 2.4s stun (hp=%d, stun=%.2f)" % [boss.hp, boss.stun_timer])

	# 4 箱近距 -> 19 HP
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	boss.global_position = Vector3(0.0, -7.0, 0.0)
	player.global_position = Vector3(9.0, -10.1, 0.0)
	scene.call("set_crate_local_pos_for_test", 0, Vector2(-2.6, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 1, Vector2(0.0, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 2, Vector2(2.6, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 3, Vector2(0.0, -7.5), true) # gap = 0.2 <= 1.4
	var r4: Dictionary = scene.call("check_and_detonate_arc_clusters")
	_assert(int(r4.get("damage", 0)) == 19 and boss.hp == 81, "4-crate close arc must deal 19 HP (got %s, hp=%d)" % [str(r4), boss.hp])

	# 5 箱近距 -> 22 HP（验证 P2 有 6 箱时可凑 5+ 箱）
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	scene.call("_spawn_crates_for_count", 6)
	boss.global_position = Vector3(0.0, -7.0, 0.0)
	player.global_position = Vector3(9.0, -10.1, 0.0)
	scene.call("set_crate_local_pos_for_test", 0, Vector2(-2.6, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 1, Vector2(0.0, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 2, Vector2(2.6, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 3, Vector2(0.0, -7.5), true)
	scene.call("set_crate_local_pos_for_test", 4, Vector2(2.6, -7.5), true)
	var r5: Dictionary = scene.call("check_and_detonate_arc_clusters")
	_assert(int(r5.get("damage", 0)) == 22 and boss.hp == 78, "5-crate close arc must deal 22 HP (got %s, hp=%d)" % [str(r5), boss.hp])

	# 8. 远距 (>6.5m) 四壁铜母排保底传导 9–10 HP！
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	boss.global_position = Vector3(0.0, 9.4, 0.0) # 距箱簇 > 19m!
	player.global_position = Vector3(9.0, -10.1, 0.0)
	scene.call("set_crate_local_pos_for_test", 0, Vector2(-2.6, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 1, Vector2(0.0, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 2, Vector2(2.6, -9.9), true)
	var r_far: Dictionary = scene.call("check_and_detonate_arc_clusters")
	var far_dmg: int = int(r_far.get("damage", 0))
	_assert(not bool(r_far.get("is_close", true)) and far_dmg >= 9 and far_dmg <= 10, "Far busbar fallback must deal 9-10 HP (got %s)" % str(r_far))
	_assert(int(scene.get("busbar_fallback_count")) >= 1, "Far arc must increment busbar_fallback_count")

	# 9. 电爆波及玩家最多 1 HP 且可用 LB 弹反完全挡下！
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	player.hp = 5
	player.global_position = Vector3(0.0, -9.9, 0.0) # 站在箱簇爆炸圈内
	player._parry_window_timer = 0.25 # 开启 LB 弹反窗!
	player._parry_tier = &"light"
	scene.call("set_crate_local_pos_for_test", 0, Vector2(-2.6, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 1, Vector2(0.0, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 2, Vector2(2.6, -9.9), true)
	scene.call("check_and_detonate_arc_clusters")
	_assert(String(scene.get("last_player_arc_result")) == "parried" and player.hp == 5, "LB parry must block player arc blast damage (res=%s, hp=%d)" % [str(scene.get("last_player_arc_result")), player.hp])

	# 未弹反时最多扣 1 HP
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	player.hp = 5
	player._parry_window_timer = 0.0
	player._invuln_timer = 0.0
	player.global_position = Vector3(0.0, -9.9, 0.0)
	scene.call("set_crate_local_pos_for_test", 0, Vector2(-2.6, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 1, Vector2(0.0, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 2, Vector2(2.6, -9.9), true)
	scene.call("check_and_detonate_arc_clusters")
	_assert(player.hp == 4, "Unparried arc blast must deal max 1 HP to player (got hp=%d)" % player.hp)

	# 10. 六招与反制：TONG_SWEEP 轻 LB 晕 1.3s、MANUAL_SPIN_CLAW 被 X/J 打断 3 HP、D-60 5 HP、B+LB 脱轨 6 HP + 1.8s 晕 + 免费翻舱
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.TONG_WINDUP, 0.8)
	boss.on_parried(Vector3.ZERO, &"light")
	_assert(boss.state == BossConnect4.BossState.STUNNED and is_equal_approx(boss.stun_timer, 1.30), "TONG_SWEEP light parry must stun 1.3s (got %.2f)" % boss.stun_timer)

	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.MANUAL_SPIN_CLAW, 1.0)
	boss.take_damage(1, Vector3.RIGHT, false, false, &"whip")
	_assert(boss.hp == 97 and boss.spin_grab_interrupted_count == 1 and boss.state == BossConnect4.BossState.STUNNED, "X/J must interrupt MANUAL_SPIN_CLAW for 3 HP + stun (hp=%d)" % boss.hp)

	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	boss.take_damage(2, Vector3.UP, true, true, &"swallow_shot")
	_assert(boss.hp == 95, "D-60 swallow_shot on Boss must deal exact 5 HP (got %d)" % boss.hp)

	scene.call("full_retry_reset")
	boss.global_position = Vector3(0.0, 0.0, 0.0)
	boss.force_state_for_test(BossConnect4.BossState.RAM_LASER_TELEGRAPH, 1.0)
	boss.on_heavy_parried(Vector3(-2.0, 0.0, 0.0), Vector3.RIGHT)
	_assert(boss.state == BossConnect4.BossState.DERAIL_KNOCKBACK, "B+LB parry must enter DERAIL_KNOCKBACK")
	for _f in range(36):
		await physics_frame
	_assert(boss.derail_count == 1 and boss.hp == 94, "B+LB derail must deal 6 HP (got hp=%d, derail=%d)" % [boss.hp, boss.derail_count])
	_assert(boss.stun_timer >= 1.2, "B+LB derail must stun Boss for ~1.8s (stun=%.2f)" % boss.stun_timer)
	_assert(bool(scene.get("is_warning")) or bool(scene.get("is_rotating")) or int(scene.get("switches_triggered_count")) >= 1, "B+LB derail must trigger free flip")

	# 11. P2 (50 HP 硬锁)：触发 1 次免费 180° 翻舱 & 扩容至 6 块电容箱！
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	boss.hp = 58
	boss.take_damage(16, Vector3.UP, true, true, &"ballast_arc")
	_assert(boss.hp == 50 and boss.phase == 2, "P1->P2 must hard-lock at 50 HP (got hp=%d, phase=%d)" % [boss.hp, boss.phase])
	_assert(boss.state == BossConnect4.BossState.PHASE_TRANSITION, "P2 must enter PHASE_TRANSITION")
	for _f in range(55): # > 0.72s transition
		await physics_frame
	_assert(int(scene.call("get_total_crate_count")) == 6, "P2 must expand chamber to 6 ballast crates (got %d)" % int(scene.call("get_total_crate_count")))
	_assert(bool(scene.get("is_warning")) or bool(scene.get("is_rotating")), "P2 must queue free 180° flip")

	# 12. 击败 Boss + R 秒重打复位 + Engine.time_scale == 1.0
	boss.take_damage(50, Vector3.UP, true, true, &"ballast_arc")
	_assert(boss.is_defeated and boss.permanently_defeated, "Victory must set permanently_defeated=true")
	scene.call("full_retry_reset")
	_assert(boss.hp == 100 and boss.phase == 1 and not boss.is_defeated, "R reset must restore 100 HP / P1")
	_assert(int(scene.call("get_total_crate_count")) == 4, "R reset must restore 4 ballast crates")
	_assert(is_equal_approx(float(scene.get("chamber_angle_deg")), 0.0) and not bool(scene.get("is_rotating")) and not bool(scene.get("is_warning")), "R reset must restore 0° idle chamber")
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale must stay 1.0")

	_clear_inputs()
	scene.queue_free()
	await physics_frame
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale must be 1.0 after _exit_tree()")

	if _failures.is_empty():
		print("BALLAST BOSS SMOKE TEST: ALL CHECKS PASSED")
		quit(0)
	else:
		print("BALLAST BOSS SMOKE TEST FAILED (%d): %s" % [_failures.size(), str(_failures)])
		quit(1)
