extends SceneTree

## 11 · 三色夹炉 Boss（C-01 曜枢分选炉）Headless 冒烟测试
## 覆盖：
## 1. 32m × 18m 0.5g 增压 SOLID(0) 场地、零老虎机/扑克/麻将禁用词、3 种几何形状 + 纯白万能芯色盲区分
## 2. X/J 主动砍炉震出新芯 + 抽飞地面芯 ~35° 弹道投炉（3 HP）
## 3. 第 3 槽 3.0s 悬空退货窗：X/J 退芯保留前 2 槽、退货窗内禁发 PRESSURE_CHARGE、超时结算杂芯 2 HP
## 4. 1-2-3 升阶链（任意顺序）= 12 HP
## 5. 三同相 = 14 HP 炉爆 + 左右白瓷压壁合夹 1.8s + 6/10 HP 夹伤（P1 20 HP / P2 24 HP）+ 软甲 3 HP/刀
## 6. B+LB 震裂高压冲锋筒泄压阀 → 喷出 3 颗互补新芯 + 眩晕硬直
## 7. LT 爆槽直灌纯白万能芯（耗 1 格爆槽，按当前最高档瞬爆）
## 8. 地面排渣弹簧阀（B 黑铁球弹起滞留芯）& 左右压壁轻推防贴边（零扣血）
## 9. 标准 D-60 吞芯投炉（无独门长按 LB 规则，真实 time_scale 0.0 -> 1.0 闭环！）
## 10. P2 55 HP 硬门槛、偶掉万能芯、击杀暖灯停机 + R 秒重打 + Engine.time_scale == 1.0

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FURNACE SMOKE FAIL: " + msg)


func _init() -> void:
	call_deferred("_run_checks")


