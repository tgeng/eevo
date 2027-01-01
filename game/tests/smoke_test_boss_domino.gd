extends SceneTree

## W-3「千骨牌督工（实时多米诺百连倒 · F11）」Headless 冒烟测试
## 运行方式：
## /opt/homebrew/bin/godot --headless --path /Users/tgeng/dev/eevo/.worktrees/wt-domino/game --script res://tests/smoke_test_boss_domino.gd

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("DOMINO SMOKE FAIL: " + msg)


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
	_assert(player != null and boss != null and audio != null and cam != null and esc != null, "Core W-3 nodes missing")
	_assert(not ((boss as Node) is TestEnemy), "BossDomino must NOT extend TestEnemy")
	_assert(boss.max_hp == 84 and BossDomino.PHASE_2_THRESHOLD == 42, "BossDomino MAX_HP must be 84 (42+42)")
	_assert(esc.position.distance_to(Vector3(-16.6, 16.5, 0.0)) < 0.05, "D-72 EscapeZone must sit at (-16.6, 16.5)")

	# 1. SOLID(0) 四周 1.5m 厚墙 + 36m×20m + 零 BRITTLE 承重墙 + 零尖刺 + 零 RigidBody3D
	for wname in ["Floor", "Ceiling", "LeftWall", "RightWall"]:
		var ws := scene.get_node_or_null("Arena/" + wname) as WallSurface
		_assert(ws != null and ws.surface_kind == WallSurface.SurfaceKind.SOLID, wname + " must be SOLID(0)")
		var col := scene.get_node_or_null("Arena/" + wname + "/CollisionShape3D") as CollisionShape3D
		_assert(col != null and col.shape is BoxShape3D, wname + " collider missing")
		var bs := (col.shape as BoxShape3D).size
		if wname == "Floor" or wname == "Ceiling":
			_assert(bs.x >= 36.0 and bs.y >= 1.5, wname + " must be >= 36m wide & >= 1.5m thick (got %s)" % str(bs))
		else:
			_assert(bs.y >= 20.0 and bs.x >= 1.5, wname + " must be >= 20m tall & >= 1.5m thick (got %s)" % str(bs))
	var brittle_walls: Array[String] = []
	_find_brittle_walls(scene, brittle_walls)
	_assert(brittle_walls.is_empty(), "Must have ZERO BRITTLE walls (found %s)" % str(brittle_walls))
	_assert(get_nodes_in_group(&"spike_hazards").is_empty(), "Must have ZERO spike hazards")
	var rigids: Array[String] = []
	_find_rigid_bodies(scene, rigids)
	_assert(rigids.is_empty(), "Dominoes must NEVER use RigidBody3D (found %s)" % str(rigids))

	# 2. 确定性骨牌数量 >= 96 + 4 吨锚牌 + 开局缺口 4~6 处
	var domino_count: int = int(scene.call("get_domino_count"))
	_assert(domino_count >= 96, "Must have >= 96 deterministic dominoes (got %d)" % domino_count)
	_assert(scene.get_node_or_null("DominoSystem/FourTonAnchor") != null, "4-ton anchor node missing")
	var init_gaps: int = int(scene.call("get_gap_count"))
	_assert(init_gaps >= 4 and init_gaps <= 6, "Opening gap count must be in 4~6 (got %d)" % init_gaps)

	# 3. 缺口未补齐 → 连锁准确停在缺口处，绝不掉落 4 吨锚牌！
	boss.state = BossDomino.BossState.DORMANT
	scene.call("repair_all_gaps")
	scene.call("set_diverters", -1)
	scene.call("set_domino_gap", 70, true) # 下左攻击轨中段设置 1 处缺口
	var launched_gap: bool = bool(scene.call("trigger_domino_cascade", "gap_test"))
	_assert(launched_gap, "Cascade must launch even with gap so player sees break point")
	for _f in range(220):
		await physics_frame
		if int(scene.get("cascade_broken_at")) >= 0 and not bool(scene.get("cascade_active")):
			break
	_assert(int(scene.get("cascade_broken_at")) == 70, "Cascade must break accurately at gap #70 (got %d)" % int(scene.get("cascade_broken_at")))
	_assert(int(scene.call("get_domino_state", 69)) >= 2, "Domino #69 right before gap must have fallen")
	_assert(int(scene.call("get_domino_state", 71)) == 0, "Domino #71 after gap must remain STANDING")
	_assert(not bool(scene.get("anchor_dropped")), "4-ton anchor MUST NOT drop when cascade breaks at gap")
	_assert(float(scene.get("domino_reset_timer")) > 0.0, "Broken wave must arm 4.5s auto-reset timer")

	# 4. X/J 拍立补齐缺口 + X/J 抽 Boss 本体造成 2 HP！
	scene.call("force_reset_dominos", false)
	scene.call("set_domino_gap", 70, true)
	player.reset_for_playground(Vector3(-12.8, 0.85, 0.0)) # 位于 #70 (x≈-12.0, y=0) 左侧
	player.facing = 1.0
	for _f in range(3):
		await physics_frame
	Input.action_press(&"attack")
	await physics_frame
	Input.action_release(&"attack")
	for _f in range(2):
		await physics_frame
	_assert(int(scene.call("get_domino_state", 70)) == 0, "X/J whip near gap #70 must repair it to STANDING")

	# X/J 抽 Boss 本体 → 2 HP
	boss.force_retry_reset()
	boss.state = BossDomino.BossState.DORMANT
	var hp_before_whip: int = boss.hp
	var whipped: bool = boss.take_damage(1, Vector3.RIGHT, false, true, &"whip")
	_assert(whipped and boss.hp == hp_before_whip - 2, "X/J whip on Boss must deal 2 HP (%d -> %d)" % [hp_before_whip, boss.hp])

	# 5. Y 敲钟（0 耗蓝）实时切换黄铜道闸左右改向！
	scene.call("set_diverters", -1)
	player.normal_energy = 50.0
	player._energy_regen_delay = 0.5 # 屏蔽静止回能干扰，精确核验 0 耗蓝
	Input.action_press(&"chime")
	await physics_frame
	Input.action_release(&"chime")
	await physics_frame
	_assert(int(scene.call("get_diverter_dir", 0)) == 1 and int(scene.call("get_diverter_dir", 1)) == 1, "Y chime must flip both diverters LEFT -> RIGHT (got %d, %d)" % [int(scene.call("get_diverter_dir", 0)), int(scene.call("get_diverter_dir", 1))])
	_assert(is_equal_approx(player.normal_energy, 50.0), "Y diverter switch must cost 0 energy (got %.3f)" % player.normal_energy)
	player.stop_chime(false)

	# 6a. 道闸指错半场（指左，Boss 在右）：砸空无惩罚 + 自动武装重立！
	scene.call("force_reset_dominos", false)
	scene.call("set_diverters", -1)
	boss.force_retry_reset()
	boss.state = BossDomino.BossState.DORMANT
	boss.global_position = Vector3(8.5, 0.0, 0.0)
	var hp_miss_start: int = boss.hp
	scene.call("trigger_domino_cascade", "miss_test")
	for _f in range(280):
		await physics_frame
		if bool(scene.get("anchor_dropped")) and not bool(scene.get("_anchor_anim_active")) and int(scene.get("anchor_last_side")) != 0:
			break
		if bool(scene.get("anchor_dropped")) and int(scene.get("_anchor_anim_phase")) >= 2:
			break
	_assert(bool(scene.get("anchor_dropped")), "Full LEFT cascade must drop 4-ton anchor")
	_assert(int(scene.get("anchor_last_side")) == -1, "Anchor must land on LEFT (-1) side")
	_assert(not bool(scene.get("anchor_last_hit_boss")), "Anchor on LEFT must miss Boss standing on RIGHT")
	_assert(boss.hp == hp_miss_start, "Missed anchor must deal 0 dmg to Boss")

	# 6b. 道闸指对半场（指右，Boss 在右）：4 吨锚牌正面砸扁 Boss 18 HP + 2.2s 震晕！
	scene.call("force_reset_dominos", false)
	scene.call("set_diverters", 1)
	boss.force_retry_reset()
	boss.state = BossDomino.BossState.DORMANT
	boss.global_position = Vector3(8.5, 0.0, 0.0)
	var hp_pre_anchor: int = boss.hp
	var hit_captured: bool = false
	scene.call("trigger_domino_cascade", "hit_test")
	for _f in range(280):
		await physics_frame
		if bool(scene.get("anchor_last_hit_boss")):
			hit_captured = true
			break
	_assert(hit_captured, "RIGHT cascade with all gaps fixed must slam Boss with 4-ton anchor")
	_assert(int(scene.get("anchor_last_side")) == 1, "Anchor must land on RIGHT (+1) side")
	_assert(int(scene.get("anchor_last_damage")) == 18, "4-ton anchor must record 18 HP slam damage")
	_assert(boss.anchor_hit_count == 1, "Boss anchor_hit_count must increment")
	_assert(boss.state == BossDomino.BossState.ANCHOR_SQUASHED and boss.stun_timer >= 2.0, "Boss must enter ANCHOR_SQUASHED with stun >= 2.0s (got state=%s stun=%.2f)" % [str(boss.state), boss.stun_timer])
	# 考虑下层顺带擦砸最多 2×2=4 HP，总扣血应在 [18, 22] 区间
	var total_drop: int = hp_pre_anchor - boss.hp
	_assert(total_drop >= 18 and total_drop <= 22, "Boss total HP drop from full cascade must be 18..22 (got %d)" % total_drop)

	# 7. Boss 挥锤砸塌 2 块骨牌 vs 0 耗蓝轻 LB 弹反保牌震晕！
	scene.call("force_reset_dominos", false)
	boss.force_retry_reset()
	boss.global_position = Vector3(-8.0, 0.0, 0.0)
	boss.start_hammer_telegraph()
	var gaps_before_smash: int = int(scene.call("get_gap_count"))
	for _f in range(60):
		await physics_frame
		if boss.hammer_knock_count >= 1:
			break
	_assert(int(scene.call("get_gap_count")) == gaps_before_smash + 2, "Unparried boss hammer must knock 2 dominos into GAP (got %d)" % int(scene.call("get_gap_count")))

	# 0 耗蓝轻 LB 弹反保牌！
	scene.call("force_reset_dominos", false)
	_clear_inputs()
	boss.force_retry_reset()
	boss.global_position = Vector3(-6.0, 0.0, 0.0)
	player.reset_for_playground(Vector3(-4.2, 0.85, 0.0))
	player.normal_energy = 0.0
	player.energy_exhausted = true
	for _f in range(2):
		await physics_frame
	boss.start_hammer_telegraph()
	Input.action_press(&"bell_tuck")
	await physics_frame
	Input.action_release(&"bell_tuck")
	await physics_frame
	_assert(boss.hammer_saved_count >= 1 and boss.state == BossDomino.BossState.STUNNED and boss.stun_timer >= 1.1, "0-energy light LB must parry hammer & save dominos (saved=%d state=%s stun=%.2f)" % [boss.hammer_saved_count, str(boss.state), boss.stun_timer])
	_assert(int(scene.call("get_gap_count")) == 0, "Parried hammer must knock 0 dominos")
	_assert(is_equal_approx(player.normal_energy, 100.0) and not player.energy_exhausted, "Light LB parry must refill energy")

	# 8. B+LB 重钟弹反轰撞首牌发射器 + 木钉弹 can_swallow=true (D-60)
	scene.call("force_reset_dominos", false)
	boss.force_retry_reset()
	boss.global_position = Vector3(5.0, 0.0, 0.0)
	boss.start_charge_telegraph()
	_assert(boss.get_attack_weight() == &"heavy", "SHOULDER_CHARGE must be heavy attack weight")
	boss.on_heavy_parried(Vector3(3.5, 0.85, 0.0), Vector3.LEFT)
	for _f in range(30):
		await physics_frame
		if bool(scene.get("cascade_active")):
			break
	_assert(bool(scene.get("cascade_active")) or int(scene.get("total_cascades_launched")) > 0, "Heavy-parried boss hurtling through center starter must ignite cascade")

	scene.call("force_reset_dominos", false)
	boss.force_retry_reset()
	boss.global_position = Vector3(8.0, 0.0, 0.0)
	boss.start_nail_telegraph()
	var saw_nail: bool = false
	for _f in range(60):
		await physics_frame
		for p in get_nodes_in_group(&"enemy_projectiles"):
			if p is EnemyProjectile and bool((p as EnemyProjectile).can_swallow):
				saw_nail = true
				break
		if saw_nail:
			break
	_assert(saw_nail, "NAIL_BARRAGE must spawn swallowable EnemyProjectile (D-60)")

	# 9. permanently_defeated + T 退门不复活 + R 重打全复位 + Engine.time_scale 归 1.0
	boss.force_retry_reset()
	boss.take_damage(84, Vector3.LEFT, false, true, &"test_kill")
	boss.take_damage(84, Vector3.LEFT, false, true, &"test_kill") # 过硬锁 42 HP 再击杀
	_assert(boss.is_defeated and boss.permanently_defeated, "Defeating boss must set permanently_defeated = true")
	scene.call("escape_reset")
	_assert(boss.permanently_defeated and boss.is_defeated, "T escape must NOT revive permanently defeated boss")
	scene.call("full_retry_reset")
	for _f in range(3):
		await physics_frame
	_assert(boss.hp == 84 and not boss.permanently_defeated and not boss.is_defeated, "R retry must reset boss to 84 HP alive")
	_assert(int(scene.call("get_gap_count")) == 5, "R retry must restore opening 5 gaps")
	_assert(int(scene.call("get_diverter_dir", 0)) == -1, "R retry must reset diverters to LEFT (-1)")
	_assert(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale must be 1.0 after reset")

	if _failures.is_empty():
		print("DOMINO SMOKE PASS: all checks succeeded (96 dominos + 4t anchor + diverters + gaps + Boss 84 HP + parry + R/T)")
		quit(0)
	else:
		print("DOMINO SMOKE FAILED (%d): %s" % [_failures.size(), str(_failures)])
		quit(1)
