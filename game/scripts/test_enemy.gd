class_name TestEnemy
extends CharacterBody3D

## 铜锤练习偶（中庭测试小怪）
## - 来回巡逻，周期性举锤闪金光预告并吐出慢速可弹反光弹
## - 可被：LB 弹反震晕 2.0s（+1 爆槽）、黑铁球/喷气撞击（+1 爆槽）、RB 冲刺近身撞、跳踩伤害
## - 可被红围巾（X/J）系住当肉盾挡光弹、甩飞撞墙/掉刺（D-41）或接 LB+A 重撞
## - 打倒后在存档钟或按 R 可重新刷新（D-30）

signal defeated(enemy: TestEnemy)
signal damaged(enemy: TestEnemy, hp_left: int)

@export var max_hp: int = 3
@export var patrol_left_x: float = -0.2
@export var patrol_right_x: float = 5.2
@export var move_speed: float = 2.0
@export var attack_interval: float = 2.8
@export var telegraph_time: float = 0.65

var hp: int = 3
var stun_timer: float = 0.0
var is_defeated: bool = false
var is_telegraphing: bool = false
var is_grabbed: bool = false
var is_flung: bool = false
var _fling_timer: float = 0.0
var _grab_wobble_time: float = 0.0

var _home_pos: Vector3 = Vector3.ZERO
var _facing: float = -1.0
var _attack_timer: float = 1.6
var _telegraph_timer: float = 0.0
var _hurt_flash_timer: float = 0.0
var _hit_cooldown: float = 0.0
var _knock_vel_x: float = 0.0
var _player_ref: Node3D = null

var _visual_root: Node3D
var _hammer_pivot: Node3D
var _eye_mat: StandardMaterial3D
var _body_mat: StandardMaterial3D
var _stun_ring: Node3D
var _pip_meshes: Array[MeshInstance3D] = []
var _collider: CollisionShape3D


func _ready() -> void:
	add_to_group(&"enemies")
	axis_lock_linear_z = true
	_home_pos = global_position
	hp = max_hp
	_visual_root = get_node_or_null("VisualRoot") as Node3D
	_hammer_pivot = get_node_or_null("VisualRoot/HammerPivot") as Node3D
	_stun_ring = get_node_or_null("VisualRoot/StunRing") as Node3D
	_collider = get_node_or_null("CollisionShape3D") as CollisionShape3D
	var eye := get_node_or_null("VisualRoot/VisorEye") as MeshInstance3D
	if eye != null:
		_eye_mat = eye.get_surface_override_material(0) as StandardMaterial3D
	var torso := get_node_or_null("VisualRoot/Torso") as MeshInstance3D
	if torso != null:
		_body_mat = torso.get_surface_override_material(0) as StandardMaterial3D
	var pips_root := get_node_or_null("HpPips") as Node3D
	if pips_root != null:
		for child in pips_root.get_children():
			if child is MeshInstance3D:
				_pip_meshes.append(child as MeshInstance3D)
	if _stun_ring != null:
		_stun_ring.visible = false
	_refresh_hp_pips()


func set_player_ref(player: Node3D) -> void:
	_player_ref = player


