extends SceneTree

## 09 · C-04「圈地大茧 Boss（渊核母茧）」Headless 冒烟测试
## 覆盖校验：
## 1. 34×22m 永久 0.0g 增压态（gravity_strength == 0.0, in_vacuum == false, 4 GrappleAnchors, SOLID(0) 墙体）
## 2. Y 键布钉（0.28s 空气刹停 + RB/LB 秒取消）与上限 6 颗钉 / <= 32m 温和顶掉老钉
## 3. 空环绝不误爆（empty_loops_rejected_count +1，不删钉不扣血）
## 4. 圈内伤害精确分层：1~2 渣 6 HP / 3~5 渣 12 HP / 单包母茧 16 HP / 母茧+渣 20 HP + 3~4 回蓝珠 + 轻推气流
## 5. 敌方静电针触缆亮红预警 + 贴缆扣 1 HP vs LB 反吐针触缆过载 +4 HP 奖励 + 20s 禁针保护期
## 6. B+LB 震破闭壳滚撞 → 原地旋停 2.0s；X/J 鞭击 2 HP（弱点 3 HP）与斩蛾
## 7. LT 收束磁网（>= 2 钉，+1.5m 扩吸强爆）
## 8. P2 46 HP 硬锁 + 局部真空气泡切换 player.in_vacuum（绝不切断已钉铜缆！）
## 9. 温柔天灯谢幕胜利、R 秒重打、Engine.time_scale == 1.0

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("COCOON SMOKE FAIL: " + msg)


func _init() -> void:
	call_deferred("_run_checks")


