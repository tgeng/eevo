extends SceneTree

## 03 · 翻房电箱 Boss（F9 · 铁枢柜匠 · 摇铃翻舱 / 可踩电容箱 / 0.9s 预告爆炸）Headless 冒烟测试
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
	var c_ring := scene.get_node_or_null("HallPivot/GrappleRings/CentralGrappleRing") as GrappleAnchor
	var u_ring := scene.get_node_or_null("HallPivot/GrappleRings/UpperGrappleRing") as GrappleAnchor
	_assert(player != null and boss != null and cam != null and hall_pivot != null, "Core ballast arena nodes missing")
	_assert(c_ring != null and u_ring != null, "Central & Upper RT grapple rings must exist inside HallPivot/GrappleRings")
	var ring_count: int = 0
	for ch in hall_pivot.find_children("*", "Node3D", true, false):
		if ch is GrappleAnchor:
			ring_count += 1
	_assert(ring_count >= 9, "At least 9 GrappleAnchor rings must exist inside HallPivot (got %d)" % ring_count)
	_assert(float(scene.FLIP_DURATION) >= 2.0, "FLIP_DURATION must be >= 2.0s for slow readable rotation (got %.2f)" % float(scene.FLIP_DURATION))
	_assert(boss.global_position.y < 0.0, "BossConnect4 must start at reachable low-mid height (y < 0.0), got y=%.2f" % boss.global_position.y)
	_assert(not ((boss as Node) is TestEnemy), "BossConnect4 must NOT extend TestEnemy")
	_assert(get_nodes_in_group(&"spike_hazards").is_empty(), "Arena must have zero spikes (D-40)")

	# 0. 可选战前供电开关校验（默认合闸无限拉环，切换后断电耗蓝）
	_assert(player.in_power_zone, "Default pre_fight_power_enabled=true must enable player.in_power_zone")
	scene.call("set_pre_fight_power", false)
	_assert(not player.in_power_zone, "set_pre_fight_power(false) must disable player.in_power_zone")
	scene.call("set_pre_fight_power", true)
	_assert(player.in_power_zone, "set_pre_fight_power(true) must re-enable player.in_power_zone")

	# 1. 去皮肤化 & 无冲刺招式校验
	_assert(scene.get_node_or_null("HallPivot/BoardRoot") == null, "Legacy BoardRoot must be removed")
	_assert(not BossConnect4.BossState.keys().has("GANTRY_RAM"), "GANTRY_RAM must be deleted from BossState")
	_assert(not BossConnect4.BossState.keys().has("RAM_LASER_TELEGRAPH"), "RAM_LASER_TELEGRAPH must be deleted from BossState")
	_assert(not BossConnect4.MOVE_CYCLE_P1.has(&"GANTRY_RAM"), "P1 cycle must not contain GANTRY_RAM")
	_assert(not BossConnect4.MOVE_CYCLE_P2.has(&"GANTRY_RAM"), "P2 cycle must not contain GANTRY_RAM")
	_assert(BossConnect4.MOVE_CYCLE_P1.has(&"BELL_SPIN_CHAMBER"), "P1 cycle must contain BELL_SPIN_CHAMBER")
	_assert(BossConnect4.MOVE_CYCLE_P2.has(&"BELL_SPIN_CHAMBER"), "P2 cycle must contain BELL_SPIN_CHAMBER")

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
	var brittle: Array[String] = []
	_find_brittle_walls(hall_pivot, brittle)
	_assert(brittle.is_empty(), "HallPivot must have zero BRITTLE walls")
	_assert(scene.get_node_or_null("EscapeZone") != null and (scene.get_node_or_null("EscapeZone") as Node3D).position.y > 5.0, "Elevated EscapeZone required (D-72)")
	_assert(scene.get_node_or_null("EscapeGuardCurb") != null, "EscapeGuardCurb required (D-72)")

	# 3. 初始数值：Boss 100 HP / P1 / 4 块箱子 / 1.0g 增压 / 零开局误爆
	_assert(boss.hp == 100 and boss.max_hp == 100 and boss.phase == 1, "Boss must start at 100 HP / P1")
	_assert(int(scene.call("get_total_crate_count")) == 4, "P1 must start with 4 ballast crates")
	_assert(int(scene.get("arc_detonation_count")) == 0, "Zero premature arc detonation on spawn")
	_assert(int(scene.get("silent_crate_deletions")) == 0, "Zero silent crate deletions allowed")

	# 3b. ★ 玩家同尺寸、有重力、碰撞地面的灵活劲敌校验
	_assert(boss.collision_mask == 1, "Boss must have collision_mask == 1 to collide with floor/walls/crates")
	var boss_col := boss.get_node_or_null("CollisionShape3D") as CollisionShape3D
	_assert(boss_col != null and boss_col.shape is BoxShape3D, "Boss must have a BoxShape3D collider")
	if boss_col != null and boss_col.shape is BoxShape3D:
		var bsize: Vector3 = (boss_col.shape as BoxShape3D).size
		_assert(bsize.x <= 1.2 and bsize.y <= 1.6, "Boss collider must be player-sized (got %.2f x %.2f)" % [bsize.x, bsize.y])
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	boss.global_position = Vector3(5.0, -2.0, 0.0)
	boss.velocity = Vector3.ZERO
	for _f in range(60):
		await physics_frame
	_assert(boss.global_position.y < -9.5 and boss.is_on_floor(), "Boss must fall onto floor under real gravity (got y=%.2f, on_floor=%s)" % [boss.global_position.y, str(boss.is_on_floor())])

	# 3c. Boss 常态巡轨必须保持在可达中低空 (y <= 3.5)
	var max_patrol_y: float = -99.0
	boss.force_state_for_test(BossConnect4.BossState.PATROL, 2.5)
	for _f in range(60):
		await physics_frame
		max_patrol_y = maxf(max_patrol_y, boss.global_position.y)
	_assert(max_patrol_y <= 3.5, "Boss must stay reachable (y <= 3.5) during normal PATROL, got max y=%.2f" % max_patrol_y)

	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)

	# 4. ★ 静止电容箱 MUST 可站立踩踏！（SOLID(0) WallSurface）
	scene.call("set_crate_local_pos_for_test", 0, Vector2(-4.0, -9.9), true)
	player.global_position = Vector3(-4.0, -7.8, 0.0)
	player.velocity = Vector3(0.0, -1.0, 0.0)
	for _f in range(25):
		await physics_frame
	_assert(player.is_on_floor(), "Player must be able to stand on a settled capacitor crate")
	_assert(player.global_position.y > -8.55 and player.global_position.y < -7.75, "Player must rest cleanly on crate top (~-8.18), got y=%.2f" % player.global_position.y)

	# 5. ★ 下落/高速箱砸人扣 1 HP，除非 B+LB 重钟弹反将其 20 m/s 弹飞（砸 Boss 8 HP + 晕！）
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	boss.global_position = Vector3(7.0, -4.0, 0.0)
	player.hp = 5
	player._parry_window_timer = 0.0
	player._invuln_timer = 0.0
	player.global_position = Vector3(0.0, -10.1, 0.0)
	scene.call("set_crate_hazard_for_test", 0, Vector2(0.0, -9.2), Vector2(0.0, -10.0))
	for _f in range(4):
		await physics_frame
	_assert(String(scene.get("last_crate_player_result")) == "hit" and player.hp == 4, "Unparried falling crate must deal 1 HP (res=%s, hp=%d)" % [str(scene.get("last_crate_player_result")), player.hp])

	# B+LB 重钟弹反：0 伤害 + 满蓝 + 爆槽 + 20 m/s 弹飞砸中 Boss 8 HP!
	scene.call("full_retry_reset")
	scene.call("set_pre_fight_power", false) # 此项测试正常耗蓝后的回蓝机制
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	boss.global_position = Vector3(6.2, -9.2, 0.0)
	player.hp = 5
	player.normal_energy = 25.0
	player.overcharge_energy = 0.0
	player.global_position = Vector3(0.0, -10.1, 0.0)
	player._parry_window_timer = 0.28
	player._parry_tier = &"heavy"
	scene.call("set_crate_hazard_for_test", 0, Vector2(0.0, -9.3), Vector2(0.0, -10.0))
	await physics_frame
	_assert(String(scene.get("last_crate_player_result")) == "heavy_parried", "B+LB must heavy-parry falling crate (got %s)" % str(scene.get("last_crate_player_result")))
	_assert(player.hp == 5 and player.overcharge_energy >= 100.0 and player.normal_energy >= 99.0, "B+LB crate parry must take 0 dmg, refill blue, grant +1 overcharge")
	_assert(int(scene.get("crates_deflected_count")) == 1, "crates_deflected_count must increment")
	for _f in range(36):
		await physics_frame
	_assert(int(scene.get("crate_launch_boss_hit_count")) >= 1 and boss.hp == 92, "Launched crate hitting Boss must deal 8 HP (hp=%d, hits=%d)" % [boss.hp, int(scene.get("crate_launch_boss_hit_count"))])
	_assert(boss.stun_timer >= 0.8, "Launched crate hit must stun Boss (stun=%.2f)" % boss.stun_timer)
	scene.call("set_pre_fight_power", true)

	# 5b. ★ 普通下落/高速箱砸中 Boss 扣 5 HP + 眩晕 + 物理击退速度！
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	boss.global_position = Vector3(0.0, -9.8, 0.0)
	boss.velocity = Vector3.ZERO
	scene.call("set_crate_hazard_for_test", 0, Vector2(-0.6, -9.5), Vector2(8.0, 0.0))
	await physics_frame
	_assert(boss.hp == 95 and boss.stun_timer >= 0.5, "Fast falling/sliding crate hitting Boss must deal 5 HP + stun (hp=%d, stun=%.2f)" % [boss.hp, boss.stun_timer])
	_assert(boss.velocity.length() > 3.0, "Crate hitting Boss must apply real knockback velocity (vel=%s)" % str(boss.velocity))

	# 6. ★ Boss 推箱绝不静默删箱！推落后仍存在全部 4 箱（只是解扣下落）
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	scene.call("_on_boss_shove_crate", Vector3(-8.0, 6.2, 0.0))
	_assert(int(scene.call("get_active_crate_count")) == 4, "Boss CRATE_SHOVE must NOT delete or hide any crate")
	_assert(int(scene.get("arc_detonation_count")) == 0, "Boss CRATE_SHOVE must NOT cause instant silent detonation")
	for _f in range(60):
		await physics_frame
	_assert(int(scene.call("get_active_crate_count")) == 4, "All 4 crates must remain visible after single Boss shove")

	# 7. ★ 3+ 箱收敛进入 0.90s 明显预告倒计时（期间箱子仍在、Boss 不掉血），满 0.90s 才大爆炸！
	# 7a. 3 箱近距 -> 16 HP + 2.4s stun
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	boss.global_position = Vector3(0.0, -7.0, 0.0)
	player.global_position = Vector3(9.0, -10.1, 0.0)
	scene.call("set_crate_local_pos_for_test", 0, Vector2(-2.6, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 1, Vector2(0.0, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 2, Vector2(2.6, -9.9), true)
	var sched3: Dictionary = scene.call("check_and_detonate_arc_clusters")
	_assert(String(sched3.get("state", "")) == "telegraphing" and is_equal_approx(float(sched3.get("timer", 0.0)), 0.90), "3-crate arc must enter 0.90s telegraph (got %s)" % str(sched3))
	_assert(is_equal_approx(float(sched3.get("radius", 0.0)), 5.20), "Blast radius must be 5.2m")
	_assert(boss.hp == 100 and int(scene.call("get_active_crate_count")) == 4, "At t=0 telegraph, crates must still exist and Boss HP untouched")
	for _f in range(25): # ~0.42s < 0.90s
		await physics_frame
	_assert(boss.hp == 100 and int(scene.get("arc_detonation_count")) == 0, "Halfway through telegraph, explosion must NOT have fired yet")
	for _f in range(42): # total ~1.12s > 0.90s
		await physics_frame
	_assert(int(scene.get("arc_detonation_count")) == 1 and boss.hp == 84, "After 0.90s telegraph, 3-crate close arc must deal 16 HP (hp=%d, det=%d)" % [boss.hp, int(scene.get("arc_detonation_count"))])
	_assert(boss.stun_timer >= 1.8, "Close arc must apply 2.4s stun (stun=%.2f)" % boss.stun_timer)

	# 7b. 4 箱近距 -> 19 HP
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	boss.global_position = Vector3(0.0, -7.0, 0.0)
	player.global_position = Vector3(9.0, -10.1, 0.0)
	scene.call("set_crate_local_pos_for_test", 0, Vector2(-2.6, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 1, Vector2(0.0, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 2, Vector2(2.6, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 3, Vector2(0.0, -7.7), true)
	scene.call("check_and_detonate_arc_clusters")
	for _f in range(65):
		await physics_frame
	_assert(boss.hp == 81, "4-crate close arc must deal 19 HP (hp=%d)" % boss.hp)

	# 7c. 5 箱近距 -> 22 HP
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	scene.call("_spawn_crates_for_count", 6)
	boss.global_position = Vector3(0.0, -7.0, 0.0)
	player.global_position = Vector3(9.0, -10.1, 0.0)
	scene.call("set_crate_local_pos_for_test", 0, Vector2(-2.6, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 1, Vector2(0.0, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 2, Vector2(2.6, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 3, Vector2(0.0, -7.7), true)
	scene.call("set_crate_local_pos_for_test", 4, Vector2(2.6, -7.7), true)
	scene.call("check_and_detonate_arc_clusters")
	for _f in range(65):
		await physics_frame
	_assert(boss.hp == 78, "5-crate close arc must deal 22 HP (hp=%d, crate_hits=%d, summary=%s, src=%s)" % [boss.hp, int(scene.get("crate_boss_hit_count")), str(scene.get("last_arc_summary")), String(boss.last_damage_source)])

	# 7d. ★ 无全图免费传导伤害！铁枢在 5.2m 爆圈外 → 0 伤害、0 眩晕！
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	boss.global_position = Vector3(9.0, -10.2, 0.0) # 距中心 (0, -9.9) 约 9.0m > 5.2m
	player.global_position = Vector3(-9.0, -10.1, 0.0)
	scene.call("set_crate_local_pos_for_test", 0, Vector2(-2.6, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 1, Vector2(0.0, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 2, Vector2(2.6, -9.9), true)
	scene.call("check_and_detonate_arc_clusters")
	for _f in range(65):
		await physics_frame
	var far_summary: Dictionary = scene.get("last_arc_summary") as Dictionary
	_assert(boss.hp == 100 and boss.stun_timer <= 0.01, "Far explosion outside 5.2m must deal 0 dmg and 0 stun (hp=%d, stun=%.2f)" % [boss.hp, boss.stun_timer])
	_assert(not bool(far_summary.get("is_close", true)) and int(far_summary.get("damage", -1)) == 0 and String(far_summary.get("source", "")) == "none", "Far explosion summary must record is_close=false, damage=0, source='none' (got %s)" % str(far_summary))

	# 7e. 玩家在 5.2m 爆圈内：无 LB 扣 1 HP，有 LB 弹反 0 伤 + 1 爆槽！
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	boss.global_position = Vector3(-9.0, -10.2, 0.0)
	player.hp = 5
	player._parry_window_timer = 0.0
	player._invuln_timer = 0.0
	player.global_position = Vector3(4.2, -10.1, 0.0) # 距中心 4.2m <= 5.2m
	scene.call("set_crate_local_pos_for_test", 0, Vector2(-2.6, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 1, Vector2(0.0, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 2, Vector2(2.6, -9.9), true)
	scene.call("check_and_detonate_arc_clusters")
	for _f in range(65):
		await physics_frame
	_assert(player.hp == 4, "Unparried player inside 5.2m blast radius must take 1 HP (hp=%d)" % player.hp)

	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	boss.global_position = Vector3(-9.0, -10.2, 0.0)
	player.hp = 5
	player.overcharge_energy = 0.0
	player.global_position = Vector3(4.2, -10.1, 0.0)
	scene.call("set_crate_local_pos_for_test", 0, Vector2(-2.6, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 1, Vector2(0.0, -9.9), true)
	scene.call("set_crate_local_pos_for_test", 2, Vector2(2.6, -9.9), true)
	scene.call("check_and_detonate_arc_clusters")
	for _f in range(48): # 即将引爆前按 LB
		await physics_frame
	player._parry_window_timer = 0.40
	player._parry_tier = &"light"
	for _f in range(25):
		await physics_frame
	_assert(String(scene.get("last_player_arc_result")) == "parried" and player.hp == 5 and player.overcharge_energy >= 100.0, "LB parry during blast must block dmg & grant +1 overcharge (res=%s, hp=%d, oc=%.0f)" % [str(scene.get("last_player_arc_result")), player.hp, player.overcharge_energy])

	# 8. ★ 摇铃翻舱（Player Y 键 + 真空骨导规则 + Boss BELL_SPIN_CHAMBER + X/J 打断！）
	# 8a. 增压态 Player 按 Y 旋转（左侧 -> +90°）
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	player.global_position = Vector3(-4.2, -10.1, 0.0)
	_assert(bool(scene.call("can_player_ring_to_rotate")), "Pressurized player must be allowed to ring Y")
	Input.action_press(&"chime")
	await physics_frame
	Input.action_release(&"chime")
	await physics_frame
	_assert(bool(scene.get("is_warning")) and is_equal_approx(float(scene.get("_rot_deg_step")), 90.0), "Pressurized Y on left side must start +90° rotation warning")

	# 8b. 真空态：空中 Y 被阻止，站稳地面 Y 骨导成功翻舱！
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	scene.call("set_vacuum_mode", true)
	player.global_position = Vector3(0.0, 2.0, 0.0)
	player.velocity = Vector3.ZERO
	await physics_frame
	_assert(not player.is_on_floor(), "Player must be airborne for vacuum test")
	_assert(not bool(scene.call("can_player_ring_to_rotate")), "Airborne vacuum Y must be blocked")
	Input.action_press(&"chime")
	await physics_frame
	Input.action_release(&"chime")
	await physics_frame
	_assert(not bool(scene.get("is_warning")) and not bool(scene.get("is_rotating")) and int(scene.get("vacuum_bell_blocked_count")) >= 1, "Airborne vacuum Y chime must NOT rotate chamber")

	# 落地站稳地面后，真空 Y 可骨导摇铃翻舱！
	player.global_position = Vector3(-4.2, -10.2, 0.0)
	player.velocity = Vector3(0.0, -2.0, 0.0)
	for _f in range(12):
		await physics_frame
	_assert(player.is_on_floor(), "Player must be grounded on chamber floor")
	_assert(bool(scene.call("can_player_ring_to_rotate")), "Grounded vacuum Y must be allowed to bone-conduct rotation")
	Input.action_press(&"chime")
	await physics_frame
	Input.action_release(&"chime")
	await physics_frame
	_assert(bool(scene.get("is_warning")), "Grounded vacuum Y chime must start chamber rotation")

	# 8c. Boss BELL_SPIN_CHAMBER（无打断 -> 触发翻舱；X/J 打断 -> 3 HP + stun！）
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.BELL_SPIN_WINDUP, 0.35)
	for _f in range(30):
		await physics_frame
	_assert(int(scene.get("boss_bell_spin_count")) == 1 and (bool(scene.get("is_warning")) or bool(scene.get("is_rotating"))), "Boss BELL_SPIN_WINDUP must trigger chamber rotation")

	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.BELL_SPIN_WINDUP, 0.75)
	boss.take_damage(1, Vector3.RIGHT, false, false, &"whip")
	_assert(boss.hp == 97 and boss.spin_grab_interrupted_count == 1 and boss.state == BossConnect4.BossState.STUNNED, "X/J must interrupt Boss BELL_SPIN_WINDUP for 3 HP + stun (hp=%d)" % boss.hp)

	# 8d. D-60 吞弹反吐仍可远程射开顶 180° 铜铃 & 轰 Boss 5 HP
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	boss.take_damage(2, Vector3.UP, true, true, &"swallow_shot")
	_assert(boss.hp == 95, "D-60 swallow_shot on Boss must deal exact 5 HP (got %d)" % boss.hp)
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
	_assert(bool(scene.get("is_warning")) and is_equal_approx(float(scene.get("_rot_deg_step")), 180.0), "D-60 shot must still trigger Top 180° bell switch")

	# 8e. ★ 共享 6.50s 翻舱冷却 & Boss 摇铃遵守冷却 & FloorShockWave D-87 不可弹反
	_assert(float(scene.ROTATION_COOLDOWN_SEC) >= 6.0, "ROTATION_COOLDOWN_SEC must be >= 6.0s (got %.2f)" % float(scene.ROTATION_COOLDOWN_SEC))
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	scene.set("_switch_cd", 4.0)
	_assert(not bool(scene.call("can_rotate_chamber")), "can_rotate_chamber() must be false while _switch_cd > 0")
	_assert(not bool(scene.call("trigger_switch", 0, false, false)), "trigger_switch must return false while _switch_cd > 0")
	_assert(not bool(scene.call("request_chamber_rotation", 90.0, false, "switch", false)), "request_chamber_rotation must return false while _switch_cd > 0")
	_assert(not bool(scene.get("is_warning")) and not bool(scene.get("is_rotating")), "Chamber must NOT rotate while on cooldown")
	scene.call("_on_boss_bell_spin_chamber", 90.0)
	_assert(not bool(scene.get("is_warning")) and not bool(scene.get("is_rotating")) and int(scene.get("boss_bell_spin_count")) == 0, "Boss BELL_SPIN_CHAMBER must NOT rotate while on cooldown")

	scene.call("_on_boss_floor_slam_wave", 0.0)
	await physics_frame
	var found_wave: bool = false
	for pnode in get_nodes_in_group(&"enemy_projectiles"):
		if pnode is EnemyProjectile and String(pnode.name).begins_with("BallastSlamWave"):
			found_wave = true
			_assert(not (pnode as EnemyProjectile).can_parry, "FloorShockWave must have can_parry == false (D-87)")
	_assert(found_wave, "FloorShockWave must spawn for D-87 check")

	# 9. 微/低重力接口就绪校验（含 0.0g 零重力阻尼防顶天花板）
	scene.call("set_chamber_gravity", 0.25)
	_assert(is_equal_approx(float(scene.get("chamber_gravity_ratio")), 0.25) and is_equal_approx(player.gravity_strength, 34.0 * 0.25), "set_chamber_gravity(0.25) must scale player & chamber gravity")
	scene.call("set_chamber_gravity", 0.0)
	boss.force_state_for_test(BossConnect4.BossState.FLOOR_SLAM_DROP, 0.4)
	_assert(boss.velocity.y <= 5.0, "At 0.0g, FLOOR_SLAM_DROP must use gentle pulse instead of launching at 19 m/s")
	scene.call("set_chamber_gravity", 1.0)

	# 9b. ★ 缓慢旋转期间（is_rotating == true）箱子实时滑落物理校验！
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	var crate_arr_before: Array = scene.get("crates") as Array
	var pos_before: Vector2 = (crate_arr_before[0] as Dictionary)["local_pos"] as Vector2
	scene.call("request_chamber_rotation", 90.0, false, "test_mid_rot_slide")
	for _f in range(70): # 超过 0.70s warning，进入 is_rotating == true
		await physics_frame
		if bool(scene.get("is_rotating")):
			break
	_assert(bool(scene.get("is_rotating")), "Chamber must enter is_rotating state after warning")
	for _f in range(35): # 旋转进行中继续物理推演
		await physics_frame
	_assert(bool(scene.get("is_rotating")), "Slow 2.40s rotation must still be rotating mid-test")
	var crate_arr_mid: Array = scene.get("crates") as Array
	var pos_mid: Vector2 = (crate_arr_mid[0] as Dictionary)["local_pos"] as Vector2
	_assert(pos_mid.distance_to(pos_before) > 0.4, "Crates must actively slide/fall DURING rotation (moved=%.2f)" % pos_mid.distance_to(pos_before))

	# 10. 真实翻转 + 38° 分流斜楔 -> 预告倒计时 -> 爆发短路（验证自然玩法闭环）
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	scene.call("request_chamber_rotation", 90.0, true, "test_funnel_90")
	for _f in range(180):
		await physics_frame
		if int(scene.get("arc_detonation_count")) >= 1:
			break
	_assert(int(scene.get("pending_explosion_count")) >= 1 and int(scene.get("arc_detonation_count")) >= 1, "Organic +90° flip must schedule telegraph then detonate (pending=%d, det=%d)" % [int(scene.get("pending_explosion_count")), int(scene.get("arc_detonation_count"))])

	# 11. P2 (50 HP 硬锁)：触发免费 180° 翻转 & 扩容至 6 块箱子
	scene.call("full_retry_reset")
	boss.force_state_for_test(BossConnect4.BossState.DORMANT, 0.0)
	boss.hp = 58
	boss.take_damage(16, Vector3.UP, true, true, &"ballast_arc")
	_assert(boss.hp == 50 and boss.phase == 2 and boss.state == BossConnect4.BossState.PHASE_TRANSITION, "P1->P2 must hard-lock at 50 HP")
	for _f in range(55):
		await physics_frame
	_assert(int(scene.call("get_total_crate_count")) == 6, "P2 must expand chamber to 6 ballast crates")
	_assert(bool(scene.get("is_warning")) or bool(scene.get("is_rotating")), "P2 must queue free 180° flip")

	# 12. 击败 Boss + R 秒重打复位 + Engine.time_scale == 1.0
	boss.take_damage(50, Vector3.UP, true, true, &"ballast_arc")
	_assert(boss.is_defeated and boss.permanently_defeated, "Victory must set permanently_defeated=true")
	scene.call("full_retry_reset")
	_assert(boss.hp == 100 and boss.phase == 1 and not boss.is_defeated, "R reset must restore 100 HP / P1")
	_assert(int(scene.call("get_total_crate_count")) == 4, "R reset must restore 4 ballast crates")
	_assert(is_equal_approx(float(scene.get("chamber_angle_deg")), 0.0) and is_equal_approx(float(scene.get("chamber_gravity_ratio")), 1.0) and not bool(scene.get("chamber_in_vacuum")), "R reset must restore 0° / 1.0g / pressurized")
	_assert(int(scene.get("silent_crate_deletions")) == 0, "silent_crate_deletions invariant must stay 0")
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
