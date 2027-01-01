extends SceneTree

## C-02 / 12 · 跳电高塔 Boss「律钟继电塔」Headless 冒烟测试
## 覆盖全部核心红线与规格：
## 1. 34×18m SOLID(0) 边界、0.5g 增压（gravity_strength = 17.0, in_vacuum = false）、无尖刺/深渊、高位撤离龛
## 2. BossRelay 独立实现（不继承 TestEnemy）、102 HP = 51 + 51 硬锁门限、T 字横臂双白瓷摆球
## 3. 3 座高位蓝闸同时仅 1 座亮蓝 + 1.0s 铜线跑灯预告切换
## 4. 2 座橙电容桩 + 3 座青泄压桩 + 高空 RT GrappleAnchor 环横跨大厅
## 5. 2.8s RING_CHARGE_CAST 三环聚能读条与满值全屋落雷
## 6. Y 远敲急救切断（>9m 含中场 (0,0.85) 失败 / <=9m 5 HP 打断读条、无串联窗、无眩晕，真空半空失效须落地）
## 7. 贴身 X/J 剪亮蓝闸（12 HP + 2.8s 串联窗 + 立即跳闸防连点白嫖！）→ 串联橙青桩白炽母排连爆（18–22 HP）→ 不瘫倒 + 3.5s 满蓝/提速/冲刺半耗超频窗
## 8. D-60 吞过载电球时停：冷却暗桩亮起虚线引导并加入 swallow_targets，喂弹瞬满 100%，直轰主塔 4 HP；B 蹲桩 ×2.5 充能
## 9. B+LB 弹偏白瓷摆锤球 9 HP（8–10 HP 区间）+ 摆锤侧定向 hitbox + 震亮近旁电桩
## 10. D-87 贴地电弧使用 BossGroundWave（can_parry=false, can_swallow=false）+ 0.55s 预警轨 + 蹭桩反向提升 Boss charge_speed_mult
## 11. LT（1 爆槽）强行接入全部 >=50% 电桩立即触发白炽母排连爆
## 12. P2 51 HP 硬锁门限 + 读条先亮预警再并发扫地电弧 + D-85 set_chamber_gravity/set_vacuum_mode 兼容
## 13. 击杀日晷灯转绿 + 永久通电区 + R 秒重打全还原 + Engine.time_scale == 1.0

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("RELAY SMOKE FAIL: " + msg)


func _init() -> void:
	call_deferred("_run_checks")


