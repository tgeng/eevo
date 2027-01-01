extends SceneTree

## F10 · 04「声呐铁鹭 Boss」（潜压测漏鹭 · 升级版）Headless 冒烟测试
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
	var state_lbl := scene.get_node_or_null("HUD/TopLeft/Panel/VBox/StateLabel") as Label

	_assert(player != null and boss != null and audio != null and cam != null, "Core player/boss/audio/camera missing")
	var boss_node: Node = boss
	_assert(not (boss_node is TestEnemy), "BossMinesweeper must NOT extend TestEnemy")
	_assert(name_lbl != null and name_lbl.text.contains("声呐铁鹭"), "HUD title must show 声呐铁鹭")
	_assert(state_lbl != null and state_lbl.text.contains("Y 照管子") and state_lbl.text.contains("B+LB 滑撞橙墙"), "HUD hint must show concise simplified instructions")

	# 1. 场地尺寸 32m × 15m、左蒸汽管/右蒸汽管（10.5m）、左右 ORANGE_BOUNCE 墙垫、y=5.0m 钢栅廊道 + 垂直钢柱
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

	_assert(scene.pipes.size() == 2, "Must have 2 underground copper steam pipes")
	_assert(is_equal_approx(float(scene.pipes[0]["span"]), 10.5) and is_equal_approx(float(scene.pipes[1]["span"]), 10.5), "Each steam pipe must be 10.5m long")
	_assert(String(scene.pipes[0]["label"]) == "左蒸汽管" and String(scene.pipes[1]["label"]) == "右蒸汽管", "Pipes must use simple labels 左蒸汽管 / 右蒸汽管")
	_assert(scene.lumps.size() >= 8 and scene.lumps.size() <= 10, "Must have 8-10 deck pressure lumps (got %d)" % scene.lumps.size())

	# 检查管道 Label3D 文案（禁旧词 西主管/东主管 & 禁扫雷数字/红旗）
	var saw_left_lbl: bool = false
	var saw_right_lbl: bool = false
	var bad_labels: int = 0
	for n in scene.find_children("*", "Label3D", true, false):
		var t: String = (n as Label3D).text
		if t == "左蒸汽管":
			saw_left_lbl = true
		elif t == "右蒸汽管":
			saw_right_lbl = true
		if t.contains("西主管") or t.contains("东主管"):
			bad_labels += 1
		if t in ["1", "2", "3", "4", "5", "6", "7", "8", "●", "拆"]:
			bad_labels += 1
	_assert(saw_left_lbl and saw_right_lbl, "3D pipe labels 左蒸汽管 and 右蒸汽管 must exist in scene")
	_assert(bad_labels == 0, "No jargon (西主管/东主管) or minesweeper numbers/flags allowed (found %d)" % bad_labels)
	_assert(scene.get_node_or_null("BoardRoot") == null, "Old minesweeper BoardRoot must be removed")

	# 2. 开场 ~1.2s 无害蒸汽预演触发且不造成伤害
	_assert(scene.intro_preview_has_run and not scene.intro_preview_dealt_damage, "Intro pipe preview must run automatically without dealing damage")
	_assert(boss.hp == 88 and player.hp == EevoPlayer.MAX_HP, "Intro preview must leave boss & player HP untouched (boss=%d player=%d)" % [boss.hp, player.hp])
	scene.call("_tick_intro_pipe_preview", 1.3)
	_assert(not scene.intro_preview_active and boss.hp == 88 and player.hp == EevoPlayer.MAX_HP, "Intro preview must finish cleanly after ~1.2s with 0 damage")

	# 3. 慷慨爆炸判定盒（±3.8m × 6.2m 竖直蒸汽柱）
	_assert(is_equal_approx(float(scene.BLAST_HALF_WIDTH), 3.8) and is_equal_approx(float(scene.BLAST_PILLAR_HEIGHT), 6.2), "Blast hitbox constants must be ±3.8m x 6.2m")
	_assert(bool(scene.call("is_point_in_lump_blast", Vector3(-8.8 + 3.6, 5.8, 0.0), -8.8)), "Blast pillar must catch Heron hopping/perched at ±3.6m, y=5.8m")
	_assert(not bool(scene.call("is_point_in_lump_blast", Vector3(-8.8 + 4.3, 0.5, 0.0), -8.8)), "Blast pillar must NOT hit beyond ±3.8m")
	_assert(not bool(scene.call("is_point_in_lump_blast", Vector3(-8.8, 6.6, 0.0), -8.8)), "Blast pillar must NOT hit above 6.2m")
	boss.global_position = Vector3(-8.8 + 3.5, 5.0, 0.0)
	var g_dealt: int = int(scene.call("check_geyser_hit_boss", -8.8, 8, &"geyser_blast"))
	_assert(g_dealt == 8 and boss.hp == 80, "Geyser blast must reliably hit Heron perched at (+3.5m, y=5.0m) for 8 HP (dealt=%d hp=%d)" % [g_dealt, boss.hp])
	boss.global_position = Vector3(-8.8 + 4.8, 0.0, 0.0)
	var g_miss: int = int(scene.call("check_geyser_hit_boss", -8.8, 8, &"geyser_blast"))
	_assert(g_miss == 0 and boss.hp == 80, "Geyser blast must miss outside ±3.8m")

	# 4. Y 声呐辨真、高耸金色信标、哑灰裂盖与 4.0s 预热 / 2.5s 冷却
	scene.call("full_retry_reset")
	await physics_frame
	var real_id: int = _find_lump(scene, true, 0)
	var dummy_id: int = _find_lump(scene, false, -1)
	_assert(real_id >= 0 and dummy_id >= 0, "Must have both real and dummy lumps")
	var lit: int = int(scene.call("emit_sonar_wave", Vector3(-7.0, 0.5, 0.0)))
	var real_data: Dictionary = scene.call("get_lump_data", real_id)
	var dummy_data: Dictionary = scene.call("get_lump_data", dummy_id)
	_assert(lit >= 2 and absf(float(real_data["preheat_timer"]) - 4.0) < 0.05, "Y sonar must preheat real lumps for 4.0s (lit=%d timer=%.2f)" % [lit, float(real_data["preheat_timer"])])
	_assert(bool(real_data["beacon_mesh"].visible), "Real lump must show tall pulsing golden beacon when sonar-lit")
	_assert(float(dummy_data["preheat_timer"]) <= 0.0 and bool(dummy_data["dummy_mark"].visible) and bool(dummy_data["crack_root"].visible), "Dummy lump must show cracked soot cap + mark when sonar-lit")

	scene.call("_tick_lumps_and_pipes", 4.1)
	real_data = scene.call("get_lump_data", real_id)
	_assert(float(real_data["preheat_timer"]) <= 0.0 and absf(float(real_data["rearm_cd"]) - 2.5) < 0.05, "After 4.0s preheat expires, real lump must enter 2.5s re-arm cd")
	var cd_lit: int = int(scene.call("emit_sonar_wave", Vector3(-7.0, 0.5, 0.0)))
	_assert(cd_lit == 0, "Y sonar must NOT re-preheat lumps during 2.5s re-arm cd")
	scene.call("_tick_lumps_and_pipes", 2.6)
	var rearmed_lit: int = int(scene.call("emit_sonar_wave", Vector3(-7.0, 0.5, 0.0)))
	_assert(rearmed_lit >= 2, "Y sonar must preheat again after 2.5s re-arm cd")

	# 5. 踩哑灰假鼓包喷烟 0 伤害
	var hp_before_dummy: int = player.hp
	scene.call("trigger_dummy_soot_puff", dummy_id, true)
	_assert(player.hp == hp_before_dummy and scene.last_dummy_soot_count >= 1, "Dummy lump soot puff must deal 0 HP damage")

	# 6. B 压封真鼓包（0.6s 红闪期额外 +1 爆槽）→ 弹出青白浮游压力核 → LB 吞入 D-60（5 HP + 0.85s 眩晕）
	scene.call("full_retry_reset")
	await physics_frame
	var seal_id: int = _find_lump(scene, true, 0)
	var oc_before: float = player.overcharge_energy
	_assert(bool(scene.call("trigger_real_red_warn", seal_id)), "Real lump must enter 0.6s red warn")
	var seal_res: Dictionary = scene.call("seal_real_lump", seal_id)
	_assert(bool(seal_res.get("granted_overcharge", false)) and player.overcharge_energy >= oc_before + 100.0, "Sealing during 0.6s red warn must grant +1 overcharge")
	_assert(scene.floating_cores.size() == 1, "Sealing real lump must spawn floating pressure core")

	var swallow_ok: bool = bool(scene.call("try_swallow_floating_core", Vector3(float(scene.lumps[seal_id]["x"]), 0.8, 0.0)))
	_assert(swallow_ok and player.has_swallowed_projectile and is_equal_approx(Engine.time_scale, 0.0), "LB swallow must capture floating core into D-60 freeze")
	player._clear_swallow_state()
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Clearing D-60 swallow must restore time_scale=1.0")

	var hp_before_d60: int = boss.hp
	boss.take_damage(2, Vector3.RIGHT, false, true, &"swallow_shot")
	_assert(boss.hp == hp_before_d60 - 5 and boss.state == BossMinesweeper.BossState.STUNNED and absf(boss.stun_timer - 0.85) < 0.05, "D-60 swallow shot must deal exact 5 HP + 0.85s stun")

	var hp_before_whip: int = boss.hp
	boss.take_damage(1, Vector3.RIGHT, false, true, &"whip")
	_assert(boss.hp == hp_before_whip - 2, "X/J whip must deal exact 2 HP")
	boss.state = BossMinesweeper.BossState.CALIPER_JAB_ACTIVE
	boss.on_parried(Vector3.ZERO, &"light")
	_assert(boss.state == BossMinesweeper.BossState.STUNNED and absf(boss.stun_timer - 1.10) < 0.05, "Light LB parry must stun Heron for 1.1s")

	# 7. 4 大铁鹭专属花样（进入、运行、发射体/D-87 属性核对、并完整回到 PATROL！）
	# 7a. STETHOSCOPE_SCAN_SWEEP（正常扫完 + 预热实包反向引爆反伤铁鹭！）
	scene.call("full_retry_reset")
	await physics_frame
	boss.global_position = Vector3(-1.5, 0.0, 0.0)
	boss.start_stethoscope_scan_sweep()
	_assert(boss.state == BossMinesweeper.BossState.STETHOSCOPE_SCAN_SWEEP, "Must enter STETHOSCOPE_SCAN_SWEEP")
	_step_boss_until_patrol(boss, 3.0)
	_assert(boss.state == BossMinesweeper.BossState.PATROL and boss.completed_moves.has(&"STETHOSCOPE_SCAN_SWEEP"), "STETHOSCOPE_SCAN_SWEEP must finish cleanly back to PATROL")

	scene.call("emit_sonar_wave", Vector3(-3.6, 0.5, 0.0))
	boss.global_position = Vector3(-1.2, 0.0, 0.0)
	player.global_position = Vector3(-9.5, 0.85, 0.0)
	var hp_pre_sweep: int = boss.hp
	boss.start_stethoscope_scan_sweep()
	for _s in range(60):
		boss._physics_process(0.05)
		if boss.last_sweep_ignited_lumps > 0:
			break
	_assert(boss.last_sweep_ignited_lumps >= 1 and boss.hp < hp_pre_sweep, "STETHOSCOPE_SCAN_SWEEP must detect & ignite preheated real lump and blast Heron nearby (ignited=%d hp=%d->%d)" % [boss.last_sweep_ignited_lumps, hp_pre_sweep, boss.hp])

	# 7b. STEAM_GEYSER_RING（1-2-3 错拍泄压喷泉，D-87 can_parry=false！）
	scene.call("full_retry_reset")
	await physics_frame
	boss.start_steam_geyser_ring()
	_assert(boss.state == BossMinesweeper.BossState.STEAM_GEYSER_RING, "Must enter STEAM_GEYSER_RING")
	var saw_geyser_hazard: bool = false
	for _s in range(70):
		boss._physics_process(0.05)
		var hazards := get_nodes_in_group(&"unparryable_hazards")
		if hazards.size() >= 3:
			saw_geyser_hazard = true
			for h in hazards:
				_assert(not bool(h.get("can_parry")) and not bool(h.get("can_swallow")), "STEAM_GEYSER_RING hazard must have can_parry=false and can_swallow=false (D-87)")
				_assert(not h.is_in_group(&"enemy_projectiles"), "Unparryable geyser must NOT be in enemy_projectiles group")
		if boss.state == BossMinesweeper.BossState.PATROL:
			break
	_assert(saw_geyser_hazard and boss.last_geyser_wave_count == 3, "STEAM_GEYSER_RING must spawn 3 staggered steam geysers")
	_assert(boss.state == BossMinesweeper.BossState.PATROL and boss.completed_moves.has(&"STEAM_GEYSER_RING"), "STEAM_GEYSER_RING must finish cleanly back to PATROL")

	# 7c. CATWALK_STALK_SNIPE（高台巡视发射 can_swallow=true 蒸汽罐 + 俯冲落地回 PATROL！）
	scene.call("full_retry_reset")
	await physics_frame
	boss.start_catwalk_stalk_snipe()
	_assert(boss.state == BossMinesweeper.BossState.CATWALK_STALK_SNIPE, "Must enter CATWALK_STALK_SNIPE")
	var saw_swallow_canister: bool = false
	var saw_catwalk_height: bool = false
	for _s in range(100):
		boss._physics_process(0.05)
		if boss.global_position.y >= BossMinesweeper.CATWALK_Y - 0.1:
			saw_catwalk_height = true
		for p in get_nodes_in_group(&"enemy_projectiles"):
			if p is EnemyProjectile and (p as EnemyProjectile).can_swallow:
				saw_swallow_canister = true
		if boss.state == BossMinesweeper.BossState.PATROL:
			break
	_assert(saw_catwalk_height, "CATWALK_STALK_SNIPE must leap up onto y=5.0m steel catwalk")
	_assert(boss.last_snipe_did_aim, "CATWALK_STALK_SNIPE must run dive_aim telegraph before diving")
	_assert(saw_swallow_canister and boss.last_snipe_shots_fired >= 2, "CATWALK_STALK_SNIPE must emit can_swallow=true arcing canisters for LB D-60")
	_assert(boss.state == BossMinesweeper.BossState.PATROL and boss.completed_moves.has(&"CATWALK_STALK_SNIPE"), "CATWALK_STALK_SNIPE must dive & finish cleanly back to PATROL")

	# 7d. TRIPLE_LEG_DRUMMING（三拍踏步涟漪 D-87 can_parry=false + 震醒附近鼓包！）
	scene.call("full_retry_reset")
	await physics_frame
	# 先消耗掉一个鼓包以观察三足连踏震醒功能
	scene.lumps[6]["is_real"] = false
	scene.lumps[6]["rearm_cd"] = 0.0
	boss.global_position = Vector3(4.0, 0.0, 0.0)
	boss.start_triple_leg_drumming()
	_assert(boss.state == BossMinesweeper.BossState.TRIPLE_LEG_DRUMMING, "Must enter TRIPLE_LEG_DRUMMING")
	var saw_ripple_hazard: bool = false
	for _s in range(70):
		boss._physics_process(0.05)
		for h in get_nodes_in_group(&"unparryable_hazards"):
			if h.get("hazard_kind") == &"ground_ripple":
				saw_ripple_hazard = true
				_assert(not bool(h.get("can_parry")) and not bool(h.get("can_swallow")), "TRIPLE_LEG_DRUMMING ripple must be unparryable (D-87)")
		if boss.state == BossMinesweeper.BossState.PATROL:
			break
	_assert(boss.last_drum_beats_done == 3 and saw_ripple_hazard, "TRIPLE_LEG_DRUMMING must execute 3 sequential leg beats & spawn unparryable ground ripples")
	_assert(bool(scene.lumps[6]["is_real"]), "TRIPLE_LEG_DRUMMING must wake/shift nearby dormant pipe lump")
	_assert(boss.state == BossMinesweeper.BossState.PATROL and boss.completed_moves.has(&"TRIPLE_LEG_DRUMMING"), "TRIPLE_LEG_DRUMMING must finish cleanly back to PATROL")

	# 8. 铁鹭听包啄到 Y 预热实包 → 自爆蒸汽管！
	scene.call("full_retry_reset")
	await physics_frame
	scene.call("emit_sonar_wave", Vector3(-8.0, 0.5, 0.0))
	var peck_id: int = _find_lump(scene, true, 0)
	var peck_res: String = String(scene.call("on_heron_peck_lump", peck_id))
	_assert(peck_res == "self_blast" and scene.last_heron_self_blast and boss.hp == 70, "Pecking preheated lump must self-blast boss 88->70 (got %s hp=%d)" % [peck_res, boss.hp])
	_assert(boss.soot_face_timer > 1.0, "Self-blast must trigger comedic soot_face_timer on Heron porcelain dish")

	# 8b. Round-1/2 红队回归：D-87 B+LB 禁吞浮核、CALIPER_JAB 轻啄不误滑撞、公平预警时长、RoomEnv 重力/真空接口、0.0g 不贴顶、胜利清场
	_assert(BossMinesweeper.MOVE_CYCLE_P1.has(&"CALIPER_JAB") and BossMinesweeper.MOVE_CYCLE_P2.has(&"CALIPER_JAB"), "CALIPER_JAB must be active in both P1 and P2 cycles for 0-cost LB parry")
	_assert(float(scene.RED_WARN_DURATION) >= 0.75, "RED_WARN_DURATION must offer >=0.75s fair greed seal window")
	boss.state = BossMinesweeper.BossState.CALIPER_JAB_ACTIVE
	boss.on_heavy_parried(Vector3.ZERO, Vector3.RIGHT)
	_assert(boss.state == BossMinesweeper.BossState.STUNNED and not boss.player_launched, "Heavy B+LB on light CALIPER_JAB must stun instead of triggering red-laser skid")
	scene.call("full_retry_reset")
	await physics_frame
	var h_lump_id: int = _find_lump(scene, true, 0)
	scene.call("seal_real_lump", h_lump_id)
	var blocked_heavy: bool = bool(scene.call("try_swallow_floating_core", Vector3(float(scene.lumps[h_lump_id]["x"]), 0.8, 0.0), true))
	_assert(not blocked_heavy and not player.has_swallowed_projectile and scene.floating_cores.size() == 1, "D-87: B+LB heavy parry must NOT swallow floating pressure core")

	scene.call("set_chamber_gravity", 0.0)
	scene.call("set_vacuum_mode", true)
	_assert(is_equal_approx(player.gravity_strength, 0.0) and is_equal_approx(boss.gravity_scale, 0.0) and player.in_vacuum, "D-85/D-92: RoomEnv 0.0g + vacuum hooks must configure player & boss cleanly")
	boss.state = BossMinesweeper.BossState.PATROL
	boss.global_position = Vector3(0.0, 6.0, 0.0)
	boss.velocity = Vector3(0.0, 8.0, 0.0)
	for _s in range(40):
		boss._physics_process(0.05)
	_assert(boss.global_position.y < 10.0, "0.0g stabilizer must prevent Heron from getting stuck on ceiling after knockup (y=%.2f)" % boss.global_position.y)
	scene.call("full_retry_reset")
	await physics_frame
	_assert(is_equal_approx(player.gravity_strength, 34.0) and is_equal_approx(boss.gravity_scale, 1.0) and not player.in_vacuum, "full_retry_reset must restore 1.0g pressurized baseline")

	boss.start_steam_geyser_ring()
	for _s in range(10):
		boss._physics_process(0.05)
	_assert(get_nodes_in_group(&"unparryable_hazards").size() >= 1, "Expected active unparryable hazard before defeat cleanup test")
	boss.soot_face_timer = 0.0
	boss.phase = 2
	boss.hp = 5
	scene.call("emit_sonar_wave", Vector3(-8.0, 0.5, 0.0))
	scene.call("on_heron_peck_lump", _find_lump(scene, true, 0))
	_assert(boss.is_defeated and boss.soot_face_timer <= 0.001, "Lethal self-blast must NOT trigger post-defeat soot-face popup")
	await process_frame
	_assert(get_nodes_in_group(&"unparryable_hazards").is_empty(), "Defeating Heron must clear lingering unparryable hazards")
	scene.call("full_retry_reset")
	await physics_frame

	# 9. B+LB 震滑弹橙墙扫爆 10.5m 预热蒸汽管（封顶 18 HP！）
	scene.call("full_retry_reset")
	await physics_frame
	scene.call("emit_sonar_wave", Vector3(8.0, 0.5, 0.0))
	boss.global_position = Vector3(14.5, 0.0, 0.0)
	boss.on_heavy_parried(Vector3(11.0, 0.5, 0.0), Vector3.RIGHT)
	_assert(boss.state == BossMinesweeper.BossState.SKIDDING and boss.player_launched, "B+LB must set Heron SKIDDING")
	boss.global_position = Vector3(BossMinesweeper.ARENA_MAX_X, 0.0, 0.0)
	boss.call("_handle_skid_orange_bounce", -1.0)
	_assert(boss.get_skid_wall_bounces() >= 1 and boss.velocity.x < -10.0, "ORANGE_BOUNCE pad must bounce skidding Heron back across buried pipe")
	boss.global_position.x = 7.25
	scene.call("_check_boss_skid_pipe_hits")
	_assert(scene.last_pipe_chain_damage == 18 and boss.hp == 70, "Pipe chain must cap at 18 HP (88->70, got dmg=%d hp=%d)" % [scene.last_pipe_chain_damage, boss.hp])
	boss.global_position.x = -7.25
	scene.call("_check_boss_skid_pipe_hits")
	_assert(boss.hp == 70 and boss.get_skid_pipe_damage_dealt() == 18, "Single skid burst across multiple pipes must stay capped at 18 HP")

	# 10. D-60 远射隔空点爆预热管 & LT 全局微爆 & SEED_SEAM_PRESSURE 不破坏预热实包
	scene.call("full_retry_reset")
	await physics_frame
	scene.call("emit_sonar_wave", Vector3(-7.0, 0.5, 0.0))
	var d60_lump_id: int = _find_lump(scene, true, 0)
	var d60_proj := EnemyProjectile.new()
	scene.add_child(d60_proj)
	d60_proj.global_position = Vector3(float(scene.lumps[d60_lump_id]["x"]), 0.6, 0.0)
	d60_proj.setup_player_reflected(Vector3.RIGHT, 17.5)
	scene.call("_check_reflected_projectile_pipe_hits")
	_assert(boss.hp == 70, "D-60 reflected orb hitting preheated lump must remotely detonate pipe chain (88->70)")

	scene.call("full_retry_reset")
	await physics_frame
	scene.call("emit_sonar_wave", Vector3(-7.0, 0.5, 0.0))
	player.gain_overcharge(1)
	var lt_dmg: int = int(scene.call("trigger_lt_detonate_preheated"))
	_assert(lt_dmg > 0 and boss.hp == 88 - lt_dmg and scene.call("get_preheated_pipe_ids").is_empty(), "LT must globally mini-detonate all preheated pipes")

	scene.call("full_retry_reset")
	await physics_frame
	var keep_id: int = _find_lump(scene, true, 0)
	scene.call("emit_sonar_wave", Vector3(-8.0, 0.5, 0.0))
	var pre_before_seed: float = float(scene.call("get_lump_data", keep_id)["preheat_timer"])
	scene.call("replenish_real_lumps_if_low")
	var pre_after_seed: float = float(scene.call("get_lump_data", keep_id)["preheat_timer"])
	_assert(absf(pre_before_seed - pre_after_seed) < 0.05 and pre_after_seed > 3.5, "SEED_SEAM_PRESSURE must never destroy live preheated lumps")

	# 11. 硬锁 44 HP 转阶段 P2：1.0g 真空 + 开伞零升力 + 钢骨传导 Y 声呐可用！
	boss.hp = 48
	boss.phase = 1
	boss.state = BossMinesweeper.BossState.PATROL
	var locked_dealt: int = boss.apply_damage_with_phase_lock(12, &"skid_chain")
	_assert(locked_dealt == 4 and boss.hp == 44 and boss.phase == 2, "Phase lock must clamp at 44 HP and enter P2")
	_assert(scene.vacuum_active and player.in_vacuum and player.glide_max_fall >= 25.0, "P2 must activate 1.0g vacuum (in_vacuum=true, umbrella zero lift)")
	var vac_lit: int = int(scene.call("emit_sonar_wave", Vector3(0.0, 5.8, 0.0)))
	_assert(vac_lit >= 1, "Bone-conduction Y sonar from y=5.0m steel catwalk must work in P2 vacuum")

	# 12. 败北绿灯鞠躬、T 保留、R 重置恢复 time_scale=1.0 & in_vacuum=false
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


func _step_boss_until_patrol(boss: BossMinesweeper, max_sec: float) -> void:
	var dt: float = 0.05
	var steps: int = int(ceil(max_sec / dt))
	for _i in range(steps):
		boss._physics_process(dt)
		if boss.state == BossMinesweeper.BossState.PATROL:
			return


func _find_lump(scene: Node, want_real: bool, pipe_filter: int) -> int:
	for i in range(scene.lumps.size()):
		var l: Dictionary = scene.lumps[i]
		if bool(l["is_real"]) != want_real:
			continue
		if pipe_filter >= 0 and int(l["pipe_id"]) != pipe_filter:
			continue
		return i
	return -1
