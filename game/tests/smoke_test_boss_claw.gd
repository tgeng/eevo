extends SceneTree

## W-2「双爪夹宝机（F12 原型）」Headless 冒烟测试
## 覆盖：
## 1. 30m×18m 港坞边界全 SOLID(0) 厚 1.5m、零脆墙、零尖刺、固定稳镜 (0, 9, 25) fov=42°、D-72 高位护栏退门 (-13.8, 15.2)
## 2. 移动青蓝巨爪（左右与 Y 敲钟隔空校轨）对准 Boss + 砸红钮急降抓取成功
## 3. 拎高 ≥ 10m（实际 ~12m）期间 X/J 凌空踹击精确扣 3 HP（平时 X/J 扣 2 HP）
## 4. 丢入熔炼出货槽结算 14 HP + 爆彩球 + 玩家回满蓝
## 5. 抓空奖励球（回血 / 充能 / 可反吐炸弹球，绝不挫败）
## 6. 轻 LB 弹反滚筒突进震晕 Boss + D-60 吞弹反吐 4 HP
## 7. 赤红敌爪被 B+LB 重钟弹飞卡壳 2.2s + 抓住后 0.4s 无伤挣脱恢复操控
## 8. P2 半血转阶段 + 击杀标记 permanently_defeated + R 秒重打彻底复位 + Engine.time_scale == 1.0

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("CLAW SMOKE FAIL: " + msg)


func _init() -> void:
	call_deferred("_run_checks")


