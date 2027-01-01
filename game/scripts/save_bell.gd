class_name SaveBell
extends Area3D

## 暖金存档钟：靠近自动激活，回满血量、刷新存档点并重置测试小怪与脆墙（D-06 / D-30）

signal activated(bell_node: SaveBell, spawn_pos: Vector3)

var _bell_mesh: MeshInstance3D
var _ring_mesh: MeshInstance3D
var _light: OmniLight3D
var _base_rot_z: float = 0.0
var _cooldown: float = 0.0
var _swing_tween: Tween
var _is_current: bool = false


func _ready() -> void:
	add_to_group(&"save_bells")
	_bell_mesh = get_node_or_null("BellBody") as MeshInstance3D
	_ring_mesh = get_node_or_null("PulseRing") as MeshInstance3D
	_light = get_node_or_null("GlowLight") as OmniLight3D
	if _bell_mesh != null:
		_base_rot_z = _bell_mesh.rotation.z
	if _ring_mesh != null:
		_ring_mesh.visible = false
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(0.0, _cooldown - delta)


func set_is_current(active: bool) -> void:
	_is_current = active
	if _light != null:
		_light.light_energy = 1.6 if active else 0.7
		_light.light_color = Color(0.98, 0.85, 0.42) if active else Color(0.85, 0.68, 0.34)


func trigger_save() -> void:
	if _cooldown > 0.0:
		return
	_cooldown = 0.9
	activated.emit(self, global_position + Vector3(0.0, 1.05, 0.0))
	_play_visual_pulse()


## 检查敌人是否允许被存档钟/脱战重置（尊重 Boss 永久击败标记 permanently_defeated）
static func should_reset_enemy(enemy: Node) -> bool:
	if enemy == null or not is_instance_valid(enemy):
		return false
	if enemy.get("permanently_defeated") == true:
		return false
	return enemy.has_method("reset_enemy")


## 统一安全重置 enemies 组内所有未永久击败的敌人（供存档钟与脱战逻辑复用）
static func reset_respawnable_enemies(tree: SceneTree) -> void:
	if tree == null:
		return
	for node in tree.get_nodes_in_group(&"enemies"):
		if should_reset_enemy(node):
			node.call("reset_enemy")


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group(&"player"):
		trigger_save()


func _play_visual_pulse() -> void:
	if _bell_mesh != null:
		if _swing_tween != null and _swing_tween.is_valid():
			_swing_tween.kill()
		_swing_tween = create_tween()
		_swing_tween.tween_property(_bell_mesh, "rotation:z", _base_rot_z + 0.28, 0.09)
		_swing_tween.tween_property(_bell_mesh, "rotation:z", _base_rot_z - 0.22, 0.14)
		_swing_tween.tween_property(_bell_mesh, "rotation:z", _base_rot_z + 0.10, 0.14)
		_swing_tween.tween_property(_bell_mesh, "rotation:z", _base_rot_z, 0.14)
	if _ring_mesh != null:
		_ring_mesh.visible = true
		_ring_mesh.scale = Vector3(0.4, 0.4, 0.4)
		var mat := _ring_mesh.get_surface_override_material(0) as StandardMaterial3D
		if mat != null:
			mat.albedo_color.a = 0.85
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(_ring_mesh, "scale", Vector3(3.2, 3.2, 1.0), 0.52).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		if mat != null:
			tw.tween_property(mat, "albedo_color:a", 0.0, 0.52)
		tw.chain().tween_callback(func() -> void: _ring_mesh.visible = false)
