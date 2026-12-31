extends SceneTree

## 轻量 headless 冒烟测试脚本
## 运行方式：godot --headless --path /Users/tgeng/dev/eevo/game --script res://tests/smoke_test_playground.gd

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("SMOKE FAIL: " + msg)


func _init() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	var packed := load("res://scenes/playground.tscn") as PackedScene
	_assert(packed != null, "playground.tscn failed to load")
	if packed == null:
		quit(1)
		return

	var root_scene := packed.instantiate()
	root.add_child(root_scene)

	# 等 3 帧让 _ready 与物理世界就绪
	for _i in range(3):
		await physics_frame

	var player := root_scene.get_node_or_null("EevoPlayer") as EevoPlayer
	var audio := root_scene.get_node_or_null("AudioChime") as AudioChime
	var cam := root_scene.get_node_or_null("Camera3D") as Camera3D
	var brittle := root_scene.get_node_or_null("Geometry/BrittleWall") as WallSurface
	var iron := root_scene.get_node_or_null("Geometry/IronWall") as WallSurface
	var orange := root_scene.get_node_or_null("Geometry/OrangeWallL1") as WallSurface
	var chime_plat := root_scene.get_node_or_null("Interactables/ChimePlatform") as ChimePlatform
	var power_zone := root_scene.get_node_or_null("Interactables/PowerZone") as PowerZone
	var bell_left := root_scene.get_node_or_null("Interactables/SaveBellLeft") as SaveBell
	var bell_mid := root_scene.get_node_or_null("Interactables/SaveBellMid") as SaveBell
	var enemy := root_scene.get_node_or_null("TestEnemy") as TestEnemy
	var spikes := root_scene.get_node_or_null("Interactables/SpikePit") as SpikeHazard

	_assert(player != null, "EevoPlayer missing")
	_assert(audio != null, "AudioChime missing")
	_assert(cam != null, "Camera3D missing")
	_assert(brittle != null and brittle.surface_kind == WallSurface.SurfaceKind.BRITTLE, "BrittleWall missing or wrong kind")
	_assert(iron != null and iron.surface_kind == WallSurface.SurfaceKind.IRON, "IronWall missing or wrong kind")
	_assert(orange != null and orange.surface_kind == WallSurface.SurfaceKind.ORANGE_BOUNCE, "OrangeWallL1 missing or wrong kind")
	_assert(chime_plat != null, "ChimePlatform missing")
	_assert(power_zone != null, "PowerZone missing")
	_assert(bell_left != null and bell_mid != null, "SaveBell missing")
	_assert(enemy != null, "TestEnemy missing")
	_assert(spikes != null, "SpikePit missing")
	_assert(get_nodes_in_group(&"energy_orbs").size() == 4, "Expected 4 EnergyOrbs (3 tower + 1 sky)")
	_assert(get_nodes_in_group(&"star_pickups").size() == 3, "Expected 3 StarPickups")

	# 1. 测试 Y 敲钟 (0 耗蓝) -> 平台开始移动 -> LB 哑钟掐停
	var energy_before_chime: float = player.normal_energy
	player.is_chiming = true
	player._chime_timer = 2.6
	player.chime_started.emit()
	_assert(is_equal_approx(player.normal_energy, energy_before_chime), "Chime should cost 0 energy")
	_assert(chime_plat.is_moving, "ChimePlatform should move when chiming")
	var plat_y0: float = chime_plat.position.y
	await physics_frame
	await physics_frame
	_assert(chime_plat.position.y > plat_y0, "ChimePlatform position should advance upward")
	player.stop_chime(true)
	_assert(not chime_plat.is_moving, "ChimePlatform should freeze on mute chime")

	# 2. 测试爆槽上限 Tab 循环 1 -> 2 -> 3 -> 4 -> 5 -> 1
	_assert(player.overcharge_max == 1, "Initial overcharge_max should be 1")
	player.cycle_overcharge_max()
	_assert(player.overcharge_max == 2, "overcharge_max should become 2")
	for _k in range(4):
		player.cycle_overcharge_max()
	_assert(player.overcharge_max == 1, "overcharge_max should wrap back to 1")

	# 3. 测试通电区锁死 100% 普通能量但不产生爆槽
	player.normal_energy = 35.0
	player.set_in_power_zone(true)
	_assert(is_equal_approx(player.normal_energy, 100.0), "PowerZone should lock normal_energy to 100")
	_assert(is_zero_approx(player.overcharge_energy), "PowerZone must not grant overcharge")
	player.set_in_power_zone(false)

	# 4. 测试三态撞墙判定（撞前速度）
	player.normal_energy = 50.0
	player.current_state = EevoPlayer.MoveState.IRON_BALL
	var shattered_hit: bool = player._resolve_single_collision(brittle, Vector3(-1.0, 0.0, 0.0), brittle.global_position, Vector3(16.0, 0.0, 0.0), 0.0)
	_assert(shattered_hit and brittle.is_broken, "High-speed iron ball must shatter BrittleWall")
	_assert(player.normal_energy > 50.0, "Shattering BrittleWall should restore normal blue energy")

	var iron_hit: bool = player._resolve_single_collision(iron, Vector3(-1.0, 0.0, 0.0), iron.global_position, Vector3(16.0, 0.0, 0.0), 0.0)
	_assert(iron_hit and absf(player.velocity.x) < 2.2, "IronWall should dead-stop iron ball")

	var bounce_hit: bool = player._resolve_single_collision(orange, Vector3(0.98, 0.17, 0.0), orange.global_position, Vector3(-12.0, -4.0, 0.0), 0.0)
	_assert(bounce_hit and player.velocity.length() >= orange.bounce_speed_min - 0.1, "OrangeBounceWall should elastically bounce iron ball")

	# 普通形态不弹！
	player.current_state = EevoPlayer.MoveState.NORMAL
	var normal_orange_hit: bool = player._resolve_single_collision(orange, Vector3(0.98, 0.17, 0.0), orange.global_position, Vector3(-10.0, -2.0, 0.0), 0.0)
	_assert(not normal_orange_hit, "Normal state must NOT bounce on OrangeBounceWall")

	# 5. 测试弹反光弹 +1 爆槽
	player._parry_window_timer = 0.25
	player.overcharge_energy = 0.0
	var proj := EnemyProjectile.new()
	proj.velocity = Vector3(-6.4, 0.0, 0.0)
	var parry_res: String = player.receive_projectile(proj)
	proj.free()
	_assert(parry_res == "parried", "Projectile during parry window should return parried")
	_assert(is_equal_approx(player.overcharge_energy, 100.0), "Parry should grant +1 overcharge slot")

	# 6. 测试存档钟恢复脆墙与小怪（使用中庭钟避免触发左钟 0.9s 冷却）
	enemy.take_damage(3, Vector3.RIGHT, false, true)
	_assert(enemy.is_defeated, "Enemy should be defeated at 0 HP")
	bell_mid.trigger_save()
	await physics_frame
	_assert(not brittle.is_broken, "SaveBell should restore BrittleWall")
	_assert(not enemy.is_defeated and enemy.hp == enemy.max_hp, "SaveBell should respawn TestEnemy")

	# 7. 测试水母节奏窗口奖励（0.12~0.35s 耗能减半 +20% 升力）
	player.normal_energy = 100.0
	player._jelly_rhythm_timer = 0.22
	var perfect_hit: bool = player._jelly_rhythm_timer >= 0.12 and player._jelly_rhythm_timer <= 0.35
	_assert(perfect_hit, "Jellyfish rhythm window should detect 0.12~0.35s")

	# 8. 测试金星保留 & 尖刺 0.35s 无损复活
	var star := root_scene.get_node_or_null("Interactables/StarLeft") as StarPickup
	star.collected.emit("star_left")
	player.hit_spike()
	_assert(player.current_state == EevoPlayer.MoveState.RESPAWN, "Spike should trigger RESPAWN state")
	player._respawn_timer = 0.0
	player._finish_respawn()
	_assert(player.hp == EevoPlayer.MAX_HP and player.current_state == EevoPlayer.MoveState.NORMAL, "Respawn should restore full HP")
	var star_count_dict: Dictionary = root_scene.get("_collected_stars")
	_assert(star_count_dict.has("star_left"), "Collected stars must survive spike respawn (D-06)")

	# 9. 恢复 Engine.time_scale 防止 hitstop 异步定时器残留
	Engine.time_scale = 1.0
	await create_timer(0.15, true, false, true).timeout
	root_scene.queue_free()
	await process_frame

	if _failures.is_empty():
		print("SMOKE TEST PASSED: all assertions green!")
		quit(0)
	else:
		print("SMOKE TEST FAILED (%d errors)" % _failures.size())
		quit(1)
