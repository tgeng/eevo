extends SceneTree

## F6「赤铜弹球试航大厅 · 全方向高机动 Boss」（升级版 + 双层弹反 + D-60 真时停）Headless 冒烟测试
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


func _find_any_brittle_walls(node: Node, out_names: Array[String]) -> void:
	if node is WallSurface and (node as WallSurface).surface_kind == WallSurface.SurfaceKind.BRITTLE:
		out_names.append(node.name)
	for c in node.get_children():
		_find_any_brittle_walls(c, out_names)


func _run_checks() -> void:
	# 0. 检查 F5 与 F6 共存注册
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
	# 0b. ★ 已彻底移除 FlipperL/FlipperR，且 Y 键归还给自由敲钟！
	_assert(scene.get_node_or_null("PinballParts/FlipperL") == null, "FlipperL MUST be removed")
	_assert(scene.get_node_or_null("PinballParts/FlipperR") == null, "FlipperR MUST be removed")
	_assert(not player.flipper_override_active, "F6 must set player.flipper_override_active = false so Y rings bell")
	_assert(is_equal_approx(player.tuck_drain, 0.0), "Light LB tuck_drain must be 0.0")
	_assert(is_equal_approx(cam.fov, 42.0), "Camera fov must be 42 deg")
	_assert(get_nodes_in_group(&"spike_hazards").is_empty(), "F6 arena must have zero spikes (D-40)")

	# 按 Y 键验证正常敲钟（不再被拨板劫持）
	Input.action_press(&"chime")
	await physics_frame
	Input.action_release(&"chime")
	_assert(player.is_chiming, "Pressing Y in F6 must ring bell normally (is_chiming == true)")
	player.stop_chime(true)

	# 1. ★ 根因修复断言：4 面承重墙全为 SOLID(0) 且全场景绝无 BRITTLE(1) 承重墙！
	for wname in ["Floor", "Ceiling", "LeftWall", "RightWall"]:
		var ws := scene.get_node_or_null("Arena/" + wname) as WallSurface
		_assert(ws != null and ws.surface_kind == WallSurface.SurfaceKind.SOLID, wname + " MUST be SOLID (0), never BRITTLE (got %s)" % str(ws.surface_kind if ws != null else -1))
		var w := scene.get_node_or_null("Arena/" + wname + "/CollisionShape3D") as CollisionShape3D
		_assert(w != null and w.shape is BoxShape3D, wname + " collider missing")
		var bs := (w.shape as BoxShape3D).size
		if wname == "Floor" or wname == "Ceiling":
			_assert(bs.y >= 1.0, wname + " thickness must be >= 1.0m")
		else:
			_assert(bs.x >= 1.0, wname + " thickness must be >= 1.0m")
	var brittle_found: Array[String] = []
	_find_any_brittle_walls(scene, brittle_found)
	_assert(brittle_found.is_empty(), "F6 arena must contain ZERO BRITTLE structural walls (found %s)" % str(brittle_found))

	# 1b. ★ 出生静止 30 物理帧：玩家与 Boss 均稳站地板 y >= 0.0
	boss._enter_state(BossPinballBeetle.BossState.DORMANT, 0.0)
	player.reset_for_playground(Vector3(-7.6, 0.85, 0.0))
	boss.global_position = Vector3(5.2, 0.0, 0.0)
	for _f in range(30):
		await physics_frame
	_assert(player.global_position.y >= 0.0 and player.is_on_floor(), "Player must stand stably on floor after 30 idle frames (got y=%.3f, on_floor=%s)" % [player.global_position.y, str(player.is_on_floor())])
	_assert(boss.global_position.y >= 0.0 and boss.global_position.y <= 0.1, "Boss must stand stably on floor after 30 idle frames (got y=%.3f)" % boss.global_position.y)

	# 1c. ★ IRON_BALL 28 m/s 猛砸 Floor 绝不破底穿落！
	var floor_ws := scene.get_node("Arena/Floor") as WallSurface
	player.reset_for_playground(Vector3(-7.6, 3.8, 0.0))
	player.normal_energy = 100.0
	player.energy_exhausted = false
	Input.action_press(&"iron_ball")
	await physics_frame
	player.velocity = Vector3(0.0, -28.0, 0.0)
	for _f in range(18):
		await physics_frame
	Input.action_release(&"iron_ball")
	await physics_frame
	_assert(not floor_ws.is_broken, "Floor must NEVER shatter under 28 m/s IRON_BALL slam")
	_assert(player.global_position.y >= 0.0, "Player must NEVER tunnel through Floor under 28 m/s IRON_BALL slam (got y=%.3f)" % player.global_position.y)

	# 2. 轻弹反单按 LB：0 耗蓝 + 力竭可用 + 禁静止回蓝 + 力竭不锁跳跃 + 成功解除力竭
	boss._enter_state(BossPinballBeetle.BossState.DORMANT, 0.0)
	player.reset_for_playground(Vector3(-7.6, 0.65, 0.0))
	for _f in range(8):
		await physics_frame
	player.normal_energy = 0.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = true
	player._energy_regen_delay = 0.0
	Input.action_press(&"bell_tuck")
	for _f in range(4):
		await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.BELL_TUCK, "Exhausted light LB must enter BELL_TUCK")
	_assert(player._parry_window_timer > 0.0 and player.get_active_parry_tier() == &"light", "Exhausted light LB must open 0.24s light parry window")
	_assert(is_equal_approx(player.normal_energy, 0.0) and not player.is_regenerating, "Holding LB in BELL_TUCK must drain 0 and forbid stationary regen (D-35)")
	Input.action_press(&"jump_glide")
	await physics_frame
	_assert(player.velocity.y > 10.0, "Exhausted LB must NOT lock jump (got vy=%.2f)" % player.velocity.y)
	Input.action_release(&"jump_glide")
	Input.action_release(&"bell_tuck")
	await physics_frame

	for _f in range(16):
		await physics_frame
	_assert(player._parry_window_timer <= 0.0 and player._parry_cooldown_timer > 0.05, "0.42s cooldown must still be active after window expires")
	Input.action_press(&"bell_tuck")
	await physics_frame
	_assert(player._parry_window_timer <= 0.0, "Pressing LB during cooldown gap must NOT open parry window")
	Input.action_release(&"bell_tuck")
	await physics_frame

	player._parry_cooldown_timer = 0.0
	player.normal_energy = 0.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = true
	Input.action_press(&"bell_tuck")
	await physics_frame
	player._trigger_parry_success(null, false, &"light")
	_assert(is_equal_approx(player._parry_cooldown_timer, 0.0) and is_equal_approx(player.normal_energy, 100.0) and not player.energy_exhausted and player.overcharge_energy >= 99.0, "Light parry success while exhausted must clear cd, refill 100%, clear exhaustion, +1 overcharge")
	Input.action_release(&"bell_tuck")
	await physics_frame

	# 3. 轻 LB 硬接 &"heavy" 重冲 → 震飞 ~4.0m + 扣 40% 留 >=1.0；空蓝扣 1 HP
	player.reset_for_playground(Vector3(-4.0, 0.72, 0.0))
	player.normal_energy = 25.0
	player.overcharge_energy = 100.0
	player.energy_exhausted = false
	player.hp = EevoPlayer.MAX_HP
	boss.global_position = Vector3(-1.5, 0.0, 0.0)
	boss._enter_state(BossPinballBeetle.BossState.HEAVY_CHARGE, 1.0)
	boss.attack_weight = &"heavy"
	var start_x: float = player.global_position.x
	player._parry_window_timer = 0.20
	player._parry_tier = &"light"
	player._trigger_light_vs_heavy_guard_break(boss)
	_assert(is_equal_approx(player.normal_energy, 1.0) and is_equal_approx(player.overcharge_energy, 100.0) and not player.energy_exhausted and player.hp == EevoPlayer.MAX_HP, "Light vs heavy must clamp normal energy to 1.0 without burning overcharge/HP")
	for _f in range(16):
		await physics_frame
	var knock_dist: float = absf(player.global_position.x - start_x)
	_assert(knock_dist >= 3.2 and knock_dist <= 4.8, "Light vs heavy knockback must push ~4.0m (got %.2f)" % knock_dist)

	# 4. B+LB 升格重钟 + 过窗回无盾黑铁球
	player.reset_for_playground(Vector3(-7.6, 0.72, 0.0))
	player.normal_energy = 100.0
	player.energy_exhausted = false
	boss._enter_state(BossPinballBeetle.BossState.DORMANT, 0.0)
	Input.action_press(&"bell_tuck")
	await physics_frame
	await physics_frame
	Input.action_press(&"iron_ball")
	for _f in range(4):
		await physics_frame
	_assert(player.get_active_parry_tier() == &"heavy", "Pressing B within 0.12s after LB must upgrade to heavy parry")
	_assert(player._heavy_bell_shield != null and player._heavy_bell_shield.visible, "Heavy parry window must show molten-gold shield")
	for _f in range(25):
		await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_BALL and player._parry_window_timer <= 0.0 and not player._heavy_bell_shield.visible, "Holding B+LB past window must stay in unshielded IRON_BALL")
	_clear_inputs()
	await physics_frame

	# 5. ★ Boss 全方向高机动 4 招数值 & 蓄力前摇 >= 0.78s 实测断言！
	boss.force_retry_reset()
	_assert(boss.max_hp == 60 and BossPinballBeetle.PHASE_2_THRESHOLD == 30, "Boss must be 60 HP (30+30 hard lock)")
	player.reset_for_playground(Vector3(-7.0, 0.72, 0.0))

	# 5a. GROUND_DASH: P1 前摇 >= 0.95s, 速度 >= 24.0 m/s
	boss.global_position = Vector3(4.0, 0.0, 0.0)
	boss._start_heavy_telegraph()
	_assert(boss.last_ground_telegraph_dur >= 0.94, "P1 GROUND_DASH telegraph must be >= 0.95s (got %.2f)" % boss.last_ground_telegraph_dur)
	boss._state_timer = 0.01
	boss._process_heavy_telegraph(0.02)
	_assert(boss.state == BossPinballBeetle.BossState.HEAVY_CHARGE and boss.velocity.length() >= 23.99, "P1 GROUND_DASH speed must be >= 24 m/s (got %.2f)" % boss.velocity.length())
	boss._end_tutorial_slowmo()

	# 5b. AERIAL_DIVE_CHARGE: P1 前摇 >= 1.05s, 斜向俯冲 >= 26.0 m/s
	boss.global_position = Vector3(5.0, 0.0, 0.0)
	boss._start_aerial_dive_sequence()
	_assert(boss.state == BossPinballBeetle.BossState.AERIAL_LEAP, "Aerial sequence must leap to high anchor")
	boss._state_timer = 0.01
	boss._process_aerial_leap(0.02)
	_assert(boss.state == BossPinballBeetle.BossState.AERIAL_TELEGRAPH and boss.last_aerial_telegraph_dur >= 1.04, "P1 AERIAL_DIVE telegraph must be >= 1.05s (got %.2f)" % boss.last_aerial_telegraph_dur)
	boss._state_timer = 0.01
	boss._process_aerial_telegraph(0.02)
	_assert(boss.state == BossPinballBeetle.BossState.AERIAL_DIVE and boss.velocity.length() >= 25.99 and boss.velocity.y < -5.0, "P1 AERIAL_DIVE must dive diagonally at >= 26 m/s (got vel=%s)" % str(boss.velocity))
	boss._end_tutorial_slowmo()

	# 5c. UPWARD_RICOCHET_CHARGE: P1 前摇 >= 0.90s, 斜上蹿射 >= 25.0 m/s, 真实反弹 1 次
	boss.global_position = Vector3(-4.0, 0.0, 0.0)
	boss._start_upward_ricochet_telegraph()
	_assert(boss.last_upward_telegraph_dur >= 0.89, "P1 UPWARD_RICOCHET telegraph must be >= 0.90s (got %.2f)" % boss.last_upward_telegraph_dur)
	boss._state_timer = 0.01
	boss._process_upward_telegraph(0.02)
	_assert(boss.state == BossPinballBeetle.BossState.UPWARD_RICOCHET and boss.velocity.length() >= 24.99 and boss.velocity.y > 10.0 and boss.ricochet_bounces_left == 1, "P1 UPWARD_RICOCHET must rocket diagonally up at >= 25 m/s with 1 bounce (got vel=%s)" % str(boss.velocity))
	boss._end_tutorial_slowmo()

	# 5d. P2 蓄力门槛 >= 0.78s & 速度提升
	boss.phase = 2
	boss.global_position = Vector3(4.0, 0.0, 0.0)
	boss._start_upward_ricochet_telegraph()
	_assert(boss.last_upward_telegraph_dur >= 0.78, "P2 UPWARD_RICOCHET telegraph must be >= 0.78s (got %.2f)" % boss.last_upward_telegraph_dur)
	boss._state_timer = 0.01
	boss._process_upward_telegraph(0.02)
	_assert(boss.velocity.length() >= 28.49, "P2 UPWARD_RICOCHET speed must be >= 28.5 m/s (got %.2f)" % boss.velocity.length())
	boss._end_tutorial_slowmo()

	# 5e. LEAP_REPOSITION 机动大跳
	boss.global_position = Vector3(4.0, 0.0, 0.0)
	boss._start_leap_reposition()
	_assert(boss.state == BossPinballBeetle.BossState.LEAP_REPOSITION and boss.velocity.y >= 13.9, "LEAP_REPOSITION must launch high arc vy >= 14.0 (got %.2f)" % boss.velocity.y)

	# 6. ★ 对称硬规则：
	# 6a. D-60 反吐 / LT 大招命中 Boss → 直伤生效，但绝不进入 pinball_vulnerable 弹射态！
	boss.force_retry_reset()
	var sw_ok: bool = boss.take_damage(3, Vector3.RIGHT, true, true, &"swallow_shot")
	_assert(sw_ok and boss.hp == 57 and not boss.is_pinball_vulnerable() and not boss.is_player_launched() and boss.state == BossPinballBeetle.BossState.STUN_FLIPPED, "D-60 swallow_shot must deal 3 HP & stun WITHOUT entering pinball_vulnerable")
	boss.force_retry_reset()
	var ult_ok: bool = boss.take_damage(3, Vector3.RIGHT, true, true, &"ultimate_shockwave")
	_assert(ult_ok and boss.hp == 57 and not boss.is_pinball_vulnerable() and not boss.is_player_launched() and boss.state != BossPinballBeetle.BossState.PINBALL_FLIGHT, "LT ultimate must deal 3 HP WITHOUT entering pinball_vulnerable")

	# 6b. Boss 主动冲刺（HEAVY_CHARGE / AERIAL_DIVE）穿过撞柱中心线不被弹歪、不掉血！
	boss.force_retry_reset()
	scene.bumper_hits_this_wave = 0
	scene._bumper_boss_cd.assign([0.0, 0.0, 0.0, 0.0, 0.0])
	boss.global_position = Vector3(-3.2, 5.2 - BossPinballBeetle.HIT_CENTER_OFFSET_Y, 0.0)
	boss._enter_state(BossPinballBeetle.BossState.AERIAL_DIVE, 1.0)
	boss.current_charge_dir = Vector3(1.0, -0.35, 0.0).normalized()
	boss.velocity = boss.current_charge_dir * 26.0
	var pre_dive_vel: Vector3 = boss.velocity
	scene.call("_check_bumpers")
	_assert(boss.hp == 60 and scene.bumper_hits_this_wave == 0 and boss.velocity.distance_to(pre_dive_vel) < 0.01, "AERIAL_DIVE must pierce straight through bumper center line with 0 dmg & unaltered velocity")

	boss.global_position = Vector3(-3.2, 5.2 - BossPinballBeetle.HIT_CENTER_OFFSET_Y, 0.0)
	boss._enter_state(BossPinballBeetle.BossState.HEAVY_CHARGE, 1.0)
	boss.velocity = Vector3(24.0, 0.0, 0.0)
	scene.call("_check_bumpers")
	_assert(boss.hp == 60 and scene.bumper_hits_this_wave == 0 and is_equal_approx(boss.velocity.x, 24.0), "HEAVY_CHARGE must ignore bumpers completely with 0 dmg & unaltered velocity")

	# 6c. 非 pinball_vulnerable 状态下把 Boss 塞进撞柱 / 三角板 / 灯靶 / JACKPOT 金钟 → 0 伤、灯靶不亮、金钟不炸！
	boss.force_retry_reset()
	scene.target_lit.assign([false, false])
	scene.jackpot_boosted = false
	scene.jackpot_hit_count = 0
	scene.jackpot_cooldown_timer = 0.0
	scene.fever_timer = 0.0
	scene._bumper_boss_cd.assign([0.0, 0.0, 0.0, 0.0, 0.0])
	scene._slingshot_boss_cd.assign([0.0, 0.0])
	scene._target_boss_cd.assign([0.0, 0.0])
	boss._enter_state(BossPinballBeetle.BossState.PATROL, 1.0)
	boss.global_position = Vector3(0.0, 7.6 - BossPinballBeetle.HIT_CENTER_OFFSET_Y, 0.0)
	scene.call("_check_bumpers")
	_assert(not bool(scene.call("apply_bumper_hit_to_boss", 1, Vector3.UP)), "apply_bumper_hit_to_boss must reject non-vulnerable Boss")
	boss.global_position = Vector3(-7.2, 3.8 - BossPinballBeetle.HIT_CENTER_OFFSET_Y, 0.0)
	scene.call("_check_slingshots")
	_assert(not bool(scene.call("apply_slingshot_hit_to_boss", 0)), "apply_slingshot_hit_to_boss must reject non-vulnerable Boss")
	boss.global_position = Vector3(-9.2, 8.9 - BossPinballBeetle.HIT_CENTER_OFFSET_Y, 0.0)
	scene.call("_check_boss_targets")
	_assert(not bool(scene.call("apply_boss_target_hit", 0)), "apply_boss_target_hit must reject non-vulnerable Boss")
	boss.global_position = Vector3(0.0, 10.7 - BossPinballBeetle.HIT_CENTER_OFFSET_Y, 0.0)
	scene.call("_check_jackpot_bell")
	_assert(not bool(scene.call("trigger_boss_jackpot")), "trigger_boss_jackpot must reject non-vulnerable Boss")
	_assert(boss.hp == 60 and not scene.target_lit[0] and not scene.target_lit[1] and not scene.jackpot_boosted and scene.jackpot_hit_count == 0 and is_equal_approx(scene.fever_timer, 0.0), "Non-vulnerable Boss must take 0 dmg, light 0 targets, and trigger 0 jackpots")

	# 6d. 重钟对撞 B+LB 才开启 pinball_vulnerable == true + 斜向 2D 爆飞 + 亮护圈 + 2.8s 收紧时长 + 6 子步防穿墙
	boss.force_retry_reset()
	player.reset_for_playground(Vector3(-2.0, 0.72, 0.0))
	boss.global_position = Vector3(1.0, 4.0, 0.0)
	boss._enter_state(BossPinballBeetle.BossState.AERIAL_DIVE, 1.0)
	var diag_aim := Vector3(0.6, 0.8, 0.0).normalized()
	boss.on_heavy_parried(player.global_position, diag_aim)
	boss._update_visuals(0.016)
	_assert(boss.is_pinball_vulnerable() and boss.is_player_launched(), "B+LB heavy parry MUST set pinball_vulnerable == true")
	_assert(boss._pinball_shell != null and boss._pinball_shell.visible and boss._pinball_shell_ring != null and boss._pinball_shell_ring.visible, "Vulnerable pinball Boss MUST show bright cyan-gold elastic shell")
	_assert(boss.pinball_duration >= 2.6 and boss.pinball_duration <= 3.0, "PINBALL_FLIGHT duration must be tightened to 2.6~3.0s (got %.2f)" % boss.pinball_duration)
	_assert(boss.velocity.length() >= 24.9 and boss.velocity.length() <= 28.1, "Heavy clash Boss speed must be 25~28 m/s")
	_assert(player.velocity.length() >= 25.9 and player.velocity.length() <= 28.1, "Heavy clash Player speed must be 26~28 m/s")
	_assert(boss.last_parry_boss_dir.distance_to(diag_aim) < 0.05, "Heavy parry MUST preserve real 2D diagonal launch vector (got %s vs %s)" % [str(boss.last_parry_boss_dir), str(diag_aim)])

	# 6 子步防穿墙
	player.enter_pinball_rally(Vector3(32.0, 0.0, 0.0), 2.8)
	player.global_position = Vector3(9.5, 6.0, 0.0)
	for _f in range(18):
		await physics_frame
	_assert(player.global_position.x <= 12.1 and player.global_position.x >= -12.1 and player.global_position.y >= -0.1 and player.global_position.y <= 12.9, "High-speed rally must NEVER tunnel out of 24x12.8 arena")

	# 7. ★ 丰富弹球厅环境完整验证：5 撞柱 + 4 斜角导流板 + 2 三角弹射板 + 2 青瓷只弹玩家板 + 2 锻铁只弹 Boss 灯靶！
	_assert(scene.get_node("PinballParts/Bumpers").get_child_count() == 5, "Must have exactly 5 copper mushroom bumpers")
	_assert(scene.get_node("PinballParts/Deflectors").get_child_count() == 4, "Must have exactly 4 angled StaticBody3D deflectors")
	for d in scene.get_node("PinballParts/Deflectors").get_children():
		_assert(d is StaticBody3D and (d as WallSurface).surface_kind == WallSurface.SurfaceKind.ORANGE_BOUNCE, "Each deflector must be a real StaticBody3D ORANGE_BOUNCE (3)")
	_assert(scene.get_node("PinballParts/Slingshots").get_child_count() == 2, "Must have exactly 2 triangle slingshots")
	for s in scene.get_node("PinballParts/Slingshots").get_children():
		_assert(s is StaticBody3D, "Each slingshot must be a real StaticBody3D prism")
	_assert(scene.get_node("PinballParts/PlayerSpringWalls").get_child_count() == 2, "Must have 2 celadon player-only spring walls")
	_assert(scene.get_node("PinballParts/BossTargets").get_child_count() == 2, "Must have 2 forged-iron boss-only armor targets")

	# 7a. ★ 主角对称规则：未按 B 时碰撞柱 / 三角板 / 青瓷回蓝板 / 软弹簧垫 → 完全不被弹射！
	_clear_inputs()
	player.exit_pinball_rally()
	player.reset_for_playground(Vector3(-5.6, 8.2, 0.0))
	player.velocity = Vector3(1.0, 0.0, 0.0)
	player.normal_energy = 30.0
	scene._bumper_player_cd.assign([0.0, 0.0, 0.0, 0.0, 0.0])
	scene.call("_check_bumpers")
	_assert(is_equal_approx(player.velocity.x, 1.0) and is_equal_approx(player.normal_energy, 30.0), "Player NOT holding B must NOT bounce off bumpers")
	player.global_position = Vector3(-7.0, 4.0, 0.0)
	player.velocity = Vector3(0.5, 0.0, 0.0)
	scene._slingshot_player_cd.assign([0.0, 0.0])
	scene.call("_check_slingshots")
	_assert(is_equal_approx(player.velocity.x, 0.5) and is_equal_approx(player.normal_energy, 30.0), "Player NOT holding B must NOT bounce off slingshots")
	player.global_position = Vector3(-11.7, 5.8, 0.0)
	player.velocity = Vector3(0.0, 0.0, 0.0)
	scene._player_spring_cd.assign([0.0, 0.0])
	scene.player_spring_hit_count = 0
	scene.call("_check_player_spring_walls")
	_assert(scene.player_spring_hit_count == 0 and is_equal_approx(player.velocity.x, 0.0) and is_equal_approx(player.normal_energy, 30.0), "Player NOT holding B must NOT bounce off celadon spring walls")
	player.global_position = Vector3(0.0, 0.72, 0.0)
	player.velocity = Vector3(0.0, -4.0, 0.0)
	scene._spring_cd_player = 0.0
	scene.call("_check_spring_pad")
	_assert(is_equal_approx(player.velocity.y, -4.0) and is_equal_approx(player.normal_energy, 30.0), "Player NOT holding B must NOT bounce off center spring pad")

	# 7b. ★ 主角按住 B 时 → 撞柱 / 三角板 / 青瓷回蓝板 / 软弹簧垫全部正常弹射并回蓝！
	Input.action_press(&"iron_ball")
	player.global_position = Vector3(-5.6, 8.2, 0.0)
	player.velocity = Vector3.ZERO
	player.normal_energy = 20.0
	scene._bumper_player_cd.assign([0.0, 0.0, 0.0, 0.0, 0.0])
	var pb_ok: bool = scene.call("apply_bumper_hit_to_player", 0, Vector3.UP)
	_assert(pb_ok and player.velocity.length() >= 15.0 and is_equal_approx(player.normal_energy, 30.0), "Player holding B MUST bounce off bumper & gain +10 blue")
	scene._slingshot_player_cd.assign([0.0, 0.0])
	var ps_ok: bool = scene.call("apply_slingshot_hit_to_player", 0)
	_assert(ps_ok and player.velocity.length() >= 22.9 and is_equal_approx(player.normal_energy, 36.0), "Player holding B MUST bounce off slingshot & gain +6 blue")
	scene._player_spring_cd.assign([0.0, 0.0])
	var psw_ok: bool = scene.call("apply_player_spring_wall_hit", 0)
	_assert(psw_ok and is_equal_approx(player.normal_energy, 66.0) and player.velocity.x > 18.0 and absf(player.velocity.length() - 24.0) < 0.2, "Player holding B MUST bounce inward off celadon spring wall at 24 m/s & gain +30 blue")
	player.global_position = Vector3(0.0, 0.72, 0.0)
	player.velocity = Vector3(0.0, -4.0, 0.0)
	player.normal_energy = 50.0
	scene._spring_cd_player = 0.0
	scene.call("_check_spring_pad")
	_assert(is_equal_approx(player.velocity.y, 14.0) and is_equal_approx(player.normal_energy, 65.0), "Player holding B MUST bounce off center spring pad (vy=14.0, +15 blue)")
	Input.action_release(&"iron_ball")

	# 7c. 5 撞柱防水平死弹 + B+LB 弹球态扣血 + 回蓝 +10 + 上限 12
	var anti_flat: Vector3 = scene.call("compute_bumper_bounce_dir", Vector3(1.0, 0.02, 0.0), false)
	_assert(absf(anti_flat.y) >= 0.33, "Bumper must lift near-horizontal dir.y to ±0.35")
	scene.bumper_hits_this_wave = 0
	scene.fever_timer = 0.0
	boss.force_retry_reset()
	boss.on_heavy_parried(player.global_position, Vector3.UP)
	player.normal_energy = 20.0
	scene._bumper_boss_cd.assign([0.0, 0.0, 0.0, 0.0, 0.0])
	var b_ok: bool = scene.call("apply_bumper_hit_to_boss", 0, Vector3.UP)
	_assert(b_ok and boss.hp == 59 and boss.wave_damage_dealt == 1 and is_equal_approx(player.normal_energy, 30.0) and scene.bumper_hits_this_wave == 1, "Bumper hit during B+LB wave: 1 HP Boss dmg (60->59), +10 blue, combo=1")
	scene.bumper_hits_this_wave = 12
	scene._bumper_boss_cd.assign([0.0, 0.0, 0.0, 0.0, 0.0])
	_assert(not bool(scene.call("apply_bumper_hit_to_boss", 0, Vector3.UP)) and boss.hp == 59, "Wave bumper cap (12) must stop further combo/dmg")

	# 7d. 三角弹射板（Slingshot）：弹射 23~25 m/s + +6 蓝 + Boss 1 伤
	player.normal_energy = 40.0
	scene._slingshot_boss_cd.assign([0.0, 0.0])
	var sling_ok: bool = scene.call("apply_slingshot_hit_to_boss", 0)
	_assert(sling_ok and boss.hp == 58 and boss.wave_damage_dealt == 2 and is_equal_approx(player.normal_energy, 46.0) and boss.velocity.length() >= 22.9 and boss.velocity.length() <= 25.1, "Slingshot Boss hit: 1 HP dmg, +6 blue, 23~25 m/s launch")

	# 7e. 锻铁只弹 Boss 破甲灯靶：玩家无碰撞穿过；B+LB Boss 砸 1 盏 -2 HP 亮灯；砸 2 盏全亮 → 金钟升倍并重置灯靶！
	var tgt_l := scene.get_node("PinballParts/BossTargets/BossTargetL") as Area3D
	_assert(tgt_l.collision_layer == 0 and tgt_l.collision_mask == 0, "BossTarget must have zero collision so player passes straight through")
	boss.force_retry_reset()
	boss.on_heavy_parried(player.global_position, Vector3.UP)
	scene.target_lit.assign([false, false])
	scene.jackpot_boosted = false
	scene.fever_timer = 0.0
	scene._target_boss_cd.assign([0.0, 0.0])
	var t0: bool = scene.call("apply_boss_target_hit", 0)
	_assert(t0 and boss.hp == 58 and scene.target_lit[0] and not scene.jackpot_boosted, "Target 1 lit: -2 HP (60->58), not boosted yet")
	var t1: bool = scene.call("apply_boss_target_hit", 1)
	_assert(t1 and boss.hp == 56 and scene.jackpot_boosted and not scene.target_lit[0] and not scene.target_lit[1], "Both targets lit: -2 HP (58->56), arm Jackpot boost, reset both targets")

	# 7f. ★ 单波 16 HP 封顶硬锁验证！已打 4 HP + 升倍金钟 14 HP → 实际只扣 12 HP (56->44)，总波伤严格 = 16，自动收势解除 pinball_vulnerable！
	scene.jackpot_cooldown_timer = 0.0
	var jp_cap_ok: bool = scene.call("trigger_boss_jackpot")
	_assert(jp_cap_ok and boss.hp == 44 and boss.wave_damage_dealt == 16 and scene.last_jackpot_damage == 12, "Wave cap (16 HP) must clamp 4 + 14 down to 16 total (56->44, jackpot dealt 12)")
	_assert(not boss.is_pinball_vulnerable() and boss.wave_cap_reached and boss.state == BossPinballBeetle.BossState.PATROL, "Reaching 16 HP cap must auto-end wave, clear pinball_vulnerable, and return to PATROL")
	_assert(not scene.jackpot_boosted and is_equal_approx(scene.fever_timer, 8.0) and scene.last_jackpot_particle_count == 18, "Boosted Jackpot must consume boost, grant 8.0s fever, and cap 18 gold flakes")

	# 7g. 全新波次直撞升倍金钟 → 完整 14 HP (60->46)，仍保留 2 HP 余额未收势；再撞 1 次 30+30 硬锁！
	boss.force_retry_reset()
	boss.on_heavy_parried(player.global_position, Vector3.UP)
	scene.jackpot_boosted = true
	scene.jackpot_cooldown_timer = 0.0
	scene.call("trigger_boss_jackpot")
	_assert(boss.hp == 46 and scene.last_jackpot_damage == 14 and boss.is_pinball_vulnerable(), "Fresh wave boosted Jackpot deals full 14 HP (60->46 < 16 cap)")
	boss.hp = 34
	boss.phase = 1
	boss.wave_damage_dealt = 0
	boss.wave_cap_reached = false
	boss.pinball_vulnerable = true
	boss.player_launched = true
	scene.jackpot_cooldown_timer = 0.0
	scene.call("trigger_boss_jackpot")
	_assert(boss.hp == 30 and boss.phase == 2 and not boss.is_pinball_vulnerable(), "Jackpot (10 dmg) from 34 HP must HARD LOCK at 30 HP and enter P2 (30+30)")
	_assert(is_equal_approx(scene.fever_timer, 6.0), "Base Jackpot must trigger 6.0s fever")

	# 9. 光滑铜笠防跳背 & 翻肚皮 4 伤
	boss.force_retry_reset()
	boss.global_position = Vector3(0.0, 0.0, 0.0)
	player.global_position = Vector3(1.0, 2.0, 0.0)
	var reject_ok: bool = boss.take_damage(2, Vector3.DOWN, true, true, &"iron_ball")
	var rej_v: Vector3 = boss.get_rejected_heavy_bounce_vel()
	_assert(not reject_ok and boss.hp == 60 and is_equal_approx(absf(rej_v.x), 10.0) and is_equal_approx(rej_v.y, 11.0), "Smooth copper cap must reject upright B/F with 0 dmg")
	boss._enter_state(BossPinballBeetle.BossState.STUN_FLIPPED, 2.0)
	_assert(boss.take_damage(2, Vector3.DOWN, true, true, &"iron_ball") and not boss.take_damage(2, Vector3.DOWN, true, true, &"iron_ball") and boss.hp == 56, "Flipped Boss accepts exactly 1 B/F slam for 4 dmg (60->56)")

	# 10. ★ D-60 瓷钟吞弹真时停 (time_scale=0.0) + 箭头线性缩短直到归零自动发射恢复 1.0！
	Engine.time_scale = 1.0
	_clear_inputs()
	player.reset_for_playground(Vector3(-7.6, 0.72, 0.0))
	player._parry_window_timer = 0.24
	player._parry_tier = &"light"
	var test_proj := EnemyProjectile.new()
	test_proj.can_swallow = true
	test_proj.velocity = Vector3(-8.0, 0.0, 0.0)
	var swallow_res: String = player.receive_projectile(test_proj)
	test_proj.free()
	_assert(swallow_res == "parried" and player.has_swallowed_projectile and is_equal_approx(Engine.time_scale, 0.0), "D-60 swallow must truly freeze Engine.time_scale == 0.0")
	player._tick_swallow_freeze(EevoPlayer.SWALLOW_AIM_DURATION * 0.5)
	var mid_ratio: float = player.get_swallow_arrow_ratio()
	_assert(mid_ratio >= 0.40 and mid_ratio <= 0.60 and player._swallow_aim_arrow.scale.x >= 0.40 and player._swallow_aim_arrow.scale.x <= 0.60, "D-60 arrow length must shrink linearly to ~0.5 halfway (got %.2f)" % mid_ratio)
	player._tick_swallow_freeze(EevoPlayer.SWALLOW_AIM_DURATION * 0.6)
	_assert(not player.has_swallowed_projectile and is_equal_approx(Engine.time_scale, 1.0) and not player._swallow_aim_arrow.visible, "D-60 timeout must unfreeze Engine.time_scale=1.0, hide arrow, and auto-fire")
	for p in get_nodes_in_group(&"enemy_projectiles"):
		p.queue_free()

	# 11. 击败 → permanently_defeated 防复活；R 秒重打恢复 60/60 P1
	boss.phase = 2
	boss.hp = 3
	boss.on_heavy_parried(player.global_position, Vector3.UP)
	boss.apply_damage_with_phase_lock(10, &"jackpot")
	_assert(boss.is_defeated and boss.permanently_defeated and boss.hp == 0, "Defeating Boss must set permanently_defeated")
	scene.call("escape_reset")
	_assert(boss.is_defeated and boss.hp == 0, "escape_reset must NEVER resurrect defeated Boss")
	scene.call("full_retry_reset")
	_assert(not boss.is_defeated and boss.hp == 60 and boss.phase == 1 and not scene.jackpot_boosted, "R retry must cleanly restore 60/60 P1")

	# 12. 慢镜教学安全核验
	boss.force_retry_reset()
	boss._start_heavy_telegraph()
	boss._state_timer = 0.30
	boss._process_heavy_telegraph(0.016)
	_assert(boss.is_tutorial_slowmo_active and is_equal_approx(Engine.time_scale, 0.35), "First heavy charge last 0.35s must trigger 0.35x slow-mo")
	boss._end_tutorial_slowmo()
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Ending tutorial slow-mo must restore time_scale=1.0")

	Engine.time_scale = 1.0
	_clear_inputs()
	await create_timer(0.10, true, false, true).timeout
	if is_instance_valid(scene):
		scene.queue_free()
	await process_frame

	if _failures.is_empty():
		print("BOSS PINBALL SMOKE PASS: all checks succeeded!")
		quit(0)
	else:
		print("BOSS PINBALL SMOKE FAILED (%d issues):" % _failures.size())
		for f in _failures:
			print(" - " + f)
		quit(1)
