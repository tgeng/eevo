class_name AirFan
extends Node3D

## 双态大风扇（D-13 / D-26）
## - 增压有空气：扇叶高速旋转 + 明亮青白上升风带，eevo 开伞（GLIDE）可乘风直冲高台！
## - 真空无空气：扇叶仍安静慢转但零风力、零粒子，即使开伞也完全吃不到升力。

@export var air_zone_path: NodePath
@export var glide_rise_speed: float = 9.6
@export var glide_lift_accel: float = 68.0
@export var normal_updraft_accel: float = 13.5
@export var wind_height: float = 12.5

var has_air: bool = true
var _air_zone: AirZone = null
var _wind_area: Area3D = null
var _rotor: Node3D = null
var _blade_mats: Array[StandardMaterial3D] = []
var _core_mat: StandardMaterial3D = null
var _wind_strips: Array[Dictionary] = []
var _player_in_column: EevoPlayer = null
var _time: float = 0.0


func _ready() -> void:
	# 紧跟在 AirZone (-10) 之后、EevoPlayer (0) 之前施加风扇气动升力
	process_physics_priority = -9
	add_to_group(&"air_fans")
	if not air_zone_path.is_empty():
		_air_zone = get_node_or_null(air_zone_path) as AirZone
	_wind_area = get_node_or_null("WindArea") as Area3D
	_rotor = get_node_or_null("RotorPivot") as Node3D

	if _rotor != null:
		for child in _rotor.get_children():
			if child is MeshInstance3D:
				var m := (child as MeshInstance3D).get_surface_override_material(0) as StandardMaterial3D
				if m != null:
					_blade_mats.append(m)
	var core := get_node_or_null("FanBase/GlowCore") as MeshInstance3D
	if core != null:
		_core_mat = core.get_surface_override_material(0) as StandardMaterial3D

	if _wind_area != null:
		_wind_area.body_entered.connect(_on_wind_body_entered)
		_wind_area.body_exited.connect(_on_wind_body_exited)

	_build_wind_ribbons()
	_sync_air_state()


func _process(delta: float) -> void:
	_time += delta
	_sync_air_state()

	# 当 eevo 在有风的风柱中按住开伞上升时，保持伞盖展开视觉与 GLIDE 状态标识
	if _is_player_riding_glide_wind():
		_player_in_column.current_state = EevoPlayer.MoveState.GLIDE
		_player_in_column._update_visuals(delta)

	# 扇叶始终转动：有空气时高速鼓风，真空时仍可见空转但暗淡无风
	if _rotor != null:
		var spin_speed: float = 13.5 if has_air else 3.2
		_rotor.rotation.y += delta * spin_speed

	# 更新上升气流丝带粒子
	for strip_info in _wind_strips:
		var mesh_node := strip_info["node"] as MeshInstance3D
		if mesh_node == null:
			continue
		mesh_node.visible = has_air
		if has_air:
			var t: float = fmod(float(strip_info["phase"]) + _time * float(strip_info["speed"]), 1.0)
			mesh_node.position.y = lerpf(0.6, wind_height, t)
			var mat := strip_info["mat"] as StandardMaterial3D
			if mat != null:
				# 底部渐显、顶部渐隐
				var alpha: float = sin(t * PI) * 0.58
				mat.albedo_color.a = alpha


func _is_player_riding_glide_wind() -> bool:
	if not has_air:
		return false
	if _player_in_column == null or not is_instance_valid(_player_in_column):
		return false
	if _player_in_column.is_on_floor():
		return false
	if _player_in_column.current_state in [
		EevoPlayer.MoveState.RESPAWN,
		EevoPlayer.MoveState.IRON_BALL,
		EevoPlayer.MoveState.MAGNET,
		EevoPlayer.MoveState.DASH,
		EevoPlayer.MoveState.IRON_JET,
		EevoPlayer.MoveState.BELL_TUCK,
	]:
		return false
	return Input.is_action_pressed(&"jump_glide") and _player_in_column._jelly_pulse_timer <= 0.0 and _player_in_column._has_any_energy()


