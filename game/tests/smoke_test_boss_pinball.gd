extends SceneTree

## F6「38×22m 双层弹球试航大厅 · 40 机关 · 100 HP 8 招 Boss」Headless 冒烟测试
## 运行方式：
## /opt/homebrew/bin/godot --headless --path /Users/tgeng/dev/eevo/game --script res://tests/smoke_test_boss_pinball.gd

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("PINBALL SMOKE FAIL: " + msg)


func _init() -> void:
	call_deferred("_run_checks")


func _clear_inputs() -> void:
	for a in [&"move_left", &"move_right", &"move_up", &"move_down", &"jump_glide", &"iron_ball", &"bell_tuck", &"dash_jet", &"chime", &"attack", &"ultimate", &"tether_magnet"]:
		if InputMap.has_action(a):
			Input.action_release(a)


func _find_brittle_structural_walls(node: Node, out_names: Array[String]) -> void:
	# 仅排查 Arena 外框与承重结构中的脆壁（允许 PinballParts/BrittleGlass 下 2 块金库护壁）
	if node is WallSurface and (node as WallSurface).surface_kind == WallSurface.SurfaceKind.BRITTLE:
		out_names.append(String(node.get_path()))
	for c in node.get_children():
		_find_brittle_structural_walls(c, out_names)


