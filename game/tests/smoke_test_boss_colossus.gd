extends SceneTree

## 15 · 拼船巨像 Boss（#9 镇核大巨像 — 真结局压轴）Headless 冒烟测试
## 覆盖全部关键设计不变量：
## 1. 150 HP = 50 + 50 + 50 三阶段硬锁，独立 BossColossus（非 TestEnemy），双 D-48 巨爪与金色控制室门
## 2. 控制室开关保留 Boss HP / 阶段 / 不断电，切换 0.0g / 破口真空 / 2.0g 高重力并触发 D-48 动画钩子
## 3. 破口抽风真空立刻熄灭 P1 烈焰护罩；D-60 吞熔核弹 = 5 HP；X/J = 2 HP
## 4. P2 热震 (ICE+FIRE) 瞬间裂开胸舱；D-85 安全不变量：提前切 2.0g 高重力裂壳后触发 0.8s 剧震震落 3 枚胸栓到地面，
##    用 B 黑铁球逐一砸碎达成 pins_broken == 3（绝不跳过或崩溃！）
## 5. P3 外环 2.0g 高重力压扁巨像 24 HP + 4.0s 金冠跪地；B+LB 弹反红激光扫射 = 12 HP
## 6. 黄金摇篮温和真结局 + R 重置 + Engine.time_scale == 1.0

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("COLOSSUS SMOKE FAIL: " + msg)


func _init() -> void:
	call_deferred("_run_checks")


