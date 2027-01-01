class_name BossDomino
extends CharacterBody3D

## W-3 Boss「千骨牌督工 · 翻骨箱车/老工头木偶」（F11 多米诺百连倒试炼长廊）
## 独立脚本，严禁继承 TestEnemy！
##
## 人设与剪影：
## - 方正老工头木偶（暖漆雪松方匣胸腔 + 黄铜包角 + 胸前「禁倒!」小木牌，击败翻成笑脸「准倒!」）
## - 宽檐黄铜指挥帽 + 前额探照灯
## - 两把可张合黄铜测距卡尺锤（挥锤砸塌 2 块骨牌，轻 LB 弹反震晕保牌！）
## - 4 条方正铰接木腿
##
## 核心数值与招式（总血量 84 = 42 + 42 硬锁二阶段）：
## 1. HAMMER_SMASH   （挥锤砸牌 · 轻攻）：近身砸塌 2 块下层骨牌；0 耗蓝轻 LB 弹反可保牌并震晕 1.35s！
## 2. NAIL_BARRAGE   （木钉弹射 · 可吞弹）：发出 2/3 颗木钉弹（can_swallow=true），D-60 吞弹可补远端缺口或反砸 Boss 4 HP！
## 3. SHOULDER_CHARGE（蓄力重肩冲锋 · 重攻）：B+LB 重钟弹反可把 Boss 直接轰撞中央首牌发射器引爆百连倒！
## - 末段 4 吨锚牌砸扁 Boss：18 HP + 2.2s 震晕（身体压扁，头顶转金星，供 X/J 疯狂收割！）
## - X/J 围巾鞭击本体：每次 2 HP 爽伤！

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal phase_changed(new_phase: int)
signal knock_dominos_requested(impact_x: float, count: int)
signal heavy_parried_launch(boss_pos: Vector3, launch_vel: Vector3)
signal starter_hit_by_boss
signal projectile_spawned(proj: EnemyProjectile)
signal defeated_signal
signal boss_feedback(message: String, accent_color: Color)
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)

enum BossState {
	DORMANT,
	PATROL,
	HAMMER_TELEGRAPH,
	HAMMER_SLAM,
	NAIL_TELEGRAPH,
	NAIL_FIRE,
	CHARGE_TELEGRAPH,
	SHOULDER_CHARGE,
	HEAVY_LAUNCHED,
	ANCHOR_SQUASHED,
	STUNNED,
	PHASE_TRANSITION,
	DEFEATED,
}

const MAX_HP: int = 84
const PHASE_2_THRESHOLD: int = 42
const HIT_CENTER_OFFSET_Y: float = 1.35
const ARENA_MIN_X: float = -15.6
const ARENA_MAX_X: float = 15.6

# 招式循环表（保证挥锤/木钉/重冲交替出现，绝不连续两次重冲）
const MOVE_CYCLE: Array[StringName] = [
	&"HAMMER_SMASH",
	&"NAIL_BARRAGE",
	&"SHOULDER_CHARGE",
	&"HAMMER_SMASH",
	&"NAIL_BARRAGE",
]

const PATROL_SPEED_P1: float = 4.6
const PATROL_SPEED_P2: float = 5.8
const HAMMER_TELEGRAPH_P1: float = 0.62
const HAMMER_TELEGRAPH_P2: float = 0.50
const HAMMER_PARRY_STUN: float = 1.35
const NAIL_TELEGRAPH_DUR: float = 0.52
const NAIL_SPEED_P1: float = 9.0
const NAIL_SPEED_P2: float = 10.6
const CHARGE_TELEGRAPH_P1: float = 0.95
const CHARGE_TELEGRAPH_P2: float = 0.80
const CHARGE_SPEED_P1: float = 21.5
const CHARGE_SPEED_P2: float = 24.5
const LAUNCHED_SPEED: float = 25.0
const LAUNCHED_DURATION: float = 0.68
const ANCHOR_SQUASH_DAMAGE: int = 18
const ANCHOR_SQUASH_STUN: float = 2.2

# 对外鸭子类型契约（供 EevoPlayer 与 SaveBell 查询，勿删改字段名！）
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
var hammer_saved_count: int = 0
var hammer_knock_count: int = 0
var heavy_launched_count: int = 0
var anchor_hit_count: int = 0
var cascade_panic_active: bool = false
var launch_hit_starter_once: bool = false

