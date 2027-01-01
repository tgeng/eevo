class_name RadialEevoPlayer
extends CharacterBody3D

## 轨道原型专属 eevo 控制器（径向离心重力 + 屏幕对齐操舵 + 0g 自由漂浮 + D-35/D-36/D-37）
## 与主游乐场 eevo_player.gd 解耦，零冲突地验证圆形自转飞船与质心偏移断裂的真实手感。

signal stats_changed
signal state_feedback(message: String, accent_color: Color)

const MAX_NORMAL_ENERGY: float = 100.0

@export var run_speed: float = 9.4
@export var ground_accel: float = 84.0
@export var ground_decel: float = 96.0
@export var air_accel: float = 54.0
@export var air_decel: float = 20.0
@export var jump_speed: float = 14.5
@export var coyote_time: float = 0.12
@export var jump_buffer_time: float = 0.12

# 能力参数（与游乐场保持一致，方便对比手感）
@export var glide_max_fall: float = 3.6
@export var glide_drain: float = 22.0
@export var jelly_boost: float = 11.2
@export var jelly_cost: float = 18.0
@export var tuck_drain: float = 4.0
@export var iron_drain: float = 16.0
@export var iron_fall_mult: float = 1.95
@export var dash_speed: float = 20.0
@export var dash_duration: float = 0.16
@export var dash_cost: float = 38.0 # D-56：显著高耗能，满蓝距离不超过水母漂移/爬升
@export var zero_g_drift_speed: float = 8.4
@export var zero_g_accel: float = 26.0
@export var zero_g_decel: float = 18.0
@export var zero_g_boost_speed: float = 18.5
# D-76 / D-79：0.0g 铃铛平滑转向与大气双态水母/张伞刹车参数（3D XY 平面正上方为 (0, +1)，注意勿用 2D 的 Vector2.UP=(0,-1)！）
const ZERO_G_UP := Vector2(0.0, 1.0)
const ZERO_G_AIM_TURN_SPEED: float = 16.0
const ZERO_G_AIR_BRAKE_DECEL: float = 28.0 # 有空气 0g 按住 A 张伞高阻力快刹车（0.35s 内 11.2 -> ~1.9 m/s）
const ZERO_G_AIR_COAST_DECEL: float = 2.4 # 有空气 0g 松开 A 收伞极低阻力远滑（滑停 ~26m）
const ZERO_G_VACUUM_DAMP: float = 0.5 # 真空 0g 近乎惯性的极低漂浮微阻尼

# D-79：真空标志（默认 false = 有空气增压态；兼容外部 air_zone.gd 调用 set_in_vacuum）
@export var in_vacuum: bool = false

# D-36：百分比静止回能（默认 5.0s 从 0% 回满 100%，即 20%/s）
@export var max_normal_energy: float = MAX_NORMAL_ENERGY
@export var base_regen_duration: float = 5.0
@export var regen_duration_multiplier: float = 1.0

enum MoveState { NORMAL, GLIDE, JELLY, BELL_TUCK, IRON_BALL, DASH, ZERO_G_DRIFT }

var gravity_field: RadialGravityField = null
var camera_ref: Camera3D = null

# 当前重力采样快照（供 HUD 与冒烟测试读取）
var current_gravity_strength: float = RadialGravityField.BASE_G
var current_gravity_ratio: float = 1.0
var current_gravity_dir: Vector3 = Vector3(0.0, -1.0, 0.0)
var current_band_name: String = "外环常重"
var is_in_zero_g: bool = false

# 角色状态与能量（D-35 / D-36 / D-37）
var normal_energy: float = MAX_NORMAL_ENERGY
var energy_exhausted: bool = false
var is_regenerating: bool = false
var current_state: MoveState = MoveState.NORMAL
var facing: float = 1.0
var is_chiming: bool = false

var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _energy_regen_delay: float = 0.0
var _parry_window_timer: float = 0.0
var _dash_timer: float = 0.0
var _dash_cooldown: float = 0.0
var _air_dash_available: bool = true
var _dash_dir: Vector3 = Vector3.RIGHT
var _dash_was_pressed: bool = false
var _iron_ball_was_pressed: bool = false
var _tuck_was_pressed: bool = false
var _jump_was_pressed: bool = false
var _chime_was_pressed: bool = false
var _attack_was_pressed: bool = false
var _attack_cooldown: float = 0.0
var _jelly_pulse_timer: float = 0.0
var _zero_g_aim_dir: Vector2 = ZERO_G_UP # D-76：0.0g 屏幕坐标系下瓷铃铛朝向单位向量
var _chime_timer: float = 0.0
var _chime_ring_progress: float = 0.0
var _anim_time: float = 0.0
var _wobble_time: float = 0.0
var _last_local_up: Vector3 = Vector3.UP

# 纯几何程序化 eevo 造型节点
var _normal_col: CollisionShape3D
var _iron_col: CollisionShape3D
var _visual_root: Node3D
var _normal_rig: Node3D
var _bell_head: MeshInstance3D
var _waist_ring_mat: StandardMaterial3D
var _pendulum_pivot: Node3D
var _eye_mat: StandardMaterial3D
var _left_leg: MeshInstance3D
var _right_leg: MeshInstance3D
var _scarf_root: Node3D
var _scarf_wing_l: MeshInstance3D
var _scarf_wing_r: MeshInstance3D
var _iron_ball_root: Node3D
var _iron_wobble_pivot: Node3D
var _iron_bell_cap: Node3D
var _parry_ring: MeshInstance3D
var _jelly_ring: MeshInstance3D
var _chime_ring: MeshInstance3D
var _chime_ring_2: MeshInstance3D
var _jet_cone: MeshInstance3D


func _ready() -> void:
	add_to_group(&"player")
	axis_lock_linear_z = true
	floor_max_angle = deg_to_rad(56.0)
	floor_snap_length = 0.36
	up_direction = Vector3.UP
	normal_energy = max_normal_energy
	_build_colliders()
	_build_eevo_visuals()
	_apply_collider_mode(false)
	_update_visuals(0.016)
	stats_changed.emit()


## 构造常态胶囊体与黑铁球球体两套碰撞体
func _build_colliders() -> void:
	if get_node_or_null("NormalCollider") == null:
		_normal_col = CollisionShape3D.new()
		_normal_col.name = "NormalCollider"
		var cap := CapsuleShape3D.new()
		cap.radius = 0.35
		cap.height = 1.24
		_normal_col.shape = cap
		add_child(_normal_col)
	else:
		_normal_col = $NormalCollider as CollisionShape3D

	if get_node_or_null("IronBallCollider") == null:
		_iron_col = CollisionShape3D.new()
		_iron_col.name = "IronBallCollider"
		var sph := SphereShape3D.new()
		sph.radius = 0.48
		_iron_col.shape = sph
		_iron_col.disabled = true
		add_child(_iron_col)
	else:
		_iron_col = $IronBallCollider as CollisionShape3D


