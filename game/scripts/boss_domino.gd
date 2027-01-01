class_name BossDomino
extends CharacterBody3D

## 05 · 砸锤监工 Boss「应力督工压铆箱」（F11 · D-75 去皮重制版）
## 独立脚本，严禁继承 TestEnemy！
##
## 造型剪影：
## - 敦实朱漆黄铜方箱压铆督工（铆接钢箱 + 铜包角 + 前置气压压铆夹板 + 胸前「禁超压!」铭牌，击败翻为温柔笑脸「准压!」）
## - 独立飞跳黄色安全帽（每次道岔钟铃 Y 敲响时惊慌弹飞旋转落回！）
## - 4 条短粗液压打滑铁腿（B+LB 借势滑退时火星四溅！）
##
## 数值与 5 招（92 HP = 46 + 46 硬锁二阶段，开场零冗长过场直入战斗）：
## 1. RIVET_SWING       ：轻挥压铆钳（无红激光，0 耗轻 LB 弹反 → 1.35s 眩晕）
## 2. SHEAR_BOLT_VOLLEY ：连射 2/3 颗水平可吞热铆钉（can_swallow=true，D-60 反吐 4 HP 或远程崩栓；
##                        Boss 也会主动瞄准红栓射击试图落 4t 砸玩家，供玩家敲 Y 反转扣扁 Boss！）
## 3. RIVET_MORTAR      ：抛弧灼热迫击铆钉（区域封锁，迫使跳/换位）
## 4. PISTON_RAM        ：D-83 红激光蓄力活塞重冲（B+LB 借冲势滑撞井/壁 5–6 HP + 1.1s 眩晕！）
## 5. STEAM_DROP        ：重踩释放低空双侧高压蒸汽波（单跳 A 可越；P2 解锁中央 0.0m 4t+ 主井并加速！）

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal phase_changed(new_phase: int)
signal projectile_spawned(proj: EnemyProjectile)
signal mortar_target_marked(land_x: float)
signal swing_hit_check(center: Vector3, half_extents: Vector2)
signal skid_settled(boss_pos: Vector3, hit_wall: bool, damage: int)
signal steam_drop_triggered(boss_pos: Vector3, is_p2: bool)
signal defeated_signal
signal boss_feedback(message: String, accent_color: Color)
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)

enum BossState {
	DORMANT,
	PATROL,
	SWING_TELEGRAPH,
	SWING_SLAM,
	VOLLEY_TELEGRAPH,
	VOLLEY_FIRE,
	MORTAR_TELEGRAPH,
	MORTAR_FIRE,
	RAM_TELEGRAPH,
	PISTON_RAM,
	SKIDDING,
	STEAM_DROP_TELEGRAPH,
	STEAM_DROP_SLAM,
	WEIGHT_SQUASHED,
	STUNNED,
	PHASE_TRANSITION,
	DEFEATED,
}

## 抛弧迫击铆钉（继承 EnemyProjectile，不可吞以免干扰水平 D-60 瞄准）
class MortarRivet extends EnemyProjectile:
	var gravity_accel: float = 24.0

	func _init() -> void:
		can_swallow = false
		damage = 1

	func _physics_process(delta: float) -> void:
		velocity.y -= gravity_accel * delta
		super._physics_process(delta)
		var orb := get_node_or_null("OrbMesh") as MeshInstance3D
		if orb != null:
			orb.rotation.z = atan2(velocity.y, velocity.x) - PI * 0.5
		if position.y < -0.25:
			queue_free()

const MAX_HP: int = 92
const PHASE_2_THRESHOLD: int = 46
const HIT_CENTER_OFFSET_Y: float = 1.32
const ARENA_MIN_X: float = -14.2
const ARENA_MAX_X: float = 14.2

const WELL_X: Array[float] = [-6.5, 0.0, 6.5]

const MOVE_CYCLE: Array[StringName] = [
	&"RIVET_SWING",
	&"SHEAR_BOLT_VOLLEY",
	&"PISTON_RAM",
	&"RIVET_MORTAR",
	&"STEAM_DROP",
	&"SHEAR_BOLT_VOLLEY",
]

const PATROL_SPEED_P1: float = 4.8
const PATROL_SPEED_P2: float = 6.0
const SWING_TELEGRAPH_P1: float = 0.62
const SWING_TELEGRAPH_P2: float = 0.50
const SWING_PARRY_STUN: float = 1.35
const VOLLEY_TELEGRAPH_DUR: float = 0.56
const VOLLEY_SPEED_P1: float = 10.6
const VOLLEY_SPEED_P2: float = 12.2
const BOLT_SHOT_SPEED: float = 15.0
const MORTAR_TELEGRAPH_DUR: float = 0.54
const RAM_TELEGRAPH_P1: float = 0.88
const RAM_TELEGRAPH_P2: float = 0.74
const RAM_SPEED_P1: float = 22.0
const RAM_SPEED_P2: float = 25.0
const SKID_START_SPEED: float = 19.0
const SKID_MAX_DURATION: float = 0.58
const SKID_WELL_DAMAGE: int = 5
const SKID_WALL_DAMAGE: int = 6
const SKID_STUN_SEC: float = 1.1
const WEIGHT_SIDE_DAMAGE: int = 16
const WEIGHT_CENTER_DAMAGE: int = 18
const WEIGHT_STUN_SEC: float = 2.0

# 对外鸭子类型契约（供 EevoPlayer 查询）
var hp: int = MAX_HP
var max_hp: int = MAX_HP
var phase: int = 1
var is_defeated: bool = false
var permanently_defeated: bool = false
var is_telegraphing: bool = false
var is_parryable: bool = false
var is_grabbed: bool = false
var is_flung: bool = false
var stun_timer: float = 0.0
var attack_weight: StringName = &"light"

var state: BossState = BossState.PATROL
var audio_chime: AudioChime = null

# 战斗与冒烟测试遥测计数
var swing_parried_count: int = 0
var bolt_shots_fired: int = 0
var mortar_shots_fired: int = 0
var skid_hit_count: int = 0
var last_skid_damage: int = 0
var weight_hit_count: int = 0
var last_weight_damage: int = 0
var hat_pop_count: int = 0
var panic_active: bool = false

# 外部场地栓状态同步（由 proto_boss_domino.gd 喂入）
var _bolt_intact: Array[bool] = [true, true]
var _bolt_positions: Array[Vector3] = [Vector3(-9.2, 5.9, 0.0), Vector3(9.2, 5.9, 0.0)]

var _player_ref: Node3D = null
var _home_pos: Vector3 = Vector3(8.5, 0.0, 0.0)
var _facing: float = -1.0
var _state_timer: float = 0.0
var _patrol_timer: float = 0.72 # 短待机即刻开打，零冗长过场
var _move_index: int = 0
var _volley_left: int = 0
var _volley_gap_timer: float = 0.0
var _volley_bolt_idx: int = -1
var _volley_bolt_shot_done: bool = false
var _alternate_bolt_shot: bool = true
var _mortar_left: int = 0
var _mortar_gap_timer: float = 0.0
var _swing_did_strike: bool = false
var _ram_dir: float = -1.0
var _skid_dir: float = 1.0
var _skid_speed: float = 0.0
var _skid_start_x: float = 0.0
var _steam_did_drop: bool = false
var _hit_cooldown: float = 0.0
var _hurt_flash_timer: float = 0.0
var _anim_time: float = 0.0
var _phase2_triggered: bool = false