var _player_ref: Node3D = null
var _home_pos: Vector3 = Vector3(8.8, 0.0, 0.0)
var _facing: float = -1.0
var _state_timer: float = 0.0
var _patrol_timer: float = 1.15
var _move_index: int = 0
var _nails_left: int = 0
var _nail_gap_timer: float = 0.0
var _hit_cooldown: float = 0.0
var _hurt_flash_timer: float = 0.0
var _anim_time: float = 0.0
var _phase2_triggered: bool = false
var _charge_dir: float = -1.0
var _hammer_did_strike: bool = false

# 几何分件引用
var _collider: CollisionShape3D = null
var _visual_root: Node3D = null
var _body_pivot: Node3D = null
var _chest_mat: StandardMaterial3D = null
var _hat_mat: StandardMaterial3D = null
var _lamp_mat: StandardMaterial3D = null
var _hammer_l_pivot: Node3D = null
var _hammer_r_pivot: Node3D = null
var _leg_nodes: Array[Node3D] = []
var _sign_label: Label3D = null
var _stun_stars: Node3D = null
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
		box.size = Vector3(2.2, 2.6, 2.2)
		_collider.shape = box
		_collider.position = Vector3(0.0, 1.3, 0.0)
		add_child(_collider)


## 组装「方正老工头木偶 + 黄铜指挥帽 + 两把测距卡尺锤」纯几何造型
func _build_visual_rig() -> void:
	if _visual_root != null:
		return
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	_body_pivot.position = Vector3(0.0, 1.30, 0.0)
	_visual_root.add_child(_body_pivot)

	_chest_mat = StandardMaterial3D.new()
	_chest_mat.albedo_color = Color(0.68, 0.25, 0.16) # 朱漆雪松木箱
	_chest_mat.roughness = 0.56

	var ivory_mat := StandardMaterial3D.new()
	ivory_mat.albedo_color = Color(0.95, 0.91, 0.82)
	ivory_mat.roughness = 0.40

	_hat_mat = StandardMaterial3D.new()
	_hat_mat.albedo_color = Color(0.88, 0.68, 0.26) # 暖黄铜指挥帽
	_hat_mat.metallic = 0.82
	_hat_mat.roughness = 0.26

	var dark_iron := StandardMaterial3D.new()
	dark_iron.albedo_color = Color(0.18, 0.20, 0.25)
	dark_iron.metallic = 0.72
	dark_iron.roughness = 0.36

	_lamp_mat = StandardMaterial3D.new()
	_lamp_mat.albedo_color = Color(1.0, 0.92, 0.55)
	_lamp_mat.emission_enabled = true
	_lamp_mat.emission = Color(1.0, 0.84, 0.32)
	_lamp_mat.emission_energy_multiplier = 2.0

	# 1. 方正木偶躯干（木箱机身 + 乳白内板）
	var chest := MeshInstance3D.new()
	var chest_mesh := BoxMesh.new()
	chest_mesh.size = Vector3(1.86, 1.48, 1.40)
	chest.mesh = chest_mesh
	chest.position = Vector3(0.0, 0.0, 0.0)
	chest.set_surface_override_material(0, _chest_mat)
	_body_pivot.add_child(chest)

	var inlay := MeshInstance3D.new()
	var inlay_mesh := BoxMesh.new()
	inlay_mesh.size = Vector3(1.42, 0.92, 1.46)
	inlay.mesh = inlay_mesh
	inlay.position = Vector3(0.0, 0.06, 0.0)
	inlay.set_surface_override_material(0, ivory_mat)
	_body_pivot.add_child(inlay)

	# 4 个黄铜包角
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var corner := MeshInstance3D.new()
			var cmesh := BoxMesh.new()
			cmesh.size = Vector3(0.24, 0.24, 1.50)
			corner.mesh = cmesh
			corner.position = Vector3(sx * 0.88, sy * 0.68, 0.0)
			corner.set_surface_override_material(0, _hat_mat)
			_body_pivot.add_child(corner)

	# 胸口小木牌（「禁倒!」→ 谢幕「准倒!」）
	_sign_label = Label3D.new()
	_sign_label.text = "禁倒!"
	_sign_label.font_size = 42
	_sign_label.pixel_size = 0.011
	_sign_label.position = Vector3(0.0, 0.06, 0.78)
	_sign_label.modulate = Color(0.55, 0.14, 0.10)
	_sign_label.outline_size = 6
	_sign_label.outline_modulate = Color(0.98, 0.95, 0.86)
	if _sys_font != null:
		_sign_label.font = _sys_font
	_body_pivot.add_child(_sign_label)

	# 2. 方头老工头 + 铜眼镜 + 胡子 + 宽檐黄铜指挥帽
	var head := MeshInstance3D.new()
	var head_mesh := BoxMesh.new()
	head_mesh.size = Vector3(1.16, 0.78, 1.02)
	head.mesh = head_mesh
	head.position = Vector3(0.0, 1.02, 0.0)
	head.set_surface_override_material(0, ivory_mat)
	_body_pivot.add_child(head)

	for ex in [-0.26, 0.26]:
		var eye := MeshInstance3D.new()
		var emesh := SphereMesh.new()
		emesh.radius = 0.12
		emesh.height = 0.24
		eye.mesh = emesh
		eye.position = Vector3(ex, 1.08, 0.50)
		eye.set_surface_override_material(0, dark_iron)
		_body_pivot.add_child(eye)

	# 八字小胡子（增加老工头辨识度）
	var mustache := MeshInstance3D.new()
	var mm := BoxMesh.new()
	mm.size = Vector3(0.68, 0.12, 0.14)
	mustache.mesh = mm
	mustache.position = Vector3(0.0, 0.84, 0.52)
	mustache.set_surface_override_material(0, dark_iron)
	_body_pivot.add_child(mustache)

	# 宽檐黄铜指挥帽
	var brim := MeshInstance3D.new()
	var brim_mesh := CylinderMesh.new()
	brim_mesh.top_radius = 0.96
	brim_mesh.bottom_radius = 1.06
	brim_mesh.height = 0.12
	brim.mesh = brim_mesh
	brim.position = Vector3(0.0, 1.44, 0.0)
	brim.scale = Vector3(1.12, 1.0, 0.86)
	brim.set_surface_override_material(0, _hat_mat)
	_body_pivot.add_child(brim)

	var dome := MeshInstance3D.new()
	var dome_mesh := CylinderMesh.new()
	dome_mesh.top_radius = 0.56
	dome_mesh.bottom_radius = 0.72
	dome_mesh.height = 0.48
	dome.mesh = dome_mesh
	dome.position = Vector3(0.0, 1.70, 0.0)
	dome.set_surface_override_material(0, _hat_mat)
	_body_pivot.add_child(dome)

	var hat_lamp := MeshInstance3D.new()
	var lamp_mesh := SphereMesh.new()
	lamp_mesh.radius = 0.16
	lamp_mesh.height = 0.32
	hat_lamp.mesh = lamp_mesh
	hat_lamp.position = Vector3(0.0, 1.66, 0.68)
	hat_lamp.set_surface_override_material(0, _lamp_mat)
	_body_pivot.add_child(hat_lamp)

	# 3. 两把测距卡尺锤（左右肩挂接）
	_hammer_l_pivot = _build_caliper_hammer(Vector3(-1.12, 0.34, 0.15), -1.0, dark_iron)
	_hammer_r_pivot = _build_caliper_hammer(Vector3(1.12, 0.34, 0.15), 1.0, dark_iron)
	_body_pivot.add_child(_hammer_l_pivot)
	_body_pivot.add_child(_hammer_r_pivot)

	# 4. 四条折尺短木腿
	_leg_nodes.clear()
	for lx in [-0.66, -0.22, 0.22, 0.66]:
		var leg_pivot := Node3D.new()
		leg_pivot.position = Vector3(lx, -0.74, 0.0)
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.24, 0.56, 0.34)
		leg.mesh = lm
		leg.position = Vector3(0.0, -0.28, 0.0)
		leg.set_surface_override_material(0, dark_iron)
		leg_pivot.add_child(leg)
		_body_pivot.add_child(leg_pivot)
		_leg_nodes.append(leg_pivot)

	# 5. 晕眩金星光环（被锚牌砸扁或弹反震晕时亮起旋转）
	_stun_stars = Node3D.new()
	_stun_stars.position = Vector3(0.0, 2.25, 0.0)
	_stun_stars.visible = false
	var star_mat := StandardMaterial3D.new()
	star_mat.albedo_color = Color(1.0, 0.92, 0.28)
	star_mat.emission_enabled = true
	star_mat.emission = Color(1.0, 0.85, 0.22)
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


