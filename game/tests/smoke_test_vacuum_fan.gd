extends SceneTree

## Track B 轻量 headless 冒烟测试脚本
## 运行方式：godot --headless --path /Users/tgeng/dev/eevo/.worktrees/vacuum/game --script res://tests/smoke_test_vacuum_fan.gd

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("SMOKE FAIL: " + msg)


func _init() -> void:
	call_deferred("_run_checks")


func _release_all_inputs() -> void:
	for action in [&"move_left", &"move_right", &"move_up", &"move_down", &"jump_glide", &"iron_ball", &"bell_tuck", &"dash_jet", &"tether_magnet", &"attack", &"ultimate", &"chime"]:
		if Input.is_action_pressed(action):
			Input.action_release(action)


func _send_key(root_scene: Node, keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	ev.pressed = true
	ev.echo = false
	root_scene._unhandled_input(ev)


func _hold_glide_from_fall(player: EevoPlayer, start_pos: Vector3, start_vy: float = -2.0) -> void:
	# 先站在地面按住 jump_glide 并推进 2 帧，消耗掉 just_jump 与土狼计时，再进入下落开伞状态
	player.global_position = Vector3(-21.5, 0.62, 0.0)
	player.velocity = Vector3.ZERO
	player.normal_energy = 100.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = false
	for _i in range(2):
		await physics_frame
	Input.action_press(&"jump_glide")
	for _i in range(2):
		await physics_frame
	player.global_position = start_pos
	player.velocity = Vector3(0.0, start_vy, 0.0)


func _run_checks() -> void:
	var packed := load("res://scenes/proto_vacuum_fan.tscn") as PackedScene
	_assert(packed != null, "proto_vacuum_fan.tscn failed to load")
	if packed == null:
		quit(1)
		return

	var root_scene := packed.instantiate()
	root.add_child(root_scene)

	for _i in range(3):
		await physics_frame

	var player := root_scene.get_node_or_null("EevoPlayer") as EevoPlayer
	var bay1_zone := root_scene.get_node_or_null("Zones/Bay1Zone") as AirZone
	var bay2_zone := root_scene.get_node_or_null("Zones/Bay2Zone") as AirZone
	var bay3_zone := root_scene.get_node_or_null("Zones/Bay3Zone") as AirZone
	var air_fan := root_scene.get_node_or_null("Interactables/AirFan") as AirFan
	var air_vent := root_scene.get_node_or_null("Interactables/AirVent") as AirVent
	var blast_door := root_scene.get_node_or_null("Interactables/BlastDoor") as BlastDoor
	var boundary_right := root_scene.get_node_or_null("Geometry/OuterSpaceBoundaryRight") as StaticBody3D

	_assert(player != null, "EevoPlayer missing")
	_assert(bay1_zone != null and bay2_zone != null and bay3_zone != null, "AirZones missing")
	_assert(air_fan != null, "AirFan missing")
	_assert(air_vent != null, "AirVent missing")
	_assert(blast_door != null, "BlastDoor missing")
	_assert(boundary_right != null, "OuterSpaceBoundaryRight missing")
	_assert(get_nodes_in_group(&"star_pickups").size() == 3, "Expected 3 StarPickups")

	# 1. Bay 1 增压有空气：风扇对开伞 (GLIDE) 施加强劲上升升力
	_assert(bay1_zone.is_air_present() and air_fan.has_air, "Bay 1 should start pressurized with air")
	await _hold_glide_from_fall(player, Vector3(-14.5, 4.0, 0.0), -2.5)
	for _i in range(25):
		await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.GLIDE, "Player should be in GLIDE inside pressurized fan")
	_assert(player.velocity.y > 4.0, "Pressurized fan must lift gliding player upward (got velocity.y=%.2f)" % player.velocity.y)
	_assert(player.global_position.y > 4.8, "Player should rise inside pressurized fan (got y=%.2f)" % player.global_position.y)
	_release_all_inputs()
	await physics_frame

	# 2. 切换 Bay 1 为真空（按 1 键）：风扇停止吹风，开伞零升力按重力干脆下坠 (D-15 ④ / D-26)
	_send_key(root_scene, KEY_1)
	await physics_frame
	_assert(not bay1_zone.is_air_present() and not air_fan.has_air, "KEY_1 should switch Bay 1 to Vacuum")
	await _hold_glide_from_fall(player, Vector3(-14.5, 10.0, 0.0), -1.0)
	for _i in range(25):
		await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.GLIDE, "Player should enter GLIDE state in vacuum")
	_assert(player.velocity.y < -10.0, "Vacuum GLIDE must give ZERO lift and drop under gravity (got velocity.y=%.2f)" % player.velocity.y)
	_assert(player.global_position.y < 8.5, "Player should drop cleanly in vacuum (got y=%.2f)" % player.global_position.y)
	_release_all_inputs()
	# 切回增压有空气
	_send_key(root_scene, KEY_1)
	await physics_frame
	_assert(bay1_zone.is_air_present(), "KEY_1 again should restore Bay 1 pressurized air")

	# 3. Bay 2 失压通风口：独立黑铁球 (B / F) 堵口憋压 > 0.5，松开 B / F 后强力发射冲天 (velocity.y > 16.0)
	_assert(air_vent.is_depressurized, "AirVent should start depressurized")
	player.global_position = Vector3(3.0, 1.0, 0.0)
	player.velocity = Vector3.ZERO
	player.normal_energy = 100.0
	player.energy_exhausted = false
	for _i in range(4):
		await physics_frame
	# 先验证单独按 LB (BELL_TUCK) 不会堵口
	Input.action_press(&"bell_tuck")
	for _i in range(6):
		await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.BELL_TUCK and not air_vent.is_plugged, "Light LB BELL_TUCK must NOT plug AirVent")
	Input.action_release(&"bell_tuck")
	await physics_frame
	# 再验证按住 B/F (IRON_BALL) 正常堵口憋压与松手冲天
	Input.action_press(&"iron_ball")
	for _i in range(45):
		await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_BALL, "Single B/F should enter IRON_BALL over AirVent")
	_assert(air_vent.is_plugged, "IRON_BALL over AirVent should plug the pipe")
	_assert(air_vent.pressure > 0.5, "Plugged AirVent pressure should charge > 0.5 (got %.2f)" % air_vent.pressure)
	Input.action_release(&"iron_ball")
	await physics_frame
	_assert(player.velocity.y > 16.0, "Exiting IRON_BALL on charged AirVent must launch sky-high > 16.0 (got %.2f)" % player.velocity.y)
	for _i in range(15):
		await physics_frame
	_assert(player.global_position.y > 3.5, "Launched player should soar upward (got y=%.2f, vy=%.2f)" % [player.global_position.y, player.velocity.y])
	_release_all_inputs()
	await physics_frame

	# 4. Bay 3 船体破损漏气抽吸 & 关上双面防爆门阻断漏气、为 Bay 1/2 复压 (D-20 ⑤)
	await _hold_glide_from_fall(player, Vector3(2.5, 11.0, 0.0), -1.5)
	_send_key(root_scene, KEY_3)
	await physics_frame
	_assert(root_scene.breach_active, "KEY_3 should trigger hull breach")
	_assert(bay1_zone.breach_leaking and bay2_zone.breach_leaking, "Hull breach must leak across Bay 1 and Bay 2 while door is open")
	_assert(not bay1_zone.is_air_present(), "Bay 1 should lose air pressure during open hull breach")

	for _i in range(18):
		await physics_frame
	_assert(player.velocity.x > 6.5, "Breach suction must drag gliding player strongly rightward (got vx=%.2f)" % player.velocity.x)
	_assert(player.global_position.x > 3.8, "Breach suction should pull player rightward toward breach (got x=%.2f)" % player.global_position.x)
	_release_all_inputs()

	# 5. 双面防爆门开关检查（左右两侧都可按 E 互动，绝不反锁 D-05！）
	# 先站在门左侧（舱内）按 E 关闭防爆门 -> 立即停止漏气并复压 Bay 1 & Bay 2
	player.global_position = blast_door.get_left_switch_world_pos()
	player.velocity = Vector3.ZERO
	for _i in range(3):
		await physics_frame
	_assert(blast_door.is_player_near_left(player), "Player near left switch should be detected")
	_send_key(root_scene, KEY_E)
	await physics_frame
	_assert(blast_door.is_closed, "Pressing E at left switch should close BlastDoor")
	_assert(not bay1_zone.breach_leaking and not bay2_zone.breach_leaking, "Closing BlastDoor must stop leak in Bay 1 and Bay 2")
	_assert(bay1_zone.is_air_present() and bay2_zone.is_air_present(), "Closing BlastDoor must repressurize Bay 1 and Bay 2")
	_assert(air_fan.has_air, "AirFan must regain air lift once BlastDoor seals leak")

	# 再验证门右侧（太空侧）开关同样可用：先打开门模拟在门外，再关再开，绝不软锁！
	_send_key(root_scene, KEY_E)
	await physics_frame
	_assert(not blast_door.is_closed, "Pressing E at left switch again should reopen BlastDoor")
	player.global_position = blast_door.get_right_switch_world_pos()
	player.velocity = Vector3.ZERO
	for _i in range(3):
		await physics_frame
	_assert(blast_door.is_player_near_right(player), "Player near right switch should be detected")
	_send_key(root_scene, KEY_E)
	await physics_frame
	_assert(blast_door.is_closed, "Pressing E at right switch must close BlastDoor")
	_send_key(root_scene, KEY_E)
	await physics_frame
	_assert(not blast_door.is_closed, "Pressing E at right switch must also reopen BlastDoor (no missables D-05)")

	# 6. D-26 外太空硬边界检查：全力向右侧冲刺/喷气绝不会飞出 max_x
	player.global_position = Vector3(28.2, 2.0, 0.0)
	player.velocity = Vector3.ZERO
	player.normal_energy = 100.0
	await physics_frame
	Input.action_press(&"move_right")
	Input.action_press(&"dash_jet")
	for _i in range(25):
		await physics_frame
	_assert(player.global_position.x <= 29.6, "D-26 outer-space hard boundary must block player from exiting max_x (got x=%.2f)" % player.global_position.x)
	_release_all_inputs()

	if _failures.is_empty():
		print("SMOKE TEST VACUUM FAN PASSED: all assertions green!")
		quit(0)
	else:
		printerr("SMOKE TEST VACUUM FAN FAILED (%d errors)" % _failures.size())
		quit(1)