func _physics_process(delta: float) -> void:
	if is_defeated:
		return

	if _hit_cooldown > 0.0:
		_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
	if _hurt_flash_timer > 0.0:
		_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)

	# 被红围巾系住时：暂停巡逻、攻击与重力，由主角驱动悬停在身前
	if is_grabbed:
		_grab_wobble_time += delta * 14.0
		velocity = Vector3.ZERO
		is_telegraphing = false
		if _stun_ring != null:
			_stun_ring.visible = false
		if _visual_root != null:
			_visual_root.rotation.z = sin(_grab_wobble_time) * 0.14
		_update_visual_tint()
		return

	# 被红围巾甩飞或重撞飞出：受重力抛物线飞行，撞墙扣血、掉刺秒杀！
	if is_flung:
		_fling_timer = maxf(0.0, _fling_timer - delta)
		stun_timer = maxf(0.0, stun_timer - delta)
		is_telegraphing = false
		velocity.y = maxf(-28.0, velocity.y - 30.0 * delta)
		var pre_vel: Vector3 = velocity
		var pre_speed: float = pre_vel.length()
		if _stun_ring != null:
			_stun_ring.visible = stun_timer > 0.0
			_stun_ring.rotation.y += delta * 6.5
		if _visual_root != null:
			var spin_dir: float = signf(velocity.x) if absf(velocity.x) > 0.1 else 1.0
			_visual_root.rotation.z -= delta * 10.5 * spin_dir
		_move_xy()
		if _check_spike_hazard_kill():
			return
		var hit_wall_impact: bool = false
		for i in range(get_slide_collision_count()):
			var col: KinematicCollision3D = get_slide_collision(i)
			var col_n := Vector3(col.get_normal().x, col.get_normal().y, 0.0)
			if col_n.length_squared() > 0.0001:
				col_n = col_n.normalized()
				var normal_speed: float = -pre_vel.dot(col_n)
				if normal_speed > 9.0 or (absf(col_n.x) > 0.6 and pre_speed > 9.0):
					hit_wall_impact = true
					break
		if hit_wall_impact:
			is_flung = false
			_fling_timer = 0.0
			take_damage(1, -pre_vel, false, true)
			return
		if _fling_timer <= 0.0 or (is_on_floor() and _fling_timer < 0.95):
			is_flung = false
			_fling_timer = 0.0
			_knock_vel_x = velocity.x * 0.5
		_update_visual_tint()
		return

	# 应用自定义重力（项目默认重力为 0）
	if not is_on_floor():
		velocity.y = maxf(-24.0, velocity.y - 30.0 * delta)
	else:
		velocity.y = 0.0

	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - delta)
		is_telegraphing = false
		_knock_vel_x = move_toward(_knock_vel_x, 0.0, 20.0 * delta)
		velocity.x = _knock_vel_x
		if _stun_ring != null:
			_stun_ring.visible = true
			_stun_ring.rotation.y += delta * 6.5
		if _visual_root != null:
			_visual_root.rotation.z = lerpf(_visual_root.rotation.z, sin(stun_timer * 18.0) * 0.16, minf(1.0, delta * 12.0))
		_update_visual_tint()
		_move_xy()
		return
	elif _stun_ring != null:
		_stun_ring.visible = false

	if _visual_root != null:
		_visual_root.rotation.z = lerpf(_visual_root.rotation.z, 0.0, minf(1.0, delta * 10.0))

	# 攻击预告阶段：停步、举起铜锤并闪亮金光，提示玩家按 LB 弹反！
	if is_telegraphing:
		_telegraph_timer -= delta
		_knock_vel_x = move_toward(_knock_vel_x, 0.0, 22.0 * delta)
		velocity.x = _knock_vel_x
		if _hammer_pivot != null:
			_hammer_pivot.rotation.z = lerpf(_hammer_pivot.rotation.z, -_facing * 1.15, minf(1.0, delta * 10.0))
		if _telegraph_timer <= 0.0:
			is_telegraphing = false
			_fire_projectile()
			_attack_timer = attack_interval
		_update_visual_tint()
		_move_xy()
		return

	# 正常巡逻与攻击冷却
	if absf(_knock_vel_x) > 0.3:
		_knock_vel_x = move_toward(_knock_vel_x, 0.0, 18.0 * delta)
		velocity.x = _knock_vel_x
	else:
		velocity.x = _facing * move_speed
		if global_position.x <= patrol_left_x:
			_facing = 1.0
		elif global_position.x >= patrol_right_x:
			_facing = -1.0

	if _visual_root != null:
		var target_yaw: float = 0.25 if _facing > 0.0 else -0.25
		_visual_root.rotation.y = lerpf(_visual_root.rotation.y, target_yaw, minf(1.0, delta * 10.0))
	if _hammer_pivot != null:
		_hammer_pivot.rotation.z = lerpf(_hammer_pivot.rotation.z, _facing * 0.25, minf(1.0, delta * 8.0))

	_attack_timer -= delta
	if _attack_timer <= 0.0 and _player_in_range():
		if _player_ref != null:
			_facing = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0
		is_telegraphing = true
		_telegraph_timer = telegraph_time

	_update_visual_tint()
	_move_xy()


