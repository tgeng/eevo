extends SceneTree

## 10 / A6「电线虫 Boss · 超导检修缆蜈」Headless 冒烟测试
## 断言清单：
## 1. 场景加载、30×24m SOLID(0) 边界、2 根黄铜锚柱、单虫 96 HP (48+48)、P1 0.2g 增压
## 2. 哑黑方块护套全程 0 接触伤；焊钳车头与尾插正常伤人
## 3. 吃 ◆ 电容芯体节增长 (7 -> 8+)，封顶 15
## 4. X/J 劈裂琥珀扣 (2 HP)、踩哑黑背 pogo (1 HP + 弹起)、击毁 ◆ 芯
## 5. D-60 吞尾插电丸 (can_swallow=true) -> 狙击琥珀扣 4~5 HP
## 6. LT 过载短路引爆全场 ◆ 芯 + 8~10 HP + 1.8s 震晕
## 7. B+LB 迎头弹反进入 >=0.85s 真时停 (time_scale==0.0) 且 ±120° 夹角限制生效
## 8. 自咬琥珀扣连爆 3~5 节、12~16 HP、+爆槽、物理缩短虫身
## 9. 偏头撞墙保底 5~6 HP + 震晕
## 10. P2 硬锁 48 HP 切 0.0g 单虫增压、双琥珀扣齐亮、临时 7s 电桩 <= 3、0.6s 预警且距主角 >= 3.5m
## 11. 擦撞铜锚柱打滑、温和盘缆胜利 & R 重置恢复 time_scale == 1.0

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("CABLEWORM SMOKE FAIL: " + msg)


func _init() -> void:
	call_deferred("_run_checks")


