extends SceneTree

## 08 · 双环飞车 Boss（A3 · 司辰轮廊车）Headless 冒烟测试
## 完整校验：
## 1. 同心双环结构 + 开场无害示范（OPENING_DEMO → 0 伤脉波 → 自动切入 RACING_OUTER）
## 2. 0.0g 核心井进出重力切换 + RoomEnv set_chamber_gravity() / set_vacuum_mode()（D-85 / D-92 不被覆写！）
## 3. Y 敲钟触发内环平滑旋转 90°（0.8s 金箭头 + 3.0s CD，冷却期拒绝重复触发）
## 4. D-83 外环巡航非重击 → 红激光加速段才标记 heavy；充电坞停稳即甩射可吞铜镖 + 熄灭反噬 Boss 4 HP
## 5. D-87 环道电浪不可弹反（不送免费爆槽）；INNER_DART_RUSH 经 INNER_DART_EXIT 平滑切回外环（零瞬移）
## 6. LT 锁轮磁爆原地刹停 Boss（3.2s 硬直、单次 4 HP 不叠伤）& 清零 Y 内环冷却
## 7. B+LB 迎面埋伏截停：13 HP（12~14 HP）+ 3.2s 侧翻硬直 + 联动内环转 90° + X/J 侧翻连斩 3 HP/刀
## 8. P2 半血硬锁 48 HP → 全舱永久 0.0g + 磁能钢桥视觉亮起 + 末段白金锁线 + 钢桥导磁制动拦截（12 HP + 3.2s 硬直）
## 9. 击杀温柔停靠翠眸安息 + R 秒重打全归位 + Engine.time_scale == 1.0 + Top PriorityBanner 非空

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("RINGCAR SMOKE FAIL: " + msg)


func _init() -> void:
	call_deferred("_run_checks")


