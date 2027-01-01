class_name BossClaw
extends CharacterBody3D

## W-2 Boss「扭蛋顽童 · 娃娃箱长」（天穹双爪夹宝机原型）
## 独立老物件人设（严禁继承 TestEnemy）：
## - 圆滚滚薄荷绿瓷壳 × 黄铜宽腹机身（透明玻璃肚子里装着 7 颗会晃荡的彩球！）
## - 头顶「金皇冠钩环」（友军青蓝巨爪光柱锁定时亮金闪烁，一眼懂“抓这里！”）
## - 歪戴的港务小鸭舌帽 + 发光投币宽嘴笑 + 两只短黄铜钳手 + 底部两只橡胶万向滚轮
##
## 血量与双阶段：80 HP = 40 (P1 碧港试抓) + 40 (P2 绯红双爪狂欢)
## 招式与反制：
## 1) 指挥赤红敌爪抓你（通知舞台控制器开启红爪预警，B+LB 可弹飞卡壳 2.2s 并震晕本体！）
## 2) 抛射彩球铁弹（EnemyProjectile，can_swallow = true，LB 0 耗吞弹真时停反吐轰出 4 HP！）
## 3) 滚筒突进（轻型攻击 attack_weight = &"light"，LB 0 耗轻弹反当场震晕 2.6s 更好抓！）
## 4) 平时巡逻晃悠（X/J 正常打本体 2 HP；被青爪拎上 12m 高空期间，空中 X/J 狂踹每刀 3 HP！）

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal phase_changed(new_phase: int)
signal red_claw_commanded(phase_val: int)
signal projectile_spawned(proj: EnemyProjectile)
signal boss_feedback(message: String, accent_color: Color)
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)
signal defeated_signal

enum BossState {
	DORMANT,
	PATROL,
	SUMMON_RED_CLAW,
	TOSS_TELEGRAPH,
	TOSS_FIRE,
	ROLLER_TELEGRAPH,
	ROLLER_CHARGE,
	STUNNED,
	CLAW_CARRIED,
	CHUTE_FALLING,
	CHUTE_POPOUT,
	PHASE_TRANSITION,
	DEFEATED,
}

const MAX_HP: int = 80
const PHASE_2_THRESHOLD: int = 40
const ARENA_PATROL_MIN_X: float = -9.6
const ARENA_PATROL_MAX_X: float = 9.6
const HALL_MIN_X: float = -13.6
const HALL_MAX_X: float = 13.6
const HIT_CENTER_OFFSET_Y: float = 1.25
const HIT_HALF_EXTENTS := Vector2(1.22, 1.32)
const CROWN_HOOK_OFFSET_Y: float = 2.75

const NORMAL_WHIP_DAMAGE: int = 2
const CARRIED_WHIP_DAMAGE: int = 3
const SWALLOW_SHOT_DAMAGE: int = 4
const CHUTE_SLAM_DAMAGE: int = 14

const PATROL_SPEED_P1: float = 4.6
const PATROL_SPEED_P2: float = 6.2
const ROLLER_TELEGRAPH_P1: float = 0.65
const ROLLER_TELEGRAPH_P2: float = 0.52
const ROLLER_SPEED_P1: float = 15.5
const ROLLER_SPEED_P2: float = 18.5
const TOSS_TELEGRAPH_DUR: float = 0.48
const TOSS_INTERVAL: float = 0.28

const MOVE_CYCLE: Array[StringName] = [
	&"TOSS_GACHAPON",
	&"SUMMON_RED_CLAW",
	&"ROLLER_CHARGE",
	&"TOSS_GACHAPON",
	&"SUMMON_RED_CLAW",
	&"ROLLER_CHARGE",
]

@export var arena_gravity: float = 32.0

var audio_chime: AudioChime = null

# 鸭子类型兼容字段（供 eevo_player.gd 读取，严禁更名！）
var hp: int = MAX_HP
var max_hp: int = MAX_HP
var phase: int = 1
var is_defeated: bool = false
var permanently_defeated: bool = false
var is_grabbed: bool = false
var is_flung: bool = false
var stun_timer: float = 0.0
var is_telegraphing: bool = false
var is_parryable: bool = false
var attack_weight: StringName = &"light"

# 爪机专属状态与统计（方便 HUD 与冒烟测试校验）
var state: BossState = BossState.DORMANT
var is_claw_carried: bool = false
var is_crown_locked: bool = false
var last_damage_dealt: int = 0
var carried_kicks_taken: int = 0
var chute_slams_taken: int = 0
var red_claw_commands_sent: int = 0
var gachapon_shots_fired: int = 0
var roller_charges_started: int = 0

var _player_ref: Node3D = null
var _home_pos := Vector3(5.8, 0.0, 0.0)
var _facing: float = -1.0
var _state_timer: float = 0.0
var _next_move_idx: int = 0
var _hurt_cooldown: float = 0.0
var _hurt_flash_timer: float = 0.0
var _toss_left: int = 0
var _toss_cd: float = 0.0
var _popout_vel := Vector3.ZERO
var _anim_time: float = 0.0
var _defeat_escort_active: bool = false

# 纯几何视觉部件引用
var _visual_root: Node3D
var _body_pivot: Node3D
var _crown_ring_mat: StandardMaterial3D
var _shell_mat: StandardMaterial3D
var _cap_mat: StandardMaterial3D
var _arm_l: Node3D
var _arm_r: Node3D
var _wheel_l: Node3D
var _wheel_r: Node3D
var _belly_balls: Array[Node3D] = []
var _belly_base_pos: Array[Vector3] = []
var _stun_stars: Node3D
var _warn_ring: MeshInstance3D
var _status_label: Label3D
var _sys_font: SystemFont