func _step_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _run_checks() -> void:
	var packed := load("res://scenes/proto_boss_relay.tscn") as PackedScene
	_assert(packed != null, "proto_boss_relay.tscn failed to load")
	if packed == null:
		quit(1)
		return

	var scene := packed.instantiate()
	root.add_child(scene)
	await _step_frames(4)

	var cam := scene.get_node_or_null("Camera3D") as Camera3D
	var player := scene.get_node_or_null("EevoPlayer") as EevoPlayer
	var boss := scene.get_node_or_null("BossRelay") as BossRelay
	var escape_zone := scene.get_node_or_null("RelayParts/EscapeZone") as Area3D
	_assert(cam != null and player != null and boss != null and escape_zone != null, "Core nodes missing")
	_assert(not ((boss as Node) is TestEnemy), "BossRelay must NOT extend TestEnemy")
	_assert(boss.max_hp == 102 and boss.hp == 102 and BossRelay.PHASE_2_THRESHOLD == 51, "BossRelay must be 102 HP (51+51 hard gate)")
	_assert(is_equal_approx(player.gravity_strength, 17.0) and not player.in_vacuum, "Hall must be 0.5g pressurized (gravity_strength=17.0, in_vacuum=false)")
	_assert(escape_zone.position.y >= 10.0, "High escape alcove must NOT sit on ground")
	var esc_text := scene.get_node_or_null("RelayParts/EscapeZone/EscapeText") as Label3D
	_assert(esc_text != null and esc_text.text.contains("B") and not esc_text.text.contains("RT"), "D-77 escape valve must use B, NOT primary traversal key RT")
	var plat0 := scene.get_node_or_null("RelayParts/BreakerPlatform_0") as Node3D
	_assert(plat0 != null and plat0.position.y + 0.26 <= 6.44, "Side breaker platform must be comfortably reachable with single 0.5g jump (<=6.44m)")

	for wall_name in ["Floor", "Ceiling", "LeftWall", "RightWall"]:
		var w := scene.get_node_or_null("Arena/" + wall_name) as WallSurface
		_assert(w != null and w.surface_kind == WallSurface.SurfaceKind.SOLID, "Arena/%s must be SOLID(0)" % wall_name)
	_assert(get_nodes_in_group(&"spike_hazards").is_empty(), "No spikes allowed")

	# 1. 机关数量与结构：3 蓝闸(仅1亮)、2 橙桩 + 3 青桩、>=4 高空 RT 拉环、2 白瓷摆球
	var breaker_nodes := get_nodes_in_group(&"blue_breakers")
	var orange_nodes := get_nodes_in_group(&"orange_pylons")
	var cyan_nodes := get_nodes_in_group(&"cyan_pylons")
	var grapple_nodes := get_nodes_in_group(&"grapple_anchors")
	var pendulum_nodes := get_nodes_in_group(&"relay_pendulum_balls")
	_assert(breaker_nodes.size() == 3, "Must have 3 elevated blue breakers (got %d)" % breaker_nodes.size())
	_assert(orange_nodes.size() == 2, "Must have 2 orange capacitor pylons (got %d)" % orange_nodes.size())
	_assert(cyan_nodes.size() == 3, "Must have 3 cyan relief pylons (got %d)" % cyan_nodes.size())
	_assert(grapple_nodes.size() >= 4, "Must have overhead RT grapple anchors spanning hall (got %d)" % grapple_nodes.size())
	_assert(pendulum_nodes.size() == 2, "BossRelay cross-arm must hold 2 porcelain pendulum balls")

	var breakers: Array = scene.get("breakers")
	var active_count: int = 0
	for b in breakers:
		if bool(b["active"]):
			active_count += 1
	_assert(active_count == 1, "EXACTLY 1 blue breaker may be active at a time (got %d)" % active_count)

	# 2. 1.0s 铜线跑灯预告切换蓝闸
	scene.call("queue_next_breaker_rotation", 2)
	_assert(int(scene.get("preview_breaker_idx")) == 2 and is_equal_approx(float(scene.get("breaker_preview_timer")), 1.0), "Breaker rotation must start 1.0s preview")
	_assert(int(scene.get("active_breaker_idx")) == 0, "Old breaker stays active during 1.0s preview")
	await _step_frames(35) # ~0.58s
	_assert(int(scene.get("active_breaker_idx")) == 0 and float(scene.get("breaker_preview_progress")) > 0.35, "Preview bead must travel mid-wire before switching")
	await _step_frames(38) # total ~1.22s
	_assert(int(scene.get("active_breaker_idx")) == 2 and int(scene.get("preview_breaker_idx")) == -1, "Breaker must switch to target 2 after 1.0s preview")

	# 3. 2.8s RING_CHARGE_CAST 三环聚能读条
	scene.call("reset_fight")
	boss.set_physics_process(true)
	await _step_frames(2)
	boss.start_ring_charge_cast()
	_assert(boss.state == BossRelay.BossState.RING_CHARGE_CAST, "Boss must enter RING_CHARGE_CAST")
	_assert(is_equal_approx(boss.cast_duration, 2.8), "Cast duration must be 2.8s Ori-friendly")
	await _step_frames(60) # ~1.0s < 2.8s
	_assert(boss.state == BossRelay.BossState.RING_CHARGE_CAST and boss.cast_progress > 0.25 and boss.cast_progress < 0.60, "Cast must still be charging at 1.0s (progress=%.2f)" % boss.cast_progress)

	# 4. Y 远敲急救切断：中场/远端(>9m)失败，<=9m 造成 5 HP 断招、无串联窗、无眩晕！
	var hp_pre_y: int = boss.hp
	player.global_position = Vector3(10.0, 0.85, 0.0) # ~22.3m > 9m
	var far_ok: bool = bool(scene.call("try_remote_cut_breaker"))
	_assert(not far_ok and boss.hp == hp_pre_y, "Y remote cut beyond 9.0m must fail cleanly")
	player.global_position = Vector3(0.0, 0.85, 0.0) # 中场距左蓝闸 ~13m > 9m，禁站中场复读！
	var mid_ok: bool = bool(scene.call("try_remote_cut_breaker"))
	_assert(not mid_ok and boss.hp == hp_pre_y, "Y remote cut from dead center (~13m) must fail cleanly")
	player.global_position = Vector3(-11.5, 0.85, 0.0) # 距左蓝闸 6.1m <= 9m
	var near_ok: bool = bool(scene.call("try_remote_cut_breaker"))
	_assert(near_ok, "Y remote cut within 9.0m must succeed")
	_assert(boss.hp == hp_pre_y - 5, "Y remote cut must deal 5 HP (got %d -> %d)" % [hp_pre_y, boss.hp])
	_assert(boss.state != BossRelay.BossState.RING_CHARGE_CAST, "Y remote cut must interrupt RING_CHARGE_CAST")
	_assert(not bool(scene.get("chain_window_active")) and is_equal_approx(boss.stun_timer, 0.0), "Y remote cut must grant NO chain window and NO stun")
	# 防连点白嫖：蓝闸被切后立刻进入跳闸跑灯过渡，不可重复二次切断！
	_assert(not bool(scene.call("cut_active_breaker_close")), "Tripped breaker must lock out double-cut during 1.0s transit")

	# 5. X/J 砍塔脚 2 HP & D-60 过载电球喂冷却桩瞬满 100% + 虚线引导 + 轰塔 4 HP
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	var hp_pre_whip: int = boss.hp
	boss.take_damage(1, Vector3.RIGHT, false, true, &"whip")
	_assert(boss.hp == hp_pre_whip - 2, "X/J tower base hit must deal 2 HP")
	# 设置 0 号橙桩冷却暗态并开启吞弹时停，校验虚线引导与 swallow_targets！
	var pylons: Array = scene.get("pylons")
	pylons[0]["charge"] = 10.0
	pylons[0]["cooling"] = true
	scene.set("pylons", pylons)
	await _step_frames(2)
	var proxy0 := (scene.get("pylons") as Array)[0]["proxy"] as Node3D
	_assert(proxy0.is_in_group(&"swallow_targets"), "Cooling pylon proxy must join swallow_targets")
	player.has_swallowed_projectile = true
	scene.call("_update_swallow_target_lines")
	var dash_root0 := (scene.get("pylons") as Array)[0]["dash_root"] as Node3D
	_assert(dash_root0.visible, "Cooling pylon must show bright dashed target line during D-60 time-freeze")
	player.has_swallowed_projectile = false
	scene.call("_update_swallow_target_lines")
	_assert(not dash_root0.visible, "Dashed target line must hide once D-60 ends")

	# 模拟 D-60 反吐球命中冷却桩 -> 瞬满 100%！
	var orb := EnemyProjectile.new()
	var orb_col := CollisionShape3D.new()
	var orb_sph := SphereShape3D.new()
	orb_sph.radius = 0.3
	orb_col.shape = orb_sph
	orb.add_child(orb_col)
	orb.hit_source = &"swallow_shot"
	orb.setup_player_reflected(Vector3.RIGHT, 17.0, 4)
	scene.add_child(orb)
	orb.global_position = (scene.get("pylons") as Array)[0]["hit_center"] as Vector3
	await _step_frames(2)
	_assert(is_equal_approx(float((scene.get("pylons") as Array)[0]["charge"]), 100.0) and not bool((scene.get("pylons") as Array)[0]["cooling"]), "D-60 orb feeding cooling pylon must refill it to 100% instantly")
	_assert(int(scene.get("swallow_pylon_refills")) == 1, "swallow_pylon_refills counter must increment")

	# 模拟 D-60 反吐球直轰中央高塔 -> 4 HP！
	var hp_pre_orb: int = boss.hp
	var orb2 := EnemyProjectile.new()
	var orb2_col := CollisionShape3D.new()
	orb2_col.shape = orb_sph
	orb2.add_child(orb2_col)
	orb2.hit_source = &"swallow_shot"
	orb2.setup_player_reflected(Vector3.RIGHT, 17.0, 4)
	scene.add_child(orb2)
	orb2.global_position = boss.get_hit_center()
	await _step_frames(2)
	_assert(boss.hp == hp_pre_orb - 4, "D-60 orb hitting tower must deal 4 HP (got %d -> %d)" % [hp_pre_orb, boss.hp])

	# 6. B+LB 弹偏白瓷摆锤球：8–10 HP 区间（9 HP）+ 震亮近旁冷却电桩！
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	var pylons_d: Array = scene.get("pylons")
	pylons_d[2]["charge"] = 0.0
	pylons_d[2]["cooling"] = true
	scene.set("pylons", pylons_d)
	boss.start_arm_swing_dive(1.0)
	_assert(boss.is_telegraphing and boss.is_parryable and boss.attack_weight == &"heavy", "ARM_SWING_DIVE must be heavy parryable telegraph")
	_assert(boss.get_hit_center().x >= 2.5, "ARM_SWING_DIVE hit center must track swinging ball side (+X) so B+LB connects cleanly")
	var hp_pre_deflect: int = boss.hp
	boss.on_heavy_parried(Vector3(4.0, 1.0, 0.0), Vector3.LEFT)
	var deflect_dmg: int = hp_pre_deflect - boss.hp
	_assert(deflect_dmg >= 8 and deflect_dmg <= 10, "B+LB ball deflect must deal 8–10 HP (got %d)" % deflect_dmg)
	_assert(int(scene.get("arm_deflect_pylon_lights")) == 1 and is_equal_approx(float((scene.get("pylons") as Array)[2]["charge"]), 100.0), "B+LB deflect must light nearby cooling pylon to 100%")
	_assert(not boss.is_collapsed and is_equal_approx(boss.stun_timer, 0.0), "BossRelay must NEVER collapse")

	# 7. ★ BIG PUNISH：贴身 X/J 剪断亮蓝闸（12 HP + 2.8s 串联窗）→ 串联 3 桩白炽母排连爆（18–22 HP）→ 3.5s 满蓝超频！
	scene.call("reset_fight")
	boss.set_physics_process(true)
	await _step_frames(2)
	var hp_start: int = boss.hp
	boss.start_ring_charge_cast()
	var cut_ok: bool = bool(scene.call("cut_active_breaker_close"))
	_assert(cut_ok, "Close X/J breaker cut must succeed")
	_assert(boss.hp == hp_start - 12, "Close X/J breaker cut must deal 12 HP (got %d -> %d)" % [hp_start, boss.hp])
	_assert(bool(scene.get("chain_window_active")) and float(scene.get("chain_window_timer")) >= 2.6, "Close cut must open 2.8s chain window")
	var hp_pre_cascade: int = boss.hp
	var base_speed: float = player.run_speed
	var base_dash_cost: float = player.dash_cost
	player.normal_energy = 25.0
	_assert(bool(scene.call("try_link_pylon", 0)), "Link orange pylon 0")
	_assert(bool(scene.call("try_link_pylon", 1)), "Link orange pylon 1")
	_assert(bool(scene.call("try_link_pylon", 2)), "Link cyan pylon 2 triggers cascade")
	await _step_frames(30)
	var cascade_dmg: int = hp_pre_cascade - boss.hp
	_assert(cascade_dmg >= 18 and cascade_dmg <= 22, "3-pylon white-hot busbar cascade must deal 18–22 HP (got %d)" % cascade_dmg)
	_assert(not boss.is_collapsed and is_equal_approx(boss.stun_timer, 0.0), "BossRelay must NEVER collapse after cascade")
	_assert(bool(scene.get("overclock_active")) and float(scene.get("overclock_timer")) >= 3.0, "Cascade must grant 3.5s overclock window")
	_assert(player.in_power_zone and is_equal_approx(player.normal_energy, player.max_normal_energy), "Overclock must lock full energy")
	_assert(player.run_speed > base_speed and is_equal_approx(player.dash_cost, base_dash_cost * 0.5), "Overclock must boost speed & halve dash cost")

	# 8. D-87 贴地电弧合规（BossGroundWave can_parry=false）+ 双向中立蹭桩加速 + 预警轨！
	scene.call("reset_fight")
	boss.set_physics_process(true)
	await _step_frames(2)
	var warns_pre: int = int(scene.get("arc_telegraphs_shown"))
	scene.call("_on_ground_arc_telegraph", 1.0, 0.55)
	_assert(int(scene.get("arc_telegraphs_shown")) == warns_pre + 1, "Ground arc must show 0.55s telegraph warning before firing")
	var mult_before: float = boss.charge_speed_mult
	scene.call("_spawn_ground_arc", 1.0)
	var active_arcs: Array = scene.get("ground_arcs")
	_assert(active_arcs.size() >= 1 and (active_arcs[0]["node"] is BossGroundWave), "Ground arc must be BossGroundWave instance (D-87)")
	var gw := active_arcs[0]["node"] as BossGroundWave
	_assert(not gw.can_parry and not gw.can_swallow, "BossGroundWave must have can_parry=false and can_swallow=false (D-87)")
	for _i in range(60):
		await physics_frame
		if int(scene.get("boss_arc_pylon_hits")) >= 1:
			break
	_assert(int(scene.get("boss_arc_pylon_hits")) >= 1 and boss.charge_speed_mult > mult_before, "Boss ground arc brushing neutral pylon must boost Boss charge speed")

	# 9. LT（1 格爆槽）：强行接入所有 >=50% 电桩立即连爆（过滤掉 <50% 暗桩）！
	scene.call("reset_fight")
	boss.set_physics_process(true)
	await _step_frames(2)
	var pylons_lt: Array = scene.get("pylons")
	pylons_lt[0]["charge"] = 60.0
	pylons_lt[0]["cooling"] = true
	pylons_lt[1]["charge"] = 52.0
	pylons_lt[1]["cooling"] = true
	pylons_lt[2]["charge"] = 30.0 # < 50% 不应接入！
	pylons_lt[2]["cooling"] = true
	pylons_lt[3]["charge"] = 20.0
	pylons_lt[3]["cooling"] = true
	pylons_lt[4]["charge"] = 10.0
	pylons_lt[4]["cooling"] = true
	scene.set("pylons", pylons_lt)
	var hp_pre_lt: int = boss.hp
	var lt_ok: bool = bool(scene.call("trigger_lt_force_cascade"))
	_assert(lt_ok and int(scene.get("last_cascade_count")) == 2, "LT must force-connect ONLY pylons >= 50%% charge (expected 2, got %d)" % int(scene.get("last_cascade_count")))
	await _step_frames(24)
	_assert(hp_pre_lt - boss.hp == 18, "LT 2-pylon force cascade must deal 18 HP (got %d)" % (hp_pre_lt - boss.hp))

	# 10. P2 51 HP 硬锁门限 + 读条并发贴地扫电弧！
	scene.call("reset_fight")
	boss.set_physics_process(true)
	await _step_frames(2)
	boss.hp = 56
	boss.apply_cascade_pulse(20, true) # 56 - 20 = 36，必须被硬锁在 51 HP！
	_assert(boss.hp == 51 and boss.phase == 2, "P1 must hard-gate at 51 HP on phase 2 transition (got hp=%d phase=%d)" % [boss.hp, boss.phase])
	boss.start_ring_charge_cast()
	var arcs_pre_p2: int = boss.ground_arcs_fired
	var warns_pre_p2: int = int(scene.get("arc_telegraphs_shown"))
	await _step_frames(75) # ~1.25s > 0.95s
	_assert(int(scene.get("arc_telegraphs_shown")) > warns_pre_p2, "P2 concurrent ground arc must telegraph BEFORE launching")
	_assert(boss.ground_arcs_fired > arcs_pre_p2, "P2 RING_CHARGE_CAST must concurrently fire GROUND_ARC_SWEEP")

	# 10b. D-85 / exp-29 生态兼容：set_chamber_gravity + set_vacuum_mode（真空半空 Y 远敲失效，落地骨导有效）
	scene.call("reset_fight")
	await _step_frames(2)
	scene.call("set_chamber_gravity", 0.0)
	_assert(is_equal_approx(player.gravity_strength, 0.0), "set_chamber_gravity(0.0) must set 0.0g on player")
	scene.call("set_vacuum_mode", true)
	_assert(player.in_vacuum, "set_vacuum_mode(true) must enable player vacuum physics")
	player.global_position = Vector3(-11.5, 4.5, 0.0)
	player.velocity = Vector3.ZERO
	await _step_frames(2)
	_assert(not player.is_on_floor() and not bool(scene.call("try_remote_cut_breaker")), "Vacuum mid-air Y remote cut must fail cleanly")
	scene.call("set_chamber_gravity", 0.5)
	player.global_position = Vector3(-11.5, 0.85, 0.0)
	player.velocity = Vector3(0.0, -2.0, 0.0)
	await _step_frames(15)
	_assert(player.is_on_floor() and bool(scene.call("try_remote_cut_breaker")), "Vacuum grounded floor bone-conduction Y remote cut must succeed")
	# 智能跳电：从左蓝闸(0)切出后应访问中蓝闸(1)，再切出访问远翼！
	_assert(int(scene.get("preview_breaker_idx")) == 1, "First wing cut should route through middle apex breaker (1)")
	scene.call("set_vacuum_mode", false)
	_assert(is_equal_approx(player.gravity_strength, 17.0) and not player.in_vacuum, "Restoring 0.5g pressurized must succeed")

	# 11. 击杀 -> 日晷永久通电区 + R 秒重打全重置 + Engine.time_scale == 1.0！
	boss.phase = 2
	boss.hp = 4
	boss.take_damage(4, Vector3.RIGHT, false, true, &"swallow_shot")
	await _step_frames(3)
	_assert(boss.is_defeated and boss.hp == 0, "Boss must reach defeated state cleanly")
	_assert(bool(scene.get("permanent_power_zone_active")) and player.in_power_zone, "Defeat must activate gentle sundial-lamp permanent power zone")

	scene.call("reset_fight")
	await _step_frames(2)
	_assert(boss.hp == 102 and boss.phase == 1 and not boss.is_defeated, "reset_fight must restore BossRelay to 102 HP P1")
	_assert(not bool(scene.get("permanent_power_zone_active")) and not bool(scene.get("overclock_active")) and not player.in_power_zone, "reset_fight must clear overclock and power zone")
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale must equal 1.0 after reset")

	scene.queue_free()
	await _step_frames(1)
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale must equal 1.0 after exit")

	if _failures.is_empty():
		print("PASS: smoke_test_boss_relay (all checks passed)")
		quit(0)
	else:
		printerr("FAIL: smoke_test_boss_relay (%d failures)" % _failures.size())
		quit(1)
