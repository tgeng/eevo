class_name EnergyOrb
extends Area3D

## 浮动回蓝能量球（◎）：吃掉瞬回普通蓝 + 刷新一次空中冲刺，3 秒后自动重生（不攒爆槽！）

@export var restore_amount: float = 42.0
@export var respawn_time: float = 3.0

var _is_available: bool = true
var _respawn_timer: float = 0.0
var _time: float = 0.0
var _base_y: float = 0.0
var _visual_root: Node3D
var _collider: CollisionShape3D


func _ready() -> void:
	add_to_group(&"energy_orbs")
	_base_y = position.y
	_visual_root = get_node_or_null("VisualRoot") as Node3D
	_collider = get_node_or_null("CollisionShape3D") as CollisionShape3D
	_time = randf() * TAU
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	_time += delta
	if _is_available:
		position.y = _base_y + sin(_time * 2.8) * 0.16
		if _visual_root != null:
			_visual_root.rotation.y += delta * 1.4
	else:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			reset_orb()


func reset_orb() -> void:
	_is_available = true
	_respawn_timer = 0.0
	if _collider != null:
		_collider.set_deferred("disabled", false)
	if _visual_root != null:
		_visual_root.visible = true
		_visual_root.scale = Vector3(0.1, 0.1, 0.1)
		var tw := create_tween()
		tw.tween_property(_visual_root, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_body_entered(body: Node3D) -> void:
	if not _is_available or not body.is_in_group(&"player"):
		return
	_is_available = false
	_respawn_timer = respawn_time
	if _collider != null:
		_collider.set_deferred("disabled", true)
	if _visual_root != null:
		_visual_root.visible = false
	if body.has_method("collect_energy_orb"):
		body.call("collect_energy_orb", restore_amount)