func _move_xy() -> void:
	velocity.z = 0.0
	move_and_slide()
	global_position.z = 0.0


func _player_in_range() -> bool:
	if _player_ref == null or not is_instance_valid(_player_ref):
		return false
	var dx: float = absf(_player_ref.global_position.x - global_position.x)
	var dy: float = absf(_player_ref.global_position.y - global_position.y)
	return dx <= 12.5 and dy <= 5.5


func _fire_projectile() -> void:
	if _hammer_pivot != null:
		var tw := create_tween()
		tw.tween_property(_hammer_pivot, "rotation:z", _facing * 1.1, 0.08)
		tw.tween_property(_hammer_pivot, "rotation:z", _facing * 0.25, 0.22)

	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var proj := EnemyProjectile.new()
	proj.name = "EnemyProjectile"
	proj.owner_enemy = self
	proj.velocity = Vector3(_facing * 6.4, 0.0, 0.0)
	var spawn_pos: Vector3 = global_position + Vector3(_facing * 0.9, 0.3, 0.0)

	var shape_node := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.28
	shape_node.shape = sph
	proj.add_child(shape_node)

	var orb := MeshInstance3D.new()
	orb.name = "OrbMesh"
	var mesh := SphereMesh.new()
	mesh.radius = 0.28
	mesh.height = 0.56
	orb.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.42, 0.28)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.36, 0.20)
	mat.emission_energy_multiplier = 2.0
	orb.set_surface_override_material(0, mat)
	proj.add_child(orb)

	parent_node.add_child(proj)
	proj.global_position = spawn_pos


## 红围巾系住敌人（进入肉盾/待甩飞态）
func begin_grab() -> void:
	if is_defeated:
		return
	is_grabbed = true
	is_flung = false
	_fling_timer = 0.0
	_grab_wobble_time = 0.0
	is_telegraphing = false
	_attack_timer = attack_interval
	_knock_vel_x = 0.0
	velocity = Vector3.ZERO


## 松开红围巾：速度 > 3.0 视为甩飞（带眩晕与撞墙/尖刺判定）
func release_grab(launch_vel: Vector3) -> void:
	is_grabbed = false
	var clean_vel := Vector3(launch_vel.x, launch_vel.y, 0.0)
	if clean_vel.length() > 3.0:
		is_flung = true
		_fling_timer = 1.2
		velocity = clean_vel
		stun_timer = maxf(stun_timer, 1.2)
		is_telegraphing = false
		_attack_timer = attack_interval
		_knock_vel_x = clean_vel.x * 0.4
	else:
		is_flung = false
		_fling_timer = 0.0
		velocity = clean_vel
		_knock_vel_x = clean_vel.x


func _check_spike_hazard_kill() -> bool:
	var spikes := get_tree().get_nodes_in_group(&"spike_hazards")
	for node in spikes:
		var spike := node as Node3D
		if spike == null or not is_instance_valid(spike):
			continue
		if absf(global_position.x - spike.global_position.x) <= 2.3 and global_position.y < spike.global_position.y + 0.95:
			take_damage(max_hp, Vector3.UP, false, true)
			return true
	if global_position.y < -2.6 and global_position.x > -6.2 and global_position.x < -1.6:
		take_damage(max_hp, Vector3.UP, false, true)
		return true
	return false


## 被弹反震晕 2.0s（D-30）
func apply_stun(duration: float = 2.0, push_dir: Vector3 = Vector3.ZERO) -> void:
	if is_defeated:
		return
	stun_timer = maxf(stun_timer, duration)
	is_telegraphing = false
	_attack_timer = attack_interval
	_hurt_flash_timer = 0.22
	if absf(push_dir.x) > 0.05:
		_knock_vel_x = signf(push_dir.x) * 5.2


