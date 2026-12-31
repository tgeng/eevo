class_name StarPickup
extends Area3D

## 金星收集品（死后永久保留，遵循 D-06 无惩罚规则）

signal collected(star_id: String)

@export var star_id: String = "star_01"

var is_collected: bool = false
var _time: float = 0.0
var _base_y: float = 0.0
var _visual: Node3D
var _collider: CollisionShape3D


func _ready() -> void:
	add_to_group(&"star_pickups")
	_base_y = position.y
	_visual = get_node_or_null("VisualRoot") as Node3D
	_collider = get_node_or_null("CollisionShape3D") as CollisionShape3D
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	if is_collected:
		return
	_time += delta
	position.y = _base_y + sin(_time * 2.4) * 0.18
	if _visual != null:
		_visual.rotation.y += delta * 1.8
		_visual.rotation.z = sin(_time * 1.5) * 0.15


func _on_body_entered(body: Node3D) -> void:
	if is_collected or not body.is_in_group(&"player"):
		return
	is_collected = true
	if _collider != null:
		_collider.set_deferred("disabled", true)
	if _visual != null:
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(_visual, "scale", Vector3(1.8, 1.8, 1.8), 0.18)
		tw.tween_property(_visual, "position:y", 0.9, 0.18)
		tw.chain().tween_callback(func() -> void: _visual.visible = false)
	collected.emit(star_id)