func _step_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _run_checks() -> void:
	var packed := load("res://scenes/proto_boss_claw.tscn") as PackedScene
	_assert(packed != null, "proto_boss_claw.tscn failed to load")
	if packed == null:
		quit(1)
		return

	var scene := packed.instantiate()
	root.add_child(scene)
	await _step_frames(4)

	var cam := scene.get_node_or_null("Camera3D") as Camera3D
	var player := scene.get_node_or_null("EevoPlayer") as EevoPlayer
	var boss := scene.get_node_or_null("BossClaw") as BossClaw
	var escape_zone := scene.get_node_or_null("ClawParts/EscapeZone") as Area3D
	_assert(cam != null and player != null and boss != null and escape_zone != null, "Core nodes missing")
	_assert(not ((boss as Node) is TestEnemy), "BossClaw must NOT extend TestEnemy")
	_assert(boss.max_hp == 80 and boss.hp == 80 and BossClaw.PHASE_2_THRESHOLD == 40, "BossClaw must be 80 HP (40+40)")

	# 1. 固定全景稳镜 + 30×18m SOLID(0) 边界校验 + D-72 高位护栏退门
	_assert(cam.position.is_equal_approx(Vector3(0.0, 9.0, 25.0)) and is_equal_approx(cam.fov, 42.0), "Camera must be fixed (0, 9.0, 25.0) fov=42")
	for wall_name in ["Floor", "Ceiling", "LeftWall", "RightWall"]:
		var w := scene.get_node_or_null("Arena/" + wall_name) as WallSurface
		_assert(w != null, "Arena/%s missing" % wall_name)
		_assert(w.surface_kind == WallSurface.SurfaceKind.SOLID, "Arena/%s must be SOLID(0)" % wall_name)
		var col := w.get_node_or_null("CollisionShape3D") as CollisionShape3D
		var bshape := col.shape as BoxShape3D
		if wall_name == "Floor" or wall_name == "Ceiling":
			_assert(is_equal_approx(bshape.size.y, 1.5), "%s thickness must be 1.5m" % wall_name)
		else:
			_assert(is_equal_approx(bshape.size.x, 1.5), "%s thickness must be 1.5m" % wall_name)
	_assert(get_nodes_in_group(&"brittle_walls").is_empty(), "No BRITTLE load-bearing walls allowed in claw hall")
	_assert(get_nodes_in_group(&"spike_hazards").is_empty(), "No spikes/pits allowed in claw hall (D-40)")
	_assert(escape_zone.position.is_equal_approx(Vector3(-13.8, 15.2, 0.0)), "D-72 escape zone must sit at (-13.8, 15.2, 0.0)")

	# 2. 平时 X/J 攻击本体扣 2 HP
	var hp_before_ground_hit: int = boss.hp
	var hit_ok: bool = boss.take_damage(1, Vector3.RIGHT, false, true, &"whip")
	_assert(hit_ok and boss.hp == hp_before_ground_hit - 2, "Normal X/J whip must deal 2 HP (got %d -> %d)" % [hp_before_ground_hit, boss.hp])
	scene.call("reset_fight")
	await _step_frames(2)

	# 3. 左右方向移动青蓝巨爪 + Y 敲钟隔空校轨对准 Boss + 砸红钮急降抓取成功！
	boss.set_physics_process(false) # 固定 Boss 位置方便精确验证抓取与高度
	boss.global_position = Vector3(2.0, 0.0, 0.0)
	scene.set("ally_claw_x", -4.5)
	Input.action_press(&"move_right")
	await _step_frames(10)
	Input.action_release(&"move_right")
	_assert(float(scene.get("ally_claw_x")) > -3.5, "move_right must slide cyan claw right (got %.2f)" % float(scene.get("ally_claw_x")))
	player.chime_started.emit()
	_assert(bool(scene.get("ally_homing_active")), "Y chime must activate cyan claw homing toward Boss")
	for _i in range(60):
		await physics_frame
		if absf(float(scene.get("ally_claw_x")) - 2.0) <= 0.15:
			break
	_assert(absf(float(scene.get("ally_claw_x")) - 2.0) <= 0.35, "Cyan claw must home over Boss X (got %.2f)" % float(scene.get("ally_claw_x")))
	_assert(bool(scene.get("ally_locked_on_boss")), "Cyan claw lock indicator must light up over Boss")

	# 模拟站在左红钮旁按 X/J 砸钮急降
	player.global_position = Vector3(-4.8, 0.85, 0.0)
	Input.action_press(&"attack")
	await _step_frames(2)
	Input.action_release(&"attack")
	_assert(int(scene.get("ally_grab_attempts")) == 1, "Slamming red button with X/J must trigger ally claw drop")

	# 等待急降、抓取并拎高至 ≥ 10m（实际 12.2m，Boss 中心 ~10.7m）
	boss.set_physics_process(true)
	var max_hoist_y: float = 0.0
	var max_claw_y: float = 0.0
	var kicked_in_air: bool = false
	var hp_before_kick: int = 0
	var hp_after_kick: int = 0

	# 先扣空玩家一部分蓝，验证后续入熔槽回满蓝！
	player.normal_energy = 15.0
	for _i in range(280):
		await physics_frame
		var cy: float = float(scene.get("ally_claw_y"))
		if bool(scene.get("ally_holding_boss")):
			max_claw_y = maxf(max_claw_y, cy)
			max_hoist_y = maxf(max_hoist_y, boss.global_position.y)
			if not kicked_in_air and boss.global_position.y >= 10.0:
				hp_before_kick = boss.hp
				var k_ok: bool = boss.take_damage(1, Vector3.UP, false, true, &"whip")
				_assert(k_ok, "Aerial kick during claw carry must register")
				hp_after_kick = boss.hp
				kicked_in_air = true
		if int(scene.get("chute_slam_count")) >= 1:
			break

	_assert(int(scene.get("ally_grab_success_count")) == 1, "Ally claw must grab Boss when aligned")
	_assert(max_claw_y >= 12.0, "Ally claw must hoist Boss to ~12m (got claw_y=%.2f)" % max_claw_y)
	_assert(max_hoist_y >= 10.0, "Boss center must reach >= 10m while hoisted (got %.2f)" % max_hoist_y)
	_assert(kicked_in_air and (hp_before_kick - hp_after_kick) == 3, "Aerial X/J kick while hoisted must deal 3 HP (got %d -> %d)" % [hp_before_kick, hp_after_kick])
	_assert(int(scene.get("chute_slam_count")) == 1, "Carried Boss must be dropped into smelting chute")
	_assert(boss.hp == 80 - 3 - 14, "Expected HP = 80 - 3(kick) - 14(chute) = 63 (got %d)" % boss.hp)
	_assert(is_equal_approx(player.normal_energy, player.max_normal_energy), "Chute slam must refill player energy to 100%% (got %.1f)" % player.normal_energy)

	# 4. 抓空奖励球校验（移开青爪远离 Boss 落爪）
	scene.call("reset_fight")
	await _step_frames(2)
	boss.set_physics_process(false)
	boss.global_position = Vector3(10.0, 0.0, 0.0)
	scene.set("ally_claw_x", -8.0)
	player.hp = 3
	var drop_ok: bool = bool(scene.call("trigger_ally_claw_drop", &"test_miss"))
	_assert(drop_ok, "Missed grab drop must start")
	for _i in range(200):
		await physics_frame
		if int(scene.get("ally_miss_prize_count")) >= 1 and int(scene.get("ally_claw_state")) == 0:
			break
	_assert(int(scene.get("ally_miss_prize_count")) == 1, "Missed grab must deliver a reward orb")
	_assert(player.hp == 4, "First missed-grab prize orb (HEAL) must restore +1 HP (got %d)" % player.hp)
	boss.set_physics_process(true)

	# 5. 赤红敌爪 B+LB 重钟弹飞卡壳 2.2s 校验
	scene.call("reset_fight")
	await _step_frames(2)
	scene.call("_on_red_claw_commanded", 1)
	scene.set("red_claw_x", player.global_position.x + 1.0)
	player.normal_energy = 20.0
	var prev_oc: float = player.overcharge_energy
	var parried_red: bool = bool(scene.call("try_heavy_parry_red_claw", player.global_position))
	_assert(parried_red, "B+LB heavy parry must fling Red Claw when in range")
	_assert(int(scene.get("red_claw_state")) == 7, "Red Claw must enter JAMMED state (7)")
	_assert(absf(float(scene.get("red_claw_jam_timer")) - 2.2) < 0.05, "Red Claw jam duration must be 2.2s (got %.2f)" % float(scene.get("red_claw_jam_timer")))
	_assert(boss.stun_timer >= 1.5, "Heavy-parrying Red Claw must stun Boss briefly")
	_assert(is_equal_approx(player.normal_energy, player.max_normal_energy), "Parrying Red Claw must refill energy")
	_assert(player.overcharge_energy > prev_oc, "Parrying Red Claw must grant +1 overcharge")

	# 6. 赤红敌爪抓住玩家 → 狂按 A/X 0.4s 无伤挣脱
	scene.call("reset_fight")
	await _step_frames(2)
	var start_hp: int = player.hp
	scene.set("red_claw_x", player.global_position.x)
	scene.set("red_claw_y", 1.9)
	scene.set("red_claw_state", 4) # GRABBING
	scene.call("_attempt_red_grab")
	_assert(bool(scene.get("_player_held_by_red")), "Red claw in reach must grab player harmlessly")
	_assert(player.hp == start_hp, "Red claw grab must deal 0 damage")
	scene.set("red_claw_state", 5) # HOLDING_PLAYER
	Input.action_press(&"jump_glide")
	for _i in range(36): # ~0.6s @ 60Hz, covers 0.4s hold escape!
		await physics_frame
		if not bool(scene.get("_player_held_by_red")):
			break
	Input.action_release(&"jump_glide")
	_assert(not bool(scene.get("_player_held_by_red")), "Holding/mashing A/X must break player free within ~0.4s")
	_assert(player.is_physics_processing(), "Player physics must be restored after escaping Red Claw")
	_assert(player.hp == start_hp, "Escaping Red Claw must deal 0 damage")

	# 7. 轻 LB 弹反滚筒突进震晕 + D-60 吞弹反吐 4 HP + P2 + permanently_defeated + R 秒重打
	boss.on_parried(player.global_position, &"light")
	_assert(boss.stun_timer >= 2.5, "Light LB parry on Boss must stun for >= 2.5s")

	var hp_pre_spit: int = boss.hp
	boss.take_damage(2, Vector3.RIGHT, true, true, &"swallow_shot")
	_assert(boss.hp == hp_pre_spit - 4, "D-60 swallow shot must deal 4 HP (got %d -> %d)" % [hp_pre_spit, boss.hp])

	boss.hp = 42
	boss.apply_chute_slam(14, 13.1)
	_assert(boss.hp == 28, "Chute slam crossing 40 HP must still deal full 14 HP (got %d)" % boss.hp)
	# 等待 Boss 从熔槽弹出弧线自然落地触发转阶段（不伪造位置跳帧！）
	for _i in range(90):
		await physics_frame
		if boss.phase == 2:
			break
	_assert(boss.phase == 2, "Boss must transition to Phase 2 at <= 40 HP (got phase=%d state=%d y=%.2f)" % [boss.phase, int(boss.state), boss.global_position.y])

	boss.take_damage(99, Vector3.RIGHT, false, true, &"ultimate_shockwave")
	_assert(boss.is_defeated and boss.permanently_defeated, "Defeating Boss must set is_defeated & permanently_defeated")

	# 8. R 秒重打彻底复位 & Engine.time_scale 始终为 1.0

	# 8. R 秒重打彻底复位 & Engine.time_scale 始终为 1.0
	scene.call("reset_fight")
	await _step_frames(3)
	_assert(boss.hp == 80 and boss.phase == 1 and not boss.is_defeated and not boss.permanently_defeated, "R retry must fully reset Boss (80 HP, P1)")
	_assert(int(scene.get("ally_claw_state")) == 0 and int(scene.get("red_claw_state")) == 0, "R retry must reset both claws to IDLE")
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale must be restored to 1.0")

	scene.queue_free()
	await process_frame

	if _failures.is_empty():
		print("CLAW_SMOKE_PASS: ALL CHECKS PASSED (W-2 Twin Claw Machine Boss F12)")
		quit(0)
	else:
		print("CLAW_SMOKE_FAIL: %d failures" % _failures.size())
		quit(1)
