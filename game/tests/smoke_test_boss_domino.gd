extends SceneTree

## 05 · 砸锤监工 Boss「应力督工压铆箱」（F11 · D-75 去皮重制版）Headless 冒烟测试
## 运行方式：
## godot --headless --path game -s res://tests/smoke_test_boss_domino.gd

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("HAMMER SHAFT SMOKE FAIL: " + msg)


func _init() -> void:
	call_deferred("_run_checks")


func _clear_inputs() -> void:
	for a in [&"move_left", &"move_right", &"move_up", &"move_down", &"jump_glide", &"iron_ball", &"bell_tuck", &"dash_jet", &"chime", &"attack", &"ultimate", &"tether_magnet"]:
		if InputMap.has_action(a):
			Input.action_release(a)


func _find_brittle_walls(node: Node, out_paths: Array[String]) -> void:
	if node is WallSurface and (node as WallSurface).surface_kind == WallSurface.SurfaceKind.BRITTLE:
		out_paths.append(String(node.get_path()))
	for c in node.get_children():
		_find_brittle_walls(c, out_paths)


func _find_rigid_bodies(node: Node, out_paths: Array[String]) -> void:
	if node is RigidBody3D:
		out_paths.append(String(node.get_path()))
	for c in node.get_children():
		_find_rigid_bodies(c, out_paths)