func _build_caliper_hammer(pos: Vector3, side: float, iron_mat: StandardMaterial3D) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	# 锤柄
	var handle := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.22, 1.32, 0.22)
	handle.mesh = hm
	handle.position = Vector3(side * 0.14, 0.35, 0.0)
	handle.set_surface_override_material(0, _hat_mat)
	pivot.add_child(handle)
	# 卡尺双颚锤头
	var head := MeshInstance3D.new()
	var hd := BoxMesh.new()
	hd.size = Vector3(0.84, 0.36, 0.44)
	head.mesh = hd
	head.position = Vector3(side * 0.16, 1.05, 0.0)
	head.set_surface_override_material(0, iron_mat)
	pivot.add_child(head)
	# 卡尺下爪
	var jaw := MeshInstance3D.new()
	var jm := BoxMesh.new()
	jm.size = Vector3(0.18, 0.38, 0.42)
	jaw.mesh = jm
	jaw.position = Vector3(side * 0.48, 0.80, 0.0)
	jaw.set_surface_override_material(0, _hat_mat)
	pivot.add_child(jaw)
	return pivot


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
	_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - delta)

	if is_defeated:
		_update_visuals(delta)
		return

	match state:
		BossState.DORMANT:
			velocity = Vector3.ZERO
		BossState.PATROL:
			_tick_patrol(delta)
		BossState.HAMMER_TELEGRAPH:
			_tick_hammer_telegraph(delta)
		BossState.HAMMER_SLAM:
			_tick_hammer_slam(delta)
		BossState.NAIL_TELEGRAPH:
			_tick_nail_telegraph(delta)
		BossState.NAIL_FIRE:
			_tick_nail_fire(delta)
		BossState.CHARGE_TELEGRAPH:
			_tick_charge_telegraph(delta)
		BossState.SHOULDER_CHARGE:
			_tick_shoulder_charge(delta)
		BossState.HEAVY_LAUNCHED:
			_tick_heavy_launched(delta)
		BossState.ANCHOR_SQUASHED:
			_tick_stunned(delta, true)
		BossState.STUNNED:
			_tick_stunned(delta, false)
		BossState.PHASE_TRANSITION:
			_tick_phase_transition(delta)

	global_position.z = 0.0
	global_position.x = clampf(global_position.x, ARENA_MIN_X, ARENA_MAX_X)
	global_position.y = maxf(0.0, global_position.y)
	_update_visuals(delta)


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
	# 骨牌浪潮正在扑下来时，督工会惊慌左右小跑躲避！
	if cascade_panic_active:
		move_speed *= 1.35
		global_position.x += sin(_anim_time * 7.5) * move_speed * 0.45 * delta
	elif absf(dx) > 4.2:
		global_position.x += _facing * move_speed * delta
	else:
		global_position.x += -_facing * move_speed * 0.25 * delta

	_patrol_timer -= delta
	if _patrol_timer <= 0.0 and not cascade_panic_active:
		_pick_next_move()


