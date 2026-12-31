class_name SliceKey
extends Area3D

## 翡翠温室钥（SliceKey）
## 收集后立刻点亮 HUD「温室钥: 已获得」并远程解锁通往终点圣殿的 SliceGate。
## 支持按 R 重玩时完整复位。

signal collected(key_node: SliceKey)

@export var key_id: String = "greenhouse_key"

var is_collected: bool = false
var _time: float = 0.0
var _base_y: float = 0.0
var _visual_root: Node3D
var _outer_ring: Node3D
var _collider: CollisionShape3D
var _light: OmniLight3D
var _base_light_energy: float = 1.6


func _ready() -> void:
	add_to_group(&"slice_keys")
	_base_y = position.y
	_visual_root = get_node_or_null("VisualRoot") as Node3D
	_outer_ring = get_node_or_null("VisualRoot/OuterRing") as Node3D
	_collider = get_node_or_null("CollisionShape3D") as CollisionShape3D
	_light = get_node_or_null("GlowLight") as OmniLight3D
	if _light != null:
		_base_light_energy = _light.light_energy
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	if is_collected:
		return
	_time += delta
	# 悬浮上下轻轻呼吸，让玩家在远处一眼认出关键道具
	position.y = _base_y + sin(_time * 2.5) * 0.20
	if _visual_root != null:
		_visual_root.rotation.y += delta * 1.4
	if _outer_ring != null:
		_outer_ring.rotation.x += delta * 1.8
		_outer_ring.rotation.z -= delta * 1.1


func _on_body_entered(body: Node3D) -> void:
	if is_collected or not body.is_in_group(&"player"):
		return
	collect()


## 执行收集流程（也可供自动化测试直接调用）
func collect() -> void:
	if is_collected:
		return
	is_collected = true
	if _collider != null:
		_collider.set_deferred("disabled", true)
	if _light != null:
		_light.light_energy = 0.0
	if _visual_root != null:
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(_visual_root, "scale", Vector3(1.85, 1.85, 1.85), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(_visual_root, "position:y", 0.9, 0.22)
		tw.chain().tween_callback(func() -> void:
			if _visual_root != null:
				_visual_root.visible = false
		)
	collected.emit(self)


## 按 R 重玩时恢复钥匙到初始未收集状态
func reset_key() -> void:
	is_collected = false
	position.y = _base_y
	if _collider != null:
		_collider.disabled = false
	if _visual_root != null:
		_visual_root.visible = true
		_visual_root.scale = Vector3.ONE
		_visual_root.position = Vector3.ZERO
	if _light != null:
		_light.light_energy = _base_light_energy