func _run_checks() -> void:
	# 0. F5 与 F6 共存注册
	var switcher := root.get_node_or_null("SceneSwitcher")
	_assert(switcher != null and switcher.SCENE_MAP.get(KEY_F5, "") == "res://scenes/proto_boss_beetle.tscn", "F5 must remain proto_boss_beetle.tscn")
	_assert(switcher != null and switcher.SCENE_MAP.get(KEY_F6, "") == "res://scenes/proto_boss_pinball_whitebox.tscn", "F6 must point to proto_boss_pinball_whitebox.tscn")

	var packed := load("res://scenes/proto_boss_pinball_whitebox.tscn") as PackedScene
	_assert(packed != null, "proto_boss_pinball_whitebox.tscn failed to load")
	if packed == null:
		quit(1)
		return

	var scene := packed.instantiate()
	root.add_child(scene)
	for _i in range(4):
		await physics_frame

	var player := scene.get_node_or_null("EevoPlayer") as EevoPlayer
	var boss := scene.get_node_or_null("BossPinballBeetle") as BossPinballBeetle
	var audio := scene.get_node_or_null("AudioChime") as AudioChime
	var cam := scene.get_node_or_null("Camera3D") as Camera3D
	_assert(player != null and boss != null and audio != null and cam != null, "Core F6 nodes missing")
	var boss_node: Node = boss
	_assert(not (boss_node is TestEnemy), "BossPinballBeetle must NOT extend TestEnemy")

	# 0b. 严禁拨板 Flippers，Y 键正常敲钟！
	_assert(scene.get_node_or_null("PinballParts/FlipperL") == null, "FlipperL MUST be removed")
	_assert(scene.get_node_or_null("PinballParts/FlipperR") == null, "FlipperR MUST be removed")
	_assert(not player.flipper_override_active, "F6 must leave player.flipper_override_active = false so Y rings bell")
	_assert(is_equal_approx(cam.fov, 42.0), "Camera fov must be 42 deg")
	_assert(get_nodes_in_group(&"spike_hazards").is_empty(), "F6 arena must have zero spikes (D-40)")

	Input.action_press(&"chime")
	await physics_frame
	Input.action_release(&"chime")
	_assert(player.is_chiming, "Pressing Y in F6 must ring bell normally")
	player.stop_chime(true)

	# 1. ★ 38×22m 承重边界全 SOLID(0)、厚 >= 1.5m、零 BRITTLE 承重墙！
	for wname in ["Floor", "Ceiling", "LeftWall", "RightWall"]:
		var ws := scene.get_node_or_null("Arena/" + wname) as WallSurface
		_assert(ws != null and ws.surface_kind == WallSurface.SurfaceKind.SOLID, wname + " MUST be SOLID (0)")
		var w := scene.get_node_or_null("Arena/" + wname + "/CollisionShape3D") as CollisionShape3D
		_assert(w != null and w.shape is BoxShape3D, wname + " collider missing")
		var bs := (w.shape as BoxShape3D).size
		if wname == "Floor" or wname == "Ceiling":
			_assert(bs.y >= 1.5 and bs.x >= 38.0, wname + " must be >= 38m wide and >= 1.5m thick (got %s)" % str(bs))
		else:
			_assert(bs.x >= 1.5 and bs.y >= 22.0, wname + " must be >= 22m tall and >= 1.5m thick (got %s)" % str(bs))
	var arena_brittle: Array[String] = []
	_find_brittle_structural_walls(scene.get_node("Arena"), arena_brittle)
	_assert(arena_brittle.is_empty(), "Arena structural walls must contain ZERO BRITTLE walls (found %s)" % str(arena_brittle))

	# 1b. ★ 机关总数 >= 36（实装 40 个）且包含全 10 大类模块 + 4 能量珠 + 2 高处跳台！
	var counts: Dictionary = scene.call("get_interactive_organ_counts")
	var total_organs: int = int(scene.call("get_total_interactive_organs"))
	_assert(total_organs >= 36, "Must have >= 36 interactive organs (got %d: %s)" % [total_organs, str(counts)])
	_assert(int(counts["bumpers"]) == 10, "Must have 10 copper bumpers")
	_assert(int(counts["deflectors"]) == 4, "Must have 4 angled deflectors")
	_assert(int(counts["slingshots"]) == 2, "Must have 2 triangle slingshots")
	_assert(int(counts["player_springs"]) == 2, "Must have 2 celadon player-only springs")
	_assert(int(counts["boss_targets"]) == 4, "Must have 4 boss-only armor targets")
	_assert(int(counts["spinners"]) == 6, "Must have 6 high-speed spinners")
	_assert(int(counts["drop_targets"]) == 4, "Must have 4 drop targets")
	_assert(int(counts["brittle_glass"]) == 2, "Must have 2 BRITTLE vault glass shields")
	_assert(int(counts["vent_geysers"]) == 2, "Must have 2 vent geysers")
	_assert(int(counts["spring_pads"]) == 1, "Must have 1 center soft spring pad")
	_assert(int(counts["jackpot_bell"]) == 1, "Must have 1 giant JACKPOT bell")
	_assert(int(counts["mini_bells"]) == 2, "Must have 2 companion mini bells")
	_assert(int(counts["rail_cannons"]) == 3, "Must have 3 pinball rail cannons")
	_assert(scene.get_node("PinballParts/VaultOrbs").get_child_count() == 4, "Vaults must hide 4 energy orbs")
	_assert(scene.get_node("PinballParts/OneWayPlatforms").get_child_count() == 2, "Must have 2 elevated one-way steel platforms")

	# 1c. 静止 30 物理帧稳站地板 + IRON_BALL 28 m/s 猛砸 Floor 绝不破底穿落
	boss._enter_state(BossPinballBeetle.BossState.DORMANT, 0.0)
	player.reset_for_playground(Vector3(-8.4, 0.85, 0.0))
	boss.global_position = Vector3(8.4, 0.0, 0.0)
	for _f in range(30):
		await physics_frame
	_assert(player.global_position.y >= 0.0 and player.is_on_floor(), "Player must stand stably on floor")
	_assert(boss.global_position.y >= 0.0 and boss.global_position.y <= 0.1, "Boss must stand stably on floor")

	var floor_ws := scene.get_node("Arena/Floor") as WallSurface
	player.reset_for_playground(Vector3(-8.4, 4.0, 0.0))
	player.normal_energy = 100.0
	player.energy_exhausted = false
	Input.action_press(&"iron_ball")
	await physics_frame
	player.velocity = Vector3(0.0, -28.0, 0.0)
	for _f in range(18):
		await physics_frame
	Input.action_release(&"iron_ball")
	await physics_frame
	_assert(not floor_ws.is_broken and player.global_position.y >= 0.0, "Floor must resist 28 m/s IRON_BALL slam")

	# 2. ★ Boss 100 HP (50+50) & 连续 10 招样本：重冲绝不连续出现且占比 <= 40%！
	boss.force_retry_reset()
	_assert(boss.max_hp == 100 and BossPinballBeetle.PHASE_2_THRESHOLD == 50, "Boss must be 100 HP (50+50 hard lock)")
	var sample_moves: Array[StringName] = []
	var heavy_count: int = 0
	var prev_was_heavy: bool = false
	var consecutive_heavy: bool = false
	for _m in range(10):
		var mv: StringName = boss._pick_next_attack()
		sample_moves.append(mv)
		var is_h: bool = mv in BossPinballBeetle.HEAVY_MOVE_NAMES
		if is_h:
			heavy_count += 1
			if prev_was_heavy:
				consecutive_heavy = true
		prev_was_heavy = is_h
	_assert(not consecutive_heavy, "Heavy charges must NEVER occur consecutively (got %s)" % str(sample_moves))
	_assert(heavy_count <= 4, "Heavy charge ratio in 10-move sample must be <= 40%% (got %d/10: %s)" % [heavy_count, str(sample_moves)])

	# 额外核验全 12 拍周期覆盖全部 8 招
	boss.force_retry_reset()
	var seen_moves: Dictionary = {}
	for _m in range(12):
		seen_moves[boss._pick_next_attack()] = true
	_assert(seen_moves.size() == 8, "12-move cycle must cover all 8 distinct moves (got %d: %s)" % [seen_moves.size(), str(seen_moves.keys())])

	# 3. ★ X/J 普通攻击伤害规则：散热/晕眩/背击 2 HP，正面擦击 1 HP，直立 B/F 0 伤，散热/晕眩 B/F 限 1 次 5 HP！
	boss.force_retry_reset()
	boss.global_position = Vector3(4.0, 0.0, 0.0)
	boss._facing = -1.0 # 朝左
	# 3a. COOLING_VENT → X/J 得 2 HP
	boss._enter_state(BossPinballBeetle.BossState.COOLING_VENT, 2.4)
	player.global_position = Vector3(2.0, 0.85, 0.0)
	var vent_hit: bool = boss.take_damage(1, Vector3.RIGHT, false, true, &"whip")
	_assert(vent_hit and boss.hp == 98, "X/J hitting COOLING_VENT must deal 2 HP (100->98, got %d)" % boss.hp)
	# 3b. 正面 PATROL 硬砍 → 1 HP 轻伤
	boss._enter_state(BossPinballBeetle.BossState.PATROL, 1.0)
	player.global_position = Vector3(2.0, 0.85, 0.0)
	var front_hit: bool = boss.take_damage(1, Vector3.RIGHT, false, true, &"whip")
	_assert(front_hit and boss.hp == 97, "X/J hitting front PATROL must deal 1 HP chip dmg (98->97, got %d)" % boss.hp)
	# 3c. 背击 PATROL → 2 HP 全额伤
	player.global_position = Vector3(6.2, 0.85, 0.0)
	var back_hit: bool = boss.take_damage(1, Vector3.LEFT, false, true, &"whip")
	_assert(back_hit and boss.hp == 95, "X/J backstab must deal 2 HP (97->95, got %d)" % boss.hp)
	# 3d. 直立光滑铜笠拒绝纯 B/F（0 伤弹开）
	var reject_ok: bool = boss.take_damage(2, Vector3.DOWN, true, true, &"iron_ball")
	var rej_v: Vector3 = boss.get_rejected_heavy_bounce_vel()
	_assert(not reject_ok and boss.hp == 95 and is_equal_approx(absf(rej_v.x), 10.0) and is_equal_approx(rej_v.y, 11.0), "Smooth copper cap must reject upright B/F with 0 dmg")
	# 3e. COOLING_VENT 允许限 1 次 B/F 5 HP
	boss._enter_state(BossPinballBeetle.BossState.COOLING_VENT, 2.0)
	_assert(boss.take_damage(2, Vector3.DOWN, true, true, &"iron_ball") and not boss.take_damage(2, Vector3.DOWN, true, true, &"iron_ball") and boss.hp == 90, "COOLING_VENT accepts exactly 1 B/F slam for 5 HP (95->90)")

	# 4. ★ TAIL_SWEEP_LIGHT 闪黄光第 1 帧就全程可被 0 耗蓝轻 LB 弹反震晕 1.1s！
	boss.force_retry_reset()
	player.reset_for_playground(Vector3(1.5, 0.85, 0.0))
	player.normal_energy = 0.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = true
	boss.global_position = Vector3(3.2, 0.0, 0.0)
	boss._start_tail_sweep_telegraph()
	_assert(boss.attack_weight == &"light", "TAIL_SWEEP_LIGHT must be &'light'")
	_assert(boss.is_parryable and boss.is_telegraphing, "TAIL_SWEEP_LIGHT must be parryable & telegraphing on frame 1")
	Input.action_press(&"bell_tuck")
	await physics_frame
	Input.action_release(&"bell_tuck")
	_assert(boss.state == BossPinballBeetle.BossState.STUN_FLIPPED and boss.stun_timer >= 1.0, "0-energy light LB on frame 1 must parry TAIL_SWEEP_LIGHT and stun >= 1.0s (got state=%s, stun=%.2f)" % [str(boss.state), boss.stun_timer])
	_assert(is_equal_approx(player.normal_energy, 100.0) and not player.energy_exhausted, "Light LB parry success must refill energy and clear exhaustion")
	_assert(is_zero_approx(player._parry_whiff_recovery_timer) and is_zero_approx(player._parry_cooldown_timer), "Exact light parry success must have ZERO whiff recovery and cooldown")

	# 4b. ★ 弹反失败短后摇验证（轻 0.16s / 重 0.24s 禁攻/禁再弹反/禁跳/禁冲；点按早松也要走完 0.28s 窗再进后摇！）
	_clear_inputs()
	scene._hitstop_gen += 1
	scene._hitstop_active = false
	Engine.time_scale = 1.0
	boss._enter_state(BossPinballBeetle.BossState.DORMANT, 0.0)
	boss.global_position = Vector3(14.0, 0.0, 0.0)
	player.reset_for_playground(Vector3(-8.4, 0.65, 0.0))
	player.normal_energy = 100.0
	player.energy_exhausted = false
	for _f in range(4):
		await physics_frame
	Input.action_press(&"bell_tuck")
	await physics_frame
	Input.action_release(&"bell_tuck")
	await physics_frame
	_assert(player._parry_window_timer > 0.0 and is_zero_approx(player._parry_whiff_recovery_timer), "Early release of light LB must finish 0.28s window before whiff recovery")
	for _f in range(20):
		await physics_frame
		if player._parry_whiff_recovery_timer > 0.0:
			break
	_assert(player._parry_whiff_recovery_timer > 0.10 and player._parry_whiff_recovery_timer <= EevoPlayer.LIGHT_PARRY_WHIFF_RECOVERY + 0.01, "Light parry whiff must enter ~0.16s recovery (got %.3f)" % player._parry_whiff_recovery_timer)
	# 后摇期间按 LB / X / A / RB 全部被拦截
	player._attack_cooldown = 0.0
	Input.action_press(&"bell_tuck")
	Input.action_press(&"attack")
	Input.action_press(&"jump_glide")
	Input.action_press(&"dash_jet")
	await physics_frame
	_assert(player._parry_window_timer <= 0.0, "Whiff recovery must block re-opening parry window")
	_assert(is_zero_approx(player._attack_cooldown), "Whiff recovery must block X/J whip attack")
	_assert(player.velocity.y <= 0.1, "Whiff recovery must block jumping")
	_assert(not player._continuous_jet_active and player._dash_timer <= 0.0, "Whiff recovery must block dash/jet")
	_clear_inputs()
	for _f in range(16):
		await physics_frame
	_assert(is_zero_approx(player._parry_whiff_recovery_timer), "Light parry whiff recovery must expire cleanly")
	# 后摇结束后立即恢复进攻与再弹反能力
	Input.action_press(&"attack")
	await physics_frame
	Input.action_release(&"attack")
	_assert(player._attack_cooldown > 0.0, "X/J whip must work again right after whiff recovery ends")

	# 重钟 B+LB 空挥失败 → 0.24s 后摇
	player.reset_for_playground(Vector3(-8.4, 0.65, 0.0))
	player.normal_energy = 100.0
	Input.action_press(&"iron_ball")
	Input.action_press(&"bell_tuck")
	await physics_frame
	Input.action_release(&"bell_tuck")
	for _f in range(22):
		await physics_frame
		if player._parry_whiff_recovery_timer > 0.0:
			break
	Input.action_release(&"iron_ball")
	_assert(player._parry_whiff_recovery_timer > 0.18 and player._parry_whiff_recovery_timer <= EevoPlayer.HEAVY_PARRY_WHIFF_RECOVERY + 0.01, "Heavy parry whiff must enter ~0.24s recovery (got %.3f)" % player._parry_whiff_recovery_timer)
	_clear_inputs()
	for _f in range(20):
		await physics_frame
	_assert(is_zero_approx(player._parry_whiff_recovery_timer), "Heavy parry whiff recovery must expire cleanly")

	# 5. RIVET_BARRAGE (3/4 颗水平错层 y∈[0.90,1.25] 可吞火星弹) & 站立 y=0.85 轻 LB 稳吞进真时停 & HOP_SHOCKWAVE (2 条贴地金波)
	for p in get_nodes_in_group(&"enemy_projectiles"):
		p.queue_free()
	boss.force_retry_reset()
	boss.global_position = Vector3(4.0, 0.0, 0.0)
	player.reset_for_playground(Vector3(1.5, 0.85, 0.0))
	boss._start_rivet_telegraph()
	boss._state_timer = 0.01
	boss._process_rivet_telegraph(0.02)
	for _s in range(6):
		boss._process_rivet_fire(0.24)
	_assert(boss.last_rivets_fired == 3, "P1 RIVET_BARRAGE must fire 3 swallowable rivets (got %d)" % boss.last_rivets_fired)
	for p in get_nodes_in_group(&"enemy_projectiles"):
		var py: float = (p as Node3D).global_position.y
		var pvy: float = float(p.get("velocity").y)
		_assert(bool(p.get("can_swallow")) == true, "All P1 barrage rivets must have can_swallow == true")
		_assert(py >= 0.89 and py <= 1.26 and absf(pvy) <= 0.01, "P1 rivet must fly flat at y∈[0.90,1.25] (got y=%.2f, vy=%.2f)" % [py, pvy])

	# 用刚发出的真实 P1 火星弹测站立 y=0.85 轻 LB 稳吞进真时停且同波其余弹不偷血！
	var real_rivets := get_nodes_in_group(&"enemy_projectiles")
	_assert(not real_rivets.is_empty(), "Expected live P1 barrage rivets for swallow check")
	if not real_rivets.is_empty():
		var sample_rivet := real_rivets[0] as EnemyProjectile
		Engine.time_scale = 1.0
		_clear_inputs()
		player.reset_for_playground(Vector3(sample_rivet.global_position.x - 0.5, 0.85, 0.0))
		player.hp = 5
		Input.action_press(&"bell_tuck")
		await physics_frame
		if is_instance_valid(sample_rivet):
			sample_rivet.global_position = Vector3(player.global_position.x + 0.15, sample_rivet.global_position.y, 0.0)
		await physics_frame
		await physics_frame
		Input.action_release(&"bell_tuck")
		_assert(player.has_swallowed_projectile and is_equal_approx(Engine.time_scale, 0.0), "Standing player (y=0.85) light LB must stably swallow live P1 rivet into true time-freeze")
		_assert(player.hp == 5, "Parry swallow in 3-rivet volley must NOT lose HP to adjacent rivets (got %d)" % player.hp)
		player._clear_swallow_state()
		Engine.time_scale = 1.0
	for p in get_nodes_in_group(&"enemy_projectiles"):
		p.queue_free()

	boss.phase = 2
	boss._start_rivet_telegraph()
	boss._state_timer = 0.01
	boss._process_rivet_telegraph(0.02)
	for _s in range(8):
		boss._process_rivet_fire(0.24)
	_assert(boss.last_rivets_fired == 4, "P2 RIVET_BARRAGE must fire 4 swallowable rivets (got %d)" % boss.last_rivets_fired)
	for p in get_nodes_in_group(&"enemy_projectiles"):
		var py2: float = (p as Node3D).global_position.y
		var pvy2: float = float(p.get("velocity").y)
		_assert(bool(p.get("can_swallow")) == true, "All P2 barrage rivets must have can_swallow == true")
		_assert(py2 >= 0.89 and py2 <= 1.26 and absf(pvy2) <= 0.01, "P2 rivet must fly flat at y∈[0.90,1.25] (got y=%.2f, vy=%.2f)" % [py2, pvy2])
		p.queue_free()

	boss.force_retry_reset()
	boss._spawn_ground_waves()
	_assert(boss.last_shockwaves_spawned == 2, "HOP_SHOCKWAVE must spawn 2 BossGroundWaves")
	for p in get_nodes_in_group(&"enemy_projectiles"):
		p.queue_free()

	# 6. ★ D-87 弹反总规（地波无视轻/重弹反扣 1 HP；炮弹仅轻 LB 捕获，重 B+LB 震碎不吞弹）+ D-60 吞弹真时停 + 短保护帧（0.08s 仍须连弹 3 次！）+ 默认瞄准 Boss 与 ±18° 辅助瞄准 + 反吐 4 HP 直伤 + 0.8s 短晕（绝不进 pinball_vulnerable！）
	Engine.time_scale = 1.0
	_clear_inputs()
	boss.global_position = Vector3(8.0, 2.0, 0.0)
	player.reset_for_playground(Vector3(-4.0, 0.85, 0.0))
	player.facing = -1.0 # 故意背对 Boss，验证无方向键默认自动锁向 Boss！
	var d87_wave := BossGroundWave.new()
	scene.add_child(d87_wave)
	d87_wave.setup_wave(-1.0, 8.5, boss, -19.0, 19.0)
	_assert(not d87_wave.can_parry and not d87_wave.can_swallow, "D-87: BossGroundWave must be unparryable & unswallowable")
	player.hp = 5
	player._invuln_timer = 0.0
	player._parry_window_timer = 0.24
	player._parry_tier = &"light"
	_assert(player.receive_projectile(d87_wave) == "hit" and player.hp == 4, "D-87: BossGroundWave must ignore LIGHT parry and deal 1 HP hit")
	player.hp = 5
	player._invuln_timer = 0.0
	player._parry_window_timer = 0.24
	player._parry_tier = &"heavy"
	_assert(player.receive_projectile(d87_wave) == "hit" and player.hp == 4, "D-87: BossGroundWave must ignore HEAVY parry and deal 1 HP hit")
	d87_wave.queue_free()
	# 等待地波受伤 hitstop (0.04s -> time_scale=0.08) 结束后再严格校验重钟拒捕不触发时停
	await create_timer(0.10, true, false, true).timeout
	Engine.time_scale = 1.0

	player.hp = 5
	player._invuln_timer = 0.0
	player.normal_energy = 30.0
	player.overcharge_energy = 0.0
	player._parry_window_timer = 0.24
	player._parry_tier = &"heavy"
	var test_proj := EnemyProjectile.new()
	test_proj.can_swallow = true
	test_proj.velocity = Vector3(-9.0, 0.0, 0.0)
	var heavy_reject_res: String = player.receive_projectile(test_proj)
	_assert(heavy_reject_res == "blocked" and not player.has_swallowed_projectile and is_equal_approx(Engine.time_scale, 1.0), "D-87: Heavy parry (B+LB) must NOT capture swallowable projectile")
	_assert(player.hp == 5 and is_equal_approx(player.overcharge_energy, 0.0) and is_equal_approx(player.normal_energy, 30.0), "D-87: Heavy parry block must deal 0 HP dmg and grant NO refill/overcharge")

	player._parry_window_timer = 0.24
	player._parry_tier = &"light"
	var swallow_res: String = player.receive_projectile(test_proj)
	test_proj.free()
	_assert(swallow_res == "parried" and player.has_swallowed_projectile and is_equal_approx(Engine.time_scale, 0.0), "D-60 swallow with LIGHT parry must freeze time_scale == 0.0")
	_assert(player._invuln_timer <= 0.10, "Parry success i-frames must stay short (<= 0.10s) so 3-shot volleys require 3 parries (got %.2f)" % player._invuln_timer)
	var auto_aim: Vector3 = player._get_swallow_aim_dir()
	var expect_dir: Vector3 = (boss.get_hit_center() - player.global_position).normalized()
	_assert(auto_aim.dot(expect_dir) >= 0.99, "Default swallow aim with no input must target Boss (dot=%.3f)" % auto_aim.dot(expect_dir))
	var off_aim: Vector3 = player._resolve_swallow_aim_dir(Vector2(expect_dir.x, expect_dir.y).rotated(deg_to_rad(12.0)))
	_assert(off_aim.dot(expect_dir) >= 0.99, "Manual swallow aim within 18 deg must softly magnetize onto Boss (dot=%.3f)" % off_aim.dot(expect_dir))
	var far_aim: Vector3 = player._resolve_swallow_aim_dir(Vector2(0.0, 1.0))
	_assert(far_aim.dot(Vector3.UP) >= 0.99, "Manual swallow aim outside 18 deg must keep exact manual direction")
	player._tick_swallow_freeze(EevoPlayer.SWALLOW_AIM_DURATION * 0.5)
	_assert(player.get_swallow_arrow_ratio() >= 0.40 and player.get_swallow_arrow_ratio() <= 0.60, "D-60 arrow must shrink linearly")
	player._tick_swallow_freeze(EevoPlayer.SWALLOW_AIM_DURATION * 0.6)
	_assert(not player.has_swallowed_projectile and is_equal_approx(Engine.time_scale, 1.0), "D-60 timeout must unfreeze to 1.0")
	for p in get_nodes_in_group(&"enemy_projectiles"):
		p.queue_free()

	boss.force_retry_reset()
	var sw_ok: bool = boss.take_damage(3, Vector3.RIGHT, true, true, &"swallow_shot")
	_assert(sw_ok and boss.hp == 96 and not boss.is_pinball_vulnerable() and boss.state == BossPinballBeetle.BossState.STUN_FLIPPED and is_equal_approx(boss.stun_timer, 0.80), "D-60 swallow_shot must deal 4 HP + 0.8s stun WITHOUT pinball_vulnerable")
	boss.force_retry_reset()
	var ult_ok: bool = boss.take_damage(3, Vector3.RIGHT, true, true, &"ultimate_shockwave")
	_assert(ult_ok and boss.hp == 97 and not boss.is_pinball_vulnerable(), "LT ultimate must deal direct dmg WITHOUT pinball_vulnerable")

	# 7. ★ 对称规则：未按 B 不弹 / 静止按 B 也不弹（蓝垫、撞柱、三角板、青瓷板、橙墙）/ 有初速度按 B 才弹；蒸汽喷口主动喷风仍可用
	_clear_inputs()
	player.exit_pinball_rally()
	player.reset_for_playground(Vector3(-12.6, 11.8, 0.0))
	player.velocity = Vector3(1.0, 0.0, 0.0)
	player.normal_energy = 20.0
	scene.call("_check_bumpers")
	_assert(is_equal_approx(player.velocity.x, 1.0) and is_equal_approx(player.normal_energy, 20.0), "Player NOT holding B must NOT bounce off bumpers")
	player.global_position = Vector3(-18.5, 7.0, 0.0)
	player.velocity = Vector3.ZERO
	scene.call("_check_player_spring_walls")
	_assert(is_equal_approx(player.velocity.x, 0.0), "Player NOT holding B must NOT bounce off celadon spring wall")
	player.global_position = Vector3(-9.5, 0.6, 0.0)
	player.velocity = Vector3.ZERO
	scene.call("_check_vents_and_spring_pad")
	_assert(is_equal_approx(player.velocity.y, 0.0), "Player NOT holding B must NOT launch off vent geyser")

	# 7a. 静止站在蓝垫 SpringPad 上按住 B 跑 10 物理帧 → 纹丝不动，绝不弹起！
	boss._enter_state(BossPinballBeetle.BossState.DORMANT, 0.0)
	boss.global_position = Vector3(14.0, 0.0, 0.0)
	player.reset_for_playground(Vector3(0.0, 0.65, 0.0))
	player.velocity = Vector3.ZERO
	player.normal_energy = 100.0
	player.energy_exhausted = false
	Input.action_press(&"iron_ball")
	for _f in range(10):
		await physics_frame
	_assert(player.global_position.y <= 0.85 and player.velocity.y <= 0.5, "Stationary player holding B on SpringPad for 10 frames must NOT bounce (y=%.2f, vy=%.2f)" % [player.global_position.y, player.velocity.y])

	# 7b. 静止站在撞柱 / 三角板 / 青瓷板 / 橙墙边按住 B（vel = 0 / 慢速 2.0）→ 不被弹飞！
	player.global_position = Vector3(-12.6, 11.8, 0.0)
	player.velocity = Vector3.ZERO
	player.normal_energy = 20.0
	scene._bumper_player_cd[0] = 0.0
	_assert(not bool(scene.call("apply_bumper_hit_to_player", 0, Vector3.UP)) and is_equal_approx(player.velocity.length(), 0.0) and is_equal_approx(player.normal_energy, 20.0), "Stationary player holding B must NOT bounce off bumper")
	player.global_position = Vector3(-10.2, 5.9, 0.0)
	player.velocity = Vector3.ZERO
	scene._slingshot_player_cd[0] = 0.0
	_assert(not bool(scene.call("apply_slingshot_hit_to_player", 0)) and is_equal_approx(player.velocity.length(), 0.0), "Stationary player holding B must NOT bounce off slingshot")
	player.global_position = Vector3(-18.5, 7.0, 0.0)
	player.velocity = Vector3.ZERO
	scene._player_spring_cd[0] = 0.0
	_assert(not bool(scene.call("apply_player_spring_wall_hit", 0)) and is_equal_approx(player.velocity.length(), 0.0), "Stationary player holding B must NOT bounce off celadon spring wall")
	var defl_l := scene.get_node("PinballParts/Deflectors/DeflectorTopL") as WallSurface
	player.current_state = EevoPlayer.MoveState.IRON_BALL
	player._last_bounce_wall = null
	player._bounce_same_wall_cd = 0.0
	_assert(not player._resolve_single_collision(defl_l, Vector3(0.707, -0.707, 0.0), defl_l.global_position, Vector3(-2.0, 0.0, 0.0), 0.0), "Slow iron ball (2.0 m/s) must NOT bounce off ORANGE_BOUNCE deflector")

	# 7c. 从高处落向蓝垫（vy = -8.0）并按住 B → 正常弹起 vy >= 14.0 且 +15 蓝！
	player.global_position = Vector3(0.0, 0.85, 0.0)
	player.velocity = Vector3(0.0, -8.0, 0.0)
	player.normal_energy = 20.0
	scene._spring_cd_player = 0.0
	scene.call("_check_vents_and_spring_pad")
	_assert(player.velocity.y >= 14.0 and is_equal_approx(player.normal_energy, 35.0), "Falling onto SpringPad (vy=-8.0) while holding B MUST bounce vy>=14.0 and +15 blue (vy=%.2f, e=%.1f)" % [player.velocity.y, player.normal_energy])

	# 7d. 有真实初速度（vy = -8.0）按住 B → 撞柱 / 青瓷板正常弹起；主动蒸汽喷口坐着（vel = 0）按 B 仍能喷飞！
	player.global_position = Vector3(-12.6, 11.8, 0.0)
	player.velocity = Vector3(0.0, -8.0, 0.0)
	player.normal_energy = 20.0
	scene._bumper_player_cd[0] = 0.0
	_assert(bool(scene.call("apply_bumper_hit_to_player", 0, Vector3.UP)) and is_equal_approx(player.normal_energy, 30.0), "Player holding B with initial speed MUST bounce off bumper (+10 blue)")
	scene._player_spring_cd[0] = 0.0
	_assert(bool(scene.call("apply_player_spring_wall_hit", 0)) and is_equal_approx(player.normal_energy, 65.0) and absf(player.velocity.length() - 26.0) < 0.25, "Player holding B with initial speed MUST bounce off celadon wall at 26 m/s (+35 blue)")
	player.global_position = Vector3(-9.5, 0.6, 0.0)
	player.velocity = Vector3.ZERO
	scene._vent_player_cd[0] = 0.0
	scene.call("_check_vents_and_spring_pad")
	_assert(player.velocity.y >= 26.0, "Player holding B sitting on active vent geyser (vel=0) MUST still launch upward (vy=26.5)")
	Input.action_release(&"iron_ball")

	# 主动冲刺穿透机关 0 伤 & 非弹射态全 0 伤
	boss.force_retry_reset()
	scene.bumper_hits_this_wave = 0
	boss.global_position = Vector3(0.0, 9.0 - BossPinballBeetle.HIT_CENTER_OFFSET_Y, 0.0)
	boss._enter_state(BossPinballBeetle.BossState.HEAVY_CHARGE, 1.0)
	boss.velocity = Vector3(25.0, 0.0, 0.0)
	scene.call("_check_bumpers")
	_assert(boss.hp == 100 and scene.bumper_hits_this_wave == 0 and is_equal_approx(boss.velocity.x, 25.0), "Active HEAVY_CHARGE must pierce straight through bumpers with 0 dmg")

	boss._enter_state(BossPinballBeetle.BossState.PATROL, 1.0)
	_assert(not bool(scene.call("apply_bumper_hit_to_boss", 0, Vector3.UP)), "Non-vulnerable Boss rejected by bumper")
	_assert(not bool(scene.call("apply_slingshot_hit_to_boss", 0)), "Non-vulnerable Boss rejected by slingshot")
	_assert(not bool(scene.call("apply_boss_target_hit", 0)), "Non-vulnerable Boss rejected by armor target")
	_assert(not bool(scene.call("trigger_mini_bell", 0)), "Non-vulnerable Boss rejected by mini bell")
	_assert(not bool(scene.call("trigger_boss_jackpot")), "Non-vulnerable Boss rejected by JACKPOT bell")
	_assert(boss.hp == 100, "Non-vulnerable Boss must take 0 dmg across all organs")

	# 8. ★ B+LB 开启 pinball_vulnerable + 动态拉远全景（z≈35.0）+ 滞回防抖 + 伴鸣钟 + 4灯靶升倍 + 单波 18 HP 封顶！
	boss.force_retry_reset()
	player.reset_for_playground(Vector3(-4.0, 0.85, 0.0))
	boss.global_position = Vector3(2.0, 4.0, 0.0)
	boss._enter_state(BossPinballBeetle.BossState.AERIAL_DIVE, 1.0)
	boss.on_heavy_parried(player.global_position, Vector3(0.6, 0.8, 0.0).normalized())
	_assert(boss.is_pinball_vulnerable(), "B+LB MUST enable pinball_vulnerable")
	for _f in range(36):
		scene.call("_update_camera", 0.016)
	_assert(cam.position.z >= 33.8 and scene.cam_panorama_active, "B+LB wave MUST zoom camera out to panorama z~35.0 (got %.2f)" % cam.position.z)

	# 结束弹射后验证 0.8s 滞回防抖不立刻弹回
	boss._end_pinball_wave_timeout()
	scene.call("_update_camera", 0.25)
	_assert(scene.cam_panorama_active and cam.position.z >= 33.8, "0.8s hysteresis must hold panorama after wave ends")
	for _f in range(110):
		scene.call("_update_camera", 0.016)
	_assert(not scene.cam_panorama_active and cam.position.z <= 25.5, "Camera must smoothly return near battle z=24.5 (got %.2f)" % cam.position.z)

	# 8a. ★ B+LB 进入狂欢态：按住 B 撞墙正常弹性反弹；松开 B 仅 1 物理帧立刻停弹且撞墙不再反弹，同时 Boss 仍保持可弹射态！
	_clear_inputs()
	boss.force_retry_reset()
	player.reset_for_playground(Vector3(-17.8, 3.0, 0.0))
	player.normal_energy = 100.0
	player.energy_exhausted = false
	boss.global_position = Vector3(2.0, 4.0, 0.0)
	boss._enter_state(BossPinballBeetle.BossState.AERIAL_DIVE, 1.0)
	Input.action_press(&"iron_ball")
	boss.on_heavy_parried(player.global_position, Vector3(0.6, 0.8, 0.0).normalized())
	_assert(player.is_pinball_rally_active() and boss.is_pinball_vulnerable(), "B+LB while holding B must activate both player rally and boss pinball_vulnerable")
	_assert(is_zero_approx(player._parry_whiff_recovery_timer) and is_zero_approx(player._parry_cooldown_timer), "Exact heavy parry success must have ZERO whiff recovery and cooldown")
	player.velocity = Vector3(-24.0, 0.0, 0.0)
	var left_wall := scene.get_node("Arena/LeftWall") as WallSurface
	player._last_bounce_wall = null
	player._bounce_same_wall_cd = 0.0
	var bounced_while_held: bool = player._resolve_single_collision(left_wall, Vector3(1.0, 0.0, 0.0), Vector3(-19.0, 3.0, 0.0), Vector3(-24.0, 0.0, 0.0), 0.0)
	_assert(bounced_while_held and player.velocity.x >= 12.0, "Holding B during rally must bounce elastically off LeftWall (got vx=%.2f)" % player.velocity.x)

	# 松开 B 仅 1 物理帧 → 立刻退出 _pinball_rally_active、速率压回 <= 10.5、撞墙不再高速反弹、Boss 仍继续乱弹！
	Input.action_release(&"iron_ball")
	await physics_frame
	_assert(not player.is_pinball_rally_active(), "Releasing B must exit pinball rally in 1 physics frame")
	_assert(player.velocity.length() <= 11.2, "Exiting rally must clamp speed smoothly near <= 10.5 (got %.2f)" % player.velocity.length())
	_assert(not bool(scene.call("is_player_bounceable")), "is_player_bounceable must immediately become false when B is released")
	_assert(boss.is_pinball_vulnerable(), "Boss MUST remain pinball_vulnerable when player releases B")
	player._last_bounce_wall = null
	player._bounce_same_wall_cd = 0.0
	player.velocity = Vector3(-10.0, 0.0, 0.0)
	var bounced_after_release: bool = player._resolve_single_collision(left_wall, Vector3(1.0, 0.0, 0.0), Vector3(-19.0, 3.0, 0.0), Vector3(-10.0, 0.0, 0.0), 0.0)
	_assert(not bounced_after_release and player.velocity.x <= 0.0, "After releasing B, player must NOT bounce elastically off walls")

	# 8b. 4 灯靶分级升倍 + 伴鸣小钟 4 HP + 单波 18 HP 封顶硬锁！
	boss.force_retry_reset()
	boss.on_heavy_parried(player.global_position, Vector3.UP)
	scene.target_lit.assign([false, false, false, false])
	scene.jackpot_boost_tier = 0
	scene.fever_timer = 0.0
	scene._target_boss_cd.assign([0.0, 0.0, 0.0, 0.0])
	_assert(bool(scene.call("apply_boss_target_hit", 0)) and scene.jackpot_boost_tier == 0 and boss.hp == 98, "Target 1 lit: -2 HP")
	_assert(bool(scene.call("apply_boss_target_hit", 1)) and scene.jackpot_boost_tier == 1 and boss.hp == 96, "Target 2 lit: boost tier 1 (12 HP/7s)")
	_assert(bool(scene.call("apply_boss_target_hit", 2)) and boss.hp == 94, "Target 3 lit: -2 HP")
	_assert(bool(scene.call("apply_boss_target_hit", 3)) and scene.jackpot_boost_tier == 2 and boss.hp == 92, "Target 4 lit: boost tier 2 (16 HP/8s)")
	# 已打 8 HP + 超级金钟 16 HP → 单波 18 HP 封顶 → 只扣 10 HP (92->82)，自动收势进 COOLING_VENT！
	scene.jackpot_cooldown_timer = 0.0
	_assert(bool(scene.call("trigger_boss_jackpot")) and boss.hp == 82 and boss.wave_damage_dealt == 18 and scene.last_jackpot_damage == 10, "Wave cap (18 HP) must clamp 8 + 16 down to 18 (92->82)")
	_assert(not boss.is_pinball_vulnerable() and boss.wave_cap_reached and boss.state == BossPinballBeetle.BossState.COOLING_VENT, "Reaching 18 HP cap must clear pinball_vulnerable and enter COOLING_VENT")
	_assert(is_equal_approx(scene.fever_timer, 8.0) and scene.last_jackpot_particle_count == 20, "Super Jackpot must trigger 8.0s fever & 20 gold flakes")

	# 全新波次伴鸣小钟 4 HP + 风车 1 HP（先清狂热；再验证狂热双倍 6 / 2！）+ 100→50 硬锁转 P2
	boss.force_retry_reset()
	boss.on_heavy_parried(player.global_position, Vector3.UP)
	scene.fever_timer = 0.0
	scene._mini_bell_cd.assign([0.0, 0.0])
	scene._spinner_boss_cd.assign([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	_assert(bool(scene.call("trigger_mini_bell", 0)) and boss.hp == 96, "Mini bell must deal 4 HP (100->96, got %d)" % boss.hp)
	_assert(bool(scene.call("trigger_spinner", 0, true)) and boss.hp == 95, "Spinner must deal 1 HP to vulnerable Boss (96->95, got %d)" % boss.hp)
	scene.fever_timer = 5.0
	_assert(bool(scene.call("trigger_mini_bell", 1)) and boss.hp == 89, "Fever mini bell must deal 6 HP (95->89, got %d)" % boss.hp)
	_assert(bool(scene.call("trigger_spinner", 1, true)) and boss.hp == 87, "Fever spinner must deal 2 HP (89->87, got %d)" % boss.hp)
	scene.fever_timer = 0.0

	boss.hp = 54
	boss.phase = 1
	boss.wave_damage_dealt = 0
	boss.wave_cap_reached = false
	boss.pinball_vulnerable = true
	boss.player_launched = true
	scene.jackpot_boost_tier = 0
	scene.jackpot_cooldown_timer = 0.0
	scene.call("trigger_boss_jackpot")
	_assert(boss.hp == 50 and boss.phase == 2 and not boss.is_pinball_vulnerable(), "Damage from 54 HP must HARD LOCK at 50 HP and enter P2 (50+50)")

	# 9. 4 枚坠落靶标（X/J 鞭击打倒，4/4 全倒奖 +1 爆槽 + 满蓝 + 脆玻璃金库破开 + 18s 倒计时）
	scene.call("full_retry_reset")
	player.reset_for_playground(Vector3(-16.2, 7.2, 0.0))
	player.facing = 1.0
	player._attack_cooldown = 0.0
	scene._prev_player_attack_cd = 0.0
	player._perform_whip_attack(Vector2.RIGHT)
	scene.call("_check_drop_targets")
	_assert(scene.drop_down[0], "X/J whip must knock down DropTarget_0")
	player.normal_energy = 10.0
	player.overcharge_energy = 0.0
	scene.call("knock_down_drop_target", 1, false)
	scene.call("knock_down_drop_target", 2, false)
	scene.call("knock_down_drop_target", 3, false)
	_assert(scene.drop_clear_count == 1 and is_equal_approx(player.normal_energy, 100.0) and player.overcharge_energy >= 99.0 and scene.drop_bonus_timer >= 17.5, "Clearing all 4 drop targets must grant full blue, +1 overcharge, and 18s reset timer")
	_assert(scene._brittle_walls[0].is_broken and scene._brittle_walls[1].is_broken, "Clearing all 4 drop targets must shatter both BRITTLE vault glass shields")

	# 10. 永久击败 + 脱战不复活 + R 秒重打复原 100/100 P1 与脆玻璃金库
	boss.phase = 2
	boss.hp = 3
	boss.on_heavy_parried(player.global_position, Vector3.UP)
	boss.apply_damage_with_phase_lock(10, &"jackpot")
	_assert(boss.is_defeated and boss.permanently_defeated and boss.hp == 0, "Defeating Boss must set permanently_defeated")
	scene.call("escape_reset")
	_assert(boss.is_defeated and boss.hp == 0, "escape_reset must NEVER resurrect defeated Boss")
	scene.call("full_retry_reset")
	_assert(not boss.is_defeated and boss.hp == 100 and boss.phase == 1 and not scene._brittle_walls[0].is_broken and not scene.drop_down[0], "R retry must restore 100/100 P1, brittle glass vaults, and drop targets")

	# 11. ★ 3 条「弹球长轨道 → 高空瞄准发射炮筒」完整链路验证！
	scene.call("full_retry_reset")
	var rail_l: PinballRailCannon = scene.call("get_rail_cannon_by_name", "RailCannon_L")
	var rail_r: PinballRailCannon = scene.call("get_rail_cannon_by_name", "RailCannon_R")
	var rail_top: PinballRailCannon = scene.call("get_rail_cannon_by_name", "RailCannon_Top")
	_assert(rail_l != null and rail_r != null and rail_top != null, "All 3 rail cannons (L/R/Top) must be mounted")
	var escape_pos: Vector3 = (scene.get_node("PinballParts/EscapeZone") as Node3D).global_position
	var jackpot_pos: Vector3 = (scene.get_node("PinballParts/JackpotBell") as Node3D).global_position
	var vault_l_pos: Vector3 = (scene.get_node("PinballParts/BrittleGlass/BrittleVaultL") as Node3D).global_position
	var vault_r_pos: Vector3 = (scene.get_node("PinballParts/BrittleGlass/BrittleVaultR") as Node3D).global_position
	_assert(rail_l.get_muzzle_pos().distance_to(escape_pos) >= 3.5, "RailCannon_L muzzle must stay clear of EscapeZone")
	_assert(rail_l.get_muzzle_pos().distance_to(vault_l_pos) >= 3.5, "RailCannon_L muzzle must stay clear of BrittleVaultL")
	_assert(rail_r.get_muzzle_pos().distance_to(vault_r_pos) >= 3.5, "RailCannon_R muzzle must stay clear of BrittleVaultR")
	_assert(rail_top.get_muzzle_pos().distance_to(jackpot_pos) >= 2.2, "RailCannon_Top muzzle must stay clear of JackpotBell")
	_assert(rail_l.get_entry_pos().distance_to(rail_r.get_entry_pos()) >= 10.0, "Rail cannon entries must be well separated")
	_assert(rail_l.get_muzzle_pos().distance_to(rail_top.get_muzzle_pos()) >= 6.0, "Rail cannon muzzles must be well separated")

	# 11a. 进入 RailCannon_L → ROLLING 追光亮起且无敌 → 抵达炮口真时停 time_scale == 0.0 + 箭头缩至 0.4~0.6 → 轰 Boss 10 HP + 1.2s 短晕 + 不进 pinball_vulnerable + 冷却！
	_clear_inputs()
	boss._enter_state(BossPinballBeetle.BossState.DORMANT, 0.0)
	boss.global_position = Vector3(-11.2, 5.2, 0.0)
	player.reset_for_playground(rail_l.get_entry_pos())
	Input.action_press(&"iron_ball") # 验证滚轨前已按住 B 不会在进炮口第 1 帧误抢射！
	_assert(rail_l.try_capture_player(), "Player at RailCannon_L entry must be captured")
	_assert(rail_l.state == PinballRailCannon.RailState.ROLLING, "RailCannon_L must enter ROLLING")
	_assert(not player.is_physics_processing() and player._invuln_timer > 0.2, "Player must be rail-controlled and invincible during ROLLING")
	rail_l._process_rolling(rail_l.roll_duration * 0.5)
	_assert(rail_l.nodes_lit_count >= 3, "Rolling chase lights must ignite progressively (got %d)" % rail_l.nodes_lit_count)
	rail_l._process_rolling(rail_l.roll_duration * 0.6)
	_assert(rail_l.state == PinballRailCannon.RailState.AIM_FREEZE, "Arriving at muzzle must enter AIM_FREEZE even if B was already held")
	_assert(is_equal_approx(Engine.time_scale, 0.0), "AIM_FREEZE must freeze Engine.time_scale == 0.0")
	Input.action_release(&"iron_ball")
	rail_l.tick_aim_freeze(rail_l.aim_duration * 0.5)
	var arrow_r: float = rail_l.get_aim_arrow_ratio()
	_assert(arrow_r >= 0.40 and arrow_r <= 0.60, "Cannon aim arrow must shrink linearly to 0.4~0.6 at half duration (got %.2f)" % arrow_r)
	# 按确认键 X 提前抢射！
	Input.action_press(&"attack")
	rail_l.tick_aim_freeze(0.01)
	Input.action_release(&"attack")
	_assert(rail_l.state == PinballRailCannon.RailState.FIRING and is_equal_approx(Engine.time_scale, 1.0), "Fresh confirm press must unfreeze time_scale == 1.0 and enter FIRING")
	_assert(is_equal_approx(rail_l.fire_speed, 36.0), "RailCannon_L fire speed must be 36.0 m/s")
	for _f in range(30):
		rail_l._process_firing(0.016)
		if rail_l.state == PinballRailCannon.RailState.COOLDOWN:
			break
	_assert(rail_l.state == PinballRailCannon.RailState.COOLDOWN and rail_l.cooldown_timer > 9.0, "RailCannon_L must enter ~11s COOLDOWN after hit")
	_assert(boss.hp == 90 and not boss.is_pinball_vulnerable(), "RailCannon_L must deal 10 HP direct damage WITHOUT pinball_vulnerable (got hp=%d)" % boss.hp)
	_assert(boss.state == BossPinballBeetle.BossState.STUN_FLIPPED and boss.stun_timer >= 1.15, "RailCannon_L hit must stun Boss for ~1.2s (got state=%s, stun=%.2f)" % [str(boss.state), boss.stun_timer])
	_assert(player.is_physics_processing() and player._visual_root.visible and player.velocity.length() <= 11.05, "Player control & visibility must be restored after firing with speed <= 11.0")

	# 11b. 天穹王牌主炮 RailCannon_Top → 38 m/s、14 HP 直伤、14s 冷却、不进 pinball_vulnerable！
	scene.call("full_retry_reset")
	_clear_inputs()
	boss._enter_state(BossPinballBeetle.BossState.DORMANT, 0.0)
	boss.global_position = Vector3(0.0, 7.6, 0.0)
	player.reset_for_playground(rail_top.get_entry_pos())
	_assert(rail_top.try_capture_player() and rail_top.get_node_count() == 11, "RailCannon_Top must capture with 11 glowing chase nodes")
	rail_top._process_rolling(rail_top.roll_duration + 0.05)
	_assert(rail_top.state == PinballRailCannon.RailState.AIM_FREEZE and is_equal_approx(Engine.time_scale, 0.0), "RailCannon_Top must enter true time-freeze at muzzle")
	# 箭头缩尽自动开炮！
	rail_top.tick_aim_freeze(rail_top.aim_duration + 0.05)
	_assert(rail_top.state == PinballRailCannon.RailState.FIRING and is_equal_approx(rail_top.fire_speed, 38.0), "Arrow timeout must auto-fire RailCannon_Top at 38.0 m/s")
	for _f in range(30):
		rail_top._process_firing(0.016)
		if rail_top.state == PinballRailCannon.RailState.COOLDOWN:
			break
	_assert(boss.hp == 86 and not boss.is_pinball_vulnerable(), "RailCannon_Top must deal 14 HP direct damage WITHOUT pinball_vulnerable (got hp=%d)" % boss.hp)
	_assert(rail_top.state == PinballRailCannon.RailState.COOLDOWN and rail_top.cooldown_timer > 12.5, "RailCannon_Top must enter ~14s COOLDOWN")

	# 11c. 安全铁律：AIM_FREEZE 中执行 full_retry_reset() 与 escape_reset() 必然恢复 time_scale == 1.0 且归还主角控制权！
	scene.call("full_retry_reset")
	player.reset_for_playground(rail_r.get_entry_pos())
	_assert(rail_r.try_capture_player(), "RailCannon_R must capture player for abort safety check")
	rail_r._process_rolling(rail_r.roll_duration + 0.05)
	_assert(rail_r.state == PinballRailCannon.RailState.AIM_FREEZE and is_equal_approx(Engine.time_scale, 0.0), "Precondition: RailCannon_R in AIM_FREEZE")
	scene.call("full_retry_reset")
	_assert(is_equal_approx(Engine.time_scale, 1.0) and rail_r.state == PinballRailCannon.RailState.READY, "full_retry_reset() during AIM_FREEZE MUST restore time_scale == 1.0 and READY")
	_assert(player.is_physics_processing() and player.is_processing() and player._visual_root.visible and not PinballRailCannon.is_any_capturing(), "full_retry_reset() MUST restore full player control")

	player.reset_for_playground(rail_r.get_entry_pos())
	rail_r.try_capture_player()
	rail_r._process_rolling(rail_r.roll_duration + 0.05)
	_assert(is_equal_approx(Engine.time_scale, 0.0), "Precondition: RailCannon_R re-entered AIM_FREEZE")
	scene.call("escape_reset")
	_assert(is_equal_approx(Engine.time_scale, 1.0) and rail_r.state == PinballRailCannon.RailState.READY and player.is_physics_processing(), "escape_reset() during AIM_FREEZE MUST restore time_scale == 1.0 and player control")

	# 12. ★ Round 1 & 2 自主打磨验证（安全无碰撞伤 + 追击不打断狂欢 + D-77 仪式退门 + D-85/D-92 环境挂钩 + 置顶提示）
	scene.call("full_retry_reset")
	_clear_inputs()
	# 12a. 开场无害预演 + 置顶横幅 + 轨道炮 HUD
	_assert(scene.intro_demo_triggered and scene.intro_demo_timer > 0.0, "Opening harmless intro demo must trigger on start/retry")
	_assert(scene.top_banner_label != null and scene.rail_label != null, "TopBanner & RailLabel HUD nodes must exist")
	scene.call("_refresh_top_banner")
	scene.call("_refresh_meta_hud")
	_assert("B+LB" in scene.top_banner_label.text, "Default TopBanner must highlight [B+LB] main counter")
	_assert("左✓" in scene.rail_label.text and "中✓" in scene.rail_label.text, "RailLabel must show ready cannons")

	# 12b. COOLING_VENT 缩短至 1.85/1.45s 且无接触伤害（真贴身站 10 物理帧 0 掉血！）；Boss 状态横幅动态切换
	boss.phase = 1
	boss.global_position = Vector3(4.0, 0.0, 0.0)
	boss._start_cooling_vent()
	_assert(is_equal_approx(boss._state_duration, 1.85) and boss.stun_timer > 0.0, "P1 COOLING_VENT must be 1.85s and safe (stun_timer > 0)")
	scene.call("_refresh_top_banner")
	_assert("安全" in scene.top_banner_label.text, "TopBanner must show safe melee window during COOLING_VENT")
	player.reset_for_playground(Vector3(3.6, 0.85, 0.0))
	player.hp = 5
	player._invuln_timer = 0.0
	player._enemy_hit_cooldown = 0.0
	for _f in range(10):
		await physics_frame
	_assert(player.hp == 5, "Hugging COOLING_VENT Boss for 10 frames must deal 0 contact damage (got hp=%d)" % player.hp)
	boss.phase = 2
	boss._start_cooling_vent()
	_assert(is_equal_approx(boss._state_duration, 1.45) and boss.stun_timer > 0.0, "P2 COOLING_VENT must be 1.45s and safe (stun_timer > 0)")

	# 12c. PINBALL_FLIGHT 可弹射态保持 stun_timer > 0（松开 B 不误伤）+ 追击炮 & 追击反吐不打断狂欢态！
	boss.force_retry_reset()
	boss.global_position = Vector3(0.0, 6.0, 0.0)
	boss.on_heavy_parried(Vector3(-4.0, 0.85, 0.0), Vector3.UP)
	_assert(boss.is_pinball_vulnerable() and boss.stun_timer > 0.5, "pinball_vulnerable Boss must keep stun_timer > 0 so releasing B causes 0 contact dmg")
	_assert(boss.take_damage(3, Vector3.RIGHT, true, true, &"swallow_shot") and boss.hp == 96 and boss.is_pinball_vulnerable(), "D-60 swallow_shot on vulnerable Boss must add 4 HP WITHOUT clearing pinball_vulnerable")
	player.reset_for_playground(rail_l.get_entry_pos())
	_assert(rail_l.try_capture_player(), "RailCannon_L capture for follow-up combo check")
	rail_l._process_rolling(rail_l.roll_duration + 0.05)
	rail_l.last_aim_dir = (boss.get_hit_center() - rail_l.get_muzzle_pos()).normalized()
	rail_l.force_fire()
	for _f in range(30):
		rail_l._process_firing(0.016)
		if rail_l.state == PinballRailCannon.RailState.COOLDOWN:
			break
	_assert(boss.hp == 86 and boss.is_pinball_vulnerable(), "RailCannon follow-up on vulnerable Boss must deal 10 HP WITHOUT clearing pinball_vulnerable (got hp=%d)" % boss.hp)
	rail_l._update_visual_animations(0.016)
	_assert("充能" in rail_l._label_3d.text, "RailCannon label must dynamically display cooldown seconds")

	# 12d. D-77 仪式退门：仅进入 EscapeZone 不退战；站在门内主动敲 Y（chime）才退战！
	scene.call("full_retry_reset")
	boss.hp = 72
	scene.call("_on_escape_zone_entered", player)
	await physics_frame
	_assert(boss.hp == 72 and scene._player_in_escape_zone, "Touching EscapeZone MUST NOT accidentally retreat")
	Input.action_press(&"chime")
	await process_frame
	Input.action_release(&"chime")
	await process_frame
	_assert(boss.hp == 100 and not scene._player_in_escape_zone, "Pressing Y (chime) inside EscapeZone MUST intentionally retreat & reset Boss HP")

	# 12e. D-85 / D-92 RoomEnv 接口：set_chamber_gravity() & set_vacuum_mode()（含 retry 保留）
	scene.call("set_chamber_gravity", 0.05)
	scene.call("set_vacuum_mode", true)
	_assert(is_zero_approx(player.gravity_strength) and player.in_vacuum and is_zero_approx(boss.gravity_ratio), "set_chamber_gravity(<0.15) & set_vacuum_mode(true) must activate 0g & vacuum")
	scene.call("_refresh_top_banner")
	_assert("[0g 失重]" in scene.top_banner_label.text and "[真空]" in scene.top_banner_label.text, "TopBanner must surface active 0g/vacuum env tags")
	scene.call("full_retry_reset")
	_assert(is_zero_approx(player.gravity_strength) and player.in_vacuum, "full_retry_reset must preserve chamber env overrides")
	scene.call("set_chamber_gravity", 1.0)
	scene.call("set_vacuum_mode", false)
	_assert(is_equal_approx(player.gravity_strength, 34.0) and not player.in_vacuum and is_equal_approx(boss.gravity_ratio, 1.0), "Restoring 1.0g & pressurized must reset player and Boss env")

	Engine.time_scale = 1.0
	_clear_inputs()
	await create_timer(0.10, true, false, true).timeout
	if is_instance_valid(scene):
		scene.queue_free()
	await process_frame

	if _failures.is_empty():
		print("BOSS PINBALL SMOKE PASS: all checks succeeded (40 organs + 3 rail cannons, 100 HP 8-move cycle, dynamic camera)!")
		quit(0)
	else:
		print("BOSS PINBALL SMOKE FAILED (%d issues):" % _failures.size())
		for f in _failures:
			print(" - " + f)
		quit(1)