# 飞帽喜剧物理状态
var _hat_offset_y: float = 0.0
var _hat_vel_y: float = 0.0
var _hat_rot_z: float = 0.0
var _hat_spin_z: float = 0.0
var _hat_airborne: bool = false

# 几何分件引用
var _collider: CollisionShape3D = null
var _visual_root: Node3D = null
var _body_pivot: Node3D = null
var _hard_hat_pivot: Node3D = null
var _chassis_mat: StandardMaterial3D = null
var _brass_mat: StandardMaterial3D = null
var _lamp_mat: StandardMaterial3D = null
var _press_jaw_l: Node3D = null
var _press_jaw_r: Node3D = null
var _leg_nodes: Array[Node3D] = []
var _plaque_label: Label3D = null
var _stun_stars: Node3D = null
var _ram_laser: MeshInstance3D = null
var _ram_laser_mat: StandardMaterial3D = null
var _bolt_aim_line: MeshInstance3D = null
var _swing_flash_ring: MeshInstance3D = null
var _sys_font: SystemFont = null


func _ready() -> void:
	add_to_group(&"enemies")
	add_to_group(&"bosses")
	axis_lock_linear_z = true
	_home_pos = global_position
	_init_font()
	_ensure_collider()
	_build_visual_rig()
	_apply_visual_state()


func set_player_ref(player: Node3D) -> void:
	_player_ref = player


func set_bolt_context(left_intact: bool, right_intact: bool, left_pos: Vector3, right_pos: Vector3) -> void:
	_bolt_intact[0] = left_intact
	_bolt_intact[1] = right_intact
	_bolt_positions[0] = left_pos
	_bolt_positions[1] = right_pos


func _init_font() -> void:
	_sys_font = SystemFont.new()
	_sys_font.font_names = PackedStringArray([
		"PingFang SC",
		"Hiragino Sans GB",
		"Heiti SC",
		"STHeiti",
		"Noto Sans CJK SC",
		"Arial Unicode MS",
	])


func _ensure_collider() -> void:
	_collider = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if _collider == null:
		_collider = CollisionShape3D.new()
		_collider.name = "CollisionShape3D"
		var box := BoxShape3D.new()
		box.size = Vector3(2.25, 2.55, 2.15)
		_collider.shape = box
		_collider.position = Vector3(0.0, 1.28, 0.0)
		add_child(_collider)


