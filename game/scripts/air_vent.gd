class_name AirVent
extends Node3D

## 失压通风口（D-31 ④：黑铁球堵口憋压，松手冲天！）
## - 失压/漏气时：向上喷出急促气流（非铁球状态会在管口感受到吹拂）。
## - 铁球堵口（B / F 站在管口）：气流被憋住，管身震动并从橙红发烫，压力条 0% -> 100% 充能！
## - 松开 B / F（退出黑铁球）：积累的高压瞬间把 eevo 发射冲天（最高 velocity.y = 22.0）！

signal pressure_changed(pressure_ratio: float, plugged: bool)
signal vent_launched(launch_velocity_y: float)
signal depressurized_changed(depressurized: bool)

@export var is_depressurized: bool = true
@export var charge_rate: float = 0.85
@export var min_launch_pressure: float = 0.20
@export var min_launch_speed: float = 18.0
@export var max_launch_speed: float = 22.0

var pressure: float = 0.0
var is_plugged: bool = false

var _was_plugged: bool = false
var _post_launch_guard_frames: int = 0
var _post_launch_expected_vy: float = 0.0
var _post_launch_player: EevoPlayer = null
var _player_in_zone: EevoPlayer = null
var _plug_area: Area3D = null
var _pipe_visual: Node3D = null
var _pipe_base_pos: Vector3 = Vector3.ZERO
var _nozzle_mat: StandardMaterial3D = null
var _gauge_fill: MeshInstance3D = null
var _gauge_mat: StandardMaterial3D = null
var _jet_strips: Array[Dictionary] = []
var _time: float = 0.0


func _ready() -> void:
	# 必须晚于 EevoPlayer (_physics_process priority = 0) 执行，
	# 这样玩家松开 B / F 退出 IRON_BALL 的同一帧即可发射，且不会被 EevoPlayer 的变高跳松键逻辑折半。
	process_physics_priority = 10
	add_to_group(&"air_vents")

	_plug_area = get_node_or_null("PlugArea") as Area3D
	_pipe_visual = get_node_or_null("PipeVisual") as Node3D
	if _pipe_visual != null:
		_pipe_base_pos = _pipe_visual.position
	var nozzle := get_node_or_null("PipeVisual/NozzleRing") as MeshInstance3D
	if nozzle != null:
		_nozzle_mat = nozzle.get_surface_override_material(0) as StandardMaterial3D
	_gauge_fill = get_node_or_null("GaugePivot/GaugeFill") as MeshInstance3D
	if _gauge_fill != null:
		_gauge_mat = _gauge_fill.get_surface_override_material(0) as StandardMaterial3D

	if _plug_area != null:
		_plug_area.body_entered.connect(_on_plug_body_entered)
		_plug_area.body_exited.connect(_on_plug_body_exited)

	_build_jet_ribbons()
	_refresh_visuals(0.016)


func _process(delta: float) -> void:
	_time += delta
	_refresh_visuals(delta)


