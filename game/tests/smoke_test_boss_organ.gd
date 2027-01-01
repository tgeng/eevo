extends SceneTree

## 14 · 音游大钟 Boss「断音巨钟」（全游戏唯一音游 Boss）Headless 冒烟测试
## 校验清单：
## 1. 场景节点完整、BossOrgan 不继承 TestEnemy、120 HP = 60 + 60 硬锁、32×18m SOLID(0) 边界、高位 RT 撤离龛
## 2. player.in_power_zone == true 常满通电 + gravity_strength == 8.5 (0.25g)
## 3. 背景 16 根风琴管随连击层级 0→4→8→12（鼓→风琴→弦乐→瓷铃）从 4→8→12→16 逐层点亮
## 4. ±0.16s 宽容判定窗：LB (-5 HP + 金屑), RB (-5 HP + 无敌帧), 双拍 LB+RB / B+LB 按倍率 14→18→22 HP & 全 16 管齐亮！
## 5. 漏拍不软锁：连击归零、12 拍乐句结束后必进 2.8s BREATHE_OPEN 喘息降落期，0 连击下 X/J 挥鞭稳削 3 HP/刀！
## 6. P1 跨 60 HP 硬锁转阶段至 P2 (116 BPM ≈ 0.517s/拍) + P2 末段 0.5s 突降静默 → 全管齐鸣金色强奏！
## 7. 金缮愈合至 1.0 安息通关 + R 秒重打全状态重置 + Engine.time_scale == 1.0

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("ORGAN SMOKE FAIL: " + msg)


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
	_assert(cam != null and player != null and boss != null and escape_zone != null, "Core nodes missing")
	_assert(not ((boss as Node) is TestEnemy), "BossOrgan must NOT extend TestEnemy")
	_assert(boss.max_hp == 120 and boss.hp == 120 and BossOrgan.PHASE_2_THRESHOLD == 60, "BossOrgan must be 120 HP (60+60 hard gate)")
	_assert(escape_zone.position.y >= 10.0, "D-77 escape alcove must sit high above floor")

	for wall_name in ["Floor", "Ceiling", "LeftWall", "RightWall"]:
		var w := scene.get_node_or_null("Arena/" + wall_name) as WallSurface
		_assert(w != null and w.surface_kind == WallSurface.SurfaceKind.SOLID, "Arena/%s must be SOLID(0)" % wall_name)

	# 2. 常满通电 + 0.25g 低重力 + 16 根风琴管
	_assert(player.in_power_zone, "player.in_power_zone must be permanently true")
	_assert(absf(player.gravity_strength - 8.5) <= 0.05, "gravity_strength must be 8.5 (0.25g), got %.2f" % player.gravity_strength)
	var pipes := get_nodes_in_group(&"organ_pipes")
	_assert(pipes.size() == 16, "Must have exactly 16 cosmic organ pipes (got %d)" % pipes.size())
	_assert(absf(float(scene.get("bpm")) - 100.0) < 0.01 and absf(float(scene.get("beat_duration")) - 0.60) < 0.01, "P1 must start at 100 BPM (0.60s/beat)")

	# 3. 16 管随连击 0→4→8→12 分 4 层点亮
	_assert(int(scene.call("get_audio_layer_for_combo", 0)) == 1 and int(scene.call("get_lit_pipe_count_for_layer", 1)) == 4, "Combo 0 -> Layer 1 -> 4 pipes")
	_assert(int(scene.call("get_audio_layer_for_combo", 4)) == 2 and int(scene.call("get_lit_pipe_count_for_layer", 2)) == 8, "Combo 4 -> Layer 2 -> 8 pipes")
	_assert(int(scene.call("get_audio_layer_for_combo", 8)) == 3 and int(scene.call("get_lit_pipe_count_for_layer", 3)) == 12, "Combo 8 -> Layer 3 -> 12 pipes")
	_assert(int(scene.call("get_audio_layer_for_combo", 12)) == 4 and int(scene.call("get_lit_pipe_count_for_layer", 4)) == 16, "Combo 12 -> Layer 4 -> 16 pipes")

	# 4. ±0.16s 宽容判定窗 + LB / RB / LB+RB 双拍倍率 14→18→22 HP
	scene.call("reset_fight")
	scene.set("active_notes", [])
	# 4a. 窗口外（+0.25s）不得命中
	scene.call("spawn_note_for_test", &"amber_lb", 0.25)
	var miss_out: Dictionary = scene.call("attempt_rhythm_action", &"amber_lb")
	_assert(not bool(miss_out.get("hit", false)), "Note at +0.25s must be outside ±0.16s window")
	# 4b. 边界内（+0.15s）LB 弹反命中：-5 HP + 金屑
	scene.set("active_notes", [])
	scene.call("spawn_note_for_test", &"amber_lb", 0.15)
	var hit_lb: Dictionary = scene.call("attempt_rhythm_action", &"amber_lb")
	_assert(bool(hit_lb.get("hit", false)) and int(hit_lb.get("damage", 0)) == 5, "LB on-beat must deal 5 HP")
	_assert(boss.hp == 115 and int(scene.get("gold_dust")) > 0 and int(scene.get("beat_combo")) == 1, "LB hit must drop HP to 115, grant gold dust, combo +1")
	# 4c. 边界内（-0.14s）RB 穿扫命中：-5 HP + 无敌帧
	scene.set("active_notes", [])
	scene.call("spawn_note_for_test", &"cyan_rb", -0.14)
	var hit_rb: Dictionary = scene.call("attempt_rhythm_action", &"cyan_rb")
	_assert(bool(hit_rb.get("hit", false)) and int(hit_rb.get("damage", 0)) == 5, "RB on-beat must deal 5 HP")
	_assert(boss.hp == 110 and float(player.get("_invuln_timer")) >= 0.45, "RB hit must drop HP to 110 and grant brief invuln")
	# 4d. 双拍倍率校验：×1.0=14 HP / ×1.3=18 HP / ×1.6=22 HP + 点亮全部 16 管
	scene.set("active_notes", [])
	scene.set("beat_combo", 0)
	scene.call("_update_combo_layers")
	scene.call("spawn_note_for_test", &"double_gold", 0.0)
	var d0: Dictionary = scene.call("attempt_rhythm_action", &"double_gold")
	_assert(int(d0.get("damage", 0)) == 14, "Double-gold at combo 0 (x1.0) must deal 14 HP (got %d)" % int(d0.get("damage", 0)))
	_assert(float(scene.get("all_pipes_flash_timer")) > 0.4, "Double-gold must light all 16 organ pipes")

	scene.set("beat_combo", 4)
	scene.call("_update_combo_layers")
	scene.call("spawn_note_for_test", &"double_gold", 0.02)
	var d1: Dictionary = scene.call("attempt_rhythm_action", &"double_gold")
	_assert(int(d1.get("damage", 0)) == 18, "Double-gold at combo 4 (x1.3) must deal 18 HP (got %d)" % int(d1.get("damage", 0)))

	scene.set("beat_combo", 8)
	scene.call("_update_combo_layers")
	scene.call("spawn_note_for_test", &"double_gold", -0.02)
	var d2: Dictionary = scene.call("attempt_rhythm_action", &"double_gold")
	_assert(int(d2.get("damage", 0)) == 22, "Double-gold at combo 8 (x1.6) must deal 22 HP (got %d)" % int(d2.get("damage", 0)))

	# 4e. 校验真输入路径：同帧 B+LB 命中 double_gold
	scene.call("reset_fight")
	scene.set("active_notes", [])
	scene.call("spawn_note_for_test", &"double_gold", 0.01)
	Input.action_press(&"iron_ball")
	Input.action_press(&"bell_tuck")
	await _step_frames(2)
	Input.action_release(&"iron_ball")
	Input.action_release(&"bell_tuck")
	_assert(int(scene.get("double_hits")) >= 1 and boss.hp == 106, "Real B+LB chord input must trigger double_gold (120->106, got hp=%d)" % boss.hp)

	# 5. 漏拍零软锁 + 12 拍结束后必进 2.8s BREATHE_OPEN + 0 连击 X/J 挥鞭稳砍 3 HP/刀
	scene.call("reset_fight")
	scene.set("beat_combo", 6)
	scene.set("active_notes", [])
	scene.call("spawn_note_for_test", &"amber_lb", -0.20)
	scene.call("advance_rhythm_clock", 0.02)
	_assert(int(scene.get("notes_missed")) >= 1 and int(scene.get("beat_combo")) == 0, "Missing a note must reset combo without softlocking")

	# 快进至 12 拍乐句结束后，验证进入 BREATHE_OPEN 喘息降落期
	scene.call("reset_fight")
	for _i in range(45):
		scene.call("advance_rhythm_clock", 0.25)
		if bool(scene.get("breathe_open_active")):
			break
	_assert(bool(scene.get("breathe_open_active")), "12-beat phrase end must enter BREATHE_OPEN resting phase")
	_assert(boss.state == BossOrgan.BossState.BREATHE_OPEN, "Boss state must switch to BREATHE_OPEN")
	_assert(float(scene.get("breathe_timer")) >= 2.0, "BREATHE_OPEN duration must be ~2.8s")
	# 挥鞭 X/J 在喘息期稳削 3 HP/刀
	var hp_before_whip: int = boss.hp
	var whipped: bool = boss.take_damage(1, Vector3.RIGHT, false, true, &"whip")
	_assert(whipped and boss.hp == hp_before_whip - 3, "Whip slash in BREATHE_OPEN must deal exactly 3 HP (got %d->%d)" % [hp_before_whip, boss.hp])

	# 6. P1 -> P2 硬锁 60 HP、116 BPM、0.5s 突降静默 -> 全管齐鸣金色强奏！
	scene.call("reset_fight")
	boss.apply_rhythm_damage(80, &"double_gold", "test", Color.GOLD)
	_assert(boss.hp == 60 and boss.phase == 2, "P1 must hard-gate at 60 HP and transition to Phase 2 (got hp=%d, phase=%d)" % [boss.hp, boss.phase])
	_assert(absf(float(scene.get("bpm")) - 116.0) < 0.01 and absf(float(scene.get("beat_duration")) - (60.0 / 116.0)) < 0.002, "P2 must accelerate to 116 BPM (~0.517s/beat)")

	# 触发 P2 末段 0.5s 静默 → 推进完 0.5s 触发全管强奏
	boss.apply_rhythm_damage(38, &"double_gold", "test_climax", Color.GOLD) # 60 -> 22 (<= 24)
	_assert(bool(scene.get("silence_drop_triggered")) and bool(scene.get("silence_drop_active")), "P2 finale must trigger 0.5s sudden silence drop")
	scene.call("advance_rhythm_clock", 0.55)
	_assert(not bool(scene.get("silence_drop_active")) and int(scene.get("forte_burst_count")) >= 1, "Silence drop must release into full-organ golden forte burst")
	_assert(float(scene.get("all_pipes_flash_timer")) > 0.5, "Golden forte burst must light all 16 organ pipes")

	# 7. 金缮愈合通关 + R 秒重打 + Engine.time_scale == 1.0
	boss.apply_rhythm_damage(50, &"double_gold", "finish", Color.GOLD)
	_assert(boss.is_defeated and boss.hp == 0 and boss.state == BossOrgan.BossState.DEFEATED, "Boss must reach peaceful defeated state at 0 HP")
	_assert(absf(boss.kintsugi_mend_ratio - 1.0) < 0.001, "Kintsugi seams must fully mend (1.0) on defeat")

	scene.call("reset_fight")
	_assert(boss.hp == 120 and boss.phase == 1 and not boss.is_defeated, "reset_fight must restore Boss to 120 HP P1")
	_assert(player.in_power_zone and int(scene.get("beat_combo")) == 0 and absf(float(scene.get("bpm")) - 100.0) < 0.01, "reset_fight must restore 100 BPM & permanent power zone")
	_assert(absf(Engine.time_scale - 1.0) < 0.001, "Engine.time_scale must equal 1.0")

	scene.queue_free()
	await _step_frames(2)

	if _failures.is_empty():
		print("ORGAN SMOKE TEST PASSED: all assertions green!")
		quit(0)
	else:
		printerr("ORGAN SMOKE TEST FAILED (%d errors)" % _failures.size())
		quit(1)
