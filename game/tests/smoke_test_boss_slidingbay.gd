extends SceneTree

## 13 · 拼房坦克 Boss（W-5 总调配压铸闸卫）Headless 冒烟测试
## 覆盖全部核心红线与机制：
## 1. 3×2 调配坞（27m×16m, SOLID(0) 外框）, 5 间可滑行舱室 + 1 个空滑槽, BossSlidingBay 96 HP (48+48) 非 TestEnemy
## 2. 源码级检查：严禁 Node.reparent() 调用！
## 3. 单键高亮：全场永远只高亮 1 个亮黄目标滑轨锁
## 4. Y 键呼唤 D-48 外爪移房（0.3s 预警 → 0.38s 滑行 + 0.15s 防夹护栏推开）
## 5. ①鼓风 + ③真空「压差飓风」轰墙 14 HP → Boss 切「配重重甲态」（100% 免风 0 HP！）
## 6. D-60 远射滑轨锁远程滑房 + ②/⑤ 高压电容舱电击劈碎重甲 12 HP + 2.4s 脆甲窗（连套 = 26 HP！）
## 7. BOSS_SLIDE_HIJACK 双向劫持移房
## 8. B+LB 重钟震履带打滑 5.2m
## 9. LT 强启邻舱满功率电焊定身 2.2s
## 10. 泄压真空舱内嵌黄铜爬梯 + 外框爬梯踏板（0 蓝防软锁）+ 钢楔劈碎 + P2 48 HP 硬锁 + 3.0s 空槽红锁 + 胜利绿眸 + R 重置 + Engine.time_scale == 1.0

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("SLIDINGBAY SMOKE FAIL: " + msg)


func _init() -> void:
	call_deferred("_run_checks")