func _build_visual_rig() -> void:
	if _visual_root != null:
		return
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	_body_pivot.position = Vector3(0.0, 1.28, 0.0)
	_visual_root.add_child(_body_pivot)

	_chassis_mat = StandardMaterial3D.new()
	_chassis_mat.albedo_color = Color(0.76, 0.22, 0.14) # 朱砂红铆接钢箱
	_chassis_mat.metallic = 0.42
	_chassis_mat.roughness = 0.44

	_brass_mat = StandardMaterial3D.new()
	_brass_mat.albedo_color = Color(0.88, 0.67, 0.24) # 工业黄铜
	_brass_mat.metallic = 0.84
	_brass_mat.roughness = 0.28

	var plate_mat := StandardMaterial3D.new()
	plate_mat.albedo_color = Color(0.95, 0.90, 0.78)
	plate_mat.roughness = 0.38

	var dark_iron := StandardMaterial3D.new()
	dark_iron.albedo_color = Color(0.16, 0.17, 0.21)
	dark_iron.metallic = 0.76
	dark_iron.roughness = 0.36

	var hat_yellow := StandardMaterial3D.new()
	hat_yellow.albedo_color = Color(0.98, 0.78, 0.14) # 亮黄工业安全帽
	hat_yellow.metallic = 0.22
	hat_yellow.roughness = 0.32

	_lamp_mat = StandardMaterial3D.new()
	_lamp_mat.albedo_color = Color(1.0, 0.90, 0.48)
	_lamp_mat.emission_enabled = true
	_lamp_mat.emission = Color(1.0, 0.78, 0.22)
	_lamp_mat.emission_energy_multiplier = 2.0

	# 1. 敦实朱红压铆箱主体 + 黄铜框架包角
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.05, 1.56, 1.48)
	body.mesh = bm
	body.set_surface_override_material(0, _chassis_mat)
	_body_pivot.add_child(body)

	var front_panel := MeshInstance3D.new()
	var fp := BoxMesh.new()
	fp.size = Vector3(1.52, 0.94, 1.56)
	front_panel.mesh = fp
	front_panel.position = Vector3(0.0, 0.04, 0.0)
	front_panel.set_surface_override_material(0, plate_mat)
	_body_pivot.add_child(front_panel)

	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var corner := MeshInstance3D.new()
			var cm := BoxMesh.new()
			cm.size = Vector3(0.28, 0.28, 1.58)
			corner.mesh = cm
			corner.position = Vector3(sx * 0.96, sy * 0.70, 0.0)
			corner.set_surface_override_material(0, _brass_mat)
			_body_pivot.add_child(corner)

	# 顶置压力排气双烟囱
	for ex in [-0.62, 0.62]:
		var pipe := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.14
		pm.bottom_radius = 0.18
		pm.height = 0.56
		pipe.mesh = pm
		pipe.position = Vector3(ex, 0.96, -0.22)
		pipe.set_surface_override_material(0, dark_iron)
		_body_pivot.add_child(pipe)

	# 胸前铭牌（击败翻为温柔笑脸「准压!」）
	_plaque_label = Label3D.new()
	_plaque_label.text = "禁超压!"
	_plaque_label.font_size = 40
	_plaque_label.pixel_size = 0.011
	_plaque_label.position = Vector3(0.0, 0.04, 0.84)
	_plaque_label.modulate = Color(0.58, 0.14, 0.10)
	_plaque_label.outline_size = 6
	_plaque_label.outline_modulate = Color(0.98, 0.94, 0.84)
	if _sys_font != null:
		_plaque_label.font = _sys_font
	_body_pivot.add_child(_plaque_label)

	# 2. 敦实督工头颅 + 双铆钉铜目 + 飞跳安全帽
	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(1.22, 0.66, 1.06)
	head.mesh = hm
	head.position = Vector3(0.0, 1.02, 0.0)
	head.set_surface_override_material(0, _brass_mat)
	_body_pivot.add_child(head)

	for ex in [-0.28, 0.28]:
		var eye := MeshInstance3D.new()
		var em := SphereMesh.new()
		em.radius = 0.13
		em.height = 0.26
		eye.mesh = em
		eye.position = Vector3(ex, 1.04, 0.54)
		eye.set_surface_override_material(0, dark_iron)
		_body_pivot.add_child(eye)

	# 独立飞跳黄色安全帽（道岔钟 Y 敲响即惊慌弹飞！）
	_hard_hat_pivot = Node3D.new()
	_hard_hat_pivot.name = "FlyingHardHat"
	_hard_hat_pivot.position = Vector3(0.0, 1.38, 0.0)
	_body_pivot.add_child(_hard_hat_pivot)

	var brim := MeshInstance3D.new()
	var brim_m := CylinderMesh.new()
	brim_m.top_radius = 0.86
	brim_m.bottom_radius = 0.94
	brim_m.height = 0.10
	brim.mesh = brim_m
	brim.scale = Vector3(1.08, 1.0, 0.90)
	brim.set_surface_override_material(0, hat_yellow)
	_hard_hat_pivot.add_child(brim)

	var dome := MeshInstance3D.new()
	var dome_m := SphereMesh.new()
	dome_m.radius = 0.60
	dome_m.height = 0.68
	dome.mesh = dome_m
	dome.position = Vector3(0.0, 0.20, 0.0)
	dome.scale = Vector3(1.05, 0.82, 0.95)
	dome.set_surface_override_material(0, hat_yellow)
	_hard_hat_pivot.add_child(dome)

	var hat_lamp := MeshInstance3D.new()
	var lm := SphereMesh.new()
	lm.radius = 0.16
	lm.height = 0.32
	hat_lamp.mesh = lm
	hat_lamp.position = Vector3(0.0, 0.26, 0.56)
	hat_lamp.set_surface_override_material(0, _lamp_mat)
	_hard_hat_pivot.add_child(hat_lamp)

	# 3. 双侧液压压铆钳臂
	_press_jaw_l = _build_rivet_clamp(Vector3(-1.24, 0.26, 0.16), -1.0, dark_iron)
	_press_jaw_r = _build_rivet_clamp(Vector3(1.24, 0.26, 0.16), 1.0, dark_iron)
	_body_pivot.add_child(_press_jaw_l)
	_body_pivot.add_child(_press_jaw_r)

	# 4. 四条短粗打滑液压腿
	_leg_nodes.clear()
	for lx in [-0.72, -0.26, 0.26, 0.72]:
		var leg_p := Node3D.new()
		leg_p.position = Vector3(lx, -0.78, 0.0)
		var leg := MeshInstance3D.new()
		var lbox := BoxMesh.new()
		lbox.size = Vector3(0.28, 0.52, 0.40)
		leg.mesh = lbox
		leg.position = Vector3(0.0, -0.26, 0.0)
		leg.set_surface_override_material(0, dark_iron)
		leg_p.add_child(leg)
		var boot := MeshInstance3D.new()
		var btm := BoxMesh.new()
		btm.size = Vector3(0.36, 0.14, 0.48)
		boot.mesh = btm
		boot.position = Vector3(0.0, -0.45, 0.0)
		boot.set_surface_override_material(0, _brass_mat)
		leg_p.add_child(boot)
		_body_pivot.add_child(leg_p)
		_leg_nodes.append(leg_p)

	# 5. D-83 活塞重冲水平红激光瞄准线
	_ram_laser_mat = StandardMaterial3D.new()
	_ram_laser_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ram_laser_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ram_laser_mat.albedo_color = Color(1.0, 0.12, 0.10, 0.92)
	_ram_laser = MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(14.0, 0.12, 0.12)
	_ram_laser.mesh = rm
	_ram_laser.position = Vector3(0.0, 1.32, 0.62)
	_ram_laser.set_surface_override_material(0, _ram_laser_mat)
	_ram_laser.visible = false
	_visual_root.add_child(_ram_laser)

	# 6. Boss 瞄准红栓射击时的琥珀细瞄线（提示玩家可按 Y 抢反扣扁它！）
	var bolt_mat := StandardMaterial3D.new()
	bolt_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bolt_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bolt_mat.albedo_color = Color(1.0, 0.72, 0.18, 0.85)
	_bolt_aim_line = MeshInstance3D.new()
	var blm := BoxMesh.new()
	blm.size = Vector3(1.0, 0.08, 0.08)
	_bolt_aim_line.mesh = blm
	_bolt_aim_line.top_level = true
	_bolt_aim_line.set_surface_override_material(0, bolt_mat)
	_bolt_aim_line.visible = false
	_visual_root.add_child(_bolt_aim_line)

	# 7. 轻攻白金闪环（区分于 D-83 红激光！）
	_swing_flash_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.15
	tm.outer_radius = 1.30
	tm.rings = 24
	tm.ring_segments = 8
	_swing_flash_ring.mesh = tm
	_swing_flash_ring.rotation.x = PI * 0.5
	_swing_flash_ring.position = Vector3(0.0, 1.30, 0.65)
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(1.0, 0.94, 0.55, 0.85)
	_swing_flash_ring.set_surface_override_material(0, ring_mat)
	_swing_flash_ring.visible = false
	_visual_root.add_child(_swing_flash_ring)

	# 8. 压扁眩晕旋转金星
	_stun_stars = Node3D.new()
	_stun_stars.position = Vector3(0.0, 2.35, 0.0)
	_stun_stars.visible = false
	var star_mat := StandardMaterial3D.new()
	star_mat.albedo_color = Color(1.0, 0.92, 0.28)
	star_mat.emission_enabled = true
	star_mat.emission = Color(1.0, 0.84, 0.20)
	star_mat.emission_energy_multiplier = 3.0
	for i in range(4):
		var star := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.24, 0.24, 0.24)
		star.mesh = sm
		var ang: float = float(i) * PI * 0.5
		star.position = Vector3(cos(ang) * 0.95, 0.0, sin(ang) * 0.55)
		star.rotation = Vector3(0.7, 0.7, 0.0)
		star.set_surface_override_material(0, star_mat)
		_stun_stars.add_child(star)
	_body_pivot.add_child(_stun_stars)


func _build_rivet_clamp(pos: Vector3, side: float, iron_mat: StandardMaterial3D) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	var arm := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(0.28, 1.24, 0.28)
	arm.mesh = am
	arm.position = Vector3(side * 0.14, 0.30, 0.0)
	arm.set_surface_override_material(0, _brass_mat)
	pivot.add_child(arm)

	var head := MeshInstance3D.new()
	var hd := BoxMesh.new()
	hd.size = Vector3(0.78, 0.42, 0.48)
	head.mesh = hd
	head.position = Vector3(side * 0.18, 0.95, 0.0)
	head.set_surface_override_material(0, iron_mat)
	pivot.add_child(head)

	var tip := MeshInstance3D.new()
	var tp := BoxMesh.new()
	tp.size = Vector3(0.24, 0.36, 0.44)
	tip.mesh = tp
	tip.position = Vector3(side * 0.46, 0.72, 0.0)
	tip.set_surface_override_material(0, _chassis_mat)
	pivot.add_child(tip)
	return pivot


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
	_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - delta)

	_tick_hard_hat(delta)

	if is_defeated:
		_update_visuals(delta)
		return

	match state:
		BossState.DORMANT:
			velocity = Vector3.ZERO
		BossState.PATROL:
			_tick_patrol(delta)
		BossState.SWING_TELEGRAPH:
			_tick_swing_telegraph(delta)
		BossState.SWING_SLAM:
			_tick_swing_slam(delta)
		BossState.VOLLEY_TELEGRAPH:
			_tick_volley_telegraph(delta)
		BossState.VOLLEY_FIRE:
			_tick_volley_fire(delta)
		BossState.MORTAR_TELEGRAPH:
			_tick_mortar_telegraph(delta)
		BossState.MORTAR_FIRE:
			_tick_mortar_fire(delta)
		BossState.RAM_TELEGRAPH:
			_tick_ram_telegraph(delta)
		BossState.PISTON_RAM:
			_tick_piston_ram(delta)
		BossState.SKIDDING:
			_tick_skidding(delta)
		BossState.STEAM_DROP_TELEGRAPH:
			_tick_steam_drop_telegraph(delta)
		BossState.STEAM_DROP_SLAM:
			_tick_steam_drop_slam(delta)
		BossState.WEIGHT_SQUASHED:
			_tick_stunned(delta, true)
		BossState.STUNNED:
			_tick_stunned(delta, false)
		BossState.PHASE_TRANSITION:
			_tick_phase_transition(delta)

	global_position.z = 0.0
	global_position.x = clampf(global_position.x, ARENA_MIN_X, ARENA_MAX_X)
	global_position.y = maxf(0.0, global_position.y)
	_update_visuals(delta)


