class_name BlastDoor
extends Node3D

## 双面防爆气密门（D-05 零错失 · D-20 ⑤ 船破漏气关门复压）
## - 位于 Bay 2 与 Bay 3 之间，左右两侧各有一个可交互开关（按 E 操作）。
## - 无论主角在门左（舱内）还是门右（外侧真空破口区），都可随时开关，绝不把玩家反锁在分支外！
## - 关门后立刻切断漏气抽吸，让 Bay 1 与 Bay 2 恢复正常气压。

signal door_state_changed(is_closed: bool)

@export var open_y: float = 8.2
@export var closed_y: float = 2.6
@export var switch_interact_radius: float = 2.2

var is_closed: bool = false

var _door_body: StaticBody3D = null
var _door_collider: CollisionShape3D = null
var _left_switch_area: Area3D = null
var _right_switch_area: Area3D = null
var _left_beacon_mat: StandardMaterial3D = null
var _right_beacon_mat: StandardMaterial3D = null
var _door_seal_mat: StandardMaterial3D = null
var _near_left: bool = false
var _near_right: bool = false


func _ready() -> void:
	add_to_group(&"blast_doors")
	_door_body = get_node_or_null("DoorBody") as StaticBody3D
	_door_collider = get_node_or_null("DoorBody/CollisionShape3D") as CollisionShape3D
	_left_switch_area = get_node_or_null("LeftSwitchArea") as Area3D
	_right_switch_area = get_node_or_null("RightSwitchArea") as Area3D

	var left_beacon := get_node_or_null("LeftSwitchVisual/Beacon") as MeshInstance3D
	if left_beacon != null:
		_left_beacon_mat = left_beacon.get_surface_override_material(0) as StandardMaterial3D
	var right_beacon := get_node_or_null("RightSwitchVisual/Beacon") as MeshInstance3D
	if right_beacon != null:
		_right_beacon_mat = right_beacon.get_surface_override_material(0) as StandardMaterial3D
	var seal := get_node_or_null("DoorBody/SealLight") as MeshInstance3D
	if seal != null:
		_door_seal_mat = seal.get_surface_override_material(0) as StandardMaterial3D

	if _left_switch_area != null:
		_left_switch_area.body_entered.connect(_on_left_entered)
		_left_switch_area.body_exited.connect(_on_left_exited)
	if _right_switch_area != null:
		_right_switch_area.body_entered.connect(_on_right_entered)
		_right_switch_area.body_exited.connect(_on_right_exited)

	_apply_door_immediate()


func _process(delta: float) -> void:
	if _door_body != null:
		var target_y: float = closed_y if is_closed else open_y
		_door_body.position.y = lerpf(_door_body.position.y, target_y, minf(1.0, delta * 12.0))


func toggle_door() -> bool:
	set_closed(not is_closed)
	return is_closed


func set_closed(closed: bool, immediate: bool = false) -> void:
	if is_closed == closed and not immediate:
		return
	is_closed = closed
	if _door_collider != null:
		_door_collider.disabled = not is_closed
	if immediate and _door_body != null:
		_door_body.position.y = closed_y if is_closed else open_y
	_refresh_beacons()
	door_state_changed.emit(is_closed)


## 从主角当前位置尝试按 E 互动（同时兼容左右双侧开关，D-05 绝不反锁）
func try_interact_from(player: Node3D) -> bool:
	if not is_player_near_either_side(player):
		return false
	toggle_door()
	return true


func is_player_near_left(player: Node3D = null) -> bool:
	if _near_left:
		return true
	if player != null and _left_switch_area != null:
		return player.global_position.distance_to(_left_switch_area.global_position) <= switch_interact_radius
	return false


func is_player_near_right(player: Node3D = null) -> bool:
	if _near_right:
		return true
	if player != null and _right_switch_area != null:
		return player.global_position.distance_to(_right_switch_area.global_position) <= switch_interact_radius
	return false


func is_player_near_either_side(player: Node3D = null) -> bool:
	return is_player_near_left(player) or is_player_near_right(player)


func get_nearest_side(player: Node3D = null) -> String:
	if is_player_near_left(player):
		return "left"
	if is_player_near_right(player):
		return "right"
	return ""


func get_left_switch_world_pos() -> Vector3:
	return _left_switch_area.global_position if _left_switch_area != null else global_position + Vector3(-1.8, 0.9, 0.0)


func get_right_switch_world_pos() -> Vector3:
	return _right_switch_area.global_position if _right_switch_area != null else global_position + Vector3(1.8, 0.9, 0.0)


func _apply_door_immediate() -> void:
	if _door_body != null:
		_door_body.position.y = closed_y if is_closed else open_y
	if _door_collider != null:
		_door_collider.disabled = not is_closed
	_refresh_beacons()


func _refresh_beacons() -> void:
	var col: Color = Color(0.26, 0.94, 0.62) if is_closed else Color(1.0, 0.52, 0.22)
	for mat in [_left_beacon_mat, _right_beacon_mat, _door_seal_mat]:
		if mat != null:
			mat.albedo_color = col
			mat.emission = col
			mat.emission_energy_multiplier = 1.6 if is_closed else 1.2


func _on_left_entered(body: Node3D) -> void:
	if body.is_in_group(&"player"):
		_near_left = true


func _on_left_exited(body: Node3D) -> void:
	if body.is_in_group(&"player"):
		_near_left = false


func _on_right_entered(body: Node3D) -> void:
	if body.is_in_group(&"player"):
		_near_right = true


func _on_right_exited(body: Node3D) -> void:
	if body.is_in_group(&"player"):
		_near_right = false