func _physics_process(delta: float) -> void:
	_sync_air_state()
	if not has_air:
		return
	if _player_in_column == null or not is_instance_valid(_player_in_column):
		return
	if _player_in_column.current_state == EevoPlayer.MoveState.RESPAWN:
		return
	if _player_in_column.current_state == EevoPlayer.MoveState.MAGNET or _player_in_column.current_state == EevoPlayer.MoveState.DASH or _player_in_column.current_state == EevoPlayer.MoveState.IRON_JET:
		return
	if _player_in_column.current_state == EevoPlayer.MoveState.IRON_BALL:
		# 黑铁球极重，不受风柱托举
		return

	var is_gliding: bool = (
		_player_in_column.current_state == EevoPlayer.MoveState.GLIDE
		or _is_player_riding_glide_wind()
	)
	if is_gliding:
		# 开伞乘风直上！（加速足以压过 EevoPlayer 内部重力并在顶部稳定在 ~+9m/s）
		_player_in_column.velocity.y = move_toward(_player_in_column.velocity.y, glide_rise_speed + 0.6, glide_lift_accel * delta)
		_player_in_column.floor_snap_length = 0.0
	else:
		# 未开伞时也有温和上升气流提示风柱存在
		_player_in_column.velocity.y += normal_updraft_accel * delta


func set_air_zone(zone: AirZone) -> void:
	_air_zone = zone
	_sync_air_state()


func set_has_air(air_on: bool) -> void:
	has_air = air_on
	_refresh_fan_appearance()


func is_player_in_wind() -> bool:
	return _player_in_column != null and is_instance_valid(_player_in_column)


func _sync_air_state() -> void:
	var target_air: bool = has_air
	if _air_zone != null:
		target_air = _air_zone.is_air_present()
	if target_air != has_air:
		has_air = target_air
		_refresh_fan_appearance()


func _refresh_fan_appearance() -> void:
	if _core_mat != null:
		if has_air:
			_core_mat.albedo_color = Color(0.32, 0.90, 0.96, 1.0)
			_core_mat.emission = Color(0.28, 0.88, 0.96)
			_core_mat.emission_energy_multiplier = 1.8
		else:
			_core_mat.albedo_color = Color(0.20, 0.28, 0.38, 1.0)
			_core_mat.emission = Color(0.16, 0.26, 0.38)
			_core_mat.emission_energy_multiplier = 0.35
	for mat in _blade_mats:
		if has_air:
			mat.albedo_color = Color(0.84, 0.72, 0.40, 1.0)
		else:
			mat.albedo_color = Color(0.34, 0.40, 0.48, 1.0)


func _build_wind_ribbons() -> void:
	var container := get_node_or_null("WindRibbons") as Node3D
	if container == null:
		container = Node3D.new()
		container.name = "WindRibbons"
		add_child(container)

	var offsets_x := [-1.6, -0.9, -0.25, 0.35, 1.05, 1.65, -1.25, 0.65]
	for i in range(offsets_x.size()):
		var ribbon := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.08, randf_range(1.1, 1.9), 0.08)
		ribbon.mesh = box
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.62, 0.94, 1.0, 0.45)
		mat.emission_enabled = true
		mat.emission = Color(0.52, 0.90, 0.98)
		mat.emission_energy_multiplier = 1.4
		ribbon.set_surface_override_material(0, mat)
		ribbon.position = Vector3(offsets_x[i], 1.0, randf_range(-0.55, 0.55))
		container.add_child(ribbon)
		_wind_strips.append({
			"node": ribbon,
			"mat": mat,
			"phase": float(i) / float(offsets_x.size()),
			"speed": randf_range(0.52, 0.78),
		})


func _on_wind_body_entered(body: Node3D) -> void:
	if body is EevoPlayer:
		_player_in_column = body as EevoPlayer


func _on_wind_body_exited(body: Node3D) -> void:
	if body == _player_in_column:
		_player_in_column = null