func _pick_next_move() -> void:
	var mv: StringName = MOVE_CYCLE[_move_index % MOVE_CYCLE.size()]
	_move_index += 1
	match mv:
		&"HAMMER_SMASH":
			start_hammer_telegraph()
		&"NAIL_BARRAGE":
			start_nail_telegraph()
		&"SHOULDER_CHARGE":
			start_charge_telegraph()
		_:
			start_hammer_telegraph()


## 招式 1：挥锤砸塌 2 块近处骨牌（轻 LB 0 耗弹反可保牌并震晕！）
func start_hammer_telegraph() -> void:
	state = BossState.HAMMER_TELEGRAPH
	_state_timer = HAMMER_TELEGRAPH_P2 if phase == 2 else HAMMER_TELEGRAPH_P1
	_hammer_did_strike = false
	is_telegraphing = true
	is_parryable = true
	attack_weight = &"light"
	_face_player()
	boss_feedback.emit("工头举起卡尺锤！轻按 LB 弹反震晕保牌！", Color(1.0, 0.86, 0.30))


func _tick_hammer_telegraph(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		state = BossState.HAMMER_SLAM
		_state_timer = 0.32
		is_telegraphing = false
		is_parryable = false
		if not _hammer_did_strike:
			_hammer_did_strike = true
			var impact_x: float = clampf(global_position.x + _facing * 2.2, -13.5, 13.5)
			hammer_knock_count += 1
			knock_dominos_requested.emit(impact_x, 2)
			camera_shake_requested.emit(0.24, 0.16)
			if audio_chime != null:
				audio_chime.play_iron_clang()


func _tick_hammer_slam(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_patrol(1.25 if phase == 1 else 0.95)


## 招式 2：木钉弹射（D-60 吞弹可补远端缺口或反砸 Boss 4 HP！）
func start_nail_telegraph() -> void:
	state = BossState.NAIL_TELEGRAPH
	_state_timer = NAIL_TELEGRAPH_DUR
	_nails_left = 3 if phase == 2 else 2
	_nail_gap_timer = 0.0
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	_face_player()
	boss_feedback.emit("木钉弹发射！LB 吞弹可补缺口或反砸 Boss！", Color(0.56, 0.94, 0.96))


func _tick_nail_telegraph(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		state = BossState.NAIL_FIRE
		_nail_gap_timer = 0.0


func _tick_nail_fire(delta: float) -> void:
	_nail_gap_timer -= delta
	if _nail_gap_timer <= 0.0 and _nails_left > 0:
		_nails_left -= 1
		_nail_gap_timer = 0.28
		_spawn_wood_nail()
	if _nails_left <= 0 and _nail_gap_timer <= -0.18:
		_enter_patrol(1.35 if phase == 1 else 1.05)


func _spawn_wood_nail() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var target_pos: Vector3 = _player_ref.global_position if (_player_ref != null and is_instance_valid(_player_ref)) else Vector3(0.0, 1.0, 0.0)
	var origin: Vector3 = global_position + Vector3(_facing * 1.15, 1.25, 0.0)
	var dir: Vector3 = (target_pos + Vector3(0.0, 0.15, 0.0)) - origin
	dir.z = 0.0
	if dir.length_squared() < 0.04:
		dir = Vector3(_facing, 0.0, 0.0)
	dir = dir.normalized()

	var proj := EnemyProjectile.new()
	proj.name = "WoodNailProjectile"
	proj.owner_enemy = self
	proj.can_swallow = true
	proj.damage = 4 # 被玩家吞弹反吐回 Boss 时造成 4 HP 高额反馈！

	var shape_node := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.30
	shape_node.shape = sph
	proj.add_child(shape_node)

	var orb := MeshInstance3D.new()
	orb.name = "OrbMesh"
	var nail_mesh := CylinderMesh.new()
	nail_mesh.top_radius = 0.06
	nail_mesh.bottom_radius = 0.24
	nail_mesh.height = 0.72
	orb.mesh = nail_mesh
	orb.rotation = Vector3(0.0, 0.0, atan2(dir.y, dir.x) - PI * 0.5)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.76, 0.36)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.62, 0.22)
	mat.emission_energy_multiplier = 2.0
	orb.set_surface_override_material(0, mat)
	proj.add_child(orb)

	parent_node.add_child(proj)
	proj.global_position = origin
	var spd: float = NAIL_SPEED_P2 if phase == 2 else NAIL_SPEED_P1
	proj.velocity = dir * spd
	if audio_chime != null:
		audio_chime.play_whip_slash()
	projectile_spawned.emit(proj)


## 招式 3：蓄力重肩冲锋（B+LB 重钟弹反轰撞首牌发射器启动百连倒！）
func start_charge_telegraph() -> void:
	state = BossState.CHARGE_TELEGRAPH
	_state_timer = CHARGE_TELEGRAPH_P2 if phase == 2 else CHARGE_TELEGRAPH_P1
	is_telegraphing = true
	is_parryable = true
	attack_weight = &"heavy"
	_face_player()
	_charge_dir = _facing
	boss_feedback.emit("重肩冲锋蓄力！[B+LB] 重钟弹反轰撞中央首牌！", Color(1.0, 0.44, 0.22))
	if audio_chime != null:
		audio_chime.play_beetle_bell_ring()


func _tick_charge_telegraph(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		state = BossState.SHOULDER_CHARGE
		_state_timer = 0.78
		is_telegraphing = false
		is_parryable = true
		attack_weight = &"heavy"


func _tick_shoulder_charge(delta: float) -> void:
	var spd: float = CHARGE_SPEED_P2 if phase == 2 else CHARGE_SPEED_P1
	global_position.x += _charge_dir * spd * delta
	_state_timer -= delta
	if absf(global_position.x) >= ARENA_MAX_X - 0.1 or _state_timer <= 0.0:
		is_parryable = false
		attack_weight = &"light"
		_enter_patrol(1.30 if phase == 1 else 1.0)


func _tick_heavy_launched(delta: float) -> void:
	global_position.x += _charge_dir * LAUNCHED_SPEED * delta
	_state_timer -= delta
	# 被玩家 B+LB 重钟弹飞掠过中央首牌发射器 (|x| <= 2.2) → 直接引爆百连倒！
	if not launch_hit_starter_once and absf(global_position.x) <= 2.4:
		launch_hit_starter_once = true
		starter_hit_by_boss.emit()
	if absf(global_position.x) >= ARENA_MAX_X - 0.1 or _state_timer <= 0.0:
		is_flung = false
		apply_stun(1.15, Vector3.ZERO)


func _tick_stunned(delta: float, is_squashed: bool) -> void:
	is_telegraphing = false
	is_parryable = false
	is_flung = false
	attack_weight = &"light"
	if stun_timer <= 0.0:
		if is_squashed:
			boss_feedback.emit("工头撑起木箱重新爬起！", Color(0.98, 0.84, 0.44))
		_enter_patrol(1.05 if phase == 1 else 0.85)
	else:
		# 保底：避免外部清空 stun_timer 时卡住
		_state_timer = maxf(0.0, _state_timer - delta)


func _tick_phase_transition(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_patrol(0.9)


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
	return Vector2(1.15, 1.35)


func allows_safe_bounce() -> bool:
	return true


func get_heavy_impact_response() -> Dictionary:
	return {"preserve_vx": false, "bounce_vy": 9.8, "grant_overcharge": true}


func apply_stun(duration: float, _push_dir: Vector3 = Vector3.ZERO) -> void:
	if is_defeated or permanently_defeated:
		return
	stun_timer = maxf(stun_timer, duration)
	if state != BossState.ANCHOR_SQUASHED:
		state = BossState.STUNNED
	is_telegraphing = false
	is_parryable = false
	is_flung = false


## 轻 LB 弹反挥锤（0 耗蓝保牌并震晕 1.35s！）
func on_parried(player_pos: Vector3, parry_tier: StringName = &"light") -> void:
	if is_defeated or permanently_defeated:
		return
	if parry_tier == &"heavy" and attack_weight == &"heavy":
		on_heavy_parried(player_pos, Vector3.RIGHT if global_position.x < 0.0 else Vector3.LEFT)
		return
	if state == BossState.HAMMER_TELEGRAPH or state == BossState.HAMMER_SLAM:
		hammer_saved_count += 1
		boss_feedback.emit("弹反保牌成功！工头震晕 %.2fs！" % HAMMER_PARRY_STUN, Color(0.46, 0.98, 0.88))
	apply_stun(HAMMER_PARRY_STUN, Vector3.ZERO)
	camera_shake_requested.emit(0.24, 0.14)


## B+LB 重钟弹反重肩冲锋 → 直接轰向中央首牌发射器引爆百连倒！
func on_heavy_parried(_player_pos: Vector3, _aim_dir: Vector3 = Vector3.UP) -> void:
	if is_defeated or permanently_defeated:
		return
	heavy_launched_count += 1
	launch_hit_starter_once = false
	state = BossState.HEAVY_LAUNCHED
	_state_timer = LAUNCHED_DURATION
	is_telegraphing = false
	is_parryable = false
	is_flung = true
	attack_weight = &"light"
	# 优先朝着中央首牌 (x=0) 弹飞，若就在正中则顺原反方向轰飞！
	if absf(global_position.x) > 0.8:
		_charge_dir = -signf(global_position.x)
	else:
		_charge_dir = -_charge_dir
	take_damage(3, Vector3(_charge_dir, 0.0, 0.0), false, true, &"heavy_parry_launch")
	if not is_defeated:
		state = BossState.HEAVY_LAUNCHED
		_state_timer = LAUNCHED_DURATION
		is_telegraphing = false
		is_parryable = false
		is_flung = true
	heavy_parried_launch.emit(global_position, Vector3(_charge_dir * LAUNCHED_SPEED, 0.0, 0.0))
	boss_feedback.emit("重钟爆弹！工头轰向首牌发射器！", Color(1.0, 0.88, 0.28))


## 4 吨锚牌正面砸扁 Boss（18 HP + 2.2s 震晕！）
func apply_anchor_slam(damage: int = ANCHOR_SQUASH_DAMAGE, stun_sec: float = ANCHOR_SQUASH_STUN) -> bool:
	if is_defeated or permanently_defeated:
		return false
	anchor_hit_count += 1
	state = BossState.ANCHOR_SQUASHED
	stun_timer = stun_sec
	_state_timer = stun_sec
	is_telegraphing = false
	is_parryable = false
	is_flung = false
	attack_weight = &"light"
	var dealt: bool = take_damage(damage, Vector3.DOWN, false, true, &"domino_anchor")
	hitstop_requested.emit(0.095)
	camera_shake_requested.emit(0.55, 0.34)
	boss_feedback.emit("DUANG——！4 吨锚牌砸扁 -%d HP！震晕 %.1fs 快抽！" % [damage, stun_sec], Color(1.0, 0.88, 0.26))
	return dealt


## 5 参数标准受伤函数（兼容 eevo_player.gd 与 enemy_projectile.gd）
func take_damage(amount: int, _hit_dir: Vector3, cause_stun: bool = false, ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
	if amount <= 0 or is_defeated or permanently_defeated or state == BossState.PHASE_TRANSITION:
		return false
	if not ignore_cooldown and _hit_cooldown > 0.0:
		return false

	# 依据招式来源结算伤害：X/J 围巾抽本体 = 2 HP；D-60 反吐木钉弹 = 4 HP！
	var final_dmg: int = amount
	if hit_source == &"whip":
		final_dmg = 2
	elif hit_source == &"swallow_shot":
		final_dmg = 4

	var prev_hp: int = hp
	hp = maxi(0, hp - final_dmg)
	_hit_cooldown = 0.14
	_hurt_flash_timer = 0.16

	# 42 HP 硬锁转阶段（单次锚牌砸过半血线时稳落 42 进 P2，不跳过阶段演出）
	if phase == 1 and prev_hp > PHASE_2_THRESHOLD and hp <= PHASE_2_THRESHOLD and hp > 0 and not _phase2_triggered:
		hp = PHASE_2_THRESHOLD
		_enter_phase_2()

	if cause_stun and state != BossState.ANCHOR_SQUASHED and hp > 0:
		apply_stun(0.75, Vector3.ZERO)
	elif hit_source == &"swallow_shot" and state != BossState.ANCHOR_SQUASHED and hp > 0:
		apply_stun(0.70, Vector3.ZERO)

	hp_changed.emit(hp, max_hp, phase)
	if hp <= 0:
		_enter_defeated()
	return true


func _enter_phase_2() -> void:
	_phase2_triggered = true
	phase = 2
	state = BossState.PHASE_TRANSITION
	_state_timer = 0.72
	is_telegraphing = false
	is_parryable = false
	phase_changed.emit(2)
	camera_shake_requested.emit(0.42, 0.28)
	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()
	boss_feedback.emit("P2 · 狂暴督工！木钉加倍、冲锋提速！", Color(1.0, 0.42, 0.22))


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
	if _sign_label != null:
		_sign_label.text = "准倒!"
		_sign_label.modulate = Color(0.18, 0.72, 0.44)
	if _collider != null:
		_collider.set_deferred("disabled", true)
	hp_changed.emit(0, max_hp, phase)
	defeated_signal.emit()
	if audio_chime != null:
		audio_chime.play_beetle_pass_sigh()
		audio_chime.play_jackpot_chime()
	boss_feedback.emit("千骨牌督工温柔谢幕：「今天准许倒完啦！」", Color(0.56, 0.98, 0.74))


## R 重打 / 未击败脱战复位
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
	_hit_cooldown = 0.0
	_hurt_flash_timer = 0.0
	hammer_saved_count = 0
	hammer_knock_count = 0
	heavy_launched_count = 0
	anchor_hit_count = 0
	cascade_panic_active = false
	launch_hit_starter_once = false
	global_position = _home_pos
	_facing = -1.0
	if _sign_label != null:
		_sign_label.text = "禁倒!"
		_sign_label.modulate = Color(0.55, 0.14, 0.10)
	if _collider != null:
		_collider.set_deferred("disabled", false)
	_enter_patrol(1.0)
	hp_changed.emit(hp, max_hp, phase)
	_apply_visual_state()


func reset_on_escape() -> void:
	if permanently_defeated:
		return
	force_retry_reset()


func get_state_label() -> String:
	match state:
		BossState.DORMANT:
			return "待机护牌"
		BossState.PATROL:
			return "慌张躲浪" if cascade_panic_active else "巡逻盯牌"
		BossState.HAMMER_TELEGRAPH:
			return "挥锤蓄力（轻 LB 保牌！）"
		BossState.HAMMER_SLAM:
			return "卡尺锤砸牌！"
		BossState.NAIL_TELEGRAPH, BossState.NAIL_FIRE:
			return "发射木钉弹（LB 吞弹！）"
		BossState.CHARGE_TELEGRAPH:
			return "重肩蓄力（[B+LB] 撞首牌！）"
		BossState.SHOULDER_CHARGE:
			return "重肩冲锋！"
		BossState.HEAVY_LAUNCHED:
			return "轰撞首牌中！"
		BossState.ANCHOR_SQUASHED:
			return "锚牌砸扁！（X/J 狂抽！）"
		BossState.STUNNED:
			return "震晕中！（X/J 输出！）"
		BossState.PHASE_TRANSITION:
			return "二阶段暴怒！"
		BossState.DEFEATED:
			return "已谢幕：准许倒完啦"
	return "巡逻"


func _apply_visual_state() -> void:
	if _body_pivot == null:
		return
	_body_pivot.scale = Vector3.ONE
	_body_pivot.rotation = Vector3.ZERO
	_body_pivot.position = Vector3(0.0, 1.30, 0.0)


func _update_visuals(delta: float) -> void:
	if _body_pivot == null:
		return
	# 水平朝向平滑过渡
	var target_yaw: float = 0.25 if _facing >= 0.0 else -0.25
	_body_pivot.rotation.y = lerpf(_body_pivot.rotation.y, target_yaw, minf(1.0, delta * 10.0))

	# 受伤闪白 & 招式预警灯光颜色
	if _chest_mat != null:
		if _hurt_flash_timer > 0.0:
			_chest_mat.albedo_color = Color(1.0, 0.96, 0.88)
		elif phase == 2:
			_chest_mat.albedo_color = Color(0.84, 0.20, 0.14)
		else:
			_chest_mat.albedo_color = Color(0.68, 0.25, 0.16)

	if _lamp_mat != null:
		if state == BossState.CHARGE_TELEGRAPH or state == BossState.SHOULDER_CHARGE:
			_lamp_mat.albedo_color = Color(1.0, 0.34, 0.14)
			_lamp_mat.emission = Color(1.0, 0.24, 0.08)
			_lamp_mat.emission_energy_multiplier = 4.2 + 1.4 * sin(_anim_time * 28.0)
		elif state == BossState.HAMMER_TELEGRAPH:
			_lamp_mat.albedo_color = Color(1.0, 0.94, 0.26)
			_lamp_mat.emission = Color(1.0, 0.86, 0.18)
			_lamp_mat.emission_energy_multiplier = 3.8
		elif is_defeated:
			_lamp_mat.albedo_color = Color(0.42, 0.96, 0.62)
			_lamp_mat.emission = Color(0.32, 0.90, 0.56)
			_lamp_mat.emission_energy_multiplier = 1.6
		else:
			_lamp_mat.albedo_color = Color(1.0, 0.92, 0.55)
			_lamp_mat.emission = Color(1.0, 0.84, 0.32)
			_lamp_mat.emission_energy_multiplier = 1.8

	# 压扁 / 坐倒 / 行走摆腿动画
	var target_scale := Vector3.ONE
	var target_y: float = 1.30
	if state == BossState.ANCHOR_SQUASHED:
		target_scale = Vector3(1.36, 0.44, 1.24)
		target_y = 0.62
	elif is_defeated:
		target_scale = Vector3(1.06, 0.84, 1.02)
		target_y = 0.92
	elif state == BossState.HAMMER_TELEGRAPH:
		target_scale = Vector3(0.95, 1.12, 1.0)
		target_y = 1.40
	elif state == BossState.CHARGE_TELEGRAPH:
		target_scale = Vector3(1.16, 0.88, 1.06)
		target_y = 1.18

	_body_pivot.scale = _body_pivot.scale.lerp(target_scale, minf(1.0, delta * 14.0))
	_body_pivot.position.y = lerpf(_body_pivot.position.y, target_y, minf(1.0, delta * 14.0))

	# 两把卡尺锤挥舞角度
	var arm_angle: float = 0.0
	if state == BossState.HAMMER_TELEGRAPH:
		arm_angle = -1.25
	elif state == BossState.HAMMER_SLAM:
		arm_angle = 1.35
	elif cascade_panic_active:
		arm_angle = sin(_anim_time * 18.0) * 0.95
	elif state == BossState.CHARGE_TELEGRAPH or state == BossState.SHOULDER_CHARGE:
		arm_angle = 0.85
	elif is_defeated:
		arm_angle = 1.45
	else:
		arm_angle = sin(_anim_time * 3.8) * 0.16

	if _hammer_l_pivot != null:
		_hammer_l_pivot.rotation.z = lerpf(_hammer_l_pivot.rotation.z, arm_angle, minf(1.0, delta * 16.0))
	if _hammer_r_pivot != null:
		_hammer_r_pivot.rotation.z = lerpf(_hammer_r_pivot.rotation.z, -arm_angle, minf(1.0, delta * 16.0))

	# 四条木腿小步倒腾
	var leg_amp: float = 0.42 if (state == BossState.PATROL or state == BossState.SHOULDER_CHARGE) else 0.0
	if cascade_panic_active:
		leg_amp = 0.72
	for i in range(_leg_nodes.size()):
		var sign_v: float = 1.0 if (i % 2 == 0) else -1.0
		_leg_nodes[i].rotation.z = sin(_anim_time * 12.0) * leg_amp * sign_v

	# 晕眩金星旋转
	if _stun_stars != null:
		var show_stars: bool = state == BossState.ANCHOR_SQUASHED or state == BossState.STUNNED
		_stun_stars.visible = show_stars
		if show_stars:
			_stun_stars.rotation.y += delta * 6.0