func _ready() -> void:
	add_to_group(&"enemies")
	axis_lock_linear_z = true
	floor_max_angle = deg_to_rad(50.0)
	_home_pos = Vector3(global_position.x, 0.0, 0.0)
	global_position.z = 0.0
	_init_font()
	_build_collider()
	_build_visuals()
	_apply_phase_visuals()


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


## 构建 Boss 实体碰撞胶囊（被夹起/抛落熔槽时临时切无阻挡防穿墙）
func _build_collider() -> void:
	var col := CollisionShape3D.new()
	col.name = "BodyCollider"
	var box := BoxShape3D.new()
	box.size = Vector3(2.15, 2.35, 1.8)
	col.shape = box
	col.position = Vector3(0.0, 1.18, 0.0)
	add_child(col)
	# 只碰撞第 1 层实体墙/地面，不被玩家专用的半空钢制跳台挡路
	collision_mask = 1


## 搭建圆滚滚薄荷绿毛绒铁壳娃娃箱长 + 玻璃肚彩球 + 头顶金皇冠钩环
func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	_visual_root.add_child(_body_pivot)

	# 薄荷绿瓷壳材质（带温和光泽，一眼和灰暗背景拉开反差）
	_shell_mat = StandardMaterial3D.new()
	_shell_mat.albedo_color = Color(0.28, 0.78, 0.68)
	_shell_mat.roughness = 0.34
	_shell_mat.metallic = 0.22

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.90, 0.70, 0.30)
	brass_mat.metallic = 0.80
	brass_mat.roughness = 0.28

	var glass_mat := StandardMaterial3D.new()
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.albedo_color = Color(0.84, 0.96, 1.0, 0.30)
	glass_mat.roughness = 0.10
	glass_mat.metallic = 0.12

	var rubber_mat := StandardMaterial3D.new()
	rubber_mat.albedo_color = Color(0.14, 0.16, 0.20)
	rubber_mat.roughness = 0.86

	_cap_mat = StandardMaterial3D.new()
	_cap_mat.albedo_color = Color(0.18, 0.44, 0.68)
	_cap_mat.roughness = 0.45

	# 主体圆鼓鼓机身（上半瓷壳 + 上下黄铜腰箍）
	var torso := MeshInstance3D.new()
	var t_mesh := SphereMesh.new()
	t_mesh.radius = 1.18
	t_mesh.height = 2.20
	t_mesh.radial_segments = 24
	t_mesh.rings = 14
	torso.mesh = t_mesh
	torso.position = Vector3(0.0, 1.24, -0.08)
	torso.scale = Vector3(1.06, 0.96, 0.90)
	torso.set_surface_override_material(0, _shell_mat)
	_body_pivot.add_child(torso)

	# 透明玻璃圆肚窗（能看见 7 颗晃荡的彩球！）
	var belly_glass := MeshInstance3D.new()
	var g_mesh := SphereMesh.new()
	g_mesh.radius = 0.84
	g_mesh.height = 1.62
	belly_glass.mesh = g_mesh
	belly_glass.position = Vector3(0.0, 1.12, 0.36)
	belly_glass.scale = Vector3(1.05, 0.88, 0.72)
	belly_glass.set_surface_override_material(0, glass_mat)
	_body_pivot.add_child(belly_glass)

	# 黄铜肚窗边框环
	var belly_rim := MeshInstance3D.new()
	var br_mesh := TorusMesh.new()
	br_mesh.inner_radius = 0.78
	br_mesh.outer_radius = 0.90
	belly_rim.mesh = br_mesh
	belly_rim.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	belly_rim.position = Vector3(0.0, 1.12, 0.54)
	belly_rim.scale = Vector3(1.06, 1.0, 0.88)
	belly_rim.set_surface_override_material(0, brass_mat)
	_body_pivot.add_child(belly_rim)

	# 肚皮里 7 颗彩色小扭蛋球
	var ball_colors: Array[Color] = [
		Color(1.0, 0.38, 0.34),
		Color(1.0, 0.84, 0.24),
		Color(0.36, 0.88, 1.0),
		Color(1.0, 0.54, 0.80),
		Color(0.46, 0.96, 0.56),
		Color(1.0, 0.62, 0.22),
		Color(0.76, 0.56, 1.0),
	]
	var ball_offsets: Array[Vector3] = [
		Vector3(-0.42, 0.82, 0.44),
		Vector3(0.02, 0.76, 0.52),
		Vector3(0.44, 0.84, 0.42),
		Vector3(-0.28, 1.12, 0.48),
		Vector3(0.24, 1.10, 0.46),
		Vector3(-0.04, 1.38, 0.42),
		Vector3(0.32, 1.34, 0.34),
	]
	var small_sph := SphereMesh.new()
	small_sph.radius = 0.21
	small_sph.height = 0.42
	for i in range(ball_colors.size()):
		var b := MeshInstance3D.new()
		b.mesh = small_sph
		var bm := StandardMaterial3D.new()
		bm.albedo_color = ball_colors[i]
		bm.emission_enabled = true
		bm.emission = ball_colors[i]
		bm.emission_energy_multiplier = 0.55
		bm.roughness = 0.25
		b.set_surface_override_material(0, bm)
		b.position = ball_offsets[i]
		_body_pivot.add_child(b)
		_belly_balls.append(b)
		_belly_base_pos.append(ball_offsets[i])

	# 咧嘴发光投币宽缝笑脸 + 两颗圆亮眼睛
	var slot_mat := StandardMaterial3D.new()
	slot_mat.albedo_color = Color(1.0, 0.90, 0.36)
	slot_mat.emission_enabled = true
	slot_mat.emission = Color(1.0, 0.82, 0.24)
	slot_mat.emission_energy_multiplier = 2.0

	var mouth := MeshInstance3D.new()
	var m_box := BoxMesh.new()
	m_box.size = Vector3(0.92, 0.14, 0.14)
	mouth.mesh = m_box
	mouth.position = Vector3(0.0, 1.72, 0.96)
	mouth.set_surface_override_material(0, slot_mat)
	_body_pivot.add_child(mouth)

	var eye_sph := SphereMesh.new()
	eye_sph.radius = 0.13
	eye_sph.height = 0.26
	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = Color(0.10, 0.12, 0.16)
	eye_mat.emission_enabled = true
	eye_mat.emission = Color(1.0, 0.96, 0.72)
	eye_mat.emission_energy_multiplier = 1.4
	for ex in [-0.36, 0.36]:
		var eye := MeshInstance3D.new()
		eye.mesh = eye_sph
		eye.position = Vector3(ex, 1.98, 0.92)
		eye.set_surface_override_material(0, eye_mat)
		_body_pivot.add_child(eye)

	# 歪戴的港务小鸭舌帽
	var cap_root := Node3D.new()
	cap_root.position = Vector3(-0.18, 2.18, 0.08)
	cap_root.rotation = Vector3(0.0, 0.0, 0.18)
	_body_pivot.add_child(cap_root)

	var cap_dome := MeshInstance3D.new()
	var cd := CylinderMesh.new()
	cd.top_radius = 0.56
	cd.bottom_radius = 0.72
	cd.height = 0.28
	cap_dome.mesh = cd
	cap_dome.set_surface_override_material(0, _cap_mat)
	cap_root.add_child(cap_dome)

	var cap_brim := MeshInstance3D.new()
	var cb := BoxMesh.new()
	cb.size = Vector3(0.92, 0.08, 0.65)
	cap_brim.mesh = cb
	cap_brim.position = Vector3(0.42, -0.10, 0.36)
	cap_brim.rotation = Vector3(0.12, -0.35, 0.0)
	cap_brim.set_surface_override_material(0, brass_mat)
	cap_root.add_child(cap_brim)

	# 头顶金皇冠钩环（抓娃娃机核心视觉锚点！）
	var crown_base := MeshInstance3D.new()
	var cr_cyl := CylinderMesh.new()
	cr_cyl.top_radius = 0.34
	cr_cyl.bottom_radius = 0.44
	cr_cyl.height = 0.26
	crown_base.mesh = cr_cyl
	crown_base.position = Vector3(0.0, 2.38, 0.0)
	crown_base.set_surface_override_material(0, brass_mat)
	_body_pivot.add_child(crown_base)

	_crown_ring_mat = StandardMaterial3D.new()
	_crown_ring_mat.albedo_color = Color(1.0, 0.86, 0.28)
	_crown_ring_mat.metallic = 0.86
	_crown_ring_mat.roughness = 0.20
	_crown_ring_mat.emission_enabled = true
	_crown_ring_mat.emission = Color(1.0, 0.80, 0.22)
	_crown_ring_mat.emission_energy_multiplier = 1.6

	var crown_ring := MeshInstance3D.new()
	var cr_tor := TorusMesh.new()
	cr_tor.inner_radius = 0.26
	cr_tor.outer_radius = 0.40
	crown_ring.mesh = cr_tor
	crown_ring.position = Vector3(0.0, CROWN_HOOK_OFFSET_Y, 0.0)
	crown_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	crown_ring.set_surface_override_material(0, _crown_ring_mat)
	_body_pivot.add_child(crown_ring)

	# 两只短黄铜钳手
	_arm_l = _build_stubby_arm(brass_mat, -1.0)
	_arm_r = _build_stubby_arm(brass_mat, 1.0)
	_body_pivot.add_child(_arm_l)
	_body_pivot.add_child(_arm_r)

	# 底部两只滑稽的橡胶万向小滚轮（被拎高时狂蹬空气！）
	_wheel_l = _build_wheel(rubber_mat, brass_mat, -0.58)
	_wheel_r = _build_wheel(rubber_mat, brass_mat, 0.58)
	_body_pivot.add_child(_wheel_l)
	_body_pivot.add_child(_wheel_r)

	# 眩晕金星环（被轻 LB 弹反或被重钟弹飞红爪震晕时旋转！）
	_stun_stars = Node3D.new()
	_stun_stars.position = Vector3(0.0, 3.05, 0.0)
	_stun_stars.visible = false
	_body_pivot.add_child(_stun_stars)
	var star_mat := StandardMaterial3D.new()
	star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	star_mat.albedo_color = Color(1.0, 0.92, 0.30)
	var star_mesh := BoxMesh.new()
	star_mesh.size = Vector3(0.24, 0.24, 0.24)
	for i in range(4):
		var st := MeshInstance3D.new()
		st.mesh = star_mesh
		st.set_surface_override_material(0, star_mat)
		var ang: float = TAU * float(i) / 4.0
		st.position = Vector3(cos(ang) * 0.92, 0.0, sin(ang) * 0.92)
		st.rotation = Vector3(0.4, 0.4, ang)
		_stun_stars.add_child(st)

	# 滚筒突进黄光预警环（轻 LB 弹反提示！）
	_warn_ring = MeshInstance3D.new()
	var w_tor := TorusMesh.new()
	w_tor.inner_radius = 1.38
	w_tor.outer_radius = 1.56
	_warn_ring.mesh = w_tor
	_warn_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_warn_ring.position = Vector3(0.0, 1.25, 0.65)
	var w_mat := StandardMaterial3D.new()
	w_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	w_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	w_mat.albedo_color = Color(1.0, 0.92, 0.32, 0.90)
	_warn_ring.set_surface_override_material(0, w_mat)
	_warn_ring.visible = false
	_visual_root.add_child(_warn_ring)

	# 简洁状态飘标（[轻 LB] / 眩晕! / 通关）
	_status_label = Label3D.new()
	_status_label.position = Vector3(0.0, 3.65, 0.4)
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.no_depth_test = true
	_status_label.font_size = 38
	_status_label.pixel_size = 0.011
	_status_label.outline_size = 8
	_status_label.outline_modulate = Color(0.05, 0.06, 0.10, 0.95)
	_status_label.visible = false
	if _sys_font != null:
		_status_label.font = _sys_font
	add_child(_status_label)


