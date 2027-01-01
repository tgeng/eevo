extends SceneTree

## 06 / F7「镜子飞蛾 Boss · 司镜棱翁（D-75 去皮重写）」Headless 冒烟测试
## 覆盖：
## 1. 零台球残渣（无绿呢台面/6球袋/编号球/黑8/球杆）、28×16m 八角 SOLID(0) 零 BRITTLE 零尖刺、0.0g 重力
## 2. 4 面 45° 银铜角镜双向折返（玩家 D-60 棱弹 & Boss 54° 聚光扫射幕共用 trace_optical_ray！）
## 3. 1.6s 真时停穿晶狙击：动态延伸预览 + 4 / 9 / 14 / 18 HP (+ 3+晶核 2.0s 晕!) + time_scale 恢复 1.0
## 4. 招式互斥（PRISM_BOLT 与 SHARD_FAN 不抢 LB）+ 碎星连弹忽略 0.16s 空挥后摇 + 直击 1 / 穿晶 4 HP
## 5. B+RB 铁球喷气撞晶核：炸 6 HP + 清周围碎星 + 返还 50% 普通能量！
## 6. B+LB 黑曜重锚反轰：28 m/s、10 HP、碎盾、2.2s 大晕！
## 7. OVERHEAT_REST 1.6s 停机 X/J 斩胸镜 2 HP
## 8. 108 = 54 + 54 硬锁转阶段 + P2 有气 12s ↔ 真空 8s 切换 in_vacuum + 6 根 GrappleAnchor 锚柱
## 9. 2 只手轮阀共享 22s CD + 恢复 12s 空气 + 气流掀翼硬直 Boss 1.1s
## 10. 星环致礼防复活 + R 秒重打恢复 108/108 & time_scale == 1.0

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("MOTH BOSS SMOKE FAIL: " + msg)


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


func _collect_bad_pool_nodes(node: Node, out_names: Array[String]) -> void:
	var n: String = node.name.to_lower()
	for banned in ["emerald", "felt", "pocket", "black8", "tabledecor", "balls"]:
		if n.contains(banned):
			out_names.append(String(node.get_path()))
	if node is Label:
		var t: String = (node as Label).text
		for bt in ["斯诺克", "彩玉", "黑8", "黑 8", "球台", "杆数", "母球", "球袋"]:
			if t.contains(bt):
				out_names.append("LabelText:" + t)
	for c in node.get_children():
		_collect_bad_pool_nodes(c, out_names)


