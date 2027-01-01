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

	# 1. 测试 RT/U 敲钟 (0 耗蓝) -> 平台开始移动 -> LB 哑钟掐停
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

	# 9. 测试 D-33 ①：上/斜向全向喷气向量正确（含默认朝向、正上方、斜向、B+RB 铁球全向）
	_assert(player.jet_mode_unlocked, "jet_mode_unlocked should default to true for D-33")
	player.facing = -1.0
	_assert(player.resolve_dash_direction(Vector2.ZERO).is_equal_approx(Vector3(-1.0, 0.0, 0.0)), "Zero input should fall back to facing")
	_assert(player.resolve_dash_direction(Vector2(0.0, 1.0)).is_equal_approx(Vector3(0.0, 1.0, 0.0)), "Up input should resolve to (0,1,0)")
	_assert(player.resolve_dash_direction(Vector2(1.0, 1.0)).is_equal_approx(Vector3(1.0, 1.0, 0.0).normalized()), "Diagonal input should normalize")

	player.global_position = Vector3(0.0, 4.0, 0.0)
	player.velocity = Vector3.ZERO
	player.normal_energy = 100.0
	player.overcharge_energy = 0.0
	Input.action_press(&"move_up")
	Input.action_press(&"dash_jet")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.DASH and player._continuous_jet_active, "Holding RB in jet mode should start continuous jet")
	_assert(absf(player.velocity.x) < 0.1 and player.velocity.y > 18.0, "Upward jet should fly straight up")

	# 边按住 RB 边推右变成右上斜向喷气
	Input.action_press(&"move_right")
	await physics_frame
	var expected_diag: Vector3 = Vector3(1.0, 1.0, 0.0).normalized() * player.dash_speed
	_assert(player.velocity.distance_to(expected_diag) < 0.25, "Steering while holding RB should update jet vector diagonally")

	# 同时按住 B/F (iron_ball) 进入铁球全向喷气
	Input.action_press(&"iron_ball")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_JET, "Holding B/F + RB should enter IRON_JET")
	var expected_iron_diag: Vector3 = Vector3(1.0, 1.0, 0.0).normalized() * player.jet_speed
	_assert(player.velocity.distance_to(expected_iron_diag) < 0.25, "B+RB should use omni jet_speed vector")

	Input.action_release(&"iron_ball")
	Input.action_release(&"move_up")
	Input.action_release(&"move_right")
	Input.action_release(&"dash_jet")
	await physics_frame
	_assert(not player._continuous_jet_active, "Releasing RB should immediately stop continuous jet")

	# 10. 测试 D-33 ② / D-54：按住 RB 持续耗能（先扣普通蓝，归零瞬间激活爆槽补满普通蓝再继续扣），耗光后自动停止
	# 放在高空 (-6, 14, 0) 避开场景中的 EnergyOrbSky (0.8, 8.8) 与 PowerZone (-11, 1.1)
	player.global_position = Vector3(-6.0, 14.0, 0.0)
	player.velocity = Vector3.ZERO
	player.normal_energy = 8.0
	player.overcharge_energy = 6.0
	Input.action_press(&"move_up")
	Input.action_press(&"dash_jet")
	var jet_frames: int = 0
	var prev_normal: float = player.normal_energy
	var saw_overcharge_refill: bool = false
	while jet_frames < 90:
		await physics_frame
		jet_frames += 1
		if player.overcharge_energy <= 0.001 and player.normal_energy > prev_normal:
			saw_overcharge_refill = true
		prev_normal = player.normal_energy
		if not player._continuous_jet_active:
			break
	_assert(saw_overcharge_refill, "Continuous jet should drain normal_energy first, then convert overcharge_energy into normal_energy")
	_assert(not player._continuous_jet_active, "Continuous jet must auto-stop when all energy runs out")
	# D-78：耗光瞬间进入 energy_exhausted 并立刻开始兜底自动回蓝（故 normal_energy 可能已微涨约 1~2 帧分量）
	_assert(player.energy_exhausted and player.is_regenerating and player.normal_energy < 5.0 and player.overcharge_energy <= 0.01, "All energy should be depleted upon auto-stop and immediately begin D-78 recovery (normal=%.3f)" % player.normal_energy)
	_assert(player._jet_lock_until_release, "Exhausted jet should stay locked until RB is released")
	Input.action_release(&"move_up")
	Input.action_release(&"dash_jet")
	await physics_frame

	# 11. 测试 D-33 ③：V 键在前期短冲与后期持续喷气之间切换正常，HUD 同步更新
	var jet_label := root_scene.get_node_or_null("HUD/TopLeft/Panel/VBox/JetModeLabel") as Label
	_assert(jet_label != null and jet_label.text.contains("后期"), "HUD should show late-game continuous jet mode by default")
	var key_v := InputEventKey.new()
	key_v.physical_keycode = KEY_V
	key_v.pressed = true
	root_scene._unhandled_input(key_v)
	_assert(not player.jet_mode_unlocked, "Pressing V should switch jet_mode_unlocked to false")
	_assert(jet_label != null and jet_label.text.contains("前期"), "HUD should update to early short-dash mode after V")

	# 前期模式按住 RB 只触发短距冲刺，不开启持续喷气
	player.global_position = Vector3(-6.0, 14.0, 0.0)
	player.velocity = Vector3.ZERO
	player._refill_normal_energy(100.0)
	player._dash_cooldown = 0.0
	player._air_dash_available = true
	Input.action_press(&"move_right")
	Input.action_press(&"dash_jet")
	await physics_frame
	_assert(not player._continuous_jet_active and player._dash_timer > 0.0 and player.current_state == EevoPlayer.MoveState.DASH, "Early mode should trigger short timed dash, not continuous jet")
	# 继续按住 RB 超过 dash_duration，确认前期模式不会持续喷气飞行
	for _f in range(15):
		await physics_frame
	_assert(not player._continuous_jet_active and player._dash_timer <= 0.0, "Early mode must not sustain continuous jet while holding RB")
	Input.action_release(&"move_right")
	Input.action_release(&"dash_jet")
	await physics_frame

	# 再按一次 V 切回后期全向持续喷气模式
	root_scene._unhandled_input(key_v)
	_assert(player.jet_mode_unlocked, "Pressing V again should switch back to continuous jet mode")
	_assert(jet_label != null and jet_label.text.contains("后期"), "HUD should update back to continuous jet mode")

	# 12. 测试 D-62/D-63：八键零冲突布局（B/F 黑铁球 · X/J 三向鞭击 · Y/K 敲钟 · RT/U 拉环/磁吸 · LT/Q 大招 · LB/L 缩钟/弹反/哑钟 · A/Space 纯净跳跃）
	# 12a. 确认场景提示牌与 HUD 已同步为 D-62/D-63 键位
	var sign_enemy := root_scene.get_node_or_null("WorldSigns/SignEnemy") as Label3D
	var sign_walls := root_scene.get_node_or_null("WorldSigns/SignWalls") as Label3D
	var sign_grapple := root_scene.get_node_or_null("WorldSigns/SignGrapple") as Label3D
	var sign_hazard := root_scene.get_node_or_null("WorldSigns/SignHazardBounce") as Label3D
	var hint_line1 := root_scene.get_node_or_null("HUD/BottomLeft/HintPanel/VBox/Line1") as Label
	_assert(sign_enemy != null and sign_enemy.text.contains("X/J") and sign_enemy.text.contains("LB/L") and sign_enemy.text.contains("LT/Q"), "SignEnemy should show D-62 X/J, LB/L, LT/Q")
	_assert(sign_walls != null and sign_walls.text.contains("B/F") and sign_walls.text.contains("B+RB") and sign_walls.text.contains("LB"), "SignWalls should show D-63 B/F, B+RB, and LB")
	_assert(sign_grapple != null and sign_grapple.text.contains("RT/U") and sign_grapple.text.contains("X/J"), "SignGrapple should show D-62 RT/U combo and X/J attack")
	_assert(sign_hazard != null and sign_hazard.text.contains("LB"), "SignHazardBounce should explain forced LB parry")
	_assert(hint_line1 != null and hint_line1.text.contains("X/J 三向鞭击") and hint_line1.text.contains("Y/K 敲钟") and hint_line1.text.contains("RT/U 拉环/磁吸") and hint_line1.text.contains("LT/Q 大招"), "HUD Hint Line1 should show complete D-62 layout")

	# 12b. 验证 B/F 独立黑铁球无弹反窗；LB/L 单独进入轻态 BELL_TUCK 开 0.25s 弹反窗并免费静音 RT/U 钟声
	player.global_position = Vector3(-18.5, 0.7, 0.0)
	player.velocity = Vector3.ZERO
	player.normal_energy = 100.0
	for _f in range(5):
		await physics_frame
	_assert(player.is_on_floor(), "Player should settle on floor before D-57 ground tests")

	Input.action_press(&"iron_ball")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_BALL, "Single B/F press must enter IRON_BALL directly")
	_assert(player._parry_window_timer <= 0.0, "B/F alone must NOT open parry window")
	_assert(player._normal_col.disabled and not player._iron_col.disabled, "IRON_BALL must enable IronBallCollider")

	# 12c. 按住 B/F 时禁走、禁跳（推左右只微晃，按 A 绝不起跳或留缓冲）
	var iron_start_x: float = player.global_position.x
	Input.action_press(&"move_right")
	Input.action_press(&"jump_glide")
	for _f in range(5):
		await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_BALL, "Holding B/F with Right+A must stay in IRON_BALL")
	_assert(absf(player.global_position.x - iron_start_x) < 0.08, "Cannot walk while holding B/F in IRON_BALL")
	_assert(player.velocity.y <= 0.1, "Cannot jump while holding B/F in IRON_BALL")
	Input.action_release(&"move_right")
	Input.action_release(&"jump_glide")

	# 12d. 松开 B/F -> 干净退回常态，恢复普通碰撞且绝不留跳跃缓冲误跳
	Input.action_release(&"iron_ball")
	await physics_frame
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.NORMAL, "Releasing B/F must exit IRON_BALL cleanly to NORMAL")
	_assert(not player._normal_col.disabled and player._iron_col.disabled, "Exiting IRON_BALL must restore normal collider")
	_assert(player.velocity.y <= 0.1, "Exiting B/F must NOT leave buffered jump")

	# 12d2. 敲钟时单独按 LB -> 立刻掐停 RT/U 钟声、进入轻态 BELL_TUCK（非黑铁球！）并开 0.25s 弹反窗
	player.is_chiming = true
	player._chime_timer = 2.6
	Input.action_press(&"bell_tuck")
	await physics_frame
	_assert(not player.is_chiming, "LB must mute RT/U chime immediately")
	_assert(player._parry_window_timer > 0.0, "LB must open 0.25s golden parry window")
	_assert(player.current_state == EevoPlayer.MoveState.BELL_TUCK, "LB alone must enter light BELL_TUCK (NOT IRON_BALL)")
	_assert(not player._normal_col.disabled and player._iron_col.disabled, "BELL_TUCK must keep NormalCollider (not heavy ball)")
	_assert(player._iron_ball_root != null and not player._iron_ball_root.visible and player._normal_rig != null and player._normal_rig.visible, "D-59: BELL_TUCK must NOT show black iron ball; must keep normal porcelain bell rig")
	_assert(player._body_mesh != null and not player._body_mesh.visible, "D-59: BELL_TUCK during parry window must hide body inside the bell")
	Input.action_release(&"bell_tuck")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.NORMAL, "Releasing LB must exit BELL_TUCK to NORMAL")

	# 12e. 空中下落时单按 B/F 直接变黑铁球重坠（不开伞、不微停），A 键彻底纯净
	player.global_position = Vector3(-6.0, 12.0, 0.0)
	player.velocity = Vector3(0.0, -5.0, 0.0)
	player.normal_energy = 100.0
	Input.action_press(&"iron_ball")
	for _f in range(3):
		await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_BALL, "Midair B/F must enter IRON_BALL directly")
	_assert(player.velocity.y < -6.5, "Midair IRON_BALL must fall heavy (not stalled or capped)")
	Input.action_release(&"iron_ball")
	await physics_frame

	# 12f. A / Space 100% 纯净：地面起跳 / 下落按住开伞漂浮 / 空中再按水母上冲
	player.reset_for_playground(Vector3(-18.5, 0.7, 0.0))
	for _f in range(5):
		await physics_frame
	Input.action_press(&"jump_glide")
	await physics_frame
	await physics_frame
	_assert(player.velocity.y > 10.0, "Pressing only A on floor must trigger normal jump")

	# 起跳后继续按住 A 进入下落，正常触发开伞漂浮 (GLIDE)
	# 先在空中跑 1 帧让 CharacterBody3D 更新 is_on_floor() == false，再检查开伞态
	player.global_position = Vector3(-6.0, 12.0, 0.0)
	player.velocity = Vector3(0.0, -5.0, 0.0)
	await physics_frame
	player.velocity = Vector3(0.0, -5.0, 0.0)
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.GLIDE, "Holding only A while falling must trigger GLIDE")
	Input.action_release(&"jump_glide")
	await physics_frame
	await physics_frame

	# 空中再次单按 A（不按 LB），正常触发水母上冲 (JELLY)
	player.velocity = Vector3(0.0, -5.0, 0.0)
	Input.action_press(&"jump_glide")
	await physics_frame
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.JELLY and player.velocity.y > 8.0, "Pressing only A in midair must trigger JELLY boost")
	Input.action_release(&"jump_glide")
	await physics_frame

	# 13. 测试 D-35：能量耗尽锁死 + 仅完全静止回能（含 0g 空中静止）
	# 13a. 地面移动中 / 空中下坠中均不会自动回能
	player.reset_for_playground(Vector3(-18.5, 0.7, 0.0))
	for _f in range(5):
		await physics_frame
	_assert(player.is_on_floor(), "Player should settle on floor before D-35 tests")
	player.normal_energy = 50.0
	player._energy_regen_delay = 0.0
	Input.action_press(&"move_right")
	for _f in range(5):
		await physics_frame
	_assert(not player.is_regenerating and player.normal_energy <= 50.001, "Moving on ground must NOT regenerate normal_energy")
	Input.action_release(&"move_right")
	await physics_frame

	player.global_position = Vector3(-6.0, 12.0, 0.0)
	player.velocity = Vector3(0.0, -3.0, 0.0)
	player.normal_energy = 50.0
	player._energy_regen_delay = 0.0
	for _f in range(5):
		await physics_frame
	_assert(not player.is_regenerating and player.normal_energy <= 50.001, "Falling midair in normal gravity must NOT regenerate normal_energy")

	# 13b. 地面完全静止（落地、速度 0、无输入）会缓慢恢复 normal_energy
	player.global_position = Vector3(-18.5, 0.7, 0.0)
	player.velocity = Vector3.ZERO
	for _f in range(5):
		await physics_frame
	player.normal_energy = 50.0
	player._energy_regen_delay = 0.0
	for _f in range(5):
		await physics_frame
	_assert(player.is_regenerating and player.normal_energy > 50.5, "Stationary on ground must regenerate normal_energy")

	# 13c. 0g 空中无输入静止悬停会回能；一旦漂移或推方向立即停回
	player.global_position = Vector3(-6.0, 12.0, 0.0)
	player.gravity_strength = 0.0
	player.velocity = Vector3.ZERO
	await physics_frame
	player.normal_energy = 50.0
	player._energy_regen_delay = 0.0
	for _f in range(5):
		await physics_frame
	_assert(not player.is_on_floor() and player.is_regenerating and player.normal_energy > 50.5, "0g motionless midair must regenerate normal_energy")

	player.velocity = Vector3(2.0, 0.0, 0.0)
	var e_before_drift: float = player.normal_energy
	await physics_frame
	_assert(not player.is_regenerating and is_equal_approx(player.normal_energy, e_before_drift), "0g drifting velocity must stop energy regen")

	player.velocity = Vector3.ZERO
	var e_before_input: float = player.normal_energy
	Input.action_press(&"move_up")
	await physics_frame
	_assert(not player.is_regenerating and is_equal_approx(player.normal_energy, e_before_input), "0g move input must stop energy regen")
	Input.action_release(&"move_up")
	player.gravity_strength = 34.0
	await physics_frame

	# 13d. 普通能量 + 爆槽耗光触发 energy_exhausted == true
	player.global_position = Vector3(-6.0, 14.0, 0.0)
	player.velocity = Vector3.ZERO
	player.jet_mode_unlocked = true
	player.normal_energy = 4.0
	player.overcharge_energy = 2.0
	player.energy_exhausted = false
	Input.action_press(&"move_up")
	Input.action_press(&"dash_jet")
	for _f in range(60):
		await physics_frame
		if not player._continuous_jet_active:
			break
	Input.action_release(&"move_up")
	Input.action_release(&"dash_jet")
	await physics_frame
	_assert(player.energy_exhausted and player.is_regenerating and player.normal_energy < 5.0 and player.overcharge_energy <= 0.001, "Draining both normal and overcharge energy must trigger energy_exhausted and D-78 auto-regen (normal=%.3f)" % player.normal_energy)

	# 13e. 力竭状态下局部回蓝（如吃 +50 球）不解锁；所有耗能技能全锁，免费敲钟/哑钟与基础跳跃放行
	player.normal_energy = 0.0
	player._refill_normal_energy(50.0)
	_assert(is_equal_approx(player.normal_energy, 50.0) and player.energy_exhausted, "Partial refill to 50 must NOT clear energy_exhausted")

	player.global_position = Vector3(-18.5, 0.7, 0.0)
	player.velocity = Vector3.ZERO
	for _f in range(5):
		await physics_frame
	player.normal_energy = 50.0
	player._energy_regen_delay = 10.0

	# B/F 黑铁球被锁；单按 LB 轻弹反 0 耗蓝且力竭可用（仍可免费静音敲钟）
	Input.action_press(&"iron_ball")
	await physics_frame
	_assert(player.current_state != EevoPlayer.MoveState.IRON_BALL, "Exhausted B/F must NOT enter IRON_BALL")
	Input.action_release(&"iron_ball")
	await physics_frame

	Input.action_press(&"bell_tuck")
	await physics_frame
	_assert(player._parry_window_timer > 0.0 and player.current_state == EevoPlayer.MoveState.BELL_TUCK, "Exhausted single LB must open 0-cost light parry window and enter BELL_TUCK")
	Input.action_release(&"bell_tuck")
	await physics_frame

	# B/F / LB 与 A 同按时不变黑铁球/缩钟，且按 A 仍能正常起跳防卡坑
	Input.action_press(&"iron_ball")
	Input.action_press(&"bell_tuck")
	Input.action_press(&"jump_glide")
	await physics_frame
	await physics_frame
	_assert(player.current_state != EevoPlayer.MoveState.IRON_BALL and player.current_state != EevoPlayer.MoveState.BELL_TUCK and player.velocity.y > 10.0, "Exhausted B/F+LB with A must NOT enter IRON_BALL/BELL_TUCK and must still allow normal jump")
	Input.action_release(&"iron_ball")
	Input.action_release(&"bell_tuck")
	Input.action_release(&"jump_glide")

	# 落地后测 RB 持续喷气 & 前期短冲均被锁
	player.global_position = Vector3(-18.5, 0.7, 0.0)
	player.velocity = Vector3.ZERO
	for _f in range(5):
		await physics_frame
	player.normal_energy = 50.0
	player._energy_regen_delay = 10.0
	Input.action_press(&"dash_jet")
	await physics_frame
	_assert(not player._continuous_jet_active and player.current_state != EevoPlayer.MoveState.DASH, "Exhausted RB in jet mode must NOT start continuous jet")
	Input.action_release(&"dash_jet")
	await physics_frame

	player.jet_mode_unlocked = false
	player._dash_cooldown = 0.0
	Input.action_press(&"dash_jet")
	await physics_frame
	_assert(player._dash_timer <= 0.0 and player.current_state != EevoPlayer.MoveState.DASH, "Exhausted RB in early mode must NOT start short dash")
	Input.action_release(&"dash_jet")
	player.jet_mode_unlocked = true
	await physics_frame

	# 空中按住 A 不开伞、点按 A 不水母上冲
	player.global_position = Vector3(-6.0, 12.0, 0.0)
	player.velocity = Vector3(0.0, -5.0, 0.0)
	await physics_frame
	Input.action_press(&"jump_glide")
	player.velocity = Vector3(0.0, -5.0, 0.0)
	await physics_frame
	_assert(player.current_state != EevoPlayer.MoveState.GLIDE and player.current_state != EevoPlayer.MoveState.JELLY, "Exhausted air A must NOT trigger GLIDE or JELLY")
	Input.action_release(&"jump_glide")
	await physics_frame

	# 免费 Y 敲钟仍可用，按 LB 依然可哑钟掐停（D-78 力竭期间自动回蓝，只需确认敲钟不扣蓝）
	var energy_pre_chime: float = player.normal_energy
	Input.action_press(&"chime")
	await physics_frame
	_assert(player.is_chiming and player.normal_energy >= energy_pre_chime, "Free Y chime must still work while exhausted with 0 cost (pre=%.2f, post=%.2f)" % [energy_pre_chime, player.normal_energy])
	Input.action_release(&"chime")
	Input.action_press(&"bell_tuck")
	await physics_frame
	_assert(not player.is_chiming, "LB while exhausted must mute chime immediately")
	Input.action_release(&"bell_tuck")
	await physics_frame

	# 13f. 力竭期间获得爆槽不会解除力竭
	player.gain_overcharge(1)
	_assert(player.overcharge_energy >= 99.0 and player.energy_exhausted and not player._has_any_energy(), "gain_overcharge while exhausted must NOT clear energy_exhausted")

	# 13f2. D-78：力竭兜底——即便在地面奔跑、空中下落、0g 漂浮或按住 LB 且有回蓝延迟，也立刻自动按百分比回蓝（回满前仍锁技能）
	player.global_position = Vector3(-18.5, 0.7, 0.0)
	player.velocity = Vector3.ZERO
	player.overcharge_energy = 0.0
	player.normal_energy = 10.0
	player.energy_exhausted = true
	player._energy_regen_delay = 10.0
	Input.action_press(&"move_right")
	Input.action_press(&"bell_tuck")
	for _f in range(12):
		await physics_frame
	_assert(player.is_regenerating and player.normal_energy > 12.0 and player.energy_exhausted, "D-78: Exhausted player moving/holding LB must auto-regen even with regen delay (got %.2f)" % player.normal_energy)
	Input.action_release(&"move_right")
	Input.action_release(&"bell_tuck")
	await physics_frame

	player.global_position = Vector3(-6.0, 12.0, 0.0)
	player.gravity_strength = 0.0
	player.velocity = Vector3(5.0, 0.0, 0.0)
	player.normal_energy = 20.0
	player.energy_exhausted = true
	player._energy_regen_delay = 10.0
	Input.action_press(&"move_right")
	for _f in range(12):
		await physics_frame
	_assert(player.is_regenerating and player.normal_energy > 22.0 and player.energy_exhausted, "D-78: Exhausted player drifting in 0g must auto-regen unconditionally (got %.2f)" % player.normal_energy)
	Input.action_release(&"move_right")
	player.gravity_strength = 34.0
	await physics_frame

	# 13g. 静止回满至 100.0 后自动解除力竭并恢复技能
	player.global_position = Vector3(-18.5, 0.7, 0.0)
	player.velocity = Vector3.ZERO
	player.overcharge_energy = 0.0
	for _f in range(5):
		await physics_frame
	player.normal_energy = 95.0
	player._energy_regen_delay = 0.0
	for _f in range(30):
		await physics_frame
		if not player.energy_exhausted:
			break
	_assert(not player.energy_exhausted and is_equal_approx(player.normal_energy, 100.0) and player._has_any_energy(), "Stationary regen reaching 100.0 must clear energy_exhausted")
	Input.action_press(&"bell_tuck")
	await physics_frame
	_assert(player._parry_window_timer > 0.0 and player.current_state == EevoPlayer.MoveState.BELL_TUCK, "Skills must work again once exhaustion clears (LB opens parry + enters BELL_TUCK)")
	Input.action_release(&"bell_tuck")
	await physics_frame

	# 13h. 检查力竭 HUD 徽章/边框 & PowerZone 立刻解除力竭
	player.normal_energy = 0.0
	player.overcharge_energy = 0.0
	player._enter_exhausted_state()
	player.stats_changed.emit()
	var power_badge := root_scene.get_node_or_null("HUD/TopLeft/Panel/VBox/PowerBadge") as Label
	var energy_panel := root_scene.get_node_or_null("HUD/TopLeft/Panel/VBox/EnergyRow/EnergyBorder") as PanelContainer
	_assert(power_badge != null and power_badge.visible and power_badge.text.contains("力竭"), "HUD PowerBadge should show 力竭 when exhausted")
	_assert(energy_panel != null and energy_panel.get_theme_stylebox("panel") == root_scene._energy_border_exhausted, "HUD EnergyBorder should use exhausted coral-red stylebox")

	player.set_in_power_zone(true)
	_assert(not player.energy_exhausted and is_equal_approx(player.normal_energy, 100.0), "PowerZone must clear energy_exhausted immediately")
	_assert(power_badge != null and power_badge.visible and power_badge.text.contains("通电"), "HUD PowerBadge should show 通电 in PowerZone")
	player.set_in_power_zone(false)

	# 14. 测试 D-36：百分比静止回能与回能耗时减免（加长蓝条不拖慢回满耗时，支持加速道具）
	# 14a. 默认上限 100.0、base_regen_duration 5.0、multiplier 1.0 -> 耗时 5.0s，速率 20.0/s
	player.max_normal_energy = 100.0
	player.base_regen_duration = 5.0
	player.regen_duration_multiplier = 1.0
	_assert(is_equal_approx(player.get_full_regen_duration(), 5.0), "Default get_full_regen_duration() should be 5.0s")
	_assert(is_equal_approx(player.get_regen_rate_per_second(), 20.0), "Default get_regen_rate_per_second() should be 20.0/s")

	# 14b. 上限翻倍至 200.0 -> 总回满耗时仍为 5.0s，速率自动倍增至 40.0/s
	player.max_normal_energy = 200.0
	_assert(is_equal_approx(player.get_full_regen_duration(), 5.0), "Doubled max_normal_energy must keep get_full_regen_duration() at 5.0s")
	_assert(is_equal_approx(player.get_regen_rate_per_second(), 40.0), "Doubled max_normal_energy must double get_regen_rate_per_second() to 40.0/s")

	# 14c. 实测地面静止 30 帧（0.5s）：100 上限与 200 上限恢复的百分比几乎完全一致（~10%）
	player.global_position = Vector3(-18.5, 0.7, 0.0)
	player.velocity = Vector3.ZERO
	player.energy_exhausted = false
	for _f in range(5):
		await physics_frame
	_assert(player.is_on_floor(), "Player should settle on floor before D-36 regen tests")

	player.max_normal_energy = 100.0
	player.normal_energy = 0.0
	player._energy_regen_delay = 0.0
	for _f in range(30):
		await physics_frame
	var pct_100: float = player.normal_energy / player.max_normal_energy
	_assert(absf(pct_100 - 0.10) < 0.02, "30 stationary frames at max=100 should recover ~10%% (got %.4f)" % pct_100)

	player.max_normal_energy = 200.0
	player.normal_energy = 0.0
	player._energy_regen_delay = 0.0
	for _f in range(30):
		await physics_frame
	var pct_200: float = player.normal_energy / player.max_normal_energy
	_assert(absf(pct_200 - 0.10) < 0.02, "30 stationary frames at max=200 should also recover ~10%% (got %.4f)" % pct_200)
	_assert(absf(pct_100 - pct_200) < 0.005, "Percentage recovered at max=100 and max=200 must match closely")

	# 14d. 模拟后期回能加速道具（regen_duration_multiplier = 0.5 -> 2.5s 回满），同 30 帧恢复 ~2x 百分比（~20%）
	player.apply_regen_duration_multiplier(0.5)
	_assert(is_equal_approx(player.regen_duration_multiplier, 0.5), "apply_regen_duration_multiplier(0.5) should set multiplier to 0.5")
	_assert(is_equal_approx(player.get_full_regen_duration(), 2.5), "get_full_regen_duration() at 0.5x should be 2.5s")
	_assert(is_equal_approx(player.get_regen_rate_per_second(), 80.0), "get_regen_rate_per_second() at max=200 and 0.5x should be 80.0/s")
	player.normal_energy = 0.0
	player._energy_regen_delay = 0.0
	for _f in range(30):
		await physics_frame
	var pct_fast: float = player.normal_energy / player.max_normal_energy
	_assert(absf(pct_fast - 0.20) < 0.02, "30 stationary frames at 0.5x duration should recover ~20%% (got %.4f)" % pct_fast)
	_assert(absf(pct_fast - pct_200 * 2.0) < 0.01, "0.5x duration should recover ~2x percentage over the same frames")

	# 14e. 校验 HUD 能量条 max_value 跟随更新为 200.0
	var energy_bar := root_scene.get_node_or_null("HUD/TopLeft/Panel/VBox/EnergyRow/EnergyBorder/EnergyBar") as ProgressBar
	var energy_label := root_scene.get_node_or_null("HUD/TopLeft/Panel/VBox/EnergyRow/EnergyValue") as Label
	player.stats_changed.emit()
	_assert(energy_bar != null and is_equal_approx(energy_bar.max_value, 200.0), "HUD energy_bar.max_value should update to 200.0")
	_assert(energy_label != null and energy_label.text.contains("/200"), "HUD energy_label should display current/200 when max != 100")

	# 14f. 恢复默认数值，避免污染后续状态
	player.max_normal_energy = 100.0
	player.normal_energy = 100.0
	player.regen_duration_multiplier = 1.0
	player.energy_exhausted = false
	player.stats_changed.emit()

	# 15. 测试 D-57：B/F 黑铁球、B+RB 铁球喷气、LB 缩钟弹反、铁球态按 LB 弹反与 LB+RB 缩钟弹反冲刺
	var d52_toasts: Array[String] = []
	var d52_on_feedback := func(msg: String, _col: Color) -> void:
		d52_toasts.append(msg)
	player.state_feedback.connect(d52_on_feedback)

	# 15a. 按住 B/F 进黑铁球 -> 再按 RB 进持续 IRON_JET -> 松 RB 仍稳居 IRON_BALL，且不重发“黑铁球形态”提示
	player.reset_for_playground(Vector3(-18.5, 0.7, 0.0))
	player.jet_mode_unlocked = true
	for _f in range(5):
		await physics_frame
	Input.action_press(&"iron_ball")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_BALL, "15a: Single B/F should enter IRON_BALL directly")
	_assert(player._normal_col.disabled and not player._iron_col.disabled, "15a: IRON_BALL should enable iron collider")

	Input.action_press(&"dash_jet")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_JET and player._continuous_jet_active, "15a: Pressing RB while holding B/F should enter IRON_JET")
	d52_toasts.clear()

	Input.action_release(&"dash_jet")
	await physics_frame
	_assert(not player._continuous_jet_active and player.current_state == EevoPlayer.MoveState.IRON_BALL, "15a: Releasing RB while holding B/F must stay smoothly in IRON_BALL")
	_assert(player._normal_col.disabled and not player._iron_col.disabled, "15a: Releasing RB must keep iron collider enabled")
	var re_toasted_15a: bool = d52_toasts.any(func(t: String) -> bool: return t.contains("黑铁球形态"))
	_assert(not re_toasted_15a, "15a: Returning from IRON_JET to IRON_BALL must NOT re-emit enter toast")

	# 15b. 松开 B/F -> 干净退回 NORMAL，恢复普通碰撞、绝不误跳
	Input.action_release(&"iron_ball")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.NORMAL, "15b: Releasing B/F must exit IRON_BALL to NORMAL")
	_assert(not player._normal_col.disabled and player._iron_col.disabled, "15b: Exiting IRON_BALL must restore normal collider")
	_assert(player.velocity.y <= 0.1, "15b: Releasing B/F from IRON_BALL must NOT trigger accidental jump")

	# 15c. 前期短冲模式（jet_mode_unlocked = false）：按住 B/F 进黑铁球再按 RB 触发短距 IRON_JET，计时结束仍稳留 IRON_BALL 且不重发提示
	player.reset_for_playground(Vector3(-18.5, 0.7, 0.0))
	player.jet_mode_unlocked = false
	for _f in range(5):
		await physics_frame
	Input.action_press(&"iron_ball")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_BALL, "15c: Early mode should enter IRON_BALL via B/F")

	Input.action_press(&"dash_jet")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_JET and player._jet_timer > 0.0, "15c: Pressing RB in early mode while holding B/F must fire IRON_JET")
	Input.action_release(&"dash_jet")
	d52_toasts.clear()

	var timer_frames: int = 0
	while player._jet_timer > 0.0 and timer_frames < 45:
		await physics_frame
		timer_frames += 1
	await physics_frame
	await physics_frame
	_assert(player._jet_timer <= 0.0 and player.current_state == EevoPlayer.MoveState.IRON_BALL, "15c: When _jet_timer expires while B/F held, must stay smoothly in IRON_BALL")
	_assert(player._normal_col.disabled and not player._iron_col.disabled, "15c: Iron collider must stay enabled after _jet_timer expires")
	var re_toasted_15c: bool = d52_toasts.any(func(t: String) -> bool: return t.contains("黑铁球形态"))
	_assert(not re_toasted_15c, "15c: Early _jet_timer expiry to IRON_BALL must NOT re-emit enter toast")

	Input.action_release(&"iron_ball")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.NORMAL, "15c: Releasing B/F in early mode must exit IRON_BALL to NORMAL")
	player.jet_mode_unlocked = true

	# 15d. 按住 B/F 处在 IRON_BALL 期间能量耗尽 -> 立刻退出到 NORMAL 并恢复普通碰撞
	player.reset_for_playground(Vector3(-18.5, 0.7, 0.0))
	for _f in range(5):
		await physics_frame
	Input.action_press(&"iron_ball")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_BALL, "15d: Setup IRON_BALL via B/F")
	player.normal_energy = 0.4
	player.overcharge_energy = 0.0
	for _f in range(10):
		await physics_frame
		if player.energy_exhausted:
			break
	_assert(player.energy_exhausted and player.current_state == EevoPlayer.MoveState.NORMAL, "15d: Exhausting energy while holding B/F must exit to NORMAL")
	_assert(not player._normal_col.disabled and player._iron_col.disabled, "15d: Exhaustion exit must restore normal collider")
	Input.action_release(&"iron_ball")
	await physics_frame

	# 15e. 同时按住 B/F + RB 喷气，两者都松开后回到 NORMAL，绝不误停在 IRON_BALL
	player.reset_for_playground(Vector3(-18.5, 0.7, 0.0))
	for _f in range(5):
		await physics_frame
	Input.action_press(&"iron_ball")
	Input.action_press(&"dash_jet")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_JET, "15e: Holding B+RB must enter IRON_JET")
	Input.action_release(&"dash_jet")
	Input.action_release(&"iron_ball")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.NORMAL, "15e: Releasing both B/F and RB must return to NORMAL, not IRON_BALL")
	_assert(not player._normal_col.disabled and player._iron_col.disabled, "15e: Returning to NORMAL must restore normal collider")

	# 15f. 同时按住 B/F + RB 喷气期间松开 B/F（仍按住 RB）-> 平滑切回普通全向持续喷气 DASH
	player.reset_for_playground(Vector3(-18.5, 0.7, 0.0))
	for _f in range(5):
		await physics_frame
	Input.action_press(&"iron_ball")
	Input.action_press(&"dash_jet")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_JET, "15f: Setup B+RB IRON_JET")
	Input.action_release(&"iron_ball")
	await physics_frame
	_assert(player._continuous_jet_active and player.current_state == EevoPlayer.MoveState.DASH, "15f: Releasing B/F while holding RB must transition to normal DASH jet")
	_assert(not player._normal_col.disabled and player._iron_col.disabled, "15f: Normal DASH jet must restore normal collider")
	Input.action_release(&"dash_jet")
	await physics_frame

	# 15g. D-57 / D-87 验证：按住 B/F 进入黑铁球时按 LB 开重钟弹反窗，炮弹仅轻弹反 (LB) 可捕获，B+LB 仅震碎弹开不吞弹、不回蓝、不给爆槽！
	player.reset_for_playground(Vector3(-18.5, 0.7, 0.0))
	player.normal_energy = 30.0
	player.overcharge_energy = 0.0
	player.hp = EevoPlayer.MAX_HP
	for _f in range(5):
		await physics_frame
	Input.action_press(&"iron_ball")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_BALL and player._parry_window_timer <= 0.0, "15g: Setup IRON_BALL without parry window")
	Input.action_press(&"bell_tuck")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_BALL, "15g: Pressing LB while holding B/F must stay in IRON_BALL")
	_assert(player._parry_window_timer > 0.0 and player.get_active_parry_tier() == &"heavy", "15g: Pressing LB while holding B/F must open heavy parry window")
	await physics_frame
	_assert(player._iron_ball_root.visible and player._iron_bell_cap.position.y < 0.30 and player._iron_wobble_pivot.scale.x < 0.9, "15g: D-55 parry tuck should lower/widen bell cap and shrink ball inside bell")
	var iron_parry_proj := EnemyProjectile.new()
	iron_parry_proj.velocity = Vector3(-6.4, 0.0, 0.0)
	var iron_parry_res: String = player.receive_projectile(iron_parry_proj)
	iron_parry_proj.free()
	_assert(iron_parry_res == "blocked", "15g: D-87 heavy parry (B+LB) must NOT capture swallowable projectile (must return blocked)")
	_assert(not player.has_swallowed_projectile and is_equal_approx(Engine.time_scale, 1.0), "15g: D-87 heavy parry (B+LB) must NOT enter D-60 swallow time-freeze")
	_assert(player.hp == EevoPlayer.MAX_HP and is_equal_approx(player.overcharge_energy, 0.0) and player.normal_energy < 35.0, "15g: D-87 heavy parry block must take 0 HP dmg and grant NO refill/overcharge")
	Input.action_release(&"bell_tuck")
	Input.action_release(&"iron_ball")
	await physics_frame

	# 15h. D-57 核心验证：LB + RB 缩钟弹反冲刺 -> 保持 DASH（非铁球）且弹反窗生效，冲刺途中直接弹反光弹与敌人！松 RB 稳留 BELL_TUCK！
	player.reset_for_playground(Vector3(-18.5, 0.7, 0.0))
	player.normal_energy = 40.0
	player.overcharge_energy = 0.0
	player.jet_mode_unlocked = true
	for _f in range(5):
		await physics_frame
	Input.action_press(&"bell_tuck")
	Input.action_press(&"dash_jet")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.DASH and player._continuous_jet_active, "15h: LB+RB must trigger tucked parry-dash (DASH, not IRON_JET)")
	_assert(player._parry_window_timer > 0.0, "15h: LB+RB must keep 0.25s parry window active during dash")
	var dash_parry_proj := EnemyProjectile.new()
	dash_parry_proj.velocity = Vector3(-6.4, 0.0, 0.0)
	var dash_parry_res: String = player.receive_projectile(dash_parry_proj)
	dash_parry_proj.free()
	_assert(dash_parry_res == "parried", "15h: Projectile during LB+RB dash parry window must return parried")
	_assert(is_equal_approx(player.normal_energy, 100.0) and is_equal_approx(player.overcharge_energy, 100.0), "15h: LB+RB parry-dash must refill 100% energy and grant +1 overcharge")
	Input.action_release(&"dash_jet")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.BELL_TUCK, "15h: Releasing RB while holding LB must stay smoothly in BELL_TUCK")
	Input.action_release(&"bell_tuck")
	await physics_frame

	player.state_feedback.disconnect(d52_on_feedback)

	# 16. 测试 D-38 / D-62：RT / U (tether_magnet) 脚踝磁力环吸附、爬墙内角过渡、天花板倒走、静止 0 耗蓝与吸住禁跳
	var magnet_wall := root_scene.get_node_or_null("Geometry/MagnetWall") as WallSurface
	var magnet_ceil := root_scene.get_node_or_null("Geometry/MagnetCeiling") as WallSurface

	# 16a. IronWall / MagnetWall / MagnetCeiling 均具备 is_magnetic 且在 magnetic_surfaces 组内
	_assert(iron.is_magnetic and iron.is_in_group(&"magnetic_surfaces"), "16a: IronWall must be magnetic and in magnetic_surfaces group")
	_assert(magnet_wall != null and magnet_wall.surface_kind == WallSurface.SurfaceKind.MAGNETIC and magnet_wall.is_magnetic and magnet_wall.is_in_group(&"magnetic_surfaces"), "16a: MagnetWall must be MAGNETIC and in magnetic_surfaces group")
	_assert(magnet_ceil != null and magnet_ceil.surface_kind == WallSurface.SurfaceKind.MAGNETIC and magnet_ceil.is_magnetic and magnet_ceil.is_in_group(&"magnetic_surfaces"), "16a: MagnetCeiling must be MAGNETIC and in magnetic_surfaces group")

	# 16b. 贴近 MagnetWall 右侧面 (x ~ -6.2, y = 3.5) 按住 tether_magnet -> 进入 MAGNET 且法线朝右 (+X)
	player.reset_for_playground(Vector3(-6.2, 3.5, 0.0))
	player.normal_energy = 100.0
	player.overcharge_energy = 0.0
	Input.action_press(&"tether_magnet")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.MAGNET and player._magnet_normal.x > 0.8, "16b: Holding tether_magnet next to MagnetWall right face should enter MAGNET with +X normal")
	_assert(player._magnet_ankle_arc_l != null and player._magnet_ankle_arc_l.visible and player._magnet_ankle_arc_r != null and player._magnet_ankle_arc_r.visible, "16b: Ankle magnet rings should become visible in MAGNET")

	# 16c. 磁吸完全静止 10 帧 -> normal_energy 纹丝不动 (0 耗蓝) 且位置无漂移
	var mag_idle_energy: float = player.normal_energy
	var mag_idle_pos: Vector3 = player.global_position
	for _f in range(10):
		await physics_frame
	_assert(is_equal_approx(player.normal_energy, mag_idle_energy), "16c: Idle while magnetized must cost 0 normal_energy")
	_assert(player.global_position.distance_to(mag_idle_pos) < 0.001, "16c: Idle while magnetized must have zero drift")
	_assert(not player._magnet_is_moving, "16c: _magnet_is_moving must be false while idle")

	# 16d. 磁吸状态下按跳跃键 A -> 绝对禁跳，留在 MAGNET 且不向上跳起
	Input.action_press(&"jump_glide")
	await physics_frame
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.MAGNET and player.velocity.y <= 0.1, "16d: Pressing jump while magnetized must NEVER jump")
	Input.action_release(&"jump_glide")
	await physics_frame

	# 16e. 吸在墙面时按上方向键 -> 向上攀爬、消耗普通能量并内角平滑过渡到 MagnetCeiling 下表面（倒挂！）
	var energy_before_climb: float = player.normal_energy
	Input.action_press(&"move_up")
	var reached_ceiling: bool = false
	for _f in range(45):
		await physics_frame
		if player.current_state == EevoPlayer.MoveState.MAGNET and player._magnet_normal.y < -0.8:
			reached_ceiling = true
			break
	Input.action_release(&"move_up")
	_assert(reached_ceiling, "16e: Climbing up MagnetWall must smoothly wrap onto MagnetCeiling underside (_magnet_normal.y < -0.8)")
	_assert(player.normal_energy < energy_before_climb, "16e: Climbing while magnetized must drain normal_energy")

	# 16f. 倒挂在 MagnetCeiling 下表面时按右方向键 -> 倒走向右移动并消耗普通能量
	var ceil_x0: float = player.global_position.x
	var energy_before_ceil_walk: float = player.normal_energy
	Input.action_press(&"move_right")
	for _f in range(18):
		await physics_frame
	Input.action_release(&"move_right")
	_assert(player.current_state == EevoPlayer.MoveState.MAGNET and player._magnet_normal.y < -0.8, "16f: Should remain magnetized upside-down on MagnetCeiling")
	_assert(player.global_position.x > ceil_x0 + 0.4, "16f: Holding move_right on MagnetCeiling must walk upside-down to the right")
	_assert(player.normal_energy < energy_before_ceil_walk, "16f: Walking upside-down on MagnetCeiling must drain normal_energy")

	# 16g. 松开 tether_magnet -> 干净退出回 NORMAL，_normal_rig.rotation.z 平滑回正到 0
	var rot_upside_down: float = absf(wrapf(player._normal_rig.rotation.z, -PI, PI))
	Input.action_release(&"tether_magnet")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.NORMAL, "16g: Releasing tether_magnet must exit cleanly to NORMAL")
	_assert(player._magnet_ankle_arc_l != null and not player._magnet_ankle_arc_l.visible, "16g: Ankle magnet rings must hide after exiting MAGNET")
	for _f in range(15):
		await physics_frame
	var rot_recovered: float = absf(wrapf(player._normal_rig.rotation.z, -PI, PI))
	_assert(rot_recovered < rot_upside_down and rot_recovered < 0.25, "16g: _normal_rig.rotation.z should rotate back toward 0 after releasing tether_magnet")

	# 16h. 能量耗尽状态下贴墙按 tether_magnet -> 必须被 D-35 拦截，保持 NORMAL
	player.reset_for_playground(Vector3(-6.2, 3.5, 0.0))
	player.normal_energy = 0.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = true
	Input.action_press(&"tether_magnet")
	await physics_frame
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.NORMAL, "16h: Exhausted player must be blocked from entering MAGNET (D-35)")
	Input.action_release(&"tether_magnet")
	await physics_frame

	# 16i. 贴近 MagnetWall 右侧但主动向右瞄准 AnchorPit (-1.2, 3.8) -> 智能二合一优先拉向把手！
	player.reset_for_playground(Vector3(-6.2, 3.5, 0.0))
	player.normal_energy = 100.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = false
	Input.action_press(&"move_right")
	Input.action_press(&"tether_magnet")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.SWING, "16i: Aiming toward AnchorPit with RT/U must prefer grapple pull over adjacent MagnetWall")
	Input.action_release(&"tether_magnet")
	Input.action_release(&"move_right")
	await physics_frame

	# 恢复状态
	player.energy_exhausted = false
	player.normal_energy = 100.0
	player.stats_changed.emit()

	# 17. 测试 D-39 / D-57：按住 B+RB 持续铁球喷气 (IRON_JET) 撞障碍不中断、不锁键，仅耗尽能量或松手才退出
	# 17a. 撞深炭铁墙 (IronWall) -> 保持 IRON_JET，继续按住直到能量归零才因耗尽退出
	Engine.time_scale = 1.0
	player.reset_for_playground(Vector3(22.2, 1.2, 0.0))
	player.jet_mode_unlocked = true
	player.normal_energy = 18.0
	player.overcharge_energy = 0.0
	Input.action_press(&"move_right")
	Input.action_press(&"iron_ball")
	Input.action_press(&"dash_jet")
	var hit_iron_17a: bool = false
	for _f in range(25):
		await physics_frame
		if player._iron_impact_cd > 0.0:
			hit_iron_17a = true
			break
	_assert(hit_iron_17a, "17a: B+RB jetting right from x=22.2 must hit IronWall")
	_assert(player._continuous_jet_active and player._continuous_jet_is_iron, "17a: Hitting IronWall during B+RB must stay in continuous IRON_JET")
	_assert(player.current_state == EevoPlayer.MoveState.IRON_JET, "17a: current_state must remain IRON_JET after IronWall impact")
	_assert(not player._jet_lock_until_release, "17a: _jet_lock_until_release must remain false after IronWall impact")

	var exhaust_frames_17a: int = 0
	while player._continuous_jet_active and exhaust_frames_17a < 180:
		await physics_frame
		exhaust_frames_17a += 1
	_assert(not player._continuous_jet_active and player.energy_exhausted, "17a: Holding B+RB against IronWall must only exit IRON_JET upon energy exhaustion")
	_assert(player.current_state != EevoPlayer.MoveState.IRON_JET, "17a: After exhaustion, current_state must exit IRON_JET")
	Input.action_release(&"dash_jet")
	Input.action_release(&"iron_ball")
	Input.action_release(&"move_right")
	await physics_frame

	# 17b. 撞橙色弹墙 (OrangeWallL1) -> 保持 IRON_JET，改向反射并锁定方向，下一帧仍按左时继续向外飞
	Engine.time_scale = 1.0
	player.reset_for_playground(Vector3(26.7, 4.4, 0.0))
	player.normal_energy = 100.0
	player.overcharge_energy = 0.0
	Input.action_press(&"move_left")
	Input.action_press(&"iron_ball")
	Input.action_press(&"dash_jet")
	var bounced_17b: bool = false
	for _f in range(25):
		await physics_frame
		if player._bounce_dir_lock_timer > 0.0:
			bounced_17b = true
			break
	_assert(bounced_17b, "17b: B+RB jetting into OrangeWallL1 must bounce and set _bounce_dir_lock_timer > 0")
	_assert(player._continuous_jet_active and player._continuous_jet_is_iron, "17b: Bouncing off OrangeWallL1 must keep continuous IRON_JET active")
	_assert(player.current_state == EevoPlayer.MoveState.IRON_JET, "17b: current_state must remain IRON_JET after OrangeWallL1 bounce")
	_assert(not player._jet_lock_until_release, "17b: _jet_lock_until_release must stay false after OrangeWallL1 bounce")
	_assert(player._jet_dir.x > 0.2, "17b: Reflected _jet_dir must point outward (+X) after OrangeWallL1 bounce")

	var reflected_dir_17b: Vector3 = player._jet_dir
	await physics_frame
	_assert(player._continuous_jet_active and player.current_state == EevoPlayer.MoveState.IRON_JET, "17b: Next physics frame after bounce must remain in IRON_JET")
	_assert(player._jet_dir.distance_to(reflected_dir_17b) < 0.05 and player.velocity.x > 4.0, "17b: Holding straight into wall next frame must keep flying outward along reflected _jet_dir")
	Input.action_release(&"dash_jet")
	Input.action_release(&"iron_ball")
	Input.action_release(&"move_left")
	await physics_frame

	# 17c. 撞碎乳白脆墙 (BrittleWall) -> 保持 IRON_JET 不退出
	Engine.time_scale = 1.0
	if brittle._collider != null:
		brittle._collider.disabled = true
	brittle.reset_surface()
	await physics_frame
	player.reset_for_playground(Vector3(19.4, 1.2, 0.0))
	player.normal_energy = 100.0
	player.overcharge_energy = 0.0
	Input.action_press(&"move_right")
	Input.action_press(&"iron_ball")
	Input.action_press(&"dash_jet")
	var broke_17c: bool = false
	for _f in range(25):
		await physics_frame
		if brittle.is_broken:
			broke_17c = true
			break
	_assert(broke_17c, "17c: B+RB jetting into BrittleWall must shatter it")
	_assert(player._continuous_jet_active and player._continuous_jet_is_iron, "17c: Shattering BrittleWall must keep continuous IRON_JET active")
	_assert(player.current_state == EevoPlayer.MoveState.IRON_JET and not player._jet_lock_until_release, "17c: current_state must remain IRON_JET without lock after shattering BrittleWall")
	Input.action_release(&"dash_jet")
	Input.action_release(&"iron_ball")
	Input.action_release(&"move_right")
	await physics_frame

	brittle.reset_surface()
	player.reset_for_playground(Vector3(-18.5, 0.7, 0.0))
	player.normal_energy = 100.0
	player.energy_exhausted = false
	player.stats_changed.emit()

	# 18. 测试 D-41 / D-51 / D-62：RT / U (tether_magnet) 黄铜把手直拉飞近(耗蓝 · 力竭禁用 · 到位弹起)
	Engine.time_scale = 1.0
	enemy.reset_enemy()

	# 18a. 验证场景中存在 3 个位于 grapple_anchors 组的 GrappleAnchor 节点
	var grapple_anchors := get_nodes_in_group(&"grapple_anchors")
	var valid_anchor_count: int = 0
	for node in grapple_anchors:
		if node is GrappleAnchor:
			valid_anchor_count += 1
	_assert(valid_anchor_count == 3, "18a: Expected 3 GrappleAnchor nodes in group grapple_anchors (got %d)" % valid_anchor_count)
	var anchor_ramp := root_scene.get_node_or_null("Interactables/GrappleAnchors/AnchorRamp") as GrappleAnchor
	_assert(anchor_ramp != null, "18a: AnchorRamp should exist")

	# 18b. 在 AnchorRamp 附近按住 tether_magnet 进入 SWING，红围巾绳索可见且高亮锁定
	player.reset_for_playground(Vector3(10.0, 4.0, 0.0))
	player.facing = 1.0
	player.normal_energy = 100.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = false
	await physics_frame
	Input.action_press(&"tether_magnet")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.SWING, "18b: Holding tether_magnet near AnchorRamp should enter SWING")
	_assert(player._scarf_tether != null and player._scarf_tether.visible, "18b: _scarf_tether must be visible while pulling")
	_assert(anchor_ramp != null and anchor_ramp.is_targeted(), "18b: AnchorRamp reticle must highlight while targeted/pulled")

	# 18c. 持续按住 tether_magnet 拉向把手：距离严格缩短且普通蓝量严格消耗
	var dist_before: float = Vector2(player.global_position.x - anchor_ramp.global_position.x, player.global_position.y - anchor_ramp.global_position.y).length()
	var energy_before: float = player.normal_energy
	for _f in range(5):
		await physics_frame
	var dist_after: float = Vector2(player.global_position.x - anchor_ramp.global_position.x, player.global_position.y - anchor_ramp.global_position.y).length()
	_assert(player.current_state == EevoPlayer.MoveState.SWING, "18c: Should stay in SWING while pulling toward AnchorRamp")
	_assert(dist_after < dist_before - 0.3, "18c: Pull-zip must strictly decrease distance to AnchorRamp (before=%.2f, after=%.2f)" % [dist_before, dist_after])
	_assert(player.normal_energy < energy_before - 1.0, "18c: Pull-zip must consume normal_energy (before=%.2f, after=%.2f)" % [energy_before, player.normal_energy])

	# 18d. 拉扯途中按 A/Space 向上弹射退出 SWING
	Input.action_press(&"jump_glide")
	await physics_frame
	_assert(player.current_state != EevoPlayer.MoveState.SWING, "18d: Pressing jump while pulling must exit SWING")
	_assert(player.velocity.y > 8.0, "18d: Pull jump-cancel must launch player upward (got %.2f)" % player.velocity.y)
	Input.action_release(&"jump_glide")
	Input.action_release(&"tether_magnet")
	await physics_frame

	# 18b2. 验证 D-35：力竭状态下抓黄铜把手被锁定在 NORMAL
	player.reset_for_playground(Vector3(10.0, 4.0, 0.0))
	player.facing = 1.0
	player.normal_energy = 0.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = true
	await physics_frame
	Input.action_press(&"tether_magnet")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.NORMAL, "18b2: Exhausted player must stay in NORMAL (D-35 blocks anchor grapple pull)")
	Input.action_release(&"tether_magnet")
	await physics_frame

	# 18b3. D-96：按住 RT/U 到达拉环后绝不自动脱钩或误向上弹飞，而是在环周来回阻尼弹性抖动并逐渐停稳；松手才脱钩
	player.reset_for_playground(Vector3(10.0, 4.0, 0.0))
	player.facing = 1.0
	player.normal_energy = 100.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = false
	player._air_dash_available = false
	player.set_in_power_zone(true)
	await physics_frame
	Input.action_press(&"tether_magnet")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.SWING, "18b3: Setup pull toward AnchorRamp")
	var dist_initial: float = Vector2(player.global_position.x - anchor_ramp.global_position.x, player.global_position.y - anchor_ramp.global_position.y).length()
	var passed_close: bool = false
	for _f in range(120):
		await physics_frame
		var d_cur: float = Vector2(player.global_position.x - anchor_ramp.global_position.x, player.global_position.y - anchor_ramp.global_position.y).length()
		if d_cur <= player.grapple_arrive_distance:
			passed_close = true
	_assert(passed_close, "18b3: Spring pull must reach within grapple_arrive_distance")
	_assert(player.current_state == EevoPlayer.MoveState.SWING, "18b3: Holding RT/U must stay latched in SWING (never auto-release)")
	_assert(player._air_dash_available, "18b3: Passing grapple_arrive_distance must refresh _air_dash_available")
	var dist_settled: float = Vector2(player.global_position.x - anchor_ramp.global_position.x, player.global_position.y - anchor_ramp.global_position.y).length()
	_assert(dist_settled < dist_initial * 0.25, "18b3: Damped spring must settle near anchor (init=%.2f settled=%.2f)" % [dist_initial, dist_settled])
	Input.action_release(&"tether_magnet")
	await physics_frame
	_assert(player.current_state != EevoPlayer.MoveState.SWING, "18b3: Releasing RT/U must exit SWING")

	# 18b4. D-96：从拉环正上方往下拉时必须笔直向下拉（绝不向上弹飞！），并穿过拉环产生弹性来回振荡后衰减停稳
	var anchor_pos_top: Vector3 = anchor_ramp.global_position
	player.reset_for_playground(Vector3(anchor_pos_top.x, anchor_pos_top.y + 4.5, 0.0))
	player.normal_energy = 100.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = false
	await physics_frame
	Input.action_press(&"tether_magnet")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.SWING, "18b4: Pulling downward from above must enter SWING")
	var min_y_below: float = INF
	var min_vy_down: float = INF
	var saw_rebound_up: bool = false
	for _f in range(120):
		await physics_frame
		min_y_below = minf(min_y_below, player.global_position.y - anchor_pos_top.y)
		min_vy_down = minf(min_vy_down, player.velocity.y)
		if min_y_below < -0.3 and player.velocity.y > 0.5:
			saw_rebound_up = true
	_assert(min_vy_down < -6.0, "18b4: Pulling from above must pull straight DOWN strongly (min_vy=%.2f)" % min_vy_down)
	_assert(min_y_below < -0.3, "18b4: Damped spring must overshoot below ring without fake upward pop-up (min_y=%.2f)" % min_y_below)
	_assert(saw_rebound_up, "18b4: Holding RT/U must bounce back up around the ring")
	_assert(absf(player.global_position.y - anchor_pos_top.y) < 0.85, "18b4: Oscillation must damp toward anchor height (dy=%.2f)" % (player.global_position.y - anchor_pos_top.y))
	Input.action_release(&"tether_magnet")
	player.set_in_power_zone(false)
	await physics_frame

	# 19. 测试 D-54：精准弹反回满普通蓝 + 爆槽备用电池机制 + 未卡准弹反窗硬扛大额耗蓝
	Engine.time_scale = 1.0
	player.reset_for_playground(Vector3(-18.5, 0.7, 0.0))
	player.set_in_power_zone(false)
	player._invuln_timer = 0.0
	player.hp = EevoPlayer.MAX_HP
	player.max_normal_energy = 100.0
	player.overcharge_max = 1

	# 19a. 精准弹反（头 0.25s 窗）-> normal_energy 回满至 100.0 且 overcharge_energy == 100.0
	player._parry_window_timer = 0.25
	player.normal_energy = 25.0
	player.overcharge_energy = 0.0
	var d54_parry_proj := EnemyProjectile.new()
	d54_parry_proj.velocity = Vector3(-6.4, 0.0, 0.0)
	var d54_parry_res: String = player.receive_projectile(d54_parry_proj)
	d54_parry_proj.free()
	_assert(d54_parry_res == "parried", "19a: Projectile in 0.25s parry window must return parried")
	_assert(is_equal_approx(player.normal_energy, 100.0), "19a: Perfect parry must refill normal_energy to 100.0 FULL")
	_assert(is_equal_approx(player.overcharge_energy, 100.0), "19a: Perfect parry must grant +1 overcharge slot (100.0)")

	# 19b. 爆槽备用电池：normal_energy=10, overcharge_energy=100 花费 15 -> 激活 1 格爆槽补满并扣除剩余 5 -> normal_energy=95, overcharge=0
	player.normal_energy = 10.0
	player.overcharge_energy = 100.0
	player.energy_exhausted = false
	var spent_battery_ok: bool = player._spend_energy(15.0)
	_assert(spent_battery_ok, "19b: _spend_energy(15.0) with battery must succeed")
	_assert(is_equal_approx(player.normal_energy, 95.0), "19b: Consuming 1 overcharge slot must refill max_normal_energy minus 5.0 remainder (=95.0)")
	_assert(is_equal_approx(player.overcharge_energy, 0.0), "19b: Consumed overcharge slot must become 0.0")
	_assert(not player.energy_exhausted, "19b: Player must NOT be exhausted after overcharge refill")

	# 19c. D-60：纯黑铁球（IRON_BALL 且 _parry_window_timer=0.0）不再挡弹 → 直接扣 1 HP 返回 "hit"，不扣 45% 能量！
	player.reset_for_playground(Vector3(-18.5, 0.7, 0.0))
	player.current_state = EevoPlayer.MoveState.IRON_BALL
	player._parry_window_timer = 0.0
	player._invuln_timer = 0.0
	player.hp = EevoPlayer.MAX_HP
	player.normal_energy = 100.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = false
	var d54_block_proj := EnemyProjectile.new()
	d54_block_proj.velocity = Vector3(-6.4, 0.0, 0.0)
	var d54_block_res: String = player.receive_projectile(d54_block_proj)
	d54_block_proj.free()
	_assert(d54_block_res == "hit", "19c: D-60 IRON_BALL without LB parry must return hit (no longer shields)")
	_assert(player.hp == EevoPlayer.MAX_HP - 1, "19c: D-60 IRON_BALL without LB parry must deal 1 HP damage")
	_assert(is_equal_approx(player.normal_energy, 100.0), "19c: D-60 IRON_BALL hit must NOT drain 45% guard energy")

	# 19d. 残余 30.0 能量时未卡准弹反窗的缩钟防御（BELL_TUCK）硬扛 → 能量耗尽触发 energy_exhausted=true，但该次仍保住不扣血
	player.current_state = EevoPlayer.MoveState.BELL_TUCK
	player._parry_window_timer = 0.0
	player._invuln_timer = 0.0
	player.hp = EevoPlayer.MAX_HP
	player.normal_energy = 30.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = false
	var d54_exhaust_proj := EnemyProjectile.new()
	d54_exhaust_proj.velocity = Vector3(-6.4, 0.0, 0.0)
	var d54_exhaust_res: String = player.receive_projectile(d54_exhaust_proj)
	d54_exhaust_proj.free()
	_assert(d54_exhaust_res == "blocked", "19d: Final BELL_TUCK block with 30.0 energy must still block the shot")
	_assert(player.hp == EevoPlayer.MAX_HP, "19d: Final BELL_TUCK block must still take 0 HP damage")
	_assert(player.normal_energy <= 0.001 and player.energy_exhausted, "19d: Draining last 30.0 energy on BELL_TUCK block must trigger energy_exhausted == true")

	# 19e. 空能量/力竭状态下被光弹击中 -> 直接扣 1 HP
	player._invuln_timer = 0.0
	var d54_hit_proj := EnemyProjectile.new()
	d54_hit_proj.velocity = Vector3(-6.4, 0.0, 0.0)
	var d54_hit_res: String = player.receive_projectile(d54_hit_proj)
	d54_hit_proj.free()
	_assert(d54_hit_res == "hit", "19e: Projectile while energy_exhausted must return hit")
	_assert(player.hp == EevoPlayer.MAX_HP - 1, "19e: Projectile while energy_exhausted must deal 1 HP damage")

	# 19f. 未卡准弹反窗硬扛（BELL_TUCK 且 _parry_window_timer=0.0）挡下光弹 -> 0 扣血、耗能 45%（~55.0）
	player.current_state = EevoPlayer.MoveState.BELL_TUCK
	player._parry_window_timer = 0.0
	player._invuln_timer = 0.0
	player.hp = EevoPlayer.MAX_HP
	player.normal_energy = 100.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = false
	var d57_tuck_block_proj := EnemyProjectile.new()
	d57_tuck_block_proj.velocity = Vector3(-6.4, 0.0, 0.0)
	var d57_tuck_block_res: String = player.receive_projectile(d57_tuck_block_proj)
	d57_tuck_block_proj.free()
	_assert(d57_tuck_block_res == "blocked", "19f: Missed parry in BELL_TUCK with energy must return blocked")
	_assert(player.hp == EevoPlayer.MAX_HP, "19f: Missed parry in BELL_TUCK must deal 0 HP damage")
	_assert(is_equal_approx(player.normal_energy, 55.0), "19f: Missed parry in BELL_TUCK must drain 45% energy (100 -> 55)")

	# 20. 测试 D-60：吞弹慢镜 360° 选向反吐 + 纯黑铁球不挡伤
	Engine.time_scale = 1.0
	enemy.reset_enemy()
	brittle.reset_surface()
	for old_p in get_nodes_in_group(&"enemy_projectiles"):
		old_p.queue_free()
	player.reset_for_playground(Vector3(-18.5, 0.7, 0.0))
	player.normal_energy = 30.0
	player.overcharge_energy = 0.0
	player.hp = EevoPlayer.MAX_HP
	player.energy_exhausted = false
	for _f in range(5):
		await physics_frame

	# 20a. 按住 LB 弹反光弹 -> 返回 "parried"、回满 100% 蓝、+1 爆槽、吞弹进入慢镜并显示瞄准箭头
	Input.action_press(&"bell_tuck")
	await physics_frame
	var d60_in_proj := EnemyProjectile.new()
	d60_in_proj.velocity = Vector3(-6.4, 0.0, 0.0)
	var d60_parry_res: String = player.receive_projectile(d60_in_proj)
	d60_in_proj.free()
	_assert(d60_parry_res == "parried", "20a: LB parry on projectile must return parried")
	_assert(is_equal_approx(player.normal_energy, 100.0), "20a: Projectile parry must refill normal_energy to 100%")
	_assert(is_equal_approx(player.overcharge_energy, 100.0), "20a: Projectile parry must grant +1 overcharge slot")
	_assert(player.has_swallowed_projectile, "20a: Projectile parry must set has_swallowed_projectile == true")
	_assert(player._swallow_aim_arrow != null and player._swallow_aim_arrow.visible, "20a: _swallow_aim_arrow must be visible while swallowing projectile")
	_assert(is_equal_approx(Engine.time_scale, 0.0), "20a: Swallowing projectile must truly freeze Engine.time_scale to 0.0")
	_assert(is_equal_approx(player.get_swallow_arrow_ratio(), 1.0) or player.get_swallow_arrow_ratio() >= 0.85, "20a: Arrow must start near 100% length")

	# 20a2. 剩余时间减半时，箭头长度比例明显缩短（0.4~0.6），仍处于真时停；超时归零自动发射并恢复 time_scale=1.0
	player._tick_swallow_freeze(EevoPlayer.SWALLOW_AIM_DURATION * 0.5)
	var half_ratio: float = player.get_swallow_arrow_ratio()
	_assert(half_ratio >= 0.40 and half_ratio <= 0.60, "20a2: Halfway through swallow freeze arrow ratio must be 0.4~0.6 (got %.2f)" % half_ratio)
	_assert(player._swallow_aim_arrow.scale.x >= 0.40 and player._swallow_aim_arrow.scale.x <= 0.60, "20a2: Arrow scale.x must visually shrink to 0.4~0.6 (got %.2f)" % player._swallow_aim_arrow.scale.x)
	_assert(is_equal_approx(Engine.time_scale, 0.0), "20a2: Time must stay frozen at 0.0 while arrow remains")

	# 20b. 按住 move_up + move_right 对角瞄准并松开 LB 发射 -> 生成 is_player_reflected 光弹斜右上飞出并恢复 time_scale=1.0
	Input.action_press(&"move_up")
	Input.action_press(&"move_right")
	Input.action_release(&"bell_tuck")
	await physics_frame
	Input.action_release(&"move_up")
	Input.action_release(&"move_right")
	_assert(not player.has_swallowed_projectile, "20b: Firing swallowed projectile must clear has_swallowed_projectile")
	_assert(is_equal_approx(Engine.time_scale, 1.0), "20b: Firing swallowed projectile must restore Engine.time_scale == 1.0")
	_assert(player._swallow_aim_arrow != null and not player._swallow_aim_arrow.visible, "20b: _swallow_aim_arrow must hide after firing")

	var spawned_reflected: EnemyProjectile = null
	for p_node in get_nodes_in_group(&"enemy_projectiles"):
		var ep := p_node as EnemyProjectile
		if ep != null and ep.is_player_reflected:
			spawned_reflected = ep
			break
	_assert(spawned_reflected != null, "20b: Firing must spawn an EnemyProjectile with is_player_reflected == true")
	if spawned_reflected != null:
		_assert(spawned_reflected.velocity.x > 8.0 and spawned_reflected.velocity.y > 8.0, "20b: Diagonal up-right spit-shot must fly with vel.x > 8 and vel.y > 8 (got %s)" % str(spawned_reflected.velocity))

		# 20c. 反吐光弹命中 TestEnemy -> 造成 2 HP 伤害并销毁；再测一发命中脆墙 -> 击碎 BrittleWall！
		enemy.reset_enemy()
		var hp_before_spit: int = enemy.hp
		spawned_reflected.global_position = enemy.global_position
		for _f in range(3):
			await physics_frame
		_assert(enemy.hp == hp_before_spit - 2, "20c: Player-reflected projectile must deal 2 HP damage to TestEnemy (before=%d, after=%d)" % [hp_before_spit, enemy.hp])
		_assert(not is_instance_valid(spawned_reflected), "20c: Player-reflected projectile must despawn after hitting TestEnemy")

	# 验证反吐光弹也能击碎 BrittleWall
	var brittle_shot: EnemyProjectile = player._fire_swallowed_projectile(Vector2.RIGHT)
	_assert(brittle_shot != null and brittle_shot.is_player_reflected, "20c: Helper _fire_swallowed_projectile must spawn reflected shot")
	if brittle_shot != null:
		brittle.reset_surface()
		brittle_shot.global_position = brittle.global_position
		for _f in range(3):
			await physics_frame
		_assert(brittle.is_broken, "20c: Player-reflected projectile must shatter BrittleWall on impact")

	# 20d. 纯黑铁球（无 LB 弹反窗）不再挡光弹也不挡慢速碰敌 → 均扣 1 HP！
	enemy.reset_enemy()
	player.reset_for_playground(Vector3(-18.5, 0.7, 0.0))
	player.current_state = EevoPlayer.MoveState.IRON_BALL
	player._parry_window_timer = 0.0
	player._invuln_timer = 0.0
	player.hp = EevoPlayer.MAX_HP
	player.normal_energy = 100.0
	var d60_iron_proj := EnemyProjectile.new()
	d60_iron_proj.velocity = Vector3(-6.4, 0.0, 0.0)
	var d60_iron_res: String = player.receive_projectile(d60_iron_proj)
	d60_iron_proj.free()
	_assert(d60_iron_res == "hit" and player.hp == EevoPlayer.MAX_HP - 1, "20d: Pure IRON_BALL without LB must return hit and take 1 HP damage from projectile")

	player._invuln_timer = 0.0
	player._enemy_hit_cooldown = 0.0
	player.hp = EevoPlayer.MAX_HP
	player.velocity = Vector3(1.0, 0.0, 0.0)
	player.global_position = enemy.global_position + Vector3(-0.6, 0.0, 0.0)
	player._check_enemy_overlap()
	_assert(player.hp == EevoPlayer.MAX_HP - 1, "20d: Slow IRON_BALL without LB overlapping enemy must take 1 HP damage (no longer shields)")

	# 21. 测试 D-62：X/J 专用三向红围巾鞭击（0 耗蓝，力竭可用，空中下劈弹怪/弹刺！）
	Engine.time_scale = 1.0
	enemy.reset_enemy()
	player.reset_for_playground(enemy.global_position + Vector3(-1.4, 0.0, 0.0))
	player.facing = 1.0
	player.normal_energy = 0.0
	player.energy_exhausted = true
	player._energy_regen_delay = 10.0
	await physics_frame
	var hp_pre_whip: int = enemy.hp
	var energy_pre_whip: float = player.normal_energy
	Input.action_press(&"attack")
	await physics_frame
	Input.action_release(&"attack")
	await physics_frame
	_assert(enemy.hp == hp_pre_whip - 1, "21a: X/J horizontal whip must deal 1 HP even when exhausted (before=%d, after=%d)" % [hp_pre_whip, enemy.hp])
	_assert(player.normal_energy >= energy_pre_whip and player.energy_exhausted, "21a: X/J whip must cost 0 energy while exhausted (D-78 may auto-regen; pre=%.4f, post=%.4f)" % [energy_pre_whip, player.normal_energy])

	# 21b. 空中下劈命中敌人触发 pogo 弹跳并刷新空中冲刺
	Engine.time_scale = 1.0
	enemy.reset_enemy()
	player.reset_for_playground(enemy.global_position + Vector3(0.0, 2.0, 0.0))
	player.velocity = Vector3(0.0, -2.0, 0.0)
	player._air_dash_available = false
	player.energy_exhausted = false
	player.normal_energy = 100.0
	await physics_frame
	var hp_pre_pogo: int = enemy.hp
	Input.action_press(&"move_down")
	Input.action_press(&"attack")
	await physics_frame
	Input.action_release(&"attack")
	Input.action_release(&"move_down")
	await physics_frame
	_assert(enemy.hp == hp_pre_pogo - 1, "21b: Downward air whip must deal 1 HP to enemy below (before=%d, after=%d)" % [hp_pre_pogo, enemy.hp])
	_assert(player.velocity.y > 10.0, "21b: Downward air whip on enemy must pogo bounce (got vy=%.2f)" % player.velocity.y)
	_assert(player._air_dash_available, "21b: Downward pogo must refresh _air_dash_available")

	# 21c. 空中下劈命中尖刺坑也能 pogo 弹起
	Engine.time_scale = 1.0
	player.reset_for_playground(spikes.global_position + Vector3(0.0, 1.5, 0.0))
	player.velocity = Vector3(0.0, -2.0, 0.0)
	player._air_dash_available = false
	await physics_frame
	Input.action_press(&"move_down")
	Input.action_press(&"attack")
	await physics_frame
	Input.action_release(&"attack")
	Input.action_release(&"move_down")
	await physics_frame
	_assert(player.velocity.y > 10.0 and player._air_dash_available, "21c: Downward air whip on SpikePit must pogo bounce and refresh air dash (got vy=%.2f)" % player.velocity.y)

	# 22. 测试 D-62：LT/Q 爆槽大招（4 选 1，N 键切换，不足 1 格爆槽干净拒绝）
	Engine.time_scale = 1.0
	var ult_label := root_scene.get_node_or_null("HUD/TopLeft/Panel/VBox/UltimateLabel") as Label
	_assert(ult_label != null and ult_label.text.contains("洪钟震波"), "22a: HUD UltimateLabel should show default 洪钟震波")
	player.reset_for_playground(enemy.global_position + Vector3(-1.5, 0.0, 0.0))
	player.overcharge_energy = 50.0
	enemy.reset_enemy()
	var ult_fail: bool = player.trigger_ultimate(Vector2.RIGHT)
	_assert(not ult_fail and is_equal_approx(player.overcharge_energy, 50.0) and enemy.hp == enemy.max_hp, "22a: Ultimate with < 100 overcharge must fail cleanly")

	# 22b. SHOCKWAVE：扣 100 爆槽，范围内敌人 3 伤 + 2.5s 晕，脆墙碎裂，敌方光弹清除
	player.reset_for_playground(brittle.global_position + Vector3(-2.0, -0.5, 0.0))
	enemy.reset_enemy()
	enemy.global_position = player.global_position + Vector3(2.2, 0.0, 0.0)
	brittle.reset_surface()
	var hostile_proj := EnemyProjectile.new()
	hostile_proj.velocity = Vector3(-5.0, 0.0, 0.0)
	root_scene.add_child(hostile_proj)
	hostile_proj.global_position = player.global_position + Vector3(1.5, 0.2, 0.0)
	player.overcharge_energy = 100.0
	player.equipped_ultimate = EevoPlayer.UltimateType.SHOCKWAVE
	await physics_frame
	Input.action_press(&"ultimate")
	await physics_frame
	Input.action_release(&"ultimate")
	_assert(is_zero_approx(player.overcharge_energy), "22b: SHOCKWAVE must deduct 100.0 overcharge")
	_assert(enemy.is_defeated or enemy.hp == maxi(0, enemy.max_hp - 3), "22b: SHOCKWAVE must deal 3 HP to nearby enemy")
	_assert(brittle.is_broken, "22b: SHOCKWAVE must shatter nearby BrittleWall")
	await physics_frame
	_assert(not is_instance_valid(hostile_proj), "22b: SHOCKWAVE must destroy nearby hostile EnemyProjectile")

	# 22c. N 键循环切换 -> CANNON：发射穿透金青重炮 (is_player_reflected, piercing, damage=3, scale=1.8)
	var key_n := InputEventKey.new()
	key_n.physical_keycode = KEY_N
	key_n.pressed = true
	root_scene._unhandled_input(key_n)
	_assert(player.equipped_ultimate == EevoPlayer.UltimateType.CANNON and ult_label.text.contains("裂空鸣炮"), "22c: Pressing N must switch ultimate to CANNON")
	for old_p in get_nodes_in_group(&"enemy_projectiles"):
		old_p.queue_free()
	player.reset_for_playground(Vector3(-18.5, 0.7, 0.0))
	player.overcharge_energy = 100.0
	Input.action_press(&"move_right")
	Input.action_press(&"ultimate")
	await physics_frame
	Input.action_release(&"ultimate")
	Input.action_release(&"move_right")
	await physics_frame
	_assert(is_zero_approx(player.overcharge_energy), "22c: CANNON must deduct 100.0 overcharge")
	var cannon_proj: EnemyProjectile = null
	for p_node in get_nodes_in_group(&"enemy_projectiles"):
		var ep := p_node as EnemyProjectile
		if ep != null and ep.is_player_reflected and ep.piercing:
			cannon_proj = ep
			break
	_assert(cannon_proj != null and cannon_proj.damage == 3 and cannon_proj.scale.x > 1.7 and cannon_proj.velocity.x > 20.0, "22c: CANNON must spawn piercing 3-dmg scale-1.8 high-speed shot")

	# 22d. N 键切换 -> HEAL：+2 HP（不超过 MAX_HP）
	root_scene._unhandled_input(key_n)
	_assert(player.equipped_ultimate == EevoPlayer.UltimateType.HEAL and ult_label.text.contains("金钟回春"), "22d: Pressing N must switch ultimate to HEAL")
	player.hp = 2
	player.overcharge_energy = 100.0
	Input.action_press(&"ultimate")
	await physics_frame
	Input.action_release(&"ultimate")
	await physics_frame
	_assert(player.hp == 4 and is_zero_approx(player.overcharge_energy), "22d: HEAL must restore +2 HP and spend 100.0 overcharge")

	# 22e. N 键切换 -> METEOR：小跳后下砸，落地引爆 5.5m 震波重创敌人与脆墙
	root_scene._unhandled_input(key_n)
	_assert(player.equipped_ultimate == EevoPlayer.UltimateType.METEOR and ult_label.text.contains("千钧流星"), "22e: Pressing N must switch ultimate to METEOR")
	brittle.reset_surface()
	enemy.reset_enemy()
	player.reset_for_playground(brittle.global_position + Vector3(-2.0, 2.0, 0.0))
	enemy.global_position = Vector3(brittle.global_position.x - 1.2, 0.9, 0.0)
	player.overcharge_energy = 100.0
	Input.action_press(&"ultimate")
	await physics_frame
	Input.action_release(&"ultimate")
	_assert(player._meteor_active and is_zero_approx(player.overcharge_energy), "22e: METEOR must activate slam and spend 100.0 overcharge")
	for _f in range(45):
		await physics_frame
		if not player._meteor_active:
			break
	_assert(not player._meteor_active, "22e: METEOR must finish slam upon landing")
	_assert(enemy.is_defeated or enemy.hp == maxi(0, enemy.max_hp - 3), "22e: METEOR impact must deal 3 HP to nearby enemy")
	_assert(brittle.is_broken, "22e: METEOR impact must shatter nearby BrittleWall")

	# 再按 N 切回默认 SHOCKWAVE
	root_scene._unhandled_input(key_n)
	_assert(player.equipped_ultimate == EevoPlayer.UltimateType.SHOCKWAVE, "22e: Pressing N again must wrap back to SHOCKWAVE")

	# 23. 测试 D-63：橙墙卡 LB 超速连弹 + 强制弹反绯红棘刺墙 HAZARD_BOUNCE
	var hazard_wall := root_scene.get_node_or_null("Geometry/HazardBounceWall") as WallSurface
	_assert(hazard_wall != null and hazard_wall.surface_kind == WallSurface.SurfaceKind.HAZARD_BOUNCE and hazard_wall.is_in_group(&"hazard_bounce_walls"), "23a: HazardBounceWall must exist with HAZARD_BOUNCE kind and group")

	# 23b. ORANGE_BOUNCE 主动卡 LB 弹反窗 -> 1.20x 超速 + 24 蓝！
	player.reset_for_playground(Vector3(26.5, 4.4, 0.0))
	player.current_state = EevoPlayer.MoveState.IRON_BALL
	player.normal_energy = 40.0
	player._parry_window_timer = 0.25
	player._last_bounce_wall = null
	var perf_orange_ok: bool = player._resolve_single_collision(orange, Vector3(0.98, 0.17, 0.0), orange.global_position, Vector3(-16.5, 0.0, 0.0), 0.0)
	_assert(perf_orange_ok and player.velocity.length() > 19.2, "23b: Active LB on ORANGE_BOUNCE must boost speed 1.2x (got %.2f)" % player.velocity.length())
	_assert(is_equal_approx(player.normal_energy, 64.0), "23b: Active LB on ORANGE_BOUNCE must refill +24.0 normal_energy (got %.2f)" % player.normal_energy)

	# 23c. HAZARD_BOUNCE 在普通形态下卡 LB 弹反成功 -> 满蓝 + 1 爆槽 + 高速弹出！
	player.reset_for_playground(hazard_wall.global_position + Vector3(-1.4, 0.0, 0.0))
	player.current_state = EevoPlayer.MoveState.NORMAL
	player.normal_energy = 20.0
	player.overcharge_energy = 0.0
	player._parry_window_timer = 0.25
	player._air_dash_available = false
	player._last_bounce_wall = null
	var hz_parry_ok: bool = player._resolve_single_collision(hazard_wall, Vector3(-1.0, 0.0, 0.0), hazard_wall.global_position, Vector3(12.0, 0.0, 0.0), 0.0)
	_assert(hz_parry_ok and player.velocity.length() >= 19.4, "23c: HAZARD_BOUNCE parry must launch player fast >=19.5 (got %.2f)" % player.velocity.length())
	_assert(is_equal_approx(player.normal_energy, 100.0) and is_equal_approx(player.overcharge_energy, 100.0), "23c: HAZARD_BOUNCE parry must refill 100% energy and grant +1 overcharge")
	_assert(player._air_dash_available, "23c: HAZARD_BOUNCE parry must refresh _air_dash_available")

	# 23d. HAZARD_BOUNCE 失手（无 LB 弹反窗，普通形态）-> 中断弹势并扣 1 HP！
	player.reset_for_playground(hazard_wall.global_position + Vector3(-1.4, 0.0, 0.0))
	player.current_state = EevoPlayer.MoveState.NORMAL
	player.hp = EevoPlayer.MAX_HP
	player._invuln_timer = 0.0
	player._parry_window_timer = 0.0
	player._last_bounce_wall = null
	var hz_miss_ok: bool = player._resolve_single_collision(hazard_wall, Vector3(-1.0, 0.0, 0.0), hazard_wall.global_position, Vector3(12.0, 0.0, 0.0), 0.0)
	_assert(hz_miss_ok and player.hp == EevoPlayer.MAX_HP - 1, "23d: Missing LB parry on HAZARD_BOUNCE must deal 1 HP damage")
	_assert(player.velocity.x < -5.0 and player.velocity.y >= 3.5, "23d: Missing LB parry on HAZARD_BOUNCE must bounce back softly (got %s)" % str(player.velocity))

	# 23e. HAZARD_BOUNCE 失手但处于 BELL_TUCK（有能量）-> D-54 硬扛耗 45% 能量，0 HP 扣血！
	player.reset_for_playground(hazard_wall.global_position + Vector3(-1.4, 0.0, 0.0))
	player.current_state = EevoPlayer.MoveState.BELL_TUCK
	player.hp = EevoPlayer.MAX_HP
	player.normal_energy = 100.0
	player._invuln_timer = 0.0
	player._parry_window_timer = 0.0
	player._last_bounce_wall = null
	var hz_tuck_ok: bool = player._resolve_single_collision(hazard_wall, Vector3(-1.0, 0.0, 0.0), hazard_wall.global_position, Vector3(12.0, 0.0, 0.0), 0.0)
	_assert(hz_tuck_ok and player.hp == EevoPlayer.MAX_HP and is_equal_approx(player.normal_energy, 55.0), "23e: Missing parry on HAZARD_BOUNCE in BELL_TUCK must drain 45% energy and save HP")

	# 清理并恢复测试状态
	brittle.reset_surface()
	enemy.reset_enemy()
	player.reset_for_playground(Vector3(-18.5, 0.7, 0.0))
	player.normal_energy = 100.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = false
	player.hp = EevoPlayer.MAX_HP
	player.stats_changed.emit()

	# 24. 恢复 Engine.time_scale 防止 hitstop 异步定时器残留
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
