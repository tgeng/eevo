class_name BossMinesweeper
extends CharacterBody3D

## F10 · 04「声呐铁鹭 Boss」（潜压测漏鹭 · D-75 去皮重写版）
## 独立老物件人设（D-29）：三足细腿黄铜测漏鹭 + 倾斜瓷白听诊盘头 + 暗红橡胶锤喙 + 尾端暖琥珀/败北柔绿提灯
##
## 血量与转阶段：88 HP = 44 + 44 硬锁转阶段
## - P1 (88 -> 45)：1.0g 增压态；钳喙轻啄、高抛铆钉弹、压步补埋鼓包、伏头听包啄包、D-83 红激光活塞重冲
## - P2 (44 -> 0)：1.0g 真空态（开伞零升力）；新增跳上 y=5.0m 钢栅廊道的 OVERHEAD_DROP 高空跃砸！
##
## 玩家反击数值契约：
## - X/J 挥鞭 / pogo：固定 2 HP
## - B 压实包抽核 -> LB/D-60 反吐：5 HP + 0.85s 眩晕（或引爆远处预热暗管）
## - B+LB 重钟顶飞活塞重冲：细腿打滑弹橙墙横扫 10.5m 预热蒸汽管链爆（首爆 8 + 连锁 5/颗，封顶 18 HP！）
## - 轻 LB 弹反钳喙轻啄：1.1s 眩晕
## - 伏头听包啄到 Y 预热实包：当场自爆（8 + 5/颗，封顶 18 HP）！

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal phase_changed(new_phase: int)
signal vacuum_alarm_triggered
signal skid_started(launch_vel: Vector3)
signal defeated_signal
signal boss_feedback(message: String, accent_color: Color)
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)

enum BossState {
	PATROL,
	CALIPER_JAB_TELEGRAPH,
	CALIPER_JAB_ACTIVE,
	PRESSURE_LOB_TELEGRAPH,
	PRESSURE_LOB_FIRE,
	SEED_SEAM_PRESSURE,
	LISTEN_LUMP,
	PECK_LUMP,
	PISTON_DASH_TELEGRAPH,
	PISTON_DASH_ACTIVE,
	OVERHEAD_HOP_UP,
	OVERHEAD_AIM,
	OVERHEAD_DROP,
	SKIDDING,
	STUNNED,
	VACUUM_ALARM,
	DEFEATED,
}

const MAX_HP: int = 88
const PHASE_2_THRESHOLD: int = 44

const ARENA_MIN_X: float = -14.75
const ARENA_MAX_X: float = 14.75
const ARENA_MIN_Y: float = 0.0
const ARENA_MAX_Y: float = 13.5
const CATWALK_Y: float = 5.0
const HIT_CENTER_OFFSET_Y: float = 1.65

const MOVE_CYCLE_P1: Array[StringName] = [
	&"CALIPER_JAB",
	&"LISTEN_AND_PECK",
	&"PRESSURE_LOB",
	&"PISTON_DASH",
	&"SEED_SEAM_PRESSURE",
	&"LISTEN_AND_PECK",
	&"PISTON_DASH",
]

const MOVE_CYCLE_P2: Array[StringName] = [
	&"OVERHEAD_DROP",
	&"CALIPER_JAB",
	&"PISTON_DASH",
	&"LISTEN_AND_PECK",
	&"PRESSURE_LOB",
	&"SEED_SEAM_PRESSURE",
	&"OVERHEAD_DROP",
	&"PISTON_DASH",
]

const PATROL_SPEED_P1: float = 4.0
const PATROL_SPEED_P2: float = 4.9
const CALIPER_TELEGRAPH_P1: float = 0.58
const CALIPER_TELEGRAPH_P2: float = 0.48
const CALIPER_JAB_SPEED: float = 12.6
const PISTON_TELEGRAPH_P1: float = 0.95
const PISTON_TELEGRAPH_P2: float = 0.82
const PISTON_DASH_SPEED_P1: float = 20.5
const PISTON_DASH_SPEED_P2: float = 23.5
const SKID_LAUNCH_SPEED: float = 24.5
const SKID_MAX_DURATION: float = 2.05
const NORMAL_GRAVITY: float = 34.0
const RIVET_SPEED: float = 8.4

# 对外鸭子类型契约（供 EevoPlayer 直接识别）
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
var player_launched: bool = false

var state: BossState = BossState.PATROL
var audio_chime: AudioChime = null

var _player_ref: Node3D = null
var _arena_ctrl: Node = null
var _facing: float = -1.0
var _state_timer: float = 0.0
var _move_idx: int = 0
var _hit_cooldown: float = 0.0
var _hurt_flash_timer: float = 0.0
var _anim_time: float = 0.0
var _charge_dir: float = -1.0
var _lob_shots_left: int = 0
var _lob_shot_cd: float = 0.0
var _target_lump_id: int = -1
var _target_lump_x: float = 0.0
var _overhead_target_x: float = 0.0
var _skid_timer: float = 0.0
var _skid_wall_bounces: int = 0
var _skid_pipe_damage_dealt: int = 0
var _skid_wall_bounce_cd: float = 0.0
var _spawn_pos: Vector3 = Vector3(6.8, 0.0, 0.0)
var _popup_font: SystemFont = null

# 纯几何黄铜铁鹭模型子节点
var _model_root: Node3D = null
var _body_pivot: Node3D = null
var _neck_pivot: Node3D = null
var _head_pivot: Node3D = null
var _beak_pivot: Node3D = null
var _tail_lamp_mat: StandardMaterial3D = null
var _tail_light: OmniLight3D = null
var _brass_mat: StandardMaterial3D = null
var _dish_mat: StandardMaterial3D = null
var _rubber_mat: StandardMaterial3D = null
var _steel_mat: StandardMaterial3D = null
var _legs: Array[Node3D] = []
var _leg_calfs: Array[Node3D] = []
var _telegraph_crest: Label3D = null
var _red_laser: MeshInstance3D = null
var _laser_mat: StandardMaterial3D = null
var _drop_laser: MeshInstance3D = null
var _skid_aura: MeshInstance3D = null
var _listen_beam: MeshInstance3D = null

var _base_brass_color := Color(0.84, 0.65, 0.28)
var _base_dish_color := Color(0.93, 0.95, 0.94)
var _base_rubber_color := Color(0.56, 0.14, 0.14)


func _ready() -> void:
	add_to_group(&"enemies")
	add_to_group(&"bosses")
	axis_lock_linear_z = true
	_spawn_pos = global_position
	_init_popup_font()
	_build_collision_and_model()
	_refresh_visual_state(0.016)
	hp_changed.emit(hp, max_hp, phase)


func set_player_ref(p: Node3D) -> void:
	_player_ref = p


func set_arena_controller(ctrl: Node) -> void:
	_arena_ctrl = ctrl


func get_attack_weight() -> StringName:
	return attack_weight


func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, HIT_CENTER_OFFSET_Y, 0.0)


func get_hit_half_extents() -> Vector2:
	return Vector2(1.15, 1.55)


func allows_safe_bounce() -> bool:
	return true


func get_heavy_impact_response() -> Dictionary:
	return {"preserve_vx": false, "bounce_vy": 10.2, "grant_overcharge": true}


func get_skid_wall_bounces() -> int:
	return _skid_wall_bounces


func get_skid_pipe_damage_dealt() -> int:
	return _skid_pipe_damage_dealt


func add_skid_pipe_damage(dmg: int) -> void:
	_skid_pipe_damage_dealt += dmg