func _run_checks() -> void:
	var packed := load("res://scenes/proto_boss_billiards.tscn") as PackedScene
	_assert(packed != null, "proto_boss_billiards.tscn failed to load")
	if packed == null:
		quit(1)
		return

	var scene := packed.instantiate()
	root.add_child(scene)
	for _i in range(4):
		await physics_frame

	var player := scene.get_node_or_null("EevoPlayer") as EevoPlayer
	var boss := scene.get_node_or_null("BossBilliards") as BossBilliards
	var cam := scene.get_node_or_null("Camera3D") as Camera3D
	var escape_zone := scene.get_node_or_null("Arena/EscapeZone") as Area3D
	_assert(player != null and boss != null and cam != null and escape_zone != null, "Core F7 optical chamber nodes missing")
	_assert(not ((boss as Node) is TestEnemy), "BossBilliards must NOT extend TestEnemy")

	# 1. 零台球残渣 + 28×16m 八角 SOLID(0) + 零 BRITTLE + 零尖刺 + 0.0g + 6 根抓钩锚柱
	var pool_remnants: Array[String] = []
	_collect_bad_pool_nodes(scene, pool_remnants)
	_assert(pool_remnants.is_empty(), "Pool table remnants found: %s" % str(pool_remnants))
	_assert(get_nodes_in_group(&"corner_mirrors").size() == 4, "Must have exactly 4 beveled 45-deg corner mirrors")
	_assert(get_nodes_in_group(&"grapple_anchors").size() == 6, "Must have 6 GrappleAnchor pillars for P2 vacuum")
	_assert(get_nodes_in_group(&"spike_hazards").is_empty(), "F7 chamber must have ZERO spikes")
	_assert(is_zero_approx(player.gravity_strength), "player.gravity_strength MUST be 0.0")
	_assert(scene.crystals.size() >= 3 and scene.crystals.size() <= 5, "Must have 3-5 resonance crystals (got %d)" % scene.crystals.size())
	_assert(scene.valves.size() == 2, "Must have 2 manual pressurize handwheel valves")
	_assert(BossBilliards.MOVE_CYCLE[0] == &"PRISM_BOLT", "MOVE_CYCLE[0] must lead with PRISM_BOLT so player sees the #1 counter immediately")
	_assert(boss.max_hp == 108 and BossBilliards.PHASE_2_THRESHOLD == 54, "Boss must be 108 HP (54+54)")

	var brittle_found: Array[String] = []
	_find_brittle_walls(scene.get_node("Arena"), brittle_found)
	_assert(brittle_found.is_empty(), "Arena must have ZERO BRITTLE walls: %s" % str(brittle_found))
	for wname in ["Floor", "Ceiling", "LeftWall", "RightWall", "MirrorTL", "MirrorTR", "MirrorBL", "MirrorBR"]:
		var ws := scene.get_node_or_null("Arena/" + wname) as WallSurface
		_assert(ws != null and ws.surface_kind == WallSurface.SurfaceKind.SOLID, wname + " must be SOLID(0)")

	# 2. 4 面 45° 银铜角镜双向折返（玩家棱弹 + Boss 54° 扫射光束均借角镜 90° 折返！）
	boss._enter_state(BossBilliards.BossState.DORMANT, 0.0)
	var ray_tr: Dictionary = scene.call("trace_optical_ray", Vector2(2.0, 13.8), Vector2.RIGHT, 1, 24.0, false)
	_assert(int(ray_tr["mirror_bounces"]) >= 1, "Horizontal ray at y=13.8 must reflect off MirrorTR")
	var pts_tr: Array = ray_tr["points"]
	if pts_tr.size() >= 3:
		var reflected_dir: Vector2 = ((pts_tr[2] as Vector2) - (pts_tr[1] as Vector2)).normalized()
		_assert(reflected_dir.y < -0.95 and absf(reflected_dir.x) < 0.1, "MirrorTR 45-deg bounce must redirect +X ray to -Y (got %s)" % str(reflected_dir))

	# Boss 扫射光束同样调用 trace_optical_ray 折返四角镜，且扇区约 10° + 最多 5 次反射逐次衰减（弱光无害）+ 提前整片扇区预警 + 慢速扫过！
	_assert(is_equal_approx(BossBilliards.BEAM_SWEEP_ARC_DEG, 10.0), "BEAM_SWEEP_ARC_DEG must be 10 deg (got %.1f)" % BossBilliards.BEAM_SWEEP_ARC_DEG)
	_assert(BossBilliards.BEAM_TELEGRAPH_DUR >= 1.2, "BEAM_TELEGRAPH_DUR must give generous warning (>= 1.2s, got %.2f)" % BossBilliards.BEAM_TELEGRAPH_DUR)
	_assert(BossBilliards.BEAM_SWEEP_ARC_DEG / BossBilliards.BEAM_SWEEP_DUR_P1 <= 16.0, "P1 beam angular speed must be <= 16 deg/s")
	boss.start_beam_sweep()
	_assert(scene._beam_sector_mesh != null and scene._beam_sector_mesh.visible, "Full beam sweep sector mesh must be visible during BEAM_TELEGRAPH")
	_assert(scene._beam_edge_start != null and scene._beam_edge_start.visible and scene._beam_edge_end != null and scene._beam_edge_end.visible, "Sector boundary edge lines must be visible during BEAM_TELEGRAPH")
	boss._stop_beam_sweep()
	_assert(not scene._beam_sector_mesh.visible and not scene._beam_edge_start.visible and not scene._beam_edge_end.visible, "Sector warning visuals must hide when sweep stops")
	boss._enter_state(BossBilliards.BossState.DORMANT, 0.0)
	scene.call("_on_beam_sweep_updated", true, false, Vector2(2.0, 13.8), Vector2.RIGHT)
	_assert(scene._current_beam_segments.size() >= 4 and scene._current_beam_segments.size() <= 6, "Boss BEAM_SWEEP must bounce up to 5 times (got %d segments)" % scene._current_beam_segments.size())
	_assert(bool(scene._current_beam_segments[0]["lethal"]), "Direct beam segment must be lethal")
	if scene._current_beam_segments.size() >= 4:
		_assert(not bool(scene._current_beam_segments[3]["lethal"]), "Weak reflected beam (bounce >= 3) must be harmless")
	scene.call("_on_beam_sweep_updated", false, false, Vector2.ZERO, Vector2.RIGHT)

	# 失重漂浮物理：Boss 在空中应使用加速/减速惯性（不再瞬移 lerp 且有空气/真空阻尼区分）
	boss.set_in_vacuum(false)
	boss.global_position = Vector3(0.0, 8.0, 0.0)
	boss._target_hover_pos = Vector3(6.0, 8.0, 0.0)
	boss.velocity = Vector3.ZERO
	boss._process_idle_hover(0.1)
	_assert(boss.velocity.x > 0.1 and boss.velocity.x < BossBilliards.FLOAT_MAX_SPEED, "Boss must accelerate smoothly in zero-g hover (vx=%.2f)" % boss.velocity.x)
	boss.velocity = Vector3(4.0, 0.0, 0.0)
	boss.set_in_vacuum(true)
	boss._apply_zero_g_drift(0.25)
	_assert(is_equal_approx(boss.velocity.x, 4.0), "Boss in vacuum must keep pure inertia (zero drag, vx=%.2f)" % boss.velocity.x)
	boss.set_in_vacuum(false)
	boss._apply_zero_g_drift(0.25)
	_assert(boss.velocity.x < 3.9, "Boss in air must decelerate under atmospheric drag (vx=%.2f)" % boss.velocity.x)

	# 3. 1.6s 真时停 + 线性缩减箭头 + 穿晶动态延伸预览与 4 / 9 / 14 / 18 HP 实打验证！
	_assert(int(scene.call("get_prism_damage_for_crystals", 0)) == 4, "0 crystal = 4 HP")
	_assert(int(scene.call("get_prism_damage_for_crystals", 1)) == 9, "1 crystal = 9 HP")
	_assert(int(scene.call("get_prism_damage_for_crystals", 2)) == 14, "2 crystal = 14 HP")
	_assert(int(scene.call("get_prism_damage_for_crystals", 3)) == 18, "3+ crystal = 18 HP")

	# 穿晶延伸预览校验：同一射线穿过两颗晶核（y=11.4, x=-5.5 和 +5.5）比无晶核延伸更远并增加折射次数
	var ray_plain: Dictionary = scene.call("trace_optical_ray", Vector2(-10.0, 11.4), Vector2.RIGHT, 1, 24.0, false)
	var ray_pierce: Dictionary = scene.call("trace_optical_ray", Vector2(-10.0, 11.4), Vector2.RIGHT, 1, 24.0, true)
	_assert(int(ray_pierce["crystals_pierced"]) == 2 and int(ray_pierce["projected_damage"]) == 14, "Horizontal ray at y=11.4 must pierce 2 crystals -> 14 HP (got %d crystals, %d dmg)" % [int(ray_pierce["crystals_pierced"]), int(ray_pierce["projected_damage"])])
	_assert(int(ray_pierce["bounce_count"]) > int(ray_plain["bounce_count"]), "Crystal piercing must extend preview bounce count dynamically")

	# 真时停 1.6s 墙钟倒计时验证
	_clear_inputs()
	Engine.time_scale = 1.0
	_assert(bool(scene.call("enter_prism_aim_freeze", false, Vector2.RIGHT)), "enter_prism_aim_freeze must succeed")
	_assert(scene.aim_freeze_active and is_equal_approx(Engine.time_scale, 0.0), "Prism aim freeze must set time_scale == 0.0")
	scene.call("tick_aim_freeze", 0.80)
	var mid_r: float = float(scene.call("get_aim_arrow_ratio"))
	_assert(mid_r >= 0.45 and mid_r <= 0.55, "At 0.80/1.60s arrow ratio must be ~0.50 (got %.2f)" % mid_r)
	scene.call("tick_aim_freeze", 0.85)
	_assert(not scene.aim_freeze_active and is_equal_approx(Engine.time_scale, 1.0), "1.6s timeout must restore Engine.time_scale == 1.0")
	scene.call("_clear_all_projectiles")

	# 实际飞弹穿晶命中伤害：0 / 1 / 2 / 3 晶核 (+ 2.0s stun)
	for test_case in [
		{"c": 0, "expected": 4},
		{"c": 1, "expected": 9},
		{"c": 2, "expected": 14},
		{"c": 3, "expected": 18},
	]:
		scene.call("full_retry_reset")
		boss._enter_state(BossBilliards.BossState.DORMANT, 0.0)
		boss.global_position = Vector3(8.0, 8.0, 0.0)
		var bolt: Dictionary = scene.call("spawn_player_prism_bolt", Vector2(5.0, 8.0), Vector2.RIGHT)
		var p_ids: Array[int] = bolt["pierced_ids"]
		p_ids.clear()
		for k in range(int(test_case["c"])):
			p_ids.append(10 + k) # 预置已穿晶核数以隔离几何误差
		bolt["pierced_ids"] = p_ids
		# 移除场中 (0,8) 晶核以外干扰，确保从 (5,8) 直飞 (8,8) 不误穿额外晶核
		var hp_before: int = boss.hp
		for _f in range(12):
			scene.call("_step_player_prism_bolts", 0.016)
		_assert(boss.hp == hp_before - int(test_case["expected"]), "Prism bolt with %d crystals must deal %d HP (before=%d, after=%d)" % [int(test_case["c"]), int(test_case["expected"]), hp_before, boss.hp])
		if int(test_case["c"]) >= 3:
			_assert(boss.state == BossBilliards.BossState.STUNNED and boss.stun_timer >= 1.85, "3+ crystal prism bolt must stun Boss for 2.0s (state=%s, stun=%.2f)" % [str(boss.state), boss.stun_timer])

	# 4. 互斥 + SHARD_FAN 容错连弹忽略 0.16s 空挥后摇 + 直击 1 / 穿晶 4 HP
	scene.call("full_retry_reset")
	boss._enter_state(BossBilliards.BossState.DORMANT, 0.0)
	scene.call("_on_prism_bolt_requested", Vector3(6.0, 8.0, 0.0), Vector3.LEFT, 9.0)
	_assert(bool(scene.call("has_active_prism_bolt")), "Active incoming prism orb must trigger mutex")
	var p_orb: Node = scene.active_incoming_prism_orb
	_assert(p_orb != null and p_orb.get_node_or_null("CatchRing") != null and p_orb.get_node_or_null("LBHint") != null, "PrismBoltOrb must display pulsing CatchRing and [LB] hint")
	boss.start_shard_fan()
	_assert(boss.state == BossBilliards.BossState.OVERHEAT_REST, "PRISM_BOLT mutex must forbid SHARD_FAN while prism bolt is active")
	scene.call("_clear_all_projectiles")

	# 碎星连弹忽略 0.16s 后摇
	player.global_position = Vector3(-4.0, 8.0, 0.0)
	player._parry_whiff_recovery_timer = 0.16
	player._parry_cooldown_timer = 0.44
	var shard_direct: Dictionary = scene.call("spawn_shard", Vector2(-2.8, 8.0), Vector2.LEFT, 11.0, &"shard_fan")
	_assert(bool(scene.call("has_shard_within", Vector2(-4.0, 8.0), 4.6)), "Shard within scan radius must be detected")
	scene.call("ignore_player_parry_whiff_for_chain")
	_assert(is_zero_approx(player._parry_whiff_recovery_timer) and is_zero_approx(player._parry_cooldown_timer), "Chain parry buffer MUST clear 0.16s whiff recovery")
	scene.call("deflect_shard", shard_direct, Vector2(-4.0, 8.0))
	_assert(bool(shard_direct["reflected"]), "Shard must become reflected")

	# 验证碎星直击 1 HP vs 穿晶 4 HP
	boss.global_position = Vector3(8.0, 8.0, 0.0)
	scene.call("_clear_all_projectiles")
	var s1: Dictionary = scene.call("spawn_shard", Vector2(6.0, 8.0), Vector2.RIGHT, 23.0, &"shard_fan")
	s1["reflected"] = true
	s1["pierced_crystal"] = false
	var hp_s1: int = boss.hp
	for _f in range(10):
		scene.call("_step_shards", 0.016)
	_assert(boss.hp == hp_s1 - 1, "Direct reflected shard must deal 1 HP (before=%d, after=%d)" % [hp_s1, boss.hp])

	var s2: Dictionary = scene.call("spawn_shard", Vector2(-1.0, 8.0), Vector2.RIGHT, 23.0, &"shard_fan")
	s2["reflected"] = true
	s2["pierced_crystal"] = false
	var hp_s2: int = boss.hp
	for _f in range(32):
		scene.call("_step_shards", 0.016)
	_assert(boss.hp == hp_s2 - 4, "Reflected shard passing crystal (0,8) must deal 4 HP (before=%d, after=%d)" % [hp_s2, boss.hp])

	# 5. B+RB 铁球喷气撞晶核：炸 6 HP + 清附近碎星 + 返还 50% 能量！
	scene.call("full_retry_reset")
	boss._enter_state(BossBilliards.BossState.DORMANT, 0.0)
	player.normal_energy = 20.0
	player.energy_exhausted = true
	var c2_pos: Vector2 = scene.crystals[2]["pos"]
	scene.call("spawn_shard", c2_pos + Vector2(1.5, 0.5), Vector2.LEFT, 10.0, &"shard_fan")
	var hp_c: int = boss.hp
	_assert(bool(scene.call("smash_crystal_by_jet_ball", 2)), "Crystal smash must succeed")
	_assert(boss.hp == hp_c - 6 and scene.last_crystal_smash_damage == 6, "Crystal smash must deal 6 HP (before=%d, after=%d)" % [hp_c, boss.hp])
	_assert(is_equal_approx(player.normal_energy, 70.0) and not player.energy_exhausted, "Crystal smash must refund 50%% normal energy (20 -> 70, got %.1f)" % player.normal_energy)
	_assert(not bool(scene.call("has_active_shards")), "Crystal smash must clear nearby enemy shards")

	# 6. B+LB 黑曜重锚反轰：28 m/s、10 HP、碎盾、2.2s 大晕！
	scene.call("full_retry_reset")
	boss._enter_state(BossBilliards.BossState.DORMANT, 0.0)
	boss.crystal_shield_active = true
	boss.global_position = Vector3(8.0, 8.0, 0.0)
	var anc: Dictionary = scene.call("spawn_heavy_anchor_core", Vector2(2.0, 8.0), Vector2.LEFT, 14.0)
	scene.call("reflect_heavy_anchor", anc)
	_assert(is_equal_approx(float(anc["speed"]), 28.0) and bool(anc["reflected"]), "Heavy anchor return must blast at 28 m/s")
	var hp_a: int = boss.hp
	for _f in range(18):
		scene.call("_step_heavy_anchors", 0.016)
	_assert(boss.hp == hp_a - 10 and not boss.crystal_shield_active, "Heavy anchor return must deal 10 HP & shatter shield (before=%d, after=%d)" % [hp_a, boss.hp])
	_assert(boss.state == BossBilliards.BossState.STUNNED and boss.stun_timer >= 2.0, "Heavy anchor return must stun Boss for 2.2s (got %.2f)" % boss.stun_timer)

	# 7. OVERHEAT_REST 1.6s 停机 X/J 斩胸镜 2 HP
	boss.start_overheat_rest()
	_assert(boss.state == BossBilliards.BossState.OVERHEAT_REST and boss.is_vulnerable_for_double_slash(), "OVERHEAT_REST must allow 2 HP whip slash")
	var hp_w: int = boss.hp
	boss.take_damage(1, Vector3.RIGHT, false, true, &"whip")
	_assert(boss.hp == hp_w - 2, "Whip during OVERHEAT_REST must deal 2 HP (before=%d, after=%d)" % [hp_w, boss.hp])

	# 8. 108 = 54 + 54 硬锁转阶段 + P2 有气 12s ↔ 真空 8s 切换 in_vacuum！
	scene.call("full_retry_reset")
	boss.apply_damage_with_phase_lock(70, &"prism_bolt_snipe")
	_assert(boss.hp == 54 and boss.phase == 2, "P1 crossing 54 must hard-lock at 54 HP and enter P2 (hp=%d, phase=%d)" % [boss.hp, boss.phase])
	_assert(scene.vacuum_cycle_enabled and not scene.vacuum_phase and not player.in_vacuum, "P2 starts in 12s air phase")
	scene.call("step_atmosphere", 12.1)
	_assert(scene.vacuum_phase and player.in_vacuum, "After 12s air, P2 MUST toggle to 8s vacuum (in_vacuum=true)")
	scene.call("step_atmosphere", 8.1)
	_assert(not scene.vacuum_phase and not player.in_vacuum, "After 8s vacuum, P2 MUST toggle back to 12s air (in_vacuum=false)")

	# 9. 手轮阀共享 22s CD + 恢复 12s 空气 + 气流掀翼硬直 Boss 1.1s！
	scene.call("step_atmosphere", 12.1) # 再次进入真空
	_assert(scene.vacuum_phase and player.in_vacuum, "Precondition: vacuum active")
	_assert(bool(scene.call("try_activate_valve", 0)), "Valve 0 activation must succeed")
	_assert(not scene.vacuum_phase and not player.in_vacuum and is_equal_approx(scene.atmosphere_timer, 12.0), "Valve must immediately restore 12s pressurized air")
	_assert(is_equal_approx(scene.valve_cooldown_timer, 22.0), "Valve must start shared 22s cooldown")
	_assert(boss.state == BossBilliards.BossState.AIR_STAGGERED and boss.air_gust_flipped and boss.stun_timer >= 1.0, "Valve gust must flip Boss wings and stagger 1.1s")
	_assert(not bool(scene.call("try_activate_valve", 1)), "Valve 1 MUST be blocked by shared 22s CD")

	# D-85 生态接口验证（set_chamber_gravity / set_vacuum_mode）
	scene.call("set_chamber_gravity", 0.5)
	_assert(is_equal_approx(player.gravity_strength, 17.0), "set_chamber_gravity(0.5) must set gravity_strength to 17.0")
	scene.call("set_vacuum_mode", true)
	_assert(player.in_vacuum and boss.in_vacuum, "set_vacuum_mode(true) must sync both player and boss")
	scene.call("set_vacuum_mode", false)
	scene.call("set_chamber_gravity", 0.0)
	_assert(is_zero_approx(player.gravity_strength) and not player.in_vacuum and not boss.in_vacuum, "Restoring 0.0g pressurized must clear vacuum & gravity")

	# 10. 击败防复活 + R 秒重打恢复 108/108 & time_scale == 1.0！
	boss.apply_damage_with_phase_lock(80, &"prism_bolt_snipe")
	_assert(boss.hp == 0 and boss.is_defeated and boss.permanently_defeated, "Boss must reach 0 HP & permanently_defeated")
	scene.call("escape_reset")
	_assert(boss.is_defeated and boss.permanently_defeated and boss.hp == 0, "escape_reset must NEVER resurrect defeated Boss")

	scene.call("enter_prism_aim_freeze", true, Vector2.RIGHT)
	_assert(is_equal_approx(Engine.time_scale, 0.0), "Precondition: time_scale == 0.0 during aim freeze")
	scene.call("full_retry_reset")
	_assert(boss.hp == 108 and boss.phase == 1 and not boss.is_defeated and not boss.permanently_defeated, "full_retry_reset must restore 108/108 P1")
	_assert(not scene.aim_freeze_active and is_equal_approx(Engine.time_scale, 1.0) and not player.in_vacuum, "full_retry_reset must restore time_scale == 1.0 and pressurized air")

	Engine.time_scale = 1.0
	_clear_inputs()
	await create_timer(0.08, true, false, true).timeout
	if is_instance_valid(scene):
		scene.queue_free()
	await process_frame

	if _failures.is_empty():
		print("MOTH BOSS SMOKE PASS: all checks succeeded (06 octagonal optical chamber, 4x45-deg mirrors, 1.6s 4/9/14/18 HP prism snipe, chain parry, B+RB crystal refund, B+LB 10 HP anchor, 12s/8s vacuum & 22s valves, 108 HP)!")
		quit(0)
	else:
		print("MOTH BOSS SMOKE FAILED (%d issues):" % _failures.size())
		for f in _failures:
			print(" - " + f)
		quit(1)