## 受击扣血（支持防止同一帧多次结算）
func take_damage(amount: int, hit_dir: Vector3, cause_stun: bool = false, ignore_cooldown: bool = false) -> bool:
	if is_defeated:
		return false
	if not ignore_cooldown and _hit_cooldown > 0.0:
		return false
	_hit_cooldown = 0.22
	hp = maxi(0, hp - amount)
	_hurt_flash_timer = 0.18
	var push_sign: float = signf(hit_dir.x) if absf(hit_dir.x) > 0.05 else -_facing
	_knock_vel_x = push_sign * 7.5
	if cause_stun:
		apply_stun(2.0, hit_dir)
	_refresh_hp_pips()
	damaged.emit(self, hp)
	if hp <= 0:
		_die()
	return true


func _die() -> void:
	is_defeated = true
	is_telegraphing = false
	is_grabbed = false
	is_flung = false
	_fling_timer = 0.0
	if _collider != null:
		_collider.set_deferred("disabled", true)
	if _visual_root != null:
		_visual_root.visible = false
	var pips_root := get_node_or_null("HpPips") as Node3D
	if pips_root != null:
		pips_root.visible = false
	_spawn_defeat_burst()
	defeated.emit(self)


## 存档钟 / R 重置时重新复活
func reset_enemy() -> void:
	is_defeated = false
	hp = max_hp
	stun_timer = 0.0
	is_telegraphing = false
	is_grabbed = false
	is_flung = false
	_fling_timer = 0.0
	_grab_wobble_time = 0.0
	_hit_cooldown = 0.0
	_hurt_flash_timer = 0.0
	_knock_vel_x = 0.0
	_attack_timer = 1.6
	global_position = _home_pos
	velocity = Vector3.ZERO
	if _collider != null:
		_collider.disabled = false
	if _visual_root != null:
		_visual_root.visible = true
		_visual_root.rotation = Vector3.ZERO
	var pips_root := get_node_or_null("HpPips") as Node3D
	if pips_root != null:
		pips_root.visible = true
	if _stun_ring != null:
		_stun_ring.visible = false
	_refresh_hp_pips()
	_update_visual_tint()


func _refresh_hp_pips() -> void:
	for i in range(_pip_meshes.size()):
		_pip_meshes[i].visible = i < hp


func _update_visual_tint() -> void:
	if _body_mat != null:
		if _hurt_flash_timer > 0.0:
			_body_mat.albedo_color = Color(1.0, 0.96, 0.85)
			_body_mat.emission_enabled = true
			_body_mat.emission = Color(1.0, 0.88, 0.45)
			_body_mat.emission_energy_multiplier = 1.6
		elif stun_timer > 0.0:
			_body_mat.albedo_color = Color(0.55, 0.50, 0.36)
			_body_mat.emission_enabled = false
		else:
			_body_mat.albedo_color = Color(0.46, 0.33, 0.22)
			_body_mat.emission_enabled = false
	if _eye_mat != null:
		if is_telegraphing:
			_eye_mat.albedo_color = Color(1.0, 0.92, 0.25)
			_eye_mat.emission = Color(1.0, 0.85, 0.18)
			_eye_mat.emission_energy_multiplier = 3.2
		elif stun_timer > 0.0:
			_eye_mat.albedo_color = Color(0.45, 0.58, 0.65)
			_eye_mat.emission = Color(0.35, 0.48, 0.55)
			_eye_mat.emission_energy_multiplier = 0.4
		else:
			_eye_mat.albedo_color = Color(1.0, 0.42, 0.22)
			_eye_mat.emission = Color(1.0, 0.34, 0.16)
			_eye_mat.emission_energy_multiplier = 1.5


func _spawn_defeat_burst() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	for i in range(10):
		var bit := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.20, 0.20, 0.20)
		bit.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.86, 0.62, 0.28)
		mat.emission_enabled = true
		mat.emission = Color(0.95, 0.70, 0.28)
		mat.emission_energy_multiplier = 1.2
		bit.set_surface_override_material(0, mat)
		parent_node.add_child(bit)
		bit.global_position = global_position + Vector3(0.0, 0.2, 0.2)
		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(0.4, 1.8), randf_range(-0.3, 0.3)).normalized() * randf_range(2.0, 4.2)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(bit, "global_position", bit.global_position + dir, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(bit, "scale", Vector3.ZERO, 0.45)
		tw.chain().tween_callback(bit.queue_free)