func _step_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _run_checks() -> void:
	var packed := load("res://scenes/proto_boss_colossus.tscn") as PackedScene
	_assert(packed != null, "proto_boss_colossus.tscn failed to load")
	if packed == null:
		quit(1)
		return

	var scene := packed.instantiate()
	root.add_child(scene)
	await _step_frames(4)

	var player := scene.get_node_or_null("EevoPlayer") as EevoPlayer
	var boss := scene.get_node_or_null("BossColossus") as BossColossus
	var door := scene.get_node_or_null("ArenaParts/ControlDoorZone") as Area3D
	_assert(player != null and boss != null and door != null, "Core nodes missing")
	_assert(not ((boss as Node) is TestEnemy), "BossColossus must NOT extend TestEnemy")
	_assert(boss.max_hp == 150 and boss.hp == 150 and boss.phase == 1, "BossColossus must start at 150 HP P1")
	_assert(BossColossus.PHASE_2_THRESHOLD == 100 and BossColossus.PHASE_3_THRESHOLD == 50, "Phase gates must be 100 / 50 (50+50+50)")
	_assert(get_nodes_in_group(&"d48_giant_claws").size() == 2, "Must have 2 D-48 giant claws")
	_assert(get_nodes_in_group(&"grapple_anchors").size() >= 4, "Must have >=4 brass grapple anchors for D-92 vacuum/high-g mobility")
	_assert(get_nodes_in_group(&"energy_orbs").size() >= 2, "Must have >=2 normal energy orbs preventing vacuum starvation")
	_assert(float(scene.get("env_power")) == 1.0, "Boss arena power must remain 1.0")
	_assert(boss.state == BossColossus.BossState.INTRO_SHOWCASE, "Fresh wake_up must enter harmless INTRO_SHOWCASE")

	# 1. P1 烈焰护罩初始开启 + 攻击立刻跳过开场演出 + D-60 = 5 HP + X/J = 2 HP
	_assert(boss.shroud_active, "P1 fire shroud must start active")
	boss.take_damage(1, Vector3.RIGHT, false, true, &"whip")
	_assert(boss.hp == 148, "X/J whip must deal 2 HP (got %d)" % boss.hp)
	_assert(boss.state == BossColossus.BossState.IDLE_HOVER, "Attacking during INTRO_SHOWCASE must skip straight into combat")
	boss.take_damage(2, Vector3.RIGHT, true, true, &"swallow_shot")
	_assert(boss.hp == 143, "D-60 swallow molten orb must deal 5 HP (got %d)" % boss.hp)

	# 2. 控制室开关不丢 HP / 不掉电 / 开启战术慢动作，切 [2] 破口抽风触发 D-48 巨爪动画并立即熄灭 P1 火焰护罩！
	var hp_before_ctrl: int = boss.hp
	scene.call("toggle_control_room")
	_assert(bool(scene.get("control_room_open")), "Control room must open via toggle")
	_assert(Engine.time_scale < 0.5, "Opening control room must engage tactical slow-mo (got %.2f)" % Engine.time_scale)
	_assert(boss.hp == hp_before_ctrl and float(scene.get("env_power")) == 1.0, "Control room toggle must preserve HP and keep power=1.0")
	scene.call("switch_topology_slot", 1) # BREACH_VENT
	_assert(int(scene.get("current_slot")) == 1 and float(scene.get("env_pressure")) == 0.0, "Slot 1 must set vacuum pressure=0.0")
	_assert(bool(scene.get("d48_claw_anim_active")) and int(scene.get("control_room_relocations")) >= 1, "D-48 claw animation hook must activate on relocation")
	_assert(not boss.shroud_active and boss.shroud_snuffed_by_vent, "Breach Vent vacuum must snuff P1 fire shroud immediately")
	scene.call("toggle_control_room")
	_assert(not bool(scene.get("control_room_open")) and is_equal_approx(Engine.time_scale, 1.0), "Control room must close cleanly and restore time_scale=1.0")

	# 3. 提前把房间移到 [3] 外环 2.0g 高重力带（测试 D-85 安全不变量前置条件！）
	scene.call("switch_topology_slot", 2) # OUTER_HIGH_G
	_assert(float(scene.get("env_gravity_g")) >= 1.5 and player.gravity_strength > 34.0, "Slot 2 must apply high gravity to player & RoomEnv")
	_assert(boss.hp == hp_before_ctrl, "Relocating to Slot 2 in P1 must preserve HP")

	# 打满 P1 跨门槛（真实 D-60 连击：验证单发仍严格 5 HP 且跨 100 硬锁进 P2！）
	for _i in range(10):
		if boss.phase >= 2:
			break
		boss.take_damage(2, Vector3.RIGHT, false, true, &"swallow_shot")
	_assert(boss.phase == 2 and boss.hp == 100, "P1 must hard-cap at 100 HP entering P2 (got phase=%d hp=%d)" % [boss.phase, boss.hp])
	_assert(not boss.chest_open, "P2 chest must start closed before thermal crack")

	# 4. D-85 核心安全不变量：已在 2.0g 高重力下按 [T] 热震裂壳 → 触发 0.8s 剧震震落全部 3 枚黄铜胸栓到地面！
	scene.call("toggle_thermal_mode")
	_assert(boss.chest_shell_cracked and boss.chest_open, "Thermal shock must crack and open P2 chest bay")
	_assert(boss.d85_quake_triggered and boss.d85_quake_timer > 0.0, "D-85 early high-gravity crack must start 0.8s quake")
	_assert(boss.pins_broken == 0 and boss.phase == 2, "Must NEVER skip pins_broken == 3")
	# 推进 0.9s 以上等待剧震结束并让胸栓落到地面
	await _step_frames(95)
	_assert(boss.pins_on_floor, "D-85 quake must shake all 3 chest pins onto the floor")
	var pins := boss.get_chest_pins()
	_assert(pins.size() == 3, "Must have exactly 3 chest pins")
	for pin in pins:
		_assert(pin.on_floor and not pin.is_defeated and pin.visible, "Pin %d must rest on floor ready to smash" % pin.pin_index)

	# 试图提前把 Boss 血量打穿 P2 → pins_broken < 3 时必须硬锁 50 HP 不进 P3！
	for _i in range(12):
		boss.take_damage(2, Vector3.RIGHT, false, true, &"swallow_shot")
	_assert(boss.phase == 2 and boss.hp == 50 and boss.pins_broken == 0, "P2 must hard-lock at 50 HP until pins_broken == 3")

	# 用 B 黑铁球逐一砸碎全部 3 枚地面胸栓（验证 pins_broken: 0 -> 1 -> 2 -> 3！）
	Input.action_press(&"iron_ball")
	for i in range(pins.size()):
		var pin := pins[i]
		player.global_position = Vector3(pin.global_position.x, pin.global_position.y, 0.0)
		player.velocity = Vector3.ZERO
		await _step_frames(3)
		_assert(pin.is_defeated and boss.pins_broken == i + 1, "B iron ball must smash floor pin %d (pins_broken=%d)" % [i, boss.pins_broken])
	Input.action_release(&"iron_ball")

	_assert(boss.pins_broken == 3 and boss.phase == 3, "Breaking 3rd pin must transition cleanly to P3 (got phase=%d pins=%d)" % [boss.phase, boss.pins_broken])
	# 因为已经在 OUTER_HIGH_G，进 P3 自动触发第一次压扁（50 -> 26 HP, 24 HP + 4.0s 金冠跪地）！
	_assert(boss.flatten_count >= 1 and boss.last_flatten_damage == 24, "Outer 2.0g flatten must deal 24 HP")
	_assert(boss.hp == 26, "P3 flatten must drop 50 -> 26 HP (got %d)" % boss.hp)
	_assert(boss.state == BossColossus.BossState.KNEEL_VULNERABLE and boss.kneel_timer >= 3.5, "Flatten must trigger 4.0s golden crown kneel")

	# 5. 红激光全向对齐（含右侧目标不穿帮！）+ B+LB 弹反红激光扫射 = 12 HP
	player.global_position = Vector3(boss.global_position.x + 8.0, boss.global_position.y + 4.5, 0.0)
	boss.state = BossColossus.BossState.RED_LASER_SWEEP
	boss.red_laser_active = true
	boss.red_laser_parry_window = true
	boss.red_laser_angle = float(boss.call("_aim_angle_to_player"))
	_assert(cos(boss.red_laser_angle) > 0.5 and sin(boss.red_laser_angle) > 0.1, "Red laser must aim RIGHT+UP when player stands right-up")
	boss.call("_update_visual_states", 0.016)
	var laser_mesh := boss.get("_red_laser_beam") as MeshInstance3D
	_assert(laser_mesh != null and is_equal_approx(laser_mesh.rotation.z, boss.red_laser_angle), "Red laser mesh rotation.z must match world aim angle (no inverted cross-tilt)")
	boss.is_telegraphing = true
	boss.is_parryable = true
	boss.attack_weight = &"heavy"
	var hp_pre_laser: int = boss.hp
	boss.on_heavy_parried(player.global_position, Vector3.LEFT)
	_assert(boss.hp == hp_pre_laser - 12 and boss.laser_deflect_count == 1, "B+LB red laser deflect must deal exactly 12 HP (got %d -> %d)" % [hp_pre_laser, boss.hp])

	# 5b. D-87 P3 高重力双地波必须 can_parry=false 且 can_swallow=false
	scene.call("_spawn_ground_waves", boss.global_position.x)
	await _step_frames(1)
	var gw_count: int = 0
	for pnode in get_nodes_in_group(&"enemy_projectiles"):
		if pnode is BossGroundWave:
			gw_count += 1
			_assert(not bool(pnode.get("can_parry")) and not bool(pnode.get("can_swallow")), "D-87 BossGroundWave must be unparryable and unswallowable")
	_assert(gw_count == 2, "P3 gravity crush must emit 2 BossGroundWave instances (got %d)" % gw_count)

	# 6. D-60(5) + LT(5) + 2×X/J(2+2) = 14 HP → 击杀进入温和黄金摇篮真结局！
	boss.take_damage(2, Vector3.RIGHT, true, true, &"swallow_shot") # 14 -> 9
	boss.take_damage(1, Vector3.RIGHT, true, true, &"lt_burst")     # 9 -> 4
	boss.take_damage(1, Vector3.RIGHT, false, true, &"whip")        # 4 -> 2
	boss.take_damage(1, Vector3.RIGHT, false, true, &"whip")        # 2 -> 0
	_assert(boss.is_defeated and boss.hp == 0 and boss.victory_cradle_active, "Defeating Colossus must activate serene golden cradle victory (hp=%d)" % boss.hp)

	# 7. R 秒重打 / reset_fight() 恢复全状态且 Engine.time_scale == 1.0 + D-85 外部接口校验
	scene.call("reset_fight")
	await _step_frames(3)
	_assert(boss.hp == 150 and boss.phase == 1 and not boss.is_defeated, "Reset must restore 150 HP P1")
	_assert(boss.state == BossColossus.BossState.IDLE_HOVER, "Reset must skip intro straight to IDLE_HOVER (D-06)")
	_assert(boss.shroud_active and not boss.chest_open and boss.pins_broken == 0 and not boss.pins_on_floor, "Reset must restore shroud & pins")
	_assert(int(scene.get("current_slot")) == 0 and float(scene.get("env_gravity_g")) == 0.0, "Reset must restore Slot 0 Core 0.0g")
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale must equal 1.0 after reset")

	# 7b. D-85 外部重力/真空接口
	scene.call("set_chamber_gravity", 0.5)
	_assert(is_equal_approx(float(scene.get("env_gravity_g")), 0.5) and player.gravity_strength > 10.0, "set_chamber_gravity(0.5) must sync RoomEnv & player")
	scene.call("set_vacuum_mode", true)
	_assert(is_equal_approx(float(scene.get("env_pressure")), 0.0) and player.in_vacuum, "set_vacuum_mode(true) must sync RoomEnv & player")
	scene.call("set_vacuum_mode", false)
	_assert(is_equal_approx(float(scene.get("env_pressure")), 1.0) and not player.in_vacuum, "set_vacuum_mode(false) must restore pressurized air")

	# 7c. 0.0g 空中高速 B 黑铁球直接撞碎未震落胸栓（修复 ChestPinEntity 无物理碰撞体无法空中球撞 bug）
	scene.call("reset_fight")
	await _step_frames(2)
	scene.call("switch_topology_slot", 1)
	for _i in range(10):
		if boss.phase >= 2:
			break
		boss.take_damage(2, Vector3.RIGHT, false, true, &"swallow_shot")
	scene.call("toggle_thermal_mode")
	await _step_frames(2)
	var air_pins := boss.get_chest_pins()
	var p0 := air_pins[0]
	_assert(boss.chest_open and not p0.on_floor and not p0.is_defeated, "Pin 0 must start airborne in 0.0g chest bay")
	Input.action_press(&"iron_ball")
	await _step_frames(1)
	player.current_state = EevoPlayer.MoveState.IRON_JET
	player.global_position = Vector3(p0.global_position.x, p0.global_position.y, 0.0)
	player.velocity = Vector3(12.0, 0.0, 0.0)
	scene.call("_tick_player_reflected_pin_hits")
	Input.action_release(&"iron_ball")
	_assert(p0.is_defeated and boss.pins_broken == 1, "Airborne fast B+RB iron jet must smash chest pin in 0.0g (pins_broken=%d)" % boss.pins_broken)
	await create_timer(0.12, true, false, true).timeout
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale must equal 1.0 at test end (got %.2f)" % Engine.time_scale)

	if _failures.is_empty():
		print("BOSS_COLOSSUS_SMOKE_OK")
		quit(0)
	else:
		print("BOSS_COLOSSUS_SMOKE_FAIL: %d errors" % _failures.size())
		quit(1)
