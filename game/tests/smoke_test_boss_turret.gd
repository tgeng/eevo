extends SceneTree

## 07 / C-03「双轨炮台 Boss · 衡冠龙门机」Headless 冒烟测试
## 完整校验：
## 1. 场景加载、34×18m SOLID(0) 边界、4 黄铜卡位槽(-9/-3/+3/+9)、y=4.5m 双高位平台、3 个 RT 抓钩环
## 2. 衡冠独立人设（非 TestEnemy）、104 HP = 52 + 52 硬门限、同屏预瞄带 <= 2
## 3. 三类机偶全部生成并按正确几何轨迹运行（夯轨水平、锯偶 ±45° 反弹 1 次、跳机抛物弧）
## 4. Y 贴近策反（<= 6.0m + 0.15s 无敌帧）→ 改写为亮青我方态并撞穿 Boss（12 HP / 跳机灌顶 14 HP）
## 5. D-60 吞定位钢珠（can_swallow=true）→ swallow_shot 隔空敲响远端机偶铜铃遥控倒戈
## 6. LT 强行易位：自动亮框锁定最佳未反转机偶、换位并翻转为我方态、单次只耗 1 格爆槽（含 2 格不连放）
## 7. 0.9s 十字交叉双撞击（异轨）→ 20 HP + 触发 4.0s RAGE_OVERCLOCK（敞核吃 X/J 3 HP/刀 vs 护盾 2 HP/刀）
## 8. B+LB 应急弹开仅造成偏低 5 HP 擦撞（突出 Y 改道与双撞高光）
## 9. P2 半血硬锁 52 HP、击杀温柔鞠躬谢幕、R 秒重打完全归位、Engine.time_scale == 1.0

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("TURRET SMOKE FAIL: " + msg)


func _init() -> void:
	call_deferred("_run_checks")


