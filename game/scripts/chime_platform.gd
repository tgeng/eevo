class_name ChimePlatform
extends AnimatableBody3D

## 钟声控制移动平台（D-31 哑钟玩法示范）
## 规则：RT / U 敲钟期间匀速往返移动；LB / L 缩钟掐停瞬间立刻定住！

@export var move_offset: Vector3 = Vector3(0.0, 5.2, 0.0)
@export var move_speed: float = 2.6

var is_moving: bool = false
var _start_pos: Vector3 = Vector3.ZERO
var _progress: float = 0.0
var _direction: float = 1.0
var _body_mat: StandardMaterial3D
var _trim_mat: StandardMaterial3D


func _ready() -> void:
	add_to_group(&"chime_platforms")
	sync_to_physics = true
	_start_pos = position
	var body_mesh := get_node_or_null("PlatformMesh") as MeshInstance3D
	if body_mesh != null:
		_body_mat = body_mesh.get_surface_override_material(0) as StandardMaterial3D
	var trim_mesh := get_node_or_null("ActiveTrim") as MeshInstance3D
	if trim_mesh != null:
		_trim_mat = trim_mesh.get_surface_override_material(0) as StandardMaterial3D
	_update_visual()


func _physics_process(delta: float) -> void:
	if not is_moving:
		return
	var total_len: float = move_offset.length()
	if total_len < 0.01:
		return
	var step: float = (move_speed / total_len) * delta
	_progress += step * _direction
	if _progress >= 1.0:
		_progress = 1.0
		_direction = -1.0
	elif _progress <= 0.0:
		_progress = 0.0
		_direction = 1.0
	position = _start_pos + move_offset * _progress


func set_chime_active(active: bool) -> void:
	is_moving = active
	_update_visual()


func reset_platform() -> void:
	is_moving = false
	_progress = 0.0
	_direction = 1.0
	position = _start_pos
	_update_visual()


func _update_visual() -> void:
	if _trim_mat != null:
		if is_moving:
			_trim_mat.albedo_color = Color(0.98, 0.78, 0.25)
			_trim_mat.emission = Color(1.0, 0.80, 0.25)
			_trim_mat.emission_energy_multiplier = 2.0
		else:
			_trim_mat.albedo_color = Color(0.32, 0.44, 0.56)
			_trim_mat.emission = Color(0.24, 0.36, 0.48)
			_trim_mat.emission_energy_multiplier = 0.25
	if _body_mat != null:
		_body_mat.albedo_color = Color(0.28, 0.45, 0.48) if is_moving else Color(0.21, 0.29, 0.39)