func _physics_process(delta: float) -> void:
	# 发射后的前 3 帧保护速度，防止 EevoPlayer 的松键截断跳跃 (velocity.y *= 0.52) 误伤通风口冲天发射
	if _post_launch_guard_frames > 0 and _post_launch_player != null and is_instance_valid(_post_launch_player):
		_post_launch_guard_frames -= 1
		var expected_next: float = _post_launch_expected_vy - _post_launch_player.gravity_strength * delta
		if (
			(_post_launch_player.current_state == EevoPlayer.MoveState.NORMAL or _post_launch_player.current_state == EevoPlayer.MoveState.BELL_TUCK)
			and not _post_launch_player.is_on_ceiling()
			and _post_launch_player.velocity.y < expected_next - 1.5
		):
			_post_launch_player.velocity.y = expected_next
		_post_launch_expected_vy = _post_launch_player.velocity.y

	var prev_pressure: float = pressure
	var prev_plugged: bool = is_plugged

	var player_valid: bool = _player_in_zone != null and is_instance_valid(_player_in_zone)
	var player_is_iron: bool = (
		player_valid
		and _player_in_zone.current_state == EevoPlayer.MoveState.IRON_BALL
	)

	if is_depressurized and player_valid and player_is_iron:
		# 黑铁球盖在管口上：密封憋压！
		is_plugged = true
		_was_plugged = true
		pressure = minf(1.0, pressure + charge_rate * delta)
		# 像锅盖扣住管口一样轻柔吸附对中，避免铁球滑边
		_player_in_zone.global_position.x = lerpf(_player_in_zone.global_position.x, global_position.x, minf(1.0, delta * 9.0))
		_player_in_zone.velocity.x *= 0.72
	else:
		if _was_plugged and player_valid and _player_in_zone.current_state != EevoPlayer.MoveState.IRON_BALL:
			# 刚退出黑铁球（松开 B / F 或切换形态）：触发高压喷射冲天！
			if is_depressurized and pressure >= min_launch_pressure:
				var launch_v: float = lerpf(min_launch_speed, max_launch_speed, clampf(pressure, 0.0, 1.0))
				_launch_player(_player_in_zone, launch_v)
			_was_plugged = false
			is_plugged = false
			pressure = 0.0
		else:
			is_plugged = false
			if not player_valid:
				_was_plugged = false
			pressure = maxf(0.0, pressure - delta * 1.4)

		# 失压且未堵住时，对站/跳在管口上方的普通形态产生明显的向上急流推力
		if is_depressurized and player_valid and not player_is_iron and _player_in_zone.current_state != EevoPlayer.MoveState.IRON_JET:
			if _player_in_zone.velocity.y < 3.6:
				_player_in_zone.velocity.y = move_toward(_player_in_zone.velocity.y, 3.6, 16.0 * delta)
				_player_in_zone.floor_snap_length = 0.0

	if not is_equal_approx(prev_pressure, pressure) or prev_plugged != is_plugged:
		pressure_changed.emit(pressure, is_plugged)


func _launch_player(player: EevoPlayer, launch_v: float) -> void:
	# 略微抬离地面并清零 floor_snap，确保即使用户仍按住 LB（切到 BELL_TUCK）也不会被地面粘住
	player.global_position.y += 0.14
	player.velocity.y = launch_v
	player.floor_snap_length = 0.0
	_post_launch_guard_frames = 3
	_post_launch_expected_vy = launch_v
	_post_launch_player = player
	player.camera_shake_requested.emit(0.24, 0.20)
	player.state_feedback.emit("通风口高压喷射！↑ %.1f m/s" % launch_v, Color(1.0, 0.66, 0.24))
	_spawn_burst_particles()
	vent_launched.emit(launch_v)


func set_depressurized(depressurized: bool) -> void:
	if is_depressurized == depressurized:
		return
	is_depressurized = depressurized
	if not is_depressurized:
		is_plugged = false
		_was_plugged = false
		pressure = 0.0
		pressure_changed.emit(pressure, is_plugged)
	depressurized_changed.emit(is_depressurized)


func reset_vent(depressurized: bool = true) -> void:
	is_depressurized = depressurized
	pressure = 0.0
	is_plugged = false
	_was_plugged = false
	pressure_changed.emit(pressure, is_plugged)
	depressurized_changed.emit(is_depressurized)