func _run_checks() -> void:
	var packed := load("res://scenes/proto_boss_domino.tscn") as PackedScene
	_assert(packed != null, "proto_boss_domino.tscn failed to load")
	if packed == null:
		quit(1)
		return

	var scene := packed.instantiate()
	root.add_child(scene)
	for _i in range(4):
		await physics_frame

	var player := scene.get_node_or_null("EevoPlayer") as EevoPlayer
	var boss := scene.get_node_or_null("BossDomino") as BossDomino
	var audio := scene.get_node_or_null("AudioChime") as AudioChime
	var cam := scene.get_node_or_null("Camera3D") as Camera3D
	var esc := scene.get_node_or_null("Arena/EscapeZone") as Area3D
	var cw_root := scene.get_node_or_null("CounterweightSystem") as Node3D
	var beam_root := scene.get_node_or_null("CounterweightSystem/BeamChainRoot") as Node3D
	_assert(player != null and boss != null and audio != null and cam != null and esc != null and cw_root != null and beam_root != null, "Core F11 counterweight shaft nodes missing")
	_assert(not ((boss as Node) is TestEnemy), "BossDomino must NOT extend TestEnemy")
	_assert(boss.max_hp == 92 and BossDomino.PHASE_2_THRESHOLD == 46, "BossDomino MAX_HP must be 92 (46+46)")

	# 1. ZERO 96 toy dominoes, ZERO MultiMeshInstance3D domino clutter, ZERO BRITTLE, ZERO spikes, ZERO RigidBody3D
	_assert(scene.get_node_or_null("DominoSystem") == null, "Old DominoSystem MUST be removed")
	_assert(scene.find_child("DominoBrassMM", true, false) == null, "Old 96-domino MultiMesh MUST be removed")
	_assert(scene.find_child("StarterPedestal", true, false) == null, "Old StarterPedestal MUST be removed")
	_assert(scene.find_child("FourTonAnchor", true, false) == null, "Old FourTonAnchor MUST be removed")
	_assert(beam_root.get_child_count() == 14, "Must have exactly 14 horizontal brass shear beams (got %d)" % beam_root.get_child_count())
	var cw_count: int = 0
	for i in range(3):
		var wn := cw_root.get_node_or_null("Counterweight_%d" % i)
		var cyl := cw_root.get_node_or_null("PneumaticCylinder_%d" % i)
		if wn != null and cyl != null and bool(wn.get_meta("unparryable", false)):
			cw_count += 1
	_assert(cw_count == 3, "Must have 3 unparryable 4t counterweight blocks with pneumatic drop cylinders (got %d)" % cw_count)
	_assert(bool(scene.call("is_counterweight_unparryable")), "Counterweight system must explicitly report unparryable")

	# Arena 32m × 19m SOLID(0) thick walls
	for wname in ["Floor", "Ceiling", "LeftWall", "RightWall"]:
		var ws := scene.get_node_or_null("Arena/" + wname) as WallSurface
		_assert(ws != null and ws.surface_kind == WallSurface.SurfaceKind.SOLID, wname + " must be SOLID(0)")
		var col := scene.get_node_or_null("Arena/" + wname + "/CollisionShape3D") as CollisionShape3D
		_assert(col != null and col.shape is BoxShape3D, wname + " collider missing")
		var bs := (col.shape as BoxShape3D).size
		if wname == "Floor" or wname == "Ceiling":
			_assert(bs.x >= 32.0 and bs.y >= 1.5, wname + " must be >= 32m wide & >= 1.5m thick (got %s)" % str(bs))
		else:
			_assert(bs.y >= 19.0 and bs.x >= 1.5, wname + " must be >= 19m tall & >= 1.5m thick (got %s)" % str(bs))
	var brittle_walls: Array[String] = []
	_find_brittle_walls(scene, brittle_walls)
	_assert(brittle_walls.is_empty(), "Must have ZERO BRITTLE walls")
	_assert(get_nodes_in_group(&"spike_hazards").is_empty(), "Must have ZERO spike hazards")
	var rigids: Array[String] = []
	_find_rigid_bodies(scene, rigids)
	_assert(rigids.is_empty(), "Must have ZERO RigidBody3D")

	# Check HUD title is clean 05 · 砸锤监工 Boss
	var name_lbl := scene.get_node_or_null("HUD/BossBarWrap/Panel/VBox/Header/NameLabel") as Label
	_assert(name_lbl != null and name_lbl.text.contains("05 · 砸锤监工 Boss"), "HUD title must display 05 · 砸锤监工 Boss")

	# 2. Cutting red shear bolt tips beam chain + Y reroute works within 0.95s mid-collapse + pops Boss hard-hat!
	boss.state = BossDomino.BossState.DORMANT
	boss.global_position = Vector3(6.5, 0.0, 0.0)
	player.reset_for_playground(Vector3(-12.2, 0.85, 0.0))
	scene.call("set_active_well", 0) # Left (-6.5m)
	var hats_before: int = boss.hat_pop_count
	var cut_ok: bool = bool(scene.call("cut_shear_bolt", 0, "player_whip"))
	_assert(cut_ok and bool(scene.get("collapse_active")), "Cutting red bolt #0 must start beam chain collapse")
	_assert(float(scene.get("reroute_window_timer")) >= 0.90, "Mid-collapse reroute window must be ~0.95s (got %.3f)" % float(scene.get("reroute_window_timer")))
	for _f in range(18): # ~0.3s into collapse
		await physics_frame
	_assert(bool(scene.get("collapse_active")) and float(scene.get("reroute_window_timer")) > 0.35, "Collapse reroute window must remain open 0.3s in")
	Input.action_press(&"chime")
	await physics_frame
	Input.action_release(&"chime")
	await physics_frame
	player.stop_chime(false)
	_assert(int(scene.get("active_well_idx")) == 2, "Y track-switch bell mid-collapse must reroute LEFT (0) -> RIGHT (2) (got %d)" % int(scene.get("active_well_idx")))
	_assert(boss.hat_pop_count >= hats_before + 1, "Ringing track-switch bell must pop Boss flying hard-hat in panic")
	var hp_pre_side: int = boss.hp
	for _f in range(120):
		await physics_frame
		if bool(scene.get("weight_dropped")):
			break
	_assert(bool(scene.get("weight_dropped")), "4t counterweight must drop after beam collapse finishes")
	_assert(int(scene.get("last_drop_well_idx")) == 2, "4t counterweight must land at rerouted RIGHT well (2)")
	_assert(bool(scene.get("last_drop_hit_boss")) and int(scene.get("last_drop_damage")) == 16, "Side 4t counterweight must hit Boss for 16 HP")
	_assert(hp_pre_side - boss.hp == 16, "Boss HP must drop by exact 16 HP from side 4t drop (%d -> %d)" % [hp_pre_side, boss.hp])
	_assert(boss.state == BossDomino.BossState.WEIGHT_SQUASHED and boss.stun_timer >= 1.9, "Boss must enter WEIGHT_SQUASHED with ~2.0s dizzy stun (got %s stun=%.2f)" % [str(boss.state), boss.stun_timer])

	# 3. 4t counterweight is explicitly UNPARRYABLE even if player presses LB inside drop zone
	scene.call("full_retry_reset")
	for _f in range(2):
		await physics_frame
	boss.state = BossDomino.BossState.DORMANT
	boss.global_position = Vector3(12.0, 0.0, 0.0)
	player.reset_for_playground(Vector3(-6.5, 0.85, 0.0))
	scene.call("set_active_well", 0)
	scene.call("cut_shear_bolt", 0, "player_whip")
	var hp_player_before: int = player.hp
	var rejected: bool = false
	for _f in range(140):
		await physics_frame
		if bool(scene.get("_weight_anim_active")) and int(scene.get("_weight_anim_phase")) == 1:
			Input.action_press(&"bell_tuck")
		if bool(scene.get("weight_dropped")):
			rejected = bool(scene.get("player_parry_rejected_by_weight"))
			break
	Input.action_release(&"bell_tuck")
	_assert(rejected, "Pressing LB under falling 4t block MUST reject parry")
	_assert(player.hp == hp_player_before - 1, "Unparryable 4t block must gently damage & shove player (1 HP, got %d -> %d)" % [hp_player_before, player.hp])

	# 4. Boss aimed rivet can break red shear bolt -> player Y reverses onto Boss's own head!
	scene.call("full_retry_reset")
	for _f in range(2):
		await physics_frame
	player.reset_for_playground(Vector3(-6.5, 0.85, 0.0))
	boss.global_position = Vector3(6.5, 0.0, 0.0)
	boss.start_shear_bolt_volley(0) # Force Boss to shoot LEFT red shear bolt (#0)
	var boss_triggered: bool = false
	for _f in range(140):
		await physics_frame
		if int(scene.get("boss_bolt_triggers_total")) >= 1:
			boss_triggered = true
			break
	_assert(boss_triggered, "Boss aimed hot rivet must break red shear bolt #0")
	_assert(int(scene.get("active_well_idx")) == 0, "Boss bolt shot must target player's well (LEFT=0)")
	boss.state = BossDomino.BossState.DORMANT
	boss.global_position = Vector3(6.5, 0.0, 0.0)
	scene.call("toggle_track_switch") # Player rings Y mid-collapse to reverse-switch onto Boss!
	_assert(int(scene.get("active_well_idx")) == 2, "Player Y reverse-switch must aim at Boss's RIGHT well (2)")
	for _f in range(120):
		await physics_frame
		if bool(scene.get("weight_dropped")):
			break
	_assert(bool(scene.get("last_drop_hit_boss")) and int(scene.get("last_drop_damage")) == 16, "Reversed Boss bolt shot must flatten Boss for 16 HP")

	# 5. D-60 reflected rivet remotely breaks far red shear bolt!
	scene.call("full_retry_reset")
	for _f in range(2):
		await physics_frame
	boss.state = BossDomino.BossState.DORMANT
	var ref_proj := EnemyProjectile.new()
	ref_proj.position = Vector3(8.5, 5.9, 0.0)
	scene.add_child(ref_proj)
	ref_proj.setup_player_reflected(Vector3.RIGHT, 17.5, 4, false, 1.35)
	for _f in range(12):
		await physics_frame
		if not bool(scene.call("get_bolt_intact", 1)):
			break
	_assert(not bool(scene.call("get_bolt_intact", 1)) and bool(scene.get("collapse_active")), "D-60 swallowed/reflected rivet must remotely break far red shear bolt #1")

	# 6. B+LB borrows piston momentum to skid Boss into well/wall for 5-6 HP + 1.1s stun
	scene.call("full_retry_reset")
	for _f in range(2):
		await physics_frame
	boss.global_position = Vector3(4.0, 0.0, 0.0)
	boss.start_piston_ram()
	_assert(boss.get_attack_weight() == &"heavy", "PISTON_RAM must have heavy attack weight")
	var hp_pre_skid: int = boss.hp
	boss.on_heavy_parried(Vector3(1.5, 0.85, 0.0), Vector3.RIGHT)
	for _f in range(60):
		await physics_frame
		if boss.skid_hit_count >= 1:
			break
	var skid_dmg: int = hp_pre_skid - boss.hp
	_assert(boss.skid_hit_count == 1 and skid_dmg >= 5 and skid_dmg <= 6, "B+LB piston skid must deal 5-6 HP (got %d)" % skid_dmg)
	_assert(boss.stun_timer >= 1.0, "B+LB piston skid must apply ~1.1s stun (got %.2f)" % boss.stun_timer)

	# 6b. RIVET_SWING light LB parry (0 energy -> 1.35s stun), RIVET_MORTAR, and STEAM_DROP low wave
	scene.call("full_retry_reset")
	_clear_inputs()
	boss.global_position = Vector3(-6.0, 0.0, 0.0)
	player.reset_for_playground(Vector3(-4.2, 0.85, 0.0))
	player.normal_energy = 0.0
	player.energy_exhausted = true
	for _f in range(2):
		await physics_frame
	boss.start_rivet_swing()
	Input.action_press(&"bell_tuck")
	await physics_frame
	Input.action_release(&"bell_tuck")
	await physics_frame
	_assert(boss.swing_parried_count >= 1 and boss.state == BossDomino.BossState.STUNNED and boss.stun_timer >= 1.2, "0-energy LB must parry RIVET_SWING for ~1.35s stun (count=%d stun=%.2f)" % [boss.swing_parried_count, boss.stun_timer])
	_assert(is_equal_approx(player.normal_energy, 100.0) and not player.energy_exhausted, "Light LB parry must refill energy")

	boss.start_rivet_mortar()
	for _f in range(60):
		await physics_frame
		if boss.mortar_shots_fired >= 1:
			break
	_assert(boss.mortar_shots_fired >= 1, "RIVET_MORTAR must launch arcing rivet")

	boss.start_steam_drop()
	var saw_wave: bool = false
	for _f in range(55):
		await physics_frame
		for p in get_nodes_in_group(&"enemy_projectiles"):
			if p is BossGroundWave:
				saw_wave = true
				break
		if saw_wave:
			break
	_assert(saw_wave, "STEAM_DROP must emit low jumpable steam waves")

	# 7. P2 unlock at 46 HP -> Center 0.0m 4t+ shaft deals 18 HP + 2.0s stun + X/J=2, B squash on stunned=3
	scene.call("full_retry_reset")
	for _f in range(2):
		await physics_frame
	boss.state = BossDomino.BossState.DORMANT
	boss.take_damage(60, Vector3.LEFT, false, true, &"test_phase")
	_assert(boss.hp == 46 and boss.phase == 2, "Boss must hard-lock at 46 HP and enter phase 2 (hp=%d phase=%d)" % [boss.hp, boss.phase])
	_assert(bool(scene.call("is_well_unlocked", 1)), "P2 must unlock center 0.0m 4t+ well")
	boss.global_position = Vector3(0.0, 0.0, 0.0)
	scene.call("set_active_well", 1)
	scene.call("cut_shear_bolt", 0, "player_whip")
	var hp_pre_center: int = boss.hp
	for _f in range(120):
		await physics_frame
		if bool(scene.get("weight_dropped")):
			break
	_assert(bool(scene.get("last_drop_hit_boss")) and int(scene.get("last_drop_damage")) == 18 and hp_pre_center - boss.hp == 18, "P2 center 4t+ counterweight must deal 18 HP (got drop=%d delta=%d)" % [int(scene.get("last_drop_damage")), hp_pre_center - boss.hp])
	_assert(boss.stun_timer >= 1.9, "P2 center 4t+ drop must dizzy-stun ~2.0s")
	var hp_pre_whip: int = boss.hp
	boss.take_damage(1, Vector3.RIGHT, false, true, &"whip")
	_assert(hp_pre_whip - boss.hp == 2, "X/J whip must deal 2 HP")
	var hp_pre_iron: int = boss.hp
	boss.take_damage(2, Vector3.DOWN, false, true, &"iron_ball")
	_assert(hp_pre_iron - boss.hp == 3, "B iron ball squash on stunned Boss must deal 3 HP")

	# 8. Victory (gentle smiling plaque), T escape preserves defeat, R full reset & time_scale == 1.0
	boss.take_damage(92, Vector3.LEFT, false, true, &"test_kill")
	_assert(boss.is_defeated and boss.permanently_defeated, "Defeating Boss must set permanently_defeated = true")
	scene.call("escape_reset")
	_assert(boss.permanently_defeated and boss.is_defeated, "T escape must NOT revive permanently defeated Boss")
	scene.call("full_retry_reset")
	for _f in range(3):
		await physics_frame
	_assert(boss.hp == 92 and boss.phase == 1 and not boss.is_defeated and not boss.permanently_defeated, "R retry must reset Boss to 92 HP P1 alive")
	_assert(bool(scene.call("get_bolt_intact", 0)) and bool(scene.call("get_bolt_intact", 1)), "R retry must restore both red shear bolts")
	_assert(not bool(scene.call("is_well_unlocked", 1)), "R retry must re-lock P2 center well")
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale must be 1.0 after reset")

	if _failures.is_empty():
		print("HAMMER SHAFT SMOKE PASS: all checks succeeded (14 brass beams + 3x4t unparryable + 2 red bolts + 0.95s Y bell + Boss rivet steal + B+LB skid 5-6 + P2 4t+ 18 HP + 92 HP + R/T)")
		quit(0)
	else:
		print("HAMMER SHAFT SMOKE FAILED (%d): %s" % [_failures.size(), str(_failures)])
		quit(1)
