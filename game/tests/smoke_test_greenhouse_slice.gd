extends SceneTree

## 「翡翠温室（Emerald Greenhouse）」垂直切片 Headless 冒烟测试
## 运行方式：
## godot --headless --path /Users/tgeng/dev/eevo/.worktrees/greenhouse/game --script res://tests/smoke_test_greenhouse_slice.gd

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("GREENHOUSE SMOKE FAIL: " + msg)


func _init() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	var packed := load("res://scenes/proto_greenhouse_slice.tscn") as PackedScene
	_assert(packed != null, "proto_greenhouse_slice.tscn failed to load")
	if packed == null:
		quit(1)
		return

	var root_scene := packed.instantiate()
	root.add_child(root_scene)

	# 等 3 帧让 _ready 与物理世界就绪
	for _i in range(3):
		await physics_frame

	# 1. 核心节点存在性与类型检查
	var player := root_scene.get_node_or_null("EevoPlayer") as EevoPlayer
	var audio := root_scene.get_node_or_null("AudioChime") as AudioChime
	var cam := root_scene.get_node_or_null("Camera3D") as Camera3D
	var slice_key := root_scene.get_node_or_null("Interactables/SliceKey") as SliceKey
	var slice_gate := root_scene.get_node_or_null("Interactables/SliceGate") as SliceGate
	var victory_trigger := root_scene.get_node_or_null("Interactables/VictoryTrigger") as Area3D
	var chime_plat := root_scene.get_node_or_null("Interactables/ChimePlatform") as ChimePlatform
	var brittle := root_scene.get_node_or_null("Geometry/BrittleWall") as WallSurface
	var orange := root_scene.get_node_or_null("Geometry/OrangeBounceWall") as WallSurface
	var magnet_ceil := root_scene.get_node_or_null("Geometry/MagnetCeiling") as WallSurface
	var save_bell := root_scene.get_node_or_null("Interactables/SaveBellEntry") as SaveBell
	var enemy := root_scene.get_node_or_null("TestEnemy") as TestEnemy
	var spikes := root_scene.get_node_or_null("Interactables/SpikeHazard") as SpikeHazard
	var curb_left := root_scene.get_node_or_null("Geometry/CombatCurbLeft") as WallSurface
	var curb_right := root_scene.get_node_or_null("Geometry/CombatCurbRight") as WallSurface

	_assert(player != null, "EevoPlayer missing")
	_assert(audio != null, "AudioChime missing")
	_assert(cam != null, "Camera3D missing")
	_assert(slice_key != null, "SliceKey missing")
	_assert(slice_gate != null, "SliceGate missing")
	_assert(victory_trigger != null, "VictoryTrigger missing")
	_assert(chime_plat != null, "ChimePlatform missing")
	_assert(brittle != null and brittle.surface_kind == WallSurface.SurfaceKind.BRITTLE, "BrittleWall missing or wrong kind")
	_assert(orange != null and orange.surface_kind == WallSurface.SurfaceKind.ORANGE_BOUNCE, "OrangeBounceWall missing or wrong kind")
	_assert(magnet_ceil != null and magnet_ceil.surface_kind == WallSurface.SurfaceKind.MAGNETIC and magnet_ceil.is_magnetic, "MagnetCeiling missing or not magnetic")
	_assert(save_bell != null, "SaveBellEntry missing")
	_assert(enemy != null, "TestEnemy missing")
	_assert(spikes != null, "SpikeHazard missing")
	_assert(get_nodes_in_group(&"star_pickups").size() == 2, "Expected exactly 2 StarPickups")
	_assert(get_nodes_in_group(&"save_bells").size() >= 1, "Expected at least 1 SaveBell")

	if _failures.size() > 0:
		await _finish_and_quit(root_scene)
		return

	# 2. 验证 D-40 战斗区安全挡边（护栏结构 + 实机物理防滚落验证）
	_assert(curb_left != null and curb_right != null, "D-40 safety curbs (CombatCurbLeft / CombatCurbRight) missing")
	_assert(get_nodes_in_group(&"d40_safety_curbs").size() >= 2, "Expected at least 2 nodes in d40_safety_curbs group")
	if curb_left != null and curb_right != null:
		_assert(curb_left.global_position.x < enemy.patrol_left_x, "CombatCurbLeft must flank left side of enemy patrol")
		_assert(curb_right.global_position.x > enemy.patrol_right_x, "CombatCurbRight must flank right side of enemy patrol")
		_assert(curb_left.global_position.y > 4.2 and curb_right.global_position.y > 4.2, "D-40 curbs must rise above combat floor (Y=4.2)")
		_assert(enemy.global_position.distance_to(spikes.global_position) > 15.0, "SpikeHazard must be far away from combat zone (D-40)")

		# 实机物理：以黑铁球高速向右滚向 CombatCurbRight，确认挡边稳稳接住不会滚出去
		player.reset_for_playground(Vector3(4.0, 5.1, 0.0))
		player.normal_energy = 100.0
		player._enter_iron_ball()
		player.velocity = Vector3(13.0, 0.0, 0.0)
		for _f in range(25):
			await physics_frame
		_assert(player.global_position.x < curb_right.global_position.x, "D-40 CombatCurbRight must stop rolling iron ball from leaving combat terrace")
		_assert(player.global_position.y >= 4.2, "Iron ball must stay on combat terrace above Y=4.2")
		player._exit_iron_ball()

	# 3. 验证 ChimePlatform 响应 Y/K 敲钟 (0 耗蓝) 与 LB 哑钟掐停
	var energy_before_chime: float = player.normal_energy
	player.is_chiming = true
	player._chime_timer = 2.6
	player.chime_started.emit()
	_assert(is_equal_approx(player.normal_energy, energy_before_chime), "Chime should cost 0 energy")
	_assert(chime_plat.is_moving, "ChimePlatform should start moving on Y/K chime")
	var plat_pos0: Vector3 = chime_plat.position
	await physics_frame
	await physics_frame
	_assert(chime_plat.position.distance_to(plat_pos0) > 0.01, "ChimePlatform should advance when active")
	player.stop_chime(true)
	_assert(not chime_plat.is_moving, "ChimePlatform should freeze immediately on LB mute chime")

	# 4. 验证 B+RB 喷气碎穿 BrittleWall + OrangeBounceWall 弹性反弹 + RT/U 磁吸墙拐向
	player.reset_for_playground(Vector3(10.8, 5.1, 0.0))
	player.normal_energy = 100.0
	Input.action_press(&"move_right")
	Input.action_press(&"iron_ball")
	Input.action_press(&"dash_jet")
	var shattered_brittle: bool = false
	for _f in range(25):
		await physics_frame
		if brittle.is_broken:
			shattered_brittle = true
			break
	Input.action_release(&"dash_jet")
	Input.action_release(&"iron_ball")
	Input.action_release(&"move_right")
	await physics_frame
	_assert(shattered_brittle, "B+RB jet must shatter BrittleWall in Zone 3")

	player.current_state = EevoPlayer.MoveState.IRON_BALL
	var bounce_res: bool = player._resolve_single_collision(orange, Vector3(0.98, 0.15, 0.0), orange.global_position, Vector3(-12.0, -3.0, 0.0), 0.0)
	_assert(bounce_res and player.velocity.length() >= orange.bounce_speed_min - 0.1, "OrangeBounceWall must elastically bounce iron ball")

	player.reset_for_playground(Vector3(28.9, 15.2, 0.0))
	player.normal_energy = 100.0
	Input.action_press(&"tether_magnet")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.MAGNET, "Holding RT/U near MagnetWall must enter MAGNET state")
	Input.action_release(&"tether_magnet")
	await physics_frame

	# 5. 验证拾取 SliceKey -> has_key == true 且解锁 SliceGate（禁用门碰撞并播放开启动画）
	var gate_col := slice_gate.get_node_or_null("CollisionShape3D") as CollisionShape3D
	var key_label := root_scene.get_node_or_null("HUD/TopLeft/Panel/VBox/MetaRow/KeyLabel") as Label
	_assert(gate_col != null and not gate_col.disabled, "SliceGate collider should start enabled before key pickup")
	_assert(not slice_gate.is_open, "SliceGate should start closed")
	_assert(not bool(root_scene.get("has_key")), "has_key should start false")

	slice_key.collect()
	await physics_frame
	await physics_frame

	_assert(slice_key.is_collected, "SliceKey should be marked collected")
	_assert(bool(root_scene.get("has_key")), "Picking up SliceKey must set has_key = true")
	_assert(slice_gate.is_open, "Picking up SliceKey must open SliceGate")
	_assert(gate_col.disabled, "SliceGate CollisionShape3D must be disabled when unlocked")
	_assert(key_label != null and key_label.text.contains("已获得"), "HUD KeyLabel should update to 已获得")

	# 6. 验证收集两颗金星 + 进入 VictoryTrigger 完成切片 (slice_completed == true)
	var star1 := root_scene.get_node_or_null("Interactables/StarAlcove") as StarPickup
	var star2 := root_scene.get_node_or_null("Interactables/StarCanopy") as StarPickup
	star1.collected.emit(star1.star_id)
	star2.collected.emit(star2.star_id)
	var stars_dict: Dictionary = root_scene.get("collected_stars")
	_assert(stars_dict.size() == 2, "Should record 2 collected stars")

	_assert(not bool(root_scene.get("slice_completed")), "slice_completed should be false before entering VictoryTrigger")
	player.global_position = victory_trigger.global_position
	player.velocity = Vector3.ZERO
	for _j in range(4):
		await physics_frame

	var victory_overlay := root_scene.get_node_or_null("HUD/VictoryOverlay") as Control
	_assert(bool(root_scene.get("slice_completed")), "Entering VictoryTrigger after gate unlocks must set slice_completed = true")
	_assert(victory_overlay != null and victory_overlay.visible, "VictoryOverlay should become visible on completion")

	# 7. 验证 R 重置可干净复位整张切片
	root_scene.call("_reset_slice")
	await physics_frame
	_assert(not bool(root_scene.get("has_key")), "Reset should clear has_key")
	_assert(not bool(root_scene.get("slice_completed")), "Reset should clear slice_completed")
	_assert(not slice_gate.is_open and not gate_col.disabled, "Reset should close SliceGate and re-enable collider")
	_assert(not slice_key.is_collected, "Reset should restore SliceKey")
	_assert(victory_overlay != null and not victory_overlay.visible, "Reset should hide VictoryOverlay")

	await _finish_and_quit(root_scene)


func _finish_and_quit(root_scene: Node) -> void:
	Engine.time_scale = 1.0
	await create_timer(0.15, true, false, true).timeout
	if is_instance_valid(root_scene):
		root_scene.queue_free()
	await process_frame
	if _failures.is_empty():
		print("GREENHOUSE SMOKE PASS: all checks succeeded!")
		quit(0)
	else:
		print("GREENHOUSE SMOKE FAILED (%d issues):" % _failures.size())
		for f in _failures:
			print(" - " + f)
		quit(1)
