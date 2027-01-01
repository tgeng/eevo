extends SceneTree

## A4「星盘司球翁 · 0.0g 失重斯诺克台球（F7）」Headless 冒烟测试
## 覆盖：
## 1. 26×14m SOLID(0) 厚 1.5m 边界、零 BRITTLE 承重墙、零尖刺、0.0g 重力、稳镜 (0,7.0,22.8) fov=42°
## 2. 开局 1 母球 + 6 彩玉球 + 1 黑 8 球 & 6 口星渊球袋
## 3. 2 次反库虚线计算（bounce_count == 2 + 撞球鬼球与目标球传球轨迹）
## 4. 真时停 Engine.time_scale == 0.0（真实墙钟 1.3s + 线性缩减金箭头 + 松键/超时自动出杆恢复 1.0）
## 5. 母球撞彩球纯解析 2D 弹性传递 + 玩家归属链式传递
## 6. 彩球入袋 8 HP / 连袋暴击 12 HP + 满蓝 + 1 爆槽
## 7. 未清彩球误进黑 8 安全归位无罚死（D-31）& Boss 自进彩球不伤自身（D-68）
## 8. 清完彩球黑 8 亮金解锁 -> 入袋 20 HP 核爆清台
## 9. Boss 4 大招式（玉杆点射 can_swallow=true、扫杆轻 LB 晕 1.8s + X/J 2 HP、重推 B+LB 顶飞母球 28 m/s、P2 36 HP 硬锁重摆残局）
## 10. D-72 高位护栏退门 (-11.8, 12.2)、permanently_defeated 防复活、R 重打恢复 time_scale == 1.0

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("BILLIARDS SMOKE FAIL: " + msg)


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
	_assert(player != null and boss != null and cam != null and escape_zone != null, "Core F7 nodes missing")
	_assert(not ((boss as Node) is TestEnemy), "BossBilliards must NOT extend TestEnemy")

	# 1. SOLID(0) 边界、厚 >= 1.5m、零 BRITTLE、零尖刺、0.0g、稳镜 (0,7.0,22.8) fov=42°
	_assert(is_zero_approx(player.gravity_strength), "player.gravity_strength MUST be 0.0")
	_assert(cam.position.is_equal_approx(Vector3(0.0, 7.0, 22.8)), "Camera position must be (0.0, 7.0, 22.8), got %s" % str(cam.position))
	_assert(is_equal_approx(cam.fov, 42.0), "Camera fov must be 42.0 deg")
	_assert(get_nodes_in_group(&"spike_hazards").is_empty(), "F7 arena must have ZERO spikes")
	_assert(escape_zone.position.distance_to(Vector3(-11.8, 12.2, 0.0)) < 0.05, "D-72 escape door must sit at (-11.8, 12.2)")

	for wname in ["Floor", "Ceiling", "LeftWall", "RightWall"]:
		var ws := scene.get_node_or_null("Arena/" + wname) as WallSurface
		_assert(ws != null and ws.surface_kind == WallSurface.SurfaceKind.SOLID, wname + " must be SOLID(0)")
		var col := scene.get_node_or_null("Arena/" + wname + "/CollisionShape3D") as CollisionShape3D
		var bs := (col.shape as BoxShape3D).size
		if wname == "Floor" or wname == "Ceiling":
			_assert(bs.y >= 1.5 and bs.x >= 26.0, wname + " size invalid: %s" % str(bs))
		else:
			_assert(bs.x >= 1.5 and bs.y >= 14.0, wname + " size invalid: %s" % str(bs))
	var brittle_found: Array[String] = []
	_find_brittle_walls(scene.get_node("Arena"), brittle_found)
	_assert(brittle_found.is_empty(), "Arena must have ZERO BRITTLE walls: %s" % str(brittle_found))

	# 2. 1 母球 + 6 彩玉球 + 1 黑 8 球 & 6 口球袋
	_assert(scene.balls.size() == 8, "Must have 8 balls total (1+6+1), got %d" % scene.balls.size())
	_assert(int(scene.call("remaining_color_balls")) == 6, "Opening rack must have 6 color balls")
	_assert(scene.POCKET_POSITIONS.size() == 6, "Must have 6 star-abyss pockets")
	_assert(boss.max_hp == 72 and BossBilliards.PHASE_2_THRESHOLD == 36, "Boss must be 72 HP (36+36)")

	# 3. 2 次反库虚线轨迹解析计算（斜向避开中袋，精准打出 2 次反库！）
	var traj_bank: Dictionary = scene.call("compute_2_bounce_trajectory", Vector2(-8.0, 2.5), Vector2(0.75, 0.66).normalized(), 0.42, 0, 2, 60.0)
	_assert(int(traj_bank["bounce_count"]) == 2, "Bank ray must compute 2 cushion reflections (got %d)" % int(traj_bank["bounce_count"]))
	_assert((traj_bank["bounce_points"] as Array).size() == 2, "Must return 2 bounce marker points")
	# 直线瞄向第 1 颗彩玉球 -> 鬼球接触点 + 目标球传球虚线
	var cue_idx: int = int(scene.call("find_cue_ball_index"))
	var traj_hit: Dictionary = scene.call("compute_2_bounce_trajectory", scene.balls[cue_idx]["pos"], Vector2.RIGHT, 0.42, cue_idx, 2, 44.0)
	_assert(int(traj_hit["hit_ball_idx"]) >= 0 and (traj_hit["target_ray_points"] as Array).size() >= 2, "Aiming at color ball must populate ghost hit and target knock-on ray")

	# 4. 真时停 time_scale == 0.0 + 真实墙钟 1.3s 线性缩减金箭头 + 超时恢复 1.0 并出杆
	_clear_inputs()
	Engine.time_scale = 1.0
	_assert(bool(scene.call("enter_aim_freeze", cue_idx, false, false, Vector2.RIGHT)), "enter_aim_freeze must succeed")
	_assert(scene.aim_freeze_active and is_equal_approx(Engine.time_scale, 0.0), "AIM_FREEZE must set Engine.time_scale == 0.0")
	_assert(is_equal_approx(float(scene.call("get_aim_arrow_ratio")), 1.0), "Arrow ratio must start at 1.0")
	scene.call("tick_aim_freeze", 0.65)
	var mid_ratio: float = float(scene.call("get_aim_arrow_ratio"))
	_assert(mid_ratio >= 0.45 and mid_ratio <= 0.55, "Arrow ratio at 0.65/1.30s must be ~0.50 (got %.2f)" % mid_ratio)
	scene.call("tick_aim_freeze", 0.70)
	_assert(not scene.aim_freeze_active and is_equal_approx(Engine.time_scale, 1.0), "Aim freeze timeout must restore time_scale == 1.0")
	_assert((scene.balls[cue_idx]["vel"] as Vector2).length() > 20.0 and bool(scene.balls[cue_idx]["owned_by_player"]), "Firing must launch player-owned cue ball fast")

	# 5. 纯解析 2D 弹性碰撞传递（母球撞彩球 -> 速度与玩家归属传递！）
	scene.call("full_retry_reset")
	boss._enter_state(BossBilliards.BossState.DORMANT, 0.0)
	scene.balls[0]["pos"] = Vector2(0.0, 7.0)
	scene.balls[0]["vel"] = Vector2(16.0, 0.0)
	scene.balls[0]["owned_by_player"] = true
	scene.balls[1]["pos"] = Vector2(1.0, 7.0)
	scene.balls[1]["vel"] = Vector2.ZERO
	scene.balls[1]["owned_by_player"] = false
	for _i in range(2, scene.balls.size()):
		scene.balls[_i]["pos"] = Vector2(-10.0, 2.0 + float(_i) * 1.4)
		scene.balls[_i]["vel"] = Vector2.ZERO
	for _f in range(6):
		scene.call("_step_billiards_physics", 0.016)
	_assert((scene.balls[1]["vel"] as Vector2).x > 10.0, "Elastic collision must transfer velocity from cue to color ball (got vx=%.2f)" % (scene.balls[1]["vel"] as Vector2).x)
	_assert(bool(scene.balls[1]["owned_by_player"]), "Elastic collision must transfer player ownership down the chain")

	# 6. 彩球入袋 8 HP / 连袋暴击 12 HP + 满蓝 + 1 爆槽
	scene.call("full_retry_reset")
	boss._enter_state(BossBilliards.BossState.DORMANT, 0.0)
	player.normal_energy = 15.0
	player.energy_exhausted = true
	player.overcharge_energy = 0.0
	# 先验证非玩家归属彩球入袋不扣 Boss 血（D-68）
	scene.balls[1]["owned_by_player"] = false
	scene.call("force_pocket_ball", 1, 2)
	_assert(boss.hp == 72 and not scene.balls[1]["in_pocket"], "Boss-owned color ball pocket must safely respawn and deal 0 dmg (D-68)")

	# 玩家第 1 颗彩玉球 -> 8 HP (72->64) + 满蓝 + 1 爆槽
	scene.balls[1]["owned_by_player"] = true
	scene.call("force_pocket_ball", 1, 2)
	_assert(boss.hp == 64 and scene.last_pocket_damage == 8, "First player color ball pocket must deal 8 HP (got hp=%d, dmg=%d)" % [boss.hp, scene.last_pocket_damage])
	_assert(is_equal_approx(player.normal_energy, 100.0) and not player.energy_exhausted and player.overcharge_energy >= 99.0, "Pocket must refill energy and grant +1 overcharge")

	# 2.2s 内第 2 颗彩玉球 -> 连袋暴击 12 HP (64->52)
	scene.balls[2]["owned_by_player"] = true
	scene.call("force_pocket_ball", 2, 1)
	_assert(boss.hp == 52 and scene.last_pocket_damage == 12, "Combo color ball pocket within 2.2s must deal 12 HP (got hp=%d, dmg=%d)" % [boss.hp, scene.last_pocket_damage])

	# 7. 未清彩球误进黑 8 安全归位无罚死（D-31）
	var b8_idx: int = int(scene.call("find_black8_index"))
	scene.balls[b8_idx]["owned_by_player"] = true
	var hp_before_foul: int = player.hp
	var boss_hp_before_foul: int = boss.hp
	scene.call("force_pocket_ball", b8_idx, 0)
	_assert(not scene.black8_unlocked and not scene.balls[b8_idx]["in_pocket"] and scene.black8_foul_resets == 1, "Premature Black-8 sink must safely reset Black-8")
	_assert(player.hp == hp_before_foul and boss.hp == boss_hp_before_foul, "Premature Black-8 sink must deal 0 penalty dmg to player or boss (D-31)")

	# 8. P2 36 HP 硬锁转阶段 + 重摆残局 + 清完彩球黑 8 亮金解锁 -> 20 HP 核爆清台！
	scene.call("full_retry_reset")
	boss._enter_state(BossBilliards.BossState.DORMANT, 0.0)
	boss.apply_damage_with_phase_lock(45, &"billiards_ball")
	_assert(boss.hp == 36 and boss.phase == 2, "P1 damage crossing 36 must hard-lock at 36 HP and enter P2 (got hp=%d, p=%d)" % [boss.hp, boss.phase])
	boss._state_timer = 0.01
	boss._physics_process(0.02)
	_assert(boss.state == BossBilliards.BossState.RE_RACK and boss.re_rack_count == 1, "P2 transition must trigger RE_RACK")
	_assert(int(scene.call("remaining_color_balls")) == 4, "P2 RE_RACK must place 4 fresh endgame color balls (got %d)" % int(scene.call("remaining_color_balls")))

	# 清完剩余 4 颗彩球（非连袋）验证黑 8 解锁 + 20 HP 核爆清台！
	boss.hp = 52 # 临时抬高到 52，确认 4×8=32 后余 20 HP 可完整核验 Black-8 恰好扣 20 HP 到 0！
	boss.phase = 2
	for bi in range(scene.balls.size()):
		if scene.balls[bi]["kind"] == &"color" and not scene.balls[bi]["in_pocket"]:
			scene.combo_timer = 0.0
			scene.balls[bi]["owned_by_player"] = true
			scene.call("force_pocket_ball", bi, 4)
	_assert(int(scene.call("remaining_color_balls")) == 0 and scene.black8_unlocked, "Clearing all color balls must unlock molten-gold Black-8")
	_assert(boss.hp == 20, "After clearing 4 non-combo color balls from 52 HP, Boss should sit at 20 HP (got %d)" % boss.hp)
	scene.balls[b8_idx]["owned_by_player"] = true
	scene.call("force_pocket_ball", b8_idx, 5)
	_assert(scene.last_black8_damage == 20 and boss.hp == 0 and boss.is_defeated and boss.permanently_defeated, "Unlocked Black-8 must deal 20 HP explosion and permanently defeat Boss")

	# 8b. 脱战绝不复活已击败 Boss
	scene.call("escape_reset")
	_assert(boss.is_defeated and boss.permanently_defeated and boss.hp == 0, "escape_reset must NEVER resurrect defeated Boss")

	# 9. Boss 4 大招式 + X/J 伤害 + 轻 LB 扫杆晕 1.8s + B+LB 重推顶飞母球 28 m/s
	scene.call("full_retry_reset")
	_assert(boss.hp == 72 and boss.phase == 1 and not boss.permanently_defeated, "full_retry_reset must restore 72/72 P1")

	# 9a. 玉杆点射 can_swallow == true + 吞弹在 time_scale=0.0 下立刻升级为 1.3s 台球瞄准！
	for p in get_nodes_in_group(&"enemy_projectiles"):
		p.queue_free()
	boss._start_jade_shot()
	boss._fire_single_jade_orb()
	var orbs := get_nodes_in_group(&"enemy_projectiles")
	_assert(not orbs.is_empty() and bool(orbs[0].get("can_swallow")) == true, "Boss jade shot must spawn swallowable EnemyProjectile")
	if not orbs.is_empty():
		player.reset_for_playground(Vector3(-4.0, 7.0, 0.0))
		player.gravity_strength = 0.0
		player._parry_window_timer = 0.25
		player._parry_tier = &"light"
		var res_sw: String = player.receive_projectile(orbs[0] as EnemyProjectile)
		_assert(res_sw == "parried" and player.has_swallowed_projectile and is_equal_approx(Engine.time_scale, 0.0), "Player must swallow Boss jade orb into time freeze")
		scene.call("_process", 0.0)
		_assert(scene.aim_freeze_active and not player.has_swallowed_projectile and is_equal_approx(Engine.time_scale, 0.0), "_process must promote swallowed jade orb to 1.3s billiards aim freeze immediately")
		scene.call("fire_aimed_shot")
		_assert(not scene.aim_freeze_active and is_equal_approx(Engine.time_scale, 1.0), "Firing promoted shot must restore time_scale == 1.0")
	for p in get_nodes_in_group(&"enemy_projectiles"):
		p.queue_free()

	# 9b. 直线清台扫杆 -> 0 耗轻 LB 弹反震晕 1.8s -> X/J 每刀 2 HP
	player.reset_for_playground(Vector3(5.8, 7.0, 0.0))
	player.gravity_strength = 0.0
	player.normal_energy = 0.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = true
	boss.global_position = Vector3(7.6, 7.0, 0.0)
	boss._start_sweep_telegraph()
	_assert(boss.attack_weight == &"light" and boss.is_parryable, "CUE_SWEEP_LIGHT must be light & parryable")
	Input.action_press(&"bell_tuck")
	await physics_frame
	Input.action_release(&"bell_tuck")
	_assert(boss.state == BossBilliards.BossState.STUNNED and boss.stun_timer >= 1.65, "Light LB must parry sweep and stun >= 1.65s (got state=%s, stun=%.2f)" % [str(boss.state), boss.stun_timer])
	_assert(is_equal_approx(player.normal_energy, 100.0) and not player.energy_exhausted, "Light LB parry must refill energy")
	var hp_pre_whip: int = boss.hp
	boss.take_damage(1, Vector3.RIGHT, false, true, &"whip")
	_assert(boss.hp == hp_pre_whip - 2, "X/J whip during STUNNED must deal 2 HP (before=%d, after=%d)" % [hp_pre_whip, boss.hp])

	# 9c. 蓄力弧线重推 -> B+LB 重钟顶飞母球 28 m/s (owned_by_player = true)
	boss.force_retry_reset()
	boss._start_heavy_telegraph()
	_assert(boss.attack_weight == &"heavy" and boss.is_parryable, "HEAVY_ARC_PUSH must be heavy & parryable")
	boss.on_heavy_parried(player.global_position, Vector3.RIGHT)
	_assert((scene.balls[0]["vel"] as Vector2).length() >= 27.5 and bool(scene.balls[0]["owned_by_player"]), "Heavy parry must launch player-owned cue ball at ~28 m/s")

	# 10. AIM_FREEZE 中按 R 重打必然恢复 Engine.time_scale == 1.0！
	_clear_inputs()
	scene.call("enter_aim_freeze", 0, true, false, Vector2.RIGHT)
	_assert(is_equal_approx(Engine.time_scale, 0.0), "Precondition: AIM_FREEZE active")
	scene.call("full_retry_reset")
	_assert(not scene.aim_freeze_active and is_equal_approx(Engine.time_scale, 1.0) and boss.hp == 72, "full_retry_reset during AIM_FREEZE MUST restore time_scale == 1.0")

	# 11. D-76：F7 0.0g 下瓷铃铛自动朝向摇杆 + 松键保留朝向 + 按 A 水母 360° 自由推进（含左下无误触开伞！）
	_clear_inputs()
	await physics_frame # 刷新上一步 9b 残留的 bell_tuck just_pressed 输入边沿
	boss._enter_state(BossBilliards.BossState.DORMANT, 0.0)
	player.reset_for_playground(Vector3(-6.0, 11.2, 0.0))
	player.gravity_strength = 0.0
	player.gravity_dir = Vector3.ZERO
	player.normal_energy = 100.0
	player.energy_exhausted = false
	for _i in range(4):
		await physics_frame

	Input.action_press(&"move_right")
	for _i in range(20):
		await physics_frame
	var f7_right: Vector2 = player.get_zero_g_aim_dir()
	_assert(f7_right.x > 0.95 and absf(f7_right.y) < 0.08, "D-76 F7: aim right mismatch: %s" % str(f7_right))
	_assert(absf(angle_difference(player._normal_rig.rotation.z, -PI * 0.5)) < 0.16, "D-76 F7: bell rig must turn right (-PI/2), got %.3f" % player._normal_rig.rotation.z)
	Input.action_release(&"move_right")
	await physics_frame
	Input.action_press(&"jump_glide")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.JELLY and player.velocity.x > 6.0 and absf(player.velocity.y) < 1.5, "D-76 F7: right jelly boost must propel +X (state=%s, vel=%s)" % [str(player.current_state), str(player.velocity)])
	Input.action_release(&"jump_glide")
	for _i in range(4):
		await physics_frame

	Input.action_press(&"move_left")
	Input.action_press(&"move_down")
	for _i in range(24):
		await physics_frame
	var f7_dl: Vector2 = player.get_zero_g_aim_dir()
	_assert(f7_dl.x < -0.65 and f7_dl.y < -0.65, "D-76 F7: aim down-left mismatch: %s" % str(f7_dl))
	_assert(absf(angle_difference(player._normal_rig.rotation.z, 3.0 * PI * 0.25)) < 0.18, "D-76 F7: bell rig must turn down-left (+3*PI/4), got %.3f" % player._normal_rig.rotation.z)
	Input.action_release(&"move_left")
	Input.action_release(&"move_down")
	await physics_frame
	Input.action_press(&"jump_glide")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.JELLY and player.velocity.x < -6.0 and player.velocity.y < -6.0, "D-76 F7: down-left jelly boost must propel (-X,-Y) (state=%s, vel=%s)" % [str(player.current_state), str(player.velocity)])
	Input.action_release(&"jump_glide")

	# 12. D-79：F7 0.0g 大气双态水母与张伞刹车（有空气按住 A 快刹车 vs 松开低阻远滑；真空水母失效、低阻滑行仅靠 RB 喷气）
	_clear_inputs()
	boss._enter_state(BossBilliards.BossState.DORMANT, 0.0)
	player.set_in_vacuum(false)
	var d79_origin := Vector3(-8.0, 11.2, 0.0)

	# 12a. 先将瓷铃铛朝右 (+X)
	player.reset_for_playground(d79_origin)
	player.gravity_strength = 0.0
	player.gravity_dir = Vector3.ZERO
	Input.action_press(&"move_right")
	for _i in range(18):
		await physics_frame
	Input.action_release(&"move_right")

	# 松开 A 收伞滑行 0.55s（第 20 帧 ≈ 0.35s 采速）
	player.global_position = d79_origin
	player.velocity = Vector3.ZERO
	player.normal_energy = 100.0
	await physics_frame
	Input.action_press(&"jump_glide")
	await physics_frame
	Input.action_release(&"jump_glide")
	var coast_vx_035: float = 0.0
	for _i in range(32):
		await physics_frame
		if _i == 19:
			coast_vx_035 = player.velocity.x
	var coast_dist: float = player.global_position.x - d79_origin.x
	_assert(coast_vx_035 > 8.5, "D-79 F7 coast: releasing A must keep high speed at 0.35s (vx=%.2f)" % coast_vx_035)

	# 持续按住 A 张伞刹车 0.55s（GLIDE + 0.35s < 3.5 m/s）
	player.global_position = d79_origin
	player.velocity = Vector3.ZERO
	player.normal_energy = 100.0
	await physics_frame
	Input.action_press(&"jump_glide")
	await physics_frame
	var brake_vx_035: float = 0.0
	for _i in range(32):
		await physics_frame
		if _i == 19:
			brake_vx_035 = player.velocity.x
			_assert(player.current_state == EevoPlayer.MoveState.GLIDE, "D-79 F7 brake: holding A in 0g air must enter GLIDE umbrella brake")
	var brake_dist: float = player.global_position.x - d79_origin.x
	Input.action_release(&"jump_glide")
	_assert(brake_vx_035 < 3.5, "D-79 F7 brake: holding A for 0.35s must brake below 3.5 m/s (got %.2f)" % brake_vx_035)
	_assert(coast_dist > brake_dist * 2.0, "D-79 F7: coast dist (%.2f) must be > 2x brake dist (%.2f)" % [coast_dist, brake_dist])

	# 12b. 真空态：水母推进失效不扣蓝，按住 A 不刹车，RB 喷气正常推进
	var d79_f7_msgs: Array[String] = []
	var d79_f7_fb := func(msg: String, _c: Color) -> void: d79_f7_msgs.append(msg)
	player.state_feedback.connect(d79_f7_fb)
	player.set_in_vacuum(true)
	player.global_position = d79_origin
	player.velocity = Vector3.ZERO
	player.normal_energy = 80.0
	player._energy_regen_delay = 10.0
	await physics_frame
	Input.action_press(&"jump_glide")
	await physics_frame
	_assert(player.current_state != EevoPlayer.MoveState.JELLY and player.velocity.length() < 0.1, "D-79 F7 vacuum: A must NOT propel in vacuum (vel=%s)" % str(player.velocity))
	_assert(is_equal_approx(player.normal_energy, 80.0), "D-79 F7 vacuum: failed jelly must NOT spend energy (got %.2f)" % player.normal_energy)
	_assert(d79_f7_msgs.any(func(m: String) -> bool: return m.contains("真空中无空气")), "D-79 F7 vacuum: must emit vacuum hint")

	player.velocity = Vector3(10.0, 0.0, 0.0)
	for _i in range(21):
		await physics_frame
	_assert(player.velocity.x > 9.0, "D-79 F7 vacuum: holding A must NOT brake in vacuum (vx=%.2f)" % player.velocity.x)
	Input.action_release(&"jump_glide")

	player.global_position = d79_origin
	player.velocity = Vector3.ZERO
	player.normal_energy = 100.0
	Input.action_press(&"move_right")
	Input.action_press(&"dash_jet")
	await physics_frame
	_assert(player.velocity.x > 16.0, "D-79 F7 vacuum: RB jet must still propel in 0g vacuum (vel=%s)" % str(player.velocity))
	Input.action_release(&"dash_jet")
	Input.action_release(&"move_right")
	player.state_feedback.disconnect(d79_f7_fb)
	player.set_in_vacuum(false)

	Engine.time_scale = 1.0
	_clear_inputs()
	await create_timer(0.08, true, false, true).timeout
	if is_instance_valid(scene):
		scene.queue_free()
	await process_frame

	if _failures.is_empty():
		print("BOSS BILLIARDS SMOKE PASS: all checks succeeded (0.0g snooker, 2-bounce aim freeze, 72 HP 4-move Boss, Black-8 finale)!")
		quit(0)
	else:
		print("BOSS BILLIARDS SMOKE FAILED (%d issues):" % _failures.size())
		for f in _failures:
			print(" - " + f)
		quit(1)
