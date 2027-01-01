extends SceneTree

## 轨道 A 冒烟测试脚本：圆形自转飞船径向重力、D-18 平滑“重力永远朝下”镜头、0g 静止回能与 T 键质心偏移
## 运行方式：godot --headless --path /Users/tgeng/dev/eevo/.worktrees/radial/game --script res://tests/smoke_test_radial_gravity.gd

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("RADIAL SMOKE FAIL: " + msg)


func _init() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	var packed := load("res://scenes/proto_radial_gravity.tscn") as PackedScene
	_assert(packed != null, "proto_radial_gravity.tscn failed to load")
	if packed == null:
		quit(1)
		return

	var root_scene := packed.instantiate()
	root.add_child(root_scene)

	for _i in range(4):
		await physics_frame

	var player := root_scene.get_node_or_null("EevoPlayer") as RadialEevoPlayer
	var cam := root_scene.get_node_or_null("Camera3D") as Camera3D
	var intact_hull := root_scene.get_node_or_null("IntactHullNode") as Node3D
	var detached_chunk := root_scene.get_node_or_null("DetachedChunkNode") as Node3D
	var field: RadialGravityField = root_scene.get("gravity_field") as RadialGravityField

	_assert(player != null, "EevoPlayer missing")
	_assert(cam != null, "Camera3D missing")
	_assert(intact_hull != null, "IntactHullNode missing")
	_assert(detached_chunk != null, "DetachedChunkNode missing")
	_assert(field != null, "gravity_field missing")
	if player == null or cam == null or field == null or detached_chunk == null:
		quit(1)
		return

	# 1. 验证 RadialGravityField 完好态 4 档径向离心重力公式
	var g_outer: Dictionary = field.sample_gravity(Vector3(21.5, 0.0, 0.0))
	_assert(not (g_outer["is_zero_g"] as bool), "Outer rim must not be 0g")
	_assert((g_outer["ratio"] as float) >= 0.90 and (g_outer["ratio"] as float) <= 1.01, "Outer rim ratio should be ~1.0g, got %.3f" % (g_outer["ratio"] as float))
	_assert((g_outer["dir"] as Vector3).is_equal_approx(Vector3.RIGHT), "Gravity at +X rim must point radially outward (+X)")

	var g_mid: Dictionary = field.sample_gravity(Vector3(13.5, 0.0, 0.0))
	_assert(not (g_mid["is_zero_g"] as bool), "Mid ring must not be 0g")
	_assert((g_mid["ratio"] as float) >= 0.40 and (g_mid["ratio"] as float) <= 0.65, "Mid ring ratio should be ~0.4-0.65g, got %.3f" % (g_mid["ratio"] as float))

	var g_inner: Dictionary = field.sample_gravity(Vector3(7.5, 0.0, 0.0))
	_assert((g_inner["ratio"] as float) >= 0.12 and (g_inner["ratio"] as float) <= 0.30, "Inner ring ratio should be 0.12-0.30g, got %.3f" % (g_inner["ratio"] as float))

	var g_core: Dictionary = field.sample_gravity(Vector3.ZERO)
	_assert(g_core["is_zero_g"] as bool, "Core (0,0) must be 0.0g")
	_assert(is_zero_approx(g_core["strength"] as float), "Core strength must be 0.0")
	_assert((g_core["dir"] as Vector3).is_equal_approx(Vector3.ZERO), "Core dir must be ZERO")

	# 2. D-18 镜头平滑转正：传送到右舷外环 (20, 0, 0)，验证重力 (+X) 永远指向屏幕正下方
	player.teleport_to(Vector3(20.0, 0.0, 0.0), true)
	for _i in range(95):
		await physics_frame
	var g_at_east: Dictionary = field.sample_gravity(player.global_position)
	var east_g_dir: Vector3 = g_at_east["dir"] as Vector3
	var cam_up_east: Vector3 = cam.global_transform.basis.y.normalized()
	var align_east: float = cam_up_east.dot(-east_g_dir)
	_assert(align_east > 0.95, "Camera basis.y should align with -gravity_dir at (20,0,0), dot=%.4f" % align_east)

	# 验证屏幕右方向移动沿圆环切线向上跑，而非往墙里撞
	var pos_before_run: Vector3 = player.global_position
	Input.action_press(&"move_right")
	for _i in range(18):
		await physics_frame
	Input.action_release(&"move_right")
	_assert(player.global_position.y > pos_before_run.y + 0.5, "Pressing right at east rim should move tangentially CCW (+Y)")

	# 3. 传送到顶端外环 (0, 20, 0)，验证 180° 倒悬时相机依然把重力转到屏幕正下
	player.teleport_to(Vector3(0.0, 20.0, 0.0), true)
	for _i in range(110):
		await physics_frame
	var align_north: float = cam.global_transform.basis.y.normalized().dot(-Vector3.UP)
	_assert(align_north > 0.95, "Camera should flip smoothly for top rim (0,20,0), dot=%.4f" % align_north)

	# 4. 0.0g 核心区：相机冻结不乱转 + D-35 悬停静止自动回能、移动立刻停止
	player.teleport_to(Vector3.ZERO, true)
	for _i in range(5):
		await physics_frame
	var cam_angle_core: float = cam.rotation.z
	for _i in range(30):
		await physics_frame
	_assert(absf(angle_difference(cam.rotation.z, cam_angle_core)) < 0.01, "Camera must freeze rotation smoothly in 0g core")
	_assert(player.is_in_zero_g, "Player should detect is_in_zero_g in core")

	# 4a. 静止悬停回能（D-35 / D-36）
	player.normal_energy = 40.0
	player.velocity = Vector3.ZERO
	player._energy_regen_delay = 0.0
	for _i in range(35):
		await physics_frame
	_assert(player.is_regenerating, "Floating motionless in 0g should trigger regenerating")
	_assert(player.normal_energy > 45.0, "0g stationary regen should increase energy (got %.2f)" % player.normal_energy)

	# 4b. 漂浮移动立刻停止回能
	Input.action_press(&"move_right")
	for _i in range(12):
		await physics_frame
	var energy_moving: float = player.normal_energy
	_assert(not player.is_regenerating, "Moving/drifting in 0g must stop regeneration immediately")
	for _i in range(10):
		await physics_frame
	_assert(player.normal_energy <= energy_moving + 0.01, "Energy must not regenerate while drifting in 0g")
	Input.action_release(&"move_right")

	# 4c. 力竭锁定直到静止回满 100%
	player.teleport_to(Vector3.ZERO, true)
	player.normal_energy = 0.0
	player._enter_exhausted_state()
	player._energy_regen_delay = 0.0
	_assert(player.energy_exhausted and not player.has_energy_available(), "Exhausted player must be locked out")
	for _i in range(40):
		await physics_frame
	_assert(player.energy_exhausted and not player.has_energy_available(), "Partial regen (<100%) must keep lockout active")
	player.normal_energy = 98.0
	for _i in range(20):
		await physics_frame
	_assert(not player.energy_exhausted and is_equal_approx(player.normal_energy, 100.0), "Reaching 100% must clear exhaustion lockout")

	# 5. 按 T 键断裂飞船 -> 质心移至 (-6.5, 2.0, 0.0)、(0,-15,0) 重力显著倾斜、右舷残块变 0.0g
	var g_south_intact: Dictionary = field.sample_gravity(Vector3(0.0, -15.0, 0.0))
	var key_t := InputEventKey.new()
	key_t.physical_keycode = KEY_T
	key_t.pressed = true
	root_scene._unhandled_input(key_t)
	_assert(field.fractured, "Pressing T must fracture ship")
	_assert(field.get_center_of_mass().is_equal_approx(Vector3(-6.5, 2.0, 0.0)), "Fractured CoM must shift to (-6.5, 2.0, 0.0)")

	var g_south_frac: Dictionary = field.sample_gravity(Vector3(0.0, -15.0, 0.0))
	var intact_dir: Vector3 = g_south_intact["dir"] as Vector3
	var frac_dir: Vector3 = g_south_frac["dir"] as Vector3
	var tilt_deg: float = rad_to_deg(acos(clampf(intact_dir.dot(frac_dir), -1.0, 1.0)))
	_assert(tilt_deg > 15.0 and frac_dir.x > 0.30, "Fractured gravity at (0,-15,0) should tilt >15 deg (got %.2f deg, dir=%s)" % [tilt_deg, str(frac_dir)])

	var g_chunk: Dictionary = field.sample_gravity(Vector3(20.6, -1.5, 0.0))
	_assert(g_chunk["is_zero_g"] as bool and is_zero_approx(g_chunk["strength"] as float), "Detached right chunk must be 0.0g")

	# 验证视觉节点物理偏移向右下飘离
	for _i in range(45):
		await physics_frame
	_assert(detached_chunk.position.x > 1.5 and detached_chunk.position.y < -0.5, "DetachedChunkNode must drift right/down when fractured (pos=%s)" % str(detached_chunk.position))

	# 6. D-26 硬边界防飞丢校验（断裂态 & 完好态）
	player.teleport_to(Vector3(45.0, -1.5, 0.0), true)
	await physics_frame
	await physics_frame
	var dist_chunk_clamped: float = Vector2(
		player.global_position.x - RadialGravityField.DETACHED_ZONE_CENTER.x,
		player.global_position.y - RadialGravityField.DETACHED_ZONE_CENTER.y
	).length()
	_assert(dist_chunk_clamped <= RadialGravityField.DETACHED_CLAMP_RADIUS + 0.05, "Fractured outer boundary must keep player inside detached zone (dist=%.2f)" % dist_chunk_clamped)

	# 再按 T 合拢完好
	root_scene._unhandled_input(key_t)
	_assert(not field.fractured, "Pressing T again must restore intact mode")
	_assert(field.get_center_of_mass().is_equal_approx(Vector3.ZERO), "Intact CoM must return to ZERO")

	player.teleport_to(Vector3(40.0, 30.0, 0.0), true)
	await physics_frame
	await physics_frame
	_assert(player.global_position.length() <= RadialGravityField.SHIP_OUTER_RADIUS, "Intact outer boundary must keep player inside ship (len=%.2f)" % player.global_position.length())

	# 7. 验证 D-57：有重力下 B/F 独立黑铁球（无弹反窗）；LB 独立轻态缩钟（开弹反窗）；滚动中按 LB 弹反窗叠加生效！
	player.teleport_to(Vector3(0.0, -20.0, 0.0), true)
	player.normal_energy = 100.0
	player.energy_exhausted = false
	for _i in range(4):
		await physics_frame
	Input.action_press(&"iron_ball")
	await physics_frame
	_assert(player.current_state == RadialEevoPlayer.MoveState.IRON_BALL, "D-57: Single B/F in radial gravity must enter IRON_BALL directly")
	_assert(player._parry_window_timer <= 0.0, "D-57: Single B/F must NOT open parry window")
	Input.action_press(&"bell_tuck")
	await physics_frame
	_assert(player.current_state == RadialEevoPlayer.MoveState.IRON_BALL and player._parry_window_timer > 0.0, "D-57: Pressing LB while holding B/F in radial gravity must keep IRON_BALL and open parry window")
	Input.action_release(&"iron_ball")
	await physics_frame
	_assert(player.current_state == RadialEevoPlayer.MoveState.BELL_TUCK, "D-57: Releasing B/F while holding LB must transition to BELL_TUCK")
	Input.action_release(&"bell_tuck")
	await physics_frame
	_assert(player.current_state == RadialEevoPlayer.MoveState.NORMAL, "D-57: Releasing LB must return to NORMAL")

	# 8. 验证 D-62：X/J 三向鞭击与 Y/K 敲钟力竭下均 0 耗能可用，LB 免费静音（D-78 力竭立即自动回蓝，故检查不扣蓝）
	player.normal_energy = 0.0
	player.energy_exhausted = true
	var e_pre_attack: float = player.normal_energy
	Input.action_press(&"attack")
	await physics_frame
	_assert(player._attack_cooldown > 0.0 and player.normal_energy >= e_pre_attack and player.energy_exhausted, "D-62: X/J whip attack must fire for 0 energy even when exhausted (pre=%.3f, post=%.3f)" % [e_pre_attack, player.normal_energy])
	Input.action_release(&"attack")
	var e_pre_chime: float = player.normal_energy
	Input.action_press(&"chime")
	await physics_frame
	_assert(player.is_chiming and player.normal_energy >= e_pre_chime and player.energy_exhausted, "D-62: Y/K chime must work for 0 energy even when exhausted (pre=%.3f, post=%.3f)" % [e_pre_chime, player.normal_energy])
	Input.action_release(&"chime")
	Input.action_press(&"bell_tuck")
	await physics_frame
	_assert(not player.is_chiming, "D-62: LB must mute Y/K chime for free")
	Input.action_release(&"bell_tuck")
	await physics_frame

	# 8b. D-78：0.0g 漂浮移动 + 力竭态 + 延迟未归零 -> 仍立刻自动按百分比回蓝，回满前保持锁定
	player.teleport_to(Vector3.ZERO, true)
	player.normal_energy = 10.0
	player.energy_exhausted = true
	player._energy_regen_delay = 10.0
	Input.action_press(&"move_right")
	for _i in range(15):
		await physics_frame
	_assert(player.is_regenerating and player.normal_energy > 12.5 and player.energy_exhausted, "D-78: Exhausted player drifting in 0g must auto-regen unconditionally (got %.2f)" % player.normal_energy)
	Input.action_release(&"move_right")
	await physics_frame

	# 9. D-76：0.0g 瓷铃铛自动朝向摇杆 + 按 A 水母 360° 自由推进 + 回到 1.0g 恢复直立
	player.teleport_to(Vector3.ZERO, true)
	cam.rotation.z = 0.0
	player.rotation.z = 0.0
	player.normal_energy = 100.0
	player.energy_exhausted = false
	for _i in range(4):
		await physics_frame
	_assert(player.is_in_zero_g, "D-76 precondition: player must be in 0g core")

	# 9a. 推右 -> 铃铛朝右 (rotation.z ≈ -PI/2) + 按 A 向右水母推进 (vx > 6.0)
	Input.action_press(&"move_right")
	for _i in range(20):
		await physics_frame
	var d76_right: Vector2 = player.get_zero_g_aim_dir()
	_assert(d76_right.x > 0.95 and absf(d76_right.y) < 0.08, "D-76: 0g aim dir right mismatch: %s" % str(d76_right))
	_assert(absf(angle_difference(player._normal_rig.rotation.z, -PI * 0.5)) < 0.15, "D-76: bell rig must turn right (-PI/2), got %.3f" % player._normal_rig.rotation.z)
	Input.action_press(&"jump_glide")
	await physics_frame
	_assert(player.current_state == RadialEevoPlayer.MoveState.JELLY, "D-76: pressing A in 0g must trigger JELLY boost")
	_assert(player.velocity.x > 6.0 and absf(player.velocity.y) < 1.2, "D-76: 0g right jelly boost must propel +X (vel=%s)" % str(player.velocity))
	Input.action_release(&"jump_glide")
	Input.action_release(&"move_right")
	for _i in range(4):
		await physics_frame

	# 9b. 重置回核心中心后再推斜左下 -> 避免 9a 的高速右飞冲出 4.5m 核心区
	player.teleport_to(Vector3.ZERO, true)
	cam.rotation.z = 0.0
	player.rotation.z = 0.0
	player.normal_energy = 100.0
	player.energy_exhausted = false
	for _i in range(2):
		await physics_frame
	Input.action_press(&"move_left")
	Input.action_press(&"move_down")
	for _i in range(18):
		await physics_frame
	var d76_dl: Vector2 = player.get_zero_g_aim_dir()
	_assert(d76_dl.x < -0.65 and d76_dl.y < -0.65, "D-76: 0g aim dir down-left mismatch: %s" % str(d76_dl))
	_assert(absf(angle_difference(player._normal_rig.rotation.z, 3.0 * PI * 0.25)) < 0.18, "D-76: bell rig must turn down-left (+3*PI/4), got %.3f" % player._normal_rig.rotation.z)
	Input.action_release(&"move_left")
	Input.action_release(&"move_down")
	await physics_frame
	await physics_frame
	_assert(player.get_zero_g_aim_dir().distance_to(d76_dl) < 0.02, "D-76: releasing stick in 0g must keep last bell direction")
	Input.action_press(&"jump_glide")
	await physics_frame
	_assert(player.current_state == RadialEevoPlayer.MoveState.JELLY, "D-76: pressing A after release must trigger JELLY cruise")
	_assert(player.velocity.x < -6.0 and player.velocity.y < -6.0, "D-76: 0g down-left jelly boost must propel (-X,-Y) (vel=%s)" % str(player.velocity))
	Input.action_release(&"jump_glide")

	# 9c. 回到 1.0g 外环 -> 恢复直立 (rotation.z ≈ 0.0，用 angle_difference 兼容 ±2*PI 等价角)
	player.teleport_to(Vector3(0.0, -20.0, 0.0), true)
	for _i in range(26):
		await physics_frame
	_assert(player.get_zero_g_aim_dir().is_equal_approx(Vector2(0.0, 1.0)), "D-76: returning to 1g must reset zero_g_aim_dir to (0,+1), got %s" % str(player.get_zero_g_aim_dir()))
	_assert(absf(angle_difference(player._normal_rig.rotation.z, 0.0)) < 0.08, "D-76: returning to 1g must smoothly restore upright rig rotation.z ≈ 0.0 (got %.3f)" % player._normal_rig.rotation.z)

	# 9d. D-79：0.0g 大气双态水母与张伞刹车（使用右侧断裂失重区 15m 净空对比距离与速度）
	field.fractured = true
	player.set_in_vacuum(false)
	var d79_start := Vector3(13.0, -1.5, 0.0)

	# 有空气 · 点按 A 后立即松开 -> 低阻力远滑
	player.teleport_to(d79_start, true)
	cam.rotation.z = 0.0
	player.rotation.z = 0.0
	player.normal_energy = 100.0
	player.energy_exhausted = false
	Input.action_press(&"move_right")
	for _i in range(18):
		await physics_frame
	Input.action_release(&"move_right")
	player.teleport_to(d79_start, true)
	await physics_frame
	Input.action_press(&"jump_glide")
	await physics_frame
	Input.action_release(&"jump_glide")
	var d79_coast_vx_035: float = 0.0
	for _i in range(32):
		await physics_frame
		if _i == 19:
			d79_coast_vx_035 = player.velocity.x
	var d79_coast_dist: float = player.global_position.x - d79_start.x
	_assert(d79_coast_vx_035 > 8.5, "D-79 air coast: releasing A after tap must stay fast at 0.35s (vx=%.2f)" % d79_coast_vx_035)

	# 有空气 · 点按并持续按住 A -> 张伞高阻力快刹车（GLIDE + 0.35s 降至 < 3.5 m/s）
	player.teleport_to(d79_start, true)
	player.normal_energy = 100.0
	player.energy_exhausted = false
	await physics_frame
	Input.action_press(&"jump_glide")
	await physics_frame
	var d79_brake_vx_035: float = 0.0
	for _i in range(32):
		await physics_frame
		if _i == 19:
			d79_brake_vx_035 = player.velocity.x
			_assert(player.current_state == RadialEevoPlayer.MoveState.GLIDE, "D-79 air brake: holding A in 0g air must enter GLIDE umbrella flare")
	var d79_brake_dist: float = player.global_position.x - d79_start.x
	Input.action_release(&"jump_glide")
	_assert(d79_brake_vx_035 < 3.5, "D-79 air brake: holding A for 0.35s must brake below 3.5 m/s (got %.2f)" % d79_brake_vx_035)
	_assert(d79_coast_dist > d79_brake_dist * 2.0, "D-79: coast distance (%.2f) must be > 2x brake distance (%.2f)" % [d79_coast_dist, d79_brake_dist])

	# 真空 · 水母推进彻底失效不扣蓝，按住/松开 A 均保持极低漂浮阻力，RB 喷气正常前进
	var d79_msgs: Array[String] = []
	var d79_on_fb := func(msg: String, _c: Color) -> void: d79_msgs.append(msg)
	player.state_feedback.connect(d79_on_fb)
	player.set_in_vacuum(true)
	player.teleport_to(d79_start, true)
	player.normal_energy = 80.0
	player.energy_exhausted = false
	player._energy_regen_delay = 10.0
	await physics_frame
	Input.action_press(&"jump_glide")
	await physics_frame
	_assert(player.current_state != RadialEevoPlayer.MoveState.JELLY and player.velocity.length() < 0.1, "D-79 vacuum: pressing A must NOT trigger jelly propulsion (vel=%s)" % str(player.velocity))
	_assert(is_equal_approx(player.normal_energy, 80.0), "D-79 vacuum: failed jelly must NOT spend energy (got %.2f)" % player.normal_energy)
	_assert(d79_msgs.any(func(m: String) -> bool: return m.contains("真空中无空气")), "D-79 vacuum: must emit clear vacuum jelly-disabled hint")

	# 赋予初速后持续按住 A，真空下无空气刹车 -> 0.35s 后依然高速惯性滑行 > 9.0 m/s
	player.velocity = Vector3(10.0, 0.0, 0.0)
	for _i in range(21):
		await physics_frame
	_assert(player.velocity.x > 9.0, "D-79 vacuum: holding A must NOT air-brake in vacuum (vx=%.2f)" % player.velocity.x)
	Input.action_release(&"jump_glide")

	# 真空下 RB 喷气推进正常可用
	player.teleport_to(d79_start, true)
	player.normal_energy = 100.0
	player._dash_cooldown = 0.0
	Input.action_press(&"move_right")
	Input.action_press(&"dash_jet")
	await physics_frame
	_assert(player.current_state == RadialEevoPlayer.MoveState.DASH and player.velocity.x > 14.0, "D-79 vacuum: RB jet dash must still propel in 0g vacuum (vel=%s)" % str(player.velocity))
	Input.action_release(&"dash_jet")
	Input.action_release(&"move_right")
	player.state_feedback.disconnect(d79_on_fb)
	player.set_in_vacuum(false)
	field.fractured = false
	await physics_frame

	# 10. 快速验证 C / G / R 测试热键无报错
	var key_c := InputEventKey.new()
	key_c.physical_keycode = KEY_C
	key_c.pressed = true
	root_scene._unhandled_input(key_c)
	var key_g := InputEventKey.new()
	key_g.physical_keycode = KEY_G
	key_g.pressed = true
	root_scene._unhandled_input(key_g)
	var key_r := InputEventKey.new()
	key_r.physical_keycode = KEY_R
	key_r.pressed = true
	root_scene._unhandled_input(key_r)
	await physics_frame

	if _failures.is_empty():
		print("RADIAL SMOKE PASS: all radial gravity, always-down camera, 0g regen, fracture CoM shift, and D-26 boundary checks passed.")
		quit(0)
	else:
		printerr("RADIAL SMOKE FAILED (%d issues): %s" % [_failures.size(), "; ".join(_failures)])
		quit(1)
