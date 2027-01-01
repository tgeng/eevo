class_name BossGroundWave
extends EnemyProjectile

## #1 Boss「铆钉滚筒兽」高跳砸地放出的贴地金波
## 继承自 EnemyProjectile，按 D-87 显式设 can_parry = false 与 can_swallow = false：
## - 单跳 A 即可轻松跃过
## - 不可被轻/重弹反或缩钟格挡，只能跳躲（命中扣 1 HP）
## - 沿地面 x ∈ [arena_min_x, arena_max_x] 平滑前进，触墙消散，不因碰到地板提前销毁。

var dir_x: float = 1.0
var speed: float = 8.5
var arena_min_x: float = -10.2
var arena_max_x: float = 10.2
var _wave_mesh: MeshInstance3D = null
var _pulse_time: float = 0.0


func _init() -> void:
	can_parry = false
	can_swallow = false
	damage = 1


func _ready() -> void:
	add_to_group(&"enemy_projectiles")
	can_parry = false
	can_swallow = false
	_life = 4.0
	velocity = Vector3(dir_x * speed, 0.0, 0.0)
	_build_shape_and_visual()
	body_entered.connect(_on_wave_body_entered)


func setup_wave(direction_x: float, move_speed: float = 8.5, owner_node: Node3D = null, min_x: float = -10.2, max_x: float = 10.2) -> void:
	dir_x = 1.0 if direction_x >= 0.0 else -1.0
	speed = move_speed
	owner_enemy = owner_node
	arena_min_x = min_x
	arena_max_x = max_x
	velocity = Vector3(dir_x * speed, 0.0, 0.0)
	if _wave_mesh != null:
		_wave_mesh.scale.x = dir_x


func _build_shape_and_visual() -> void:
	var has_col: bool = false
	for child in get_children():
		if child is CollisionShape3D:
			has_col = true
			break
	if not has_col:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.92, 0.98, 2.2)
		col.shape = box
		col.position = Vector3(0.0, 0.50, 0.0)
		add_child(col)

	var body := Node3D.new()
	body.name = "WaveVisual"
	add_child(body)

	# 主体：锐利暖金冲击波鳍片（高 1.0m，单跳 A 轻松越过）
	_wave_mesh = MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.left_to_right = 0.25 if dir_x >= 0.0 else 0.75
	prism.size = Vector3(1.15, 1.0, 1.45)
	_wave_mesh.mesh = prism
	_wave_mesh.position = Vector3(0.0, 0.50, 0.0)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.80, 0.24, 0.92)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.72, 0.18)
	mat.emission_energy_multiplier = 2.4
	_wave_mesh.set_surface_override_material(0, mat)
	body.add_child(_wave_mesh)

	# 亮白前锋辉光条，强调高速贴地冲击读感
	var crest := MeshInstance3D.new()
	var crest_box := BoxMesh.new()
	crest_box.size = Vector3(0.22, 0.88, 1.6)
	crest.mesh = crest_box
	crest.position = Vector3(dir_x * 0.25, 0.44, 0.04)
	var crest_mat := StandardMaterial3D.new()
	crest_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	crest_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	crest_mat.albedo_color = Color(1.0, 0.97, 0.82, 0.88)
	crest.set_surface_override_material(0, crest_mat)
	body.add_child(crest)


func _physics_process(delta: float) -> void:
	_pulse_time += delta
	velocity = Vector3(dir_x * speed, 0.0, 0.0)
	position.x += velocity.x * delta
	position.y = 0.0
	position.z = 0.0
	if _wave_mesh != null:
		_wave_mesh.scale.y = 0.94 + sin(_pulse_time * 24.0) * 0.08
	_life -= delta
	if _life <= 0.0 or position.x < arena_min_x - 0.1 or position.x > arena_max_x + 0.1:
		queue_free()


func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, 0.50, 0.0)


func _on_wave_body_entered(body: Node3D) -> void:
	if is_queued_for_deletion():
		return
	if body == owner_enemy:
		return
	if body.is_in_group(&"player"):
		if body.has_method("receive_projectile"):
			var _handled: String = String(body.call("receive_projectile", self))
			queue_free()
