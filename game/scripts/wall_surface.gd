class_name WallSurface
extends StaticBody3D

## 三态墙面与导磁/棘刺弹反/普通地台基类（全部纯几何体占位，一眼区分功能）
## SOLID = 普通地台/边框
## BRITTLE = 乳白半透锯齿裂纹脆墙（高速铁球/喷气碎穿，回普通蓝）
## IRON = 深炭黑金属墙（撞上「咣！」停住迸火星，同时可磁吸）
## ORANGE_BOUNCE = 亮柿子橙弹性墙（仅铁球 100% 无损弹性反弹；卡 LB 弹反窗可 1.2x 超速 +24 蓝！）
## MAGNETIC = 导磁合金墙/天花板（可按住 RT/U 磁吸攀爬与倒走）
## HAZARD_BOUNCE = 绯红金棘刺弹反墙（任何形态撞上都必须在瞬间按 LB 弹反，成功满蓝+1爆槽+超速弹飞！）

signal shattered(wall: WallSurface)

enum SurfaceKind { SOLID, BRITTLE, IRON, ORANGE_BOUNCE, MAGNETIC, HAZARD_BOUNCE }

@export var surface_kind: SurfaceKind = SurfaceKind.SOLID
@export var is_magnetic: bool = false
@export var bounce_speed_min: float = 15.8
@export var bounce_speed_max: float = 27.0
@export var block_size: Vector3 = Vector3(1.0, 1.0, 2.0)

var is_broken: bool = false
var _visual_root: Node3D
var _collider: CollisionShape3D
var _base_visual_pos: Vector3 = Vector3.ZERO
var _base_visual_scale: Vector3 = Vector3.ONE
var _pulse_tween: Tween


func _ready() -> void:
	_visual_root = get_node_or_null("VisualRoot") as Node3D
	_collider = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if _visual_root != null:
		_base_visual_pos = _visual_root.position
		_base_visual_scale = _visual_root.scale
	if surface_kind == SurfaceKind.BRITTLE:
		add_to_group(&"brittle_walls")
	elif surface_kind == SurfaceKind.IRON:
		add_to_group(&"iron_walls")
	elif surface_kind == SurfaceKind.ORANGE_BOUNCE:
		add_to_group(&"orange_bounce_walls")
	elif surface_kind == SurfaceKind.HAZARD_BOUNCE:
		add_to_group(&"hazard_bounce_walls")

	# 铁墙与专门的导磁合金面都允许脚踝磁力环吸附
	if surface_kind == SurfaceKind.IRON or surface_kind == SurfaceKind.MAGNETIC:
		is_magnetic = true
	if is_magnetic:
		add_to_group(&"magnetic_surfaces")


## 脆墙高速撞碎：隐藏主体、禁用碰撞并喷出乳白碎片
func shatter(impact_dir: Vector3) -> void:
	if is_broken or surface_kind != SurfaceKind.BRITTLE:
		return
	is_broken = true
	if _collider != null:
		_collider.set_deferred("disabled", true)
	if _visual_root != null:
		_visual_root.visible = false
	_spawn_shards(impact_dir)
	shattered.emit(self)


## 存档钟或按 R 时恢复脆墙
func reset_surface() -> void:
	is_broken = false
	if _collider != null:
		_collider.set_deferred("disabled", false)
	if _visual_root != null:
		_visual_root.visible = true
		_visual_root.position = _base_visual_pos
		_visual_root.scale = _base_visual_scale


## 深炭铁墙撞击反馈：短震 + 迸金火星
func trigger_iron_impact(world_pos: Vector3, normal: Vector3) -> void:
	_spawn_sparks(world_pos, normal, Color(1.0, 0.78, 0.30), 8)
	if _visual_root == null:
		return
	if _pulse_tween != null and _pulse_tween.is_valid():
		_pulse_tween.kill()
	_pulse_tween = create_tween()
	var offset := -normal * 0.08
	_pulse_tween.tween_property(_visual_root, "position", _base_visual_pos + offset, 0.04)
	_pulse_tween.tween_property(_visual_root, "position", _base_visual_pos, 0.08)