func _step_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _run_checks() -> void:
	var packed := load("res://scenes/proto_boss_turret.tscn") as PackedScene
	_assert(packed != null, "proto_boss_turret.tscn failed to load")
	if packed == null:
		quit(1)
		return

	var scene := packed.instantiate()
	root.add_child(scene)
	await _step_frames(4)

	var cam := scene.get_node_or_null("Camera3D") as Camera3D
	var player := scene.get_node_or_null("EevoPlayer") as EevoPlayer
	var boss := scene.get_node_or_null("BossTurret") as CharacterBody3D
	_assert(cam != null and player != null and boss != null, "Core nodes missing")
	_assert(not ((boss as Node) is TestEnemy), "BossTurret must NOT extend TestEnemy")
	_assert(int(boss.get("max_hp")) == 104 and int(boss.get("hp")) == 104, "BossTurret must start at 104 HP")
	_assert(int(boss.get("PHASE_2_THRESHOLD")) == 52, "BossTurret P2 hard gate must be 52 HP")

	# 1. 场地结构：4 黄铜卡位槽、双 y=4.5m 平台、3 个抓钩环、SOLID(0) 边界、零尖刺
	var sockets := get_nodes_in_group(&"calibration_sockets")
	_assert(sockets.size() == 4, "Must have 4 brass calibration sockets")
	var expected_xs: Array[float] = [-9.0, -3.0, 3.0, 9.0]
	for i in range(4):
		var s := scene.get_node_or_null("TurretParts/CalibrationSocket_%d" % i) as Node3D
		_assert(s != null and absf(s.position.x - expected_xs[i]) <= 0.05, "Socket %d must sit at x=%.1f" % [i, expected_xs[i]])
	var lp := scene.get_node_or_null("Arena/LeftPlatform") as WallSurface
	var rp := scene.get_node_or_null("Arena/RightPlatform") as WallSurface
	_assert(lp != null and absf(lp.position.y - 4.25) <= 0.05, "LeftPlatform top must be at y=4.5m")
	_assert(rp != null and absf(rp.position.y - 4.25) <= 0.05, "RightPlatform top must be at y=4.5m")
	_assert(get_nodes_in_group(&"grapple_anchors").size() == 3, "Must have 3 overhead GrappleAnchor rings")
	for wall_name in ["Floor", "Ceiling", "LeftWall", "RightWall"]:
		var w := scene.get_node_or_null("Arena/" + wall_name) as WallSurface
		_assert(w != null and w.surface_kind == WallSurface.SurfaceKind.SOLID, "Arena/%s must be SOLID(0)" % wall_name)
	_assert(get_nodes_in_group(&"spike_hazards").is_empty(), "No spikes allowed")
	_assert(int(scene.get("active_preaim_band_count")) <= 2, "Pre-aim bands must never exceed 2")

	# 1b. 开场无害演示、置顶主反击提示与 D-85/D-92 生态接口
	var primary_hint := scene.get_node_or_null("HUD/TopBanner/Panel/PrimaryHintLabel") as Label
	_assert(primary_hint != null and primary_hint.text.contains("Y"), "TopBanner PrimaryHintLabel must clearly show [Y] counter")
	_assert(bool(scene.get("opening_demo_active")), "Harmless opening demo must start automatically on _ready()")
	var demo_car := scene.get_node_or_null("TurretParts/OpeningDemoRailCar") as Node3D
	_assert(demo_car != null and bool(demo_car.get("is_demo")), "OpeningDemoRailCar must exist with is_demo=true")
	var hp_p0: int = player.hp
	if demo_car != null:
		demo_car.global_position = player.global_position
		await _step_frames(3)
	_assert(player.hp == hp_p0, "Harmless opening demo car must deal 0 damage to player")
	scene.call("set_chamber_gravity", 0.5)
	scene.call("set_vacuum_mode", true)
	_assert(absf(float(scene.get("chamber_gravity_g")) - 0.5) <= 0.01 and bool(scene.get("in_vacuum_mode")), "D-85/D-92 room env hooks must update gravity & vacuum state")
	scene.call("set_chamber_gravity", 1.0)
	scene.call("set_vacuum_mode", false)

	# 2. 屏蔽 Boss 自动 AI 计时，精准隔离验证每项核心机制
	boss.set_physics_process(false)
	boss.call("force_socket", 2) # x = 3.0

	# 护盾态 X/J 鞭击伤害 == 2 HP
	var hp_before: int = int(boss.get("hp"))
	_assert(bool(boss.call("take_damage", 1, Vector3.RIGHT, false, true, &"whip")), "Shielded whip must connect")
	_assert(hp_before - int(boss.get("hp")) == 2, "Shielded X/J whip must deal 2 HP (got %d)" % (hp_before - int(boss.get("hp"))))
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)

	# 3. 三类机偶生成 & 物理轨迹（水平 / ±45° 弹顶 1 次 / 抛物弧）
	var rail := scene.call("spawn_drone_kind", &"rail", 2) as Node3D
	var saw := scene.call("spawn_drone_kind", &"saw", 2) as Node3D
	var hopper := scene.call("spawn_drone_kind", &"hopper", 2) as Node3D
	_assert(rail != null and saw != null and hopper != null, "All 3 drone types must spawn")
	_assert(int(scene.get("active_preaim_band_count")) <= 2, "Pre-aim bands must stay <= 2 with rail+saw active")

	# 推进直到全部进入 ACTIVE 并运动（锯偶 0.55s 前摇 + ~1.16s 飞到顶棚弹反 ≈ 103 帧）
	var rail_x0: float = rail.global_position.x
	var hopper_vy0: float = (hopper.get("vel") as Vector2).y
	var saw_bounced: bool = false
	var saw_post_bounce_vy_neg: bool = false
	for _i in range(130):
		await physics_frame
		if is_instance_valid(saw) and int(saw.get("bounces_left")) == 0:
			saw_bounced = true
			if (saw.get("vel") as Vector2).y < 0.0:
				saw_post_bounce_vy_neg = true
	_assert(not is_instance_valid(rail) or absf(rail.global_position.x - rail_x0) > 1.0, "Rail car must move horizontally")
	_assert(saw_bounced and saw_post_bounce_vy_neg, "Saw drone must bounce once off ceiling/wall with reflected downward vel")
	_assert((not is_instance_valid(hopper)) or (hopper.get("vel") as Vector2).y < hopper_vy0 - 1.0, "Hopper hammer must follow parabolic gravity arc")

	# 4. Y 贴近策反（<= 6.0m + 0.15s 无敌帧）→ 12 HP 改写撞击 + 触发 4.0s RAGE_OVERCLOCK
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	var d_rail := scene.call("spawn_drone_kind", &"rail", 2) as Node3D
	d_rail.set("state", 1) # ACTIVE
	d_rail.global_position = Vector3(-5.0, 1.05, 0.0)
	player.global_position = Vector3(-8.0, 0.85, 0.0) # 距机偶 3.0m <= 6.0m
	await _step_frames(1)
	var p_lbl := d_rail.get("prompt_label") as Label3D
	_assert(p_lbl != null and p_lbl.visible and p_lbl.text.contains("[Y]"), "Nearby drone must show prominent [Y] prompt label")
	player.set("_invuln_timer", 0.0)
	player.chime_started.emit()
	_assert(bool(d_rail.get("is_friendly")), "Y chime <= 6.0m must flip drone friendly")
	_assert(float(scene.get("hijack_invuln_timer")) >= 0.145, "Y hijack must grant 0.15s invuln")
	_assert(float(player.get("_invuln_timer")) >= 0.145, "Player _invuln_timer must reflect >= 0.15s on Y hijack")
	# 立即恢复时间倍率避免顿帧拉长无头测试等待
	Engine.time_scale = 1.0
	scene.set("_hitstop_end_usec", 0)
	for _i in range(60):
		await physics_frame
		if int(boss.get("hp")) < 104:
			break
	_assert(int(boss.get("hp")) == 92, "Single hijacked rail car must deal 12 HP (104 -> 92, got %d)" % int(boss.get("hp")))
	_assert(bool(boss.call("is_rage_active")), "Hijacked hit must trigger RAGE_OVERCLOCK (never collapse!)")
	_assert(float(boss.get("rage_timer")) >= 3.5, "RAGE_OVERCLOCK must start near 4.0s")

	# 狂暴敞核期 X/J 鞭击 == 3 HP/刀
	var rage_hp0: int = int(boss.get("hp"))
	_assert(bool(boss.call("take_damage", 1, Vector3.RIGHT, false, true, &"whip")), "Rage core whip must connect")
	_assert(rage_hp0 - int(boss.get("hp")) == 3, "Rage core X/J whip must deal 3 HP (got %d)" % (rage_hp0 - int(boss.get("hp"))))

	# 5. 十字交叉双撞击（0.9s 内异轨第 2 台命中 → 20 HP!）
	var pre_cross_hp: int = int(boss.get("hp")) # 89
	_assert(float(scene.get("cross_window_timer")) > 0.0, "Cross-hit 0.9s window must be active after 1st hijacked hit")
	var d_saw := scene.call("spawn_drone_kind", &"saw", 2) as Node3D
	d_saw.global_position = Vector3(boss.global_position.x - 1.2, 2.0, 0.0)
	_assert(bool(scene.call("hijack_drone", d_saw, &"y_chime")), "Second different-trajectory drone hijack must succeed")
	Engine.time_scale = 1.0
	scene.set("_hitstop_end_usec", 0)
	await _step_frames(6)
	_assert(pre_cross_hp - int(boss.get("hp")) == 20, "Cross-hit within 0.9s must deal 20 HP (got %d)" % (pre_cross_hp - int(boss.get("hp"))))
	_assert(int(scene.get("cross_hit_count")) >= 1, "Cross-hit counter must increment")

	# 6. 铆锤跳机高弧灌顶砸盾 == 14 HP
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	var d_hop := scene.call("spawn_drone_kind", &"hopper", 2) as Node3D
	d_hop.global_position = Vector3(-3.0, 1.3, 0.0)
	_assert(bool(scene.call("hijack_drone", d_hop, &"y_chime")), "Hopper hijack must succeed")
	Engine.time_scale = 1.0
	scene.set("_hitstop_end_usec", 0)
	for _i in range(60):
		await physics_frame
		if int(boss.get("hp")) < 104:
			break
	_assert(int(boss.get("hp")) == 90, "Hijacked hopper slam must deal 14 HP (104 -> 90, got %d)" % int(boss.get("hp")))

	# 7. B+LB 应急拍飞仅擦撞 5 HP（绝不抢 Y 改道戏份！）
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	var d_def := scene.call("spawn_drone_kind", &"rail", 2) as Node3D
	d_def.set("state", 1)
	d_def.global_position = Vector3(boss.global_position.x - 3.2, 1.4, 0.0)
	d_def.call("on_heavy_parried", player.global_position, Vector3.RIGHT)
	for _i in range(40):
		await physics_frame
		if int(boss.get("hp")) < 104:
			break
	_assert(int(boss.get("hp")) == 99, "B+LB emergency deflect must deal modest 5 HP glance (104 -> 99, got %d)" % int(boss.get("hp")))
	_assert(int(scene.get("deflect_count")) >= 1, "Deflect counter must increment")

	# 8. D-60 定位钢珠 (can_swallow=true) + swallow_shot 隔空敲铃遥控倒戈
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	boss.call("_fire_locator_orb")
	await _step_frames(1)
	var spawned_orb: EnemyProjectile = null
	for p in get_nodes_in_group(&"enemy_projectiles"):
		if p is EnemyProjectile:
			spawned_orb = p as EnemyProjectile
			break
	_assert(spawned_orb != null and spawned_orb.can_swallow, "BossTurret locator orb must be swallowable (can_swallow=true)")
	var d_far := scene.call("spawn_drone_kind", &"rail", 2) as Node3D
	d_far.set("state", 1)
	d_far.global_position = Vector3(-11.0, 1.05, 0.0)
	_assert(d_far.is_in_group(&"swallow_targets"), "Unflipped drone must be in swallow_targets for D-60 assist")
	# 模拟 D-60 反吐钢珠直击远端机偶铜铃
	if spawned_orb != null:
		spawned_orb.queue_free()
	var shot := EnemyProjectile.new()
	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.32
	col.shape = sph
	shot.add_child(col)
	scene.add_child(shot)
	shot.global_position = Vector3(-11.4, 1.05, 0.0)
	shot.hit_source = &"swallow_shot"
	shot.setup_player_reflected(Vector3.RIGHT, 17.5)
	await _step_frames(4)
	_assert(bool(d_far.get("is_friendly")) and int(scene.get("remote_flip_count")) >= 1, "D-60 swallow_shot must remotely flip distant drone bell")

	# 9. LT 强行易位：自动亮框锁定最佳未反转机偶、换位并翻转为我方态、2 格爆槽仅扣 1 格！
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	var d_swap := scene.call("spawn_drone_kind", &"hopper", 2) as Node3D
	d_swap.set("state", 1)
	d_swap.global_position = Vector3(11.0, 2.2, 0.0)
	player.global_position = Vector3(-12.0, 0.85, 0.0)
	player.overcharge_max = 2
	player.overcharge_energy = 200.0
	await _step_frames(2)
	var bracket := scene.get_node_or_null("TurretParts/LTSwapLockBracket") as Node3D
	_assert(bracket != null and bracket.visible, "LT swap lock bracket must highlight best unflipped drone")
	Input.action_press(&"ultimate")
	await _step_frames(2)
	Input.action_release(&"ultimate")
	await _step_frames(2)
	Engine.time_scale = 1.0
	scene.set("_hitstop_end_usec", 0)
	_assert(int(scene.get("lt_swap_count")) == 1, "LT input must trigger swap beacon")
	_assert(bool(d_swap.get("is_friendly")), "LT swap must flip target drone friendly")
	_assert(player.global_position.x > 8.0, "LT swap must relocate player to drone's old position (got x=%.2f)" % player.global_position.x)
	_assert(absf(player.overcharge_energy - 100.0) <= 1.0, "LT swap must consume exactly 1 overcharge slot (expected 100, got %.1f)" % player.overcharge_energy)

	# 10. 狂暴回收脉冲：慢速友方机偶会被脉冲夺回
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	var d_slow := scene.call("spawn_drone_kind", &"rail", 2) as Node3D
	d_slow.global_position = Vector3(-9.0, 1.05, 0.0)
	scene.call("hijack_drone", d_slow, &"y_chime")
	Engine.time_scale = 1.0
	scene.set("_hitstop_end_usec", 0)
	d_slow.set("vel", Vector2(4.0, 0.0)) # 慢速未冲达
	boss.emit_signal("reclaim_pulse_requested", boss.global_position + Vector3(0.0, 2.0, 0.0))
	_assert(not bool(d_slow.get("is_friendly")) and int(scene.get("reclaimed_count")) >= 1, "Reclaim pulse must flip slow friendly drone back to enemy")

	# 11. P2 半血硬锁 52 HP → 击杀温柔鞠躬 → R 秒重打完全重置 & Engine.time_scale == 1.0
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	boss.set("hp", 58)
	boss.call("apply_drone_impact", 20, &"saw", true, true)
	_assert(int(boss.get("hp")) == 52 and int(boss.get("phase")) == 2, "P1 must hard-clamp at 52 HP and enter P2 (got hp=%d, phase=%d)" % [int(boss.get("hp")), int(boss.get("phase"))])
	boss.call("apply_drone_impact", 20, &"rail", true, true)
	boss.call("apply_drone_impact", 20, &"hopper", true, true)
	boss.call("apply_drone_impact", 20, &"saw", true, true)
	_assert(bool(boss.get("is_defeated")) and int(boss.get("hp")) == 0, "Boss must enter gentle defeat at 0 HP")
	scene.call("reset_fight")
	await _step_frames(2)
	_assert(int(boss.get("hp")) == 104 and int(boss.get("phase")) == 1 and not bool(boss.get("is_defeated")), "R retry must cleanly reset Boss to 104 HP / P1")
	_assert(absf(Engine.time_scale - 1.0) <= 0.001, "Engine.time_scale must be restored to 1.0")

	scene.queue_free()
	await _step_frames(2)

	if _failures.is_empty():
		print("TURRET SMOKE PASS: all assertions succeeded")
		quit(0)
	else:
		for f in _failures:
			print("FAIL: " + f)
		quit(1)