## 程序化构建「摆锤提灯机偶」占位形象（瓷白钟罩、金铜金缮腰环、黑金摆锤单眸、朱砂红围巾、黑铁球）
func _build_eevo_visuals() -> void:
	var mat_porcelain := StandardMaterial3D.new()
	mat_porcelain.albedo_color = Color(0.95, 0.92, 0.86)
	mat_porcelain.roughness = 0.38
	mat_porcelain.emission_enabled = true
	mat_porcelain.emission = Color(0.90, 0.86, 0.78)
	mat_porcelain.emission_energy_multiplier = 0.16

	_waist_ring_mat = StandardMaterial3D.new()
	_waist_ring_mat.albedo_color = Color(0.95, 0.78, 0.30)
	_waist_ring_mat.metallic = 0.75
	_waist_ring_mat.roughness = 0.25
	_waist_ring_mat.emission_enabled = true
	_waist_ring_mat.emission = Color(0.32, 0.86, 0.90)
	_waist_ring_mat.emission_energy_multiplier = 1.3

	_eye_mat = StandardMaterial3D.new()
	_eye_mat.albedo_color = Color(0.98, 0.76, 0.24)
	_eye_mat.roughness = 0.22
	_eye_mat.emission_enabled = true
	_eye_mat.emission = Color(1.0, 0.78, 0.24)
	_eye_mat.emission_energy_multiplier = 1.6

	var mat_charcoal := StandardMaterial3D.new()
	mat_charcoal.albedo_color = Color(0.11, 0.12, 0.15)
	mat_charcoal.roughness = 0.7

	var mat_brass := StandardMaterial3D.new()
	mat_brass.albedo_color = Color(0.84, 0.65, 0.28)
	mat_brass.metallic = 0.82
	mat_brass.roughness = 0.3

	var mat_scarf := StandardMaterial3D.new()
	mat_scarf.albedo_color = Color(0.71, 0.26, 0.20)
	mat_scarf.roughness = 0.62
	mat_scarf.emission_enabled = true
	mat_scarf.emission = Color(0.65, 0.20, 0.14)
	mat_scarf.emission_energy_multiplier = 0.18

	var mat_iron := StandardMaterial3D.new()
	mat_iron.albedo_color = Color(0.12, 0.13, 0.17)
	mat_iron.metallic = 0.86
	mat_iron.roughness = 0.32

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_normal_rig = Node3D.new()
	_normal_rig.name = "NormalRig"
	_visual_root.add_child(_normal_rig)

	# 1. 瓷白钟罩头部 + 金缮腰环
	_bell_head = MeshInstance3D.new()
	_bell_head.name = "BellHead"
	var head_mesh := CylinderMesh.new()
	head_mesh.top_radius = 0.20
	head_mesh.bottom_radius = 0.36
	head_mesh.height = 0.48
	head_mesh.radial_segments = 20
	_bell_head.mesh = head_mesh
	_bell_head.position = Vector3(0.0, 0.26, 0.0)
	_bell_head.material_override = mat_porcelain
	_normal_rig.add_child(_bell_head)

	var dome := MeshInstance3D.new()
	var dome_mesh := SphereMesh.new()
	dome_mesh.radius = 0.22
	dome_mesh.height = 0.28
	dome.mesh = dome_mesh
	dome.position = Vector3(0.0, 0.22, 0.0)
	dome.material_override = mat_porcelain
	_bell_head.add_child(dome)

	var waist := MeshInstance3D.new()
	var waist_mesh := TorusMesh.new()
	waist_mesh.inner_radius = 0.30
	waist_mesh.outer_radius = 0.37
	waist_mesh.rings = 24
	waist.mesh = waist_mesh
	waist.position = Vector3(0.0, -0.22, 0.0)
	waist.material_override = _waist_ring_mat
	_bell_head.add_child(waist)

	# 2. 钟罩内悬浮摆锤单眸（随局部重力垂下并轻微摆动）
	_pendulum_pivot = Node3D.new()
	_pendulum_pivot.name = "PendulumPivot"
	_pendulum_pivot.position = Vector3(0.0, 0.34, 0.22)
	_normal_rig.add_child(_pendulum_pivot)

	var rod := MeshInstance3D.new()
	var rod_mesh := CylinderMesh.new()
	rod_mesh.top_radius = 0.018
	rod_mesh.bottom_radius = 0.018
	rod_mesh.height = 0.24
	rod.mesh = rod_mesh
	rod.position = Vector3(0.0, -0.12, 0.0)
	rod.material_override = mat_charcoal
	_pendulum_pivot.add_child(rod)

	var eye := MeshInstance3D.new()
	var eye_mesh := SphereMesh.new()
	eye_mesh.radius = 0.095
	eye_mesh.height = 0.19
	eye.mesh = eye_mesh
	eye.position = Vector3(0.0, -0.24, 0.03)
	eye.material_override = _eye_mat
	_pendulum_pivot.add_child(eye)

	# 3. 暗色身躯与双腿 + 黄铜脚踝环
	var body := MeshInstance3D.new()
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.16
	body_mesh.height = 0.42
	body.mesh = body_mesh
	body.position = Vector3(0.0, -0.16, 0.0)
	body.material_override = mat_charcoal
	_normal_rig.add_child(body)

	var leg_mesh := CapsuleMesh.new()
	leg_mesh.radius = 0.065
	leg_mesh.height = 0.28
	var ankle_mesh := TorusMesh.new()
	ankle_mesh.inner_radius = 0.055
	ankle_mesh.outer_radius = 0.088

	_left_leg = MeshInstance3D.new()
	_left_leg.mesh = leg_mesh
	_left_leg.position = Vector3(-0.10, -0.44, 0.0)
	_left_leg.material_override = mat_charcoal
	_normal_rig.add_child(_left_leg)
	var ankle_l := MeshInstance3D.new()
	ankle_l.mesh = ankle_mesh
	ankle_l.position = Vector3(0.0, -0.11, 0.0)
	ankle_l.material_override = mat_brass
	_left_leg.add_child(ankle_l)

	_right_leg = MeshInstance3D.new()
	_right_leg.mesh = leg_mesh
	_right_leg.position = Vector3(0.10, -0.44, 0.0)
	_right_leg.material_override = mat_charcoal
	_normal_rig.add_child(_right_leg)
	var ankle_r := MeshInstance3D.new()
	ankle_r.mesh = ankle_mesh
	ankle_r.position = Vector3(0.0, -0.11, 0.0)
	ankle_r.material_override = mat_brass
	_right_leg.add_child(ankle_r)

	# 4. 朱砂红麻绸围巾（开伞漂浮时张成向下伞灯）
	_scarf_root = Node3D.new()
	_scarf_root.position = Vector3(0.0, -0.02, -0.06)
	_normal_rig.add_child(_scarf_root)

	var wing_mesh := BoxMesh.new()
	wing_mesh.size = Vector3(0.46, 0.09, 0.14)
	_scarf_wing_l = MeshInstance3D.new()
	_scarf_wing_l.mesh = wing_mesh
	_scarf_wing_l.position = Vector3(-0.22, -0.04, 0.0)
	_scarf_wing_l.material_override = mat_scarf
	_scarf_root.add_child(_scarf_wing_l)

	_scarf_wing_r = MeshInstance3D.new()
	_scarf_wing_r.mesh = wing_mesh
	_scarf_wing_r.position = Vector3(0.22, -0.04, 0.0)
	_scarf_wing_r.material_override = mat_scarf
	_scarf_root.add_child(_scarf_wing_r)

	# 5. 黑铁球重态
	_iron_ball_root = Node3D.new()
	_iron_ball_root.visible = false
	_visual_root.add_child(_iron_ball_root)

	_iron_wobble_pivot = Node3D.new()
	_iron_ball_root.add_child(_iron_wobble_pivot)

	var ball := MeshInstance3D.new()
	var ball_mesh := SphereMesh.new()
	ball_mesh.radius = 0.48
	ball_mesh.height = 0.96
	ball.mesh = ball_mesh
	ball.material_override = mat_iron
	_iron_wobble_pivot.add_child(ball)

	var seam := MeshInstance3D.new()
	var seam_mesh := TorusMesh.new()
	seam_mesh.inner_radius = 0.45
	seam_mesh.outer_radius = 0.50
	seam.mesh = seam_mesh
	seam.rotation.x = deg_to_rad(90.0)
	seam.material_override = mat_brass
	_iron_wobble_pivot.add_child(seam)

	# D-53：独立挂在 IronBallRoot 下不随球打滚的瓷白铃铛（含红围巾束带与发光金缮能量环）
	_iron_bell_cap = Node3D.new()
	_iron_bell_cap.name = "IronBellCap"
	_iron_bell_cap.position = Vector3(0.0, 0.36, 0.0)
	_iron_ball_root.add_child(_iron_bell_cap)

	var cap_bell := MeshInstance3D.new()
	var cap_mesh := CylinderMesh.new()
	cap_mesh.top_radius = 0.20
	cap_mesh.bottom_radius = 0.44
	cap_mesh.height = 0.46
	cap_bell.mesh = cap_mesh
	cap_bell.scale = Vector3(0.98, 0.72, 0.98)
	cap_bell.position = Vector3(0.0, 0.14, 0.0)
	cap_bell.material_override = mat_porcelain
	_iron_bell_cap.add_child(cap_bell)

	var cap_loop := MeshInstance3D.new()
	var cap_loop_mesh := TorusMesh.new()
	cap_loop_mesh.inner_radius = 0.07
	cap_loop_mesh.outer_radius = 0.11
	cap_loop.mesh = cap_loop_mesh
	cap_loop.position = Vector3(0.0, 0.40, 0.0)
	cap_loop.material_override = mat_brass
	_iron_bell_cap.add_child(cap_loop)

	var cap_band := MeshInstance3D.new()
	var cap_band_mesh := TorusMesh.new()
	cap_band_mesh.inner_radius = 0.35
	cap_band_mesh.outer_radius = 0.41
	cap_band.mesh = cap_band_mesh
	cap_band.rotation.x = deg_to_rad(90.0)
	cap_band.position = Vector3(0.0, -0.02, 0.0)
	cap_band.material_override = mat_scarf
	_iron_bell_cap.add_child(cap_band)

	var cap_ring := MeshInstance3D.new()
	var cap_ring_mesh := TorusMesh.new()
	cap_ring_mesh.inner_radius = 0.30
	cap_ring_mesh.outer_radius = 0.34
	cap_ring.mesh = cap_ring_mesh
	cap_ring.rotation.x = deg_to_rad(90.0)
	cap_ring.position = Vector3(0.0, 0.06, 0.0)
	cap_ring.material_override = _waist_ring_mat
	_iron_bell_cap.add_child(cap_ring)

	# 6. 特效环（弹反金环 / 水母青环 / 敲钟扩散声波 / 喷气尾焰）
	var vfx_root := Node3D.new()
	vfx_root.name = "VFX"
	add_child(vfx_root)

	_parry_ring = _make_vfx_ring(vfx_root, 0.58, 0.68, Color(1.0, 0.85, 0.24, 0.88), 2.4)
	_jelly_ring = _make_vfx_ring(vfx_root, 0.40, 0.54, Color(0.38, 0.92, 0.96, 0.85), 2.2)
	_chime_ring = _make_vfx_ring(vfx_root, 0.52, 0.62, Color(1.0, 0.84, 0.30, 0.88), 2.5)
	_chime_ring_2 = _make_vfx_ring(vfx_root, 0.52, 0.62, Color(1.0, 0.92, 0.58, 0.72), 2.0)

	_jet_cone = MeshInstance3D.new()
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.0
	cone_mesh.bottom_radius = 0.24
	cone_mesh.height = 0.82
	_jet_cone.mesh = cone_mesh
	var jet_mat := StandardMaterial3D.new()
	jet_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	jet_mat.albedo_color = Color(0.35, 0.92, 1.0, 0.82)
	jet_mat.emission_enabled = true
	jet_mat.emission = Color(0.28, 0.86, 1.0)
	jet_mat.emission_energy_multiplier = 2.6
	_jet_cone.material_override = jet_mat
	_jet_cone.visible = false
	vfx_root.add_child(_jet_cone)