func _refresh_visuals(delta: float) -> void:
	# 管道发烫变色与震动反馈
	if _pipe_visual != null:
		if is_plugged and pressure > 0.02:
			var shake_amp: float = 0.015 + pressure * 0.055
			_pipe_visual.position = _pipe_base_pos + Vector3(
				sin(_time * 52.0) * shake_amp,
				cos(_time * 63.0) * shake_amp * 0.5,
				0.0
			)
		else:
			_pipe_visual.position = _pipe_visual.position.lerp(_pipe_base_pos, minf(1.0, delta * 15.0))

	if _nozzle_mat != null:
		if is_plugged and pressure > 0.01:
			var hot_color: Color = Color(1.0, 0.55, 0.14).lerp(Color(1.0, 0.22, 0.10), pressure)
			_nozzle_mat.albedo_color = hot_color
			_nozzle_mat.emission = hot_color
			_nozzle_mat.emission_energy_multiplier = 1.2 + pressure * 2.4
		elif is_depressurized:
			_nozzle_mat.albedo_color = Color(0.36, 0.88, 0.94, 1.0)
			_nozzle_mat.emission = Color(0.28, 0.84, 0.92)
			_nozzle_mat.emission_energy_multiplier = 0.9 + sin(_time * 6.0) * 0.25
		else:
			_nozzle_mat.albedo_color = Color(0.32, 0.38, 0.46, 1.0)
			_nozzle_mat.emission = Color(0.18, 0.24, 0.32)
			_nozzle_mat.emission_energy_multiplier = 0.2

	# 管道旁 3D 压力条随憋压百分比上升
	if _gauge_fill != null:
		var display_ratio: float = clampf(pressure, 0.02 if is_depressurized else 0.0, 1.0)
		_gauge_fill.scale.y = maxf(0.02, display_ratio)
		_gauge_fill.position.y = -0.9 + display_ratio * 0.9
		_gauge_fill.visible = is_depressurized and (pressure > 0.01 or is_plugged)
	if _gauge_mat != null:
		var bar_col: Color = Color(1.0, 0.68, 0.22).lerp(Color(1.0, 0.24, 0.12), pressure)
		_gauge_mat.albedo_color = bar_col
		_gauge_mat.emission = bar_col
		_gauge_mat.emission_energy_multiplier = 1.4 + pressure * 1.8

	# 未堵住且失压时喷射气流粒子
	var show_jet: bool = is_depressurized and not is_plugged
	for s in _jet_strips:
		var node := s["node"] as MeshInstance3D
		if node == null:
			continue
		node.visible = show_jet
		if show_jet:
			var t: float = fmod(float(s["phase"]) + _time * float(s["speed"]), 1.0)
			node.position.y = lerpf(0.75, 5.4, t)
			var mat := s["mat"] as StandardMaterial3D
			if mat != null:
				mat.albedo_color.a = sin(t * PI) * 0.65


func _build_jet_ribbons() -> void:
	var container := get_node_or_null("JetRibbons") as Node3D
	if container == null:
		container = Node3D.new()
		container.name = "JetRibbons"
		add_child(container)

	var offsets := [-0.45, -0.18, 0.08, 0.36, -0.30, 0.22]
	for i in range(offsets.size()):
		var ribbon := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.07, randf_range(0.7, 1.3), 0.07)
		ribbon.mesh = box
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.72, 0.96, 1.0, 0.55)
		mat.emission_enabled = true
		mat.emission = Color(0.58, 0.94, 1.0)
		mat.emission_energy_multiplier = 1.6
		ribbon.set_surface_override_material(0, mat)
		ribbon.position = Vector3(offsets[i], 1.0, randf_range(-0.22, 0.22))
		container.add_child(ribbon)
		_jet_strips.append({
			"node": ribbon,
			"mat": mat,
			"phase": float(i) / float(offsets.size()),
			"speed": randf_range(1.1, 1.5),
		})


func _spawn_burst_particles() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	for i in range(12):
		var puff := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = randf_range(0.14, 0.26)
		sph.height = sph.radius * 2.0
		puff.mesh = sph
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.72, 0.32, 0.9)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.58, 0.18)
		mat.emission_energy_multiplier = 1.8
		puff.set_surface_override_material(0, mat)
		parent_node.add_child(puff)
		puff.global_position = global_position + Vector3(randf_range(-0.45, 0.45), 0.85, randf_range(-0.25, 0.25))

		var target := puff.global_position + Vector3(randf_range(-1.6, 1.6), randf_range(2.4, 5.2), randf_range(-0.4, 0.4))
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(puff, "global_position", target, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(puff, "scale", Vector3(0.2, 0.2, 0.2), 0.42)
		tw.tween_property(mat, "albedo_color:a", 0.0, 0.42)
		tw.chain().tween_callback(puff.queue_free)


func _on_plug_body_entered(body: Node3D) -> void:
	if body is EevoPlayer:
		_player_in_zone = body as EevoPlayer


func _on_plug_body_exited(body: Node3D) -> void:
	if body == _player_in_zone:
		# 如果玩家是在铁球状态横向滑出管口外，也算离开堵口
		_player_in_zone = null
		is_plugged = false
		_was_plugged = false