func _step_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _run_checks() -> void:
	var packed := load("res://scenes/proto_boss_cocoon.tscn") as PackedScene
	_assert(packed != null, "proto_boss_cocoon.tscn failed to load")
	if packed == null:
		quit(1)
		return

	var scene := packed.instantiate()
	root.add_child(scene)
	await _step_frames(4)

	var player := scene.get_node_or_null("EevoPlayer") as EevoPlayer
	var boss := scene.get_node_or_null("BossCocoon") as BossCocoon
	var escape_zone := scene.get_node_or_null("EscapeZone") as Area3D
	_assert(player != null and boss != null and escape_zone != null, "Core nodes missing")
	_assert(not ((boss as Node) is TestEnemy), "BossCocoon must NOT extend TestEnemy")
	_assert(boss.max_hp == 92 and boss.hp == 92 and BossCocoon.PHASE_2_THRESHOLD == 46, "BossCocoon must be 92 HP (46+46)")

	# 1. 0.0g 永久增压环境与 4 个抓钩环
	_assert(is_equal_approx(player.gravity_strength, 0.0), "Player gravity_strength must be 0.0")
	_assert(not player.in_vacuum, "Player must start pressurized (in_vacuum == false)")
	_assert(get_nodes_in_group(&"grapple_anchors").size() == 4, "Must have 4 GrappleAnchor rings")
	_assert(escape_zone.position.y >= 16.0, "D-77 escape alcove must sit high in corner")
	for wall_name in ["Floor", "Ceiling", "LeftWall", "RightWall"]:
		var w := scene.get_node_or_null("Arena/" + wall_name) as WallSurface
		_assert(w != null and w.surface_kind == WallSurface.SurfaceKind.SOLID, "Arena/%s must be SOLID(0)" % wall_name)

	# 验证 20s 禁针保护期
	_assert(boss.needle_grace_timer >= 19.0, "P1 must start with 20s needle grace timer")
	boss.set_physics_process(false)
	boss.call("_fire_one_needle")
	_assert(boss.needles_fired_count == 0, "Boss must NOT fire needles during 20s intro grace")

	# 2. Y 键布钉（0.28s 刹停 + RB 秒取消 + 上限 6 颗钉温和顶掉老钉）
	scene.call("reset_fight")
	boss.set_physics_process(false)
	scene.call("clear_all_slag_orbs")
	await _step_frames(2)

	player.global_position = Vector3(-10.0, 10.0, 0.0)
	player.velocity = Vector3(8.0, 0.0, 0.0)
	player.flipper_pulse_triggered.emit()
	_assert(bool(scene.get("pin_settle_pending")), "Y press in pressurized 0.0g must start 0.28s air-brake settle")
	Input.action_press(&"dash_jet")
	await _step_frames(2)
	Input.action_release(&"dash_jet")
	_assert(not bool(scene.get("pin_settle_pending")), "RB must instantly cancel pin settle")
	_assert((scene.get("pins") as Array).is_empty(), "Cancelled settle must NOT drop a pin")
	_assert(int(scene.get("settle_cancelled_count")) >= 1, "settle_cancelled_count must increment")

	# 连续放置 7 颗不闭环的钉子 -> 上限保持 6 且自动回收老钉
	var open_pts: Array[Vector2] = [
		Vector2(-12.0, 4.0),
		Vector2(-9.0, 4.0),
		Vector2(-6.0, 4.0),
		Vector2(-3.0, 4.0),
		Vector2(0.0, 4.0),
		Vector2(3.0, 4.0),
		Vector2(6.0, 4.0),
	]
	for p in open_pts:
		scene.call("place_pin_at", p)
	_assert((scene.get("pins") as Array).size() == 6, "Pin cap must clamp strictly to 6 (got %d)" % (scene.get("pins") as Array).size())
	_assert(int(scene.get("pins_recycled_count")) >= 1, "Exceeding 6 pins must recycle oldest pin")
	_assert(float(scene.call("get_total_cable_length")) <= 32.01, "Total cable length must stay <= 32.0m")

	# 3. 空环绝不误爆！
	scene.call("reset_fight")
	boss.set_physics_process(false)
	boss.global_position = Vector3(11.0, 16.0, 0.0)
	scene.call("clear_all_slag_orbs")
	await _step_frames(2)
	scene.call("place_pin_at", Vector2(-10.0, 4.0))
	scene.call("place_pin_at", Vector2(-5.0, 4.0))
	scene.call("place_pin_at", Vector2(-5.0, 9.0))
	scene.call("place_pin_at", Vector2(-9.5, 4.8)) # 靠近首钉但不含任何目标
	_assert(int(scene.get("loops_closed_count")) == 0, "Empty loop must NOT pop!")
	_assert(int(scene.get("empty_loops_rejected_count")) >= 1, "Empty loop rejection counter must increment")
	_assert((scene.get("pins") as Array).size() == 4, "Empty loop must preserve placed pins")

	# 4a. 1~2 渣团内爆 = 6 HP + 回蓝珠
	scene.call("reset_fight")
	boss.set_physics_process(false)
	boss.global_position = Vector3(11.0, 16.0, 0.0)
	scene.call("clear_all_slag_orbs")
	scene.call("spawn_slag_at", Vector2(-7.0, 6.5))
	await _step_frames(2)
	var hp_before: int = boss.hp
	scene.call("place_pin_at", Vector2(-10.0, 4.0))
	scene.call("place_pin_at", Vector2(-4.0, 4.0))
	scene.call("place_pin_at", Vector2(-4.0, 9.5))
	scene.call("place_pin_at", Vector2(-9.5, 4.6))
	_assert(hp_before - boss.hp == 6, "1-2 slag loop must deal 6 HP (got %d)" % (hp_before - boss.hp))
	_assert(int(scene.get("last_refill_orbs_spawned")) >= 3, "Implosion must drop 3-4 energy refill orbs")

	# 4b. 3~5 渣团内爆 = 12 HP
	scene.call("clear_cable")
	scene.call("clear_all_slag_orbs")
	scene.call("spawn_slag_at", Vector2(-7.5, 6.0))
	scene.call("spawn_slag_at", Vector2(-6.5, 6.8))
	scene.call("spawn_slag_at", Vector2(-5.5, 6.2))
	hp_before = boss.hp
	scene.call("place_pin_at", Vector2(-10.0, 4.0))
	scene.call("place_pin_at", Vector2(-3.5, 4.0))
	scene.call("place_pin_at", Vector2(-3.5, 9.5))
	scene.call("place_pin_at", Vector2(-9.5, 4.6))
	_assert(hp_before - boss.hp == 12, "3-5 slag loop must deal 12 HP (got %d)" % (hp_before - boss.hp))

	# 4c. 单包母茧 = 16 HP
	scene.call("clear_cable")
	scene.call("clear_all_slag_orbs")
	boss.global_position = Vector3(0.0, 10.0, 0.0)
	hp_before = boss.hp
	scene.call("place_pin_at", Vector2(-4.0, 6.5))
	scene.call("place_pin_at", Vector2(4.0, 6.5))
	scene.call("place_pin_at", Vector2(4.0, 13.5))
	scene.call("place_pin_at", Vector2(-3.4, 7.2))
	_assert(hp_before - boss.hp == 16, "Boss-only loop must deal 16 HP (got %d)" % (hp_before - boss.hp))

	# 4d. 母茧 + 渣团 = 20 HP（+过载 +4 HP = 24 HP!）
	scene.call("reset_fight")
	boss.set_physics_process(false)
	scene.call("clear_all_slag_orbs")
	boss.global_position = Vector3(0.0, 10.0, 0.0)
	scene.call("spawn_slag_at", Vector2(1.8, 10.5))
	hp_before = boss.hp
	scene.call("place_pin_at", Vector2(-4.0, 6.5))
	scene.call("place_pin_at", Vector2(4.0, 6.5))
	scene.call("place_pin_at", Vector2(4.0, 13.5))
	scene.call("place_pin_at", Vector2(-3.4, 7.2))
	_assert(hp_before - boss.hp == 20, "Boss + slag loop must deal 20 HP (got %d)" % (hp_before - boss.hp))

	# 4e. 非相邻线段自交自动切尾闭环（零 8 字死锁！）
	scene.call("reset_fight")
	boss.set_physics_process(false)
	scene.call("clear_all_slag_orbs")
	boss.global_position = Vector3(0.0, 10.0, 0.0)
	hp_before = boss.hp
	scene.call("place_pin_at", Vector2(-10.0, 6.5)) # 尾部
	scene.call("place_pin_at", Vector2(4.0, 6.5))   # 穿过 Boss 下方
	scene.call("place_pin_at", Vector2(4.0, 13.5))
	scene.call("place_pin_at", Vector2(-3.5, 13.5))
	scene.call("place_pin_at", Vector2(-3.5, 4.0))  # 与 segment(0,1) 在 (-3.5, 6.5) 交叉切尾！
	_assert(hp_before - boss.hp == 16, "Self-intersecting segment cut must auto-close & deal 16 HP (got %d)" % (hp_before - boss.hp))

	# 5. 敌方静电针触缆红闪预警 + 贴缆扣 1 HP vs 反吐针触缆过载 +4 HP!
	scene.call("reset_fight")
	boss.set_physics_process(false)
	scene.call("clear_all_slag_orbs")
	boss.global_position = Vector3(0.0, 10.0, 0.0)
	scene.call("place_pin_at", Vector2(-4.0, 6.5))
	scene.call("place_pin_at", Vector2(4.0, 6.5))
	player.global_position = Vector3(0.0, 7.0, 0.0) # 贴近铜缆
	var php_before: int = player.hp
	scene.call("handle_enemy_needle_hit_cable", Vector2(0.0, 6.5))
	_assert(float(scene.get("cable_warn_timer")) > 0.2, "Enemy needle hitting cable must trigger red warning flash")
	_assert(player.hp == php_before - 1, "Player hugging zapped cable must lose 1 HP")

	# 反吐针实际穿过铜缆触发过载 -> 单包母茧 16 + 4 = 20 HP!
	var ref_needle: EnemyProjectile = scene.call("_spawn_static_needle", Vector3(0.0, 4.5, 0.0), Vector3(0.0, 8.5, 0.0)) as EnemyProjectile
	ref_needle.global_position = Vector3(0.0, 6.5, 0.0)
	ref_needle.setup_player_reflected(Vector3.UP, 0.0)
	await _step_frames(2)
	_assert(bool(scene.get("loop_overcharged")), "Parried needle hitting cable must set loop_overcharged = true")
	hp_before = boss.hp
	scene.call("place_pin_at", Vector2(4.0, 13.5))
	scene.call("place_pin_at", Vector2(-3.4, 7.2))
	_assert(hp_before - boss.hp == 20, "Overcharged Boss-only loop must deal 20 HP (16+4, got %d)" % (hp_before - boss.hp))

	# 5b. 扯钉小电蛾生成 & 一鞭击杀计数
	scene.call("_spawn_electric_moth", Vector3(-6.0, 10.0, 0.0))
	await _step_frames(1)
	var moths_arr: Array = scene.get("_moths") as Array
	_assert(moths_arr.size() == 1, "Electric moth must spawn")
	(moths_arr[0] as Node).call("take_damage", 1, Vector3.RIGHT, false, true, &"whip")
	await _step_frames(2)
	_assert(int(scene.get("moths_killed_count")) >= 1, "Killing moth must increment moths_killed_count")

	# 6. B+LB 震破闭壳滚撞 → 原地旋停 2.0s + 易伤 X/J 3 HP
	scene.call("reset_fight")
	boss.set_physics_process(false)
	boss.start_roll_ram(Vector3.LEFT)
	_assert(boss.is_parryable and boss.attack_weight == &"heavy", "Rolling ram must be parryable heavy attack")
	boss.on_heavy_parried(player.global_position, Vector3.RIGHT)
	_assert(boss.state == BossCocoon.CocoonState.SPIN_STALLED, "B+LB must put Boss into SPIN_STALLED")
	_assert(boss.spin_stall_timer >= 1.9, "SPIN_STALLED must last ~2.0s")
	hp_before = boss.hp
	boss.take_damage(1, Vector3.RIGHT, false, true, &"whip")
	_assert(hp_before - boss.hp == 3, "Whip during spin-stall must deal 3 HP weak damage")

	# 7. LT 收束磁网（2 钉即可 +1.5m 扩吸强爆！）
	scene.call("reset_fight")
	boss.set_physics_process(false)
	scene.call("clear_all_slag_orbs")
	boss.global_position = Vector3(0.0, 10.0, 0.0)
	player.overcharge_energy = 100.0
	scene.call("place_pin_at", Vector2(-2.2, 8.0))
	scene.call("place_pin_at", Vector2(2.2, 8.0)) # 与 Boss 距 2.0m，在 BOSS_CAPTURE_MARGIN(1.75)+1.5m 内
	hp_before = boss.hp
	var lt_ok: bool = bool(scene.call("trigger_lt_tighten_net", true))
	_assert(lt_ok and hp_before - boss.hp == 16, "LT tighten net with 2 pins must snap & deal 16 HP")
	_assert(player.overcharge_energy <= 0.1, "LT tighten net must spend 1 overcharge slot")

	# 8. P2 46 HP 硬锁 + 局部真空气泡切换 in_vacuum 且绝不切断已布铜缆！
	scene.call("reset_fight")
	boss.set_physics_process(false)
	scene.call("clear_all_slag_orbs")
	scene.call("place_pin_at", Vector2(-10.0, 12.0))
	scene.call("place_pin_at", Vector2(-6.0, 12.0))
	boss.take_damage(60, Vector3.UP, false, true, &"loop_implosion")
	_assert(boss.hp == 46 and boss.phase == 2, "P1->P2 transition must hard-lock at 46 HP")
	_assert(bool(scene.get("vacuum_bubbles_active")), "P2 must spawn localized vacuum bubbles")
	# 把玩家挪到气泡中心
	var bubbles: Array = scene.get("_vacuum_bubbles") as Array
	var b0_center: Vector2 = bubbles[0]["center"]
	player.global_position = Vector3(b0_center.x, b0_center.y, 0.0)
	await _step_frames(3)
	_assert(player.in_vacuum, "Player inside P2 bubble must toggle in_vacuum == true")
	_assert((scene.get("pins") as Array).size() == 2, "Vacuum bubble must NEVER cut already-placed copper cables")
	# 气泡内按 Y 不做空气刹停，直接原地落钉
	player.flipper_pulse_triggered.emit()
	_assert(not bool(scene.get("pin_settle_pending")), "Y inside vacuum bubble must skip air-brake settle")
	_assert((scene.get("pins") as Array).size() == 3, "Y inside vacuum bubble must drop pin immediately")
	# 把玩家挪出气泡
	player.global_position = Vector3(0.0, 19.0, 0.0)
	await _step_frames(3)
	_assert(not player.in_vacuum, "Player exiting bubble must restore in_vacuum == false")

	# 9. 温柔天灯谢幕 + R 重打 + Engine.time_scale == 1.0
	boss.take_damage(50, Vector3.UP, false, true, &"loop_implosion")
	_assert(boss.is_defeated and boss.hp == 0 and boss.state == BossCocoon.CocoonState.DEFEATED, "Defeat must trigger gentle lantern state")
	_assert(not bool(scene.get("vacuum_bubbles_active")), "Vacuum bubbles must dissolve on defeat")

	scene.call("reset_fight")
	await _step_frames(2)
	_assert(boss.hp == 92 and boss.phase == 1 and not boss.is_defeated, "reset_fight must restore Boss to 92 HP P1")
	_assert((scene.get("pins") as Array).is_empty(), "reset_fight must clear pins")
	_assert(not player.in_vacuum and is_equal_approx(player.gravity_strength, 0.0), "reset_fight must keep pressurized 0.0g")
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale must equal 1.0")

	scene.queue_free()
	await _step_frames(1)

	if _failures.is_empty():
		print("COCOON SMOKE PASS: all checks succeeded!")
		quit(0)
	else:
		print("COCOON SMOKE FAILED (%d issues)" % _failures.size())
		quit(1)
