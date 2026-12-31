class_name EnemyProjectile
extends Area3D

## 铜锤练习偶吐出的慢速可弹反光弹
## - LB 精准弹反窗内碰到 → 反弹成亮金光弹飞向敌人（+1 爆槽！）
## - 黑铁球 / 冲刺状态下撞到 → 直接崩散不掉血

var velocity: Vector3 = Vector3(-6.4, 0.0, 0.0)
var owner_enemy: Node3D = null
var is_reflected: bool = false
var _life: float = 5.0
var _mat: StandardMaterial3D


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


## 被玩家 LB 精准弹反时调用：反飞向来源并变成耀眼金色
func reflect(from_pos: Vector3) -> void:
	if is_reflected:
		return
	is_reflected = true
	_life = 3.0
	var dir: Vector3 = Vector3(-signf(velocity.x), 0.12, 0.0)
	if owner_enemy != null and is_instance_valid(owner_enemy):
		dir = (owner_enemy.global_position + Vector3(0.0, 0.25, 0.0) - from_pos)
		dir.z = 0.0
	if dir.length_squared() < 0.01:
		dir = Vector3.RIGHT
	velocity = dir.normalized() * 14.5
	if _mat != null:
		_mat.albedo_color = Color(1.0, 0.88, 0.26)
		_mat.emission = Color(1.0, 0.82, 0.20)
		_mat.emission_energy_multiplier = 3.0
	scale = Vector3(1.3, 1.3, 1.3)


func _on_body_entered(body: Node3D) -> void:
	if is_reflected:
		if body.is_in_group(&"enemies") and body.has_method("take_damage"):
			body.call("take_damage", 2, velocity.normalized(), true, false)
			queue_free()
			return
		if body is WallSurface:
			queue_free()
			return
		return

	if body.is_in_group(&"player"):
		if body.has_method("receive_projectile"):
			var handled: String = String(body.call("receive_projectile", self))
			if handled == "parried":
				reflect(body.global_position)
				return
			queue_free()
		return

	if body is WallSurface:
		queue_free()