func _step_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _run_checks() -> void:
	var packed := load("res://scenes/proto_boss_ringcar.tscn") as PackedScene
	_assert(packed != null, "proto_boss_ringcar.tscn failed to load")
	if packed == null:
		quit(1)
		return

	var scene := packed.instantiate()
	root.add_child(scene)
	await _step_frames(4)

	var cam := scene.get_node_or_null("Camera3D") as Camera3D
	var player := scene.get_node_or_null("EevoPlayer") as EevoPlayer
	var boss := scene.get_node_or_null("BossRingCar") as BossRingCar
	_assert(cam != null and player != null and boss != null, "Core nodes missing")
	_assert(not ((boss as Node) is TestEnemy), "BossRingCar must NOT extend TestEnemy")
	_assert(boss.max_hp == 96 and boss.hp == 96 and BossRingCar.PHASE_2_THRESHOLD == 48, "BossRingCar must be 96 HP (48+48)")

	# 1. 双环结构 + 置顶优先反击横幅 + 无害开场示范校验
	_assert(get_nodes_in_group(&"outer_ring_segments").size() == 24, "Outer ring must have 24 SOLID segments")
	_assert(get_nodes_in_group(&"charging_docks").size() == 4, "Must have exactly 4 charging docks")
	_assert(get_nodes_in_group(&"inner_ring_bridges").size() == 4, "Must have exactly 4 inner arc bridges")
	_assert(is_equal_approx(float(scene.get("INNER_BRIDGE_ARC_DEG")), 55.0), "Each inner bridge must span 55 deg")
	_assert(is_equal_approx(float(scene.get("INNER_BRIDGE_GAP_DEG")), 35.0), "Each inner gap must span 35 deg")
	_assert(get_nodes_in_group(&"climb_ladders").size() == 14, "Must have 14 no-magnet ladder steps (7 per side)")
	_assert(get_nodes_in_group(&"brittle_walls").size() == 2, "Must have 2 optional BRITTLE shortcut plates")
	_assert(get_nodes_in_group(&"grapple_anchors").size() == 4, "Must have 4 GrappleAnchor spoke rings")
	_assert(cam.position.z >= 32.0 and cam.position.z <= 40.0, "Camera must frame entire double ring cleanly")
	var banner := scene.get_node_or_null("HUD/PriorityBanner/Panel/Label") as Label
	_assert(banner != null and banner.text.length() > 6, "Top PriorityBanner must exist with plain-Chinese counter hint")
	_assert(boss.state == BossRingCar.CarState.OPENING_DEMO, "Boss must start in harmless OPENING_DEMO")
	var laser_mat := boss.get("_laser_mat") as StandardMaterial3D
	_assert(laser_mat != null and laser_mat.albedo_color.b > laser_mat.albedo_color.r, "D-83: Opening demo preview guide must be cyan-blue, NOT red laser")
	var hp_at_open: int = player.hp
	for _i in range(105):
		await physics_frame
		if boss.state == BossRingCar.CarState.RACING_OUTER:
			break
	_assert(boss.demo_pulse_count == 1 and int(scene.get("demo_pulse_spawn_count")) == 1, "Opening demo must emit 1 harmless preview pulse")
	_assert(player.hp == hp_at_open, "Opening demo pulse must deal 0 damage")
	_assert(boss.state == BossRingCar.CarState.RACING_OUTER, "Opening demo must transition cleanly to RACING_OUTER")
	_assert(boss.attack_weight == &"light" and not boss.is_parryable, "D-83: Outer cruise must NOT start secretly heavy before red laser overdrive")
	# 推进到外环红激光加速段，验证 D-83 标记同步
	for _i in range(45):
		await physics_frame
		if boss.outer_overdrive_active:
			break
	_assert(boss.outer_overdrive_active and boss.is_telegraphing and boss.attack_weight == &"heavy", "D-83: Outer overdrive must light red laser & mark heavy")

	# 2. P1 核心井 0.0g 进出重力切换 + RoomEnv set_chamber_gravity / set_vacuum_mode 校验
	boss.set_physics_process(false)
	player.global_position = Vector3(0.0, 0.0, 0.0)
	player.velocity = Vector3.ZERO
	await _step_frames(3)
	_assert(bool(scene.get("player_in_core_well")), "Entering center must flag player_in_core_well=true")
	_assert(player.gravity_strength <= 0.001, "Inside 0.0g core well player.gravity_strength must be 0.0")
	player.global_position = Vector3(0.0, -9.8, 0.0)
	player.velocity = Vector3.ZERO
	await _step_frames(3)
	_assert(not bool(scene.get("player_in_core_well")), "Exiting center must flag player_in_core_well=false")
	_assert(is_equal_approx(player.gravity_strength, 34.0), "Outside core well in P1 gravity_strength must restore to 34.0")
	# RoomEnv D-85 / D-92 兼容校验
	scene.call("set_chamber_gravity", 0.5)
	scene.call("set_vacuum_mode", true)
	await _step_frames(2)
	_assert(is_equal_approx(player.gravity_strength, 17.0), "set_chamber_gravity(0.5) must scale outer gravity to 17.0")
	_assert(player.in_vacuum, "set_vacuum_mode(true) must set player.in_vacuum=true")
	player.global_position = Vector3(0.0, 0.0, 0.0)
	await _step_frames(3)
	_assert(player.in_vacuum, "Entering core well must NOT overwrite chamber vacuum mode to false")
	scene.call("set_vacuum_mode", false)
	scene.call("set_chamber_gravity", 1.0)

	# 3. Y 敲钟触发内环平滑旋转 90° + 3.0s CD
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	_assert(is_equal_approx(float(scene.get("inner_ring_angle_deg")), 0.0), "Initial inner ring angle must be 0 deg")
	player.chime_started.emit()
	_assert(bool(scene.get("inner_ring_rotating")), "Y chime must start inner ring rotation")
	_assert(float(scene.get("inner_ring_rotate_cd")) >= 2.9, "Y chime must trigger 3.0s CD")
	var steps_after_first: int = int(scene.get("inner_ring_step_count"))
	player.chime_started.emit()
	_assert(int(scene.get("inner_ring_step_count")) == steps_after_first, "Spam Y during rotation must be rejected")
	# 等待 0.8s 旋转结束
	for _i in range(65):
		await physics_frame
		if not bool(scene.get("inner_ring_rotating")):
			break
	_assert(not bool(scene.get("inner_ring_rotating")), "Inner ring rotation must finish within ~0.8s")
	_assert(absf(float(scene.get("inner_ring_angle_deg")) - 90.0) <= 0.5, "Inner ring must rotate exactly +90 deg (got %.2f)" % float(scene.get("inner_ring_angle_deg")))
	_assert(float(scene.get("inner_ring_rotate_cd")) > 1.5, "Cooldown must remain active right after 0.8s rotation")
	_assert(not bool(scene.call("request_rotate_inner_ring", &"player_y")), "Y rotate during 3s CD must be blocked")

	# 4. 充电坞停稳甩镖 + D-60 吞镖熄灭反噬 Boss 4 HP + 直击 Boss 4 HP + D-87 环道电浪不可弹反
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	boss.call("_begin_charging_dock", 1)
	_assert(boss.active_charging_dock == 1, "Boss must activate dock 1 charging")
	var dock_node := scene.get_node("RingParts/ChargingDock_1") as Node3D
	_assert(dock_node.is_in_group(&"swallow_targets"), "Charging dock must enter swallow_targets group for D-60 auto-aim")
	# 确认停坞即甩射可吞铜镖（无需干等几座坞！）
	boss.call("_tick_charging_dock", 0.35)
	_assert(boss.dock_darts_fired_count == 1, "Charging dock must launch a swallowable copper dart shortly after docking")
	for proj in get_nodes_in_group(&"enemy_projectiles"):
		if is_instance_valid(proj):
			proj.queue_free()
	await _step_frames(1)
	var hp_before_ext: int = boss.hp
	var dart := EnemyProjectile.new()
	dart.can_swallow = true
	var d_col := CollisionShape3D.new()
	var d_sph := SphereShape3D.new()
	d_sph.radius = 0.34
	d_col.shape = d_sph
	dart.add_child(d_col)
	scene.add_child(dart)
	dart.global_position = dock_node.global_position + Vector3(-0.6, 0.0, 0.0)
	dart.setup_player_reflected(Vector3.RIGHT, 17.5)
	await _step_frames(4)
	_assert(int(scene.get("dock_extinguish_count")) == 1, "Reflected D-60 dart must extinguish charging dock")
	_assert(boss.active_charging_dock == -1, "Charging dock must be cancelled after extinguish")
	_assert(hp_before_ext - boss.hp == 4, "Extinguishing charging dock must back-feed 4 HP to Boss")
	_assert(not dock_node.is_in_group(&"swallow_targets"), "Extinguished dock must leave swallow_targets group")
	# D-60 直击 Boss = 4 HP
	var hp_before_dart: int = boss.hp
	boss.take_damage(2, Vector3.RIGHT, false, true, &"swallow_shot")
	_assert(hp_before_dart - boss.hp == 4, "D-60 swallow shot direct hit must deal 4 HP (got %d)" % (hp_before_dart - boss.hp))

	# D-87 环道电浪不可弹反校验 + INNER_DART_EXIT 平滑退轨校验
	var oc_before_wave: float = player.overcharge_energy
	var hp_before_wave: int = player.hp
	player.global_position = Vector3(11.4 - 1.2, 0.0, 0.0)
	player._parry_window_timer = 0.28
	player._parry_tier = &"light"
	scene.call("_spawn_ring_wave", Vector3(11.4, 0.0, 0.0))
	await _step_frames(6)
	_assert(is_equal_approx(player.overcharge_energy, oc_before_wave), "D-87: Unparryable ring wave must NOT grant free overcharge on LB")
	_assert(player.hp == hp_before_wave - 1, "D-87: Unparryable ring wave must still hit player despite LB parry window")
	player._parry_window_timer = 0.0
	player._parry_tier = &""
	boss.state = BossRingCar.CarState.INNER_DART_RUSH
	boss.set("_inner_dive_traveled", deg_to_rad(134.0))
	boss.call("_tick_inner_dart_rush", 0.05)
	_assert(boss.state == BossRingCar.CarState.INNER_DART_EXIT, "INNER_DART_RUSH must exit smoothly via INNER_DART_EXIT instead of teleporting")

	# 5. LT 锁轮磁爆原地刹停 Boss（单次 4 HP 不叠伤 + 3.2s 硬直）& 清零 Y 内环 CD
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	scene.set("inner_ring_rotate_cd", 2.8)
	boss.global_position = player.global_position + Vector3(3.0, 0.0, 0.0)
	player.overcharge_energy = 100.0
	player.stats_changed.emit()
	await _step_frames(1)
	var hp_before_lt: int = boss.hp
	_assert(player.trigger_ultimate(Vector2.RIGHT), "trigger_ultimate must succeed with 100 overcharge")
	await _step_frames(2)
	_assert(int(scene.get("lt_lock_trigger_count")) == 1, "LT must trigger magnetic wheel lock exactly once")
	_assert(is_equal_approx(float(scene.get("inner_ring_rotate_cd")), 0.0), "LT magnetic wheel lock must reset Y bridge CD to 0.0")
	_assert(boss.state == BossRingCar.CarState.TOPPLED_STUN and boss.stun_timer >= 3.0, "LT must stall Boss into ~3.2s topple stun")
	_assert(hp_before_lt - boss.hp == 4, "LT near Boss must deal exactly 4 HP total without double-hit (got %d)" % (hp_before_lt - boss.hp))

	# 6. B+LB 埋伏截停：13 HP（12~14 HP）+ 3.2s 侧翻 + 联动内环转 90° + X/J 侧翻连斩 3 HP/刀
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	var hp_before_ambush: int = boss.hp
	boss.state = BossRingCar.CarState.INNER_DART_RUSH
	boss.is_parryable = true
	boss.attack_weight = &"heavy"
	boss.on_heavy_parried(player.global_position, Vector3.RIGHT)
	var ambush_dmg: int = hp_before_ambush - boss.hp
	_assert(ambush_dmg >= 12 and ambush_dmg <= 14, "B+LB ambush intercept must deal 12~14 HP (got %d)" % ambush_dmg)
	_assert(boss.state == BossRingCar.CarState.TOPPLED_STUN and boss.stun_timer >= 3.1, "Ambush intercept must trigger 3.2s topple stun")
	_assert(bool(scene.get("inner_ring_rotating")), "Ambush intercept must automatically rotate inner ring 90 deg")
	var hp_before_slash: int = boss.hp
	boss.take_damage(2, Vector3.RIGHT, false, true, &"whip")
	_assert(hp_before_slash - boss.hp == 3, "X/J slash on toppled Boss must deal 3 HP (got %d)" % (hp_before_slash - boss.hp))
	_assert(boss.allows_safe_bounce(), "Toppled Boss must allow pogo bounce")

	# 7. P2 半血硬锁 48 HP → 全舱永久 0.0g + 钢桥磁盾点亮 + 真空保持 + 钢桥导磁制动抱死拦截（12 HP + 3.2s 硬直）
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	scene.call("set_vacuum_mode", true)
	boss.hp = 52
	boss.take_damage(13, Vector3.RIGHT, false, true, &"heavy_parry")
	_assert(boss.hp == 48 and boss.phase == 2, "P1 crossing 48 HP must hard-lock at 48 HP and transition to P2")
	_assert(bool(scene.get("arena_all_zero_g")), "P2 must set arena_all_zero_g=true")
	_assert(bool(scene.get("p2_bridge_shield_active")), "P2 must energize magnetic bridge shield visuals")
	player.global_position = Vector3(10.0, 0.0, 0.0) # 外环边缘
	await _step_frames(3)
	_assert(player.gravity_strength <= 0.001, "In P2 player.gravity_strength must be 0.0 EVERYWHERE including outer ring")
	_assert(player.in_vacuum, "P2 transition must preserve RoomEnv vacuum mode")
	# 检验 P2 CROSS_CORE_LOCK 末段 0.30s 白金锁线不随玩家乱跑
	boss.global_position = Vector3(9.8, 0.0, 0.0)
	boss.call("_enter_cross_core_lock")
	boss.call("_tick_cross_core_lock", 0.65)
	_assert(boss.cross_beam_locked, "CROSS_CORE_LOCK must lock beam angle during final 0.30s window")
	var locked_dir: Vector3 = boss.cross_charge_dir
	player.global_position = Vector3(-5.0, 6.0, 0.0)
	boss.call("_tick_cross_core_lock", 0.10)
	_assert(boss.cross_charge_dir.is_equal_approx(locked_dir), "Locked beam direction must NOT keep aimbot-tracking during final 0.30s")
	# 测试钢桥导磁制动拦截（inner_ring_angle_deg == 0 -> 0° / 3 点钟方向有钢桥）
	boss.state = BossRingCar.CarState.CROSS_CORE_CHARGE
	boss.global_position = Vector3(6.8, 0.0, 0.0)
	var hp_before_brake: int = boss.hp
	await _step_frames(2)
	_assert(hp_before_brake - boss.hp == 12, "P2 inner bridge magnetic brake-block must deal 12 HP (got %d)" % (hp_before_brake - boss.hp))
	_assert(boss.bridge_brake_block_count == 1, "bridge_brake_block_count must increment")
	_assert(boss.state == BossRingCar.CarState.TOPPLED_STUN and boss.stun_timer >= 3.0, "Bridge brake-block must trigger 3.2s stun")

	# 8. 击杀温柔停靠 + R 秒重打全归位 + time_scale == 1.0
	boss.hp = 4
	boss.state = BossRingCar.CarState.CROSS_CORE_LOCK
	boss.take_damage(4, Vector3.RIGHT, false, true, &"swallow_shot")
	_assert(boss.is_defeated and boss.state == BossRingCar.CarState.DEFEATED, "0 HP must enter gentle DEFEATED state")
	scene.call("reset_fight")
	await _step_frames(3)
	_assert(boss.hp == 96 and boss.phase == 1 and not boss.is_defeated, "reset_fight must restore Boss to 96 HP P1")
	_assert(not bool(scene.get("arena_all_zero_g")) and is_equal_approx(player.gravity_strength, 34.0), "reset_fight must restore P1 1.0g outer gravity")
	_assert(is_equal_approx(float(scene.get("inner_ring_angle_deg")), 0.0) and is_equal_approx(float(scene.get("inner_ring_rotate_cd")), 0.0), "reset_fight must reset inner ring angle & CD")
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale must equal 1.0")

	scene.queue_free()
	await _step_frames(2)
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale must equal 1.0 after exit_tree")

	if _failures.is_empty():
		print("RINGCAR SMOKE TEST: ALL CHECKS PASSED")
		quit(0)
	else:
		print("RINGCAR SMOKE TEST: FAILED (%d)" % _failures.size())
		quit(1)