## 道岔钟铃 Y 敲响：安全帽惊慌弹飞旋转落回！
func on_bell_chimed() -> void:
	if is_defeated:
		return
	hat_pop_count += 1
	_hat_airborne = true
	_hat_offset_y = maxf(_hat_offset_y, 0.12)
	_hat_vel_y = 8.4 if panic_active else 6.8
	_hat_spin_z = (9.5 if (_facing >= 0.0) else -9.5)


func _tick_hard_hat(delta: float) -> void:
	if not _hat_airborne:
		_hat_offset_y = move_toward(_hat_offset_y, 0.0, delta * 3.0)
		_hat_rot_z = move_toward(_hat_rot_z, 0.0, delta * 4.0)
		return
	_hat_vel_y -= 24.0 * delta
	_hat_offset_y += _hat_vel_y * delta
	_hat_rot_z += _hat_spin_z * delta
	if _hat_offset_y <= 0.0 and _hat_vel_y < 0.0:
		_hat_offset_y = 0.0
		_hat_vel_y = 0.0
		_hat_spin_z = 0.0
		_hat_airborne = false
		_hat_rot_z = clampf(sin(_anim_time * 17.0) * 0.24, -0.26, 0.26)


func _tick_patrol(delta: float) -> void:
	is_telegraphing = false
	is_parryable = false
	is_flung = false
	attack_weight = &"light"

	var target_x: float = _player_ref.global_position.x if (_player_ref != null and is_instance_valid(_player_ref)) else 0.0
	var dx: float = target_x - global_position.x
	if absf(dx) > 0.35:
		_facing = 1.0 if dx > 0.0 else -1.0

	var move_speed: float = PATROL_SPEED_P2 if phase == 2 else PATROL_SPEED_P1
	if panic_active:
		move_speed *= 1.25
		global_position.x += sin(_anim_time * 8.0) * move_speed * 0.35 * delta
	elif absf(dx) > 4.0:
		global_position.x += _facing * move_speed * delta
	else:
		global_position.x += -_facing * move_speed * 0.22 * delta

	_patrol_timer -= delta
	if _patrol_timer <= 0.0 and not panic_active:
		_pick_next_move()


func _pick_next_move() -> void:
	var mv: StringName = MOVE_CYCLE[_move_index % MOVE_CYCLE.size()]
	_move_index += 1
	match mv:
		&"RIVET_SWING":
			start_rivet_swing()
		&"SHEAR_BOLT_VOLLEY":
			start_shear_bolt_volley(-1)
		&"RIVET_MORTAR":
			start_rivet_mortar()
		&"PISTON_RAM":
			start_piston_ram()
		&"STEAM_DROP":
			start_steam_drop()
		_:
			start_rivet_swing()


## 招式 1：压铆钳轻挥（无红激光，轻 LB 弹反 → 1.35s 眩晕）
func start_rivet_swing() -> void:
	state = BossState.SWING_TELEGRAPH
	_state_timer = SWING_TELEGRAPH_P2 if phase == 2 else SWING_TELEGRAPH_P1
	_swing_did_strike = false
	is_telegraphing = true
	is_parryable = true
	attack_weight = &"light"
	_face_player()
	boss_feedback.emit("督工举起压铆钳（无激光）：轻按 LB 弹反眩晕 1.35s！", Color(1.0, 0.90, 0.38))


