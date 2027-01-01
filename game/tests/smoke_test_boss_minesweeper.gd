extends SceneTree

## F10 · 04「声呐铁鹭 Boss」（潜压测漏鹭 · D-75 去皮重写）Headless 冒烟测试
## 运行方式：
## godot --headless --path game -s res://tests/smoke_test_boss_minesweeper.gd

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("HERON SMOKE FAIL: " + msg)


func _init() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	var packed := load("res://scenes/proto_boss_minesweeper.tscn") as PackedScene
	_assert(packed != null, "proto_boss_minesweeper.tscn failed to load")
	if packed == null:
		quit(1)
		return

	var scene := packed.instantiate()
	root.add_child(scene)

	for _i in range(4):
		await physics_frame

	var player := scene.get_node_or_null("EevoPlayer") as EevoPlayer
	var boss := scene.get_node_or_null("BossMinesweeper") as BossMinesweeper
	var audio := scene.get_node_or_null("AudioChime") as AudioChime
	var cam := scene.get_node_or_null("Camera3D") as Camera3D
	var orange_l := scene.get_node_or_null("Geometry/OrangeBounceLeft") as WallSurface
	var orange_r := scene.get_node_or_null("Geometry/OrangeBounceRight") as WallSurface
	var catwalk := scene.get_node_or_null("Geometry/CatwalkCenter") as WallSurface
	var esc_door := scene.get_node_or_null("Triggers/EscapeDoorTrigger") as Area3D
	var name_lbl := scene.get_node_or_null("HUD/BossBarWrap/Panel/VBox/Header/NameLabel") as Label

	_assert(player != null and boss != null and audio != null and cam != null, "Core player/boss/audio/camera missing")
	var boss_node: Node = boss
	_assert(not (boss_node is TestEnemy), "BossMinesweeper must NOT extend TestEnemy")
	_assert(name_lbl != null and name_lbl.text.contains("声呐铁鹭"), "HUD title must show 声呐铁鹭")

	# 1. 场地尺寸 32m × 15m、双 10.5m 地下蒸汽主管、左右 ORANGE_BOUNCE 墙垫、中层 y=5.0m 钢栅廊道 + 垂直钢柱
	var wl := scene.get_node_or_null("Geometry/WallLeft") as WallSurface
	var wr := scene.get_node_or_null("Geometry/WallRight") as WallSurface
	var fl := scene.get_node_or_null("Geometry/Floor") as WallSurface
	var cl := scene.get_node_or_null("Geometry/Ceiling") as WallSurface
	_assert(wl != null and wr != null and fl != null and cl != null, "Outer boundary walls missing")
	var inner_w: float = (wr.position.x - wr.block_size.x * 0.5) - (wl.position.x + wl.block_size.x * 0.5)
	var inner_h: float = (cl.position.y - cl.block_size.y * 0.5) - (fl.position.y + fl.block_size.y * 0.5)
	_assert(absf(inner_w - 32.0) < 0.05 and absf(inner_h - 15.0) < 0.05, "Inner arena must be 32.0x15.0m (got %.2fx%.2f)" % [inner_w, inner_h])

	_assert(orange_l != null and orange_l.surface_kind == WallSurface.SurfaceKind.ORANGE_BOUNCE, "Left wall must have ORANGE_BOUNCE pad")
	_assert(orange_r != null and orange_r.surface_kind == WallSurface.SurfaceKind.ORANGE_BOUNCE, "Right wall must have ORANGE_BOUNCE pad")
	_assert(catwalk != null and absf((catwalk.position.y + catwalk.block_size.y * 0.5) - 5.0) < 0.05, "Steel catwalk top must sit at y=5.0m")
	_assert(scene.get_node_or_null("Geometry/Pillar_0") != null and scene.get_node_or_null("Geometry/Pillar_3") != null, "Continuous vertical steel pillars missing")
	_assert(esc_door != null, "D-72 EscapeDoorTrigger missing")

	_assert(scene.pipes.size() == 2, "Must have 2 underground copper steam mains")
	_assert(is_equal_approx(float(scene.pipes[0]["span"]), 10.5) and is_equal_approx(float(scene.pipes[1]["span"]), 10.5), "Each steam main must be 10.5m long")
	_assert(scene.lumps.size() >= 8 and scene.lumps.size() <= 10, "Must have 8-10 deck pressure lumps (got %d)" % scene.lumps.size())

	# 2. 彻底去皮验证：零扫雷 1~8 数字与红旗残留！
	var bad_labels: int = 0
	for n in scene.find_children("*", "Label3D", true, false):
		var t: String = (n as Label3D).text
		if t in ["1", "2", "3", "4", "5", "6", "7", "8", "●", "拆"]:
			bad_labels += 1
	_assert(bad_labels == 0, "No 1~8 minesweeper numbers/flags allowed (found %d)" % bad_labels)
	_assert(scene.get_node_or_null("BoardRoot") == null, "Old minesweeper BoardRoot must be removed")

	# 3. 初始数值：88 HP = 44 + 44 P1
	_assert(boss.hp == 88 and boss.max_hp == 88 and boss.phase == 1, "Boss must start at 88/88 P1")

	# 4. Y 声呐辨真并预热 4.0s
	var real_id: int = _find_lump(scene, true, 0)
	var dummy_id: int = _find_lump(scene, false, -1)
	_assert(real_id >= 0 and dummy_id >= 0, "Must have both real and dummy lumps")
	var lit: int = int(scene.call("emit_sonar_wave", Vector3(-7.0, 0.5, 0.0)))
	var real_data: Dictionary = scene.call("get_lump_data", real_id)
	var dummy_data: Dictionary = scene.call("get_lump_data", dummy_id)
	_assert(lit >= 2 and absf(float(real_data["preheat_timer"]) - 4.0) < 0.05, "Y sonar must preheat real lumps for 4.0s (lit=%d timer=%.2f)" % [lit, float(real_data["preheat_timer"])])
	_assert(float(dummy_data["preheat_timer"]) <= 0.0 and bool(dummy_data["dummy_mark"].visible), "Dummy lump must not preheat and must show dull dummy mark when sonar-lit")

	# 验证 4.0s 预热到期后进入 2.5s 回压冷却，期间 Y 不能重复预热，冷却结束后可重新预热
	scene.call("_tick_lumps_and_pipes", 4.1)
	real_data = scene.call("get_lump_data", real_id)
	_assert(float(real_data["preheat_timer"]) <= 0.0 and absf(float(real_data["rearm_cd"]) - 2.5) < 0.05, "After 4.0s preheat expires, real lump must enter 2.5s re-arm cd (pre=%.2f cd=%.2f)" % [float(real_data["preheat_timer"]), float(real_data["rearm_cd"])])
	var cd_lit: int = int(scene.call("emit_sonar_wave", Vector3(-7.0, 0.5, 0.0)))
	_assert(cd_lit == 0, "Y sonar must NOT re-preheat lumps during 2.5s re-arm cd (lit=%d)" % cd_lit)
	scene.call("_tick_lumps_and_pipes", 2.6)
	var rearmed_lit: int = int(scene.call("emit_sonar_wave", Vector3(-7.0, 0.5, 0.0)))
	_assert(rearmed_lit >= 2, "Y sonar must preheat again after 2.5s re-arm cd (lit=%d)" % rearmed_lit)

	# 5. 踩哑灰假鼓包喷烟 0 伤害
	var hp_before_dummy: int = player.hp
	scene.call("trigger_dummy_soot_puff", dummy_id, true)
	_assert(player.hp == hp_before_dummy and scene.last_dummy_soot_count >= 1, "Dummy lump soot puff must deal 0 HP damage")

	# 6. B 压封真鼓包（0.6s 红闪期额外 +1 爆槽）→ 弹出青白浮游压力核 → 0.4s 宽容 LB 吞入 D-60（5 HP + 0.85s 眩晕）
	scene.call("full_retry_reset")
	await physics_frame
	var seal_id: int = _find_lump(scene, true, 0)
	var oc_before: float = player.overcharge_energy
	_assert(bool(scene.call("trigger_real_red_warn", seal_id)), "Real lump must enter 0.6s red warn")
	var seal_res: Dictionary = scene.call("seal_real_lump", seal_id)
	_assert(bool(seal_res.get("granted_overcharge", false)) and player.overcharge_energy >= oc_before + 100.0, "Sealing during 0.6s red warn must grant +1 overcharge")
	_assert(scene.floating_cores.size() == 1, "Sealing real lump must spawn a glowing floating pressure core")

	var swallow_ok: bool = bool(scene.call("try_swallow_floating_core", Vector3(float(scene.lumps[seal_id]["x"]), 0.8, 0.0)))
	_assert(swallow_ok and player.has_swallowed_projectile and is_equal_approx(Engine.time_scale, 0.0), "LB swallow must capture floating core into D-60 freeze")
	player._clear_swallow_state()
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Clearing D-60 swallow must restore time_scale=1.0")

	var hp_before_d60: int = boss.hp
	boss.take_damage(2, Vector3.RIGHT, false, true, &"swallow_shot")
	_assert(boss.hp == hp_before_d60 - 5 and boss.state == BossMinesweeper.BossState.STUNNED and absf(boss.stun_timer - 0.85) < 0.05, "D-60 swallow shot must deal exact 5 HP + 0.85s stun (hp=%d->%d stun=%.2f)" % [hp_before_d60, boss.hp, boss.stun_timer])

	# X/J 挥鞭固定 2 HP & 轻 LB 弹反锤喙 1.1s 眩晕
	var hp_before_whip: int = boss.hp
	boss.take_damage(1, Vector3.RIGHT, false, true, &"whip")
	_assert(boss.hp == hp_before_whip - 2, "X/J whip must deal exact 2 HP")
	boss.state = BossMinesweeper.BossState.CALIPER_JAB_ACTIVE
	boss.on_parried(Vector3.ZERO, &"light")
	_assert(boss.state == BossMinesweeper.BossState.STUNNED and absf(boss.stun_timer - 1.10) < 0.05, "Light LB parry must stun Heron for 1.1s")

	# 7. 铁鹭听包啄到 Y 预热实包 → 自爆暗管！
	scene.call("full_retry_reset")
	await physics_frame
	scene.call("emit_sonar_wave", Vector3(-8.0, 0.5, 0.0))
	var peck_id: int = _find_lump(scene, true, 0)
	var peck_res: String = String(scene.call("on_heron_peck_lump", peck_id))
	_assert(peck_res == "self_blast" and scene.last_heron_self_blast and boss.hp == 70, "Pecking preheated lump (3 on West main = 8+5*2=18 cap) must self-blast boss 88->70 (got %s hp=%d)" % [peck_res, boss.hp])

	# 8. B+LB 震滑弹橙墙扫爆 10.5m 预热暗管（首爆 8 + 连锁 5/颗，封顶 18 HP！）
	scene.call("full_retry_reset")
	await physics_frame
	scene.call("emit_sonar_wave", Vector3(8.0, 0.5, 0.0))
	boss.global_position = Vector3(14.5, 0.0, 0.0)
	boss.on_heavy_parried(Vector3(11.0, 0.5, 0.0), Vector3.RIGHT)
	_assert(boss.state == BossMinesweeper.BossState.SKIDDING and boss.player_launched, "B+LB must set Heron SKIDDING")
	# 模拟撞击右橙墙反弹横扫东主管
	boss.global_position = Vector3(BossMinesweeper.ARENA_MAX_X, 0.0, 0.0)
	boss.call("_handle_skid_orange_bounce", -1.0)
	_assert(boss.get_skid_wall_bounces() >= 1 and boss.velocity.x < -10.0, "ORANGE_BOUNCE pad must bounce skidding Heron back across buried pipe")
	boss.global_position.x = 7.25
	scene.call("_check_boss_skid_pipe_hits")
	# 东主管 3 枚预热实包：8 + 5*2 = 18 HP 封顶
	_assert(scene.last_pipe_chain_damage == 18 and boss.hp == 70, "Pipe chain must cap at 18 HP (88->70, got dmg=%d hp=%d)" % [scene.last_pipe_chain_damage, boss.hp])

	# 同时验证再扫第二根主管时单波 B+LB 总伤害仍严格封顶 18 HP
	boss.global_position.x = -7.25
	scene.call("_check_boss_skid_pipe_hits")
	_assert(boss.hp == 70 and boss.get_skid_pipe_damage_dealt() == 18, "Single skid burst across multiple pipes must stay capped at 18 HP (hp=%d dealt=%d)" % [boss.hp, boss.get_skid_pipe_damage_dealt()])

	# 9. D-60 远射隔空点爆预热暗管 & LT 全局微爆所有预热主管
	scene.call("full_retry_reset")
	await physics_frame
	scene.call("emit_sonar_wave", Vector3(-7.0, 0.5, 0.0))
	var d60_lump_id: int = _find_lump(scene, true, 0)
	var d60_proj := EnemyProjectile.new()
	scene.add_child(d60_proj)
	d60_proj.global_position = Vector3(float(scene.lumps[d60_lump_id]["x"]), 0.6, 0.0)
	d60_proj.setup_player_reflected(Vector3.RIGHT, 17.5)
	scene.call("_check_reflected_projectile_pipe_hits")
	_assert(boss.hp == 70, "D-60 reflected orb hitting preheated lump must remotely detonate pipe chain (88->70, got %d)" % boss.hp)

	scene.call("full_retry_reset")
	await physics_frame
	scene.call("emit_sonar_wave", Vector3(-7.0, 0.5, 0.0))
	player.gain_overcharge(1)
	var lt_dmg: int = int(scene.call("trigger_lt_detonate_preheated"))
	_assert(lt_dmg > 0 and boss.hp == 88 - lt_dmg and scene.call("get_preheated_pipe_ids").is_empty(), "LT must globally mini-detonate all preheated pipes (dmg=%d hp=%d)" % [lt_dmg, boss.hp])

	# SEED_SEAM_PRESSURE 绝不能覆盖正在预热的实包
	scene.call("full_retry_reset")
	await physics_frame
	var keep_id: int = _find_lump(scene, true, 0)
	scene.call("emit_sonar_wave", Vector3(-8.0, 0.5, 0.0))
	var pre_before_seed: float = float(scene.call("get_lump_data", keep_id)["preheat_timer"])
	scene.call("replenish_real_lumps_if_low")
	var pre_after_seed: float = float(scene.call("get_lump_data", keep_id)["preheat_timer"])
	_assert(absf(pre_before_seed - pre_after_seed) < 0.05 and pre_after_seed > 3.5, "SEED_SEAM_PRESSURE must never destroy live preheated lumps")

	# 10. 硬锁 44 HP 转阶段 P2：1.0g 真空 + player.in_vacuum=true + 开伞零升力 + 钢骨传导 Y 声呐可用！
	boss.hp = 48
	boss.phase = 1
	boss.state = BossMinesweeper.BossState.PATROL
	var locked_dealt: int = boss.apply_damage_with_phase_lock(12, &"skid_chain")
	_assert(locked_dealt == 4 and boss.hp == 44 and boss.phase == 2, "Phase lock must clamp at 44 HP and enter P2")
	_assert(scene.vacuum_active and player.in_vacuum and player.glide_max_fall >= 25.0, "P2 must activate 1.0g vacuum (in_vacuum=true, umbrella zero lift)")
	var vac_lit: int = int(scene.call("emit_sonar_wave", Vector3(0.0, 5.8, 0.0)))
	_assert(vac_lit >= 1, "Bone-conduction Y sonar from y=5.0m steel catwalk must work in P2 vacuum")

	# 11. 败北绿灯鞠躬 permanently_defeated 持久化、T 保留、R 重置恢复 time_scale=1.0 & in_vacuum=false
	boss.state = BossMinesweeper.BossState.PATROL
	boss.hp = 5
	boss.apply_damage_with_phase_lock(10, &"skid_chain")
	_assert(boss.is_defeated and boss.permanently_defeated, "Defeating Heron must set permanently_defeated=true")
	scene.call("escape_reset")
	_assert(boss.permanently_defeated and boss.is_defeated and not player.in_vacuum, "escape_reset (T) must preserve defeat and clear vacuum")

	scene.call("full_retry_reset")
	_assert(not boss.permanently_defeated and not boss.is_defeated and boss.hp == 88 and boss.phase == 1, "full_retry_reset (R) must restore 88/88 P1")
	_assert(not scene.vacuum_active and not player.in_vacuum and player.glide_max_fall < 10.0, "full_retry_reset (R) must restore pressurized air & umbrella lift")
	_assert(is_equal_approx(Engine.time_scale, 1.0), "full_retry_reset (R) must keep Engine.time_scale=1.0")

	if _failures.is_empty():
		print("HERON BOSS SMOKE TEST PASSED (all assertions green)")
		quit(0)
	else:
		print("HERON BOSS SMOKE TEST FAILED: %d failure(s)" % _failures.size())
		quit(1)


func _find_lump(scene: Node, want_real: bool, pipe_filter: int) -> int:
	for i in range(scene.lumps.size()):
		var l: Dictionary = scene.lumps[i]
		if bool(l["is_real"]) != want_real:
			continue
		if pipe_filter >= 0 and int(l["pipe_id"]) != pipe_filter:
			continue
		return i
	return -1
