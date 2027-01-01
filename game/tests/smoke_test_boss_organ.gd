extends SceneTree

## 14 · 音游大钟 Boss「断音巨钟」v2（无 UI 音游轨道 · 小骊龙式动作即音游）Headless 冒烟测试
## 校验清单：
## 1. 场景节点完整、无 RibbonWrap 音游 UI、BossOrgan 不继承 TestEnemy、120 HP = 60+60 硬锁、SOLID 边界、高位 RT 撤离龛
## 2. player.in_power_zone == true 常满通电 + gravity_strength == 8.5 (0.25g) + 16 管风琴 + 18 枚绯红刺墙尖刺
## 3. 背景 16 根风琴管随连击层级 0→4→8→12 从 4→8→12→16 逐层点亮
## 4. 青白空气波：RB 踩中原地稳住（位置几乎不变）并反震 -5 HP；不按 RB 会被吹撞刺墙并轻弹回安全区
## 5. 贴地金白波：跳起越过（y>=1.32m）反震 -3 HP；站地被绊扣 1 HP 并归零连击
## 6. 暗金光圈（LB -6 HP）+ 绯红重锤大圈（B+LB / LB+RB 按倍率 14→18→22 HP & 全 16 管齐亮）
## 7. 12 拍乐句结束后必进 2.8s BREATHE_OPEN 喘息降落期（X/J 挥鞭稳砍 3 HP/刀）
## 8. P1 跨 60 HP 硬锁至 P2 (116 BPM) + 0.5s 静默 Drop → 全管强奏 + 重锤大波
## 9. 金缮愈合 1.0 安息通关 + R 秒重打全状态重置 + Engine.time_scale == 1.0

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("ORGAN V2 SMOKE FAIL: " + msg)


func _init() -> void:
	call_deferred("_run_checks")