func _tick_swing_telegraph(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		state = BossState.SWING_SLAM
		_state_timer = 0.28
		is_telegraphing = false
		is_parryable = false
		if not _swing_did_strike:
			_swing_did_strike = true
			var hit_c: Vector3 = global_position + Vector3(_facing * 1.65, 1.25, 0.0)
			swing_hit_check.emit(hit_c, Vector2(1.55, 1.35))
			camera_shake_requested.emit(0.22, 0.14)
			if audio_chime != null:
				audio_chime.play_iron_clang()


func _tick_swing_slam(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_patrol(1.15 if phase == 1 else 0.90)


## 招式 2：水平可吞热铆钉齐射（Boss 可主动瞄准红栓落下 4t 砸玩家！）
func start_shear_bolt_volley(force_bolt_idx: int = -1) -> void:
	state = BossState.VOLLEY_TELEGRAPH
	_state_timer = VOLLEY_TELEGRAPH_DUR
	_volley_left = 3 if phase == 2 else 2
	_volley_gap_timer = 0.0
	_volley_bolt_shot_done = false
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	_face_player()

	_volley_bolt_idx = -1
	if force_bolt_idx >= 0 and force_bolt_idx < 2 and _bolt_intact[force_bolt_idx]:
		_volley_bolt_idx = force_bolt_idx
	elif _alternate_bolt_shot and (_bolt_intact[0] or _bolt_intact[1]):
		# 优先射向离玩家更近的那枚完好红栓，逼出「敲 Y 反转砸 Boss！」高光时刻
		var px: float = _player_ref.global_position.x if (_player_ref != null and is_instance_valid(_player_ref)) else 0.0
		if _bolt_intact[0] and _bolt_intact[1]:
			_volley_bolt_idx = 0 if absf(px - _bolt_positions[0].x) <= absf(px - _bolt_positions[1].x) else 1
		else:
			_volley_bolt_idx = 0 if _bolt_intact[0] else 1
		_alternate_bolt_shot = false
	else:
		_alternate_bolt_shot = true

	if _volley_bolt_idx >= 0:
		boss_feedback.emit("督工瞄准红栓射热铆钉！落梁后快敲 Y 反转扣扁它！", Color(1.0, 0.72, 0.22))
	else:
		boss_feedback.emit("热铆钉齐射！LB 吞弹反轰 4 HP 或远程崩红栓！", Color(0.56, 0.94, 0.98))


func _tick_volley_telegraph(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		state = BossState.VOLLEY_FIRE
		_volley_gap_timer = 0.0


func _tick_volley_fire(delta: float) -> void:
	_volley_gap_timer -= delta
	if _volley_gap_timer <= 0.0 and _volley_left > 0:
		_volley_left -= 1
		_volley_gap_timer = 0.30
		if _volley_bolt_idx >= 0 and not _volley_bolt_shot_done and _bolt_intact[_volley_bolt_idx]:
			_volley_bolt_shot_done = true
			_spawn_hot_rivet(true, _volley_bolt_idx)
		else:
			_spawn_hot_rivet(false, -1)
	if _volley_left <= 0 and _volley_gap_timer <= -0.16:
		_volley_bolt_idx = -1
		_enter_patrol(1.25 if phase == 1 else 0.98)


func _spawn_hot_rivet(aim_at_bolt: bool, bolt_idx: int) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var origin: Vector3 = global_position + Vector3(_facing * 1.15, 1.38, 0.0)
	var target_pos: Vector3
	if aim_at_bolt and bolt_idx >= 0:
		target_pos = _bolt_positions[bolt_idx]
	elif _player_ref != null and is_instance_valid(_player_ref):
		# 水平热铆钉平射玩家当前高度，方便吞弹 D-60
		target_pos = Vector3(_player_ref.global_position.x, clampf(_player_ref.global_position.y + 0.12, 0.75, 6.2), 0.0)
	else:
		target_pos = origin + Vector3(_facing * 6.0, 0.0, 0.0)

	var dir: Vector3 = target_pos - origin
	dir.z = 0.0
	if dir.length_squared() < 0.04:
		dir = Vector3(_facing, 0.0, 0.0)
	dir = dir.normalized()

	var proj := EnemyProjectile.new()
	proj.name = "HotRivetProjectile"
	proj.owner_enemy = self
	proj.can_swallow = true
	proj.damage = 4
	proj.set_meta("fired_by_boss", true)
	if aim_at_bolt and bolt_idx >= 0:
		proj.set_meta("targets_bolt_idx", bolt_idx)

	var shape_node := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.30
	shape_node.shape = sph
	proj.add_child(shape_node)

	var orb := MeshInstance3D.new()
	orb.name = "OrbMesh"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.08
	cyl.bottom_radius = 0.24
	cyl.height = 0.74
	orb.mesh = cyl
	orb.rotation = Vector3(0.0, 0.0, atan2(dir.y, dir.x) - PI * 0.5)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.56, 0.18) if aim_at_bolt else Color(1.0, 0.76, 0.28)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.42, 0.10) if aim_at_bolt else Color(1.0, 0.62, 0.16)
	mat.emission_energy_multiplier = 2.6 if aim_at_bolt else 2.1
	orb.set_surface_override_material(0, mat)
	proj.add_child(orb)

	parent_node.add_child(proj)
	proj.global_position = origin
	var spd: float = BOLT_SHOT_SPEED if aim_at_bolt else (VOLLEY_SPEED_P2 if phase == 2 else VOLLEY_SPEED_P1)
	proj.velocity = dir * spd
	if aim_at_bolt:
		bolt_shots_fired += 1
	if audio_chime != null:
		audio_chime.play_whip_slash()
	projectile_spawned.emit(proj)


## 招式 3：抛弧灼热迫击铆钉（区域封锁）
func start_rivet_mortar() -> void:
	state = BossState.MORTAR_TELEGRAPH
	_state_timer = MORTAR_TELEGRAPH_DUR
	_mortar_left = 3 if phase == 2 else 2
	_mortar_gap_timer = 0.0
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	_face_player()
	boss_feedback.emit("迫击热铆钉抛射！注意地面落点！", Color(1.0, 0.62, 0.22))


func _tick_mortar_telegraph(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		state = BossState.MORTAR_FIRE
		_mortar_gap_timer = 0.0


func _tick_mortar_fire(delta: float) -> void:
	_mortar_gap_timer -= delta
	if _mortar_gap_timer <= 0.0 and _mortar_left > 0:
		var spread: float = float(_mortar_left - 2) * 3.0
		_mortar_left -= 1
		_mortar_gap_timer = 0.26
		_spawn_mortar_rivet(spread)
	if _mortar_left <= 0 and _mortar_gap_timer <= -0.18:
		_enter_patrol(1.25 if phase == 1 else 0.96)


func _spawn_mortar_rivet(offset_x: float) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var origin: Vector3 = global_position + Vector3(0.0, 2.3, 0.0)
	var px: float = _player_ref.global_position.x if (_player_ref != null and is_instance_valid(_player_ref)) else 0.0
	var target_x: float = clampf(px + offset_x, ARENA_MIN_X + 0.8, ARENA_MAX_X - 0.8)
	var flight_t: float = 0.95
	var vx: float = (target_x - origin.x) / flight_t
	var g: float = 24.0
	var vy: float = (0.0 - origin.y + 0.5 * g * flight_t * flight_t) / flight_t

	var proj := MortarRivet.new()
	proj.name = "MortarRivetProjectile"
	proj.owner_enemy = self
	proj.gravity_accel = g
	proj.can_swallow = false
	proj.damage = 1

	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.30
	col.shape = sph
	proj.add_child(col)

	var orb := MeshInstance3D.new()
	orb.name = "OrbMesh"
	var cm := CylinderMesh.new()
	cm.top_radius = 0.10
	cm.bottom_radius = 0.26
	cm.height = 0.65
	orb.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.34, 0.16)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.26, 0.08)
	mat.emission_energy_multiplier = 2.4
	orb.set_surface_override_material(0, mat)
	proj.add_child(orb)

	parent_node.add_child(proj)
	proj.global_position = origin
	proj.velocity = Vector3(vx, vy, 0.0)
	mortar_shots_fired += 1
	mortar_target_marked.emit(target_x)
	if audio_chime != null:
		audio_chime.play_cannon_fire()
	projectile_spawned.emit(proj)


## 招式 4：D-83 红激光蓄力活塞重冲（B+LB 借势滑退入井/壁 5–6 HP + 1.1s 眩晕！）
func start_piston_ram() -> void:
	state = BossState.RAM_TELEGRAPH
	_state_timer = RAM_TELEGRAPH_P2 if phase == 2 else RAM_TELEGRAPH_P1
	is_telegraphing = true
	is_parryable = true
	attack_weight = &"heavy"
	_face_player()
	_ram_dir = _facing
	boss_feedback.emit("红激光活塞重冲！[B+LB] 借势滑撞井/壁 5–6 HP！", Color(1.0, 0.28, 0.22))
	if audio_chime != null:
		audio_chime.play_beetle_bell_ring()


