class_name PowerZone
extends Area3D

## 通电区（D-17 / D-30）
## 站在上面时普通能量锁死 100% 不消耗；
## 但绝不会攒出爆槽，也不能免掉爆槽消耗！

signal player_zone_changed(active: bool)

var _time: float = 0.0
var _strip_mat: StandardMaterial3D
var _player_inside: bool = false


func _ready() -> void:
	add_to_group(&"power_zones")
	var strip := get_node_or_null("GlowStrip") as MeshInstance3D
	if strip != null:
		_strip_mat = strip.get_surface_override_material(0) as StandardMaterial3D
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _process(delta: float) -> void:
	_time += delta
	if _strip_mat != null:
		var pulse: float = 1.15 + sin(_time * 4.5) * 0.35 + (0.65 if _player_inside else 0.0)
		_strip_mat.emission_energy_multiplier = pulse


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group(&"player"):
		_player_inside = true
		if body.has_method("set_in_power_zone"):
			body.call("set_in_power_zone", true)
		player_zone_changed.emit(true)


func _on_body_exited(body: Node3D) -> void:
	if body.is_in_group(&"player"):
		_player_inside = false
		if body.has_method("set_in_power_zone"):
			body.call("set_in_power_zone", false)
		player_zone_changed.emit(false)