func _make_vfx_ring(parent: Node3D, r_in: float, r_out: float, color: Color, energy: float) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = r_in
	mesh.outer_radius = r_out
	mesh.rings = 28
	inst.mesh = mesh
	inst.rotation.x = deg_to_rad(90.0)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = Color(color.r, color.g, color.b)
	mat.emission_energy_multiplier = energy
	inst.material_override = mat
	inst.visible = false
	parent.add_child(inst)
	return inst


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_tick_timers(delta)
	_sample_local_gravity()
	_handle_chime_input()

	if not energy_exhausted and normal_energy <= 0.001:
		normal_energy = 0.0
		_enter_exhausted_state()

	# 计算屏幕对齐的操控坐标系（保证在圆环顶部/侧面/底部操作永远符合直觉！）
	var screen_axes: Dictionary = _get_screen_axes()
	var screen_right: Vector3 = screen_axes["right"]
	var screen_up: Vector3 = screen_axes["up"]

	var local_up: Vector3 = screen_up
	if not is_in_zero_g and current_gravity_dir.length_squared() > 0.001:
		local_up = -current_gravity_dir.normalized()
	_last_local_up = local_up
	up_direction = local_up

	# 沿地表的切线右方向始终对齐“屏幕向右”
	var local_right := Vector3(local_up.y, -local_up.x, 0.0).normalized()
	if local_right.dot(screen_right) < 0.0:
		local_right = -local_right

	var move_x: float = Input.get_axis(&"move_left", &"move_right")
	var raw_aim: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_down", &"move_up")
	_update_zero_g_aim(delta, raw_aim)
	var aim_world: Vector3 = screen_right * raw_aim.x + screen_up * raw_aim.y
	if aim_world.length_squared() > 1.0:
		aim_world = aim_world.normalized()

	var holding_iron_ball: bool = Input.is_action_pressed(&"iron_ball")
	var just_iron_ball: bool = Input.is_action_just_pressed(&"iron_ball") or (holding_iron_ball and not _iron_ball_was_pressed)
	_iron_ball_was_pressed = holding_iron_ball

	var holding_tuck: bool = Input.is_action_pressed(&"bell_tuck")
	var just_tuck: bool = Input.is_action_just_pressed(&"bell_tuck") or (holding_tuck and not _tuck_was_pressed)
	_tuck_was_pressed = holding_tuck

	var holding_dash: bool = Input.is_action_pressed(&"dash_jet")
	var just_dash: bool = Input.is_action_just_pressed(&"dash_jet") or (holding_dash and not _dash_was_pressed)
	_dash_was_pressed = holding_dash

	var holding_jump: bool = Input.is_action_pressed(&"jump_glide")
	# 严格单边沿检测：避免无头测试/高帧率下跨帧重复触发水母推进
	var just_jump: bool = (not _jump_was_pressed) and (holding_jump or Input.is_action_just_pressed(&"jump_glide"))
	_jump_was_pressed = holding_jump
	var released_jump: bool = Input.is_action_just_released(&"jump_glide")

	var holding_attack: bool = Input.is_action_pressed(&"attack")
	var just_attack: bool = (not _attack_was_pressed) and (holding_attack or Input.is_action_just_pressed(&"attack"))
	_attack_was_pressed = holding_attack

	if absf(move_x) > 0.1 and current_state != MoveState.IRON_BALL and current_state != MoveState.BELL_TUCK:
		facing = 1.0 if move_x > 0.0 else -1.0

	# D-62：X / J 三向朱砂红围巾鞭击（0 耗能，力竭可用！）
	if just_attack and _attack_cooldown <= 0.0:
		_perform_whip_visual(raw_aim, screen_right, screen_up)

	var can_use_energy: bool = has_energy_available()

	# 1. LB / L 纯缩钟 / 弹反 / 哑钟（D-57：不压重变球，在黑铁球滚动时按 LB 亦可开 0.25s 金钟弹反窗！）
	if just_tuck:
		var was_chiming: bool = is_chiming
		stop_chime(true)
		if can_use_energy:
			_parry_window_timer = 0.25
			if _parry_ring != null:
				_parry_ring.visible = true
				_parry_ring.scale = Vector3.ONE * 1.15
		elif not was_chiming:
			state_feedback.emit("力竭中：需完全静止回满 100% 才可缩钟/弹反", Color(0.95, 0.42, 0.36))

	# 2. 土狼时间 & 跳跃缓冲（D-57：按住 B/F 或 LB/L 禁跳；力竭放行普通跳跃防卡坑）
	var block_jump: bool = (holding_iron_ball or holding_tuck) and can_use_energy
	if not is_in_zero_g and is_on_floor():
		_coyote_timer = coyote_time
		_air_dash_available = true
	elif is_in_zero_g:
		_air_dash_available = true
	if just_jump and not block_jump and not is_in_zero_g:
		_jump_buffer_timer = jump_buffer_time
	elif block_jump:
		_jump_buffer_timer = 0.0

	# 3. RB / Shift 屏幕对齐冲刺（0g 下为 360° 喷气助推！LB+RB 可带弹反窗冲刺！）
	if just_dash and _dash_cooldown <= 0.0:
		if not can_use_energy:
			state_feedback.emit("力竭中：需完全静止回满 100% 才可冲刺/喷气", Color(0.95, 0.42, 0.36))
		elif (_air_dash_available or is_on_floor() or is_in_zero_g):
			_start_dash(aim_world, local_right)

	# 4. 物理状态机分支（D-57：B/F 独立重态黑铁球，LB/L 独立轻态缩钟防御）
	var want_iron_ball: bool = (not is_in_zero_g) and can_use_energy and holding_iron_ball
	var want_bell_tuck: bool = (not is_in_zero_g) and can_use_energy and holding_tuck and not holding_iron_ball
	if _dash_timer > 0.0:
		current_state = MoveState.DASH
		_dash_timer -= delta
		floor_snap_length = 0.0
		var spd: float = zero_g_boost_speed if is_in_zero_g else dash_speed
		velocity = _dash_dir * spd
		if _dash_timer <= 0.0:
			velocity *= 0.58 if not is_in_zero_g else 0.72
	elif is_in_zero_g:
		_process_zero_g(delta, aim_world, screen_right, screen_up, just_jump and not block_jump, holding_jump and not block_jump, can_use_energy)
	elif want_iron_ball:
		if current_state != MoveState.IRON_BALL:
			_enter_iron_ball()
		if not _spend_energy(iron_drain * delta) or energy_exhausted:
			_exit_iron_ball()
		else:
			_process_iron_ball(delta, move_x, local_up, local_right)
	elif want_bell_tuck:
		if current_state == MoveState.IRON_BALL:
			_exit_iron_ball()
		if current_state != MoveState.BELL_TUCK:
			current_state = MoveState.BELL_TUCK
			_jelly_pulse_timer = 0.0
			_jump_buffer_timer = 0.0
			_apply_collider_mode(false)
			_wobble_time = 0.0
		if not _spend_energy(tuck_drain * delta) or energy_exhausted:
			_exit_bell_tuck()
		else:
			_process_bell_tuck(delta, local_up, local_right)
	else:
		if current_state == MoveState.IRON_BALL:
			_exit_iron_ball()
		elif current_state == MoveState.BELL_TUCK:
			_exit_bell_tuck()
		_process_gravity_normal(delta, move_x, local_up, local_right, just_jump and not block_jump, holding_jump and not block_jump, released_jump)

	# 5. 执行移动与硬边界约束（D-26）
	velocity.z = 0.0
	if is_in_zero_g or current_state == MoveState.DASH or _dash_timer > 0.0:
		floor_snap_length = 0.0
	elif current_state == MoveState.IRON_BALL and is_on_floor():
		floor_snap_length = 0.45
	else:
		floor_snap_length = 0.36

	move_and_slide()
	global_position.z = 0.0
	velocity.z = 0.0

	if gravity_field != null:
		var clamped_pos: Vector3 = gravity_field.clamp_inside_ship(global_position)
		if clamped_pos.distance_squared_to(global_position) > 0.0001:
			var push_in: Vector3 = (clamped_pos - global_position).normalized()
			global_position = clamped_pos
			var out_spd: float = velocity.dot(-push_in)
			if out_spd > 0.0:
				velocity += push_in * out_spd

	# 6. D-35 / D-36 静止回能（0g 空中无输入且静止悬停也可自动恢复！）
	_handle_energy_regen(delta, move_x, raw_aim)

	# 7. 平滑旋转 eevo 朝向（有重力时双脚垂直贴向圆环内壁；0g 时机身对齐当前冻住的屏幕坐标，使 _normal_rig 朝向严格匹配屏幕摇杆！）
	if not is_in_zero_g:
		var target_body_rot: float = atan2(-local_up.x, local_up.y)
		rotation.z = lerp_angle(rotation.z, target_body_rot, minf(1.0, delta * 14.0))
	elif camera_ref != null:
		rotation.z = lerp_angle(rotation.z, camera_ref.rotation.z, minf(1.0, delta * 14.0))

	_update_visuals(delta)
	stats_changed.emit()