func _tick_ram_telegraph(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		state = BossState.PISTON_RAM
		_state_timer = 0.78
		is_telegraphing = false
		is_parryable = true
		attack_weight = &"heavy"


func _tick_piston_ram(delta: float) -> void:
	var spd: float = RAM_SPEED_P2 if phase == 2 else RAM_SPEED_P1
	global_position.x += _ram_dir * spd * delta
	_state_timer -= delta
	if absf(global_position.x) >= ARENA_MAX_X - 0.1 or _state_timer <= 0.0:
		is_parryable = false
		attack_weight = &"light"
		_enter_patrol(1.22 if phase == 1 else 0.94)


func _tick_skidding(delta: float) -> void:
	_state_timer -= delta
	_skid_speed = move_toward(_skid_speed, 6.0, 22.0 * delta)
	global_position.x += _skid_dir * _skid_speed * delta

	var traveled: float = absf(global_position.x - _skid_start_x)
	# 撞上井壁 → 6 HP + 1.1s 眩晕
	if absf(global_position.x) >= ARENA_MAX_X - 0.12:
		_finish_skid(true)
		return
	# 滑进解锁中的配重井中心（至少滑行 1.6m）或滑停 → 5 HP + 1.1s 眩晕
	if traveled >= 1.6:
		for wi in range(WELL_X.size()):
			if wi == 1 and phase < 2:
				continue
			if absf(global_position.x - WELL_X[wi]) <= 0.75:
				_finish_skid(false)
				return
	if _state_timer <= 0.0:
		_finish_skid(false)


func _finish_skid(hit_wall: bool) -> void:
	var dmg: int = SKID_WALL_DAMAGE if hit_wall else SKID_WELL_DAMAGE
	skid_hit_count += 1
	last_skid_damage = dmg
	is_flung = false
	var dealt: bool = take_damage(dmg, Vector3(_skid_dir, 0.0, 0.0), false, true, &"piston_skid_wall" if hit_wall else &"piston_skid_well")
	if dealt and not is_defeated and state != BossState.PHASE_TRANSITION:
		apply_stun(SKID_STUN_SEC, Vector3.ZERO)
	elif not is_defeated and state == BossState.PHASE_TRANSITION:
		stun_timer = SKID_STUN_SEC
	camera_shake_requested.emit(0.42 if hit_wall else 0.30, 0.24)
	if audio_chime != null:
		audio_chime.play_iron_clang()
	skid_settled.emit(global_position, hit_wall, dmg)
	var label: String = "借势滑撞井壁！-%d HP + 1.1s 硬直！" % dmg if hit_wall else "借势滑入配重井！-%d HP + 1.1s 硬直！" % dmg
	boss_feedback.emit(label, Color(1.0, 0.86, 0.28))


## 招式 5：重踩蒸汽低波（单跳 A 轻松越过，P2 解锁中央 4t+ 主井压力）
func start_steam_drop() -> void:
	state = BossState.STEAM_DROP_TELEGRAPH
	_state_timer = 0.56 if phase == 1 else 0.46
	_steam_did_drop = false
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	boss_feedback.emit("压铆重踩！跳越贴地蒸汽波！", Color(0.84, 0.94, 1.0))


func _tick_steam_drop_telegraph(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		state = BossState.STEAM_DROP_SLAM
		_state_timer = 0.34
		if not _steam_did_drop:
			_steam_did_drop = true
			_spawn_steam_waves()
			steam_drop_triggered.emit(global_position, phase >= 2)
			camera_shake_requested.emit(0.32, 0.20)
			if audio_chime != null:
				audio_chime.play_beetle_ear_slam()


func _tick_steam_drop_slam(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_patrol(1.18 if phase == 1 else 0.92)


func _spawn_steam_waves() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var spd: float = 11.2 if phase == 2 else 8.8
	for dir_x in [-1.0, 1.0]:
		var w := BossGroundWave.new()
		w.name = "SteamWave_%s" % ("L" if dir_x < 0.0 else "R")
		w.position = Vector3(global_position.x + dir_x * 1.1, 0.0, 0.0)
		parent_node.add_child(w)
		w.setup_wave(dir_x, spd, self, ARENA_MIN_X - 1.4, ARENA_MAX_X + 1.4)
		projectile_spawned.emit(w)


func _tick_stunned(delta: float, is_squashed: bool) -> void:
	is_telegraphing = false
	is_parryable = false
	is_flung = false
	attack_weight = &"light"
	if stun_timer <= 0.0:
		if is_squashed:
			boss_feedback.emit("督工扶正安全帽重新爬起！", Color(0.98, 0.84, 0.44))
		_enter_patrol(1.02 if phase == 1 else 0.82)
	else:
		_state_timer = maxf(0.0, _state_timer - delta)


func _tick_phase_transition(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		if stun_timer > 0.0:
			state = BossState.STUNNED
			is_telegraphing = false
			is_parryable = false
			is_flung = false
		else:
			_enter_patrol(0.85)


func _enter_patrol(wait_sec: float) -> void:
	state = BossState.PATROL
	_patrol_timer = wait_sec
	is_telegraphing = false
	is_parryable = false
	is_flung = false
	attack_weight = &"light"


func _face_player() -> void:
	if _player_ref != null and is_instance_valid(_player_ref):
		var dx: float = _player_ref.global_position.x - global_position.x
		if absf(dx) > 0.15:
			_facing = 1.0 if dx > 0.0 else -1.0


# ── EevoPlayer 鸭子类型契约接口 ──

func get_attack_weight() -> StringName:
	return attack_weight


func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, HIT_CENTER_OFFSET_Y, 0.0)


func get_hit_half_extents() -> Vector2:
	return Vector2(1.18, 1.32)


func allows_safe_bounce() -> bool:
	return true


func get_heavy_impact_response() -> Dictionary:
	return {"preserve_vx": false, "bounce_vy": 9.8, "grant_overcharge": true}


func apply_stun(duration: float, _push_dir: Vector3 = Vector3.ZERO) -> void:
	if is_defeated or permanently_defeated:
		return
	stun_timer = maxf(stun_timer, duration)
	if state != BossState.WEIGHT_SQUASHED:
		state = BossState.STUNNED
	is_telegraphing = false
	is_parryable = false
	is_flung = false


## 轻 LB 弹反压铆钳挥击（0 耗蓝震晕 1.35s！）
func on_parried(player_pos: Vector3, parry_tier: StringName = &"light") -> void:
	if is_defeated or permanently_defeated:
		return
	if parry_tier == &"heavy" and attack_weight == &"heavy":
		on_heavy_parried(player_pos, Vector3.RIGHT if global_position.x >= player_pos.x else Vector3.LEFT)
		return
	if state == BossState.SWING_TELEGRAPH or state == BossState.SWING_SLAM:
		swing_parried_count += 1
		boss_feedback.emit("弹反压铆钳成功！督工眩晕 %.2fs！快 X/J 或 B 压！" % SWING_PARRY_STUN, Color(0.46, 0.98, 0.88))
	apply_stun(SWING_PARRY_STUN, Vector3.ZERO)
	camera_shake_requested.emit(0.24, 0.14)


## B+LB 借活塞重冲惯性滑撞入井/壁（5–6 HP + 1.1s 眩晕！）
func on_heavy_parried(player_pos: Vector3, _aim_dir: Vector3 = Vector3.UP) -> void:
	if is_defeated or permanently_defeated:
		return
	state = BossState.SKIDDING
	_state_timer = SKID_MAX_DURATION
	is_telegraphing = false
	is_parryable = false
	is_flung = true
	attack_weight = &"light"
	var dx: float = global_position.x - player_pos.x
	if absf(dx) > 0.1:
		_skid_dir = signf(dx)
	else:
		_skid_dir = -_ram_dir
	_skid_start_x = global_position.x
	_skid_speed = SKID_START_SPEED
	on_bell_chimed()
	boss_feedback.emit("B+LB 借势滑退！直滑入配重井/井壁！", Color(1.0, 0.86, 0.24))


## 4t / 4t+ 配重块正面砸扁 Boss（边井 16 HP / P2 中井 18 HP + 2.0s 金星压扁晕！）
func apply_weight_slam(is_center_p2: bool) -> bool:
	if is_defeated or permanently_defeated:
		return false
	var dmg: int = WEIGHT_CENTER_DAMAGE if is_center_p2 else WEIGHT_SIDE_DAMAGE
	weight_hit_count += 1
	last_weight_damage = dmg
	state = BossState.WEIGHT_SQUASHED
	stun_timer = WEIGHT_STUN_SEC
	_state_timer = WEIGHT_STUN_SEC
	is_telegraphing = false
	is_parryable = false
	is_flung = false
	attack_weight = &"light"
	_hat_airborne = true
	_hat_vel_y = 9.8
	_hat_spin_z = 12.0
	var dealt: bool = take_damage(dmg, Vector3.DOWN, false, true, &"counterweight_slam")
	if not is_defeated and state == BossState.PHASE_TRANSITION:
		# 转阶段期间仍保留醒目压扁读数与 2.0s 眩晕时长
		stun_timer = WEIGHT_STUN_SEC
	hitstop_requested.emit(0.095)
	camera_shake_requested.emit(0.58, 0.34)
	boss_feedback.emit("DUANG——！4t%s 配重扣扁 -%d HP！眩晕 %.1fs 快抽！" % [("+" if is_center_p2 else ""), dmg, WEIGHT_STUN_SEC], Color(1.0, 0.88, 0.24))
	return dealt


## 5 参数标准受伤函数（兼容 EevoPlayer 与 EnemyProjectile）
func take_damage(amount: int, _hit_dir: Vector3, cause_stun: bool = false, ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
	if amount <= 0 or is_defeated or permanently_defeated or state == BossState.PHASE_TRANSITION:
		return false
	if not ignore_cooldown and _hit_cooldown > 0.0:
		return false

	var is_stunned_now: bool = (state == BossState.STUNNED or state == BossState.WEIGHT_SQUASHED or stun_timer > 0.0)
	var final_dmg: int = amount
	if hit_source == &"whip":
		final_dmg = 2
	elif hit_source == &"swallow_shot":
		final_dmg = 4
	elif hit_source in [&"iron_ball", &"iron_jet", &"orange_bounce", &"orange_parry_boost"]:
		final_dmg = 3 if is_stunned_now else 2
	elif hit_source == &"stomp" and is_stunned_now:
		final_dmg = 3

	var prev_hp: int = hp
	hp = maxi(0, hp - final_dmg)
	_hit_cooldown = 0.14
	_hurt_flash_timer = 0.16

	# 46 HP 硬锁转二阶段：确保 P2 中央 4t+ 主井解锁绝不被跳过！
	if phase == 1 and prev_hp > PHASE_2_THRESHOLD and hp <= PHASE_2_THRESHOLD and hp > 0 and not _phase2_triggered:
		hp = PHASE_2_THRESHOLD
		_enter_phase_2()

	if cause_stun and state != BossState.WEIGHT_SQUASHED and hp > 0 and state != BossState.PHASE_TRANSITION:
		apply_stun(0.75, Vector3.ZERO)
	elif hit_source == &"swallow_shot" and state != BossState.WEIGHT_SQUASHED and hp > 0 and state != BossState.PHASE_TRANSITION:
		apply_stun(0.70, Vector3.ZERO)

	hp_changed.emit(hp, max_hp, phase)
	if hp <= 0:
		_enter_defeated()
	return true


func _enter_phase_2() -> void:
	_phase2_triggered = true
	phase = 2
	state = BossState.PHASE_TRANSITION
	_state_timer = 0.68
	is_telegraphing = false
	is_parryable = false
	phase_changed.emit(2)
	camera_shake_requested.emit(0.45, 0.28)
	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()
	boss_feedback.emit("P2 · 中央 4t+ 主井解锁！冲锋/热铆钉提速！", Color(1.0, 0.42, 0.22))


func _enter_defeated() -> void:
	if is_defeated:
		return
	is_defeated = true
	permanently_defeated = true
	state = BossState.DEFEATED
	is_telegraphing = false
	is_parryable = false
	is_flung = false
	stun_timer = 0.0
	_volley_bolt_idx = -1
	if _ram_laser != null:
		_ram_laser.visible = false
	if _bolt_aim_line != null:
		_bolt_aim_line.visible = false
	if _swing_flash_ring != null:
		_swing_flash_ring.visible = false
	if _plaque_label != null:
		_plaque_label.text = "准压! ^_^"
		_plaque_label.modulate = Color(0.14, 0.68, 0.42)
	if _collider != null:
		_collider.set_deferred("disabled", true)
	hp_changed.emit(0, max_hp, phase)
	defeated_signal.emit()
	if audio_chime != null:
		audio_chime.play_beetle_pass_sigh()
		audio_chime.play_jackpot_chime()
	boss_feedback.emit("应力督工压铆箱温柔谢幕：「今天准许压铆收工啦！」", Color(0.56, 0.98, 0.74))


func force_retry_reset() -> void:
	hp = MAX_HP
	max_hp = MAX_HP
	phase = 1
	is_defeated = false
	permanently_defeated = false
	is_telegraphing = false
	is_parryable = false
	is_grabbed = false
	is_flung = false
	stun_timer = 0.0
	attack_weight = &"light"
	_phase2_triggered = false
	_move_index = 0
	_volley_bolt_idx = -1
	_alternate_bolt_shot = true
	_hit_cooldown = 0.0
	_hurt_flash_timer = 0.0
	swing_parried_count = 0
	bolt_shots_fired = 0
	mortar_shots_fired = 0
	skid_hit_count = 0
	last_skid_damage = 0
	weight_hit_count = 0
	last_weight_damage = 0
	hat_pop_count = 0
	panic_active = false
	_hat_offset_y = 0.0
	_hat_vel_y = 0.0
	_hat_rot_z = 0.0
	_hat_spin_z = 0.0
	_hat_airborne = false
	global_position = _home_pos
	_facing = -1.0
	if _plaque_label != null:
		_plaque_label.text = "禁超压!"
		_plaque_label.modulate = Color(0.58, 0.14, 0.10)
	if _collider != null:
		_collider.set_deferred("disabled", false)
	if _ram_laser != null:
		_ram_laser.visible = false
	if _bolt_aim_line != null:
		_bolt_aim_line.visible = false
	if _swing_flash_ring != null:
		_swing_flash_ring.visible = false
	_enter_patrol(0.72)
	hp_changed.emit(hp, max_hp, phase)
	_apply_visual_state()


func reset_on_escape() -> void:
	if permanently_defeated:
		return
	force_retry_reset()


func get_state_label() -> String:
	match state:
		BossState.DORMANT:
			return "待机督工"
		BossState.PATROL:
			return "慌张扶帽" if panic_active else "巡逻盯栓"
		BossState.SWING_TELEGRAPH:
			return "压铆钳蓄力（轻 LB 晕 1.35s）"
		BossState.SWING_SLAM:
			return "压铆钳横挥！"
		BossState.VOLLEY_TELEGRAPH, BossState.VOLLEY_FIRE:
			return "瞄准红栓！（Y 反转扣扁）" if _volley_bolt_idx >= 0 else "连射热铆钉（LB 吞弹）"
		BossState.MORTAR_TELEGRAPH, BossState.MORTAR_FIRE:
			return "抛弧迫击铆钉！"
		BossState.RAM_TELEGRAPH:
			return "红激光蓄力（B+LB 滑撞 5–6）"
		BossState.PISTON_RAM:
			return "活塞高速重冲！"
		BossState.SKIDDING:
			return "打滑入井中！"
		BossState.STEAM_DROP_TELEGRAPH, BossState.STEAM_DROP_SLAM:
			return "重踩蒸汽低波！"
		BossState.WEIGHT_SQUASHED:
			return "4t 压扁眩晕！（X/J 2 · B 3）"
		BossState.STUNNED:
			return "眩晕中！（X/J 2 · B 3）"
		BossState.PHASE_TRANSITION:
			return "二阶段：中井 4t+ 解锁！"
		BossState.DEFEATED:
			return "已谢幕：准压! ^_^"
	return "巡逻"


func _apply_visual_state() -> void:
	if _body_pivot == null:
		return
	_body_pivot.scale = Vector3.ONE
	_body_pivot.rotation = Vector3.ZERO
	_body_pivot.position = Vector3(0.0, 1.28, 0.0)


func _update_visuals(delta: float) -> void:
	if _body_pivot == null:
		return
	var target_yaw: float = 0.24 if _facing >= 0.0 else -0.24
	_body_pivot.rotation.y = lerpf(_body_pivot.rotation.y, target_yaw, minf(1.0, delta * 10.0))

	if _chassis_mat != null:
		if _hurt_flash_timer > 0.0:
			_chassis_mat.albedo_color = Color(1.0, 0.96, 0.88)
		elif phase == 2:
			_chassis_mat.albedo_color = Color(0.88, 0.18, 0.12)
		else:
			_chassis_mat.albedo_color = Color(0.76, 0.22, 0.14)

	if _lamp_mat != null:
		if state == BossState.RAM_TELEGRAPH or state == BossState.PISTON_RAM:
			_lamp_mat.albedo_color = Color(1.0, 0.22, 0.14)
			_lamp_mat.emission = Color(1.0, 0.16, 0.08)
			_lamp_mat.emission_energy_multiplier = 4.4 + 1.4 * sin(_anim_time * 30.0)
		elif state == BossState.SWING_TELEGRAPH:
			_lamp_mat.albedo_color = Color(1.0, 0.96, 0.36)
			_lamp_mat.emission = Color(1.0, 0.88, 0.20)
			_lamp_mat.emission_energy_multiplier = 3.8
		elif is_defeated:
			_lamp_mat.albedo_color = Color(0.42, 0.96, 0.62)
			_lamp_mat.emission = Color(0.32, 0.90, 0.56)
			_lamp_mat.emission_energy_multiplier = 1.6
		else:
			_lamp_mat.albedo_color = Color(1.0, 0.90, 0.48)
			_lamp_mat.emission = Color(1.0, 0.78, 0.22)
			_lamp_mat.emission_energy_multiplier = 1.9

	# D-83 活塞重冲红激光显示
	if _ram_laser != null:
		var show_laser: bool = (state == BossState.RAM_TELEGRAPH or state == BossState.PISTON_RAM)
		_ram_laser.visible = show_laser
		if show_laser:
			_ram_laser.position = Vector3(_ram_dir * 7.5, 1.32, 0.62)
			_ram_laser_mat.albedo_color = Color(1.0, 0.12, 0.10, 0.78 + 0.20 * sin(_anim_time * 36.0))

	# 轻攻白金闪环显示
	if _swing_flash_ring != null:
		var show_ring: bool = (state == BossState.SWING_TELEGRAPH)
		_swing_flash_ring.visible = show_ring
		if show_ring:
			var sc: float = 0.92 + 0.14 * sin(_anim_time * 22.0)
			_swing_flash_ring.scale = Vector3(sc, sc, sc)

	# Boss 瞄准红栓琥珀细线
	if _bolt_aim_line != null:
		var show_bolt_aim: bool = (state == BossState.VOLLEY_TELEGRAPH or state == BossState.VOLLEY_FIRE) and _volley_bolt_idx >= 0 and _bolt_intact[_volley_bolt_idx] and not _volley_bolt_shot_done
		_bolt_aim_line.visible = show_bolt_aim
		if show_bolt_aim:
			var p0: Vector3 = global_position + Vector3(_facing * 1.15, 1.38, 0.55)
			var p1: Vector3 = _bolt_positions[_volley_bolt_idx] + Vector3(0.0, 0.0, 0.55)
			var diff: Vector3 = p1 - p0
			_bolt_aim_line.global_position = (p0 + p1) * 0.5
			_bolt_aim_line.scale = Vector3(maxf(0.2, diff.length()), 1.0, 1.0)
			_bolt_aim_line.rotation = Vector3(0.0, 0.0, atan2(diff.y, diff.x))

	# 压扁 / 蓄力 / 滑退 / 行走缩放
	var target_scale := Vector3.ONE
	var target_y: float = 1.28
	if state == BossState.WEIGHT_SQUASHED:
		target_scale = Vector3(1.38, 0.42, 1.26)
		target_y = 0.60
	elif is_defeated:
		target_scale = Vector3(1.06, 0.86, 1.02)
		target_y = 0.94
	elif state == BossState.SWING_TELEGRAPH:
		target_scale = Vector3(0.96, 1.12, 1.0)
		target_y = 1.38
	elif state == BossState.RAM_TELEGRAPH or state == BossState.SKIDDING:
		target_scale = Vector3(1.16, 0.86, 1.06)
		target_y = 1.14
	elif state == BossState.STEAM_DROP_TELEGRAPH:
		target_scale = Vector3(1.0, 1.16, 1.0)
		target_y = 1.72

	_body_pivot.scale = _body_pivot.scale.lerp(target_scale, minf(1.0, delta * 14.0))
	_body_pivot.position.y = lerpf(_body_pivot.position.y, target_y, minf(1.0, delta * 14.0))

	# 飞跳黄色安全帽变换
	if _hard_hat_pivot != null:
		_hard_hat_pivot.position.y = 1.38 + _hat_offset_y
		_hard_hat_pivot.rotation.z = _hat_rot_z

	# 双液压压铆钳摆角
	var arm_angle: float = 0.0
	if state == BossState.SWING_TELEGRAPH:
		arm_angle = -1.32
	elif state == BossState.SWING_SLAM:
		arm_angle = 1.40
	elif panic_active:
		arm_angle = sin(_anim_time * 18.0) * 0.92
	elif state == BossState.RAM_TELEGRAPH or state == BossState.PISTON_RAM:
		arm_angle = 0.88
	elif is_defeated:
		arm_angle = 1.42
	else:
		arm_angle = sin(_anim_time * 3.8) * 0.14

	if _press_jaw_l != null:
		_press_jaw_l.rotation.z = lerpf(_press_jaw_l.rotation.z, arm_angle, minf(1.0, delta * 16.0))
	if _press_jaw_r != null:
		_press_jaw_r.rotation.z = lerpf(_press_jaw_r.rotation.z, -arm_angle, minf(1.0, delta * 16.0))

	# 短粗液压打滑腿摆动
	var leg_amp: float = 0.44 if (state == BossState.PATROL or state == BossState.PISTON_RAM) else 0.0
	if state == BossState.SKIDDING:
		leg_amp = 0.65
	elif panic_active:
		leg_amp = 0.72
	for i in range(_leg_nodes.size()):
		var sv: float = 1.0 if (i % 2 == 0) else -1.0
		_leg_nodes[i].rotation.z = sin(_anim_time * 12.0) * leg_amp * sv

	if _stun_stars != null:
		var show_stars: bool = state == BossState.WEIGHT_SQUASHED or state == BossState.STUNNED
		_stun_stars.visible = show_stars
		if show_stars:
			_stun_stars.rotation.y += delta * 6.0