func get_state_label() -> String:
	match state:
		BossState.PATROL:
			return "测漏巡航"
		BossState.CALIPER_JAB_TELEGRAPH, BossState.CALIPER_JAB_ACTIVE:
			return "橡胶锤喙轻啄 (轻 LB 弹反!)"
		BossState.PRESSURE_LOB_TELEGRAPH, BossState.PRESSURE_LOB_FIRE:
			return "高抛铆钉弹 (LB 吞弹!)"
		BossState.SEED_SEAM_PRESSURE:
			return "踏板补埋鼓包"
		BossState.LISTEN_LUMP:
			return "听诊盘测听中 (趁机 Y 预热实包!)"
		BossState.PECK_LUMP:
			return "铁喙试啄鼓包"
		BossState.PISTON_DASH_TELEGRAPH, BossState.PISTON_DASH_ACTIVE:
			return "D-83 红激光活塞重冲 (B+LB 弹滑弹橙墙!)"
		BossState.OVERHEAD_HOP_UP, BossState.OVERHEAD_AIM, BossState.OVERHEAD_DROP:
			return "钢栅廊道跃砸!"
		BossState.SKIDDING:
			return "细腿失衡打滑撞墙扫管!"
		BossState.STUNNED:
			return "眩晕破防!"
		BossState.VACUUM_ALARM:
			return "P2 真空抽气警报!"
		BossState.DEFEATED:
			return "提灯绿光鞠躬致意"
	return "待机"


func _init_popup_font() -> void:
	_popup_font = SystemFont.new()
	_popup_font.font_names = PackedStringArray([
		"PingFang SC",
		"Hiragino Sans GB",
		"Heiti SC",
		"STHeiti",
		"Noto Sans CJK SC",
		"Arial Unicode MS",
	])