func _step_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _run_checks() -> void:
	var packed := load("res://scenes/proto_boss_cableworm.tscn") as PackedScene
	_assert(packed != null, "proto_boss_cableworm.tscn failed to load")
	if packed == null:
		quit(1)
		return

	var scene := packed.instantiate()
	root.add_child(scene)
	await _step_frames(4)

	var player := scene.get_node_or_null("EevoPlayer") as EevoPlayer
	var boss := scene.get_node_or_null("BossCableworm") as BossCableworm
	var escape_zone := scene.get_node_or_null("ArenaParts/EscapeZone") as Area3D
	_assert(player != null and boss != null and escape_zone != null, "Core nodes missing")
	_assert(not ((boss as Node) is TestEnemy), "BossCableworm must NOT extend TestEnemy")
	_assert(boss.max_hp == 96 and boss.hp == 96 and BossCableworm.PHASE_2_THRESHOLD == 48, "BossCableworm must be 96 HP (48+48)")
	_assert(boss.attack_weight == &"light", "Non-lunge state must have attack_weight=='light' to avoid false [B+LB] guard-break")
	_assert(get_nodes_in_group(&"bosses").size() == 1, "Must be exactly 1 single worm boss")
	_assert(get_nodes_in_group(&"brass_anchor_pillars").size() == 2, "Must have 2 brass anchor pillars")
	_assert(get_nodes_in_group(&"grapple_anchors").size() == 2, "Must have 2 RT grapple anchors")
	_assert(escape_zone.position.y >= 12.0, "D-77 escape zone must be high alcove")
	_assert(absf(player.gravity_strength - 6.8) <= 0.1 and not player.in_vacuum, "P1 must be 0.2g pressurized")
	_assert(boss.seg_count == 7, "Boss must start with 7 segments")

	for wall_name in ["Floor", "Ceiling", "LeftWall", "RightWall"]:
		var w := scene.get_node_or_null("Arena/" + wall_name) as WallSurface
		_assert(w != null and w.surface_kind == WallSurface.SurfaceKind.SOLID, "Arena/%s must be SOLID(0)" % wall_name)

	# 2. 哑黑护套全程 0 接触伤害
	boss.set_physics_process(false)
	var body_seg_pos: Vector3 = boss.get_segment_world_pos(1)
	_assert(not boss.is_segment_fuse(1), "Segment 1 must be matte-black conduit")
	player.hp = 5
	player._invuln_timer = 0.0
	player.global_position = body_seg_pos
	player.velocity = Vector3.ZERO
	await _step_frames(6)
	_assert(player.hp == 5, "Matte-black conduit segment MUST deal ZERO contact damage (hp=%d)" % player.hp)

	# 尾插接触伤害正常
	boss.set_physics_process(true)
	boss.stun_timer = 0.0
	boss.state = BossCableworm.WormState.COIL_ARC
	boss._tail_dmg_cd = 0.0
	player.hp = 5
	player._invuln_timer = 0.0
	player.current_state = EevoPlayer.MoveState.NORMAL
	player.global_position = boss.get_tail_world_pos()
	await _step_frames(2)
	_assert(player.hp < 5, "Live power-plug tail MUST deal contact damage")

	# 3. 吃 ◆ 电容芯体节增长 (7 -> 8)
	scene.call("reset_fight")
	await _step_frames(2)
	var test_core := scene.call("spawn_core_for_test", Vector2(boss.global_position.x, boss.global_position.y)) as Node3D
	boss.grow_segment(test_core.global_position)
	_assert(boss.seg_count == 8, "Eating ◆ core must grow segments from 7 to 8 (got %d)" % boss.seg_count)
	test_core.queue_free()

	# 4. X/J 劈裂琥珀扣 (2 HP)、踩哑黑背 pogo (1 HP + 弹起)、击毁 ◆ 芯
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	var hp_before: int = boss.hp
	var black_ok: bool = boss.handle_segment_hit(1, 1, Vector3.DOWN, false, false, &"whip")
	_assert(black_ok and boss.hp == hp_before - 1, "X/J whip on matte-black shell must deal 1 HP (before=%d after=%d)" % [hp_before, boss.hp])
	boss._seg_whip_cd = 0.0
	var fuse_idx: int = 2
	_assert(boss.is_segment_fuse(fuse_idx), "Segment 2 must be amber fuse joint")
	var fuse_ok: bool = boss.handle_segment_hit(fuse_idx, 1, Vector3.RIGHT, false, false, &"whip")
	_assert(fuse_ok and boss.is_segment_cracked(fuse_idx) and boss.hp == hp_before - 3, "X/J whip on amber fuse must crack it and deal 2 HP")
	# 测试空中下劈哑黑护套 pogo
	boss._seg_whip_cd = 0.0
	var seg1_p: Vector3 = boss.get_segment_world_pos(1)
	player.global_position = seg1_p + Vector3(0.0, 1.0, 0.0)
	player.velocity = Vector3(0.0, -4.0, 0.0)
	player._attack_cooldown = 0.0
	Input.action_press(&"move_down")
	Input.action_press(&"attack")
	await _step_frames(2)
	Input.action_release(&"attack")
	Input.action_release(&"move_down")
	_assert(player.velocity.y >= 10.0, "X/J down-slash on matte-black shell must pogo upward (vy=%.2f)" % player.velocity.y)
	# 测试同一挥鞭先刮黑壳再扫到亮扣 -> 补差价升级成劈裂琥珀扣 (共 2 HP)
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	var hp_upg0: int = boss.hp
	boss.handle_segment_hit(1, 1, Vector3.RIGHT, false, false, &"whip")
	boss.handle_segment_hit(2, 1, Vector3.RIGHT, false, false, &"whip")
	_assert(boss.is_segment_cracked(2) and boss.hp == hp_upg0 - 2, "Whip shell->fuse same-swing upgrade must crack fuse for total 2 HP (got %d)" % (hp_upg0 - boss.hp))

	# 测试 B+RB 撞未裂琥珀扣 (3 HP + 裂扣) -> 再撞裂扣 (6 HP + +1 爆槽)
	var hp_jet0: int = boss.hp
	var seg2_p: Vector3 = boss.get_segment_world_pos(2)
	boss._seg_whip_cd = 0.0
	boss._segments[2]["cracked"] = false
	player.overcharge_energy = 0.0
	player.current_state = EevoPlayer.MoveState.IRON_JET
	player.global_position = seg2_p
	boss.call("_check_player_jet_slam_on_fuses")
	_assert(boss.is_segment_cracked(2) and boss.hp == hp_jet0 - 3, "B+RB on uncracked fuse must crack it and deal 3 HP (got %d)" % (hp_jet0 - boss.hp))
	boss._seg_whip_cd = 0.0
	boss.call("_check_player_jet_slam_on_fuses")
	_assert(not boss.is_segment_cracked(2) and boss.hp == hp_jet0 - 9 and player.overcharge_energy >= 100.0, "B+RB on cracked fuse must shatter for 6 HP + 1 overcharge")
	player.current_state = EevoPlayer.MoveState.NORMAL

	# 测试抢断正在追击的 ◆ 电容芯 -> 触发扑空发愣
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	var intercept_core := scene.call("spawn_core_for_test", Vector2(boss.global_position.x + 2.5, boss.global_position.y)) as Node3D
	boss.state = BossCableworm.WormState.HUNT_CORE
	boss._hunted_core_ref = intercept_core
	intercept_core.call("take_damage", 1, Vector3.RIGHT, false, false, &"whip")
	_assert(boss.core_intercept_count == 1 and boss.stun_timer > 0.3, "Destroying hunted ◆ core near boss must trigger intercept stagger")

	# 测试 X/J 击毁 ◆ 电容芯
	var core_to_slash := scene.call("spawn_core_for_test", Vector2(player.global_position.x + 1.1, player.global_position.y)) as Node3D
	var core_destroyed_before: int = int(scene.get("cores_destroyed_by_player"))
	core_to_slash.call("take_damage", 1, Vector3.RIGHT, false, false, &"whip")
	_assert(int(scene.get("cores_destroyed_by_player")) == core_destroyed_before + 1, "X/J must destroy ◆ capacitor core")

	# 5. D-60 吞尾插电丸 (can_parry=true, can_swallow=true) + 狙击琥珀扣 4~5 HP
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	boss.call("_fire_tail_electric_pellet")
	var pellets := get_nodes_in_group(&"enemy_projectiles")
	_assert(not pellets.is_empty(), "Tail plug must fire electric pellet")
	if not pellets.is_empty():
		var pel := pellets[0] as EnemyProjectile
		_assert(pel != null and pel.can_parry and pel.can_swallow, "D-87: Tail electric pellet must have can_parry=true and can_swallow=true")
	# 狙击未裂琥珀扣 -> 4 HP，已裂琥珀扣 -> 5 HP
	var hp_swallow_0: int = boss.hp
	var d_uncracked: int = boss.hit_fuse_by_swallow_shot(2)
	_assert(d_uncracked == 4 and boss.hp == hp_swallow_0 - 4, "D-60 shot on uncracked fuse must deal 4 HP (got %d)" % d_uncracked)
	var d_cracked: int = boss.hit_fuse_by_swallow_shot(2)
	_assert(d_cracked == 5 and boss.hp == hp_swallow_0 - 9, "D-60 shot on cracked fuse must deal 5 HP (got %d)" % d_cracked)

	# 6. LT 过载短路环（引爆全场 ◆ 芯，8~10 HP + 1.8s 震晕）
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	_assert(int(scene.call("get_live_core_count")) >= 2, "Must have live ◆ cores before LT test")
	var hp_before_lt: int = boss.hp
	player.normal_energy = 100.0
	player.overcharge_energy = 100.0
	scene.set("_prev_overcharge", 100.0)
	scene.set("_prev_normal_energy", 100.0)
	# 模拟真实 LT 输入（Boss 远离玩家 > 6.2m 也能全场引爆！）
	player.global_position = Vector3(-12.0, 0.85, 0.0)
	boss.global_position = Vector3(8.0, 12.0, 0.0)
	Input.action_press(&"ultimate")
	await _step_frames(3)
	Input.action_release(&"ultimate")
	var lt_dmg: int = int(scene.get("last_overload_damage"))
	_assert(int(scene.get("overload_triggers")) == 1, "Real LT input must trigger overload short-circuit exactly once")
	_assert(int(scene.call("get_live_core_count")) == 0, "LT overload must detonate ALL live ◆ cores")
	_assert(lt_dmg >= 8 and lt_dmg <= 10 and boss.hp == hp_before_lt - lt_dmg, "LT overload must deal 8-10 HP (got %d)" % lt_dmg)
	_assert(absf(boss.stun_timer - 1.8) <= 0.15, "LT overload must stun worm for 1.8s (got %.2fs)" % boss.stun_timer)

	# 7. B+LB 偏头真时停 (>=0.85s time_scale==0.0) + ±120° 夹角限制（通过真实 EevoPlayer B+LB 触发！）
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	boss.grow_segment(Vector3.ZERO) # 8 节
	boss.grow_segment(Vector3.ZERO) # 9 节，确保自咬可大幅缩短
	boss.begin_lunge_for_test(Vector2.LEFT)
	_assert(boss.is_parryable and boss.attack_weight == &"heavy", "Lunging welder head must be heavy parryable")
	player.normal_energy = 100.0
	player.global_position = boss.global_position + Vector3(-1.4, 0.0, 0.0)
	player.velocity = Vector3.ZERO
	player._parry_cooldown_timer = 0.0
	player._parry_whiff_recovery_timer = 0.0
	Input.action_press(&"iron_ball")
	Input.action_press(&"bell_tuck")
	await _step_frames(2)
	_assert(boss.redirect_freeze_active, "Real EevoPlayer B+LB must enter redirect_freeze_active")
	_assert(Engine.time_scale == 0.0, "B+LB redirect freeze must set Engine.time_scale == 0.0")
	_assert(boss.redirect_time_left >= 0.85 and boss.redirect_time_left <= 1.01, "Redirect time-stop must be 0.85-1.0s (got %.2fs)" % boss.redirect_time_left)
	# 试图推 180° 反向（LEFT，与 base=RIGHT 相反）必须被钳制在 <= 120°！
	boss.set_redirect_manual_aim(Vector2(-1.0, 0.05))
	_assert(boss.last_redirect_clamped_deg <= 120.5 and boss.last_redirect_clamped_deg >= 119.0, "Redirect aim must clamp strictly to +-120 deg (got %.1f deg)" % boss.last_redirect_clamped_deg)

	# 8. 自咬琥珀扣连爆 3~5 节、12~16 HP、+爆槽、物理缩短虫身！
	var segs_before_bite: int = boss.seg_count
	var hp_before_bite: int = boss.hp
	player.overcharge_energy = 0.0
	var target_fuse_p: Vector3 = boss.get_segment_world_pos(2)
	var dir_to_fuse := Vector2(target_fuse_p.x - boss.global_position.x, target_fuse_p.y - boss.global_position.y).normalized()
	boss.set_physics_process(true)
	boss.confirm_redirect_launch(dir_to_fuse)
	Input.action_release(&"bell_tuck")
	Input.action_release(&"iron_ball")
	_assert(Engine.time_scale == 1.0, "Launching redirect must immediately restore Engine.time_scale == 1.0")
	await process_frame
	for _i in range(60):
		await physics_frame
		if boss.self_bite_count >= 1:
			break
	_assert(boss.self_bite_count >= 1, "Redirected head aimed at amber fuse must trigger self-bite")
	_assert(boss.last_self_bite_damage >= 12 and boss.last_self_bite_damage <= 16, "Self-bite must deal 12-16 HP (got %d)" % boss.last_self_bite_damage)
	_assert(boss.hp == hp_before_bite - boss.last_self_bite_damage, "HP drop must match self-bite damage")
	_assert(boss.seg_count < segs_before_bite, "Self-bite must physically shorten worm (%d -> %d)" % [segs_before_bite, boss.seg_count])
	_assert(player.overcharge_energy >= 100.0, "Self-bite must grant overcharge")

	# 9. 偏头撞墙保底 5~6 HP + 震晕
	scene.call("reset_fight")
	boss.set_physics_process(true)
	await _step_frames(2)
	boss.global_position = Vector3(-11.5, 12.0, 0.0)
	boss._update_segment_positions_from_trail()
	boss.begin_lunge_for_test(Vector2.RIGHT)
	var hp_before_wall: int = boss.hp
	boss.on_heavy_parried(boss.global_position + Vector3(1.0, 0.0, 0.0), Vector3.LEFT)
	boss.confirm_redirect_launch(Vector2.LEFT)
	for _i in range(40):
		await physics_frame
		if boss.wall_fallback_count >= 1:
			break
	_assert(boss.wall_fallback_count >= 1, "Wall miss must trigger fallback slam")
	_assert(boss.last_wall_fallback_damage >= 5 and boss.last_wall_fallback_damage <= 6, "Wall miss fallback must deal 5-6 HP (got %d)" % boss.last_wall_fallback_damage)
	_assert(boss.hp == hp_before_wall - boss.last_wall_fallback_damage, "HP must decrease by wall fallback damage")
	_assert(boss.stun_timer > 0.5, "Wall miss fallback must stun worm")

	# 测试 P1 跨进 P2 那一发自咬不会提前掉出 P2 临时电桩，且清理红激光
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	boss.hp = 54
	boss.phase = 1
	boss.call("_resolve_self_bite_burst", 2)
	_assert(boss.hp == 48 and boss.phase == 2, "P1 self-bite crossing 48 must lock at P2 48 HP")
	_assert(int(scene.call("get_active_pylon_count")) == 0, "P1->P2 finishing self-bite must NOT drop a surprise P2 pylon")
	_assert(boss.attack_weight == &"light", "P2 transition must reset attack_weight to light")

	# 10. P2 转阶段 (硬锁 48 HP -> 0.0g 单虫 + 双琥珀扣 + 临时 7s 电桩 <= 3 + 0.6s 预警 + 距主角 >= 3.5m)
	scene.call("reset_fight")
	await _step_frames(2)
	boss.take_damage(80, Vector3.RIGHT, false, true, &"test_push")
	_assert(boss.hp == 48 and boss.phase == 2, "P1->P2 must hard-gate at 48 HP (hp=%d phase=%d)" % [boss.hp, boss.phase])
	_assert(get_nodes_in_group(&"bosses").size() == 1, "P2 MUST remain 1 single worm (never split!)")
	_assert(player.gravity_strength == 0.0 and not player.in_vacuum, "P2 must switch to 0.0g pressurized")
	_assert(boss.lit_fuse_count == 2, "P2 must light 2 amber fuse joints simultaneously (got %d)" % boss.lit_fuse_count)
	player.global_position = Vector3(0.0, 10.0, 0.0)
	for _k in range(5):
		scene.call("spawn_hazard_pylon", Vector2(0.5, 10.0))
	_assert(int(scene.call("get_active_pylon_count")) <= 3, "Hazard pylons must be capped at <= 3")
	var py_info: Dictionary = scene.call("get_pylon_info", 0) as Dictionary
	var py_pos: Vector2 = py_info.get("pos", Vector2.ZERO) as Vector2
	_assert(not bool(py_info.get("is_live", true)), "New pylon must start with 0.6s shadow warning")
	_assert(py_pos.distance_to(Vector2(player.global_position.x, player.global_position.y)) >= 3.45, "Pylon must spawn >= 3.5m from player")
	_assert(py_pos.distance_to(Vector2(-13.8, 16.5)) >= 3.1, "Pylon must stay clear of D-77 escape ledge")

	# 测试 D-85 / D-92 RoomEnv 生态接口 (set_chamber_gravity / set_vacuum_mode)
	scene.call("set_chamber_gravity", 0.0)
	scene.call("set_vacuum_mode", true)
	_assert(player.gravity_strength == 0.0 and player.in_vacuum, "RoomEnv setters must apply 0.0g and vacuum mode to player")
	var phase_lbl := scene.get_node_or_null("HUD/BossBarWrap/Panel/VBox/Header/PhaseLabel") as Label
	_assert(phase_lbl != null and phase_lbl.text.contains("真空") and phase_lbl.text.contains("RB喷气"), "HUD phase label must reflect vacuum 0.0g RB jet hint")

	# 11. 擦撞铜锚柱打滑
	scene.call("reset_fight")
	boss.set_physics_process(true)
	await _step_frames(2)
	boss.global_position = Vector3(-5.0, 5.2, 0.0)
	boss.begin_lunge_for_test(Vector2.LEFT)
	for _i in range(25):
		await physics_frame
		if boss.pillar_skid_count >= 1:
			break
	_assert(boss.pillar_skid_count >= 1, "Lunging past brass anchor pillar must trigger brief skid")
	_assert(boss.attack_weight == &"light", "Skidding boss must drop attack_weight back to light")

	# 12. 温和盘缆胜利 & R 秒重打恢复 time_scale == 1.0
	boss.take_damage(100, Vector3.RIGHT, false, true, &"finish_p1") # -> 48 P2
	boss.take_damage(100, Vector3.RIGHT, false, true, &"finish_p2") # -> 0 defeat
	await _step_frames(4)
	_assert(boss.is_defeated and boss.hp == 0 and boss.state == BossCableworm.WormState.DEFEATED, "Defeat must settle worm cleanly")
	_assert(Engine.time_scale == 1.0, "Engine.time_scale must be 1.0 after defeat")

	scene.call("reset_fight")
	await _step_frames(3)
	_assert(not boss.is_defeated and boss.hp == 96 and boss.phase == 1, "reset_fight must restore 96 HP P1")
	_assert(boss.seg_count == 7 and int(scene.call("get_active_pylon_count")) == 0, "reset_fight must restore 7 segments & 0 pylons")
	_assert(absf(player.gravity_strength - 6.8) <= 0.1 and not player.in_vacuum, "reset_fight must restore 0.2g pressurized")
	_assert(Engine.time_scale == 1.0, "reset_fight must guarantee Engine.time_scale == 1.0")

	if _failures.is_empty():
		print("CABLEWORM SMOKE PASS: all assertions succeeded")
		quit(0)
	else:
		printerr("CABLEWORM SMOKE FAILED (%d): %s" % [_failures.size(), str(_failures)])
		quit(1)