func _build_stubby_arm(brass_mat: StandardMaterial3D, side: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(side * 1.22, 1.36, 0.10)

	var forearm := MeshInstance3D.new()
	var fc := CylinderMesh.new()
	fc.top_radius = 0.14
	fc.bottom_radius = 0.18
	fc.height = 0.68
	forearm.mesh = fc
	forearm.position = Vector3(side * 0.28, -0.10, 0.0)
	forearm.rotation = Vector3(0.0, 0.0, -side * 1.15)
	forearm.set_surface_override_material(0, brass_mat)
	pivot.add_child(forearm)

	# 迷你小钳口
	for jy in [-0.14, 0.14]:
		var jaw := MeshInstance3D.new()
		var jb := BoxMesh.new()
		jb.size = Vector3(0.28, 0.09, 0.14)
		jaw.mesh = jb
		jaw.position = Vector3(side * 0.64, -0.22 + jy, 0.0)
		jaw.rotation = Vector3(0.0, 0.0, side * (0.28 if jy < 0.0 else -0.28))
		jaw.set_surface_override_material(0, brass_mat)
		pivot.add_child(jaw)
	return pivot


func _build_wheel(rubber_mat: StandardMaterial3D, brass_mat: StandardMaterial3D, ox: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(ox, 0.28, 0.0)

	var tire := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.28
	cyl.bottom_radius = 0.28
	cyl.height = 0.24
	tire.mesh = cyl
	tire.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	tire.set_surface_override_material(0, rubber_mat)
	pivot.add_child(tire)

	var hub := MeshInstance3D.new()
	var hb := BoxMesh.new()
	hb.size = Vector3(0.36, 0.09, 0.28)
	hub.mesh = hb
	hub.set_surface_override_material(0, brass_mat)
	pivot.add_child(hub)
	return pivot


func set_player_ref(player_node: Node3D) -> void:
	_player_ref = player_node


func wake_up() -> void:
	if is_defeated or state != BossState.DORMANT:
		return
	_enter_state(BossState.PATROL, 1.15)
	hp_changed.emit(hp, max_hp, phase)


func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, HIT_CENTER_OFFSET_Y, 0.0)


func get_hit_half_extents() -> Vector2:
	return HIT_HALF_EXTENTS


func get_crown_hook_world_pos() -> Vector3:
	return global_position + Vector3(0.0, CROWN_HOOK_OFFSET_Y, 0.0)


func get_attack_weight() -> StringName:
	return attack_weight


func allows_safe_bounce() -> bool:
	return true


func set_crown_locked(locked: bool) -> void:
	is_crown_locked = locked


func is_grabbable_by_ally_claw() -> bool:
	if is_defeated or is_claw_carried:
		return false
	return state != BossState.CHUTE_FALLING and state != BossState.CHUTE_POPOUT


func get_state_display_text() -> String:
	match state:
		BossState.DORMANT:
			return "待机热身中"
		BossState.PATROL:
			return "彩球池巡逻（X/J 打 2 HP · 砸红钮可抓！）"
		BossState.SUMMON_RED_CLAW:
			return "指挥赤红敌爪抓人！（B+LB 弹飞卡壳 2.2s）"
		BossState.TOSS_TELEGRAPH, BossState.TOSS_FIRE:
			return "抛射彩球铁弹！（LB 吞弹真时停反吐）"
		BossState.ROLLER_TELEGRAPH:
			return "滚筒蓄力！（轻 LB 弹反震晕更容易抓！）"
		BossState.ROLLER_CHARGE:
			return "滚筒突进！（轻 LB 弹反！）"
		BossState.STUNNED:
			return "眩晕破绽！（快砸红钮夹飞它！）"
		BossState.CLAW_CARRIED:
			return "被拎上 12m 高空！（快跳起来 X/J 狂踹 3 HP！）"
		BossState.CHUTE_FALLING:
			return "轰隆坠入熔炼出货槽！"
		BossState.CHUTE_POPOUT:
			return "吐出满屏彩球晕乎乎回场..."
		BossState.PHASE_TRANSITION:
			return "P2 绯红狂欢！双爪加速！"
		BossState.DEFEATED:
			return "★ 夹宝通关（安详送扭蛋中）"
	return "巡逻中"


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hurt_cooldown = maxf(0.0, _hurt_cooldown - delta)
	_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	stun_timer = maxf(0.0, stun_timer - delta)

	if is_defeated:
		_update_visuals(delta)
		return

	# 被友军巨爪拎走或坠入熔槽时，位置完全由舞台控制器接管！
	if state == BossState.CLAW_CARRIED or state == BossState.CHUTE_FALLING:
		velocity = Vector3.ZERO
		is_telegraphing = false
		is_parryable = false
		_update_visuals(delta)
		return

	if state == BossState.CHUTE_POPOUT:
		_popout_vel.y -= arena_gravity * delta
		global_position += _popout_vel * delta
		global_position.x = clampf(global_position.x, HALL_MIN_X, HALL_MAX_X)
		global_position.z = 0.0
		if global_position.y <= 0.0:
			global_position.y = 0.0
			_popout_vel = Vector3.ZERO
			_check_pending_phase_transition_or_patrol(0.95)
		_update_visuals(delta)
		return

	_state_timer = maxf(0.0, _state_timer - delta)
	match state:
		BossState.DORMANT:
			velocity = Vector3.ZERO
		BossState.PATROL:
			_tick_patrol(delta)
		BossState.SUMMON_RED_CLAW:
			velocity.x = move_toward(velocity.x, 0.0, 26.0 * delta)
			_face_player()
			if _state_timer <= 0.0:
				_enter_state(BossState.PATROL, 1.35 if phase == 1 else 1.05)
		BossState.TOSS_TELEGRAPH:
			velocity.x = move_toward(velocity.x, 0.0, 28.0 * delta)
			_face_player()
			if _state_timer <= 0.0:
				_toss_left = 2 if phase == 1 else 3
				_toss_cd = 0.0
				_enter_state(BossState.TOSS_FIRE, 1.4)
		BossState.TOSS_FIRE:
			velocity.x = move_toward(velocity.x, 0.0, 28.0 * delta)
			_face_player()
			_toss_cd -= delta
			if _toss_left > 0 and _toss_cd <= 0.0:
				_fire_gachapon_ball()
				_toss_left -= 1
				_toss_cd = TOSS_INTERVAL
			elif _toss_left <= 0 and _state_timer <= 0.75:
				_enter_state(BossState.PATROL, 1.25 if phase == 1 else 0.95)
		BossState.ROLLER_TELEGRAPH:
			velocity.x = move_toward(velocity.x, 0.0, 32.0 * delta)
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"light"
			if _state_timer <= 0.0:
				var spd: float = ROLLER_SPEED_P1 if phase == 1 else ROLLER_SPEED_P2
				velocity.x = _facing * spd
				if audio_chime != null:
					audio_chime.play_beetle_steam_chug()
				_enter_state(BossState.ROLLER_CHARGE, 0.95)
				is_telegraphing = true
				is_parryable = true
				attack_weight = &"light"
		BossState.ROLLER_CHARGE:
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"light"
			if (global_position.x <= ARENA_PATROL_MIN_X and velocity.x < 0.0) or (global_position.x >= ARENA_PATROL_MAX_X and velocity.x > 0.0):
				velocity.x *= -0.45
				_facing = signf(velocity.x) if absf(velocity.x) > 0.1 else -_facing
				camera_shake_requested.emit(0.16, 0.12)
				_enter_state(BossState.PATROL, 1.15 if phase == 1 else 0.90)
			elif _state_timer <= 0.0:
				velocity.x *= 0.3
				_enter_state(BossState.PATROL, 1.15 if phase == 1 else 0.90)
		BossState.STUNNED:
			velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
			is_telegraphing = false
			is_parryable = false
			if stun_timer <= 0.0 and _state_timer <= 0.0:
				_check_pending_phase_transition_or_patrol(0.95)
		BossState.PHASE_TRANSITION:
			velocity.x = move_toward(velocity.x, 0.0, 30.0 * delta)
			if _state_timer <= 0.0:
				_enter_state(BossState.SUMMON_RED_CLAW, 1.05)
				red_claw_commands_sent += 1
				red_claw_commanded.emit(phase)

	# 贴地重力 & 钳制在港坞大厅内（绝不掉出边界）
	if not is_on_floor():
		velocity.y = maxf(velocity.y - arena_gravity * delta, -24.0)
	elif velocity.y < 0.0:
		velocity.y = 0.0
	velocity.z = 0.0
	move_and_slide()
	global_position.x = clampf(global_position.x, HALL_MIN_X, HALL_MAX_X)
	if global_position.y < 0.0:
		global_position.y = 0.0
	global_position.z = 0.0
	_update_visuals(delta)


func _tick_patrol(delta: float) -> void:
	is_telegraphing = false
	is_parryable = false
	var spd: float = PATROL_SPEED_P1 if phase == 1 else PATROL_SPEED_P2
	if global_position.x <= ARENA_PATROL_MIN_X + 0.4:
		_facing = 1.0
	elif global_position.x >= ARENA_PATROL_MAX_X - 0.4:
		_facing = -1.0
	velocity.x = move_toward(velocity.x, _facing * spd, 18.0 * delta)
	if _state_timer <= 0.0:
		_trigger_next_move()


func _trigger_next_move() -> void:
	var move_name: StringName = MOVE_CYCLE[_next_move_idx % MOVE_CYCLE.size()]
	_next_move_idx += 1
	_face_player()
	match move_name:
		&"TOSS_GACHAPON":
			_enter_state(BossState.TOSS_TELEGRAPH, TOSS_TELEGRAPH_DUR)
			boss_feedback.emit("扭蛋顽童张嘴了！快用 LB 吞彩球铁弹反吐！", Color(0.54, 0.96, 1.0))
		&"SUMMON_RED_CLAW":
			_enter_state(BossState.SUMMON_RED_CLAW, 1.45 if phase == 1 else 1.15)
			red_claw_commands_sent += 1
			red_claw_commanded.emit(phase)
			boss_feedback.emit("赤红敌爪锁定！急降前 [B+LB] 弹飞卡壳或 [RB] 闪开！", Color(1.0, 0.44, 0.36))
		&"ROLLER_CHARGE":
			roller_charges_started += 1
			_enter_state(BossState.ROLLER_TELEGRAPH, ROLLER_TELEGRAPH_P1 if phase == 1 else ROLLER_TELEGRAPH_P2)
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"light"
			if audio_chime != null:
				audio_chime.play_beetle_bell_ring()
			boss_feedback.emit("滚筒蓄力！轻 [LB] 弹反震晕更好夹！", Color(1.0, 0.88, 0.30))


func _fire_gachapon_ball() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var proj := EnemyProjectile.new()
	proj.name = "GachaponIronBall"
	proj.can_swallow = true
	proj.owner_enemy = self

	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.36
	col.shape = sph
	proj.add_child(col)

	var orb := MeshInstance3D.new()
	orb.name = "OrbMesh"
	var mesh := SphereMesh.new()
	mesh.radius = 0.36
	mesh.height = 0.72
	orb.mesh = mesh
	var palette: Array[Color] = [
		Color(1.0, 0.42, 0.38),
		Color(1.0, 0.86, 0.28),
		Color(0.38, 0.92, 1.0),
	]
	var c: Color = palette[gachapon_shots_fired % palette.size()]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.emission_enabled = true
	mat.emission = c
	mat.emission_energy_multiplier = 2.0
	orb.set_surface_override_material(0, mat)
	proj.add_child(orb)

	parent_node.add_child(proj)
	proj.global_position = Vector3(global_position.x + _facing * 1.15, 1.25, 0.0)
	var dir_x: float = _facing
	if _player_ref != null and is_instance_valid(_player_ref):
		dir_x = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0
	# 保持舒适的平飞高度（1.15~1.35m）让玩家好接好吞弹！
	var spd: float = 9.4 if phase == 1 else 11.4
	proj.velocity = Vector3(dir_x * spd, 0.0, 0.0)
	gachapon_shots_fired += 1
	if audio_chime != null:
		audio_chime.play_flipper_snap()
	projectile_spawned.emit(proj)


## 友军青蓝巨爪成功抓住 Boss！
func begin_claw_carry() -> void:
	if is_defeated:
		return
	is_claw_carried = true
	is_grabbed = true
	is_telegraphing = false
	is_parryable = false
	velocity = Vector3.ZERO
	_set_body_collider_disabled(true)
	_enter_state(BossState.CLAW_CARRIED, 99.0)
	_spawn_popup("呜哇！别夹我帽子！", Color(0.46, 0.98, 1.0))


## 友军青蓝巨爪松爪，Boss 从高空垂直坠向熔炼出货槽
func release_into_chute() -> void:
	if is_defeated:
		return
	is_claw_carried = false
	is_grabbed = false
	_set_body_collider_disabled(true)
	_enter_state(BossState.CHUTE_FALLING, 99.0)


## 坠入底部发光熔炼出货槽：固定结算 14 HP 并弹回大厅中央！
func apply_chute_slam(damage: int = CHUTE_SLAM_DAMAGE, chute_x: float = 13.1) -> int:
	if is_defeated:
		return 0
	is_claw_carried = false
	is_grabbed = false
	chute_slams_taken += 1
	var applied: int = maxi(0, mini(hp, damage))
	hp = maxi(0, hp - damage)
	last_damage_dealt = damage
	_hurt_flash_timer = 0.35
	_spawn_popup("-%d 熔槽暴击!!" % damage, Color(1.0, 0.62, 0.16))
	hp_changed.emit(hp, max_hp, phase)

	if hp <= 0:
		_trigger_defeat(chute_x)
		return applied

	_set_body_collider_disabled(false)
	var inward_sign: float = -1.0 if chute_x >= 0.0 else 1.0
	global_position = Vector3(chute_x + inward_sign * 1.4, 1.6, 0.0)
	_popout_vel = Vector3(inward_sign * 8.2, 14.5, 0.0)
	_enter_state(BossState.CHUTE_POPOUT, 1.2)
	return applied


## 伤害入口（严格 5 参数兼容 eevo_player.gd 与 EnemyProjectile）
## - 平时 X/J (whip) 固定打 2 HP
## - 被巨爪拎在半空期间 X/J (whip) 狂踹每刀 3 HP！
## - D-60 吞弹反吐 (swallow_shot) 固定打 4 HP + 眩晕 1.0s！
func take_damage(amount: int, hit_dir: Vector3, cause_stun: bool = false, ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
	if is_defeated or state == BossState.CHUTE_FALLING:
		return false
	if not ignore_cooldown and _hurt_cooldown > 0.0:
		return false

	var final_dmg: int = amount
	if hit_source == &"whip":
		if is_claw_carried:
			final_dmg = CARRIED_WHIP_DAMAGE
			carried_kicks_taken += 1
			_spawn_popup("-%d 凌空踹击!" % final_dmg, Color(1.0, 0.90, 0.24))
		else:
			final_dmg = NORMAL_WHIP_DAMAGE
			_spawn_popup("-%d" % final_dmg, Color(1.0, 0.96, 0.80))
	elif hit_source == &"swallow_shot":
		final_dmg = SWALLOW_SHOT_DAMAGE
		_spawn_popup("-%d 吞弹轰击!" % final_dmg, Color(0.46, 1.0, 0.92))
	else:
		_spawn_popup("-%d" % final_dmg, Color(1.0, 0.84, 0.36))

	hp = maxi(0, hp - final_dmg)
	last_damage_dealt = final_dmg
	_hurt_cooldown = 0.16 if is_claw_carried else 0.22
	_hurt_flash_timer = 0.16
	if audio_chime != null:
		audio_chime.play_iron_clang()
	camera_shake_requested.emit(0.20 if is_claw_carried else 0.12, 0.10)
	if is_claw_carried:
		hitstop_requested.emit(0.03)
	hp_changed.emit(hp, max_hp, phase)

	if hp <= 0:
		_trigger_defeat(global_position.x)
		return true

	# 若正在空中被爪拎着，暂缓转阶段动画，等进熔槽砸完再怒吼切 P2！
	if not is_claw_carried and phase == 1 and hp <= PHASE_2_THRESHOLD:
		_enter_phase_2()
		return true

	if not is_claw_carried and (cause_stun or hit_source == &"swallow_shot"):
		var stun_dur: float = 1.0 if hit_source == &"swallow_shot" else 1.2
		apply_stun(stun_dur, hit_dir)
	return true


## 轻 LB 弹反成功（滚筒突进）→ 震晕 2.6s 更容易被青蓝巨爪夹住！
func on_parried(_from_pos: Vector3, _parry_tier: StringName = &"light") -> void:
	if is_defeated or is_claw_carried:
		return
	apply_stun(2.6, Vector3(-_facing, 0.0, 0.0))
	_spawn_popup("眩晕！快夹它！", Color(1.0, 0.92, 0.30))
	boss_feedback.emit("弹反震晕 2.6s！快砸红钮用青蓝巨爪夹飞它！", Color(1.0, 0.92, 0.32))


func on_heavy_parried(_from_pos: Vector3, _aim_dir: Vector3) -> void:
	if is_defeated or is_claw_carried:
		return
	apply_stun(2.8, Vector3(-_facing, 0.0, 0.0))
	_spawn_popup("重震破防！", Color(1.0, 0.80, 0.24))


func apply_stun(duration: float, push_dir: Vector3 = Vector3.ZERO) -> void:
	if is_defeated or is_claw_carried or state == BossState.CHUTE_FALLING:
		return
	stun_timer = maxf(stun_timer, duration)
	is_telegraphing = false
	is_parryable = false
	if absf(push_dir.x) > 0.05:
		velocity.x = signf(push_dir.x) * 5.2
	_enter_state(BossState.STUNNED, duration)


func _check_pending_phase_transition_or_patrol(patrol_dur: float) -> void:
	if phase == 1 and hp <= PHASE_2_THRESHOLD:
		_enter_phase_2()
	else:
		_enter_state(BossState.PATROL, patrol_dur)


func _enter_phase_2() -> void:
	phase = 2
	is_telegraphing = false
	is_parryable = false
	_apply_phase_visuals()
	_enter_state(BossState.PHASE_TRANSITION, 1.0)
	_spawn_popup("P2 双爪狂欢!", Color(1.0, 0.34, 0.28))
	phase_changed.emit(phase)
	boss_feedback.emit("半血转阶段！顶灯转绯红，赤红敌爪与彩球全面加速！", Color(1.0, 0.42, 0.32))


func _trigger_defeat(drop_x: float) -> void:
	is_defeated = true
	permanently_defeated = true
	is_claw_carried = false
	is_grabbed = false
	is_telegraphing = false
	is_parryable = false
	stun_timer = 0.0
	velocity = Vector3.ZERO
	_set_body_collider_disabled(false)
	global_position = Vector3(clampf(drop_x, -9.0, 9.0), 0.0, 0.0)
	state = BossState.DEFEATED
	_defeat_escort_active = true
	if _status_label != null:
		_status_label.text = "★ 夹宝通关 ★"
		_status_label.modulate = Color(1.0, 0.92, 0.36)
		_status_label.visible = true
	if audio_chime != null:
		audio_chime.play_beetle_pass_sigh()
		audio_chime.play_jackpot_chime()
	defeated_signal.emit()


## R 秒重打或脱战（未永久通关时）彻底复位
func force_retry_reset() -> void:
	hp = MAX_HP
	max_hp = MAX_HP
	phase = 1
	is_defeated = false
	permanently_defeated = false
	is_claw_carried = false
	is_grabbed = false
	is_flung = false
	is_crown_locked = false
	stun_timer = 0.0
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	last_damage_dealt = 0
	carried_kicks_taken = 0
	chute_slams_taken = 0
	red_claw_commands_sent = 0
	gachapon_shots_fired = 0
	roller_charges_started = 0
	_next_move_idx = 0
	_hurt_cooldown = 0.0
	_hurt_flash_timer = 0.0
	_toss_left = 0
	_toss_cd = 0.0
	_popout_vel = Vector3.ZERO
	_defeat_escort_active = false
	_facing = -1.0
	global_position = _home_pos
	velocity = Vector3.ZERO
	_set_body_collider_disabled(false)
	if _status_label != null:
		_status_label.visible = false
	_apply_phase_visuals()
	_enter_state(BossState.PATROL, 1.05)
	hp_changed.emit(hp, max_hp, phase)


func _set_body_collider_disabled(disabled: bool) -> void:
	var col := get_node_or_null("BodyCollider") as CollisionShape3D
	if col != null:
		col.set_deferred("disabled", disabled)


func _enter_state(new_state: BossState, duration: float) -> void:
	state = new_state
	_state_timer = duration
	if new_state != BossState.ROLLER_TELEGRAPH and new_state != BossState.ROLLER_CHARGE:
		is_telegraphing = false
		is_parryable = false


func _face_player() -> void:
	if _player_ref != null and is_instance_valid(_player_ref):
		_facing = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0


func _apply_phase_visuals() -> void:
	if _shell_mat != null:
		_shell_mat.albedo_color = Color(0.28, 0.78, 0.68) if phase == 1 else Color(0.86, 0.34, 0.36)
	if _cap_mat != null:
		_cap_mat.albedo_color = Color(0.18, 0.44, 0.68) if phase == 1 else Color(0.76, 0.16, 0.22)


func _update_visuals(delta: float) -> void:
	if _visual_root != null:
		_visual_root.scale.x = 1.0 if _facing >= 0.0 else -1.0

	# 头顶金皇冠钩环在被青蓝光柱锁定时超亮金脉冲！
	if _crown_ring_mat != null:
		if is_crown_locked or is_claw_carried:
			_crown_ring_mat.emission = Color(1.0, 0.96, 0.42)
			_crown_ring_mat.emission_energy_multiplier = 4.2 + 0.8 * sin(_anim_time * 24.0)
		else:
			_crown_ring_mat.emission = Color(1.0, 0.80, 0.22)
			_crown_ring_mat.emission_energy_multiplier = 1.4

	# 受伤闪白 & 转阶段暖红光
	if _shell_mat != null:
		if _hurt_flash_timer > 0.0:
			_shell_mat.emission_enabled = true
			_shell_mat.emission = Color(1.0, 0.92, 0.46)
			_shell_mat.emission_energy_multiplier = 2.6
		elif is_claw_carried:
			_shell_mat.emission_enabled = true
			_shell_mat.emission = Color(0.32, 0.94, 1.0)
			_shell_mat.emission_energy_multiplier = 0.55
		elif state == BossState.PHASE_TRANSITION:
			_shell_mat.emission_enabled = true
			_shell_mat.emission = Color(1.0, 0.28, 0.20)
			_shell_mat.emission_energy_multiplier = 2.0
		else:
			_shell_mat.emission_enabled = false

	# 机身动作性格：被夹空晃悠摇摆 / 巡逻弹跳 / 蓄力下压
	if _body_pivot != null:
		if is_claw_carried:
			_body_pivot.rotation.z = sin(_anim_time * 14.0) * 0.22
			_body_pivot.scale = Vector3(0.96, 1.04, 1.0)
		elif state == BossState.CHUTE_FALLING:
			_body_pivot.rotation.z += delta * 11.0
		elif state == BossState.ROLLER_TELEGRAPH:
			_body_pivot.rotation.z = 0.0
			_body_pivot.scale = Vector3(1.12, 0.84, 1.0)
		elif state == BossState.STUNNED:
			_body_pivot.rotation.z = sin(_anim_time * 9.0) * 0.14
			_body_pivot.scale = Vector3(1.06, 0.92, 1.0)
		elif state == BossState.DEFEATED:
			_body_pivot.rotation.z = lerpf(_body_pivot.rotation.z, 0.0, minf(1.0, delta * 6.0))
			_body_pivot.scale = Vector3(1.02, 0.94, 1.0)
		else:
			var bob: float = absf(sin(_anim_time * 6.0)) * 0.06
			_body_pivot.rotation.z = lerp_angle(_body_pivot.rotation.z, 0.0, minf(1.0, delta * 12.0))
			_body_pivot.scale = Vector3(1.0 - bob * 0.5, 1.0 + bob, 1.0)

	# 透明玻璃肚里的 7 颗彩球随被拎/滚动哗啦啦跳动
	var jiggle: float = 0.20 if is_claw_carried else (0.10 if state == BossState.ROLLER_CHARGE else 0.03)
	for i in range(_belly_balls.size()):
		var bp: Vector3 = _belly_base_pos[i]
		_belly_balls[i].position = bp + Vector3(
			sin(_anim_time * (14.0 + i * 1.7)) * jiggle,
			cos(_anim_time * (16.0 + i * 2.1)) * jiggle,
			0.0
		)

	# 短手摆动（指挥红爪时高举！）
	if _arm_l != null and _arm_r != null:
		if state == BossState.SUMMON_RED_CLAW:
			_arm_l.rotation.z = 1.25 + sin(_anim_time * 14.0) * 0.18
			_arm_r.rotation.z = -1.25 - sin(_anim_time * 14.0) * 0.18
		elif is_claw_carried:
			_arm_l.rotation.z = 0.9 + sin(_anim_time * 24.0) * 0.45
			_arm_r.rotation.z = -0.9 + cos(_anim_time * 24.0) * 0.45
		else:
			_arm_l.rotation.z = sin(_anim_time * 5.0) * 0.18
			_arm_r.rotation.z = -sin(_anim_time * 5.0) * 0.18

	# 万向小滚轮（被拎在空中疯狂空转！）
	if _wheel_l != null and _wheel_r != null:
		var w_spin: float = (-26.0 * delta) if is_claw_carried else (-velocity.x * 2.1 * delta)
		_wheel_l.rotation.z += w_spin
		_wheel_r.rotation.z += w_spin

	if _stun_stars != null:
		_stun_stars.visible = (state == BossState.STUNNED)
		if _stun_stars.visible:
			_stun_stars.rotation.y += delta * 6.5

	if _warn_ring != null:
		_warn_ring.visible = (state == BossState.ROLLER_TELEGRAPH or state == BossState.ROLLER_CHARGE)
		if _warn_ring.visible:
			var ws: float = 1.0 + 0.14 * sin(_anim_time * 26.0)
			_warn_ring.scale = Vector3(ws, ws, 1.0)

	if _status_label != null and not is_defeated:
		if is_claw_carried:
			_status_label.text = "[X/J 凌空踹 -3!]"
			_status_label.modulate = Color(1.0, 0.92, 0.28)
			_status_label.visible = true
		elif state == BossState.STUNNED:
			_status_label.text = "眩晕! 快砸红钮!"
			_status_label.modulate = Color(1.0, 0.92, 0.34)
			_status_label.visible = true
		elif state == BossState.ROLLER_TELEGRAPH:
			_status_label.text = "[轻 LB 弹反]"
			_status_label.modulate = Color(1.0, 0.94, 0.42)
			_status_label.visible = true
		else:
			_status_label.visible = false


func _spawn_popup(text: String, color: Color) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 42
	lbl.pixel_size = 0.012
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.outline_size = 8
	lbl.outline_modulate = Color(0.05, 0.06, 0.10, 0.95)
	lbl.modulate = color
	if _sys_font != null:
		lbl.font = _sys_font
	lbl.top_level = true
	parent_node.add_child(lbl)
	lbl.global_position = Vector3(global_position.x, global_position.y + 3.25, 0.75)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 1.0, 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.85).set_delay(0.28)
	tw.chain().tween_callback(lbl.queue_free)