## 构建「潜压测漏鹭」纯几何复古模型：三足细长铰接腿 + 黄铜窄躯干 + 倾斜瓷白听诊盘头 + 暗红橡胶锤喙 + 琥珀尾灯
func _build_collision_and_model() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var box := BoxShape3D.new()
		box.size = Vector3(1.85, 3.1, 1.35)
		col.shape = box
		col.position = Vector3(0.0, 1.55, 0.0)
		add_child(col)

	if get_node_or_null("ModelRoot") != null:
		return

	_model_root = Node3D.new()
	_model_root.name = "ModelRoot"
	add_child(_model_root)

	_brass_mat = StandardMaterial3D.new()
	_brass_mat.albedo_color = _base_brass_color
	_brass_mat.metallic = 0.78
	_brass_mat.roughness = 0.28

	_dish_mat = StandardMaterial3D.new()
	_dish_mat.albedo_color = _base_dish_color
	_dish_mat.roughness = 0.24
	_dish_mat.metallic = 0.12

	_rubber_mat = StandardMaterial3D.new()
	_rubber_mat.albedo_color = _base_rubber_color
	_rubber_mat.roughness = 0.72

	_steel_mat = StandardMaterial3D.new()
	_steel_mat.albedo_color = Color(0.24, 0.30, 0.34)
	_steel_mat.metallic = 0.82
	_steel_mat.roughness = 0.30

	_tail_lamp_mat = StandardMaterial3D.new()
	_tail_lamp_mat.albedo_color = Color(1.0, 0.74, 0.22)
	_tail_lamp_mat.emission_enabled = true
	_tail_lamp_mat.emission = Color(1.0, 0.66, 0.16)
	_tail_lamp_mat.emission_energy_multiplier = 2.6

	var dark_ring_mat := StandardMaterial3D.new()
	dark_ring_mat.albedo_color = Color(0.14, 0.18, 0.20)
	dark_ring_mat.metallic = 0.6
	dark_ring_mat.roughness = 0.45

	# 1. 三足细长铰接腿（前左右双腿 + 后稳定第三足，辨识度极高的修长剪影！）
	_legs.clear()
	_leg_calfs.clear()
	var leg_offsets: Array[Vector3] = [
		Vector3(0.32, 1.55, 0.28),
		Vector3(0.24, 1.55, -0.28),
		Vector3(-0.46, 1.55, 0.0),
	]
	for i in range(leg_offsets.size()):
		var hip := Node3D.new()
		hip.name = "LegHip_%d" % i
		hip.position = leg_offsets[i]
		_model_root.add_child(hip)

		var thigh := MeshInstance3D.new()
		var t_mesh := CylinderMesh.new()
		t_mesh.top_radius = 0.075
		t_mesh.bottom_radius = 0.055
		t_mesh.height = 0.90
		thigh.mesh = t_mesh
		thigh.position = Vector3(0.0, -0.42, 0.0)
		thigh.set_surface_override_material(0, _brass_mat)
		hip.add_child(thigh)

		var knee_ball := MeshInstance3D.new()
		var k_mesh := SphereMesh.new()
		k_mesh.radius = 0.10
		k_mesh.height = 0.20
		knee_ball.mesh = k_mesh
		knee_ball.position = Vector3(0.0, -0.84, 0.0)
		knee_ball.set_surface_override_material(0, _steel_mat)
		hip.add_child(knee_ball)

		var calf_pivot := Node3D.new()
		calf_pivot.position = Vector3(0.0, -0.84, 0.0)
		hip.add_child(calf_pivot)

		var calf := MeshInstance3D.new()
		var c_mesh := CylinderMesh.new()
		c_mesh.top_radius = 0.05
		c_mesh.bottom_radius = 0.038
		c_mesh.height = 0.80
		calf.mesh = c_mesh
		calf.position = Vector3(0.0, -0.38, 0.0)
		calf.set_surface_override_material(0, _steel_mat)
		calf_pivot.add_child(calf)

		var foot := MeshInstance3D.new()
		var f_mesh := BoxMesh.new()
		f_mesh.size = Vector3(0.36, 0.08, 0.18)
		foot.mesh = f_mesh
		foot.position = Vector3(0.08, -0.74, 0.0)
		foot.set_surface_override_material(0, _rubber_mat)
		calf_pivot.add_child(foot)

		_legs.append(hip)
		_leg_calfs.append(calf_pivot)

	# 2. 黄铜机身躯干与尾端提灯
	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	_body_pivot.position = Vector3(0.0, 1.72, 0.0)
	_model_root.add_child(_body_pivot)

	var torso := MeshInstance3D.new()
	var torso_mesh := CapsuleMesh.new()
	torso_mesh.radius = 0.48
	torso_mesh.height = 1.48
	torso.mesh = torso_mesh
	torso.rotation.z = deg_to_rad(68.0)
	torso.set_surface_override_material(0, _brass_mat)
	_body_pivot.add_child(torso)

	var chest_ring := MeshInstance3D.new()
	var cr_mesh := TorusMesh.new()
	cr_mesh.inner_radius = 0.40
	cr_mesh.outer_radius = 0.50
	chest_ring.mesh = cr_mesh
	chest_ring.rotation.y = deg_to_rad(90.0)
	chest_ring.position = Vector3(0.34, 0.10, 0.0)
	chest_ring.set_surface_override_material(0, _steel_mat)
	_body_pivot.add_child(chest_ring)

	# 尾端暖琥珀发光提灯（败北时切柔和绿光！）
	var tail_arm := MeshInstance3D.new()
	var ta_mesh := BoxMesh.new()
	ta_mesh.size = Vector3(0.62, 0.09, 0.09)
	tail_arm.mesh = ta_mesh
	tail_arm.position = Vector3(-0.82, 0.24, 0.0)
	tail_arm.rotation.z = deg_to_rad(-24.0)
	tail_arm.set_surface_override_material(0, _steel_mat)
	_body_pivot.add_child(tail_arm)

	var tail_lamp := MeshInstance3D.new()
	var tl_mesh := SphereMesh.new()
	tl_mesh.radius = 0.25
	tl_mesh.height = 0.50
	tail_lamp.mesh = tl_mesh
	tail_lamp.position = Vector3(-1.12, 0.34, 0.0)
	tail_lamp.set_surface_override_material(0, _tail_lamp_mat)
	_body_pivot.add_child(tail_lamp)

	var lamp_cage := MeshInstance3D.new()
	var lc_mesh := TorusMesh.new()
	lc_mesh.inner_radius = 0.22
	lc_mesh.outer_radius = 0.28
	lamp_cage.mesh = lc_mesh
	lamp_cage.position = Vector3(-1.12, 0.34, 0.0)
	lamp_cage.set_surface_override_material(0, dark_ring_mat)
	_body_pivot.add_child(lamp_cage)

	_tail_light = OmniLight3D.new()
	_tail_light.position = Vector3(-1.12, 0.34, 0.35)
	_tail_light.light_color = Color(1.0, 0.72, 0.24)
	_tail_light.light_energy = 1.8
	_tail_light.omni_range = 6.5
	_body_pivot.add_child(_tail_light)

	# 3. 长弯脖 + 倾斜瓷白听诊盘头 + 暗红橡胶锤喙
	_neck_pivot = Node3D.new()
	_neck_pivot.name = "NeckPivot"
	_neck_pivot.position = Vector3(0.56, 0.26, 0.0)
	_body_pivot.add_child(_neck_pivot)

	var neck := MeshInstance3D.new()
	var n_mesh := CylinderMesh.new()
	n_mesh.top_radius = 0.085
	n_mesh.bottom_radius = 0.13
	n_mesh.height = 1.45
	neck.mesh = n_mesh
	neck.position = Vector3(0.18, 0.68, 0.0)
	neck.rotation.z = deg_to_rad(-16.0)
	neck.set_surface_override_material(0, _brass_mat)
	_neck_pivot.add_child(neck)

	_head_pivot = Node3D.new()
	_head_pivot.name = "HeadPivot"
	_head_pivot.position = Vector3(0.38, 1.38, 0.0)
	_neck_pivot.add_child(_head_pivot)

	# 倾斜的瓷白听诊盘头（圆盘背衬 + 内黑膜 + 铜箍）
	var dish := MeshInstance3D.new()
	var d_mesh := CylinderMesh.new()
	d_mesh.top_radius = 0.50
	d_mesh.bottom_radius = 0.44
	d_mesh.height = 0.18
	d_mesh.radial_segments = 24
	dish.mesh = d_mesh
	dish.rotation = Vector3(0.0, 0.0, deg_to_rad(-62.0))
	dish.set_surface_override_material(0, _dish_mat)
	_head_pivot.add_child(dish)

	var dish_rim := MeshInstance3D.new()
	var dr_mesh := TorusMesh.new()
	dr_mesh.inner_radius = 0.44
	dr_mesh.outer_radius = 0.52
	dish_rim.mesh = dr_mesh
	dish_rim.rotation = Vector3(0.0, deg_to_rad(90.0), deg_to_rad(28.0))
	dish_rim.set_surface_override_material(0, _brass_mat)
	_head_pivot.add_child(dish_rim)

	var membrane := MeshInstance3D.new()
	var m_mesh := CylinderMesh.new()
	m_mesh.top_radius = 0.34
	m_mesh.bottom_radius = 0.34
	m_mesh.height = 0.06
	membrane.mesh = m_mesh
	membrane.position = Vector3(0.09, -0.04, 0.0)
	membrane.rotation = Vector3(0.0, 0.0, deg_to_rad(-62.0))
	membrane.set_surface_override_material(0, dark_ring_mat)
	_head_pivot.add_child(membrane)

	# 暗红橡胶锤喙（前伸长杆 + 圆柱橡胶锤头！）
	_beak_pivot = Node3D.new()
	_beak_pivot.name = "BeakPivot"
	_beak_pivot.position = Vector3(0.24, -0.06, 0.0)
	_head_pivot.add_child(_beak_pivot)

	var beak_rod := MeshInstance3D.new()
	var br_mesh := BoxMesh.new()
	br_mesh.size = Vector3(0.95, 0.10, 0.10)
	beak_rod.mesh = br_mesh
	beak_rod.position = Vector3(0.46, 0.0, 0.0)
	beak_rod.set_surface_override_material(0, _steel_mat)
	_beak_pivot.add_child(beak_rod)

	var mallet := MeshInstance3D.new()
	var ml_mesh := CylinderMesh.new()
	ml_mesh.top_radius = 0.18
	ml_mesh.bottom_radius = 0.18
	ml_mesh.height = 0.42
	mallet.mesh = ml_mesh
	mallet.position = Vector3(0.96, -0.03, 0.0)
	mallet.set_surface_override_material(0, _rubber_mat)
	_beak_pivot.add_child(mallet)

	# 4. 听诊声波锥光束（LISTEN_LUMP 时向下照亮正在测听的鼓包！）
	_listen_beam = MeshInstance3D.new()
	var lb_mesh := CylinderMesh.new()
	lb_mesh.top_radius = 0.18
	lb_mesh.bottom_radius = 0.72
	lb_mesh.height = 2.6
	_listen_beam.mesh = lb_mesh
	var lb_mat := StandardMaterial3D.new()
	lb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lb_mat.albedo_color = Color(1.0, 0.80, 0.24, 0.34)
	_listen_beam.set_surface_override_material(0, lb_mat)
	_listen_beam.position = Vector3(0.95, 1.35, 0.20)
	_listen_beam.visible = false
	_model_root.add_child(_listen_beam)

	# 5. D-83 红色激光锁定线（PISTON_DASH_TELEGRAPH 专用）
	_red_laser = MeshInstance3D.new()
	_red_laser.name = "D83RedLaser"
	_red_laser.top_level = true
	var laser_box := BoxMesh.new()
	laser_box.size = Vector3(1.0, 0.09, 0.09)
	_red_laser.mesh = laser_box
	_laser_mat = StandardMaterial3D.new()
	_laser_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_laser_mat.albedo_color = Color(1.0, 0.16, 0.14, 0.92)
	_red_laser.set_surface_override_material(0, _laser_mat)
	_red_laser.visible = false
	add_child(_red_laser)

	# 6. P2 钢栅廊道 OVERHEAD_DROP 垂直红线预告
	_drop_laser = MeshInstance3D.new()
	_drop_laser.name = "OverheadDropLaser"
	_drop_laser.top_level = true
	var d_box := BoxMesh.new()
	d_box.size = Vector3(0.24, 5.4, 0.10)
	_drop_laser.mesh = d_box
	var d_mat := StandardMaterial3D.new()
	d_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	d_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	d_mat.albedo_color = Color(1.0, 0.34, 0.16, 0.56)
	_drop_laser.set_surface_override_material(0, d_mat)
	_drop_laser.visible = false
	add_child(_drop_laser)

	# 7. 头顶蓄力提示标签
	_telegraph_crest = Label3D.new()
	_telegraph_crest.text = ""
	_telegraph_crest.font_size = 42
	_telegraph_crest.pixel_size = 0.012
	_telegraph_crest.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_telegraph_crest.no_depth_test = true
	_telegraph_crest.outline_size = 8
	_telegraph_crest.outline_modulate = Color(0.05, 0.08, 0.10, 0.95)
	_telegraph_crest.position = Vector3(0.0, 4.15, 0.35)
	if _popup_font != null:
		_telegraph_crest.font = _popup_font
	add_child(_telegraph_crest)

	# 8. B+LB 失衡打滑青金光环
	_skid_aura = MeshInstance3D.new()
	var aura_mesh := TorusMesh.new()
	aura_mesh.inner_radius = 1.25
	aura_mesh.outer_radius = 1.50
	_skid_aura.mesh = aura_mesh
	_skid_aura.position = Vector3(0.0, 1.55, 0.0)
	_skid_aura.rotation.x = deg_to_rad(90.0)
	var aura_mat := StandardMaterial3D.new()
	aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aura_mat.albedo_color = Color(0.32, 0.96, 1.0, 0.85)
	_skid_aura.set_surface_override_material(0, aura_mat)
	_skid_aura.visible = false
	add_child(_skid_aura)


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
	_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	_skid_wall_bounce_cd = maxf(0.0, _skid_wall_bounce_cd - delta)
	stun_timer = maxf(0.0, stun_timer - delta)

	if state == BossState.DEFEATED:
		velocity = velocity.move_toward(Vector3.ZERO, 16.0 * delta)
		global_position.y = maxf(ARENA_MIN_Y, global_position.y - 16.0 * delta)
		_refresh_visual_state(delta)
		return

	if _player_ref != null and is_instance_valid(_player_ref) and state in [
		BossState.PATROL,
		BossState.CALIPER_JAB_TELEGRAPH,
		BossState.PRESSURE_LOB_TELEGRAPH,
		BossState.PISTON_DASH_TELEGRAPH,
	]:
		var dx: float = _player_ref.global_position.x - global_position.x
		if absf(dx) > 0.35:
			_facing = 1.0 if dx > 0.0 else -1.0

	match state:
		BossState.PATROL:
			_tick_patrol(delta)
		BossState.CALIPER_JAB_TELEGRAPH:
			_tick_caliper_telegraph(delta)
		BossState.CALIPER_JAB_ACTIVE:
			_tick_caliper_active(delta)
		BossState.PRESSURE_LOB_TELEGRAPH:
			_tick_lob_telegraph(delta)
		BossState.PRESSURE_LOB_FIRE:
			_tick_lob_fire(delta)
		BossState.SEED_SEAM_PRESSURE:
			_tick_seed_seam_pressure(delta)
		BossState.LISTEN_LUMP:
			_tick_listen_lump(delta)
		BossState.PECK_LUMP:
			_tick_peck_lump(delta)
		BossState.PISTON_DASH_TELEGRAPH:
			_tick_piston_telegraph(delta)
		BossState.PISTON_DASH_ACTIVE:
			_tick_piston_active(delta)
		BossState.OVERHEAD_HOP_UP:
			_tick_overhead_hop_up(delta)
		BossState.OVERHEAD_AIM:
			_tick_overhead_aim(delta)
		BossState.OVERHEAD_DROP:
			_tick_overhead_drop(delta)
		BossState.SKIDDING:
			_tick_skidding(delta)
		BossState.STUNNED:
			_tick_stunned(delta)
		BossState.VACUUM_ALARM:
			_tick_vacuum_alarm(delta)

	_apply_arena_motion(delta)
	_refresh_visual_state(delta)


