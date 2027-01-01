extends SceneTree

## F6「双向弹球狂欢白盒」（双层弹反 + 4 件套最小弹球厅）Headless 冒烟测试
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
	_assert(player.flipper_override_active, "F6 must enable flipper_override_active on player")
	_assert(is_equal_approx(player.tuck_drain, 0.0), "Light LB tuck_drain must be 0.0")
	_assert(is_equal_approx(cam.fov, 42.0), "Camera fov must be 42 deg")
	_assert(get_nodes_in_group(&"spike_hazards").is_empty(), "F6 arena must have zero spikes (D-40)")

	# 1. 验证 4 面墙厚度 >= 1.0m 且无左墙漏缝
	for wname in ["Floor", "Ceiling", "LeftWall", "RightWall"]:
		var w := scene.get_node_or_null("Arena/" + wname + "/CollisionShape3D") as CollisionShape3D
		_assert(w != null and w.shape is BoxShape3D, wname + " collider missing")
		var bs := (w.shape as BoxShape3D).size
		if wname == "Floor" or wname == "Ceiling":
			_assert(bs.y >= 1.0, wname + " thickness must be >= 1.0m")
		else:
			_assert(bs.x >= 1.0, wname + " thickness must be >= 1.0m")

	# 2. 轻弹反单按 LB：0 耗蓝 + 力竭可用 + 停在 BELL_TUCK 禁静止回蓝 + 力竭不锁跳跃 + 成功解除力竭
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
	_assert(is_equal_approx(player.normal_energy, 0.0) and not player.is_regenerating, "Holding LB in BELL_TUCK must drain 0 and forbid stationary regen (D-35, energy=%.2f regen=%s)" % [player.normal_energy, str(player.is_regenerating)])
	# 力竭时按住 LB 仍可跳跃防卡坑
	Input.action_press(&"jump_glide")
	await physics_frame
	_assert(player.velocity.y > 10.0, "Exhausted LB must NOT lock jump (got vy=%.2f)" % player.velocity.y)
	Input.action_release(&"jump_glide")
	Input.action_release(&"bell_tuck")
	await physics_frame

	# 冷却检查：松键并等 0.24s 窗口结束后（进入 0.24s~0.42s 破绽期），再次按 LB 不开新窗！
	for _f in range(16):
		await physics_frame
	_assert(player._parry_window_timer <= 0.0 and player._parry_cooldown_timer > 0.05, "After 0.24s window expires, 0.42s cooldown must still be active (cd=%.3f)" % player._parry_cooldown_timer)
	Input.action_press(&"bell_tuck")
	await physics_frame
	_assert(player._parry_window_timer <= 0.0, "Pressing LB during 0.18s cooldown gap must NOT open parry window")
	Input.action_release(&"bell_tuck")
	await physics_frame

	# 等冷却归零，验证轻弹反成功 → 立刻清冷却为 0.0s、回满 100% 蓝、解除力竭、+1 爆槽
	player._parry_cooldown_timer = 0.0
	player.normal_energy = 0.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = true
	Input.action_press(&"bell_tuck")
	await physics_frame
	_assert(player._parry_window_timer > 0.0, "Light LB after cooldown must open parry window")
	player._trigger_parry_success(null, false, &"light")
	_assert(is_equal_approx(player._parry_cooldown_timer, 0.0), "Successful parry must immediately reset cooldown to 0.0s")
	_assert(is_equal_approx(player.normal_energy, 100.0) and not player.energy_exhausted and player.overcharge_energy >= 99.0, "Light parry success while exhausted must refill 100%, clear exhaustion, and +1 overcharge")
	Input.action_release(&"bell_tuck")
	await physics_frame

	# 3. 轻 LB（窗内 & 窗外）硬接 &"heavy" 重冲 → 震飞 ~4.0m + 扣 40% 留 >=1.0 不烧爆槽不力竭；空蓝扣 1 HP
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
	_assert(is_equal_approx(player.normal_energy, 1.0), "Light vs heavy with 25 energy must clamp down to min 1.0 (got %.2f)" % player.normal_energy)
	_assert(is_equal_approx(player.overcharge_energy, 100.0) and not player.energy_exhausted, "Light vs heavy must NOT burn overcharge or exhaust player")
	_assert(player.hp == EevoPlayer.MAX_HP, "Light vs heavy with normal_energy > 0 must NOT hurt HP")
	# 模拟 0.25s 物理步检查震飞距离（约 4.0m）
	for _f in range(16):
		await physics_frame
	var knock_dist: float = absf(player.global_position.x - start_x)
	_assert(knock_dist >= 3.2 and knock_dist <= 4.8, "Light vs heavy knockback must push ~4.0m (got %.2f)" % knock_dist)

	# 窗外空蓝硬接 heavy → 扣 1 HP
	player.reset_for_playground(Vector3(-4.0, 0.72, 0.0))
	player.normal_energy = 0.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = true
	player.hp = EevoPlayer.MAX_HP
	player._parry_window_timer = 0.0
	player.current_state = EevoPlayer.MoveState.BELL_TUCK
	player._trigger_light_vs_heavy_guard_break(boss)
	_assert(player.hp == EevoPlayer.MAX_HP - 1, "Light vs heavy at 0 energy must deal 1 HP damage")
	player.reset_for_playground(Vector3(-7.6, 0.72, 0.0))

	# 4. B+LB 0.12s 双向升格（总窗封顶 0.32s）+ 过窗退回无盾黑铁球 + 0.55s 冷却 + 熔金厚钟罩视觉
	player.normal_energy = 100.0
	player.energy_exhausted = false
	boss._enter_state(BossPinballBeetle.BossState.DORMANT, 0.0)
	Input.action_press(&"bell_tuck")
	await physics_frame
	await physics_frame
	var elapsed_before_b: float = player._parry_elapsed
	Input.action_press(&"iron_ball")
	for _f in range(4):
		await physics_frame
	_assert(player.get_active_parry_tier() == &"heavy", "Pressing B within 0.12s after LB must upgrade to heavy parry")
	_assert(player._parry_elapsed + player._parry_window_timer <= 0.321, "Upgraded heavy parry total window must cap at <= 0.32s (got %.3f)" % (player._parry_elapsed + player._parry_window_timer))
	_assert(player._parry_cooldown_timer >= 0.42, "Heavy parry cooldown must start at 0.55s total")
	_assert(player._heavy_bell_shield != null and player._heavy_bell_shield.visible, "Heavy parry window must show molten-gold thick shield")
	_assert(player._iron_wobble_pivot != null and player._iron_wobble_pivot.visible and player._iron_wobble_pivot.scale.x < 0.9, "Heavy parry must keep black iron ball half-exposed below shield (scale=%.3f)" % player._iron_wobble_pivot.scale.x)
	# 死按 B+LB 直到 0.28s/0.32s 过窗：必须退回无盾 IRON_BALL！
	for _f in range(25):
		await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_BALL and player._parry_window_timer <= 0.0, "Holding B+LB past window must stay in unshielded IRON_BALL (D-60)")
	_assert(not player._heavy_bell_shield.visible, "Molten-gold heavy shield must hide immediately after window expires")
	Input.action_release(&"iron_ball")
	Input.action_release(&"bell_tuck")
	await physics_frame

	# 5. B+LB 力竭禁用重钟
	player.reset_for_playground(Vector3(-7.6, 0.72, 0.0))
	player.energy_exhausted = true
	player.normal_energy = 0.0
	Input.action_press(&"iron_ball")
	Input.action_press(&"bell_tuck")
	await physics_frame
	_assert(player.current_state != EevoPlayer.MoveState.IRON_BALL and player.get_active_parry_tier() != &"heavy", "Exhausted B+LB must be blocked")
	_clear_inputs()
	await physics_frame

	# 6. 重钟对撞爆飞双方 (主角 26~28 / Boss 25~28) + 狂欢态 0 碰撞伤 + 香蕉弧 + 2.2s 阻尼 + 3.4s 硬收尾 + 6 子步防穿墙
	player.reset_for_playground(Vector3(-2.0, 0.72, 0.0))
	boss.force_retry_reset()
	boss.global_position = Vector3(1.0, 0.0, 0.0)
	boss._enter_state(BossPinballBeetle.BossState.HEAVY_CHARGE, 1.0)
	boss.attack_weight = &"heavy"
	var clash_b_spd: float = 0.0
	var clash_p_spd: float = 0.0
	boss.on_heavy_parried(player.global_position, Vector3.UP)
	clash_b_spd = boss.velocity.length()
	clash_p_spd = player.velocity.length()
	_assert(clash_b_spd >= 24.9 and clash_b_spd <= 28.1, "Heavy clash Boss speed must be 25~28 m/s (got %.2f)" % clash_b_spd)
	_assert(clash_p_spd >= 25.9 and clash_p_spd <= 28.1, "Heavy clash Player speed must be 26~28 m/s (got %.2f)" % clash_p_spd)
	_assert(player.is_pinball_rally_active() and boss.state == BossPinballBeetle.BossState.PINBALL_FLIGHT, "Heavy clash must launch both into pinball rally")
	_assert(boss.has_succeeded_heavy_parry_once and not boss.is_tutorial_slowmo_active, "First heavy parry must disable tutorial slow-mo")

	# 狂欢态 0 碰撞伤
	player.hp = EevoPlayer.MAX_HP
	player.global_position = boss.get_hit_center()
	player._check_enemy_overlap()
	_assert(player.hp == EevoPlayer.MAX_HP, "Pinball rally must deal 0 contact damage to player")

	# 香蕉弧侧向加速保持速率大小
	player.enter_pinball_rally(Vector3(20.0, 0.0, 0.0), 3.4)
	var spd_before_banana: float = player.velocity.length()
	player._process_pinball_rally(0.05, Vector2(0.0, 1.0))
	_assert(player.velocity.y > 0.5 and absf(player.velocity.length() - spd_before_banana) < 0.05, "Banana curve must steer laterally while preserving speed magnitude")

	# 6 子步防穿墙（NORMAL 态 + _pinball_rally_active + 32 m/s）
	player.enter_pinball_rally(Vector3(32.0, 0.0, 0.0), 3.4)
	player.global_position = Vector3(9.5, 6.0, 0.0)
	for _f in range(18):
		await physics_frame
	_assert(player.global_position.x <= 12.1 and player.global_position.x >= -12.1 and player.global_position.y >= -0.1 and player.global_position.y <= 12.9, "High-speed rally with 6 substeps must NEVER tunnel out of 24x12.8 arena (got %s)" % str(player.global_position))

	# 2.2s 后线性阻尼 + 3.4s 硬收尾 + extend_pinball_rally 封顶 5.0s
	player.enter_pinball_rally(Vector3(28.0, 0.0, 0.0), 3.4)
	player.extend_pinball_rally(1.0)
	_assert(is_equal_approx(player._pinball_rally_duration, 4.4), "Extend +1.0s should raise duration 3.4->4.4")
	player.extend_pinball_rally(2.0)
	_assert(is_equal_approx(player._pinball_rally_duration, 5.0), "Rally duration must cap at 5.0s")
	player._pinball_rally_timer = 2.25
	var spd_pre_damp: float = player.velocity.length()
	player._process_pinball_rally(0.10, Vector2.ZERO)
	_assert(player.velocity.length() < spd_pre_damp, "Past 2.2s linear damping 1.6/s must reduce speed")
	player._pinball_rally_timer = 5.01
	player._process_pinball_rally(0.02, Vector2.ZERO)
	_assert(not player.is_pinball_rally_active(), "Rally must hard-stop when reaching duration limit")

	# 7. 3 颗赤铜圆蘑菇撞柱：防水平死弹 + 上限 10 + 回蓝 +10 + 狂热双倍伤 + 五声音阶
	var anti_flat: Vector3 = scene.call("compute_bumper_bounce_dir", Vector3(1.0, 0.02, 0.0), false)
	_assert(absf(anti_flat.y) >= 0.33, "Bumper must lift near-horizontal dir.y to ±0.35 (got %.3f)" % anti_flat.y)
	scene.bumper_hits_this_wave = 0
	scene.fever_timer = 0.0
	boss.force_retry_reset()
	boss._enter_state(BossPinballBeetle.BossState.PINBALL_FLIGHT, 0.0)
	player.normal_energy = 20.0
	scene._bumper_boss_cd.assign([0.0, 0.0, 0.0])
	var hit_ok: bool = scene.call("apply_bumper_hit_to_boss", 0, Vector3.UP)
	_assert(hit_ok and boss.hp == 47 and is_equal_approx(player.normal_energy, 30.0) and scene.bumper_hits_this_wave == 1, "Normal bumper hit: 1 HP Boss dmg, +10 blue, combo=1")
	scene.bumper_hits_this_wave = 10
	scene._bumper_boss_cd.assign([0.0, 0.0, 0.0])
	var capped_hit: bool = scene.call("apply_bumper_hit_to_boss", 0, Vector3.UP)
	_assert(not capped_hit and boss.hp == 47, "Wave bumper cap (10) must stop further combo/damage hits")

	# 8. Y 拨板 flipper_override_active（不发 2.6s 长钟声与大金环）+ 拍中 28 m/s 续 +1.0s + 0.35s 自动 18 m/s 兜底 + 底中软弹簧垫
	player.reset_for_playground(Vector3(-3.6, 1.35, 0.0))
	player.enter_pinball_rally(Vector3(0.0, -12.0, 0.0), 3.4)
	player.is_chiming = false
	var pulse_seen: Array[bool] = [false]
	var pulse_cb := func() -> void: pulse_seen[0] = true
	player.flipper_pulse_triggered.connect(pulse_cb)
	Input.action_press(&"chime")
	await physics_frame
	Input.action_release(&"chime")
	player.flipper_pulse_triggered.disconnect(pulse_cb)
	_assert(pulse_seen[0] and not player.is_chiming, "Y with flipper_override_active must emit flipper_pulse_triggered and NOT start 2.6s chime")
	_assert(absf(player.velocity.length() - 28.0) < 0.2, "Flipper slap must launch ball at 28 m/s (got %.2f)" % player.velocity.length())
	_assert(is_equal_approx(player._pinball_rally_duration, 4.4), "Flipper slap must extend rally duration by +1.0s")
	# 0.35s 自动托起兜底（先清掉上一拍 Y 的 0.25s 主动拍击窗）
	player.exit_pinball_rally()
	scene.flipper_active_timer = 0.0
	player.global_position = Vector3(-3.6, 1.35, 0.0)
	player.velocity = Vector3.ZERO
	scene._flipper_cd_player = 0.0
	scene._flipper_rest_player = 0.34
	scene.call("_check_flippers", 0.02)
	_assert(absf(player.velocity.length() - 18.0) < 0.3 and player.velocity.y > 10.0, "Flipper auto-rescue after 0.35s must toss ball at 18 m/s upward (got %.2f)" % player.velocity.length())
	# 底中软弹簧垫
	player.global_position = Vector3(0.0, 0.72, 0.0)
	player.velocity = Vector3(0.0, -4.0, 0.0)
	player.normal_energy = 50.0
	scene._spring_cd_player = 0.0
	scene.call("_check_spring_pad")
	_assert(is_equal_approx(player.velocity.y, 14.0) and is_equal_approx(player.normal_energy, 65.0), "Center spring pad must give vy=14.0 and +15 energy")

	# 9. 光滑弧形铜笠防跳背：直立 B/F = 0 伤敲锣弹飞 (vx=±10, vy=11)；翻肚皮最多 1 次 B/F = 4 伤
	boss.force_retry_reset()
	boss.global_position = Vector3(0.0, 0.0, 0.0)
	player.global_position = Vector3(1.0, 2.0, 0.0)
	var reject_ok: bool = boss.take_damage(2, Vector3.DOWN, true, true, &"iron_ball")
	var rej_v: Vector3 = boss.get_rejected_heavy_bounce_vel()
	_assert(not reject_ok and boss.hp == 48 and is_equal_approx(absf(rej_v.x), 10.0) and is_equal_approx(rej_v.y, 11.0), "Smooth copper cap must reject upright B/F with 0 dmg & bounce (±10, 11)")
	boss._enter_state(BossPinballBeetle.BossState.STUN_FLIPPED, 2.0)
	var belly1: bool = boss.take_damage(2, Vector3.DOWN, true, true, &"iron_ball")
	var belly2: bool = boss.take_damage(2, Vector3.DOWN, true, true, &"iron_ball")
	_assert(belly1 and not belly2 and boss.hp == 44, "Flipped Boss must accept exactly 1 B/F slam for 4 dmg (48->44)")

	# 10. 顶棚 JACKPOT 金钟：10 HP + 4.0s 冷却 + 18 金屑 + 6.0s 狂热双倍撞柱伤 + 24+24 硬锁转阶段
	scene.jackpot_cooldown_timer = 0.0
	scene.fever_timer = 0.0
	boss.hp = 28
	boss.phase = 1
	player.normal_energy = 10.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = true
	var jp_ok: bool = scene.call("trigger_boss_jackpot")
	_assert(jp_ok and boss.hp == 24 and boss.phase == 2, "Jackpot (10 dmg) from 28 HP must HARD LOCK at 24 HP and enter P2 (24+24)")
	_assert(is_equal_approx(scene.jackpot_cooldown_timer, 4.0), "Jackpot reload cooldown must be 4.0s")
	_assert(scene.last_jackpot_particle_count == 18, "Jackpot gold flakes must cap strictly at 18")
	_assert(is_equal_approx(scene.fever_timer, 6.0), "Jackpot must trigger 6.0s golden fever")
	_assert(is_equal_approx(player.normal_energy, 100.0) and not player.energy_exhausted and player.overcharge_energy >= 99.0, "Jackpot must refill 100%, clear exhaustion, and +1 overcharge")
	# 狂热期撞柱伤害翻倍 = 2 HP
	scene.bumper_hits_this_wave = 0
	scene._bumper_boss_cd.assign([0.0, 0.0, 0.0])
	boss._enter_state(BossPinballBeetle.BossState.PINBALL_FLIGHT, 0.0)
	scene.call("apply_bumper_hit_to_boss", 0, Vector3.UP)
	_assert(boss.hp == 22, "Fever bumper hit must deal doubled 2 HP dmg (24->22)")
	# 冷却期内不可再触发
	_assert(not bool(scene.call("trigger_boss_jackpot")), "Jackpot during 4.0s cooldown must reject re-trigger")

	# 11. 防卡死保底救援（0.35s 位移 < 0.25m → 18 m/s 弹向 (0, 5.5)）
	player.enter_pinball_rally(Vector3(12.0, 0.0, 0.0), 3.4)
	player.global_position = Vector3(-10.0, 1.0, 0.0)
	scene._player_stuck_anchor = player.global_position
	scene._player_stuck_timer = 0.0
	scene.call("_check_player_anti_stuck", 0.36)
	_assert(scene.player_stuck_rescues == 1 and absf(player.velocity.length() - 18.0) < 0.2, "Anti-stuck rescue must pop stuck player toward (0, 5.5) at 18 m/s")

	# 12. 击败 → permanently_defeated 防脱战复活；R 秒重打恢复 48/48 P1
	boss.phase = 2
	boss.hp = 3
	boss._enter_state(BossPinballBeetle.BossState.PINBALL_FLIGHT, 0.0)
	boss.apply_damage_with_phase_lock(10, &"jackpot")
	_assert(boss.is_defeated and boss.permanently_defeated and boss.hp == 0, "Defeating Boss must set is_defeated & permanently_defeated")
	scene.call("escape_reset")
	_assert(boss.is_defeated and boss.permanently_defeated and boss.hp == 0, "escape_reset must NEVER resurrect permanently_defeated Boss")
	scene.call("full_retry_reset")
	_assert(not boss.is_defeated and not boss.permanently_defeated and boss.hp == 48 and boss.phase == 1, "R retry must cleanly restore Boss to 48/48 P1")

	# 13. 慢镜教学安全核验：前 2 次重冲触发 0.35x 慢镜，成功后不再触发
	boss.force_retry_reset()
	boss.heavy_charges_started = 0
	boss.has_succeeded_heavy_parry_once = false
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