func _tick_timers(delta: float) -> void:
	_coyote_timer = maxf(0.0, _coyote_timer - delta)
	_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)
	_energy_regen_delay = maxf(0.0, _energy_regen_delay - delta)
	_parry_window_timer = maxf(0.0, _parry_window_timer - delta)
	_dash_cooldown = maxf(0.0, _dash_cooldown - delta)
	_jelly_pulse_timer = maxf(0.0, _jelly_pulse_timer - delta)
	_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	if is_chiming:
		_chime_timer -= delta
		_chime_ring_progress += delta
		if _chime_timer <= 0.0:
			stop_chime(false)


func _sample_local_gravity() -> void:
	if gravity_field == null:
		current_gravity_strength = RadialGravityField.BASE_G
		current_gravity_ratio = 1.0
		current_gravity_dir = Vector3(0.0, -1.0, 0.0)
		current_band_name = "外环常重"
		is_in_zero_g = false
		return
	var g: Dictionary = gravity_field.sample_gravity(global_position)
	current_gravity_strength = g["strength"] as float
	current_gravity_ratio = g["ratio"] as float
	current_gravity_dir = g["dir"] as Vector3
	current_band_name = g["band_name"] as String
	is_in_zero_g = g["is_zero_g"] as bool


func _get_screen_axes() -> Dictionary:
	if camera_ref == null:
		return {"right": Vector3.RIGHT, "up": Vector3.UP}
	var b: Basis = camera_ref.global_transform.basis
	var rx := Vector3(b.x.x, b.x.y, 0.0)
	var ry := Vector3(b.y.x, b.y.y, 0.0)
	if rx.length_squared() < 0.0001:
		rx = Vector3.RIGHT
	else:
		rx = rx.normalized()
	if ry.length_squared() < 0.0001:
		ry = Vector3.UP
	else:
		ry = ry.normalized()
	return {"right": rx, "up": ry}