func _step_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _run_checks() -> void:
	var packed := load("res://scenes/proto_boss_organ.tscn") as PackedScene
	_assert(packed != null, "proto_boss_organ.tscn failed to load")
	if packed == null:
		quit(1)
		return

	var scene := packed.instantiate()
	root.add_child(scene)
	await _step_frames(4)

	var cam := scene.get_node_or_null("Camera3D") as Camera3D
	var player := scene.get_node_or_null("EevoPlayer") as EevoPlayer
	var boss := scene.get_node_or_null("BossOrgan") as BossOrgan
	var escape_zone := scene.get_node_or_null("EscapeZone") as Area3D
	var ribbon_wrap := scene.get_node_or_null("HUD/RibbonWrap")
	_assert(cam != null and player != null and boss != null and escape_zone != null, "Core nodes missing")
	_assert(ribbon_wrap == null, "HUD/RibbonWrap rhythm-game UI track must be REMOVED")
	_assert(not ((boss as Node) is TestEnemy), "BossOrgan must NOT extend TestEnemy")
	_assert(boss.max_hp == 120 and boss.hp == 120 and BossOrgan.PHASE_2_THRESHOLD == 60, "BossOrgan must be 120 HP (60+60 hard gate)")
	_assert(escape_zone.position.y >= 10.0, "D-77 escape alcove must sit high above floor")

	for wall_name in ["Floor", "Ceiling", "LeftWall", "RightWall"]:
		var w := scene.get_node_or_null("Arena/" + wall_name) as WallSurface
		_assert(w != null and w.surface_kind == WallSurface.SurfaceKind.SOLID, "Arena/%s must be SOLID(0)" % wall_name)

	# 2. 常满通电 + 0.25g + 16 管风琴 + 两侧刺墙 18 枚尖刺
	_assert(player.in_power_zone, "player.in_power_zone must be permanently true")
	_assert(absf(player.gravity_strength - 8.5) <= 0.05, "gravity_strength must be 8.5 (0.25g)")
	var pipes := get_nodes_in_group(&"organ_pipes")
	_assert(pipes.size() == 16, "Must have exactly 16 organ pipes (got %d)" % pipes.size())
	var spikes := get_nodes_in_group(&"spike_wall_cones")
	_assert(spikes.size() == 18, "Must have 18 crimson spike wall cones (9 left + 9 right, got %d)" % spikes.size())
	_assert(absf(float(scene.get("bpm")) - 100.0) < 0.01, "P1 must start at 100 BPM")

	# 3. 16 管随连击 0→4→8→12 分 4 层点亮
	_assert(int(scene.call("get_audio_layer_for_combo", 0)) == 1 and int(scene.call("get_lit_pipe_count_for_layer", 1)) == 4, "Combo 0 -> Layer 1 -> 4 pipes")
	_assert(int(scene.call("get_audio_layer_for_combo", 4)) == 2 and int(scene.call("get_lit_pipe_count_for_layer", 2)) == 8, "Combo 4 -> Layer 2 -> 8 pipes")
	_assert(int(scene.call("get_audio_layer_for_combo", 8)) == 3 and int(scene.call("get_lit_pipe_count_for_layer", 3)) == 12, "Combo 8 -> Layer 3 -> 12 pipes")
	_assert(int(scene.call("get_audio_layer_for_combo", 12)) == 4 and int(scene.call("get_lit_pipe_count_for_layer", 4)) == 16, "Combo 12 -> Layer 4 -> 16 pipes")

	# 4a. 青白空气波：RB 原地稳住（位置几乎不变）并反震 -5 HP
	scene.call("reset_fight")
	player.global_position = Vector3(-6.8, 0.85, 0.0)
	var start_x: float = player.global_position.x
	scene.call("spawn_physical_wave", &"air_wave", 6.6)
	var air_res: Dictionary = scene.call("attempt_wave_counter", &"air_wave")
	_assert(bool(air_res.get("hit", false)) and int(air_res.get("damage", 0)) == 5, "Air wave RB brace must deal 5 HP")
	await _step_frames(6)
	_assert(absf(player.global_position.x - start_x) < 0.30, "RB wind brace must hold player nearly stationary (dx=%.3f)" % absf(player.global_position.x - start_x))
	_assert(boss.hp == 115 and int(scene.get("air_braces")) >= 1, "Air wave RB brace must drop boss HP to 115")

	# 4b. 青白空气波：不按 RB 被吹飞向刺墙，撞墙扣 1 HP 并轻弹回安全区
	scene.call("reset_fight")
	player.global_position = Vector3(-6.8, 0.85, 0.0)
	var hp_before_push: int = player.hp
	scene.call("spawn_physical_wave", &"air_wave", 6.6)
	scene.call("advance_rhythm_clock", 0.02)
	_assert(int(scene.get("air_pushes")) >= 1 and float(player.velocity.x) < -10.0, "Missed air wave must blast player outward toward spike wall (vx=%.2f)" % player.velocity.x)
	player.global_position = Vector3(-14.9, 0.85, 0.0)
	scene.call("_check_spike_walls")
	_assert(int(scene.get("spike_wall_hits")) >= 1 and player.hp == hp_before_push - 1, "Spike wall impact must deal 1 HP")
	_assert(player.global_position.x > -14.6 and player.velocity.x > 0.0, "Spike wall must rebound player inward toward safety")

	# 5a. 贴地金白波：跳起越过（y>=1.32m）反震 -3 HP
	scene.call("reset_fight")
	player.global_position = Vector3(-6.0, 2.2, 0.0)
	scene.call("spawn_physical_wave", &"floor_wave", 5.8)
	scene.call("advance_rhythm_clock", 0.02)
	_assert(int(scene.get("floor_dodges")) >= 1 and boss.hp == 117, "Jumping floor wave must dodge cleanly and deal 3 HP (hp=%d)" % boss.hp)

	# 5b. 贴地金白波：站地被绊扣 1 HP 并归零连击
	scene.call("reset_fight")
	scene.set("beat_combo", 5)
	player.global_position = Vector3(-6.0, 0.85, 0.0)
	var hp_before_trip: int = player.hp
	scene.call("spawn_physical_wave", &"floor_wave", 5.8)
	scene.call("advance_rhythm_clock", 0.02)
	_assert(player.hp == hp_before_trip - 1 and int(scene.get("beat_combo")) == 0, "Grounded floor wave hit must deal 1 HP and reset combo")

	# 6a. 暗金共鸣光圈：LB 弹反 -6 HP
	scene.call("reset_fight")
	player.global_position = Vector3(-6.0, 0.85, 0.0)
	var dist_ring: float = Vector2(-6.0, 0.85).distance_to(Vector2(0.0, boss.bell_world_y - 1.0))
	scene.call("spawn_physical_wave", &"gold_ring", dist_ring)
	var gold_res: Dictionary = scene.call("attempt_wave_counter", &"gold_ring")
	_assert(bool(gold_res.get("hit", false)) and int(gold_res.get("damage", 0)) == 6, "Gold ring LB parry must deal 6 HP")
	_assert(boss.hp == 114 and int(scene.get("gold_parries")) >= 1, "Gold ring parry must drop HP to 114")

	# 6b. 绯红重锤大圈倍率：14 / 18 / 22 HP + 点亮全部 16 管
	scene.set("beat_combo", 0)
	scene.call("_update_combo_layers")
	scene.call("spawn_physical_wave", &"heavy_ring", dist_ring)
	var h0: Dictionary = scene.call("attempt_wave_counter", &"heavy_ring")
	_assert(int(h0.get("damage", 0)) == 14 and float(scene.get("all_pipes_flash_timer")) > 0.4, "Heavy ring combo 0 must deal 14 HP and light all 16 pipes")

	scene.set("beat_combo", 4)
	scene.call("_update_combo_layers")
	scene.call("spawn_physical_wave", &"heavy_ring", dist_ring)
	var h1: Dictionary = scene.call("attempt_wave_counter", &"heavy_ring")
	_assert(int(h1.get("damage", 0)) == 18, "Heavy ring combo 4 must deal 18 HP")

	scene.set("beat_combo", 8)
	scene.call("_update_combo_layers")
	scene.call("spawn_physical_wave", &"heavy_ring", dist_ring)
	var h2: Dictionary = scene.call("attempt_wave_counter", &"heavy_ring")
	_assert(int(h2.get("damage", 0)) == 22, "Heavy ring combo 8 must deal 22 HP")

	# 6c. 真实输入路径：同帧 B+LB 破重锤大圈
	scene.call("reset_fight")
	player.global_position = Vector3(-6.0, 0.85, 0.0)
	dist_ring = Vector2(-6.0, 0.85).distance_to(Vector2(0.0, boss.bell_world_y - 1.0))
	scene.call("spawn_physical_wave", &"heavy_ring", dist_ring)
	Input.action_press(&"iron_ball")
	Input.action_press(&"bell_tuck")
	await _step_frames(2)
	Input.action_release(&"iron_ball")
	Input.action_release(&"bell_tuck")
	_assert(int(scene.get("heavy_parries")) >= 1 and boss.hp == 106, "Real B+LB chord input must counter heavy_ring (120->106, got hp=%d)" % boss.hp)

	# 7. 12 拍乐句结束必进 2.8s BREATHE_OPEN + X/J 挥鞭稳砍 3 HP
	scene.call("reset_fight")
	for _i in range(55):
		scene.call("advance_rhythm_clock", 0.25)
		if bool(scene.get("breathe_open_active")):
			break
	_assert(bool(scene.get("breathe_open_active")) and boss.state == BossOrgan.BossState.BREATHE_OPEN, "12-beat phrase end must enter BREATHE_OPEN")
	var hp_w: int = boss.hp
	_assert(boss.take_damage(1, Vector3.RIGHT, false, true, &"whip") and boss.hp == hp_w - 3, "Whip slash in BREATHE_OPEN must deal 3 HP")

	# 8. P1->P2 硬锁 60 HP (116 BPM) + 0.5s 静默 Drop -> 全管齐鸣金色强奏大波
	scene.call("reset_fight")
	boss.apply_rhythm_damage(80, &"heavy_ring", "test", Color.GOLD)
	_assert(boss.hp == 60 and boss.phase == 2 and absf(float(scene.get("bpm")) - 116.0) < 0.01, "P1 must hard-gate at 60 HP and shift to 116 BPM")
	boss.apply_rhythm_damage(38, &"heavy_ring", "climax", Color.GOLD)
	_assert(bool(scene.get("silence_drop_active")) and bool(scene.get("silence_drop_triggered")), "P2 finale must trigger 0.5s silence drop")
	scene.call("advance_rhythm_clock", 0.55)
	_assert(not bool(scene.get("silence_drop_active")) and int(scene.get("forte_burst_count")) >= 1, "Silence drop must release into golden forte burst")
	_assert((scene.get("active_waves") as Array).size() >= 1, "Forte burst must spawn a climax heavy_ring wave")

	# 9. 金缮愈合通关 + R 秒重打 + Engine.time_scale == 1.0
	boss.apply_rhythm_damage(50, &"heavy_ring", "finish", Color.GOLD)
	_assert(boss.is_defeated and boss.hp == 0 and absf(boss.kintsugi_mend_ratio - 1.0) < 0.001, "Boss must reach peaceful defeated state with full kintsugi mend")
	scene.call("reset_fight")
	_assert(boss.hp == 120 and boss.phase == 1 and not boss.is_defeated and absf(Engine.time_scale - 1.0) < 0.001, "reset_fight must restore Boss and Engine.time_scale == 1.0")

	# 10. Round 1/2 红队加固校验：中心不逃课 + 刺墙冷却防连扣 + D-85 生态接口 + 4 类声波提示音包络
	scene.call("reset_fight")
	player.global_position = Vector3(0.0, 0.85, 0.0)
	var hp_center: int = player.hp
	scene.call("spawn_physical_wave", &"floor_wave", 1.6)
	scene.call("advance_rhythm_clock", 0.02)
	_assert(player.hp == hp_center - 1, "Standing at center x=0 must NOT dodge floor_wave")

	scene.call("reset_fight")
	player.global_position = Vector3(-14.9, 0.85, 0.0)
	scene.call("_check_spike_walls")
	var hits_1: int = int(scene.get("spike_wall_hits"))
	player.global_position = Vector3(-14.9, 0.85, 0.0)
	scene.call("_check_spike_walls")
	_assert(int(scene.get("spike_wall_hits")) == hits_1, "Spike wall cooldown must block back-to-back double hits")

	scene.call("set_chamber_gravity", 0.5)
	_assert(absf(player.gravity_strength - 17.0) < 0.1, "D-85 set_chamber_gravity(0.5) must set gravity_strength to 17.0")
	scene.call("set_vacuum_mode", true)
	scene.call("reset_fight")
	scene.call("set_vacuum_mode", true)
	player.global_position = Vector3(-6.8, 0.85, 0.0)
	scene.call("spawn_physical_wave", &"air_wave", 6.6)
	scene.call("advance_rhythm_clock", 0.02)
	_assert(int(scene.get("air_pushes")) == 0 and StringName(scene.get("last_judgement")) == &"air_vacuum_null", "Vacuum mode must nullify air_wave horizontal push (D-85/D-13)")
	scene.call("set_vacuum_mode", false)
	scene.call("set_chamber_gravity", 0.25)

	scene.call("spawn_physical_wave", &"air_wave")
	_assert(float(scene.get("_cue_air_env")) > 0.5, "air_wave must trigger wind cue synth")
	scene.call("spawn_physical_wave", &"floor_wave")
	_assert(float(scene.get("_cue_floor_env")) > 0.5, "floor_wave must trigger ping cue synth")
	scene.call("spawn_physical_wave", &"gold_ring")
	_assert(float(scene.get("_cue_gold_env")) > 0.5, "gold_ring must trigger brass bell cue synth")
	scene.call("spawn_physical_wave", &"heavy_ring")
	_assert(float(scene.get("_cue_heavy_env")) > 0.5, "heavy_ring must trigger heavy alarm cue synth")

	scene.queue_free()
	await _step_frames(2)

	if _failures.is_empty():
		print("ORGAN V2 SMOKE TEST PASSED: all assertions green!")
		quit(0)
	else:
		printerr("ORGAN V2 SMOKE TEST FAILED (%d errors)" % _failures.size())
		quit(1)