func _step_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _run_checks() -> void:
	var packed := load("res://scenes/proto_boss_furnace.tscn") as PackedScene
	_assert(packed != null, "proto_boss_furnace.tscn failed to load")
	if packed == null:
		quit(1)
		return

	var scene := packed.instantiate()
	root.add_child(scene)
	await _step_frames(4)

	var player := scene.get_node_or_null("EevoPlayer") as EevoPlayer
	var boss := scene.get_node_or_null("BossFurnace") as BossFurnace
	_assert(player != null and boss != null, "Core nodes missing")
	_assert(not ((boss as Node) is TestEnemy), "BossFurnace must NOT extend TestEnemy")
	_assert(boss.max_hp == 110 and boss.hp == 110 and BossFurnace.PHASE_2_THRESHOLD == 55, "BossFurnace must be 110 HP (55+55)")
	_assert(is_equal_approx(player.gravity_strength, 17.0) and not player.in_vacuum, "Arena must be 0.5g pressurized (gravity_strength=17.0)")

	# 1. 场地边界 SOLID(0)、双白瓷压壁、排渣弹簧阀、无禁用赌博/扑克/麻将词
	for wall_name in ["Floor", "Ceiling", "LeftWall", "RightWall"]:
		var w := scene.get_node_or_null("Arena/" + wall_name) as WallSurface
		_assert(w != null and w.surface_kind == WallSurface.SurfaceKind.SOLID, "Arena/%s must be SOLID(0)" % wall_name)
	_assert(get_nodes_in_group(&"crushing_jaws").size() == 2, "Must have 2 porcelain crushing jaws")
	_assert(get_nodes_in_group(&"slag_spring_valves").size() == 1, "Must have 1 floor slag spring valve")

	# 校验 3 种形状名称、符号、颜色、音高完全独立
	var names: Array[String] = [
		BossFurnace.get_core_name(0),
		BossFurnace.get_core_name(1),
		BossFurnace.get_core_name(2),
	]
	var symbols: Array[String] = [
		BossFurnace.get_core_symbol(0),
		BossFurnace.get_core_symbol(1),
		BossFurnace.get_core_symbol(2),
	]
	var pitches: Array[int] = [
		BossFurnace.get_core_chime_step(0),
		BossFurnace.get_core_chime_step(1),
		BossFurnace.get_core_chime_step(2),
	]
	_assert(names[0] != names[1] and names[1] != names[2] and names[0] != names[2], "Core names must be distinct")
	_assert(symbols[0] != symbols[1] and symbols[1] != symbols[2] and symbols[0] != symbols[2], "Core symbols must be distinct")
	_assert(pitches[0] != pitches[1] and pitches[1] != pitches[2] and pitches[0] != pitches[2], "Core pitches must be distinct")
	_assert(BossFurnace.get_core_color(0) != BossFurnace.get_core_color(1) and BossFurnace.get_core_color(1) != BossFurnace.get_core_color(2), "Core colors must be distinct")

	for lbl in scene.find_children("*", "Label", true, false):
		var t: String = (lbl as Label).text
		for forbidden in ["老虎机", "扑克", "麻将", "顺子", "豹子", "777", "JACKPOT", "jackpot", "Slot Machine", "Poker", "D-60", "D-83", "C-01"]:
			_assert(not t.contains(forbidden), "Forbidden/internal token '%s' found in HUD text: %s" % [forbidden, t])
	_assert(bool(scene.get("opening_demo_played")) and boss.get_slots_copy().is_empty() and boss.hp == 110, "Opening 1.4s demo must run harmlessly without mutating slots/HP")
	var banner := scene.get_node_or_null("HUD/PriorityBanner/Panel/BannerLabel") as Label
	_assert(banner != null and banner.text.contains("优先"), "Priority banner must sit at top and state primary counter action")

	# 2. X/J 主动砍炉震出新芯 + 抽飞地面芯 ~35° 投炉（3 HP）
	boss.set_physics_process(false)
	var shaken_before: int = boss.cores_shaken_count
	var hp_pre_whip: int = boss.hp
	boss.take_damage(1, Vector3.RIGHT, false, true, &"whip")
	_assert(boss.hp == hp_pre_whip - 2 and boss.cores_shaken_count == shaken_before + 1, "Normal X/J whip must deal 2 HP and shake loose 1 fresh core")

	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	var c_deflect: Node = scene.call("spawn_fuel_core", BossFurnace.CORE_ORANGE_TRI, Vector3(-3.0, 0.55, 0.0), Vector3.ZERO)
	boss.global_position = Vector3(4.2, 0.0, 0.0)
	var hp_pre_deflect: int = boss.hp
	c_deflect.call("deflect_toward", boss.get_hit_center(), 35.0)
	var vel: Vector3 = c_deflect.get("velocity") as Vector3
	var launch_deg: float = rad_to_deg(atan2(vel.y, absf(vel.x)))
	_assert(absf(launch_deg - 35.0) <= 1.5, "X/J deflected core must launch at ~35 deg upward (got %.1f)" % launch_deg)
	for _i in range(60):
		await physics_frame
		if not is_instance_valid(c_deflect) or c_deflect.is_queued_for_deletion():
			break
	_assert(boss.hp == hp_pre_deflect - 3 and boss.get_slots_copy() == [BossFurnace.CORE_ORANGE_TRI], "Deflected core must deal 3 HP & load into slot 1 (hp=%d->%d slots=%s)" % [hp_pre_deflect, boss.hp, str(boss.get_slots_copy())])

	# 3. 第 3 槽 3.0s 悬空退货窗：X/J 退芯保前 2 槽 + 禁 PRESSURE_CHARGE + 超时杂芯 2 HP
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	boss.feed_core(BossFurnace.CORE_ORANGE_TRI)
	boss.feed_core(BossFurnace.CORE_ORANGE_TRI)
	var feed_res: StringName = boss.feed_core(BossFurnace.CORE_CYAN_HEX)
	_assert(feed_res == &"mismatch_pending" and boss.slot_reject_active and is_equal_approx(boss.slot_reject_timer, 3.0), "3rd odd core must open 3.0s reject window")
	boss.set("_next_move_idx", 2) # P1 index 2 == PRESSURE_CHARGE
	boss.call("_trigger_next_move")
	_assert(boss.state != BossFurnace.BossState.PRESSURE_LASER and boss.pressure_charges_blocked_by_reject >= 1, "PRESSURE_CHARGE must be forbidden during reject window")
	boss.take_damage(1, Vector3.RIGHT, false, true, &"whip")
	_assert(not boss.slot_reject_active and boss.get_slots_copy() == [BossFurnace.CORE_ORANGE_TRI, BossFurnace.CORE_ORANGE_TRI], "X/J during reject window must reject slot 3 while keeping slots 1-2 intact")

	# 杂芯超时结算 2 HP
	boss.feed_core(BossFurnace.CORE_GOLD_STAR)
	_assert(boss.slot_reject_active, "Re-fed odd core should re-open reject window")
	var hp_pre_mismatch: int = boss.hp
	boss.set_physics_process(true)
	boss.slot_reject_timer = 0.05
	await _step_frames(10)
	_assert(boss.hp == hp_pre_mismatch - 2 and boss.mismatches_count == 1 and boss.get_slots_copy().is_empty(), "Expired mismatch must deal 2 HP & clear slots (got %d->%d)" % [hp_pre_mismatch, boss.hp])

	# 4. 1-2-3 升阶链（任意顺序）= 12 HP
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	var hp_pre_chain: int = boss.hp
	boss.feed_core(BossFurnace.CORE_GOLD_STAR)
	boss.feed_core(BossFurnace.CORE_ORANGE_TRI)
	var chain_res: StringName = boss.feed_core(BossFurnace.CORE_CYAN_HEX)
	_assert(chain_res == &"rising_chain" and boss.hp == hp_pre_chain - 12 and boss.get_slots_copy().is_empty(), "1-2-3 Rising Chain (any order) must deal exact 12 HP (got %d->%d)" % [hp_pre_chain, boss.hp])

	# 5. 三同相（P1）：14 HP 炉爆 + 6 HP 压壁合夹 = 20 HP + 1.8s 软甲 3 HP/刀
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	var hp_pre_triple: int = boss.hp
	boss.feed_core(BossFurnace.CORE_CYAN_HEX)
	boss.feed_core(BossFurnace.CORE_CYAN_HEX)
	var triple_res: StringName = boss.feed_core(BossFurnace.CORE_CYAN_HEX)
	_assert(triple_res == &"triple_same" and boss.hp == hp_pre_triple - 20, "P1 Triple-Same must deal 14+6=20 HP (got %d->%d)" % [hp_pre_triple, boss.hp])
	_assert(bool(scene.get("jaws_clamping")) and absf(boss.clamp_vulnerable_timer - 1.8) <= 0.05, "Triple-Same must clamp porcelain jaws for 1.8s soft-armor window")
	_assert(boss.stun_timer >= 1.7, "Clamped furnace must set stun_timer so player takes 0 contact damage while slashing")
	var hp_pre_soft: int = boss.hp
	boss.take_damage(1, Vector3.RIGHT, false, true, &"whip")
	_assert(boss.hp == hp_pre_soft - 3, "Clamped soft-armor whip must deal 3 HP/slash (got %d->%d)" % [hp_pre_soft, boss.hp])
	await _step_frames(10)
	_assert(float(scene.get("jaw_l_x")) > -14.0 and float(scene.get("jaw_r_x")) < 14.0, "Porcelain crushing jaws must physically slam inward toward furnace")

	# 5b. D-87 地渣浪不可弹反 & CANNON_WINDUP 不误触发近战弹反 & 吞芯截胡 +2 暴击
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	boss.call("_enter_state", BossFurnace.BossState.CANNON_WINDUP, 0.5)
	_assert(not boss.is_telegraphing and not boss.is_parryable, "CANNON_WINDUP must NOT be melee-parryable")
	scene.call("_on_slag_wave_requested", Vector3(-4.0, 0.35, 0.0), -1.0)
	await _step_frames(1)
	var found_wave: EnemyProjectile = null
	for p in get_nodes_in_group(&"enemy_projectiles"):
		if p.name.begins_with("SlagGroundWave"):
			found_wave = p as EnemyProjectile
			break
	_assert(found_wave != null and not found_wave.can_parry and not found_wave.can_swallow, "D-87: SlagGroundWave must have can_parry=false and can_swallow=false")
	player._parry_window_timer = 0.25
	player._invuln_timer = 0.0
	player._pinball_rally_active = false
	var wave_res: String = String(player.receive_projectile(found_wave))
	_assert(wave_res == "hit" and not player.has_swallowed_projectile, "D-87: Active LB parry window must NOT parry or swallow SlagGroundWave (got '%s')" % wave_res)
	player._parry_window_timer = 0.0
	player._invuln_timer = 0.0
	player.hp = EevoPlayer.MAX_HP

	# 吞芯截胡三同相：P1 = 14 + 2(暴击) + 6(夹) = 22 HP
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	boss.feed_core(BossFurnace.CORE_ORANGE_TRI)
	boss.feed_core(BossFurnace.CORE_ORANGE_TRI)
	var hp_pre_intercept: int = boss.hp
	boss.feed_core(BossFurnace.CORE_ORANGE_TRI, 0, true)
	_assert(boss.hp == hp_pre_intercept - 22 and boss.swallow_intercepts_count == 1, "Swallow-intercept triple-same must deal P1 22 HP (14+2+6, got %d->%d)" % [hp_pre_intercept, boss.hp])

	# 玩家在 Boss 右侧时，平砍震芯与退芯须朝右侧弹出
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	player.global_position = Vector3(10.0, 0.85, 0.0)
	boss.global_position = Vector3(2.0, 0.0, 0.0)
	var cores_pre_right: int = (scene.call("get_active_cores") as Array).size()
	boss.shake_loose_core(BossFurnace.CORE_CYAN_HEX)
	await _step_frames(1)
	var active_after: Array = scene.call("get_active_cores") as Array
	var newest_core: Node3D = active_after.back() as Node3D
	_assert(active_after.size() >= cores_pre_right and newest_core.global_position.x > boss.global_position.x and (newest_core.get("velocity") as Vector3).x > 0.0, "Shaken core must eject toward player side when player is on the right")

	# D-85 / D-92 环境兼容：0.0g 失重直线投芯 & 真空模式开关
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	scene.call("set_chamber_gravity", 0.0)
	scene.call("set_vacuum_mode", true)
	_assert(is_equal_approx(player.gravity_strength, 0.0) and is_equal_approx(boss.arena_gravity, 0.0) and player.in_vacuum, "set_chamber_gravity(0.0)/set_vacuum_mode(true) must sync player and boss")
	var zg_core: Node = scene.call("spawn_fuel_core", BossFurnace.CORE_CYAN_HEX, Vector3(-4.0, 2.0, 0.0), Vector3.ZERO)
	zg_core.call("deflect_toward", boss.get_hit_center(), 35.0)
	_assert((zg_core.get("velocity") as Vector3).length() >= 14.0, "0.0g deflected core must shoot straight without sqrt(0) stall")
	scene.call("set_chamber_gravity", 17.0)
	scene.call("set_vacuum_mode", false)

	# 6. B+LB 震裂高压冲锋筒泄压阀 → 喷出 3 颗互补新芯 + 6 HP + 眩晕
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	boss.feed_core(BossFurnace.CORE_ORANGE_TRI)
	boss.feed_core(BossFurnace.CORE_ORANGE_TRI)
	var cores_pre_rupture: int = (scene.call("get_active_cores") as Array).size()
	var hp_pre_rupture: int = boss.hp
	boss.call("_enter_state", BossFurnace.BossState.PRESSURE_LASER, 0.8)
	_assert(boss.is_parryable and boss.attack_weight == &"heavy", "PRESSURE_LASER must be heavy parryable (D-83)")
	boss.on_heavy_parried(player.global_position, Vector3.RIGHT)
	var cores_post_rupture: int = (scene.call("get_active_cores") as Array).size()
	_assert(boss.pressure_ruptures_count == 1 and boss.hp == hp_pre_rupture - 6, "B+LB relief rupture must deal 6 HP")
	_assert(boss.stun_timer >= 1.5 and cores_post_rupture >= mini(8, cores_pre_rupture + 3), "B+LB relief rupture must stagger & eject 3 complementary fresh cores")

	# 7. LT 爆槽直灌纯白万能芯（耗 1 格爆槽，按当前最高档瞬爆）
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	boss.feed_core(BossFurnace.CORE_GOLD_STAR)
	boss.feed_core(BossFurnace.CORE_GOLD_STAR)
	player.overcharge_energy = 100.0
	var hp_pre_lt: int = boss.hp
	Input.action_press(&"ultimate")
	await _step_frames(2)
	Input.action_release(&"ultimate")
	await _step_frames(2)
	_assert(boss.hp == hp_pre_lt - 20 and boss.lt_wild_injects_count == 1 and player.overcharge_energy < 1.0, "LT with 2 matching cores must consume 1 overcharge & detonate Triple-Same (20 HP)")

	# 8. 地面排渣弹簧阀（B 压阀弹芯）& 左右压壁轻推防贴边（零扣血）
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	var floor_core: Node = scene.call("spawn_fuel_core", BossFurnace.CORE_CYAN_HEX, Vector3(-4.2, 0.48, 0.0), Vector3.ZERO)
	player.global_position = Vector3(-4.2, 0.85, 0.0)
	var popped: int = int(scene.call("trigger_slag_spring_valve"))
	_assert(popped >= 1 and (floor_core.get("velocity") as Vector3).y > 6.0, "Slag spring valve must pop stranded floor cores airborne")
	var hp_pre_nudge: int = player.hp
	player.global_position = Vector3(-14.3, 0.85, 0.0)
	player.velocity = Vector3.ZERO
	await _step_frames(46)
	_assert(int(scene.get("edge_nudges_count")) >= 1 and player.hp == hp_pre_nudge, "Edge-camping nudge must gently push player inward with 0 HP damage")

	# 9. 标准 D-60 吞芯投炉（无独门长按 LB 规则，真实 time_scale 0.0 -> 1.0 闭环！）
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	player.global_position = Vector3(-6.0, 0.85, 0.0)
	player.velocity = Vector3.ZERO
	boss.global_position = Vector3(4.2, 0.0, 0.0)
	for existing in scene.call("get_active_cores"):
		if is_instance_valid(existing):
			(existing as Node).queue_free()
	await _step_frames(2)
	scene.call("spawn_fuel_core", BossFurnace.CORE_GOLD_STAR, Vector3(-5.2, 0.9, 0.0), Vector3.ZERO)
	await _step_frames(2)
	Input.action_press(&"bell_tuck")
	await _step_frames(2)
	_assert(player.has_swallowed_projectile and is_equal_approx(Engine.time_scale, 0.0), "Standard LB tap near core must trigger D-60 1.0s time_scale=0.0 swallow")
	_assert(int(scene.get("swallowed_core_kind")) == BossFurnace.CORE_GOLD_STAR, "Swallowed core shape ID must be preserved (GOLD_STAR=2)")
	Input.action_release(&"bell_tuck")
	await _step_frames(2)
	_assert(not player.has_swallowed_projectile and is_equal_approx(Engine.time_scale, 1.0), "Releasing LB must fire swallowed core & restore Engine.time_scale=1.0")
	for _i in range(80):
		await physics_frame
		if int(scene.get("d60_core_feeds_count")) >= 1:
			break
	_assert(int(scene.get("d60_core_feeds_count")) >= 1 and boss.get_slots_copy() == [BossFurnace.CORE_GOLD_STAR], "D-60 spat fuel core must load GOLD_STAR into furnace slot 1 (feeds=%d slots=%s)" % [int(scene.get("d60_core_feeds_count")), str(boss.get_slots_copy())])

	# 10. P2 55 HP 硬门槛 + P2 三同相 24 HP + 胜利暖灯 + R 秒重打
	scene.call("reset_fight")
	boss.set_physics_process(true)
	await _step_frames(2)
	boss.hp = 60
	boss.feed_core(BossFurnace.CORE_ORANGE_TRI)
	boss.feed_core(BossFurnace.CORE_ORANGE_TRI)
	boss.feed_core(BossFurnace.CORE_ORANGE_TRI)
	_assert(boss.hp == 55 and boss.phase == 2, "P1 hard phase gate must lock at 55 HP and enter P2 (hp=%d phase=%d)" % [boss.hp, boss.phase])
	_assert(not bool(scene.get("jaws_clamping")), "Phase-gate triple_same must wait for PHASE_TRANSITION end before clamping jaws")
	boss.set("_state_timer", 0.01)
	await _step_frames(5)
	_assert(bool(scene.get("jaws_clamping")) and boss.clamp_vulnerable_timer > 1.2, "Jaws must slam shut and open soft-armor window right after PHASE_TRANSITION")
	# P2 三同相: 14 + 10 = 24 HP
	boss.feed_core(BossFurnace.CORE_CYAN_HEX)
	boss.feed_core(BossFurnace.CORE_CYAN_HEX)
	boss.feed_core(BossFurnace.CORE_CYAN_HEX)
	_assert(boss.hp == 31, "P2 Triple-Same must deal 14+10=24 HP (55->31, got %d)" % boss.hp)

	# 击杀 → 暖灯归位
	boss.take_damage(99, Vector3.RIGHT, false, true, &"ultimate_shockwave")
	_assert(boss.is_defeated and boss.permanently_defeated and boss.state == BossFurnace.BossState.DEFEATED, "Victory must mark BossFurnace permanently defeated")

	# R 重置
	scene.call("reset_fight")
	await _step_frames(3)
	_assert(boss.hp == 110 and boss.phase == 1 and not boss.is_defeated and not boss.permanently_defeated, "R reset must restore 110 HP P1")
	_assert(not bool(scene.get("jaws_clamping")) and boss.get_slots_copy().is_empty(), "R reset must retract jaws & clear slots")
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale must stay 1.0 after reset")

	scene.queue_free()
	await process_frame

	if _failures.is_empty():
		print("FURNACE_SMOKE_PASS: ALL CHECKS PASSED (11 · 三色夹炉 Boss · C-01 曜枢分选炉)")
		quit(0)
	else:
		print("FURNACE_SMOKE_FAIL: %d failures" % _failures.size())
		quit(1)