## 橙色弹性墙回弹反馈：软压回弹 + 亮金波纹火花
func trigger_bounce(world_pos: Vector3, normal: Vector3) -> void:
	_spawn_sparks(world_pos, normal, Color(1.0, 0.88, 0.56), 6)
	if _visual_root == null:
		return
	if _pulse_tween != null and _pulse_tween.is_valid():
		_pulse_tween.kill()
	_pulse_tween = create_tween()
	_pulse_tween.tween_property(_visual_root, "scale", Vector3(_base_visual_scale.x * 0.72, _base_visual_scale.y * 1.12, _base_visual_scale.z), 0.05)
	_pulse_tween.tween_property(_visual_root, "scale", Vector3(_base_visual_scale.x * 1.15, _base_visual_scale.y * 0.94, _base_visual_scale.z), 0.09)
	_pulse_tween.tween_property(_visual_root, "scale", _base_visual_scale, 0.12)


## 棘刺弹反墙（HAZARD_BOUNCE）碰撞反馈：弹反成功迸亮金火花，失手迸尖锐绯红火花
func trigger_hazard_bounce(world_pos: Vector3, normal: Vector3, parried: bool) -> void:
	if parried:
		_spawn_sparks(world_pos, normal, Color(1.0, 0.90, 0.30), 12)
	else:
		_spawn_sparks(world_pos, normal, Color(0.98, 0.20, 0.28), 10)
	if _visual_root == null:
		return
	if _pulse_tween != null and _pulse_tween.is_valid():
		_pulse_tween.kill()
	_pulse_tween = create_tween()
	if parried:
		_pulse_tween.tween_property(_visual_root, "scale", Vector3(_base_visual_scale.x * 0.78, _base_visual_scale.y * 1.16, _base_visual_scale.z), 0.05)
		_pulse_tween.tween_property(_visual_root, "scale", Vector3(_base_visual_scale.x * 1.18, _base_visual_scale.y * 0.92, _base_visual_scale.z), 0.09)
		_pulse_tween.tween_property(_visual_root, "scale", _base_visual_scale, 0.12)
	else:
		var recoil := -normal * 0.14
		_pulse_tween.tween_property(_visual_root, "position", _base_visual_pos + recoil, 0.04)
		_pulse_tween.tween_property(_visual_root, "position", _base_visual_pos + recoil * -0.5, 0.05)
		_pulse_tween.tween_property(_visual_root, "position", _base_visual_pos, 0.08)


func _spawn_shards(impact_dir: Vector3) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var dir_norm: Vector3 = impact_dir.normalized() if impact_dir.length_squared() > 0.01 else Vector3.RIGHT
	for i in range(10):
		var shard := MeshInstance3D.new()
		var box := BoxMesh.new()
		var s: float = randf_range(0.16, 0.34)
		box.size = Vector3(s, s * randf_range(0.6, 1.4), s * 0.6)
		shard.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.92, 0.94, 0.96, 0.88)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.emission_enabled = true
		mat.emission = Color(0.75, 0.88, 0.95)
		mat.emission_energy_multiplier = 0.35
		shard.set_surface_override_material(0, mat)
		parent_node.add_child(shard)
		shard.global_position = global_position + Vector3(randf_range(-0.25, 0.25), randf_range(-1.1, 1.1), randf_range(-0.4, 0.4))

		var target_pos: Vector3 = shard.global_position + (dir_norm * randf_range(2.2, 4.8)) + Vector3(randf_range(-1.2, 1.2), randf_range(-1.4, 2.2), randf_range(-0.6, 0.6))
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(shard, "global_position", target_pos, 0.48).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(shard, "rotation", Vector3(randf_range(-5.0, 5.0), randf_range(-5.0, 5.0), randf_range(-6.0, 6.0)), 0.48)
		tw.tween_property(shard, "scale", Vector3.ZERO, 0.48).set_delay(0.15)
		tw.chain().tween_callback(shard.queue_free)


func _spawn_sparks(world_pos: Vector3, normal: Vector3, color: Color, count: int) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	for i in range(count):
		var spark := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.09, 0.09, 0.09)
		spark.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 2.2
		spark.set_surface_override_material(0, mat)
		parent_node.add_child(spark)
		spark.global_position = world_pos + Vector3(0.0, 0.0, 0.25)

		var angle: float = randf_range(-1.15, 1.15)
		var base_dir: Vector3 = normal.normalized() if normal.length_squared() > 0.01 else Vector3.UP
		var scatter: Vector3 = base_dir.rotated(Vector3.BACK, angle) * randf_range(1.2, 3.0)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(spark, "global_position", spark.global_position + scatter, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(spark, "scale", Vector3.ZERO, 0.26)
		tw.chain().tween_callback(spark.queue_free)
