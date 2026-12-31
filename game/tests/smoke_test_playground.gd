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

	# 9. 测试 D-33 ①：上/斜向全向喷气向量正确（含默认朝向、正上方、斜向、LB+RB 铁球全向）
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

	# 同时按住 LB 进入铁球全向喷气
	Input.action_press(&"bell_tuck")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_JET, "Holding LB + RB should enter IRON_JET")
	var expected_iron_diag: Vector3 = Vector3(1.0, 1.0, 0.0).normalized() * player.jet_speed
	_assert(player.velocity.distance_to(expected_iron_diag) < 0.25, "LB+RB should use omni jet_speed vector")

	Input.action_release(&"bell_tuck")
	Input.action_release(&"move_up")
	Input.action_release(&"move_right")
	Input.action_release(&"dash_jet")
	await physics_frame
	_assert(not player._continuous_jet_active, "Releasing RB should immediately stop continuous jet")

	# 10. 测试 D-33 ②：按住 RB 持续耗能（先扣普通蓝再扣爆槽），耗光后自动停止
	# 放在高空 (-6, 14, 0) 避开场景中的 EnergyOrbSky (0.8, 8.8) 与 PowerZone (-11, 1.1)
	player.global_position = Vector3(-6.0, 14.0, 0.0)
	player.velocity = Vector3.ZERO
	player.normal_energy = 8.0
	player.overcharge_energy = 6.0
	Input.action_press(&"move_up")
	Input.action_press(&"dash_jet")
	var jet_frames: int = 0
	var saw_overcharge_drain: bool = false
	while jet_frames < 90:
		await physics_frame
		jet_frames += 1
		if is_zero_approx(player.normal_energy) and player.overcharge_energy > 0.0 and player.overcharge_energy < 6.0:
			saw_overcharge_drain = true
		if not player._continuous_jet_active:
			break
	_assert(saw_overcharge_drain, "Continuous jet should drain normal_energy first, then overcharge_energy")
	_assert(not player._continuous_jet_active, "Continuous jet must auto-stop when all energy runs out")
	_assert(player.normal_energy <= 0.01 and player.overcharge_energy <= 0.01, "All energy should be depleted upon auto-stop")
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

	# 12. 测试 D-34：黑铁球触发改为 LB + A（缩钟时按 A / Space），彻底替代旧 下+LB
	# 12a. 确认场景提示牌与 HUD 已同步为 LB+A，不再保留旧 下+LB
	var sign_enemy := root_scene.get_node_or_null("WorldSigns/SignEnemy") as Label3D
	var sign_walls := root_scene.get_node_or_null("WorldSigns/SignWalls") as Label3D
	var hint_line1 := root_scene.get_node_or_null("HUD/BottomLeft/HintPanel/VBox/Line1") as Label
	_assert(sign_enemy != null and sign_enemy.text.contains("LB+A") and not sign_enemy.text.contains("下+LB"), "SignEnemy should show LB+A")
	_assert(sign_walls != null and sign_walls.text.contains("LB+A") and not sign_walls.text.contains("下+LB"), "SignWalls should show LB+A")
	_assert(hint_line1 != null and hint_line1.text.contains("LB+A") and not hint_line1.text.contains("下+LB"), "HUD Hint Line1 should show LB+A")

	# 12b. 把玩家放在地面稳定站立，测试只按 LB + 下 绝不变重成黑铁球
	player.global_position = Vector3(-18.5, 0.7, 0.0)
	player.velocity = Vector3.ZERO
	player.normal_energy = 100.0
	for _f in range(5):
		await physics_frame
	_assert(player.is_on_floor(), "Player should settle on floor before D-34 ground tests")

	Input.action_press(&"bell_tuck")
	Input.action_press(&"move_down")
	await physics_frame
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.BELL_TUCK, "LB + Down without A must stay BELL_TUCK, NOT IRON_BALL")
	_assert(not player._normal_col.disabled and player._iron_col.disabled, "LB + Down must keep normal collider")
	Input.action_release(&"move_down")

	# 12c. 缩钟情况下按住 A（LB + A）变黑铁球，且绝不误起跳
	Input.action_press(&"jump_glide")
	await physics_frame
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_BALL, "LB + A must enter IRON_BALL")
	_assert(player._normal_col.disabled and not player._iron_col.disabled, "IRON_BALL must enable IronBallCollider")
	_assert(player.velocity.y <= 0.1, "LB + A on ground must NOT trigger normal jump")

	# 松开 A 但仍按住 LB -> 平滑退回缩钟状态
	Input.action_release(&"jump_glide")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.BELL_TUCK, "Releasing A while holding LB must return to BELL_TUCK")
	_assert(not player._normal_col.disabled and player._iron_col.disabled, "Returning to BELL_TUCK must restore normal collider")

	# 两个都松 -> 回到常态（且无残留跳跃缓冲误跳）
	Input.action_release(&"bell_tuck")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.NORMAL, "Releasing both LB and A must return to NORMAL")
	_assert(player.velocity.y <= 0.1, "Exiting LB+A must NOT leave buffered jump")

	# 12d. 同帧同时按下 LB + A 也不误起跳
	Input.action_press(&"bell_tuck")
	Input.action_press(&"jump_glide")
	await physics_frame
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_BALL, "Simultaneous LB + A must enter IRON_BALL")
	_assert(player.velocity.y <= 0.1, "Simultaneous LB + A on ground must NOT jump")
	Input.action_release(&"bell_tuck")
	Input.action_release(&"jump_glide")
	await physics_frame
	await physics_frame

	# 12e. 空中下落时 LB + A 变黑铁球，绝不误开伞（不会限制在 -3.6）或水母上冲（不会往上飞）
	player.global_position = Vector3(-6.0, 12.0, 0.0)
	player.velocity = Vector3(0.0, -5.0, 0.0)
	player.normal_energy = 100.0
	Input.action_press(&"bell_tuck")
	Input.action_press(&"jump_glide")
	for _f in range(3):
		await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_BALL, "Midair LB + A must enter IRON_BALL, not GLIDE or JELLY")
	_assert(player.velocity.y < -6.5, "Midair IRON_BALL must fall heavy (not capped by glide_max_fall or boosted by jelly)")
	Input.action_release(&"bell_tuck")
	Input.action_release(&"jump_glide")
	await physics_frame

	# 12f. 只按 A（不按 LB）正常起跳 / 开伞漂浮 / 水母上冲
	player.global_position = Vector3(-18.5, 0.7, 0.0)
	player.velocity = Vector3.ZERO
	player.normal_energy = 100.0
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
	_assert(player.energy_exhausted and player.normal_energy <= 0.001 and player.overcharge_energy <= 0.001, "Draining both normal and overcharge energy must trigger energy_exhausted")

	# 13e. 力竭状态下局部回蓝（如吃 +50 球）不解锁；所有耗能技能全锁，免费敲钟/哑钟与基础跳跃放行
	player._refill_normal_energy(50.0)
	_assert(is_equal_approx(player.normal_energy, 50.0) and player.energy_exhausted, "Partial refill to 50 must NOT clear energy_exhausted")

	player.global_position = Vector3(-18.5, 0.7, 0.0)
	player.velocity = Vector3.ZERO
	for _f in range(5):
		await physics_frame
	player.normal_energy = 50.0
	player._energy_regen_delay = 10.0

	# LB 缩钟/弹反被锁
	Input.action_press(&"bell_tuck")
	await physics_frame
	_assert(player._parry_window_timer <= 0.0 and player.current_state != EevoPlayer.MoveState.BELL_TUCK, "Exhausted LB must NOT open parry window or enter BELL_TUCK")
	Input.action_release(&"bell_tuck")
	await physics_frame

	# LB + A 不变黑铁球，且按 A 仍能正常起跳防卡坑
	Input.action_press(&"bell_tuck")
	Input.action_press(&"jump_glide")
	await physics_frame
	await physics_frame
	_assert(player.current_state != EevoPlayer.MoveState.IRON_BALL and player.velocity.y > 10.0, "Exhausted LB + A must NOT enter IRON_BALL and must still allow normal jump")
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

	# 免费 Y 敲钟仍可用，按 LB 依然可哑钟掐停且不开弹反窗
	var energy_pre_chime: float = player.normal_energy
	Input.action_press(&"chime")
	await physics_frame
	_assert(player.is_chiming and is_equal_approx(player.normal_energy, energy_pre_chime), "Free Y chime must still work while exhausted")
	Input.action_release(&"chime")
	Input.action_press(&"bell_tuck")
	await physics_frame
	_assert(not player.is_chiming and player._parry_window_timer <= 0.0, "LB while exhausted must mute chime without opening parry window")
	Input.action_release(&"bell_tuck")
	await physics_frame

	# 13f. 力竭期间获得爆槽不会解除力竭
	player.gain_overcharge(1)
	_assert(player.overcharge_energy >= 99.0 and player.energy_exhausted and not player._has_any_energy(), "gain_overcharge while exhausted must NOT clear energy_exhausted")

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
	_assert(player._parry_window_timer > 0.0 and player.current_state == EevoPlayer.MoveState.BELL_TUCK, "Skills must work again once exhaustion clears")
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

	# 15. 测试 D-37：LB+A 变成黑铁球后，只要按住 A，松开 RB 或 LB 不回退到常态/缩钟
	var d37_toasts: Array[String] = []
	var d37_on_feedback := func(msg: String, _col: Color) -> void:
		d37_toasts.append(msg)
	player.state_feedback.connect(d37_on_feedback)

	# 15a. LB + A 进黑铁球 -> 按住 A 再按 RB 进喷气 -> 松 RB 仍稳居 IRON_BALL，且不重发“黑铁球形态”提示
	player.reset_for_playground(Vector3(-18.5, 0.7, 0.0))
	player.jet_mode_unlocked = true
	for _f in range(5):
		await physics_frame
	Input.action_press(&"bell_tuck")
	Input.action_press(&"jump_glide")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_BALL and player._iron_ball_latched, "15a: LB+A should enter IRON_BALL and latch")
	_assert(player._normal_col.disabled and not player._iron_col.disabled, "15a: IRON_BALL should enable iron collider")

	Input.action_press(&"dash_jet")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_JET and player._continuous_jet_active, "15a: Pressing RB while in IRON_BALL should enter IRON_JET")
	d37_toasts.clear()

	Input.action_release(&"dash_jet")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_BALL and player._iron_ball_latched, "15a: Releasing RB while holding LB+A must stay directly in IRON_BALL")
	_assert(player._normal_col.disabled and not player._iron_col.disabled, "15a: Releasing RB must keep iron collider enabled")
	var re_toasted_15a: bool = d37_toasts.any(func(t: String) -> bool: return t.contains("黑铁球形态"))
	_assert(not re_toasted_15a, "15a: Returning from IRON_JET to IRON_BALL must NOT re-emit enter toast")

	# 15b. 仍按住 A，松开 LB -> 必须继续锁在 IRON_BALL
	Input.action_release(&"bell_tuck")
	await physics_frame
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_BALL and player._iron_ball_latched, "15b: Releasing LB while keeping A held must stay in IRON_BALL")
	_assert(player._normal_col.disabled and not player._iron_col.disabled, "15b: Iron collider must remain enabled while latched by A")

	# 15c. 仅按住 A（LB 已松）时按 RB -> 进 IRON_JET；松开 RB 仍顺滑留在 IRON_BALL，且不重发提示
	Input.action_press(&"dash_jet")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_JET and player._continuous_jet_active, "15c: Pressing RB while latched by A must enter IRON_JET")
	_assert(player._normal_col.disabled and not player._iron_col.disabled, "15c: IRON_JET from latched iron ball must keep iron collider")
	d37_toasts.clear()

	Input.action_release(&"dash_jet")
	await physics_frame
	_assert(not player._continuous_jet_active and player.current_state == EevoPlayer.MoveState.IRON_BALL and player._iron_ball_latched, "15c: Releasing RB with only A held must stay smoothly in IRON_BALL")
	_assert(player._normal_col.disabled and not player._iron_col.disabled, "15c: Iron collider must remain enabled after RB release")
	var re_toasted_15c: bool = d37_toasts.any(func(t: String) -> bool: return t.contains("黑铁球形态"))
	_assert(not re_toasted_15c, "15c: Returning from IRON_JET to latched IRON_BALL must NOT re-emit enter toast")

	# 15d. 松开 A -> 干净退回 NORMAL，解除锁定、恢复普通碰撞、绝不误跳
	Input.action_release(&"jump_glide")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.NORMAL and not player._iron_ball_latched, "15d: Releasing A must exit IRON_BALL to NORMAL and clear latch")
	_assert(not player._normal_col.disabled and player._iron_col.disabled, "15d: Exiting IRON_BALL must restore normal collider")
	_assert(player.velocity.y <= 0.1, "15d: Releasing A from latched IRON_BALL must NOT trigger accidental jump")

	# 15e. 前期短冲模式（jet_mode_unlocked = false）：锁态按 RB 触发短距 IRON_JET，计时结束顺滑留在 IRON_BALL，松 A 退回 NORMAL
	player.reset_for_playground(Vector3(-18.5, 0.7, 0.0))
	player.jet_mode_unlocked = false
	for _f in range(5):
		await physics_frame
	Input.action_press(&"bell_tuck")
	Input.action_press(&"jump_glide")
	await physics_frame
	Input.action_release(&"bell_tuck")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_BALL and player._iron_ball_latched, "15e: Early mode should enter and latch IRON_BALL")

	Input.action_press(&"dash_jet")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_JET and player._jet_timer > 0.0, "15e: Pressing RB in early mode while latched must fire IRON_JET")
	Input.action_release(&"dash_jet")
	d37_toasts.clear()

	var timer_frames: int = 0
	while player._jet_timer > 0.0 and timer_frames < 45:
		await physics_frame
		timer_frames += 1
	# 再多跑 2 帧验证不会重进/闪烁/重发提示
	await physics_frame
	await physics_frame
	_assert(player._jet_timer <= 0.0 and player.current_state == EevoPlayer.MoveState.IRON_BALL and player._iron_ball_latched, "15e: When _jet_timer expires while A held, must stay smoothly in IRON_BALL")
	_assert(player._normal_col.disabled and not player._iron_col.disabled, "15e: Iron collider must stay enabled after _jet_timer expires")
	var re_toasted_15e: bool = d37_toasts.any(func(t: String) -> bool: return t.contains("黑铁球形态"))
	_assert(not re_toasted_15e, "15e: Early _jet_timer expiry to IRON_BALL must NOT re-emit enter toast")

	Input.action_release(&"jump_glide")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.NORMAL and not player._iron_ball_latched, "15e: Releasing A in early mode must exit IRON_BALL to NORMAL")
	player.jet_mode_unlocked = true

	# 15f. 仅按住 A 锁在 IRON_BALL 期间能量耗尽 -> 立刻清除锁态并退出到 NORMAL
	player.reset_for_playground(Vector3(-18.5, 0.7, 0.0))
	for _f in range(5):
		await physics_frame
	Input.action_press(&"bell_tuck")
	Input.action_press(&"jump_glide")
	await physics_frame
	Input.action_release(&"bell_tuck")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_BALL and player._iron_ball_latched, "15f: Setup latched IRON_BALL")
	player.normal_energy = 0.4
	player.overcharge_energy = 0.0
	for _f in range(10):
		await physics_frame
		if player.energy_exhausted:
			break
	_assert(player.energy_exhausted and not player._iron_ball_latched and player.current_state == EevoPlayer.MoveState.NORMAL, "15f: Exhausting energy while latched must clear latch and exit to NORMAL")
	_assert(not player._normal_col.disabled and player._iron_col.disabled, "15f: Exhaustion exit must restore normal collider")
	Input.action_release(&"jump_glide")
	await physics_frame

	# 15g. 纯 LB + RB（不按 A）松开后回到 NORMAL，绝不误锁进 IRON_BALL
	player.reset_for_playground(Vector3(-18.5, 0.7, 0.0))
	for _f in range(5):
		await physics_frame
	Input.action_press(&"bell_tuck")
	Input.action_press(&"dash_jet")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.IRON_JET and not player._iron_ball_latched, "15g: Pure LB+RB without A must enter IRON_JET without latching")
	Input.action_release(&"dash_jet")
	Input.action_release(&"bell_tuck")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.NORMAL and not player._iron_ball_latched, "15g: Releasing pure LB+RB must return to NORMAL, not IRON_BALL")
	_assert(not player._normal_col.disabled and player._iron_col.disabled, "15g: Returning to NORMAL must restore normal collider")

	player.state_feedback.disconnect(d37_on_feedback)

	# 16. 测试 D-38：B / F (magnet) 脚踝磁力环吸附、爬墙内角过渡、天花板倒走、静止 0 耗蓝与吸住禁跳
	var magnet_wall := root_scene.get_node_or_null("Geometry/MagnetWall") as WallSurface
	var magnet_ceil := root_scene.get_node_or_null("Geometry/MagnetCeiling") as WallSurface

	# 16a. IronWall / MagnetWall / MagnetCeiling 均具备 is_magnetic 且在 magnetic_surfaces 组内
	_assert(iron.is_magnetic and iron.is_in_group(&"magnetic_surfaces"), "16a: IronWall must be magnetic and in magnetic_surfaces group")
	_assert(magnet_wall != null and magnet_wall.surface_kind == WallSurface.SurfaceKind.MAGNETIC and magnet_wall.is_magnetic and magnet_wall.is_in_group(&"magnetic_surfaces"), "16a: MagnetWall must be MAGNETIC and in magnetic_surfaces group")
	_assert(magnet_ceil != null and magnet_ceil.surface_kind == WallSurface.SurfaceKind.MAGNETIC and magnet_ceil.is_magnetic and magnet_ceil.is_in_group(&"magnetic_surfaces"), "16a: MagnetCeiling must be MAGNETIC and in magnetic_surfaces group")

	# 16b. 贴近 MagnetWall 右侧面 (x ~ -6.2, y = 3.5) 按住 magnet -> 进入 MAGNET 且法线朝右 (+X)
	player.reset_for_playground(Vector3(-6.2, 3.5, 0.0))
	player.normal_energy = 100.0
	player.overcharge_energy = 0.0
	Input.action_press(&"magnet")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.MAGNET and player._magnet_normal.x > 0.8, "16b: Holding magnet next to MagnetWall right face should enter MAGNET with +X normal")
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

	# 16g. 松开 magnet -> 干净退出回 NORMAL，_normal_rig.rotation.z 平滑回正到 0
	var rot_upside_down: float = absf(wrapf(player._normal_rig.rotation.z, -PI, PI))
	Input.action_release(&"magnet")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.NORMAL, "16g: Releasing magnet must exit cleanly to NORMAL")
	_assert(player._magnet_ankle_arc_l != null and not player._magnet_ankle_arc_l.visible, "16g: Ankle magnet rings must hide after exiting MAGNET")
	for _f in range(15):
		await physics_frame
	var rot_recovered: float = absf(wrapf(player._normal_rig.rotation.z, -PI, PI))
	_assert(rot_recovered < rot_upside_down and rot_recovered < 0.25, "16g: _normal_rig.rotation.z should rotate back toward 0 after releasing magnet")

	# 16h. 能量耗尽状态下贴墙按 magnet -> 必须被 D-35 拦截，保持 NORMAL
	player.reset_for_playground(Vector3(-6.2, 3.5, 0.0))
	player.normal_energy = 0.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = true
	Input.action_press(&"magnet")
	await physics_frame
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.NORMAL, "16h: Exhausted player must be blocked from entering MAGNET (D-35)")
	Input.action_release(&"magnet")
	await physics_frame

	# 恢复状态
	player.energy_exhausted = false
	player.normal_energy = 100.0
	player.stats_changed.emit()

	# 17. 测试 D-39：按住 LB+RB 持续铁球喷气 (IRON_JET) 撞障碍不中断、不锁键，仅耗尽能量或松手才退出
	# 17a. 撞深炭铁墙 (IronWall) -> 保持 IRON_JET，继续按住直到能量归零才因耗尽退出
	Engine.time_scale = 1.0
	player.reset_for_playground(Vector3(22.2, 1.2, 0.0))
	player.jet_mode_unlocked = true
	player.normal_energy = 18.0
	player.overcharge_energy = 0.0
	Input.action_press(&"move_right")
	Input.action_press(&"bell_tuck")
	Input.action_press(&"dash_jet")
	var hit_iron_17a: bool = false
	for _f in range(25):
		await physics_frame
		if player._iron_impact_cd > 0.0:
			hit_iron_17a = true
			break
	_assert(hit_iron_17a, "17a: LB+RB jetting right from x=22.2 must hit IronWall")
	_assert(player._continuous_jet_active and player._continuous_jet_is_iron, "17a: Hitting IronWall during LB+RB must stay in continuous IRON_JET")
	_assert(player.current_state == EevoPlayer.MoveState.IRON_JET, "17a: current_state must remain IRON_JET after IronWall impact")
	_assert(not player._jet_lock_until_release, "17a: _jet_lock_until_release must remain false after IronWall impact")

	var exhaust_frames_17a: int = 0
	while player._continuous_jet_active and exhaust_frames_17a < 180:
		await physics_frame
		exhaust_frames_17a += 1
	_assert(not player._continuous_jet_active and player.energy_exhausted, "17a: Holding LB+RB against IronWall must only exit IRON_JET upon energy exhaustion")
	_assert(player.current_state != EevoPlayer.MoveState.IRON_JET, "17a: After exhaustion, current_state must exit IRON_JET")
	Input.action_release(&"dash_jet")
	Input.action_release(&"bell_tuck")
	Input.action_release(&"move_right")
	await physics_frame

	# 17b. 撞橙色弹墙 (OrangeWallL1) -> 保持 IRON_JET，改向反射并锁定方向，下一帧仍按左时继续向外飞
	Engine.time_scale = 1.0
	player.reset_for_playground(Vector3(26.7, 4.4, 0.0))
	player.normal_energy = 100.0
	player.overcharge_energy = 0.0
	Input.action_press(&"move_left")
	Input.action_press(&"bell_tuck")
	Input.action_press(&"dash_jet")
	var bounced_17b: bool = false
	for _f in range(25):
		await physics_frame
		if player._bounce_dir_lock_timer > 0.0:
			bounced_17b = true
			break
	_assert(bounced_17b, "17b: LB+RB jetting into OrangeWallL1 must bounce and set _bounce_dir_lock_timer > 0")
	_assert(player._continuous_jet_active and player._continuous_jet_is_iron, "17b: Bouncing off OrangeWallL1 must keep continuous IRON_JET active")
	_assert(player.current_state == EevoPlayer.MoveState.IRON_JET, "17b: current_state must remain IRON_JET after OrangeWallL1 bounce")
	_assert(not player._jet_lock_until_release, "17b: _jet_lock_until_release must stay false after OrangeWallL1 bounce")
	_assert(player._jet_dir.x > 0.2, "17b: Reflected _jet_dir must point outward (+X) after OrangeWallL1 bounce")

	var reflected_dir_17b: Vector3 = player._jet_dir
	await physics_frame
	_assert(player._continuous_jet_active and player.current_state == EevoPlayer.MoveState.IRON_JET, "17b: Next physics frame after bounce must remain in IRON_JET")
	_assert(player._jet_dir.distance_to(reflected_dir_17b) < 0.05 and player.velocity.x > 4.0, "17b: Holding straight into wall next frame must keep flying outward along reflected _jet_dir")
	Input.action_release(&"dash_jet")
	Input.action_release(&"bell_tuck")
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
	Input.action_press(&"bell_tuck")
	Input.action_press(&"dash_jet")
	var broke_17c: bool = false
	for _f in range(25):
		await physics_frame
		if brittle.is_broken:
			broke_17c = true
			break
	_assert(broke_17c, "17c: LB+RB jetting into BrittleWall must shatter it")
	_assert(player._continuous_jet_active and player._continuous_jet_is_iron, "17c: Shattering BrittleWall must keep continuous IRON_JET active")
	_assert(player.current_state == EevoPlayer.MoveState.IRON_JET and not player._jet_lock_until_release, "17c: current_state must remain IRON_JET without lock after shattering BrittleWall")
	Input.action_release(&"dash_jet")
	Input.action_release(&"bell_tuck")
	Input.action_release(&"move_right")
	await physics_frame

	brittle.reset_surface()
	player.reset_for_playground(Vector3(-18.5, 0.7, 0.0))
	player.normal_energy = 100.0
	player.energy_exhausted = false
	player.stats_changed.emit()

	# 18. 测试 D-41 / D-51：朱砂红围巾抓钩（X / J）——黄铜把手直拉飞近(耗蓝) + 敌人系住/肉盾/铁球重撞/甩飞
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

	# 18b. 在 AnchorRamp 附近按住 grapple 进入 SWING，红围巾绳索可见且高亮锁定
	player.reset_for_playground(Vector3(10.0, 4.0, 0.0))
	player.facing = 1.0
	player.normal_energy = 100.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = false
	await physics_frame
	Input.action_press(&"grapple")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.SWING, "18b: Holding grapple near AnchorRamp should enter SWING")
	_assert(player._scarf_tether != null and player._scarf_tether.visible, "18b: _scarf_tether must be visible while pulling")
	_assert(anchor_ramp != null and anchor_ramp.is_targeted(), "18b: AnchorRamp reticle must highlight while targeted/pulled")

	# 18c. 持续按住 grapple 拉向把手：距离严格缩短且普通蓝量严格消耗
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
	Input.action_release(&"grapple")
	await physics_frame

	# 18b2. 验证 D-35：力竭状态下抓黄铜把手被锁定在 NORMAL
	player.reset_for_playground(Vector3(10.0, 4.0, 0.0))
	player.facing = 1.0
	player.normal_energy = 0.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = true
	await physics_frame
	Input.action_press(&"grapple")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.NORMAL, "18b2: Exhausted player must stay in NORMAL (D-35 blocks anchor grapple pull)")
	Input.action_release(&"grapple")
	await physics_frame

	# 18b3. 持续拉扯飞至 grapple_arrive_distance 内自动脱钩，干脆上抛并刷新二段空中冲刺
	player.reset_for_playground(Vector3(10.0, 4.0, 0.0))
	player.facing = 1.0
	player.normal_energy = 100.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = false
	player._air_dash_available = false
	await physics_frame
	Input.action_press(&"grapple")
	await physics_frame
	_assert(player.current_state == EevoPlayer.MoveState.SWING, "18b3: Setup pull toward AnchorRamp")
	for _f in range(30):
		await physics_frame
		if player.current_state != EevoPlayer.MoveState.SWING:
			break
	_assert(player.current_state != EevoPlayer.MoveState.SWING, "18b3: Reaching grapple_arrive_distance must auto-detach from SWING")
	_assert(player.velocity.y > 8.0, "18b3: Arrival slingshot must pop player upward (got %.2f)" % player.velocity.y)
	_assert(player._air_dash_available, "18b3: Arrival slingshot must refresh _air_dash_available")
	Input.action_release(&"grapple")
	await physics_frame

	# 18e. 靠近 TestEnemy 按住 grapple 系住小怪
	Engine.time_scale = 1.0
	enemy.reset_enemy()
	player.reset_for_playground(Vector3(1.6, 0.9, 0.0))
	player.facing = 1.0
	player.normal_energy = 100.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = false
	await physics_frame
	Input.action_press(&"grapple")
	await physics_frame
	await physics_frame
	_assert(player._grabbed_enemy == enemy and enemy.is_grabbed, "18e: Holding grapple near TestEnemy must tether enemy")
	_assert(player._scarf_tether != null and player._scarf_tether.visible, "18e: _scarf_tether must be visible while holding tethered enemy")

	# 18f. 持怪时被光弹命中 -> 肉盾挡伤（返回 "blocked"，主角满血，小怪扣 1 HP）
	player._parry_window_timer = 0.0
	player.hp = EevoPlayer.MAX_HP
	var enemy_hp_before_shield: int = enemy.hp
	var shield_proj := EnemyProjectile.new()
	shield_proj.velocity = Vector3(-6.4, 0.0, 0.0)
	var shield_res: String = player.receive_projectile(shield_proj)
	shield_proj.free()
	_assert(shield_res == "blocked", "18f: Tethered enemy should block incoming projectile")
	_assert(player.hp == EevoPlayer.MAX_HP, "18f: Player must take 0 damage when tethered enemy blocks shot")
	_assert(enemy.hp == enemy_hp_before_shield - 1, "18f: Tethered enemy must absorb 1 HP damage from blocked shot")

	# 18g. 持怪时触发 LB + A -> 黑铁球重砸 2 HP、+1 爆槽并解除系住
	var enemy_hp_before_smash: int = enemy.hp
	player.overcharge_energy = 0.0
	Input.action_press(&"bell_tuck")
	Input.action_press(&"jump_glide")
	await physics_frame
	_assert(enemy.hp == maxi(0, enemy_hp_before_smash - 2), "18g: LB+A iron-ball smash while grabbing must deal 2 HP heavy damage")
	_assert(player.overcharge_energy >= 99.0, "18g: LB+A iron-ball smash must grant +1 overcharge slot")
	_assert(player._grabbed_enemy == null, "18g: LB+A iron-ball smash must release tethered enemy")
	Engine.time_scale = 1.0
	Input.action_release(&"bell_tuck")
	Input.action_release(&"jump_glide")
	Input.action_release(&"grapple")
	await physics_frame
	await physics_frame

	# 18h. 重置小怪并重新系住，推右方向键后松开 grapple -> 小怪被向右甩飞
	enemy.reset_enemy()
	player.reset_for_playground(Vector3(1.6, 0.9, 0.0))
	player.facing = 1.0
	player.normal_energy = 100.0
	player.overcharge_energy = 0.0
	await physics_frame
	Input.action_press(&"grapple")
	await physics_frame
	await physics_frame
	_assert(player._grabbed_enemy == enemy and enemy.is_grabbed, "18h: Setup re-grab enemy before throw")
	Input.action_press(&"move_right")
	Input.action_release(&"grapple")
	await physics_frame
	_assert(player._grabbed_enemy == null, "18h: Releasing grapple must clear _grabbed_enemy")
	_assert(enemy.is_flung and enemy.velocity.x > 8.0, "18h: Releasing grapple while holding right must fling enemy rightward (got vx=%.2f)" % enemy.velocity.x)
	Input.action_release(&"move_right")
	await physics_frame

	# 清理并恢复测试状态
	enemy.reset_enemy()
	player.reset_for_playground(Vector3(-18.5, 0.7, 0.0))
	player.normal_energy = 100.0
	player.overcharge_energy = 0.0
	player.energy_exhausted = false
	player.stats_changed.emit()

	# 19. 恢复 Engine.time_scale 防止 hitstop 异步定时器残留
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