## D-76：查询 0.0g 下瓷铃铛当前朝向单位向量（有重力时固定为 3D XY 正上方 (0, +1)）
func get_zero_g_aim_dir() -> Vector2:
	return _zero_g_aim_dir


## D-76：0.0g 时平滑转向摇杆/方向键方向（松开保留最后所指方向方便连按 A 巡航）；有重力归 (0, +1)
func _update_zero_g_aim(delta: float, raw_aim: Vector2) -> void:
	if not is_in_zero_g:
		_zero_g_aim_dir = ZERO_G_UP
		return
	if raw_aim.length_squared() <= 0.04:
		return
	var cur_ang: float = _zero_g_aim_dir.angle()
	var tgt_ang: float = raw_aim.normalized().angle()
	var max_step: float = ZERO_G_AIM_TURN_SPEED * delta
	var next_ang: float = cur_ang + clampf(angle_difference(cur_ang, tgt_ang), -max_step, max_step)
	_zero_g_aim_dir = Vector2(cos(next_ang), sin(next_ang)).normalized()


## D-79：切换当前是否处于真空环境（供大气分区或测试场景调用）
func set_in_vacuum(vacuum: bool) -> void:
	in_vacuum = vacuum


## D-76 / D-79：0.0g 失重双态物理
## - 有空气（not in_vacuum）：点按 A 水母沿铃铛朝向推进；按住 A 张伞高阻力快刹车；松开 A 收伞低阻力远滑
## - 真空（in_vacuum）：水母失效不扣蓝，按住/松开 A 均保持极低漂浮阻力，只能靠 RB 喷气或外力前进
func _process_zero_g(
	delta: float,
	aim_world: Vector3,
	screen_right: Vector3,
	screen_up: Vector3,
	just_jump: bool,
	holding_jump: bool,
	can_use_energy: bool
) -> void:
	_apply_collider_mode(false)
	floor_snap_length = 0.0

	if in_vacuum:
		if just_jump:
			state_feedback.emit("真空中无空气，水母无法推进（请用 RB 喷气）", Color(0.84, 0.88, 0.96))
		_jelly_pulse_timer = 0.0
		current_state = MoveState.ZERO_G_DRIFT
		velocity = velocity.move_toward(Vector3.ZERO, ZERO_G_VACUUM_DAMP * delta)
		return

	# 点按 A / Space：沿瓷铃铛朝向 360° 注入水母推进速度（初帧直接 return，不被同帧张伞刹车吃掉）
	if just_jump and can_use_energy:
		if _spend_energy(jelly_cost):
			var thrust_world: Vector3 = (screen_right * _zero_g_aim_dir.x + screen_up * _zero_g_aim_dir.y).normalized()
			velocity = thrust_world * jelly_boost
			_jelly_pulse_timer = 0.18
			current_state = MoveState.JELLY
			if _jelly_ring != null:
				_jelly_ring.visible = true
			state_feedback.emit("0g 水母推进！按住 A 张伞刹车 · 松开远滑", Color(0.54, 0.92, 0.96))
			return

	# 持续按住 A / Space（非推进初帧）：张开伞灯兜风快刹车（0 耗蓝防止失重刹不住）
	if holding_jump:
		_jelly_pulse_timer = 0.0
		current_state = MoveState.GLIDE
		velocity = velocity.move_toward(Vector3.ZERO, ZERO_G_AIR_BRAKE_DECEL * delta)
		return

	# 松开 A / Space：收拢伞灯，极低阻力远滑（低速时仍允许轻推方向键微漂）
	current_state = MoveState.JELLY if _jelly_pulse_timer > 0.0 else MoveState.ZERO_G_DRIFT
	if aim_world.length_squared() > 0.01 and velocity.length() <= zero_g_drift_speed:
		var target_vel: Vector3 = aim_world.normalized() * zero_g_drift_speed
		velocity = velocity.move_toward(target_vel, zero_g_accel * delta)
	else:
		velocity = velocity.move_toward(Vector3.ZERO, ZERO_G_AIR_COAST_DECEL * delta)


func _process_gravity_normal(
	delta: float,
	move_x: float,
	local_up: Vector3,
	local_right: Vector3,
	just_jump: bool,
	holding_jump: bool,
	released_jump: bool
) -> void:
	_apply_collider_mode(false)
	var v_right: float = velocity.dot(local_right)
	var v_up: float = velocity.dot(local_up)

	var accel: float = ground_accel if is_on_floor() else air_accel
	var decel: float = ground_decel if is_on_floor() else air_decel
	if absf(move_x) > 0.05:
		v_right = move_toward(v_right, move_x * run_speed, accel * delta)
	else:
		v_right = move_toward(v_right, 0.0, decel * delta)

	# 跳跃（沿 local_up 跳向圆心！）
	var jumped_now: bool = false
	if _jump_buffer_timer > 0.0 and _coyote_timer > 0.0:
		v_up = jump_speed
		_coyote_timer = 0.0
		_jump_buffer_timer = 0.0
		floor_snap_length = 0.0
		jumped_now = true
		current_state = MoveState.NORMAL

	# 松键变高跳
	if released_jump and v_up > 4.5:
		v_up *= 0.54

	# 空中再按 A/Space：水母上冲
	var is_gliding: bool = false
	if not is_on_floor() and not jumped_now and just_jump and has_energy_available():
		if _spend_energy(jelly_cost):
			v_up = maxf(v_up * 0.25, jelly_boost)
			_jelly_pulse_timer = 0.18
			current_state = MoveState.JELLY
			if _jelly_ring != null:
				_jelly_ring.visible = true
				_jelly_ring.scale = Vector3.ONE * 0.7

	# 下落按住 A/Space：开伞漂浮（只减缓下落速度，不免除径向重力）
	if not is_on_floor() and holding_jump and v_up < 0.0 and _jelly_pulse_timer <= 0.0 and has_energy_available():
		if _spend_energy(glide_drain * delta) and not energy_exhausted:
			is_gliding = true
			current_state = MoveState.GLIDE
			v_up = maxf(v_up - current_gravity_strength * 0.35 * delta, -glide_max_fall)

	if not is_gliding:
		v_up = maxf(v_up - current_gravity_strength * delta, -26.0)
		if _jelly_pulse_timer > 0.0:
			current_state = MoveState.JELLY
		else:
			current_state = MoveState.NORMAL

	velocity = local_right * v_right + local_up * v_up


func _process_bell_tuck(delta: float, local_up: Vector3, local_right: Vector3) -> void:
	var v_right: float = move_toward(velocity.dot(local_right), 0.0, 48.0 * delta)
	var v_up: float = velocity.dot(local_up)
	if not is_on_floor():
		var mult: float = 0.14 if _parry_window_timer > 0.0 else 0.68
		var cap: float = -1.6 if _parry_window_timer > 0.0 else -14.0
		v_up = maxf(v_up - current_gravity_strength * mult * delta, cap)
	else:
		v_up = 0.0
	velocity = local_right * v_right + local_up * v_up


