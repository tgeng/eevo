class_name AirZone
extends Area3D

## 大气分区（D-13 / D-15 ④ / D-20 ⑤ / D-26）
## 负责管理所在舱室的大气双态：
## - PRESSURIZED（增压有空气）：风扇与开伞正常产生气动升力
## - VACUUM（真空）：风扇仍可视觉空转但零风力；开伞完全零升力，按重力干脆下坠！
## - BREACH_LEAK（船体破损漏气）：舱内失压，同时产生向右侧破口抽吸的强风（开伞会被当成风帆拽向破口！）

signal atmosphere_changed(zone_name: String, state: int)

enum AtmosphereState { PRESSURIZED, VACUUM, BREACH_LEAK }

@export var zone_id: String = "bay_1"
@export var zone_title: String = "舱室"
@export var base_pressurized: bool = true
@export var is_deep_space: bool = false
@export var breach_pull_accel: float = 38.0
@export var breach_sail_accel: float = 68.0
@export var breach_max_pull_speed: float = 14.5

var breach_leaking: bool = false
var _player_inside: EevoPlayer = null
var _ambient_tint_mesh: MeshInstance3D = null
var _ambient_tint_mat: StandardMaterial3D = null


func _ready() -> void:
	# 必须早于 EevoPlayer (_physics_process priority = 0) 执行，
	# 才能在 move_and_slide 前修正真空开伞重力与漏气抽吸风力。
	process_physics_priority = -10
	add_to_group(&"air_zones")
	_ambient_tint_mesh = get_node_or_null("AmbientTint") as MeshInstance3D
	if _ambient_tint_mesh != null:
		_ambient_tint_mat = _ambient_tint_mesh.get_surface_override_material(0) as StandardMaterial3D
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_refresh_visual_tint()


func _physics_process(delta: float) -> void:
	if _player_inside == null or not is_instance_valid(_player_inside):
		return
	if _player_inside.current_state == EevoPlayer.MoveState.RESPAWN:
		return

	var has_air: bool = is_air_present()
	# 1. 有空气 vs 真空：动态切换 EevoPlayer 开伞最大下落速度
	# 注意：真空下在 EevoPlayer 运行前补足额外 0.65g，与 EevoPlayer 内部 0.35g 刚好合成为 1.0g 自由落体（D-15 ④ / D-26）
	if has_air:
		_player_inside.glide_max_fall = 3.6
	else:
		_player_inside.glide_max_fall = 26.0
		var will_glide: bool = (
			_player_inside.current_state == EevoPlayer.MoveState.GLIDE
			or (
				_player_inside.current_state == EevoPlayer.MoveState.NORMAL
				and not _player_inside.is_on_floor()
				and Input.is_action_pressed(&"jump_glide")
				and _player_inside.velocity.y < 0.0
				and _player_inside._jelly_pulse_timer <= 0.0
				and _player_inside._has_any_energy()
			)
		)
		if will_glide:
			_player_inside.velocity += _player_inside.gravity_dir * (_player_inside.gravity_strength * 0.65) * delta
			_player_inside.velocity.y = maxf(_player_inside.velocity.y, -26.0)

	# 2. 船破漏气向右侧破口抽吸（D-20 ⑤）：开伞时如同一面风帆，会被猛烈拽向破口！
	if breach_leaking:
		_apply_breach_suction(_player_inside, delta)


func _apply_breach_suction(player: EevoPlayer, delta: float) -> void:
	if player.current_state == EevoPlayer.MoveState.MAGNET or player.current_state == EevoPlayer.MoveState.DASH or player.current_state == EevoPlayer.MoveState.IRON_JET:
		return
	var is_gliding_sail: bool = (
		player.current_state == EevoPlayer.MoveState.GLIDE
		or (
			player.current_state == EevoPlayer.MoveState.NORMAL
			and not player.is_on_floor()
			and Input.is_action_pressed(&"jump_glide")
			and player.velocity.y < 0.0
			and player._has_any_energy()
		)
	)
	if is_gliding_sail:
		# 开伞张开宽翼，像风帆一样被猛烈抽向右侧破口（压过空中阻尼 24.0）
		player.velocity.x = move_toward(player.velocity.x, breach_max_pull_speed, breach_sail_accel * delta)
	elif player.current_state == EevoPlayer.MoveState.IRON_BALL:
		# 重态黑铁球抗风能力强，只在空中或滚动时受到轻微推力
		var iron_pull: float = 14.0 if player.is_on_floor() else 8.0
		player.velocity.x = move_toward(player.velocity.x, 3.5, iron_pull * delta)
	elif player.is_on_floor():
		# 站在地面也会感到向破口方向的明显拉扯，但按左方向键仍能逆风走回开关（不会卡死）
		if absf(Input.get_axis(&"move_left", &"move_right")) < 0.05:
			player.velocity.x = move_toward(player.velocity.x, 4.2, 108.0 * delta)
	else:
		# 常态滞空受稳态抽吸气流向右侧破口拉扯（压过空中阻尼 24.0）
		var target_vx: float = maxf(player.velocity.x, 7.2)
		player.velocity.x = move_toward(player.velocity.x, target_vx, breach_pull_accel * delta)


## 返回当前是否处于“有空气（增压）”状态
func is_air_present() -> bool:
	if is_deep_space:
		return false
	if breach_leaking:
		return false
	return base_pressurized


## 返回当前大气状态枚举
func get_atmosphere_state() -> AtmosphereState:
	if is_deep_space:
		return AtmosphereState.VACUUM
	if breach_leaking:
		return AtmosphereState.BREACH_LEAK
	return AtmosphereState.PRESSURIZED if base_pressurized else AtmosphereState.VACUUM


func set_pressurized(pressurized: bool) -> void:
	if is_deep_space:
		return
	base_pressurized = pressurized
	_refresh_visual_tint()
	atmosphere_changed.emit(zone_id, get_atmosphere_state())


func set_breach_leaking(leaking: bool) -> void:
	if is_deep_space:
		return
	breach_leaking = leaking
	_refresh_visual_tint()
	atmosphere_changed.emit(zone_id, get_atmosphere_state())


func get_player_inside() -> EevoPlayer:
	return _player_inside


func get_state_text() -> String:
	match get_atmosphere_state():
		AtmosphereState.PRESSURIZED:
			return "增压有空气"
		AtmosphereState.BREACH_LEAK:
			return "船破漏气中！"
		_:
			return "真空（开伞零升力）"


func _refresh_visual_tint() -> void:
	if _ambient_tint_mat == null:
		return
	match get_atmosphere_state():
		AtmosphereState.PRESSURIZED:
			_ambient_tint_mat.albedo_color = Color(0.26, 0.78, 0.88, 0.04)
		AtmosphereState.BREACH_LEAK:
			_ambient_tint_mat.albedo_color = Color(0.95, 0.36, 0.22, 0.09)
		AtmosphereState.VACUUM:
			_ambient_tint_mat.albedo_color = Color(0.10, 0.16, 0.28, 0.11)


func _on_body_entered(body: Node3D) -> void:
	if body is EevoPlayer:
		_player_inside = body as EevoPlayer
		_player_inside.glide_max_fall = 3.6 if is_air_present() else 26.0


func _on_body_exited(body: Node3D) -> void:
	if body == _player_inside:
		_player_inside.glide_max_fall = 3.6
		_player_inside = null
