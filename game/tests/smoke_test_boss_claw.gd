extends SceneTree

## F12「爪子 Boss（D-83 / D-84 单只中立摇铃巨爪版 · 斜瞄伸缩臂 & 砸地引爪升级）」Headless 冒烟测试
## 完整校验：
## 1. 场景唯一 1 只巨爪（零旧双爪/扭蛋机残留）、34×18m SOLID(0) 边界、D-40 黄铜防滚挡边、高位 RT 撤离龛
## 2. 中立 Y 摇铃垂直空抓直落（0°）& 冷却期间无视连按 Y（静音忙碌计数）
## 3. Boss 摇铃高频可靠（P1/P2 index 1 + 胸铃双金环 VFX + 忙碌仅跳过一次）+ 摇铃停步斜瞄锁玩家
## 4. 撞击触发停步斜瞄红激光锁：滑车 X 绝对冻结、炮塔旋转追踪慢走、高速爆发冻结斜角并沿斜线伸出抓人
## 5. 末段 0.38s 白金闪窗（斜刺落点！）：LB 无伤滑脱满蓝+1爆槽；B+LB 荡偏 4.5m 反抓 Boss 18 HP（P2 过载 22 HP）
## 6. Boss JUMP_SLAM & 玩家 B 重砸地均发声波环并高速引爪（9.5 m/s P1 / 12.0 m/s P2，停 ~1.3s 绝不自动落爪）
## 7. 误抓玩家：轻擦 1 HP + 弹回中央 + 0.6s 无敌（1 HP 下绝不秒死、绝不扔坑）
## 8. 双人同在落点内优先抓 Boss（亮橙吊环）
## 9. 管钳轻弹反 1.1s、推土机 B+LB 滑退 4.5m、熔渣吞弹 4 HP、废料箱 6 HP、P2 假摇铃不落爪
## 10. P2 半血硬锁 48 HP、单爪仍为 1、击杀温和跪地绿眸 + R 秒重打 + Engine.time_scale == 1.0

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

	# 2. 中立 Y 摇铃垂直直落（is_angled_lock == false, 0°）+ 冷却期无视连按 Y
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	scene.set("claw_x", -6.0)
	boss.global_position = Vector3(6.5, 0.0, 0.0)
	player.global_position = Vector3(2.0, 0.85, 0.0)
	_assert(int(scene.get("claw_state")) == 0, "Claw must start in PATROL (0)")
	player.chime_started.emit()
	_assert(int(scene.get("claw_state")) == 3, "Y chime during PATROL must enter DROP_WINDUP (3)")
	_assert(not bool(scene.get("is_angled_lock")) and absf(float(scene.get("claw_aim_angle"))) <= 0.01, "Y empty chime drop must stay strictly vertical (0 deg, is_angled_lock=false)")
	_assert(absf((scene.get("grab_target_pos") as Vector3).x - float(scene.get("claw_x"))) <= 0.05, "Vertical Y drop target must sit directly beneath carriage")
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

	# 2b. Boss 胸铃排在 P1/P2 前列 + 忙碌只跳过一次 + 主动摇铃触发停步斜瞄锁 + 金环特效！
	_assert(BossClaw.MOVE_CYCLE_P1.find(&"BELL_CALL_CLAW") <= 2, "P1 BELL_CALL_CLAW must be at index 1 or 2")
	_assert(BossClaw.MOVE_CYCLE_P2.find(&"BELL_CALL_CLAW") <= 2, "P2 BELL_CALL_CLAW must be at index 1 or 2")
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	scene.set("claw_x", -6.0)
	player.global_position = Vector3(5.0, 0.85, 0.0)
	boss.global_position = Vector3(7.5, 0.0, 0.0)
	# 测试忙碌时仅跳过一次，下一回合立刻优先补摇铃！
	scene.set("claw_state", 6) # COOLDOWN
	boss.set("_next_move_idx", 1) # P1 index 1 == BELL_CALL_CLAW
	boss.call("_trigger_next_move")
	_assert(bool(boss.get("_bell_retry_pending")), "Busy claw must defer BELL_CALL_CLAW once instead of burying it")
	scene.set("claw_state", 0) # PATROL (就绪)
	boss.call("_trigger_next_move")
	_assert(boss.real_bells_rung >= 1, "Boss must reliably ring chest bell on immediate retry once claw is ready")
	_assert(bool(boss.call("is_bell_ring_vfx_active")), "Boss chest bell golden ring VFX must be active after ringing")
	_assert(int(scene.get("claw_state")) == 2 and bool(scene.get("is_angled_lock")), "Boss real bell must lock player diagonally (LASER_LOCK_PLAYER=2, is_angled_lock=true)")

	# 2c. 空闲巨爪滑过玩家头顶时，Boss 主动摇响胸铃并立即落爪（含冷却与 CHARGE_RUSH 互斥校验）
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	_assert(is_equal_approx(float(scene.get("_overhead_bell_cd")), 0.0), "reset_fight must reset _overhead_bell_cd to 0.0")
	player.global_position = Vector3(0.5, 0.85, 0.0)
	player.velocity = Vector3.ZERO
	boss.global_position = Vector3(6.5, 0.0, 0.0)
	boss.call("_enter_state", BossClaw.BossState.IDLE_STANCE, 5.0)
	scene.set("claw_x", -2.5)
	scene.set("claw_patrol_dir", 1.0)
	for _i in range(30):
		await physics_frame
		if int(scene.get("claw_state")) == 3:
			break
	_assert(int(scene.get("claw_state")) == 3, "Idle claw gliding over player head must trigger immediate DROP_WINDUP (3)")
	_assert(boss.real_bells_rung >= 1 and bool(boss.call("is_bell_ring_vfx_active")), "Overhead claw trigger must make Boss ring chest bell with golden VFX")
	_assert(int(scene.get("claw_drop_count")) >= 1, "Overhead claw trigger must start a claw drop")
	_assert(absf((scene.get("grab_target_pos") as Vector3).x - player.global_position.x) <= 0.35, "Overhead opportunistic drop must target straight onto player head")
	_assert(float(scene.get("_overhead_bell_cd")) > 3.5, "Opportunistic overhead bell must start cooldown (~4.8s P1)")
	# 冷却期内再次头顶经过绝不重复摇铃落爪
	var bells_during_cd: int = boss.real_bells_rung
	var drops_during_cd: int = int(scene.get("claw_drop_count"))
	scene.set("claw_state", 0)
	scene.set("claw_x", 0.5)
	await _step_frames(5)
	_assert(boss.real_bells_rung == bells_during_cd and int(scene.get("claw_drop_count")) == drops_during_cd, "Opportunistic overhead bell must respect cooldown")
	_assert(int(scene.get("claw_state")) == 0, "Claw must remain in PATROL while overhead bell cooldown is active")
	# Boss CHARGE_RUSH 期间即使冷却归零也不触发机会摇铃
	scene.set("_overhead_bell_cd", 0.0)
	boss.call("_enter_state", BossClaw.BossState.CHARGE_RUSH, 1.0)
	await _step_frames(4)
	_assert(boss.real_bells_rung == bells_during_cd and int(scene.get("claw_state")) == 0, "Boss busy with CHARGE_RUSH must NOT trigger opportunistic overhead bell")

	# 3. 撞击触发停步旋转斜瞄红激光锁：滑车 X 绝对冻结、炮塔高速旋转紧跟慢走/跑跳/下落、高速爆发冻结斜角并瞬间斜线伸出！
	_assert(float(scene.get("CLAW_ANGLE_TRACK_SPEED")) >= 11.0, "Turret rotation speed must be >= 11 rad/s")
	_assert(float(scene.get("CLAW_DESCEND_SPEED")) >= 60.0, "Claw snap-stab descend speed must be fast (>= 60 m/s)")
	_assert(float(scene.get("BREAK_LOCK_SPEED_THRESHOLD")) >= 15.5, "Break-lock speed threshold must be >= 15.5 m/s")
	_assert(BossClaw.WALK_SPEED_P1 >= 5.5 and BossClaw.WALK_SPEED_P2 >= 7.0, "Boss patrol speeds must feel agile")
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	scene.set("claw_x", -5.5)
	var frozen_carriage_x: float = float(scene.get("claw_x"))
	player.global_position = Vector3(2.5, 0.85, 0.0)
	player.velocity = Vector3(20.5, 0.0, 0.0)
	boss.global_position = Vector3(5.0, 0.0, 0.0)
	boss.take_damage(2, Vector3.RIGHT, false, true, &"iron_ball")
	_assert(int(scene.get("claw_state")) == 2, "Impact hit (iron_ball) must trigger LASER_LOCK_PLAYER (2)")
	_assert(bool(scene.get("is_angled_lock")), "Impact lock must set is_angled_lock=true")
	_assert(bool(boss.call("is_bell_ring_vfx_active")) and boss.real_bells_rung >= 1, "Boss must visibly ring chest bell when claw lock starts")
	await _step_frames(2)
	_assert(int(scene.get("claw_state")) == 2 and not bool(scene.get("claw_laser_pinned")), "Impact grace window (0.18s) must keep laser locked instead of self-breaking")
	_assert(absf(float(scene.get("claw_x")) - frozen_carriage_x) <= 0.001, "Carriage MUST FREEZE horizontally during LASER_LOCK_PLAYER")
	_assert(float(scene.get("claw_aim_angle")) > 0.15, "Turret must rotate positively toward player on the right")
	player.velocity = Vector3.ZERO
	# 慢速右走 16 帧，滑车仍冻结在 frozen_carriage_x，角度紧贴追踪玩家！
	var angle_before_walk: float = float(scene.get("claw_aim_angle"))
	Input.action_press(&"move_right")
	await _step_frames(16)
	Input.action_release(&"move_right")
	_assert(int(scene.get("claw_state")) == 2 and not bool(scene.get("claw_laser_pinned")), "Slow walking must NOT break LASER_LOCK_PLAYER")
	_assert(absf(float(scene.get("claw_x")) - frozen_carriage_x) <= 0.001, "Carriage must remain FROZEN while tracking slow walk")
	_assert(float(scene.get("claw_aim_angle")) > angle_before_walk, "Turret angle must rotate to follow slow-walking player")
	_assert(absf((scene.get("grab_target_pos") as Vector3).x - player.global_position.x) <= 0.65, "Tight diagonal laser target must glue close to slow-walking player")
	# 正常跑跳（斜向总速度 ~17.5 > 15.5）和下落绝不误断锁！
	player.current_state = EevoPlayer.MoveState.NORMAL
	player.velocity = Vector3(9.4, 14.8, 0.0)
	await _step_frames(3)
	_assert(int(scene.get("claw_state")) == 2 and not bool(scene.get("claw_laser_pinned")), "Normal running jump (vx=9.4, vy=14.8) must NOT break LASER_LOCK_PLAYER")
	player.velocity = Vector3(9.4, -17.0, 0.0)
	await _step_frames(3)
	_assert(int(scene.get("claw_state")) == 2 and not bool(scene.get("claw_laser_pinned")), "Normal falling (vx=9.4, vy=-17.0) must NOT break LASER_LOCK_PLAYER")
	# 高速爆发（speed >= 15.5）瞬间甩脱并钉死斜角，极短前摇后沿斜线快刺！
	player.velocity = Vector3(20.5, 0.0, 0.0)
	var pre_break_angle: float = float(scene.get("claw_aim_angle"))
	var pre_break_target_x: float = (scene.get("grab_target_pos") as Vector3).x
	await _step_frames(2)
	_assert(bool(scene.get("claw_laser_pinned")), "High-speed burst must pin the diagonal red laser")
	_assert(int(scene.get("claw_state")) == 3, "Breaking laser lock must enter DROP_WINDUP (3)")
	_assert(float(scene.get("claw_drop_windup_left")) <= 0.43, "Laser-break snap must enter DROP_WINDUP with minimal delay before 0.38s flash")
	_assert(absf(float(scene.get("claw_x")) - frozen_carriage_x) <= 0.001, "Carriage must stay frozen during angled DROP_WINDUP")
	_assert(absf(float(scene.get("claw_aim_angle")) - pre_break_angle) <= 0.02, "Pinned diagonal angle must freeze at burst moment")
	# 等待斜向伸缩臂高速伸展到 grab_target_pos 附近
	for _i in range(45):
		await physics_frame
		if bool(scene.get("claw_descending")) and float(scene.get("claw_ext_len")) > 6.0:
			break
	var tip: Vector3 = scene.get("claw_tip_pos")
	_assert(absf(tip.x - frozen_carriage_x) > 2.0 and float(scene.get("claw_ext_len")) > 6.0, "Claw head must telescope diagonally along aim vector (tip=%s carriage=%.2f)" % [str(tip), frozen_carriage_x])
	_assert(absf((scene.get("grab_target_pos") as Vector3).x - pre_break_target_x) <= 0.25, "Grab endpoint must stay pinned to diagonal laser hit point")

	# 3b. Boss 主动喷射闪爪（DODGE_CLAW）与硬直易抓对比！
	_assert(BossClaw.DODGE_DISTANCE_P1 / BossClaw.DODGE_DURATION_P1 <= 13.5, "Boss P1 dodge speed must feel weighty (<= 13.5 m/s)")
	scene.call("reset_fight")
	boss.set_physics_process(true)
	await _step_frames(2)
	player.global_position = Vector3(-8.5, 0.85, 0.0)
	player.velocity = Vector3.ZERO
	boss.global_position = Vector3(1.0, 0.0, 0.0)
	boss.velocity = Vector3.ZERO
	boss.call("_enter_state", BossClaw.BossState.IDLE_STANCE, 5.0)
	scene.set("claw_x", 1.0)
	_assert(not boss.is_claw_vulnerable(), "Idle Boss must NOT be claw-vulnerable")
	var boss_start_x: float = boss.global_position.x
	var max_dodge_disp: float = 0.0
	player.chime_started.emit()
	_assert(boss.state == BossClaw.BossState.DODGE_CLAW, "Un-staggered Boss under Y drop must actively enter DODGE_CLAW")
	_assert(boss.claw_dodges_done == 1, "claw_dodges_done must increment on active dodge")
	for _i in range(70):
		await physics_frame
		max_dodge_disp = maxf(max_dodge_disp, absf(boss.global_position.x - boss_start_x))
		if int(scene.get("claw_state")) == 6:
			break
	_assert(int(scene.get("boss_grab_count")) == 0, "Un-staggered Boss must escape Y drop via DODGE_CLAW")
	_assert(max_dodge_disp >= 3.8, "Boss dodge must displace >= 3.8m away from grab center (peak moved %.2fm)" % max_dodge_disp)
	# 边缘防撞墙：贴右边界时必须向左反向闪开，不能傻傻顶墙被抓！
	scene.call("reset_fight")
	boss.set_physics_process(true)
	await _step_frames(2)
	player.global_position = Vector3(-8.5, 0.85, 0.0)
	boss.global_position = Vector3(8.5, 0.0, 0.0)
	boss.velocity = Vector3.ZERO
	boss.call("_enter_state", BossClaw.BossState.IDLE_STANCE, 5.0)
	scene.set("claw_x", 8.2)
	player.chime_started.emit()
	_assert(boss.state == BossClaw.BossState.DODGE_CLAW, "Cornered un-staggered Boss must still DODGE_CLAW")
	for _i in range(70):
		await physics_frame
		if int(scene.get("claw_state")) == 6:
			break
	_assert(int(scene.get("boss_grab_count")) == 0 and boss.global_position.x < 5.0, "Cornered Boss must dodge LEFT away from wall and escape grab (got x=%.2f)" % boss.global_position.x)

	# 硬直后 Y 垂直落爪必须稳稳抓中并砸槽 18 HP（P2 过载 22 HP）！
	scene.call("reset_fight")
	boss.set_physics_process(true)
	await _step_frames(2)
	player.global_position = Vector3(-8.5, 0.85, 0.0)
	boss.global_position = Vector3(2.0, 0.0, 0.0)
	boss.velocity = Vector3.ZERO
	boss.on_parried(Vector3.ZERO, &"light")
	_assert(boss.is_claw_vulnerable(), "Parried Boss must be claw-vulnerable")
	scene.set("claw_x", 2.0)
	player.chime_started.emit()
	_assert(boss.state != BossClaw.BossState.DODGE_CLAW, "Staggered Boss must NOT dodge Y drop")
	for _i in range(160):
		await physics_frame
		if int(scene.get("pit_slam_count")) >= 1:
			break
	_assert(int(scene.get("boss_grab_count")) == 1 and int(scene.get("pit_slam_count")) == 1, "Staggered Boss must be cleanly grabbed & pit-slammed")
	_assert(int(scene.get("last_pit_slam_damage")) == 18, "P1 staggered Y-drop pit slam must deal 18 HP (got %d)" % int(scene.get("last_pit_slam_damage")))

	# D-60 熔渣反吐短硬直 0.85s 同样可被 Y 抓，P2 过载槽位结算 22 HP！
	scene.call("reset_fight")
	boss.set_physics_process(true)
	await _step_frames(2)
	boss.hp = 48
	boss.phase = 2
	scene.set("overloaded_pit_idx", 1) # 右侧高温压机槽过载 22 HP
	player.global_position = Vector3(-8.5, 0.85, 0.0)
	boss.global_position = Vector3(3.0, 0.0, 0.0)
	boss.velocity = Vector3.ZERO
	boss.take_damage(2, Vector3.RIGHT, false, true, &"swallow_shot")
	_assert(boss.is_claw_vulnerable() and boss.stun_timer >= 0.80, "D-60 slag shot must briefly stagger Boss (~0.85s) so claw can grab it")
	scene.set("claw_x", 3.0)
	player.chime_started.emit()
	for _i in range(160):
		await physics_frame
		if int(scene.get("pit_slam_count")) >= 1:
			break
	_assert(int(scene.get("boss_grab_count")) == 1 and int(scene.get("last_pit_slam_damage")) == 22, "P2 slag-staggered Boss grabbed into overloaded pit must take 22 HP (got %d)" % int(scene.get("last_pit_slam_damage")))

	# 4. 末段 0.38s 白金闪窗（支持斜刺落点！）：LB 轻弹反无伤滑脱 + 满蓝 + 爆槽；B+LB 重钟荡偏反抓 Boss 18 HP！
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	scene.set("claw_x", -5.0)
	player.global_position = Vector3(2.0, 0.85, 0.0) # 与滑车相距 7m，验证斜刺也能弹反！
	player.normal_energy = 20.0
	var hp_light: int = player.hp
	var oc_light: float = player.overcharge_energy
	scene.call("_begin_laser_lock", &"impact")
	scene.set("claw_aim_angle", float(scene.call("_compute_angle_to_point", player.global_position.x, player.global_position.y + 0.85)))
	scene.set("claw_laser_pinned", true)
	scene.call("_start_drop_windup", true)
	scene.set("claw_drop_windup_left", 0.35) # 进入 0.38s 白金闪窗
	_assert(bool(scene.call("is_in_claw_parry_flash")), "Final 0.38s must be in white-gold parry flash window")
	var dodged: bool = bool(scene.call("try_parry_claw", &"light", player.global_position))
	_assert(dodged, "LB parry at angled grab target must succeed")
	_assert(player.hp == hp_light, "LB parry dodge must deal 0 damage")
	_assert(is_equal_approx(player.normal_energy, player.max_normal_energy), "LB parry must refill energy")
	_assert(player.overcharge_energy > oc_light, "LB parry must add +1 overcharge")
	_assert(player._invuln_timer >= 0.40, "LB parry must grant >= 0.45s i-frames")
	_assert(int(scene.get("claw_state")) == 6 and float(scene.get("claw_cooldown_timer")) >= 3.9, "Parried claw must enter 4.0s cooldown")

	# B+LB 荡偏 4.5m 反抓 Boss（斜刺落点 +1.0 -> Boss +5.5！）→ 拖入槽位重摔 18 HP（并验证拖行中跳砍 +2 HP）
	scene.call("reset_fight")
	boss.set_physics_process(true)
	await _step_frames(2)
	boss.set_physics_process(false)
	scene.set("claw_x", -5.0)
	player.global_position = Vector3(1.0, 0.85, 0.0)
	boss.global_position = Vector3(5.5, 0.0, 0.0) # 距斜刺落点 +1.0 正好 +4.5m！
	scene.call("_begin_laser_lock", &"impact")
	scene.set("claw_aim_angle", float(scene.call("_compute_angle_to_point", player.global_position.x, 0.0)))
	scene.set("claw_laser_pinned", true)
	scene.call("_start_drop_windup", true)
	scene.set("claw_drop_windup_left", 0.30)
	_assert(not boss.is_claw_vulnerable(), "Verify un-staggered Boss is STILL caught by B+LB heavy claw deflect")
	var deflected: bool = bool(scene.call("try_parry_claw", &"heavy", player.global_position))
	_assert(deflected and int(scene.get("claw_state")) == 5, "B+LB heavy parry on angled grab must deflect and grab Boss (DRAG_TO_PIT=5)")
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

	# 5a. Boss 跃起砸地发出巨响（直接走 _on_jump_slam_impact！）→ 加速引爪（9.5 m/s P1），并在目标上方停留 ~1.3s 绝不自动落爪！
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	player.global_position = Vector3(9.0, 0.85, 0.0)
	scene.set("claw_x", -8.0)
	boss.global_position = Vector3(4.0, 0.0, 0.0)
	boss.call("_on_jump_slam_impact")
	_assert(int(scene.get("claw_state")) == 1, "Boss JUMP_SLAM noise must put idle claw in SEEK_NOISE (1)")
	await _step_frames(30) # 0.5s * 9.5 m/s = 4.75m
	_assert(float(scene.get("claw_x")) > -4.0, "SEEK_NOISE must glide briskly at ~9.5 m/s toward Boss X (got %.2f)" % float(scene.get("claw_x")))
	_assert(int(scene.get("claw_drop_count")) == 0, "SEEK_NOISE must NEVER drop the claw automatically")
	# 走到目标后至少再停 ~1.0s 仍保持 SEEK_NOISE（总停留 1.3s）
	for _i in range(60):
		await physics_frame
		if absf(float(scene.get("claw_x")) - 4.0) <= 0.16:
			break
	await _step_frames(45) # 0.75s < 1.30s
	_assert(int(scene.get("claw_state")) == 1, "SEEK_NOISE must hold ~1.3s at slam target (got state=%d)" % int(scene.get("claw_state")))
	_assert(int(scene.get("claw_drop_count")) == 0, "Holding at noise target must NEVER auto-drop")

	# 5a-2. SEEK_NOISE 途中再次发出巨响，目标点必须即时更新到新位置（绝不自动落爪）！
	scene.call("notify_noise", 2.5)
	_assert(int(scene.get("claw_state")) == 1 and absf(float(scene.get("claw_noise_target_x")) - 2.5) <= 0.05, "New noise during SEEK_NOISE must retarget claw cleanly")

	# 5b. 玩家按 B 变重砸地巨响 → 若爪子就绪，直接惊动盲爪进入斜瞄红激光锁玩家！（不替 Boss 响胸铃；忙碌时不叠加！）
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	scene.set("claw_x", 7.0)
	boss.global_position = Vector3(9.0, 0.0, 0.0)
	var bells_pre_slam: int = boss.real_bells_rung
	player.global_position = Vector3(-5.0, 3.8, 0.0)
	player.velocity = Vector3(0.0, -14.0, 0.0)
	Input.action_press(&"iron_ball")
	for _i in range(35):
		await physics_frame
		if int(scene.get("player_slam_noise_count")) >= 1:
			break
	Input.action_release(&"iron_ball")
	_assert(int(scene.get("player_slam_noise_count")) >= 1, "Player heavy B ground-slam must emit noise event")
	_assert(int(scene.get("claw_state")) == 2 and bool(scene.get("is_angled_lock")), "Player heavy B ground-slam with ready claw must trigger LASER_LOCK_PLAYER (2) diagonally on player")
	_assert(absf((scene.get("grab_target_pos") as Vector3).x - player.global_position.x) <= 2.2, "Player slam laser lock must aim toward player (target=%.2f player=%.2f)" % [(scene.get("grab_target_pos") as Vector3).x, player.global_position.x])
	_assert(boss.real_bells_rung == bells_pre_slam, "Player slam direct claw lock must NOT falsely increment Boss real_bells_rung")
	# 爪子忙碌/冷却时再砸地 → 只放声波环，绝不叠锁！
	scene.set("claw_state", 6) # COOLDOWN
	scene.set("claw_cooldown_timer", 2.5)
	scene.set("_player_slam_cooldown", 0.0)
	player.global_position = Vector3(-5.0, 3.8, 0.0)
	player.velocity = Vector3(0.0, -14.0, 0.0)
	Input.action_press(&"iron_ball")
	for _i in range(35):
		await physics_frame
		if int(scene.get("player_slam_noise_count")) >= 2:
			break
	Input.action_release(&"iron_ball")
	_assert(int(scene.get("claw_state")) == 6, "Player heavy B slam during COOLDOWN must NOT stack or override claw lock")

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
	_assert(boss.skids_taken == 1 and absf(boss.stun_timer - 1.2) <= 0.05 and boss.is_claw_vulnerable(), "BULLDOZER_CHARGE B+LB must skid & stagger 1.2s (claw-vulnerable)")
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
	_assert(int(scene.get("crate_boss_hit_count")) == 1 and boss.hp == hp_pre_crate - 6 and boss.is_claw_vulnerable() and boss.stun_timer >= 0.55, "Scrap crate blast must deal 6 HP & stagger Boss ~0.9s (got %d -> %d, stun=%.2f)" % [hp_pre_crate, boss.hp, boss.stun_timer])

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

	# 10. 自主打磨升级校验（D-85 / D-87 / D-92 / TopCenter 置顶提示 / 开场演示 / 诱偏防读心 / X 抽箱 / 真空骨导）
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	var primary_lbl := scene.get_node_or_null("HUD/TopCenterBanner/Panel/VBox/PrimaryHintLabel") as Label
	var env_badge := scene.get_node_or_null("HUD/TopCenterBanner/Panel/VBox/EnvBadgeLabel") as Label
	_assert(primary_lbl != null and primary_lbl.text.contains("B+LB"), "TopCenterBanner primary hint must highlight B+LB counter")
	_assert(env_badge != null and not env_badge.visible, "EnvBadgeLabel must stay hidden in default 1.0g pressurized mode")
	_assert(float(scene.get("_opening_demo_timer")) > 1.0 and int(scene.get("claw_state")) == 0, "Opening visual demo must run without blocking PATROL")

	# D-87：Boss JUMP_SLAM 必须生成原生 BossGroundWave（can_parry=false, can_swallow=false）
	boss.global_position = Vector3(0.0, 0.0, 0.0)
	boss.call("_on_jump_slam_impact")
	await _step_frames(2)
	var found_waves: int = 0
	for pnode in get_nodes_in_group(&"enemy_projectiles"):
		if pnode is BossGroundWave:
			found_waves += 1
			var gw := pnode as BossGroundWave
			_assert(not gw.can_parry and not gw.can_swallow, "D-87 JUMP_SLAM wave must be unparryable & unswallowable BossGroundWave")
	_assert(found_waves == 2, "JUMP_SLAM must spawn 2 directional BossGroundWaves (got %d)" % found_waves)

	# 攻击承诺：CHARGE_LASER / CHARGE_RUSH / BELL_WINDUP 期间绝不被 Y 落爪抽风取消
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	boss.global_position = Vector3(2.0, 0.0, 0.0)
	for committed_state in [BossClaw.BossState.CHARGE_LASER, BossClaw.BossState.CHARGE_RUSH, BossClaw.BossState.BELL_WINDUP]:
		boss.call("_enter_state", committed_state, 1.0)
		_assert(not boss.try_dodge_claw(2.0, 3.15), "Boss must NOT dodge-cancel committed attack state %d" % int(committed_state))

	# 斜瞄红激光诱偏：激光钉在 Boss 旁 2.6m 处时不该被 Boss 读心闪走，方便 B+LB 反抓！
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	player.global_position = Vector3(-0.6, 0.85, 0.0)
	boss.global_position = Vector3(2.0, 0.0, 0.0) # 距玩家落点 2.6m (> 1.65m 窄闪窗, < 4.5+2.1m 荡偏抓距)
	scene.set("claw_x", -5.0)
	scene.call("_begin_laser_lock", &"impact")
	scene.set("claw_aim_angle", float(scene.call("_compute_angle_to_point", player.global_position.x, 0.0)))
	scene.set("claw_laser_pinned", true)
	scene.call("_start_drop_windup", true)
	_assert(boss.state != BossClaw.BossState.DODGE_CLAW, "Angled laser bait 2.6m beside Boss must NOT trigger psychic DODGE_CLAW")

	# X/J 抽击可抽飞带轮废料箱撞爆 Boss（>= CRATE_HIT_BOSS_SPEED）
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	player.global_position = Vector3(0.0, 0.85, 0.0)
	player.facing = 1.0
	boss.global_position = Vector3(8.5, 0.0, 0.0)
	Input.action_press(&"attack")
	await _step_frames(3)
	Input.action_release(&"attack")
	var crates_arr: Array = scene.get("_crates")
	_assert(float((crates_arr[1] as Dictionary)["vx"]) >= 4.5, "X/J whip must knock nearby scrap crate >= CRATE_HIT_BOSS_SPEED")

	# D-85 / D-92：set_chamber_gravity(0.0) 与 set_vacuum_mode(true) 生态兼容 + 真空悬空摇铃禁传 / 踩地骨导可摇
	scene.call("reset_fight")
	boss.set_physics_process(true)
	await _step_frames(2)
	scene.call("set_chamber_gravity", 0.0)
	scene.call("set_vacuum_mode", true)
	_assert(is_equal_approx(player.gravity_strength, 0.0) and player.in_vacuum, "0.0g + vacuum must propagate to player")
	_assert(is_equal_approx(boss.gravity_ratio, 0.0) and is_equal_approx(boss.arena_gravity, 0.0), "0.0g must propagate to Boss")
	_assert(env_badge != null and env_badge.visible and env_badge.text.contains("失重") and env_badge.text.contains("真空"), "EnvBadge must show 0.0g & vacuum tags")
	# Boss 在 0.0g 跃起砸地不会漂死天花板，能自动落回甲板
	boss.global_position = Vector3(0.0, 0.0, 0.0)
	boss.start_jump_slam()
	var peak_zero_g_y: float = 0.0
	for _i in range(95):
		await physics_frame
		peak_zero_g_y = maxf(peak_zero_g_y, boss.global_position.y)
		if boss.state != BossClaw.BossState.JUMP_RISE and boss.state != BossClaw.BossState.JUMP_SLAM_DROP:
			break
	_assert(peak_zero_g_y <= 5.25 and boss.global_position.y <= 0.25, "0.0g Boss jump must stay clamped and return to deck (peak=%.2f end=%.2f)" % [peak_zero_g_y, boss.global_position.y])
	# 真空悬空摇铃被拦截；踩稳甲板骨导摇铃成功
	boss.set_physics_process(false)
	scene.set("claw_state", 0)
	scene.set("claw_x", -6.0)
	player.global_position = Vector3(2.0, 3.6, 0.0)
	player.velocity = Vector3.ZERO
	await _step_frames(2)
	_assert(not bool(scene.call("request_bell_drop", &"player_y")), "Midair Y bell chime in vacuum must NOT travel to gantry claw")
	player.global_position = Vector3(2.0, 0.72, 0.0)
	await _step_frames(2)
	_assert(bool(scene.call("request_bell_drop", &"player_y")), "Grounded Y bell chime in vacuum must conduct through steel deck")

	# R 秒重打彻底复位 + Engine.time_scale == 1.0 + 生态恢复默认 1.0g 增压
	scene.call("reset_fight")
	await _step_frames(3)
	_assert(is_equal_approx(player.gravity_strength, 34.0) and not player.in_vacuum and not env_badge.visible, "R retry must restore 1.0g pressurized default & hide env badge")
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