func _step_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _run_checks() -> void:
	# 0. 源码级检查：绝不含 .reparent(
	for path in ["res://scripts/proto_boss_slidingbay.gd", "res://scripts/boss_slidingbay.gd"]:
		var fa := FileAccess.open(path, FileAccess.READ)
		_assert(fa != null, "Failed to read " + path)
		if fa != null:
			var src: String = fa.get_as_text()
			_assert(src.find(".reparent(") == -1, path + " must NOT call Node.reparent()")
			fa.close()

	var packed := load("res://scenes/proto_boss_slidingbay.tscn") as PackedScene
	_assert(packed != null, "proto_boss_slidingbay.tscn failed to load")
	if packed == null:
		quit(1)
		return

	var scene := packed.instantiate()
	root.add_child(scene)
	await _step_frames(4)

	var player := scene.get_node_or_null("EevoPlayer") as EevoPlayer
	var boss := scene.get_node_or_null("BossSlidingBay") as BossSlidingBay
	var escape_zone := scene.get_node_or_null("DockParts/EscapeZone") as Area3D
	_assert(player != null and boss != null and escape_zone != null, "Core nodes missing")
	_assert(not ((boss as Node) is TestEnemy), "BossSlidingBay must NOT extend TestEnemy")
	_assert(boss.max_hp == 96 and boss.hp == 96 and BossSlidingBay.PHASE_2_THRESHOLD == 48, "BossSlidingBay must be 96 HP (48+48)")
	_assert(escape_zone.position.y >= 10.0, "D-77 escape zone must sit elevated off the floor")

	# 1. SOLID(0) 外框 + 5 间滑房 + 1 个空槽 + D-48 背景巨爪 + 泄压真空舱黄铜爬梯
	for wall_name in ["Floor", "Ceiling", "LeftWall", "RightWall"]:
		var w := scene.get_node_or_null("Arena/" + wall_name) as WallSurface
		_assert(w != null and w.surface_kind == WallSurface.SurfaceKind.SOLID, "Arena/%s must be SOLID(0)" % wall_name)
	var rooms: Array = scene.get("rooms")
	_assert(rooms.size() == 5, "Must have EXACTLY 5 sliding rooms")
	for r in rooms:
		var lbl_txt: String = String((r as Dictionary)["label"])
		for bad_num in ["①", "②", "③", "④", "⑤"]:
			_assert(lbl_txt.find(bad_num) == -1, "D-75: Room label must not use sliding-puzzle tile number: " + lbl_txt)
	_assert(scene.get_node_or_null("DockParts/D48BackgroundClaw") != null, "D-48 background silhouette claw missing")
	_assert(scene.get_node_or_null("DockParts/SlideGuideArrow") != null, "SlideGuideArrow must exist to show [Y] move direction")
	_assert(scene.get_node_or_null("HUD/TopCenterBanner/Panel/PriorityLabel") != null, "Top-center PriorityLabel must exist")
	var banner := scene.get_node("HUD/TopCenterBanner") as Control
	var top_left := scene.get_node("HUD/TopLeft") as Control
	var top_right := scene.get_node("HUD/TopRight") as Control
	_assert(top_left.offset_top >= banner.offset_bottom and top_right.offset_top >= banner.offset_bottom, "HUD corner panels must sit cleanly below TopCenterBanner (no overlap)")
	_assert(get_nodes_in_group(&"vacuum_brass_ladders").size() == 3, "Vacuum room must have 3 built-in brass ladder steps")
	_assert(get_nodes_in_group(&"dock_brass_steps").size() >= 6, "Dock frame must have brass climbing steps for 0-energy safety")
	var empty_c: Vector2i = scene.get("empty_cell")
	_assert(empty_c == Vector2i(1, 1), "Initial empty rail slot must be (1, 1)")
	_assert(boss.allows_safe_bounce(), "Alive tank Boss must allow X/J down-slash pogo (allows_safe_bounce)")
	_assert(get_nodes_in_group(&"swallow_targets").size() == 3, "Exactly 3 eligible rail locks must be in swallow_targets initially (got %d)" % get_nodes_in_group(&"swallow_targets").size())

	# 2. 单键高亮：全场永远只亮 1 个亮黄目标滑轨锁！
	var visible_hl: int = 0
	for r in rooms:
		if ((r as Dictionary)["highlight_root"] as Node3D).visible:
			visible_hl += 1
	_assert(visible_hl == 1, "EXACTLY 1 rail lock must be highlighted bright yellow (got %d)" % visible_hl)
	_assert(int(scene.get("highlighted_room_id")) == 4, "Initial highlighted room near start should be Room 4 (⑤ Capacitor)")

	# 3. Y 呼唤 D-48 移房（0 耗蓝）+ 防夹护栏 + 压差飓风 14 HP & 重甲免风！
	boss.set_physics_process(false)
	boss.global_position = Vector3(1.8, 0.0, 0.0)
	var energy_before_y: float = player.normal_energy
	player.chime_started.emit()
	_assert(int(scene.get("slide_state")) == 1, "Y chime must enter SLIDE_WARN (1)")
	_assert(is_equal_approx(player.normal_energy, energy_before_y), "Y slide must cost 0 energy")
	var tested_pinch: bool = false
	for _i in range(70):
		await physics_frame
		if not tested_pinch and int(scene.get("slide_state")) == 2:
			# 滑行开始瞬间把玩家放在上部门框缝附近（y=5.6），验证防夹护栏温和推开
			player.global_position = Vector3(-4.4, 5.6, 0.0)
			player.velocity = Vector3.ZERO
			tested_pinch = true
		if int(scene.get("slides_completed")) >= 1:
			break
	_assert(int(scene.get("slides_completed")) == 1, "Room 4 must finish sliding into (1,1)")
	_assert((scene.get("empty_cell") as Vector2i) == Vector2i(1, 0), "Empty slot must now be (1,0)")
	_assert(int(scene.get("anti_pinch_pushes")) >= 1, "Anti-pinch guard must gently push player out of moving doorway seam")
	await _step_frames(6)
	_assert(int(scene.get("hurricanes_fired")) == 1, "① Blower + ③ Vacuum across empty slot must fire PRESSURE HURRICANE")
	_assert(boss.hp == 82, "Hurricane must deal EXACTLY 14 HP (96 -> 82, got %d)" % boss.hp)
	_assert(boss.heavy_armor, "Boss must activate steel-blue heavy_armor immediately after Hurricane")
	_assert(boss.stun_timer > 1.8, "Hurricane must grant ~2.2s vulnerable stun")

	# 3b. 验证「配重重甲态」100% 免风 + 重甲减伤反馈（whip=1, swallow=3）！
	var imm_res: Dictionary = boss.apply_hurricane_blast(1.0)
	_assert(bool(imm_res.get("immune", false)) and int(imm_res.get("damage", -1)) == 0, "Heavy armor must be 100% wind-immune (0 HP)")
	_assert(boss.hp == 82 and boss.wind_immune_blocks >= 1, "Heavy armor HP must stay 82 after blocked wind")
	var saved_stun: float = boss.stun_timer
	boss.stun_timer = 0.0
	boss.brittle_timer = 0.0
	boss.take_damage(2, Vector3.RIGHT, false, true, &"whip")
	_assert(boss.hp == 81, "Heavy-armor whip chip must deal 1 HP (82 -> 81, got %d)" % boss.hp)
	boss.take_damage(2, Vector3.RIGHT, false, true, &"swallow_shot")
	_assert(boss.hp == 78, "Heavy-armor swallow shot must deal 3 HP (81 -> 78, got %d)" % boss.hp)
	boss.hp = 82
	boss.stun_timer = saved_stun

	# 4. D-60 远射滑轨锁遥控移房 → ⑤ 滑回 (1,0) 电击劈甲 12 HP + 2.4s 脆甲窗（连套 26 HP！）
	var r4: Dictionary = scene.call("get_room_by_id", 4)
	var lock4 := r4["lock_node"] as Node3D
	var d60 := EnemyProjectile.new()
	var d60_col := CollisionShape3D.new()
	var d60_sph := SphereShape3D.new()
	d60_sph.radius = 0.32
	d60_col.shape = d60_sph
	d60.add_child(d60_col)
	scene.add_child(d60)
	d60.global_position = lock4.global_position
	d60.hit_source = &"swallow_shot"
	d60.setup_player_reflected(Vector3.RIGHT, 10.0)
	await _step_frames(3)
	_assert(int(scene.get("d60_remote_slides")) == 1, "D-60 swallow shot hitting rail lock must trigger remote slide")
	for _i in range(70):
		await physics_frame
		if int(scene.get("slides_completed")) >= 2:
			break
	await _step_frames(5)
	_assert(int(scene.get("arc_shatters_fired")) == 1, "Sliding Capacitor adjacent to heavy-armor Boss must fire HIGH-VOLTAGE ARC")
	_assert(boss.hp == 70, "Hurricane (14) + Capacitor Arc (12) chain combo must deal 26 HP (96 -> 70, got %d)" % boss.hp)
	_assert(not boss.heavy_armor, "Capacitor arc must shatter heavy_armor")
	_assert(boss.brittle_timer > 1.8, "Capacitor arc must open 2.4s brittle window")
	_assert(int(scene.get("combo_chain_count")) >= 1, "Combo chain counter must increment on Wind -> Elec combo")

	# 5. BOSS_SLIDE_HIJACK 双向劫持移房 + B+LB 震履带打滑 + LT 强启 2.2s 电焊 + 钢楔 + 平砍/D-60 伤害档位
	scene.call("_on_boss_hijack_requested")
	_assert(int(scene.get("boss_hijack_slides")) == 1, "Boss hijack must trigger room slide")
	for _i in range(70):
		await physics_frame
		if int(scene.get("slides_completed")) >= 3:
			break
	_assert(int(scene.get("slides_completed")) >= 3, "Boss hijacked slide must complete cleanly")

	# Whip brittle bonus (3 HP) vs normal (2 HP)
	boss.brittle_timer = 1.5
	boss.take_damage(2, Vector3.RIGHT, false, true, &"whip")
	_assert(boss.hp == 67, "Brittle whip must deal 3 HP (70 -> 67, got %d)" % boss.hp)
	boss.brittle_timer = 0.0
	boss.stun_timer = 0.0
	boss.weld_stun_timer = 0.0
	boss.take_damage(2, Vector3.RIGHT, false, true, &"whip")
	_assert(boss.hp == 65, "Normal whip must deal 2 HP (67 -> 65, got %d)" % boss.hp)

	# D-60 direct shot normal (4 HP) vs brittle (5 HP)
	boss.take_damage(2, Vector3.RIGHT, false, true, &"swallow_shot")
	_assert(boss.hp == 61, "Normal D-60 shot must deal 4 HP (65 -> 61, got %d)" % boss.hp)
	boss.brittle_timer = 1.5
	boss.take_damage(2, Vector3.RIGHT, false, true, &"swallow_shot")
	_assert(boss.hp == 56, "Brittle D-60 shot must deal 5 HP (61 -> 56, got %d)" % boss.hp)

	# B+LB tread-slip deflect (place Boss clear of wall so full skid displacement is observable)
	boss.set_physics_process(true)
	boss.global_position = Vector3(2.0, 0.0, 0.0)
	boss.on_heavy_parried(Vector3(boss.global_position.x - 1.5, 0.0, 0.0), Vector3.RIGHT)
	_assert(boss.tread_skids_taken == 1 and boss.state == BossSlidingBay.BossState.SKIDDING, "B+LB must make Boss treads skid")
	var pre_skid_x: float = boss.global_position.x
	await _step_frames(18)
	_assert(absf(boss.global_position.x - pre_skid_x) > 1.5, "Skidding Boss must displace sharply across dock (moved %.2fm)" % absf(boss.global_position.x - pre_skid_x))

	# LT force-trigger welds for 2.2s
	var lt_ok: bool = bool(scene.call("trigger_lt_force_bay"))
	_assert(lt_ok and int(scene.get("lt_welds_triggered")) == 1, "LT force bay must fire")
	_assert(boss.weld_stun_timer >= 2.0, "LT weld stun must last ~2.2s (got %.2f)" % boss.weld_stun_timer)

	# Destructible steel door wedge (real StaticBody3D collider!) via real X/J (&"attack") input + +20 energy
	player.normal_energy = 40.0
	scene.call("_spawn_steel_wedge", player.global_position.x + 1.0, 0.0)
	var wedge_nodes := get_nodes_in_group(&"door_wedges")
	_assert(wedge_nodes.size() == 1 and (wedge_nodes[0] is StaticBody3D), "Steel wedge must spawn as real StaticBody3D")
	Input.action_press(&"attack")
	await _step_frames(2)
	Input.action_release(&"attack")
	_assert(int(scene.get("wedges_destroyed")) == 1, "Steel wedge must be destructible via &'attack'")
	_assert(player.normal_energy >= 59.0, "Shattering steel wedge must grant +20 energy (got %.1f)" % player.normal_energy)

	# 5b. 外框黄铜梯防误拉 & 底部升降梯托人 & 劫持打断 & 撞墙额外 +4 HP
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	# Vertical elevator carry: stand cleanly on Room 4 left floor segment (x=-2.4, clear of Boss at x=1.8!) while lifting Room 4 UP
	player.global_position = Vector3(-2.4, 0.65, 0.0)
	player.velocity = Vector3.ZERO
	_assert(bool(scene.call("start_room_slide", 4, &"player_y")), "Room 4 lift should start")
	for _i in range(70):
		await physics_frame
		if int(scene.get("slides_completed")) >= 1:
			break
	_assert(player.global_position.y >= 6.0, "Lifting bottom bay must carry player upward like an elevator (y=%.2f)" % player.global_position.y)

	# Fixed outer ladder protection: stand on left outer ladder (x=-12.8, y=4.2) while sliding Room 0 RIGHT into (1,0)
	player.global_position = Vector3(-12.8, 4.2, 0.0)
	player.velocity = Vector3.ZERO
	_assert(bool(scene.call("start_room_slide", 0, &"player_y")), "Room 0 slide right should start")
	for _i in range(70):
		await physics_frame
		if int(scene.get("slides_completed")) >= 2:
			break
	_assert(absf(player.global_position.x - (-12.8)) <= 0.15, "Sliding Room 0 must NOT drag player off fixed outer brass ladder (x=%.2f)" % player.global_position.x)

	# Hijack telegraph + player X/J interrupt cancels hijack and grants +15 energy
	scene.call("reset_fight")
	boss.set_physics_process(true)
	await _step_frames(2)
	player.normal_energy = 50.0
	boss.pending_hijack_room_id = 4
	boss._enter_state(BossSlidingBay.BossState.HIJACK_WINDUP, 0.55)
	_assert(boss.state == BossSlidingBay.BossState.HIJACK_WINDUP, "Boss must enter HIJACK_WINDUP")
	boss.take_damage(2, Vector3.RIGHT, false, true, &"whip")
	_assert(boss.hijacks_interrupted == 1 and int(scene.get("hijacks_cancelled_by_player")) == 1, "Whip during HIJACK_WINDUP must cancel hijack")
	_assert(player.normal_energy >= 64.0, "Interrupting hijack must grant +15 energy (got %.1f)" % player.normal_energy)

	# B+LB skid wall-slam bonus +4 HP & 2.0s stun
	scene.call("reset_fight")
	boss.set_physics_process(true)
	await _step_frames(2)
	boss.global_position = Vector3(10.2, 0.0, 0.0)
	boss.on_heavy_parried(Vector3(8.5, 0.0, 0.0), Vector3.RIGHT)
	for _i in range(28):
		await physics_frame
		if boss.wall_slams_taken >= 1:
			break
	_assert(boss.wall_slams_taken == 1, "Skidding Boss hitting dock wall must record wall_slam")
	_assert(boss.hp == 90, "B+LB scrape (2) + wall slam bonus (4) must deal 6 HP (96 -> 90, got %d)" % boss.hp)
	_assert(boss.stun_timer >= 1.7, "Wall slam must extend Boss stun (~2.0s, got %.2f)" % boss.stun_timer)

	# D-85 / D-92 chamber gravity & vacuum API (including airborne chime block!)
	scene.call("set_chamber_gravity", 0.0)
	scene.call("set_vacuum_mode", true)
	_assert(is_equal_approx(player.gravity_strength, 0.0) and player.in_vacuum, "set_chamber_gravity(0.0)/set_vacuum_mode(true) must configure player")
	player.global_position = Vector3(-4.0, 4.5, 0.0)
	player.velocity = Vector3.ZERO
	await _step_frames(2)
	scene.call("_on_player_chime_started")
	_assert(int(scene.get("vacuum_chime_blocked_count")) == 1, "Vacuum airborne [Y] chime must require bone-conduction floor contact")
	scene.call("set_chamber_gravity", 1.0)
	scene.call("set_vacuum_mode", false)
	_assert(is_equal_approx(player.gravity_strength, 34.0) and not player.in_vacuum, "Restoring 1.0g pressurized mode must work cleanly")

	# 6. P2 48 HP 硬锁 + 3.0s 红锁空槽（且不打断滑行中/爆发中！）
	scene.call("reset_fight")
	boss.set_physics_process(false)
	await _step_frames(2)
	boss.take_damage(80, Vector3.RIGHT, false, true, &"test")
	_assert(boss.hp == 48 and boss.phase == 2, "P1 damage must hard-clamp at 48 HP and enter P2 (got hp=%d phase=%d)" % [boss.hp, boss.phase])
	scene.set("pressure_burst_active_timer", 0.5)
	scene.set("_p2_lock_cd", 0.0)
	scene.call("_tick_p2_red_lock", 0.016)
	_assert(float(scene.get("empty_slot_red_lock_timer")) <= 0.001, "P2 red lock must NOT interrupt live wind/elec burst")
	scene.set("pressure_burst_active_timer", 0.0)
	scene.call("_tick_p2_red_lock", 0.016)
	_assert(float(scene.get("empty_slot_red_lock_timer")) >= 2.8, "P2 red lock must apply 3.0s lock on empty slot when idle")
	scene.call("_update_highlighted_room")
	_assert(get_nodes_in_group(&"swallow_targets").is_empty(), "swallow_targets must clear during P2 red lock")
	_assert(not bool(scene.call("request_y_slide")), "Y slide must be blocked during active P2 red lock")

	# 7. 胜利温和停机绿眸 + R 秒重打 + Engine.time_scale == 1.0
	boss.take_damage(60, Vector3.RIGHT, false, true, &"test")
	_assert(boss.is_defeated and boss.hp == 0 and boss.state == BossSlidingBay.BossState.DEFEATED, "Boss must park cleanly in DEFEATED at 0 HP")
	_assert(not boss.allows_safe_bounce(), "Defeated Boss must disable safe bounce")
	scene.call("reset_fight")
	await _step_frames(2)
	_assert(boss.hp == 96 and boss.phase == 1 and not boss.is_defeated and not boss.heavy_armor, "reset_fight must restore Boss to 96 HP P1 normal")
	_assert((scene.get("empty_cell") as Vector2i) == Vector2i(1, 1), "reset_fight must restore empty cell to (1,1)")
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale must equal 1.0 after reset")

	if _failures.is_empty():
		print("PASS smoke_test_boss_slidingbay: all checks green")
		quit(0)
	else:
		print("FAIL smoke_test_boss_slidingbay: %d failures" % _failures.size())
		quit(1)