func _exit_bell_tuck() -> void:
	if current_state == MoveState.BELL_TUCK:
		current_state = MoveState.NORMAL
	_apply_collider_mode(false)
	_wobble_time = 0.0


func _enter_iron_ball() -> void:
	current_state = MoveState.IRON_BALL
	_jelly_pulse_timer = 0.0
	_jump_buffer_timer = 0.0
	_apply_collider_mode(true)
	state_feedback.emit("黑铁球重态！（B / F 变重 · 滚动中按 LB 弹反）", Color(0.84, 0.88, 0.94))


func _exit_iron_ball() -> void:
	current_state = MoveState.NORMAL
	_apply_collider_mode(false)
	_wobble_time = 0.0


func _process_iron_ball(delta: float, move_x: float, local_up: Vector3, local_right: Vector3) -> void:
	if is_on_floor():
		var n: Vector3 = get_floor_normal()
		var tangent := Vector3(n.y, -n.x, 0.0)
		if tangent.length_squared() > 0.001:
			tangent = tangent.normalized()
			var slope_pull: float = current_gravity_dir.dot(tangent) * current_gravity_strength * 1.45
			if absf(tangent.dot(local_up)) > 0.12:
				velocity += tangent * slope_pull * delta
			else:
				var vr: float = move_toward(velocity.dot(local_right), 0.0, 12.0 * delta)
				var vu: float = velocity.dot(local_up)
				velocity = local_right * vr + local_up * vu
				if absf(vr) < 1.2 and absf(move_x) > 0.1:
					_wobble_time += delta * 18.0
				else:
					_wobble_time = 0.0
		velocity += current_gravity_dir * current_gravity_strength * 0.25 * delta
	else:
		_wobble_time = 0.0
		velocity += current_gravity_dir * current_gravity_strength * iron_fall_mult * delta
		if velocity.length() > 32.0:
			velocity = velocity.normalized() * 32.0


func _start_dash(aim_world: Vector3, local_right: Vector3) -> void:
	if not _spend_energy(dash_cost):
		return
	var dir: Vector3 = aim_world.normalized() if aim_world.length_squared() > 0.04 else (local_right * facing)
	_dash_dir = dir
	_dash_timer = dash_duration
	_dash_cooldown = 0.38
	if not is_in_zero_g and not is_on_floor():
		_air_dash_available = false
	current_state = MoveState.DASH
	floor_snap_length = 0.0
	if is_in_zero_g:
		state_feedback.emit("0g 360° 喷气推进！", Color(0.46, 0.94, 0.96))


func _handle_chime_input() -> void:
	var holding_chime: bool = Input.is_action_pressed(&"chime")
	var just_chime: bool = Input.is_action_just_pressed(&"chime") or (holding_chime and not _chime_was_pressed)
	_chime_was_pressed = holding_chime
	if just_chime:
		is_chiming = true
		_chime_timer = 2.4
		_chime_ring_progress = 0.0
		state_feedback.emit("敲钟共鸣（Y/K · 0 耗能 · LB 可立刻掐停）", Color(1.0, 0.84, 0.34))


