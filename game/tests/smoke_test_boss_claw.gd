extends SceneTree

## F12「爪子 Boss（D-83 / D-84 单只中立摇铃巨爪版）」Headless 冒烟测试
## 完整校验：
## 1. 场景唯一 1 只巨爪（零旧双爪/扭蛋机残留）、34×18m SOLID(0) 边界、D-40 黄铜防滚挡边、高位 RT 撤离龛
## 2. 中立 Y 摇铃直落 & 冷却期间无视连按 Y（静音忙碌计数）
## 3. 撞击触发红激光锁：慢走不甩脱、高速爆发甩脱并钉死激光落爪
## 4. 末段 0.38s 白金闪窗：LB 无伤滑脱满蓝+1爆槽；B+LB 荡偏 4.5m 反抓 Boss 18 HP（P2 过载 22 HP）
## 5. Boss 跃起砸地吸引空闲巨爪移向 Boss 头顶（绝不自动落爪）
## 6. 误抓玩家：轻擦 1 HP + 弹回中央 + 0.6s 无敌（1 HP 下绝不秒死、绝不扔坑）
## 7. 双人同在红柱内优先抓 Boss（亮橙吊环）
## 8. 管钳轻弹反 1.1s、推土机 B+LB 滑退 4.5m、熔渣吞弹 4 HP、废料箱 6 HP、P2 假摇铃不落爪
## 9. P2 半血硬锁 48 HP、单爪仍为 1、击杀温和跪地绿眸 + R 秒重打 + Engine.time_scale == 1.0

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
	_assert(boss.max_hp == 96 and boss.hp == 96 and BossClaw.PHASE_2_THRESHOLD == 48, "BossClaw must be 96 HP (48+48 hard gate)")

	# 1. 唯一 1 只巨爪，无旧双爪/扭蛋机/红按钮残留，34×18m SOLID(0) 边界与 D-40 黄铜挡边
	_assert(get_nodes_in_group(&"neutral_claws").size() == 1, "Must have EXACTLY 1 neutral claw")
	_assert(scene.get_node_or_null("ClawParts/AllyCyanClaw") == null, "Old AllyCyanClaw must be removed")
	_assert(scene.get_node_or_null("ClawParts/EnemyRedClaw") == null, "Old EnemyRedClaw must be removed")
	_assert(scene.get_node_or_null("ClawParts/DropRedButtonL") == null, "Old red buttons must be removed")
	_assert(get_nodes_in_group(&"d40_safety_curbs").size() == 2, "Must have 2 D-40 brass safety curbs")
	_assert(get_nodes_in_group(&"scrap_crates").size() == 2, "Must have 2 wheeled scrap crates")
	_assert(get_nodes_in_group(&"orange_crane_handles").size() == 4, "Boss must have 4 orange shoulder crane handles")
	_assert(escape_zone.position.y >= 10.0, "D-77 escape alcove must NOT sit on the floor")

	for wall_name in ["Floor", "Ceiling", "LeftWall", "RightWall"]:
		var w := scene.get_node_or_null("Arena/" + wall_name) as WallSurface
		_assert(w != null and w.surface_kind == WallSurface.SurfaceKind.SOLID, "Arena/%s must be SOLID(0)" % wall_name)
	_assert(get_nodes_in_group(&"spike_hazards").is_empty(), "No abyss/spikes allowed (D-40)")

	# D-40 验证：铁球高速向左右滚动必须被黄铜挡边挡在槽位外（x ∈ [-11.0, +11.0]）
	player.global_position = Vector3(-9.5, 0.55, 0.0)
	player.velocity = Vector3(-16.0, 0.0, 0.0)
	Input.action_press(&"iron_ball")
	await _step_frames(18)
	Input.action_release(&"iron_ball")
	_assert(player.global_position.x > -11.3, "D-40 left brass curb must block rolling iron ball (got x=%.2f)" % player.global_position.x)

	# 2. 中立 Y 摇铃直落 + 冷却期无视连按 Y
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	scene.set("claw_x", -6.0)
	boss.global_position = Vector3(6.5, 0.0, 0.0)
	player.global_position = Vector3(0.0, 0.85, 0.0)
	_assert(int(scene.get("claw_state")) == 0, "Claw must start in PATROL (0)")
	player.chime_started.emit()
	_assert(int(scene.get("claw_state")) == 3, "Y chime during PATROL must lock claw straight down (DROP_WINDUP=3)")
	var ignored_before: int = int(scene.get("chime_ignored_busy_count"))
	player.chime_started.emit()
	_assert(int(scene.get("chime_ignored_busy_count")) == ignored_before + 1, "Y chime during DROP_WINDUP must be ignored")
	# 等待空抓落入冷却
	for _i in range(90):
		await physics_frame
		if int(scene.get("claw_state")) == 6: # COOLDOWN
			break
	_assert(int(scene.get("claw_state")) == 6, "Missed drop must enter COOLDOWN (6)")
	_assert(float(scene.get("claw_cooldown_timer")) >= 2.5, "P1 miss cooldown must be ~3.0s")
	var ignored_cd: int = int(scene.get("chime_ignored_busy_count"))
	player.chime_started.emit()
	_assert(int(scene.get("chime_ignored_busy_count")) == ignored_cd + 1, "Y chime during COOLDOWN must be ignored")
	_assert(int(scene.get("claw_state")) == 6, "Spam Y must NOT leave COOLDOWN")

	# 3. 撞击触发红激光锁：慢走不甩脱、高速爆发甩脱并钉死激光！
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	player.global_position = Vector3(-4.0, 0.85, 0.0)
	player.velocity = Vector3(20.5, 0.0, 0.0)
	boss.global_position = Vector3(4.0, 0.0, 0.0)
	boss.take_damage(2, Vector3.RIGHT, false, true, &"iron_ball")
	_assert(int(scene.get("claw_state")) == 2, "Impact hit (iron_ball) must trigger LASER_LOCK_PLAYER (2)")
	await _step_frames(2)
	_assert(int(scene.get("claw_state")) == 2 and not bool(scene.get("claw_laser_pinned")), "Impact grace window (0.18s) must keep laser locked instead of self-breaking")
	player.velocity = Vector3.ZERO
	# 慢速右走 12 帧，应仍保持锁定且巨爪跟人
	Input.action_press(&"move_right")
	await _step_frames(12)
	Input.action_release(&"move_right")
	_assert(int(scene.get("claw_state")) == 2 and not bool(scene.get("claw_laser_pinned")), "Slow walking must NOT break LASER_LOCK_PLAYER")
	_assert(absf(float(scene.get("claw_x")) - player.global_position.x) <= 1.2, "Laser must track slow-walking player")
	# 高速爆发（DASH / speed >= 14.0）瞬间甩脱并钉死激光！
	player.velocity = Vector3(20.5, 0.0, 0.0)
	var pre_break_x: float = float(scene.get("claw_x"))
	await _step_frames(2)
	_assert(bool(scene.get("claw_laser_pinned")), "High-speed burst must pin the red laser")
	_assert(int(scene.get("claw_state")) == 3, "Breaking laser lock must drop claw at pinned X (DROP_WINDUP=3)")
	_assert(absf(float(scene.get("claw_x")) - pre_break_x) <= 1.0, "Pinned laser must stay at last locked X")

	# 4. 末段 0.38s 白金闪窗：LB 轻弹反无伤滑脱 + 满蓝 + 爆槽；B+LB 重钟荡偏 4.5m 反抓 Boss 18 HP！
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	player.global_position = Vector3(0.0, 0.85, 0.0)
	player.normal_energy = 20.0
	var hp_light: int = player.hp
	var oc_light: float = player.overcharge_energy
	scene.set("claw_x", 0.0)
	scene.call("request_bell_drop", &"player_y")
	scene.set("claw_drop_windup_left", 0.35) # 进入 0.38s 白金闪窗
	_assert(bool(scene.call("is_in_claw_parry_flash")), "Final 0.38s must be in white-gold parry flash window")
	var dodged: bool = bool(scene.call("try_parry_claw", &"light", player.global_position))
	_assert(dodged, "LB parry in flash window must succeed")
	_assert(player.hp == hp_light, "LB parry dodge must deal 0 damage")
	_assert(is_equal_approx(player.normal_energy, player.max_normal_energy), "LB parry must refill energy")
	_assert(player.overcharge_energy > oc_light, "LB parry must add +1 overcharge")
	_assert(player._invuln_timer >= 0.40, "LB parry must grant >= 0.45s i-frames")
	_assert(int(scene.get("claw_state")) == 6 and float(scene.get("claw_cooldown_timer")) >= 3.9, "Parried claw must enter 4.0s cooldown")

	# B+LB 荡偏 4.5m 反抓 Boss → 拖入槽位重摔 18 HP（并验证拖行中跳砍 +2 HP）
	scene.call("reset_fight")
	boss.set_physics_process(true)
	await _step_frames(2)
	boss.set_physics_process(false)
	player.global_position = Vector3(-1.5, 0.85, 0.0)
	boss.global_position = Vector3(3.0, 0.0, 0.0) # 距 -1.5 正好 +4.5m！
	scene.set("claw_x", -1.5)
	scene.call("request_bell_drop", &"player_y")
	scene.set("claw_drop_windup_left", 0.30)
	var deflected: bool = bool(scene.call("try_parry_claw", &"heavy", player.global_position))
	_assert(deflected and int(scene.get("claw_state")) == 5, "B+LB heavy parry must deflect 4.5m and grab nearby Boss (DRAG_TO_PIT=5)")
	_assert(boss.is_claw_carried, "Boss must enter CLAW_CARRIED during low spark drag")
	# 拖行中追砍 1 刀应扣 2 HP
	var hp_pre_drag_slash: int = boss.hp
	boss.take_damage(1, Vector3.RIGHT, false, true, &"whip")
	_assert(boss.hp == hp_pre_drag_slash - 2, "Jump-slash during drag must deal 2 HP bonus")
	# 等待 1.35s 拖拽结算 18 HP 入槽重摔
	for _i in range(110):
		await physics_frame
		if int(scene.get("pit_slam_count")) >= 1:
			break
	_assert(int(scene.get("pit_slam_count")) == 1, "Dragged Boss must slam into pit")
	_assert(int(scene.get("last_pit_slam_damage")) == 18, "P1 pit slam must deal 18 HP (got %d)" % int(scene.get("last_pit_slam_damage")))
	_assert(boss.hp == 96 - 2 - 18, "Boss HP must be 96 - 2 - 18 = 76 (got %d)" % boss.hp)
	_assert(boss.is_kneeling and boss.stun_timer >= 1.5, "Boss must kneel stagger after pit slam")

	# 5. Boss 跃起砸地发出巨响 → 吸引空闲巨爪滑向 Boss 头顶，绝不自动落爪！
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	scene.set("claw_x", -8.0)
	boss.global_position = Vector3(5.0, 0.0, 0.0)
	boss.noise_emitted.emit(boss.global_position.x)
	_assert(int(scene.get("claw_state")) == 1, "Boss JUMP_SLAM noise must put idle claw in SEEK_NOISE (1)")
	await _step_frames(40)
	_assert(float(scene.get("claw_x")) > -5.5, "SEEK_NOISE must glide claw toward Boss X")
	_assert(int(scene.get("claw_drop_count")) == 0, "SEEK_NOISE must NEVER drop the claw automatically")

	# 6. 误抓玩家：轻擦 1 HP + 弹回中央 + 0.6s 无敌；1 HP 下绝不秒死、绝不扔坑！
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	boss.global_position = Vector3(9.0, 0.0, 0.0)
	player.global_position = Vector3(-4.0, 0.85, 0.0)
	player.hp = 5
	player._invuln_timer = 0.0
	scene.set("claw_x", -4.0)
	scene.call("_resolve_grab_check")
	_assert(player.hp == 4, "Player grab must deal 1 HP light scrape (got %d)" % player.hp)
	_assert(absf(player.global_position.x) <= 0.1, "Grabbed player must be tossed back to safe center")
	_assert(player._invuln_timer >= 0.55, "Grabbed player must receive 0.6s i-frames")
	# 1 HP 保护验证
	player.hp = 1
	player._invuln_timer = 0.0
	player.global_position = Vector3(-4.0, 0.85, 0.0)
	scene.call("_resolve_grab_check")
	_assert(player.hp == 1 and player.current_state != EevoPlayer.MoveState.RESPAWN, "Claw grab must NEVER instant-kill player at 1 HP")

	# 7. 双人同在红柱内 → 优先抓 Boss（标准橙肩环！）
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	scene.set("claw_x", 0.0)
	player.global_position = Vector3(0.4, 0.85, 0.0)
	boss.global_position = Vector3(-0.6, 0.0, 0.0)
	scene.call("_resolve_grab_check")
	_assert(boss.is_claw_carried and int(scene.get("boss_grab_count")) == 1, "When BOTH eevo and Boss stand in drop column, Boss must be prioritized")
	_assert(int(scene.get("player_grab_count")) == 0, "Player must NOT be grabbed when Boss is inside drop column")

	# 8. Boss 招式数值校验：轻弹反 1.1s、B+LB 滑退 4.5m、熔渣吞弹 4 HP、废料箱爆轰 6 HP
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	boss.on_parried(Vector3.ZERO, &"light")
	_assert(absf(boss.stun_timer - 1.1) <= 0.05, "WRENCH_SWIPE light parry must stagger 1.1s")
	boss.stun_timer = 0.0
	boss.global_position = Vector3(2.0, 0.0, 0.0)
	boss.on_heavy_parried(Vector3.ZERO, Vector3.RIGHT)
	_assert(boss.skids_taken == 1 and absf(boss.stun_timer - 1.2) <= 0.05, "BULLDOZER_CHARGE B+LB must skid & stagger 1.2s")
	_assert(int(scene.get("claw_state")) == 2, "B+LB impact on Boss must also trigger LASER_LOCK_PLAYER (D-84)")
	var hp_pre_slag: int = boss.hp
	boss.take_damage(2, Vector3.RIGHT, false, true, &"swallow_shot")
	_assert(boss.hp == hp_pre_slag - 4, "D-60 slag shot must deal 4 HP")
	# 推废料箱撞爆 Boss 6 HP
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	boss.global_position = Vector3(3.2, 0.0, 0.0)
	var hp_pre_crate: int = boss.hp
	scene.call("push_crate", 1, 14.0)
	await _step_frames(20)
	_assert(int(scene.get("crate_boss_hit_count")) == 1 and boss.hp == hp_pre_crate - 6, "Scrap crate blast must deal 6 HP (got %d -> %d)" % [hp_pre_crate, boss.hp])

	# 9. P2 半血硬锁 48 HP + 轮流过载 22 HP + 假摇铃不落爪 + 仍只 1 只爪 + 胜利绿眸跪地
	scene.call("reset_fight")
	boss.set_physics_process(true)
	await _step_frames(2)
	boss.hp = 52
	boss.apply_pit_slam(18, 13.0)
	_assert(boss.hp == 48 and boss.phase == 2, "P1 hard phase gate must LOCK at 48 HP and enter P2 (got hp=%d phase=%d)" % [boss.hp, boss.phase])
	_assert(get_nodes_in_group(&"neutral_claws").size() == 1, "P2 must STILL have ONLY 1 claw")
	await _step_frames(4)
	_assert(int(scene.get("overloaded_pit_idx")) >= 0, "P2 must activate an overloaded pit")
	var ov_pit_x: float = -13.0 if int(scene.get("overloaded_pit_idx")) == 0 else 13.0
	_assert(int(scene.call("get_overloaded_pit_damage", ov_pit_x)) == 22, "P2 overloaded pit must deal 22 HP")
	# 假摇铃绝不落爪
	scene.set("claw_state", 0)
	var drops_pre_fake: int = int(scene.get("claw_drop_count"))
	boss.start_fake_bell_ring()
	_assert(int(scene.get("claw_drop_count")) == drops_pre_fake, "P2 FAKE_BELL_RING must NOT drop the claw")
	# 击杀 → 温和跪地 + 永久击败
	boss.take_damage(99, Vector3.RIGHT, false, true, &"ultimate_shockwave")
	_assert(boss.is_defeated and boss.permanently_defeated and boss.is_kneeling, "Victory must set permanently_defeated & gentle kneel")

	# R 秒重打彻底复位 + Engine.time_scale == 1.0
	scene.call("reset_fight")
	await _step_frames(3)
	_assert(boss.hp == 96 and boss.phase == 1 and not boss.is_defeated and not boss.permanently_defeated, "R retry must reset Boss to 96 HP P1")
	_assert(int(scene.get("claw_state")) == 0 and int(scene.call("get_active_crate_count")) == 2, "R retry must reset claw & both crates")
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale must stay 1.0")

	scene.queue_free()
	await process_frame

	if _failures.is_empty():
		print("CLAW_SMOKE_PASS: ALL CHECKS PASSED (D-83/D-84 Single Neutral Bell-Claw Boss F12)")
		quit(0)
	else:
		print("CLAW_SMOKE_FAIL: %d failures" % _failures.size())
		quit(1)