func _tick_patrol(delta: float) -> void:
	is_telegraphing = false
	is_parryable = false
	player_launched = false
	is_flung = false
	attack_weight = &"light"
	var spd: float = PATROL_SPEED_P2 if phase == 2 else PATROL_SPEED_P1
	var desired_dir: float = _facing
	if _player_ref != null and is_instance_valid(_player_ref):
		var dist: float = absf(_player_ref.global_position.x - global_position.x)
		if dist < 4.2:
			desired_dir = -_facing * 0.65
		elif dist > 9.0:
			desired_dir = _facing
		else:
			desired_dir = _facing * 0.35
	velocity.x = move_toward(velocity.x, desired_dir * spd, 20.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_choose_next_move()


func _choose_next_move() -> void:
	var cycle: Array[StringName] = MOVE_CYCLE_P2 if phase == 2 else MOVE_CYCLE_P1
	var move_name: StringName = cycle[_move_idx % cycle.size()]
	_move_idx += 1

	match move_name:
		&"CALIPER_JAB":
			attack_weight = &"light"
			is_telegraphing = true
			is_parryable = true
			_charge_dir = _facing
			_enter_state(BossState.CALIPER_JAB_TELEGRAPH, CALIPER_TELEGRAPH_P2 if phase == 2 else CALIPER_TELEGRAPH_P1)
			if audio_chime != null:
				audio_chime.play_beetle_bell_ring()
		&"PRESSURE_LOB":
			_enter_state(BossState.PRESSURE_LOB_TELEGRAPH, 0.50)
			is_telegraphing = true
			if audio_chime != null:
				audio_chime.play_beetle_steam_chug()
		&"SEED_SEAM_PRESSURE":
			_enter_state(BossState.SEED_SEAM_PRESSURE, 0.72)
		&"LISTEN_AND_PECK":
			if _begin_listen_nearest_lump():
				return
			# 没有可听鼓包时顺手改用钳喙轻啄
			attack_weight = &"light"
			is_telegraphing = true
			is_parryable = true
			_charge_dir = _facing
			_enter_state(BossState.CALIPER_JAB_TELEGRAPH, CALIPER_TELEGRAPH_P2 if phase == 2 else CALIPER_TELEGRAPH_P1)
		&"PISTON_DASH":
			start_piston_dash()
		&"OVERHEAD_DROP":
			_enter_state(BossState.OVERHEAD_HOP_UP, 0.65)
			velocity.y = 19.5
			if _player_ref != null and is_instance_valid(_player_ref):
				_overhead_target_x = clampf(_player_ref.global_position.x, -6.2, 6.2)
			else:
				_overhead_target_x = 0.0
			boss_feedback.emit("铁鹭跳上钢栅廊道！留意垂直落点预告！", Color(1.0, 0.74, 0.28))
			if audio_chime != null:
				audio_chime.play_bounce_boing()


func start_piston_dash() -> void:
	attack_weight = &"heavy"
	is_telegraphing = true
	is_parryable = true
	if _player_ref != null and is_instance_valid(_player_ref):
		_charge_dir = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0
	else:
		_charge_dir = _facing
	_facing = _charge_dir
	_enter_state(BossState.PISTON_DASH_TELEGRAPH, PISTON_TELEGRAPH_P2 if phase == 2 else PISTON_TELEGRAPH_P1)
	boss_feedback.emit("D-83 红激光锁定！看准 [B+LB] 弹滑铁鹭撞橙墙扫爆预热暗管！", Color(1.0, 0.42, 0.26))
	if audio_chime != null:
		audio_chime.play_brass_band_snap()


func _begin_listen_nearest_lump() -> bool:
	if _arena_ctrl == null or not _arena_ctrl.has_method("pick_lump_for_heron_listen"):
		return false
	var info: Dictionary = _arena_ctrl.call("pick_lump_for_heron_listen", global_position.x) as Dictionary
	if info.is_empty():
		return false
	_target_lump_id = int(info.get("id", -1))
	_target_lump_x = float(info.get("x", 0.0))
	_facing = 1.0 if _target_lump_x >= global_position.x else -1.0
	_enter_state(BossState.LISTEN_LUMP, 0.90)
	boss_feedback.emit("铁鹭伏头测听鼓包！趁机按 Y 预热实包可骗它自爆！", Color(1.0, 0.86, 0.34))
	return true


func _tick_caliper_telegraph(delta: float) -> void:
	velocity.x = move_toward(velocity.x, -_charge_dir * 1.4, 16.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_state(BossState.CALIPER_JAB_ACTIVE, 0.34)
		velocity.x = _charge_dir * CALIPER_JAB_SPEED


func _tick_caliper_active(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0:
		is_telegraphing = false
		is_parryable = false
		_enter_state(BossState.PATROL, 1.25 if phase == 2 else 1.55)


func _tick_lob_telegraph(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_lob_shots_left = 2 if phase == 2 else 1
		_lob_shot_cd = 0.0
		_enter_state(BossState.PRESSURE_LOB_FIRE, 0.82)


func _tick_lob_fire(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
	_lob_shot_cd -= delta
	if _lob_shots_left > 0 and _lob_shot_cd <= 0.0:
		_spawn_pressure_rivet()
		_lob_shots_left -= 1
		_lob_shot_cd = 0.32
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_state(BossState.PATROL, 1.25 if phase == 2 else 1.65)


func _spawn_pressure_rivet() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var proj := EnemyProjectile.new()
	proj.name = "PressureRivetShot"
	proj.owner_enemy = self
	proj.can_swallow = true
	proj.hit_source = &"swallow_shot"

	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.38
	col.shape = sph
	proj.add_child(col)

	var orb := MeshInstance3D.new()
	orb.name = "OrbMesh"
	var m := SphereMesh.new()
	m.radius = 0.36
	m.height = 0.72
	orb.mesh = m
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.56, 0.18)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.52, 0.14)
	mat.emission_energy_multiplier = 2.2
	orb.set_surface_override_material(0, mat)
	proj.add_child(orb)

	# 铆钉黄铜箍，区分可吞敌弹
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.32
	tm.outer_radius = 0.40
	ring.mesh = tm
	ring.rotation.x = deg_to_rad(90.0)
	ring.set_surface_override_material(0, _brass_mat)
	proj.add_child(ring)

	parent_node.add_child(proj)
	var aim_x: float = _facing
	if _player_ref != null and is_instance_valid(_player_ref):
		aim_x = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0
	proj.global_position = Vector3(global_position.x + aim_x * 1.15, maxf(1.05, global_position.y + 1.10), 0.0)
	proj.velocity = Vector3(aim_x * (RIVET_SPEED + (1.4 if phase == 2 else 0.0)), 0.0, 0.0)
	if audio_chime != null:
		audio_chime.play_bounce_boing()


func _tick_seed_seam_pressure(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		if _arena_ctrl != null and _arena_ctrl.has_method("replenish_real_lumps_if_low"):
			var seeded: int = int(_arena_ctrl.call("replenish_real_lumps_if_low"))
			if seeded > 0:
				_spawn_boss_popup("补埋鼓包 ×%d" % seeded, Color(0.98, 0.80, 0.34))
				if audio_chime != null:
					audio_chime.play_beetle_steam_chug()
		_enter_state(BossState.PATROL, 1.15 if phase == 2 else 1.45)


func _tick_listen_lump(delta: float) -> void:
	var dx: float = _target_lump_x - global_position.x
	if absf(dx) > 1.45:
		_facing = 1.0 if dx > 0.0 else -1.0
		velocity.x = move_toward(velocity.x, _facing * 6.8, 22.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 26.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_state(BossState.PECK_LUMP, 0.34)
		velocity.x = 0.0
		if _arena_ctrl != null and _arena_ctrl.has_method("on_heron_peck_lump"):
			_arena_ctrl.call("on_heron_peck_lump", _target_lump_id)


func _tick_peck_lump(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		if state == BossState.PECK_LUMP:
			_enter_state(BossState.PATROL, 1.25 if phase == 2 else 1.55)


func _tick_piston_telegraph(delta: float) -> void:
	# 前段红激光追踪玩家朝向，最后 0.25s 锁定方向以便玩家反应 B+LB 或跃躲
	if _state_timer > 0.25 and _player_ref != null and is_instance_valid(_player_ref):
		var dx: float = _player_ref.global_position.x - global_position.x
		if absf(dx) > 0.25:
			_charge_dir = 1.0 if dx > 0.0 else -1.0
			_facing = _charge_dir
	velocity.x = move_toward(velocity.x, -_charge_dir * 1.8, 18.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_state(BossState.PISTON_DASH_ACTIVE, 0.96)
		var spd: float = PISTON_DASH_SPEED_P2 if phase == 2 else PISTON_DASH_SPEED_P1
		velocity = Vector3(_charge_dir * spd, 0.0, 0.0)


func _tick_piston_active(delta: float) -> void:
	_state_timer -= delta
	if _state_timer <= 0.0 or global_position.x <= ARENA_MIN_X + 0.25 or global_position.x >= ARENA_MAX_X - 0.25:
		is_telegraphing = false
		is_parryable = false
		attack_weight = &"light"
		velocity.x *= 0.22
		_enter_state(BossState.PATROL, 1.35 if phase == 2 else 1.70)


func _tick_overhead_hop_up(delta: float) -> void:
	var dx: float = _overhead_target_x - global_position.x
	velocity.x = clampf(dx * 3.8, -11.5, 11.5)
	_state_timer -= delta
	if global_position.y >= CATWALK_Y and velocity.y <= 1.0:
		global_position.y = CATWALK_Y
		velocity = Vector3.ZERO
		_enter_state(BossState.OVERHEAD_AIM, 0.72)
	elif _state_timer <= 0.0 and global_position.y < CATWALK_Y:
		global_position.y = CATWALK_Y
		velocity = Vector3.ZERO
		_enter_state(BossState.OVERHEAD_AIM, 0.72)


func _tick_overhead_aim(delta: float) -> void:
	# 在 y=5.0m 钢栅廊道上对准玩家 X，留足横移或诱导落到预热实包上的时间！
	if _state_timer > 0.22 and _player_ref != null and is_instance_valid(_player_ref):
		_overhead_target_x = clampf(_player_ref.global_position.x, -6.2, 6.2)
	global_position.x = move_toward(global_position.x, _overhead_target_x, 7.5 * delta)
	global_position.y = CATWALK_Y
	velocity = Vector3.ZERO
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_state(BossState.OVERHEAD_DROP, 0.90)
		velocity = Vector3(0.0, -24.0, 0.0)


func _tick_overhead_drop(delta: float) -> void:
	velocity.y -= 28.0 * delta
	_state_timer -= delta
	if global_position.y <= ARENA_MIN_Y + 0.05:
		global_position.y = ARENA_MIN_Y
		velocity = Vector3.ZERO
		camera_shake_requested.emit(0.32, 0.22)
		if audio_chime != null:
			audio_chime.play_heavy_clash_boom()
		if _arena_ctrl != null and _arena_ctrl.has_method("on_heron_overhead_slam"):
			_arena_ctrl.call("on_heron_overhead_slam", global_position.x)
		if state == BossState.OVERHEAD_DROP:
			_enter_state(BossState.PATROL, 1.35)


func _tick_skidding(delta: float) -> void:
	_skid_timer -= delta
	# 细腿低摩擦滑行保持高速，直到弹完橙墙扫过暗管或时间耗尽
	var min_spd: float = 16.5
	if absf(velocity.x) < min_spd:
		var dir_x: float = 1.0 if velocity.x >= 0.0 else -1.0
		velocity.x = dir_x * min_spd
	if _skid_timer <= 0.0:
		player_launched = false
		is_flung = false
		if _skid_pipe_damage_dealt == 0:
			boss_feedback.emit("打滑结束！先按 Y 预热实包再 B+LB 弹墙链爆（8~18 HP）！", Color(0.95, 0.84, 0.42))
		_enter_state(BossState.STUNNED, 1.15)


func _tick_stunned(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		player_launched = false
		is_flung = false
		_enter_state(BossState.PATROL, 1.05)


func _tick_vacuum_alarm(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 24.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_state(BossState.PATROL, 1.10)


func _apply_arena_motion(delta: float) -> void:
	var on_catwalk_hold: bool = (state == BossState.OVERHEAD_AIM)
	if not on_catwalk_hold:
		if global_position.y > ARENA_MIN_Y:
			velocity.y -= NORMAL_GRAVITY * delta
		elif velocity.y < 0.0:
			velocity.y = 0.0

	global_position += velocity * delta
	global_position.z = 0.0

	# 左右墙与 ORANGE_BOUNCE 橙垫反弹（SKIDDING 时弹回横扫整条 10.5m 暗管！）
	if global_position.x <= ARENA_MIN_X:
		global_position.x = ARENA_MIN_X
		if state == BossState.SKIDDING:
			_handle_skid_orange_bounce(1.0)
		else:
			velocity.x = maxf(0.0, velocity.x)
	elif global_position.x >= ARENA_MAX_X:
		global_position.x = ARENA_MAX_X
		if state == BossState.SKIDDING:
			_handle_skid_orange_bounce(-1.0)
		else:
			velocity.x = minf(0.0, velocity.x)

	if global_position.y < ARENA_MIN_Y:
		global_position.y = ARENA_MIN_Y
		velocity.y = maxf(0.0, velocity.y)
	elif global_position.y > ARENA_MAX_Y:
		global_position.y = ARENA_MAX_Y
		velocity.y = minf(0.0, velocity.y)


func _handle_skid_orange_bounce(normal_x: float) -> void:
	if _skid_wall_bounce_cd > 0.0:
		velocity.x = normal_x * absf(velocity.x)
		return
	_skid_wall_bounce_cd = 0.14
	_skid_wall_bounces += 1
	velocity.x = normal_x * SKID_LAUNCH_SPEED
	_facing = normal_x
	if _arena_ctrl != null and _arena_ctrl.has_method("trigger_orange_wall_bounce_fx"):
		_arena_ctrl.call("trigger_orange_wall_bounce_fx", normal_x)
	if audio_chime != null:
		audio_chime.play_bounce_boing()
	camera_shake_requested.emit(0.32, 0.18)
	_spawn_boss_popup("橙垫反弹!", Color(1.0, 0.62, 0.18))
	if _skid_wall_bounces >= 2:
		# 两次弹墙横扫足够清掉全场预热管，收尾短暂眩晕
		_skid_timer = minf(_skid_timer, 0.45)


func _enter_state(next_state: BossState, duration: float) -> void:
	state = next_state
	_state_timer = duration
	if next_state == BossState.STUNNED:
		stun_timer = duration
		is_telegraphing = false
		is_parryable = false
		attack_weight = &"light"
	elif next_state == BossState.SKIDDING:
		is_telegraphing = false
		is_parryable = false
		attack_weight = &"light"
		player_launched = true
		is_flung = true
		_skid_timer = duration
		_skid_wall_bounces = 0
		_skid_pipe_damage_dealt = 0
		_skid_wall_bounce_cd = 0.0
	elif next_state not in [
		BossState.CALIPER_JAB_TELEGRAPH,
		BossState.CALIPER_JAB_ACTIVE,
		BossState.PISTON_DASH_TELEGRAPH,
		BossState.PISTON_DASH_ACTIVE,
	]:
		is_telegraphing = false
		is_parryable = false
		attack_weight = &"light"


## ★ B+LB 重钟顶飞 D-83 活塞重冲：三条细腿失衡打滑撞向 ORANGE_BOUNCE 橙垫，反弹横扫预热蒸汽管！
func on_heavy_parried(player_pos: Vector3, aim_dir: Vector3 = Vector3.RIGHT) -> void:
	if is_defeated or permanently_defeated:
		return
	var dir_x: float = signf(aim_dir.x)
	if absf(dir_x) < 0.1:
		dir_x = 1.0 if global_position.x >= player_pos.x else -1.0
	# 若方向太弱，默认朝更近的橙墙/预热暗管猛滑过去！
	if _arena_ctrl != null and _arena_ctrl.has_method("get_preferred_skid_dir"):
		dir_x = float(_arena_ctrl.call("get_preferred_skid_dir", global_position.x, dir_x))
	velocity = Vector3(dir_x * SKID_LAUNCH_SPEED, 0.0, 0.0)
	_facing = dir_x
	if _arena_ctrl != null and _arena_ctrl.has_method("on_boss_skid_started"):
		_arena_ctrl.call("on_boss_skid_started")
	_enter_state(BossState.SKIDDING, SKID_MAX_DURATION)
	skid_started.emit(velocity)
	_spawn_boss_popup("失衡打滑!", Color(1.0, 0.88, 0.28))
	boss_feedback.emit("B+LB 重钟震滑！铁鹭失衡撞向橙色反弹墙扫爆预热暗管！", Color(1.0, 0.86, 0.26))
	camera_shake_requested.emit(0.42, 0.24)
	hitstop_requested.emit(0.06)


## 轻 LB 弹反成功（橡胶锤喙轻啄）→ 1.1s 眩晕；若重冲误传 heavy 则转交打滑
func on_parried(player_pos: Vector3, parry_tier: StringName = &"light") -> void:
	if is_defeated or permanently_defeated:
		return
	if parry_tier == &"heavy" and (state == BossState.PISTON_DASH_TELEGRAPH or state == BossState.PISTON_DASH_ACTIVE):
		on_heavy_parried(player_pos, Vector3(1.0 if global_position.x >= player_pos.x else -1.0, 0.0, 0.0))
		return
	velocity = Vector3.ZERO
	_enter_state(BossState.STUNNED, 1.10)
	_spawn_boss_popup("弹反晕 1.1s!", Color(0.55, 0.96, 1.0))
	boss_feedback.emit("轻 LB 弹反锤喙成功！铁鹭眩晕 1.1s！", Color(0.52, 0.95, 1.0))


## 被预热蒸汽管链爆击中（B+LB 打滑扫管 / 铁鹭自啄预热实包 / 远距 D-60 点爆）
func on_pipe_chain_blast(chain_count: int, total_dmg: int, blast_origin: Vector3, keep_skidding: bool = false) -> void:
	if is_defeated or permanently_defeated:
		return
	if not keep_skidding:
		var away_x: float = 1.0 if global_position.x >= blast_origin.x else -1.0
		velocity = Vector3(away_x * 6.0, 9.2, 0.0)
		player_launched = false
		is_flung = false
		if state != BossState.VACUUM_ALARM and state != BossState.DEFEATED:
			_enter_state(BossState.STUNNED, 1.35)
	_spawn_boss_popup("管爆 ×%d! -%d" % [chain_count, total_dmg], Color(1.0, 0.44, 0.16))
	camera_shake_requested.emit(minf(0.66, 0.30 + 0.09 * float(chain_count)), 0.28)
	hitstop_requested.emit(0.06)


func apply_stun(duration: float, knock_dir: Vector3) -> void:
	if is_defeated or permanently_defeated or state == BossState.VACUUM_ALARM or state == BossState.SKIDDING:
		return
	velocity.x = signf(knock_dir.x) * 4.2 if absf(knock_dir.x) > 0.05 else velocity.x
	_enter_state(BossState.STUNNED, maxf(stun_timer, duration))


## 统一伤害结算（严守 44 + 44 硬锁转阶段！）
func apply_damage_with_phase_lock(amount: int, _source: StringName = &"") -> int:
	if amount <= 0 or is_defeated or permanently_defeated or state == BossState.VACUUM_ALARM:
		return 0
	_hurt_flash_timer = 0.14
	var old_hp: int = hp
	if phase == 1 and hp - amount <= PHASE_2_THRESHOLD:
		hp = PHASE_2_THRESHOLD
		phase = 2
		var locked_dealt: int = old_hp - hp
		_enter_state(BossState.VACUUM_ALARM, 1.20)
		hp_changed.emit(hp, max_hp, phase)
		phase_changed.emit(phase)
		vacuum_alarm_triggered.emit()
		_spawn_boss_popup("P2 真空抽气!", Color(0.42, 0.94, 1.0))
		boss_feedback.emit("P2 舱底抽成 1.0g 真空！开伞零升力 · 钢栅与立柱可骨传导 Y 声呐！（硬锁 44 HP）", Color(0.44, 0.92, 1.0))
		if audio_chime != null:
			audio_chime.play_heavy_clash_boom()
		return locked_dealt

	hp = maxi(0, hp - amount)
	var dealt: int = old_hp - hp
	hp_changed.emit(hp, max_hp, phase)
	if hp <= 0:
		_enter_defeated()
	return dealt


## 鸭子类型受击接口：X/J 固定 2 HP、D-60 压力核反吐 5 HP + 0.85s 眩晕
func take_damage(amount: int, hit_dir: Vector3, _cause_stun: bool = false, ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
	if is_defeated or permanently_defeated or state == BossState.VACUUM_ALARM:
		return false
	if _hit_cooldown > 0.0 and not ignore_cooldown:
		return false

	var final_dmg: int = amount
	if hit_source == &"whip":
		final_dmg = 2
		_hit_cooldown = 0.18
	elif hit_source == &"swallow_shot":
		final_dmg = 5
		_hit_cooldown = 0.10
		if state != BossState.SKIDDING:
			_enter_state(BossState.STUNNED, 0.85)
	elif hit_source == &"iron_ball" or hit_source == &"iron_jet":
		final_dmg = 3
		_hit_cooldown = 0.28
	else:
		_hit_cooldown = 0.12

	var dealt: int = apply_damage_with_phase_lock(final_dmg, hit_source)
	if dealt > 0:
		if state != BossState.SKIDDING and state != BossState.DEFEATED and state != BossState.VACUUM_ALARM:
			velocity.x += signf(hit_dir.x) * 2.0
		_spawn_boss_popup("-%d" % dealt, Color(1.0, 0.90, 0.44))
		return true
	return false


func _enter_defeated() -> void:
	is_defeated = true
	permanently_defeated = true
	is_telegraphing = false
	is_parryable = false
	player_launched = false
	is_flung = false
	velocity = Vector3.ZERO
	_enter_state(BossState.DEFEATED, 0.0)
	if audio_chime != null:
		audio_chime.play_beetle_pass_sigh()
	defeated_signal.emit()
	_spawn_boss_popup("绿灯鞠躬 · 检漏合格", Color(0.46, 0.98, 0.66))
	boss_feedback.emit("「潜压测漏鹭」点亮尾端绿灯低头鞠躬！（按 R 可重打）", Color(0.46, 0.98, 0.66))


## D-72 / T 脱战复位（保留 permanently_defeated！）
func escape_reset() -> void:
	velocity = Vector3.ZERO
	global_position = _spawn_pos
	player_launched = false
	is_flung = false
	is_telegraphing = false
	is_parryable = false
	stun_timer = 0.0
	if permanently_defeated:
		is_defeated = true
		hp = 0
		_enter_state(BossState.DEFEATED, 0.0)
		hp_changed.emit(hp, max_hp, phase)
		return
	hp = MAX_HP
	phase = 1
	is_defeated = false
	_move_idx = 0
	_enter_state(BossState.PATROL, 1.25)
	hp_changed.emit(hp, max_hp, phase)


## R 彻底重打复位（清空 permanently_defeated，回 88/88 P1）
func full_retry_reset() -> void:
	permanently_defeated = false
	is_defeated = false
	hp = MAX_HP
	phase = 1
	velocity = Vector3.ZERO
	global_position = _spawn_pos
	player_launched = false
	is_flung = false
	is_telegraphing = false
	is_parryable = false
	stun_timer = 0.0
	_hit_cooldown = 0.0
	_hurt_flash_timer = 0.0
	_skid_pipe_damage_dealt = 0
	_skid_wall_bounces = 0
	_move_idx = 0
	_enter_state(BossState.PATROL, 1.25)
	hp_changed.emit(hp, max_hp, phase)


func _refresh_visual_state(delta: float) -> void:
	if _model_root == null:
		return
	# 翻转朝向（默认面向 +X，向左乘 -1 缩放）
	_model_root.scale.x = 1.0 if _facing >= 0.0 else -1.0

	# 黄铜躯干配色反馈
	if _brass_mat != null:
		if _hurt_flash_timer > 0.0:
			_brass_mat.albedo_color = Color(1.0, 0.96, 0.86)
			_brass_mat.emission_enabled = true
			_brass_mat.emission = Color(1.0, 0.90, 0.45)
			_brass_mat.emission_energy_multiplier = 1.8
		elif state == BossState.PISTON_DASH_TELEGRAPH or state == BossState.PISTON_DASH_ACTIVE:
			_brass_mat.albedo_color = Color(0.96, 0.34, 0.16)
			_brass_mat.emission_enabled = true
			_brass_mat.emission = Color(1.0, 0.28, 0.10)
			_brass_mat.emission_energy_multiplier = 1.2
		elif state == BossState.CALIPER_JAB_TELEGRAPH or state == BossState.CALIPER_JAB_ACTIVE:
			_brass_mat.albedo_color = Color(0.98, 0.82, 0.26)
			_brass_mat.emission_enabled = true
			_brass_mat.emission = Color(1.0, 0.80, 0.22)
			_brass_mat.emission_energy_multiplier = 0.85
		elif state == BossState.DEFEATED:
			_brass_mat.albedo_color = Color(0.68, 0.64, 0.48)
			_brass_mat.emission_enabled = false
		else:
			_brass_mat.albedo_color = _base_brass_color
			_brass_mat.emission_enabled = false

	# 尾端提灯：常态暖琥珀 / P2 真空偏青白 / 败北温柔翡翠绿灯！
	if _tail_lamp_mat != null and _tail_light != null:
		if state == BossState.DEFEATED:
			var g_col := Color(0.32, 0.96, 0.56)
			_tail_lamp_mat.albedo_color = g_col
			_tail_lamp_mat.emission = g_col
			_tail_lamp_mat.emission_energy_multiplier = 2.6 + 0.5 * sin(_anim_time * 2.4)
			_tail_light.light_color = g_col
			_tail_light.light_energy = 2.4
		elif state == BossState.PISTON_DASH_TELEGRAPH or state == BossState.PISTON_DASH_ACTIVE:
			var r_col := Color(1.0, 0.24, 0.16)
			_tail_lamp_mat.albedo_color = r_col
			_tail_lamp_mat.emission = r_col
			_tail_lamp_mat.emission_energy_multiplier = 3.8
			_tail_light.light_color = r_col
			_tail_light.light_energy = 3.0
		elif phase == 2:
			var p2_col := Color(0.42, 0.92, 1.0)
			_tail_lamp_mat.albedo_color = p2_col
			_tail_lamp_mat.emission = p2_col
			_tail_lamp_mat.emission_energy_multiplier = 2.8
			_tail_light.light_color = p2_col
			_tail_light.light_energy = 2.1
		else:
			var a_col := Color(1.0, 0.72, 0.22)
			_tail_lamp_mat.albedo_color = a_col
			_tail_lamp_mat.emission = a_col
			_tail_lamp_mat.emission_energy_multiplier = 2.5
			_tail_light.light_color = a_col
			_tail_light.light_energy = 1.9

	# 躯干姿态：伏头听包 / 红激光压低冲锋 / 打滑后仰 / 败北优雅深鞠躬！
	if _body_pivot != null and _neck_pivot != null and _head_pivot != null:
		var target_body_y: float = 1.72
		var target_body_rot: float = 0.0
		var target_neck_rot: float = 0.0
		var target_head_rot: float = 0.0
		match state:
			BossState.LISTEN_LUMP:
				target_body_y = 1.38
				target_body_rot = deg_to_rad(-18.0)
				target_neck_rot = deg_to_rad(-54.0)
				target_head_rot = deg_to_rad(-28.0)
			BossState.PECK_LUMP:
				target_body_y = 1.24
				target_body_rot = deg_to_rad(-28.0)
				target_neck_rot = deg_to_rad(-76.0)
				target_head_rot = deg_to_rad(-18.0)
			BossState.PISTON_DASH_TELEGRAPH, BossState.PISTON_DASH_ACTIVE:
				target_body_y = 1.32
				target_body_rot = deg_to_rad(-12.0)
				target_neck_rot = deg_to_rad(-62.0)
				target_head_rot = deg_to_rad(18.0)
			BossState.CALIPER_JAB_TELEGRAPH:
				target_neck_rot = deg_to_rad(20.0)
			BossState.CALIPER_JAB_ACTIVE:
				target_neck_rot = deg_to_rad(-44.0)
			BossState.SKIDDING:
				target_body_y = 1.48
				target_body_rot = deg_to_rad(22.0)
				target_neck_rot = deg_to_rad(30.0)
			BossState.STUNNED:
				target_body_y = 1.42
				target_body_rot = deg_to_rad(10.0) + sin(_anim_time * 16.0) * 0.08
				target_neck_rot = deg_to_rad(18.0)
			BossState.DEFEATED:
				# 优雅低头鞠躬致意
				target_body_y = 1.30
				target_body_rot = deg_to_rad(-26.0)
				target_neck_rot = deg_to_rad(-52.0)
				target_head_rot = deg_to_rad(-14.0)
			_:
				target_body_y = 1.72 + sin(_anim_time * 2.8) * 0.05
		_body_pivot.position.y = lerpf(_body_pivot.position.y, target_body_y, minf(1.0, delta * 10.0))
		_body_pivot.rotation.z = lerpf(_body_pivot.rotation.z, target_body_rot, minf(1.0, delta * 10.0))
		_neck_pivot.rotation.z = lerpf(_neck_pivot.rotation.z, target_neck_rot, minf(1.0, delta * 11.0))
		_head_pivot.rotation.z = lerpf(_head_pivot.rotation.z, target_head_rot, minf(1.0, delta * 12.0))

	# 三足细长铰接腿步态 / 失衡打滑劈叉
	var walk_amp: float = clampf(absf(velocity.x) / 6.0, 0.0, 1.0) * (0.0 if state == BossState.DEFEATED else 0.34)
	for i in range(_legs.size()):
		if state == BossState.SKIDDING:
			_legs[i].rotation.z = (0.52 if i < 2 else -0.46) + sin(_anim_time * 28.0 + float(i)) * 0.14
			_leg_calfs[i].rotation.z = -0.35
		elif state == BossState.DEFEATED:
			_legs[i].rotation.z = 0.18 if i < 2 else -0.22
			_leg_calfs[i].rotation.z = -0.32
		else:
			var p_off: float = float(i) * 2.094
			_legs[i].rotation.z = sin(_anim_time * 10.5 + p_off) * walk_amp
			_leg_calfs[i].rotation.z = maxf(0.0, -cos(_anim_time * 10.5 + p_off)) * walk_amp * 0.65

	# 听诊盘光束
	if _listen_beam != null:
		_listen_beam.visible = (state == BossState.LISTEN_LUMP)

	# D-83 红激光锁定线
	if _red_laser != null:
		var show_laser: bool = (state == BossState.PISTON_DASH_TELEGRAPH)
		_red_laser.visible = show_laser
		if show_laser:
			var start_x: float = global_position.x + _charge_dir * 0.9
			var end_x: float = ARENA_MAX_X if _charge_dir > 0.0 else ARENA_MIN_X
			var length: float = maxf(0.5, absf(end_x - start_x))
			_red_laser.scale = Vector3(length, 1.0 + 0.35 * sin(_anim_time * 36.0), 1.0)
			_red_laser.global_position = Vector3((start_x + end_x) * 0.5, global_position.y + 1.05, 0.45)

	# P2 高空跃砸垂直预告
	if _drop_laser != null:
		var show_drop: bool = (state == BossState.OVERHEAD_AIM)
		_drop_laser.visible = show_drop
		if show_drop:
			_drop_laser.global_position = Vector3(global_position.x, CATWALK_Y * 0.5, 0.35)

	# 头顶提示
	if _telegraph_crest != null:
		if state == BossState.PISTON_DASH_TELEGRAPH or state == BossState.PISTON_DASH_ACTIVE:
			_telegraph_crest.text = "D-83 红激光! [B+LB] 震滑撞橙墙!"
			_telegraph_crest.modulate = Color(1.0, 0.46, 0.20)
		elif state == BossState.CALIPER_JAB_TELEGRAPH or state == BossState.CALIPER_JAB_ACTIVE:
			_telegraph_crest.text = "[LB] 轻弹反!"
			_telegraph_crest.modulate = Color(1.0, 0.92, 0.32)
		elif state == BossState.LISTEN_LUMP:
			_telegraph_crest.text = "听包中! 快按 Y 预热!"
			_telegraph_crest.modulate = Color(0.46, 0.96, 1.0)
		elif state == BossState.VACUUM_ALARM:
			_telegraph_crest.text = "1.0g 真空! Y 骨传导声呐!"
			_telegraph_crest.modulate = Color(0.42, 0.95, 1.0)
		elif state == BossState.OVERHEAD_AIM:
			_telegraph_crest.text = "跃砸预警!"
			_telegraph_crest.modulate = Color(1.0, 0.56, 0.20)
		else:
			_telegraph_crest.text = ""

	if _skid_aura != null:
		_skid_aura.visible = (state == BossState.SKIDDING)
		if _skid_aura.visible:
			_skid_aura.rotation.z += delta * 12.0


func _spawn_boss_popup(text: String, color: Color) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 44
	lbl.pixel_size = 0.012
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.outline_size = 8
	lbl.outline_modulate = Color(0.05, 0.08, 0.10, 0.95)
	lbl.modulate = color
	if _popup_font != null:
		lbl.font = _popup_font
	lbl.top_level = true
	parent_node.add_child(lbl)
	lbl.global_position = Vector3(global_position.x, global_position.y + 3.85, 0.8)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 1.05, 0.88).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.88).set_delay(0.28)
	tw.chain().tween_callback(lbl.queue_free)