## D-62：径向重力原型中的 X / J 三向红围巾鞭击视觉反馈（0 耗能，力竭可用）
func _perform_whip_visual(raw_aim: Vector2, screen_right: Vector3, screen_up: Vector3) -> void:
	_attack_cooldown = 0.28
	var slash_dir: Vector3 = screen_right * (facing if absf(facing) > 0.05 else 1.0)
	var mode_tag: String = "平抽"
	if Input.is_action_pressed(&"move_up") or raw_aim.y > 0.5:
		slash_dir = screen_up
		mode_tag = "上挑"
	elif (Input.is_action_pressed(&"move_down") or raw_aim.y < -0.5) and not is_in_zero_g and not is_on_floor():
		slash_dir = -screen_up
		mode_tag = "下劈"
	var parent_node: Node = get_parent()
	if parent_node != null:
		var pivot := Node3D.new()
		pivot.top_level = true
		parent_node.add_child(pivot)
		pivot.global_position = Vector3(global_position.x, global_position.y, 0.35)
		pivot.rotation = Vector3(0.0, 0.0, atan2(slash_dir.y, slash_dir.x))
		var mat_red := StandardMaterial3D.new()
		mat_red.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat_red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat_red.albedo_color = Color(0.96, 0.30, 0.20, 0.92)
		var mat_gold := StandardMaterial3D.new()
		mat_gold.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat_gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat_gold.albedo_color = Color(1.0, 0.88, 0.34, 0.96)
		var seg_box := BoxMesh.new()
		seg_box.size = Vector3(0.22, 0.44, 0.06)
		var edge_box := BoxMesh.new()
		edge_box.size = Vector3(0.09, 0.46, 0.08)
		for i in range(7):
			var t: float = float(i) / 6.0
			var ang: float = lerpf(-0.92, 0.92, t)
			var w: float = sin(t * PI) * 0.85 + 0.25
			var seg := MeshInstance3D.new()
			seg.mesh = seg_box
			seg.set_surface_override_material(0, mat_red)
			seg.position = Vector3(cos(ang) * 1.55, sin(ang) * 1.55, 0.0)
			seg.rotation = Vector3(0.0, 0.0, ang)
			seg.scale = Vector3(w, 1.0, 1.0)
			pivot.add_child(seg)
			var edge := MeshInstance3D.new()
			edge.mesh = edge_box
			edge.set_surface_override_material(0, mat_gold)
			edge.position = Vector3(cos(ang) * 1.68, sin(ang) * 1.68, 0.02)
			edge.rotation = Vector3(0.0, 0.0, ang)
			edge.scale = Vector3(w, 1.0, 1.0)
			pivot.add_child(edge)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(pivot, "scale", Vector3(1.22, 1.12, 1.0), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(mat_red, "albedo_color:a", 0.0, 0.16)
		tw.tween_property(mat_gold, "albedo_color:a", 0.0, 0.16)
		tw.chain().tween_callback(pivot.queue_free)
	state_feedback.emit("红围巾鞭击·%s（X/J · 0 耗能）" % mode_tag, Color(0.96, 0.48, 0.30))


func stop_chime(by_mute: bool) -> void:
	if not is_chiming:
		return
	is_chiming = false
	_chime_timer = 0.0
	if by_mute:
		state_feedback.emit("哑钟掐停！", Color(0.96, 0.78, 0.34))


## D-35 / D-36 / D-78：未力竭时静止按百分比回能；一旦进入力竭态，无论是否移动/漂浮均立刻自动按百分比回满至 100%
func _handle_energy_regen(delta: float, move_x: float, raw_aim: Vector2) -> void:
	var has_move_input: bool = absf(move_x) > 0.05 or (is_in_zero_g and raw_aim.length_squared() > 0.0025)
	var grounded_ok: bool = is_in_zero_g or is_on_floor()
	var is_stationary: bool = (
		not has_move_input
		and grounded_ok
		and velocity.length() <= 0.2
		and (current_state == MoveState.NORMAL or current_state == MoveState.ZERO_G_DRIFT)
		and _dash_timer <= 0.0
	)

	var can_regen: bool = energy_exhausted or (_energy_regen_delay <= 0.0 and is_stationary)
	if can_regen and (normal_energy < max_normal_energy or energy_exhausted):
		is_regenerating = true
		var rate: float = maxf(1.0, max_normal_energy) / maxf(0.15, base_regen_duration * regen_duration_multiplier)
		normal_energy = minf(max_normal_energy, normal_energy + rate * delta)
		if normal_energy >= max_normal_energy - 0.01:
			normal_energy = max_normal_energy
			is_regenerating = false
			if energy_exhausted:
				energy_exhausted = false
				state_feedback.emit("能量已回满 100%！技能恢复", Color(0.42, 0.94, 0.88))
	else:
		is_regenerating = false


func has_energy_available() -> bool:
	return not energy_exhausted and normal_energy > 0.001


func _enter_exhausted_state() -> void:
	energy_exhausted = true
	_parry_window_timer = 0.0
	_dash_timer = 0.0
	state_feedback.emit("能量力竭！自动回满 100% 后恢复技能", Color(0.95, 0.42, 0.36))


func _spend_energy(cost: float) -> bool:
	if energy_exhausted:
		return false
	if cost <= 0.0:
		return true
	if normal_energy <= 0.001:
		normal_energy = 0.0
		_enter_exhausted_state()
		return false
	_energy_regen_delay = 0.25
	normal_energy = maxf(0.0, normal_energy - cost)
	if normal_energy <= 0.001:
		normal_energy = 0.0
		_enter_exhausted_state()
	return true


func _apply_collider_mode(use_iron_ball: bool) -> void:
	if _normal_col != null:
		_normal_col.disabled = use_iron_ball
	if _iron_col != null:
		_iron_col.disabled = not use_iron_ball


func teleport_to(pos: Vector3, reset_vel: bool = true) -> void:
	global_position = Vector3(pos.x, pos.y, 0.0)
	if reset_vel:
		velocity = Vector3.ZERO
	_dash_timer = 0.0
	_jump_buffer_timer = 0.0
	_coyote_timer = 0.0
	_sample_local_gravity()
	if not is_in_zero_g and current_gravity_dir.length_squared() > 0.001:
		var lup: Vector3 = -current_gravity_dir.normalized()
		rotation.z = atan2(-lup.x, lup.y)
		up_direction = lup
		_last_local_up = lup
	stats_changed.emit()


func reset_player(start_pos: Vector3) -> void:
	normal_energy = max_normal_energy
	energy_exhausted = false
	is_regenerating = false
	_energy_regen_delay = 0.0
	_parry_window_timer = 0.0
	_dash_was_pressed = false
	_iron_ball_was_pressed = false
	_tuck_was_pressed = false
	_jump_was_pressed = false
	_chime_was_pressed = false
	_attack_was_pressed = false
	_attack_cooldown = 0.0
	_zero_g_aim_dir = ZERO_G_UP
	if _normal_rig != null:
		_normal_rig.rotation.z = 0.0
	current_state = MoveState.NORMAL
	_apply_collider_mode(false)
	stop_chime(false)
	teleport_to(start_pos, true)


func get_state_label_text() -> String:
	var label_text: String = ""
	match current_state:
		MoveState.GLIDE:
			label_text = "0g 张伞刹车（松开 A 滑行）" if is_in_zero_g else "开伞漂浮（耗能）"
		MoveState.JELLY:
			label_text = "水母上冲"
		MoveState.BELL_TUCK:
			label_text = "缩钟 · 弹反窗" if _parry_window_timer > 0.0 else "缩钟防御（轻态）"
		MoveState.IRON_BALL:
			label_text = "黑铁球 · 弹反窗" if _parry_window_timer > 0.0 else "黑铁球重态"
		MoveState.DASH:
			if _parry_window_timer > 0.0:
				label_text = "缩钟弹反冲刺"
			else:
				label_text = "0g 喷气推进" if is_in_zero_g else "屏幕对齐冲刺"
		MoveState.ZERO_G_DRIFT:
			label_text = "0g 自由漂浮" if velocity.length() > 0.2 else "0g 悬停静止"
		_:
			if is_chiming:
				label_text = "敲钟中（0 耗能）"
			elif not is_on_floor():
				label_text = "滞空"
			elif velocity.length() > 0.45:
				label_text = "奔跑"
			else:
				label_text = "待机"
	if energy_exhausted:
		label_text += " · 力竭自动回满中"
	elif is_regenerating:
		label_text += " · 静止回能中"
	return label_text


func _update_visuals(delta: float) -> void:
	# D-55 / D-57 / D-59：仅 IRON_BALL 显示黑铁球；纯 LB 缩钟(BELL_TUCK)绝不变球，改为普通身躯缩进瓷铃铛！
	var show_iron_rig: bool = current_state == MoveState.IRON_BALL
	var is_tuck_only: bool = current_state == MoveState.BELL_TUCK
	var in_parry_tuck: bool = _parry_window_timer > 0.0 and (show_iron_rig or is_tuck_only)
	var dash_parry_glow: bool = (current_state == MoveState.DASH) and _parry_window_timer > 0.0
	if _normal_rig != null:
		_normal_rig.visible = not show_iron_rig
	if _iron_ball_root != null:
		_iron_ball_root.visible = show_iron_rig

	# 钟罩金缮腰环直接显示能量状态（身体即 UI！弹反窗或缩钟弹反冲刺时亮金）
	if _waist_ring_mat != null:
		if in_parry_tuck or dash_parry_glow:
			_waist_ring_mat.emission = Color(1.0, 0.90, 0.28)
			_waist_ring_mat.emission_energy_multiplier = 3.2
		elif energy_exhausted:
			_waist_ring_mat.emission = Color(0.95, 0.30, 0.24)
			_waist_ring_mat.emission_energy_multiplier = 0.8 + 0.5 * absf(sin(_anim_time * 9.0))
		elif is_regenerating:
			_waist_ring_mat.emission = Color(0.45, 0.96, 1.0)
			_waist_ring_mat.emission_energy_multiplier = 1.9
		else:
			var pct: float = normal_energy / maxf(1.0, max_normal_energy)
			_waist_ring_mat.emission = Color(0.32, 0.86, 0.90).lerp(Color(1.0, 0.82, 0.28), pct * 0.4)
			_waist_ring_mat.emission_energy_multiplier = 0.4 + pct * 1.1

	# 摆锤单眸永远朝向真实重力方向并在运动时微摆
	if _pendulum_pivot != null:
		var sway: float = 0.0
		if is_in_zero_g:
			sway = sin(_anim_time * 2.2) * 0.24
		else:
			var speed_hint: float = clampf(velocity.length() / 10.0, 0.0, 1.0)
			sway = sin(_anim_time * 10.0) * 0.14 * speed_hint
		_pendulum_pivot.rotation.z = sway
		_pendulum_pivot.position.x = facing * 0.05

	# 围巾开伞张翼 / 奔跑轻飘
	if _scarf_wing_l != null and _scarf_wing_r != null:
		if current_state == MoveState.GLIDE:
			_scarf_wing_l.rotation.z = deg_to_rad(28.0)
			_scarf_wing_r.rotation.z = deg_to_rad(-28.0)
			_scarf_wing_l.scale = Vector3(1.55, 1.1, 1.2)
			_scarf_wing_r.scale = Vector3(1.55, 1.1, 1.2)
		elif current_state == MoveState.JELLY:
			_scarf_wing_l.rotation.z = deg_to_rad(-34.0)
			_scarf_wing_r.rotation.z = deg_to_rad(34.0)
			_scarf_wing_l.scale = Vector3(1.35, 1.2, 1.1)
			_scarf_wing_r.scale = Vector3(1.35, 1.2, 1.1)
		else:
			var flutter: float = sin(_anim_time * (8.0 if velocity.length() > 0.6 else 2.5)) * 12.0
			_scarf_wing_l.rotation.z = deg_to_rad(-18.0 + flutter)
			_scarf_wing_r.rotation.z = deg_to_rad(18.0 - flutter)
			_scarf_wing_l.scale = Vector3.ONE
			_scarf_wing_r.scale = Vector3.ONE

	# 缩钟压低护身 + 开伞张灯 + 0.0g 下瓷铃铛平滑朝向摇杆（UP=0, RIGHT=-PI/2, LEFT=+PI/2, DOWN=PI）；有重力平滑立正
	if _bell_head != null:
		var target_bell_scale: Vector3 = Vector3(1.42, 0.76, 1.42) if current_state == MoveState.GLIDE else Vector3.ONE
		_bell_head.scale = _bell_head.scale.lerp(target_bell_scale, minf(1.0, delta * 18.0))
	if _normal_rig != null:
		var target_scale_y: float = 0.72 if is_tuck_only else (0.78 if dash_parry_glow else 1.0)
		_normal_rig.scale.y = move_toward(_normal_rig.scale.y, target_scale_y, delta * 9.0)
		var target_rig_rot: float = 0.0
		if is_in_zero_g and (current_state == MoveState.NORMAL or current_state == MoveState.ZERO_G_DRIFT or current_state == MoveState.JELLY or current_state == MoveState.GLIDE):
			target_rig_rot = atan2(-_zero_g_aim_dir.x, _zero_g_aim_dir.y)
		_normal_rig.rotation.z = lerp_angle(_normal_rig.rotation.z, target_rig_rot, minf(1.0, delta * 18.0))
	var hide_limbs_in_tuck: bool = is_tuck_only and in_parry_tuck
	if _left_leg != null:
		_left_leg.visible = not hide_limbs_in_tuck
	if _right_leg != null:
		_right_leg.visible = not hide_limbs_in_tuck
	if _scarf_root != null:
		_scarf_root.visible = not hide_limbs_in_tuck

	# 黑铁球滑稽微晃 + D-55 弹反窗内缩藏进铃铛、窗后掉出滚动
	if _iron_wobble_pivot != null:
		var target_ball_scale: Vector3 = Vector3(0.14, 0.14, 0.14) if in_parry_tuck else Vector3.ONE
		var target_ball_y: float = 0.22 if in_parry_tuck else 0.0
		_iron_wobble_pivot.scale = _iron_wobble_pivot.scale.lerp(target_ball_scale, minf(1.0, delta * 26.0))
		_iron_wobble_pivot.position.y = lerpf(_iron_wobble_pivot.position.y, target_ball_y, minf(1.0, delta * 26.0))
		_iron_wobble_pivot.visible = (not in_parry_tuck) or _iron_wobble_pivot.scale.x > 0.26
		if _wobble_time > 0.0:
			_iron_wobble_pivot.rotation.z = sin(_wobble_time) * 0.16
		elif current_state == MoveState.IRON_BALL:
			var roll_spd: float = velocity.dot(_visual_root.global_transform.basis.x) if _visual_root != null else velocity.x
			_iron_wobble_pivot.rotation.z -= roll_spd * 1.55 * delta
	if _iron_bell_cap != null:
		var target_cap_y: float = -0.04 if in_parry_tuck else 0.36
		var target_cap_scale: Vector3 = Vector3(1.24, 1.18, 1.24) if in_parry_tuck else Vector3.ONE
		_iron_bell_cap.position.y = lerpf(_iron_bell_cap.position.y, target_cap_y, minf(1.0, delta * 24.0))
		_iron_bell_cap.scale = _iron_bell_cap.scale.lerp(target_cap_scale, minf(1.0, delta * 24.0))
		var cap_tilt: float = 0.0 if in_parry_tuck else (sin(_wobble_time) * 0.12 if _wobble_time > 0.0 else 0.0)
		_iron_bell_cap.rotation.z = lerp_angle(_iron_bell_cap.rotation.z, cap_tilt, minf(1.0, delta * 16.0))

	# 双腿迈步摆动
	if _left_leg != null and _right_leg != null:
		if not is_in_zero_g and is_on_floor() and velocity.length() > 0.6:
			var stride: float = sin(_anim_time * 16.0) * 0.42
			_left_leg.rotation.z = stride
			_right_leg.rotation.z = -stride
		else:
			_left_leg.rotation.z = move_toward(_left_leg.rotation.z, 0.0, delta * 8.0)
			_right_leg.rotation.z = move_toward(_right_leg.rotation.z, 0.0, delta * 8.0)

	# 特效环淡出与扩散
	if _parry_ring != null:
		_parry_ring.visible = _parry_window_timer > 0.0
		if _parry_ring.visible:
			var s: float = 1.0 + (0.25 - _parry_window_timer) * 1.4
			_parry_ring.scale = Vector3(s, s, s)

	if _jelly_ring != null:
		_jelly_ring.visible = _jelly_pulse_timer > 0.0
		if _jelly_ring.visible:
			var jp: float = clampf((0.18 - _jelly_pulse_timer) / 0.18, 0.0, 1.0)
			var js: float = 0.7 + (0.18 - _jelly_pulse_timer) * 4.5
			if is_in_zero_g:
				# D-76：0.0g 下水母光环沿铃铛反方向垂直展开并向后喷射
				var back_dir := Vector3(-_zero_g_aim_dir.x, -_zero_g_aim_dir.y, 0.0).normalized()
				var align_z: float = atan2(-_zero_g_aim_dir.x, _zero_g_aim_dir.y)
				_jelly_ring.position = back_dir * lerpf(0.42, 0.92, jp)
				_jelly_ring.basis = Basis(Vector3.BACK, align_z) * Basis(Vector3.RIGHT, PI * 0.5)
				_jelly_ring.scale = Vector3(js, 1.0, 0.42 * js)
			else:
				_jelly_ring.position = Vector3.ZERO
				_jelly_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
				_jelly_ring.scale = Vector3(js, js, js)

	if _chime_ring != null and _chime_ring_2 != null:
		_chime_ring.visible = is_chiming
		_chime_ring_2.visible = is_chiming
		if is_chiming:
			var p1: float = fmod(_chime_ring_progress * 1.4, 1.0)
			var p2: float = fmod(_chime_ring_progress * 1.4 + 0.5, 1.0)
			var sc1: float = 0.8 + p1 * 5.2
			var sc2: float = 0.8 + p2 * 5.2
			_chime_ring.scale = Vector3(sc1, sc1, sc1)
			_chime_ring_2.scale = Vector3(sc2, sc2, sc2)

	if _jet_cone != null:
		_jet_cone.visible = _dash_timer > 0.0
		if _jet_cone.visible and _dash_dir.length_squared() > 0.01:
			var local_dir: Vector3 = _dash_dir.rotated(Vector3.BACK, -rotation.z)
			_jet_cone.position = -local_dir.normalized() * 0.58
			_jet_cone.rotation.z = atan2(local_dir.y, local_dir.x) - PI * 0.5
