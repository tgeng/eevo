extends SceneTree

## #1 Boss「铆钉滚筒兽」（赤铜试航弹射厅）Headless 冒烟测试
## 覆盖 exp-22 v2 + Critic R2 全部核心数值与边界校验！
## 运行方式：
## /opt/homebrew/bin/godot --headless --path /Users/tgeng/dev/eevo/game --script res://tests/smoke_test_boss_beetle.gd

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("BOSS SMOKE FAIL: " + msg)


func _init() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	# 0. 检查 F5 入口注册
	var switcher := root.get_node_or_null("SceneSwitcher")
	_assert(switcher != null and switcher.SCENE_MAP.get(KEY_F5, "") == "res://scenes/proto_boss_beetle.tscn", "SceneSwitcher F5 must point to proto_boss_beetle.tscn")

	var packed := load("res://scenes/proto_boss_beetle.tscn") as PackedScene
	_assert(packed != null, "proto_boss_beetle.tscn failed to load")
	if packed == null:
		quit(1)
		return

	var scene := packed.instantiate()
	root.add_child(scene)

	for _i in range(4):
		await physics_frame

	var player := scene.get_node_or_null("EevoPlayer") as EevoPlayer
	var boss := scene.get_node_or_null("BossRollerBeetle") as BossRollerBeetle
	var audio := scene.get_node_or_null("AudioChime") as AudioChime
	var orange_l := scene.get_node_or_null("Geometry/OrangeGround_L") as WallSurface
	var orange_r := scene.get_node_or_null("Geometry/OrangeGround_R") as WallSurface
	var corner_a := scene.get_node_or_null("Geometry/OrangeCorner_A") as WallSurface
	var corner_b := scene.get_node_or_null("Geometry/OrangeCorner_B") as WallSurface
	var shutter_l := scene.get_node_or_null("Geometry/ClampShutter_L") as WallSurface
	var shutter_r := scene.get_node_or_null("Geometry/ClampShutter_R") as WallSurface
	var right_gate := scene.get_node_or_null("Geometry/RightExitGate") as StaticBody3D
	var plow_ramp := scene.get_node_or_null("Geometry/PlowRampBody") as StaticBody3D
	var escape_trig := scene.get_node_or_null("Triggers/EscapeTrigger") as Area3D
	var save_bell := scene.get_node_or_null("Interactables/SaveBell") as SaveBell

	_assert(player != null and boss != null and audio != null, "Core player/boss/audio missing")
	var boss_node: Node = boss
	_assert(not (boss_node is TestEnemy), "BossRollerBeetle must NOT extend TestEnemy")
	_assert(orange_l != null and orange_r != null, "OrangeGround_L/R missing")
	_assert(corner_a != null and corner_b != null, "OrangeCorner_A/B missing")
	_assert(shutter_l != null and shutter_r != null, "ClampShutter_L/R missing")
	_assert(right_gate != null and plow_ramp != null, "RightExitGate / PlowRampBody missing")
	_assert(escape_trig != null and save_bell != null, "EscapeTrigger / SaveBell missing")

	# 1. 纯正弹珠试航碗：严禁出现多余机关
	_assert(get_nodes_in_group(&"grapple_anchors").is_empty(), "No GrappleAnchor allowed in Boss #1 hall")
	_assert(get_nodes_in_group(&"chime_platforms").is_empty(), "No ChimePlatform allowed in Boss #1 hall")
	_assert(get_nodes_in_group(&"hazard_bounce_walls").is_empty(), "No HAZARD_BOUNCE allowed in Boss #1 hall")
	_assert(get_nodes_in_group(&"energy_orbs").size() == 1, "Expected exactly 1 EnergyOrb in Boss #1 hall")
	for n in get_nodes_in_group(&"magnetic_surfaces"):
		if n is WallSurface:
			_assert((n as WallSurface).surface_kind != WallSurface.SurfaceKind.MAGNETIC, "No MagnetRail allowed in Boss #1 hall")

	# 2. 场地尺寸、R2 斜橙墙高度 & ClampShutter 0.22m 间隙 / 收拢 max_y < 0 / 防夹
	_assert(is_equal_approx(orange_l.bounce_speed_min, 22.5) and is_equal_approx(orange_l.bounce_speed_max, 27.0), "OrangeGround_L bounce speed must be 22.5..27.0")
	_assert(is_equal_approx(corner_a.position.y, 4.70) and is_equal_approx(corner_b.position.y, 4.70), "Critic R2: OrangeCorner_A/B center y must be 4.70")
	var corner_low_y: float = corner_a.position.y - (1.5 * sin(absf(corner_a.rotation.z)) + 0.35 * cos(absf(corner_a.rotation.z)))
	_assert(absf(corner_low_y - 3.35) < 0.05, "Critic R2: OrangeCorner_A low corner must be ~3.35m (got %.3f)" % corner_low_y)

	var sh_l_col := shutter_l.get_node_or_null("CollisionShape3D") as CollisionShape3D
	_assert(sh_l_col != null and sh_l_col.disabled, "ClampShutter_L must start retracted & disabled")
	var retracted_max_y: float = shutter_l.position.y + 1.35 * cos(absf(shutter_l.rotation.z)) + 0.14 * sin(absf(shutter_l.rotation.z))
	_assert(retracted_max_y < 0.0, "Retracted ClampShutter_L max_y must be < 0.0 (got %.3f)" % retracted_max_y)

	var n_ol := Vector2(cos(orange_l.rotation.z), sin(orange_l.rotation.z))
	var ol_front_d: float = n_ol.dot(Vector2(-10.2, 0.0))
	var sh_active_center := Vector2(-10.442, 1.524)
	var gap_m: float = (n_ol.dot(sh_active_center) - 0.14) - ol_front_d
	_assert(absf(gap_m - 0.22) < 0.015, "ClampShutter_L gap to OrangeGround_L must be ~0.22m (got %.4f)" % gap_m)

	# 测试防夹：把玩家放进左闸缝隙，升闸后应被轻推回厅内
	player.global_position = Vector3(-10.35, 0.65, 0.0)
	scene.call("set_shutters_active", true, 2.2)
	_assert(player.global_position.x > -9.90, "Anti-pinch must nudge player inward out of left shutter gap")
	scene.call("set_shutters_active", false, 0.0)

	# 3. 音频 "steam" 低通白噪与 Boss 6 个程序化音效冒烟调用无报错
	audio.play_beetle_steam_chug()
	audio.play_beetle_bell_ring()
	audio.play_brass_band_snap()
	audio.play_porcelain_shatter()
	audio.play_beetle_ear_slam()
	audio.play_beetle_pass_sigh()
	var saw_steam_voice: bool = false
	for v in audio._voices:
		if String(v.get("mode", "")) == "steam":
			saw_steam_voice = true
			break
	_assert(saw_steam_voice, "AudioChime must queue real 'steam' filtered white noise voice")

	# 4. RightExitGate 战前封锁校验 & EscapeTrigger R2 防误触 (-11.5 不触, -12.5 正确重置!)
	var gate_col := right_gate.get_node_or_null("CollisionShape3D") as CollisionShape3D
	_assert(gate_col != null and not gate_col.disabled, "RightExitGate must block exit before Boss defeat")
	var esc_col := escape_trig.get_node_or_null("CollisionShape3D") as CollisionShape3D
	var esc_box := esc_col.shape as BoxShape3D
	var esc_right_edge: float = escape_trig.position.x + esc_box.size.x * 0.5
	_assert(absf(esc_right_edge - (-11.80)) < 0.05, "Critic R2: EscapeTrigger right edge must be -11.80 (got %.3f)" % esc_right_edge)

	# 唤醒 Boss 并打一点血，测试 x=-11.5 不误触脱战，x=-12.5 正确脱战回满 44/44
	boss.wake_up(true)
	boss.hp = 30
	player.global_position = Vector3(-11.5, 3.6, 0.0)
	player.velocity = Vector3.ZERO
	for _i in range(4):
		await physics_frame
	_assert(boss.hp == 30 and boss.state != BossRollerBeetle.BossState.DORMANT, "Critic R2: x=-11.5 must NOT falsely trigger EscapeTrigger reset")

	player.global_position = Vector3(-12.5, 3.6, 0.0)
	for _i in range(4):
		await physics_frame
	_assert(boss.hp == 44 and boss.state == BossRollerBeetle.BossState.DORMANT, "Critic R2: x=-12.5 must trigger EscapeTrigger reset to 44/44 HP")

	# 5. X/J 打完整铜箍壳 = 0 伤 + 提示“太硬” + 允许下劈 pogo 借位
	var feedback_log: Array[String] = []
	boss.boss_feedback.connect(func(msg: String, _c: Color) -> void: feedback_log.append(msg))
	boss.wake_up(true)
	boss.global_position = Vector3(0.0, 0.0, 0.0)
	player.global_position = Vector3(0.0, 2.5, 0.0)
	player.velocity = Vector3(0.0, -2.0, 0.0)
	var whip_ok: bool = boss.take_damage(1, Vector3.DOWN, false, true, &"whip")
	_assert(not whip_ok and boss.hp == 44 and boss.lid_hp == 2, "X/J whip vs intact lid must deal 0 dmg and leave armor at 2")
	_assert(feedback_log.any(func(s: String) -> bool: return s.contains("太硬")), "X/J vs intact lid must emit '太硬' feedback")

	# 验证玩家实际空中下劈完整壳仍可 pogo 弹起！（先走 1 帧空中物理刷新 is_on_floor() == false）
	player.global_position = Vector3(0.0, 2.95, 0.0)
	player.velocity = Vector3(0.0, -2.0, 0.0)
	await physics_frame
	boss.global_position = Vector3(0.0, 0.0, 0.0)
	player.global_position = Vector3(0.0, 2.45, 0.0)
	player.velocity = Vector3(0.0, -2.0, 0.0)
	player._attack_cooldown = 0.0
	Input.action_press(&"move_down")
	player._perform_whip_attack(Vector2(0.0, -1.0))
	Input.action_release(&"move_down")
	_assert(player.velocity.y >= EevoPlayer.ATTACK_POGO_SPEED - 0.1 and boss.hp == 44, "Downward X/J on intact lid must still pogo player while dealing 0 dmg")

	# 6. 橙墙弹射破甲 (2->1->0) 与 LB 超速橙弹 (2->0 + 4核伤 + +0.6s)
	var bounce1: bool = boss.take_damage(2, Vector3(1.0, -0.5, 0.0), true, true, &"orange_bounce")
	_assert(bounce1 and boss.lid_hp == 1 and boss.state != BossRollerBeetle.BossState.FLIPPED, "Normal orange_bounce should reduce lid 2->1")
	var bounce2: bool = boss.take_damage(2, Vector3(1.0, -0.5, 0.0), true, true, &"orange_bounce")
	_assert(bounce2 and boss.lid_hp == 0 and boss.state == BossRollerBeetle.BossState.FLIPPED and boss.hp == 42, "Second orange_bounce should break lid, flip boss, and deal 2 core dmg (44->42)")

	# 7. Critic R2：翻肚皮最多吃 1 次 B/F 重砸 (6伤+1爆槽，vy=11.5且不覆写vx)，0.45s 尾窗只允许 X/J 补刀！
	player.overcharge_energy = 0.0
	player.velocity = Vector3(7.35, -14.0, 0.0)
	var pre_vx: float = player.velocity.x
	var slam1: bool = boss.take_damage(2, Vector3(7.35, -14.0, 0.0), true, true, &"iron_ball")
	_assert(slam1 and boss.hp == 36 and boss.state == BossRollerBeetle.BossState.FLIP_TAIL_WINDOW, "First belly B/F slam must deal 6 dmg (42->36) and enter 0.45s FLIP_TAIL_WINDOW")
	player._on_heavy_enemy_impact(boss)
	_assert(is_equal_approx(player.velocity.y, 11.5), "Critic R2: Belly slam must set player vy=11.5 (got %.2f)" % player.velocity.y)
	_assert(is_equal_approx(player.velocity.x, pre_vx), "Critic R2: Belly slam must NOT overwrite player vx (got %.2f vs %.2f)" % [player.velocity.x, pre_vx])
	_assert(is_equal_approx(player.overcharge_energy, 100.0), "Belly slam must grant +1 overcharge")

	var slam2: bool = boss.take_damage(2, Vector3.DOWN, true, true, &"iron_ball")
	_assert(not slam2 and boss.hp == 36, "Critic R2: Second B/F slam in same flip must be rejected (0 dmg)")

	var tail_whip: bool = boss.take_damage(1, Vector3.RIGHT, false, true, &"whip")
	_assert(tail_whip and boss.hp == 35, "X/J finisher during 0.45s tail window must deal 1 dmg (36->35)")

	# LT 大招 apply_stun 不得覆盖翻肚皮计时
	var flip_left_before: float = boss._state_timer
	boss.apply_stun(2.5, Vector3.RIGHT)
	_assert(boss.state == BossRollerBeetle.BossState.FLIP_TAIL_WINDOW and is_equal_approx(boss._state_timer, flip_left_before), "LT ultimate apply_stun must NOT overwrite flipped/tail timer")

	# 8. Boss 级普通弹反震慑较短 (0.75s)
	boss.force_retry_reset()
	boss.wake_up(true)
	boss.on_parried(Vector3(-3.0, 0.9, 0.0))
	_assert(boss.state == BossRollerBeetle.BossState.STUN_BRIEF and absf(boss._state_timer - 0.75) < 0.05, "Generic parry on Boss must give short 0.75s stun (D-14)")

	# 9. ★ 高光 1：on_parried 叮铃冲刺 → 失控滑撞震开 P2 锁底铁闸 + 翻肚皮 + 3 核伤
	boss.force_retry_reset()
	boss.wake_up(true)
	boss.phase = 2
	boss.hp = 22
	boss.global_position = Vector3(-3.0, 0.0, 0.0)
	scene.call("set_shutters_active", true, 3.0)
	boss._enter_state(BossRollerBeetle.BossState.DASH_CHARGE, 0.9)
	boss.is_parryable = true
	boss.on_parried(Vector3(-1.0, 0.9, 0.0))
	_assert(boss.state == BossRollerBeetle.BossState.DASH_SLIDE_CRASH, "Parrying DASH_CHARGE must enter DASH_SLIDE_CRASH")
	for _f in range(30):
		await physics_frame
		if boss.state == BossRollerBeetle.BossState.FLIPPED:
			break
	_assert(boss.state == BossRollerBeetle.BossState.FLIPPED and boss.hp == 19, "Slide crash must flip boss and deal 3 crash core dmg (22->19)")
	_assert(not scene.shutters_l_active and not boss.shutters_active_l, "P2 slide crash into raised ClampShutter_L must slam shutter open!")

	# 10. D-87 贴地金波 can_parry == false & can_swallow == false：无视轻 LB 与重 B+LB 弹反，均扣 1 HP！
	# 先等待步骤 9 撞墙顿帧自然结束（避免残留 0.08 顿帧干扰断言）
	await create_timer(0.12, true, false, true).timeout
	Engine.time_scale = 1.0
	var wave := BossGroundWave.new()
	scene.add_child(wave)
	wave.setup_wave(-1.0, 8.5, boss, -10.2, 10.2)
	_assert(not wave.can_parry and not wave.can_swallow, "BossGroundWave must have can_parry == false and can_swallow == false (D-87)")
	player.normal_energy = 20.0
	player.overcharge_energy = 0.0
	player.hp = EevoPlayer.MAX_HP
	player._invuln_timer = 0.0
	player._parry_window_timer = 0.25
	player._parry_tier = &"light"
	var wave_light_res: String = player.receive_projectile(wave)
	_assert(wave_light_res == "hit" and player.hp == EevoPlayer.MAX_HP - 1, "D-87: Ground wave must bypass LIGHT parry and deal 1 HP hit")
	_assert(not player.has_swallowed_projectile and not is_equal_approx(Engine.time_scale, 0.0), "D-87: Ground wave must NOT trigger swallow time-freeze (0.0)")
	_assert(is_equal_approx(player.normal_energy, 20.0) and is_equal_approx(player.overcharge_energy, 0.0), "D-87: Ground wave must NOT refill blue or grant overcharge")
	player.hp = EevoPlayer.MAX_HP
	player._invuln_timer = 0.0
	player._parry_window_timer = 0.25
	player._parry_tier = &"heavy"
	var wave_heavy_res: String = player.receive_projectile(wave)
	_assert(wave_heavy_res == "hit" and player.hp == EevoPlayer.MAX_HP - 1, "D-87: Ground wave must bypass HEAVY parry and deal 1 HP hit")
	_assert(not player.has_swallowed_projectile and not is_equal_approx(Engine.time_scale, 0.0), "D-87: Heavy parry vs ground wave must NOT trigger swallow time-freeze (0.0)")
	_assert(is_equal_approx(player.normal_energy, 20.0) and is_equal_approx(player.overcharge_energy, 0.0), "D-87: Heavy parry vs ground wave must NOT refill blue or grant overcharge")
	wave.queue_free()
	player.hp = EevoPlayer.MAX_HP
	player._invuln_timer = 0.0
	await create_timer(0.12, true, false, true).timeout
	Engine.time_scale = 1.0

	# 11. ★ 高光 2（D-87）：火星铆钉弹 can_swallow == true → 重钟 B+LB 仅震碎不吞弹，轻 LB 吞弹 + 反吐 1 击必碎铜箍瓷盖
	boss.force_retry_reset()
	boss.wake_up(true)
	player.normal_energy = 20.0
	player.overcharge_energy = 0.0
	player.hp = EevoPlayer.MAX_HP
	player._invuln_timer = 0.0
	player._parry_window_timer = 0.25
	player._parry_tier = &"heavy"
	var rivet := EnemyProjectile.new()
	rivet.can_swallow = true
	rivet.velocity = Vector3(-6.4, 0.0, 0.0)
	var rivet_heavy_res: String = player.receive_projectile(rivet)
	_assert(rivet_heavy_res == "blocked" and not player.has_swallowed_projectile and is_equal_approx(Engine.time_scale, 1.0), "D-87: Heavy parry (B+LB) must NOT capture swallowable rivet spark")
	_assert(player.hp == EevoPlayer.MAX_HP and is_equal_approx(player.normal_energy, 20.0) and is_equal_approx(player.overcharge_energy, 0.0), "D-87: Heavy parry vs rivet must take 0 HP dmg and grant NO refill/overcharge")
	player._parry_window_timer = 0.25
	player._parry_tier = &"light"
	var rivet_res: String = player.receive_projectile(rivet)
	rivet.free()
	_assert(rivet_res == "parried" and player.has_swallowed_projectile and is_equal_approx(Engine.time_scale, 0.0), "Rivet spark (can_swallow=true) with LIGHT parry must trigger D-60 swallow true time-freeze (0.0)")
	player._clear_swallow_state()
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Clearing swallow state must restore time_scale=1.0")
	var spit_hit: bool = boss.take_damage(2, Vector3.RIGHT, true, true, &"swallow_shot")
	_assert(spit_hit and boss.lid_hp == 0 and boss.state == BossRollerBeetle.BossState.FLIPPED and boss.hp == 41, "swallow_shot must 1-hit break intact brass-banded lid (2->0), flip boss, and deal 3 core dmg (44->41)")

	# 12. P1 -> P2 硬锁 22+22 转阶段
	boss.force_retry_reset()
	boss.wake_up(true)
	boss.hp = 24
	boss.lid_hp = 0
	boss._enter_state(BossRollerBeetle.BossState.FLIPPED, 2.5)
	boss.take_damage(2, Vector3.DOWN, true, true, &"iron_ball") # 本应 24 - 6 = 18，必须硬锁在 22!
	_assert(boss.hp == 22 and boss.phase == 2 and boss.state == BossRollerBeetle.BossState.PHASE_TRANSITION, "P1->P2 transition must HARD LOCK hp at 22 (22+22 split)")

	# 13. 击败 → permanently_defeated + 铁铲展开成坡 + 右闸门降下 + SaveBell/EscapeTrigger 不复活！
	boss.phase = 2
	boss.hp = 3
	boss._enter_state(BossRollerBeetle.BossState.FLIPPED, 2.5)
	boss.take_damage(2, Vector3.DOWN, true, true, &"iron_ball") # 3 - 6 -> 0 击败！
	_assert(boss.is_defeated and boss.permanently_defeated and boss.hp == 0, "Defeating boss must set is_defeated & permanently_defeated")
	# 模拟谢幕完成展开斜坡
	boss._state_timer = 0.01
	for _f in range(5):
		await physics_frame
	_assert(scene.right_gate_open and gate_col.disabled, "RightExitGate must open & disable collider after defeat")
	_assert(plow_ramp.visible and not (plow_ramp.get_node("CollisionShape3D") as CollisionShape3D).disabled, "PlowRampBody must become visible & enabled after defeat")

	# 敲存档钟 & 进 EscapeTrigger 绝不复活！
	save_bell.trigger_save()
	player.global_position = Vector3(-16.0, 3.6, 0.0)
	for _f in range(4):
		await physics_frame
	_assert(boss.permanently_defeated and boss.is_defeated and boss.hp == 0 and scene.right_gate_open, "SaveBell and EscapeTrigger must NEVER resurrect permanently_defeated Boss")

	# 14. 按 R 完全重打 (full_retry_reset) 恢复 44/44、关右闸、收斜坡
	scene.call("full_retry_reset")
	await physics_frame
	_assert(not boss.permanently_defeated and not boss.is_defeated and boss.hp == 44 and boss.phase == 1, "R retry must cleanly restore Boss to 44/44 P1")
	_assert(not scene.right_gate_open and not gate_col.disabled, "R retry must close RightExitGate")
	_assert(not plow_ramp.visible and (plow_ramp.get_node("CollisionShape3D") as CollisionShape3D).disabled, "R retry must hide & disable PlowRampBody")

	Engine.time_scale = 1.0
	await create_timer(0.15, true, false, true).timeout
	if is_instance_valid(scene):
		scene.queue_free()
	await process_frame

	if _failures.is_empty():
		print("BOSS BEETLE SMOKE PASS: all checks succeeded!")
		quit(0)
	else:
		print("BOSS BEETLE SMOKE FAILED (%d issues):" % _failures.size())
		for f in _failures:
			print(" - " + f)
		quit(1)
