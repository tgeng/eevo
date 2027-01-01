class_name EnemyProjectile
extends Area3D

## 铜锤练习偶吐出的慢速可弹反光弹（复用为 D-60 玩家吞弹反吐光弹 · D-87 弹反总规）
## - can_parry = false（如 BossGroundWave 地波）→ 不可弹反、不可格挡，只能跳躲
## - 仅轻弹反（LB）可在精准弹反窗内把 can_swallow = true 的炮弹吞入钟内（原弹销毁，进入 D-60 时停）
## - 重弹反（B+LB）无法捕获炮弹，仅能将其震碎弹开（无吞弹、无爆槽、无时停）
## - 轻态缩钟（LB 过期后）→ 扣 45% 能量硬扛不掉血；纯黑铁球（B/F 无 LB）不再挡弹，直接受伤！
## - 玩家 360° 选向反吐后（is_player_reflected = true）→ 伤敌 2 HP + 震退 + 击碎脆墙，撞实墙或超时销毁

@export var can_parry: bool = true
@export var can_swallow: bool = true
var velocity: Vector3 = Vector3(-6.4, 0.0, 0.0)
var owner_enemy: Node3D = null
var is_reflected: bool = false
var is_player_reflected: bool = false
var damage: int = 2
var piercing: bool = false
var hit_source: StringName = &"swallow_shot"
var _life: float = 5.0
var _mat: StandardMaterial3D
var _hit_enemies: Array[int] = []


func _ready() -> void:
	add_to_group(&"enemy_projectiles")
	var orb := get_node_or_null("OrbMesh") as MeshInstance3D
	if orb != null:
		_mat = orb.get_surface_override_material(0) as StandardMaterial3D
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	position += velocity * delta
	position.z = 0.0
	_life -= delta
	if _life <= 0.0:
		queue_free()


## 被玩家 LB 精准弹反后重新初始化为 360° 选向反吐光弹（金青高亮）
func setup_player_reflected(dir: Vector3, speed: float = 17.5, dmg: int = 2, pierce: bool = false, visual_scale: float = 1.35) -> void:
	is_player_reflected = true
	is_reflected = true
	damage = dmg
	piercing = pierce
	_hit_enemies.clear()
	_life = 3.0
	var clean_dir := Vector3(dir.x, dir.y, 0.0)
	if clean_dir.length_squared() < 0.0001:
		clean_dir = Vector3.RIGHT
	velocity = clean_dir.normalized() * speed
	if _mat == null:
		var orb := get_node_or_null("OrbMesh") as MeshInstance3D
		if orb != null:
			_mat = orb.get_surface_override_material(0) as StandardMaterial3D
	if _mat != null:
		_mat.albedo_color = Color(0.86, 0.98, 0.62)
		_mat.emission_enabled = true
		_mat.emission = Color(0.42, 0.96, 0.88)
		_mat.emission_energy_multiplier = 3.4
	scale = Vector3(visual_scale, visual_scale, visual_scale)


## 保留旧版自动反弹辅助方法（同步标记 is_player_reflected）
func reflect(from_pos: Vector3) -> void:
	if is_reflected or is_player_reflected:
		return
	var dir: Vector3 = Vector3(-signf(velocity.x), 0.12, 0.0)
	if owner_enemy != null and is_instance_valid(owner_enemy):
		dir = (owner_enemy.global_position + Vector3(0.0, 0.25, 0.0) - from_pos)
		dir.z = 0.0
	if dir.length_squared() < 0.01:
		dir = Vector3.RIGHT
	setup_player_reflected(dir, 14.5)


## 统一查询碰撞视觉中心（子类如贴地波可覆写偏移，保持主角弹反扫描零耦合）
func get_hit_center() -> Vector3:
	return global_position


func _on_body_entered(body: Node3D) -> void:
	if is_queued_for_deletion():
		return
	if is_player_reflected or is_reflected:
		if body.is_in_group(&"enemies") and body.has_method("take_damage"):
			var id: int = body.get_instance_id()
			if _hit_enemies.has(id):
				return
			_hit_enemies.append(id)
			# 兼容旧 4 参数小怪与新 5 参数 Boss（末尾追加 hit_source）
			if body.has_method("take_damage") and body.get_method_argument_count(&"take_damage") >= 5:
				body.call("take_damage", damage, velocity.normalized(), true, piercing, hit_source)
			else:
				body.call("take_damage", damage, velocity.normalized(), true, piercing)
			if not piercing:
				queue_free()
			return
		if body is WallSurface:
			var wall := body as WallSurface
			if wall.surface_kind == WallSurface.SurfaceKind.BRITTLE and not wall.is_broken:
				wall.shatter(velocity)
				if piercing:
					return
			queue_free()
			return
		return

	if body.is_in_group(&"player"):
		if body.has_method("receive_projectile"):
			# D-60："parried" 时光弹已被主角吞入钟内等待 360° 反吐，原弹直接销毁不再自动反弹
			var _handled: String = String(body.call("receive_projectile", self))
			queue_free()
		return

	if body is WallSurface:
		queue_free()
