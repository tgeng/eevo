class_name BossConnect4
extends CharacterBody3D

## 03 · 翻房电箱 Boss：「铁枢柜匠」（F9 · 非冲刺版重做）
## 100 HP = 50 + 50 硬锁转阶段 · 倒悬于封闭工字钢天车轨的铸铁锅炉管家：
## - 外形：铸铁铆钉圆筒锅炉躯体 + 炽橙炉膛胸栅 + 胸前黄铜转舱警钟 + 压力表穹顶铁帽 + 双轮轨道吊架 + 双液压机械钳
## - 五大非冲刺招式（彻底移除冲刺 GANTRY_RAM，避免 Boss 同质化）：
##   1. TONG_SWEEP        (原地广角轻钳横扫 · attack_weight=&"light" · LB 弹反震晕 1.3s)
##   2. ARC_ORB_THROW     (胸炉双发可吞电弧球 · can_swallow=true · D-60 反轰 5 HP / 炸开关 / 解扣箱堆)
##   3. CRATE_SHOVE       (沿轨重推高处电容箱扣落砸场，提前 0.7s 齿轮警示 + 红影；绝不静默删箱！)
##   4. BELL_SPIN_CHAMBER (摇响胸前黄铜大警钟 + 扩张金波 0.75s 预告翻舱 90° · X/J 挥鞭打断 3 HP + 0.85s 晕！)
##   5. FLOOR_DROP_SLAM   (落底重砸发出 1 HP 可跳/可 LB 弹反地波)
## - P2（50 HP 硬锁）：炉心炽红、触发 1 次免费 180° 翻转并加落 2 块电容箱（全场 4 → 6 块）。

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal phase_changed(new_phase: int)
signal boss_feedback(message: String, accent_color: Color)
signal request_spawn_arc_orb(origin: Vector3, dir: Vector3)
signal request_shove_crate(boss_world_pos: Vector3)
signal request_floor_slam_wave(origin_x: float)
signal request_bell_spin_chamber(deg_step: float)
signal request_phase2_overdrive
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)
signal defeated_signal

enum BossState {
	DORMANT,
	PATROL,
	TONG_WINDUP,
	TONG_SWEEP,
	ARC_ORB_WINDUP,
	CRATE_SHOVE_MOVE,
	CRATE_SHOVE_STRIKE,
	BELL_SPIN_WINDUP,
	FLOOR_SLAM_DROP,
	FLOOR_SLAM_RECOVER,
	STUNNED,
	PHASE_TRANSITION,
	DEFEATED,
}

const MAX_HP: int = 100
const PHASE_2_HP: int = 50
const RAIL_HALF: float = 9.40
const ARENA_FLOOR_Y: float = -11.0
const BOSS_WALL_CLEARANCE: float = 1.60
const BELL_SPIN_WINDUP_SEC: float = 0.75
const REACHABLE_Y_MIN: float = -10.45
const REACHABLE_Y_MAX: float = 9.8
const BASE_GRAVITY: float = 34.0
const TERMINAL_FALL_VEL: float = 22.0
const MOVE_SPEED_P1: float = 8.0
const MOVE_SPEED_P2: float = 9.6
const EVADE_SPEED_P1: float = 10.4
const EVADE_SPEED_P2: float = 12.0
const JUMP_SPEED: float = 16.5
const BLAST_AVOID_RADIUS: float = 6.4 # BLAST_RADIUS (5.2) + 1.2m safety margin
const BOSS_RIG_SCALE: float = 0.46
const BOSS_HALF_W: float = 0.55
const BOSS_HALF_H: float = 0.72

const MOVE_CYCLE_P1: Array[StringName] = [
	&"TONG_SWEEP",
	&"ARC_ORB_THROW",
	&"CRATE_SHOVE",
	&"BELL_SPIN_CHAMBER",
	&"FLOOR_DROP_SLAM",
]

const MOVE_CYCLE_P2: Array[StringName] = [
	&"BELL_SPIN_CHAMBER",
	&"ARC_ORB_THROW",
	&"CRATE_SHOVE",
	&"TONG_SWEEP",
	&"FLOOR_DROP_SLAM",
]

# 对外鸭子类型契约（供 EevoPlayer 零强耦合查询）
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

var audio_chime: AudioChime = null
var state: BossState = BossState.PATROL
var arena_ctrl: Node = null

# 统计/测试观测字段
var spin_grab_interrupted_count: int = 0
var bell_spin_count: int = 0
var orbs_fired_count: int = 0
var slams_fired_count: int = 0
var shoves_fired_count: int = 0
var last_damage_source: StringName = &""
var rail_wall_index: int = 0 # 0=顶 1=右 2=底 3=左
var chamber_gravity_ratio: float = 1.0

# 内部运行状态
var _player_ref: Node3D = null
var _state_timer: float = 0.0
var _anim_time: float = 0.0
var _hit_cooldown: float = 0.0
var _hurt_flash_timer: float = 0.0
var _move_idx: int = 0
var _rail_s: float = 2.5 # 顺时针环绕工字轨进度（默认 2.5 低位正立战斗态）
var _rail_speed: float = 0.34
var _rail_dir: float = 1.0
var _target_rail_s: float = 2.5
var _patrol_phase: float = 0.0
var _shove_target_pos: Vector3 = Vector3(-6.8, 0.5, 0.0)
var _facing: float = 1.0
var _hit_done_this_attack: bool = false
var _orbs_left_in_volley: int = 0
var _orb_shot_cd: float = 0.0
var _bell_spin_dir_deg: float = 90.0
var _bell_wave_progress: float = 0.0
var _phase2_triggered: bool = false
var _bow_progress: float = 0.0
var _jump_cooldown: float = 0.0
var _slam_jumped: bool = false
var _evading_blast: bool = false
var _evade_dir: float = 1.0
var _switch_positions: Array[Vector3] = [
	Vector3(-10.15, -6.5, 0.0),
	Vector3(10.15, -6.5, 0.0),
	Vector3(0.0, 9.25, 0.0),
]

# 3D 程序化铸铁锅炉管家部件
var _rig: Node3D = null
var _body_mat: StandardMaterial3D = null
var _furnace_mat: StandardMaterial3D = null
var _brass_mat: StandardMaterial3D = null
var _chest_bell_pivot: Node3D = null
var _chest_bell_mat: StandardMaterial3D = null
var _tong_l_pivot: Node3D = null
var _tong_r_pivot: Node3D = null
var _trolley_wheels: Array[MeshInstance3D] = []
var _gauge_needle: MeshInstance3D = null
var _warn_ring: MeshInstance3D = null
var _warn_ring_mat: StandardMaterial3D = null
var _bell_wave_rings: Array[MeshInstance3D] = []
var _bell_wave_mats: Array[StandardMaterial3D] = []
var _rival_ring: MeshInstance3D = null
var _rival_ring_mat: StandardMaterial3D = null
var _popup_font: SystemFont = null


func _ready() -> void:
	add_to_group(&"enemies")
	collision_layer = 2
	collision_mask = 1
	up_direction = Vector3.UP
	floor_stop_on_slope = true
	floor_snap_length = 0.20
	_popup_font = _create_cjk_font()
	_build_collider()
	_build_boiler_steward_rig()
	_build_laser_and_warn_vfx()
	_reset_visuals()


func _create_cjk_font() -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray([
		"PingFang SC", "Hiragino Sans GB", "Heiti SC", "STHeiti", "Noto Sans CJK SC", "Arial Unicode MS"
	])
	return f


func _build_collider() -> void:
	for c in get_children():
		if c is CollisionShape3D:
			return
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var box := BoxShape3D.new()
	box.size = Vector3(0.86, 1.32, 1.0)
	col.shape = box
	add_child(col)


## 构建铸铁锅炉管家「铁枢柜匠」：铆钉铸铁锅炉身 + 炽橙炉膛胸栅 + 双轨道轮吊架 + 双液压机械钳
func _build_boiler_steward_rig() -> void:
	_rig = Node3D.new()
	_rig.name = "BoilerStewardRig"
	add_child(_rig)

	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = Color(0.19, 0.21, 0.24)
	_body_mat.metallic = 0.72
	_body_mat.roughness = 0.42

	_brass_mat = StandardMaterial3D.new()
	_brass_mat.albedo_color = Color(0.86, 0.65, 0.26)
	_brass_mat.metallic = 0.84
	_brass_mat.roughness = 0.26

	var dark_iron_mat := StandardMaterial3D.new()
	dark_iron_mat.albedo_color = Color(0.11, 0.12, 0.14)
	dark_iron_mat.metallic = 0.80
	dark_iron_mat.roughness = 0.50

	_furnace_mat = StandardMaterial3D.new()
	_furnace_mat.albedo_color = Color(1.0, 0.48, 0.14)
	_furnace_mat.emission_enabled = true
	_furnace_mat.emission = Color(1.0, 0.42, 0.08)
	_furnace_mat.emission_energy_multiplier = 2.4

	# 主锅炉胸腔（厚重铸铁圆筒 + 上下黄铜铆钉箍）
	var boiler := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.05
	cyl.bottom_radius = 1.12
	cyl.height = 1.95
	cyl.radial_segments = 16
	boiler.mesh = cyl
	boiler.set_surface_override_material(0, _body_mat)
	_rig.add_child(boiler)

	var band_mesh := TorusMesh.new()
	band_mesh.inner_radius = 1.02
	band_mesh.outer_radius = 1.18
	band_mesh.rings = 24
	band_mesh.ring_segments = 8
	for by in [-0.62, 0.62]:
		var band := MeshInstance3D.new()
		band.mesh = band_mesh
		band.position = Vector3(0.0, by, 0.0)
		band.set_surface_override_material(0, _brass_mat)
		_rig.add_child(band)

	# 炽橙炉膛胸窗 + 三根铸铁格栅
	var furnace_core := MeshInstance3D.new()
	var core_box := BoxMesh.new()
	core_box.size = Vector3(1.18, 0.96, 0.24)
	furnace_core.mesh = core_box
	furnace_core.position = Vector3(0.0, -0.05, 0.98)
	furnace_core.set_surface_override_material(0, _furnace_mat)
	_rig.add_child(furnace_core)

	var grate_mesh := BoxMesh.new()
	grate_mesh.size = Vector3(0.11, 1.04, 0.30)
	for gx in [-0.34, 0.0, 0.34]:
		var bar := MeshInstance3D.new()
		bar.mesh = grate_mesh
		bar.position = Vector3(gx, -0.05, 1.04)
		bar.set_surface_override_material(0, dark_iron_mat)
		_rig.add_child(bar)

	# 顶部压力表穹顶铁盖
	var dome := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.88
	sph.height = 0.72
	dome.mesh = sph
	dome.position = Vector3(0.0, 1.02, 0.0)
	dome.set_surface_override_material(0, dark_iron_mat)
	_rig.add_child(dome)

	# 正面黄铜圆盘压力表与晃动指针
	var dial := MeshInstance3D.new()
	var d_cyl := CylinderMesh.new()
	d_cyl.top_radius = 0.36
	d_cyl.bottom_radius = 0.36
	d_cyl.height = 0.14
	dial.mesh = d_cyl
	dial.rotation.x = PI * 0.5
	dial.position = Vector3(0.0, 0.86, 0.96)
	var cream_mat := StandardMaterial3D.new()
	cream_mat.albedo_color = Color(0.95, 0.90, 0.74)
	dial.set_surface_override_material(0, cream_mat)
	_rig.add_child(dial)

	_gauge_needle = MeshInstance3D.new()
	var n_box := BoxMesh.new()
	n_box.size = Vector3(0.05, 0.28, 0.05)
	_gauge_needle.mesh = n_box
	_gauge_needle.position = Vector3(0.0, 0.86, 1.06)
	var red_mat := StandardMaterial3D.new()
	red_mat.albedo_color = Color(0.92, 0.24, 0.16)
	_gauge_needle.set_surface_override_material(0, red_mat)
	_rig.add_child(_gauge_needle)

	# 底部/挂轨双轮天车吊架（默认 -Y 脚底挂在轨上，在顶轨时旋转 180° 呈经典倒悬！）
	var yoke := MeshInstance3D.new()
	var y_box := BoxMesh.new()
	y_box.size = Vector3(1.85, 0.26, 0.62)
	yoke.mesh = y_box
	yoke.position = Vector3(0.0, -1.26, 0.0)
	yoke.set_surface_override_material(0, dark_iron_mat)
	_rig.add_child(yoke)

	var wheel_mesh := CylinderMesh.new()
	wheel_mesh.top_radius = 0.28
	wheel_mesh.bottom_radius = 0.28
	wheel_mesh.height = 0.28
	wheel_mesh.radial_segments = 16
	_trolley_wheels.clear()
	for wx in [-0.72, 0.72]:
		var wheel := MeshInstance3D.new()
		wheel.mesh = wheel_mesh
		wheel.rotation.x = PI * 0.5
		wheel.position = Vector3(wx, -1.48, 0.0)
		wheel.set_surface_override_material(0, _brass_mat)
		_rig.add_child(wheel)
		_trolley_wheels.append(wheel)

	# 顶部黄铜劲敌光环（玩家同尺寸下依旧一眼认出 Boss！）
	_rival_ring = MeshInstance3D.new()
	var rr_t := TorusMesh.new()
	rr_t.inner_radius = 1.05
	rr_t.outer_radius = 1.28
	rr_t.rings = 24
	rr_t.ring_segments = 8
	_rival_ring.mesh = rr_t
	_rival_ring.rotation.x = PI * 0.5
	_rival_ring.position = Vector3(0.0, 2.15, 0.0)
	_rival_ring_mat = StandardMaterial3D.new()
	_rival_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rival_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rival_ring_mat.albedo_color = Color(1.0, 0.72, 0.22, 0.90)
	_rival_ring.set_surface_override_material(0, _rival_ring_mat)
	_rig.add_child(_rival_ring)

	# 弹簧靴双腿（替换浮空吊架外观，清晰表达接地跑跳！）
	var boot_mesh := BoxMesh.new()
	boot_mesh.size = Vector3(0.56, 0.28, 0.62)
	for bx in [-0.52, 0.52]:
		var spring := MeshInstance3D.new()
		var s_cyl := CylinderMesh.new()
		s_cyl.top_radius = 0.16
		s_cyl.bottom_radius = 0.16
		s_cyl.height = 0.42
		spring.mesh = s_cyl
		spring.position = Vector3(bx, -1.16, 0.0)
		spring.set_surface_override_material(0, _brass_mat)
		_rig.add_child(spring)
		var boot := MeshInstance3D.new()
		boot.mesh = boot_mesh
		boot.position = Vector3(bx, -1.42, 0.06)
		boot.set_surface_override_material(0, dark_iron_mat)
		_rig.add_child(boot)

	# 胸前黄铜转舱警钟（BELL_SPIN_CHAMBER 时摇响并发出扩张金波）
	_chest_bell_pivot = Node3D.new()
	_chest_bell_pivot.position = Vector3(0.0, 0.42, 1.16)
	_rig.add_child(_chest_bell_pivot)

	_chest_bell_mat = StandardMaterial3D.new()
	_chest_bell_mat.albedo_color = Color(0.98, 0.80, 0.28)
	_chest_bell_mat.metallic = 0.88
	_chest_bell_mat.roughness = 0.20
	_chest_bell_mat.emission_enabled = true
	_chest_bell_mat.emission = Color(1.0, 0.78, 0.20)
	_chest_bell_mat.emission_energy_multiplier = 0.45

	var bell_cone := MeshInstance3D.new()
	var b_cyl := CylinderMesh.new()
	b_cyl.top_radius = 0.22
	b_cyl.bottom_radius = 0.44
	b_cyl.height = 0.56
	b_cyl.radial_segments = 18
	bell_cone.mesh = b_cyl
	bell_cone.position = Vector3(0.0, -0.26, 0.0)
	bell_cone.set_surface_override_material(0, _chest_bell_mat)
	_chest_bell_pivot.add_child(bell_cone)

	var bell_rim := MeshInstance3D.new()
	var br_t := TorusMesh.new()
	br_t.inner_radius = 0.34
	br_t.outer_radius = 0.46
	bell_rim.mesh = br_t
	bell_rim.position = Vector3(0.0, -0.52, 0.0)
	bell_rim.set_surface_override_material(0, _chest_bell_mat)
	_chest_bell_pivot.add_child(bell_rim)

	# 双液压机械钳（左右对称，原地广角横扫、推箱）
	_tong_l_pivot = Node3D.new()
	_tong_l_pivot.position = Vector3(-1.26, 0.22, 0.20)
	_rig.add_child(_tong_l_pivot)
	_tong_r_pivot = Node3D.new()
	_tong_r_pivot.position = Vector3(1.26, 0.22, 0.20)
	_rig.add_child(_tong_r_pivot)

	var arm_mesh := BoxMesh.new()
	arm_mesh.size = Vector3(0.30, 1.32, 0.30)
	var jaw_mesh := BoxMesh.new()
	jaw_mesh.size = Vector3(0.62, 0.26, 0.34)
	for pivot in [_tong_l_pivot, _tong_r_pivot]:
		var arm := MeshInstance3D.new()
		arm.mesh = arm_mesh
		arm.position = Vector3(0.0, 0.62, 0.0)
		arm.set_surface_override_material(0, _brass_mat)
		pivot.add_child(arm)
		var jaw_l := MeshInstance3D.new()
		jaw_l.mesh = jaw_mesh
		jaw_l.position = Vector3(-0.22, 1.28, 0.14)
		jaw_l.rotation.z = deg_to_rad(28.0)
		jaw_l.set_surface_override_material(0, dark_iron_mat)
		pivot.add_child(jaw_l)
		var jaw_r := MeshInstance3D.new()
		jaw_r.mesh = jaw_mesh
		jaw_r.position = Vector3(0.22, 1.28, 0.14)
		jaw_r.rotation.z = deg_to_rad(-28.0)
		jaw_r.set_surface_override_material(0, dark_iron_mat)
		pivot.add_child(jaw_r)


func _build_laser_and_warn_vfx() -> void:
	# 弹反预告光环（轻 LB 青亮金 vs 重 B+LB 炽橙红）
	_warn_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.55
	torus.outer_radius = 1.85
	torus.rings = 32
	torus.ring_segments = 10
	_warn_ring.mesh = torus
	_warn_ring.rotation.x = PI * 0.5
	_warn_ring.position = Vector3(0.0, 0.0, 0.90)
	_warn_ring_mat = StandardMaterial3D.new()
	_warn_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_warn_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_warn_ring_mat.albedo_color = Color(0.42, 0.98, 0.92, 0.0)
	_warn_ring.set_surface_override_material(0, _warn_ring_mat)
	_warn_ring.visible = false
	_rig.add_child(_warn_ring)

	# BELL_SPIN_CHAMBER 扩张金波（两道嵌套金色圆环，清晰预告 Boss 摇铃翻舱！）
	_bell_wave_rings.clear()
	_bell_wave_mats.clear()
	var wave_torus := TorusMesh.new()
	wave_torus.inner_radius = 1.15
	wave_torus.outer_radius = 1.38
	wave_torus.rings = 36
	wave_torus.ring_segments = 10
	for _i in range(2):
		var wr := MeshInstance3D.new()
		wr.mesh = wave_torus
		wr.rotation.x = PI * 0.5
		wr.position = Vector3(0.0, 0.0, 1.05)
		var wm := StandardMaterial3D.new()
		wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		wm.albedo_color = Color(1.0, 0.86, 0.24, 0.0)
		wr.set_surface_override_material(0, wm)
		wr.visible = false
		_rig.add_child(wr)
		_bell_wave_rings.append(wr)
		_bell_wave_mats.append(wm)


func set_player_ref(p: Node3D) -> void:
	_player_ref = p


func set_switch_positions(positions: Array[Vector3]) -> void:
	_switch_positions = positions.duplicate()


func reset_boss(start_pos: Vector3) -> void:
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
	spin_grab_interrupted_count = 0
	bell_spin_count = 0
	orbs_fired_count = 0
	slams_fired_count = 0
	shoves_fired_count = 0
	last_damage_source = &""
	_move_idx = 0
	_rail_s = 2.5
	_rail_dir = 1.0
	_patrol_phase = 0.0
	_shove_target_pos = Vector3(-6.8, 0.5, 0.0)
	_bell_spin_dir_deg = 90.0
	_bell_wave_progress = 0.0
	_phase2_triggered = false
	_hit_cooldown = 0.0
	_hurt_flash_timer = 0.0
	_bow_progress = 0.0
	_jump_cooldown = 0.0
	_slam_jumped = false
	_evading_blast = false
	_orbs_left_in_volley = 0
	_orb_shot_cd = 0.0
	velocity = Vector3.ZERO
	global_position = Vector3(start_pos.x, start_pos.y, 0.0)
	_enter_state(BossState.PATROL, 1.05)
	_reset_visuals()
	hp_changed.emit(hp, max_hp, phase)


func set_gravity_ratio(g_ratio: float) -> void:
	chamber_gravity_ratio = clampf(g_ratio, 0.0, 2.5)


func _reset_visuals() -> void:
	if _rig != null:
		_rig.rotation = Vector3.ZERO
		_rig.position = Vector3(0.0, 0.08, 0.0)
		_rig.scale = Vector3.ONE * BOSS_RIG_SCALE
	if _furnace_mat != null:
		_furnace_mat.albedo_color = Color(1.0, 0.48, 0.14)
		_furnace_mat.emission = Color(1.0, 0.42, 0.08)
		_furnace_mat.emission_energy_multiplier = 2.4
	if _chest_bell_pivot != null:
		_chest_bell_pivot.rotation = Vector3.ZERO
	if _chest_bell_mat != null:
		_chest_bell_mat.emission_energy_multiplier = 0.45
	if _warn_ring != null:
		_warn_ring.visible = false
	for wr in _bell_wave_rings:
		if wr != null:
			wr.visible = false


## 将 [0..4) 的工字轨进度映射到闭合四壁位置与朝向
func rail_s_to_pos(s_raw: float) -> Vector3:
	var s: float = fposmod(s_raw, 4.0)
	var span: float = RAIL_HALF * 2.0
	if s < 1.0: # 顶轨 左→右
		return Vector3(-RAIL_HALF + s * span, RAIL_HALF, 0.0)
	elif s < 2.0: # 右轨 上→下
		return Vector3(RAIL_HALF, RAIL_HALF - (s - 1.0) * span, 0.0)
	elif s < 3.0: # 底轨 右→左
		return Vector3(RAIL_HALF - (s - 2.0) * span, -RAIL_HALF, 0.0)
	else: # 左轨 下→上
		return Vector3(-RAIL_HALF, -RAIL_HALF + (s - 3.0) * span, 0.0)


func _rail_s_wall_angle(s_raw: float) -> float:
	var s: float = fposmod(s_raw, 4.0)
	if s < 1.0:
		rail_wall_index = 0
		return PI # 顶轨倒悬
	elif s < 2.0:
		rail_wall_index = 1
		return PI * 0.5 # 右轨内向
	elif s < 3.0:
		rail_wall_index = 2
		return 0.0 # 底轨正立
	else:
		rail_wall_index = 3
		return -PI * 0.5 # 左轨内向


func force_state_for_test(target_state: BossState, dur: float = 0.9) -> void:
	_enter_state(target_state, dur)


func _enter_state(next_state: BossState, dur: float) -> void:
	state = next_state
	_state_timer = dur
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	_hit_done_this_attack = false
	if _warn_ring != null:
		_warn_ring.visible = false
	for wr in _bell_wave_rings:
		if wr != null:
			wr.visible = false

	match next_state:
		BossState.TONG_WINDUP:
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"light"
			if _player_ref != null:
				_facing = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0
			if audio_chime != null:
				audio_chime.play_beetle_bell_ring()
			boss_feedback.emit("铁枢液压钳广角横扫！轻 LB 弹反震晕 1.3s！", Color(0.45, 0.96, 1.0))
		BossState.TONG_SWEEP:
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"light"
		BossState.ARC_ORB_WINDUP:
			_orbs_left_in_volley = 2
			_orb_shot_cd = 0.25
			if audio_chime != null:
				audio_chime.play_orb_pickup()
			boss_feedback.emit("胸炉电弧双投！LB 吞弹 → D-60 反轰 5 HP / 远程摇铃！", Color(0.46, 0.98, 1.0))
		BossState.CRATE_SHOVE_MOVE:
			var side_x: float = -7.8 if randf() < 0.5 else 7.8
			_shove_target_pos = Vector3(side_x, global_position.y, 0.0)
			_target_rail_s = 3.5 if side_x < 0.0 else 1.5
		BossState.CRATE_SHOVE_STRIKE:
			shoves_fired_count += 1
			if audio_chime != null:
				audio_chime.play_iron_clang()
			request_shove_crate.emit(global_position)
			boss_feedback.emit("铁枢推落电容箱！B+LB 重钟可弹飞砸回 8 HP！", Color(1.0, 0.72, 0.28))
		BossState.BELL_SPIN_WINDUP:
			_bell_wave_progress = 0.0
			is_telegraphing = true
			is_parryable = false
			velocity.x = 0.0
			if audio_chime != null:
				audio_chime.play_beetle_bell_ring()
				audio_chime.play_brass_band_snap()
			boss_feedback.emit("铁枢摇响胸前黄铜钟！%+.0f° 翻舱前摇，X/J 挥鞭打断（3 HP）！" % _bell_spin_dir_deg, Color(1.0, 0.86, 0.24))
		BossState.FLOOR_SLAM_DROP:
			_slam_jumped = false
			velocity.y = 4.5 if chamber_gravity_ratio <= 0.05 else 19.0 * maxf(0.45, sqrt(chamber_gravity_ratio))
			if audio_chime != null:
				audio_chime.play_beetle_steam_chug()
		BossState.FLOOR_SLAM_RECOVER:
			slams_fired_count += 1
			if audio_chime != null:
				audio_chime.play_beetle_ear_slam()
			camera_shake_requested.emit(0.32, 0.22)
			request_floor_slam_wave.emit(global_position.x)
			boss_feedback.emit("震地电波（D-87 不可弹反）！按 A 跳起躲避！", Color(1.0, 0.80, 0.26))
		BossState.STUNNED:
			stun_timer = maxf(stun_timer, dur)
		BossState.PHASE_TRANSITION:
			velocity = Vector3(0.0, 10.0, 0.0)
			if audio_chime != null:
				audio_chime.play_heavy_clash_boom()
				audio_chime.play_brass_band_snap()
			boss_feedback.emit("半血过载！铁枢柜匠触发 180° 翻转并加落 2 块电容箱（共 6 块）！", Color(1.0, 0.62, 0.18))
		BossState.DEFEATED:
			is_defeated = true
			permanently_defeated = true
			velocity.x = 0.0
			if audio_chime != null:
				audio_chime.play_beetle_pass_sigh()
			boss_feedback.emit("铁枢柜匠熄炉鞠躬！压载转轮室已转为自由摇铃玩具！", Color(1.0, 0.92, 0.56))
			defeated_signal.emit()


func _apply_gravity_and_slide(delta: float, grav_scale: float = 1.0) -> void:
	if chamber_gravity_ratio <= 0.05:
		# 微/零重力：阻尼平稳滑行，防止向上跳起后永远撞死在天花板
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 1.4))
		velocity.y = lerpf(velocity.y, 0.0, minf(1.0, delta * 1.4))
	else:
		var g_accel: float = BASE_GRAVITY * maxf(0.0, chamber_gravity_ratio) * grav_scale
		velocity.y = maxf(-TERMINAL_FALL_VEL, velocity.y - g_accel * delta)
	velocity.z = 0.0
	move_and_slide()
	global_position.z = 0.0
	global_position.x = clampf(global_position.x, -10.5, 10.5)
	global_position.y = clampf(global_position.y, -10.45, 9.8)


func _try_jump(speed_y: float = JUMP_SPEED) -> bool:
	if is_on_floor() and _jump_cooldown <= 0.0:
		velocity.y = speed_y
		_jump_cooldown = 0.28
		return true
	return false


func _query_evade_danger() -> Dictionary:
	if arena_ctrl == null or not arena_ctrl.has_method("get_nearest_pending_explosion"):
		return {}
	var d: Variant = arena_ctrl.call("get_nearest_pending_explosion", global_position)
	if d is Dictionary:
		return d as Dictionary
	return {}


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
	_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	_jump_cooldown = maxf(0.0, _jump_cooldown - delta)
	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - delta)

	# 翻舱预警/旋转期间暂停行动防止冷箭冤死
	if arena_ctrl != null and (arena_ctrl.get("is_rotating") == true or arena_ctrl.get("is_warning") == true):
		_update_visuals(delta)
		return

	if state == BossState.DEFEATED:
		_bow_progress = minf(1.0, _bow_progress + delta * 1.4)
		velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
		_apply_gravity_and_slide(delta)
		_update_visuals(delta)
		return

	if state == BossState.DORMANT:
		velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
		_apply_gravity_and_slide(delta)
		_update_visuals(delta)
		return

	_evading_blast = false
	_state_timer -= delta
	var move_spd: float = MOVE_SPEED_P2 if phase == 2 else MOVE_SPEED_P1
	var evade_spd: float = EVADE_SPEED_P2 if phase == 2 else EVADE_SPEED_P1

	# Bomberman 避爆 AI：若未被眩晕且身处即将引爆的 5.2m 爆圈附近，优先奔跑+跳跃逃离！
	if state != BossState.STUNNED and state != BossState.PHASE_TRANSITION and state != BossState.BELL_SPIN_WINDUP:
		var danger: Dictionary = _query_evade_danger()
		if not danger.is_empty() and float(danger.get("distance", 99.0)) <= BLAST_AVOID_RADIUS:
			_evading_blast = true
			var center_v: Vector3 = danger.get("center", Vector3.ZERO) as Vector3
			var dx: float = global_position.x - center_v.x
			if absf(dx) < 0.35:
				_evade_dir = -1.0 if global_position.x > 0.0 else 1.0
			else:
				_evade_dir = signf(dx)
			# 若靠墙角被堵则反向跃起尝试翻越
			if absf(global_position.x) > 9.1 and signf(global_position.x) == _evade_dir:
				_evade_dir = -_evade_dir
				_try_jump(JUMP_SPEED * 1.05)
			velocity.x = move_toward(velocity.x, _evade_dir * evade_spd, 48.0 * delta)
			_facing = _evade_dir
			if is_on_wall() or float(danger.get("timer", 1.0)) < 0.52:
				_try_jump(JUMP_SPEED)
			_apply_gravity_and_slide(delta)
			_update_visuals(delta)
			return

	match state:
		BossState.PATROL:
			var target_x: float = 0.0
			if _player_ref != null:
				var p_pos: Vector3 = _player_ref.global_position
				var dir_to_p: float = signf(p_pos.x - global_position.x)
				if absf(p_pos.x - global_position.x) > 4.2:
					target_x = dir_to_p * move_spd
				elif absf(p_pos.x - global_position.x) < 2.2:
					target_x = -dir_to_p * move_spd * 0.85
				else:
					target_x = sin(_anim_time * 2.6) * move_spd * 0.55
				if p_pos.y > global_position.y + 2.2:
					_try_jump(JUMP_SPEED)
			else:
				_patrol_phase += delta * 1.4
				target_x = sin(_patrol_phase) * move_spd
			velocity.x = move_toward(velocity.x, target_x, 36.0 * delta)
			if absf(target_x) > 0.4:
				_facing = signf(target_x)
			if is_on_wall() and absf(velocity.x) < 1.0:
				_try_jump(JUMP_SPEED)
			_apply_gravity_and_slide(delta)
			if _state_timer <= 0.0:
				_advance_next_move()
		BossState.TONG_WINDUP:
			if _player_ref != null:
				_facing = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0
				var gap_x: float = _player_ref.global_position.x - global_position.x
				var chase_vx: float = _facing * move_spd * 0.9 if absf(gap_x) > 2.4 else 0.0
				velocity.x = move_toward(velocity.x, chase_vx, 34.0 * delta)
			_apply_gravity_and_slide(delta)
			if _state_timer <= 0.0:
				_enter_state(BossState.TONG_SWEEP, 0.38)
				velocity.y = maxf(velocity.y, 8.5)
		BossState.TONG_SWEEP:
			velocity.x = _facing * (move_spd * 1.15)
			if not _hit_done_this_attack and _is_close_to_player(2.05):
				_hit_done_this_attack = true
				_damage_player_if_unparried(Vector3(_facing, 0.35, 0.0))
			_apply_gravity_and_slide(delta)
			if _state_timer <= 0.0:
				_enter_state(BossState.PATROL, 0.80 if phase == 1 else 0.55)
		BossState.ARC_ORB_WINDUP:
			_orb_shot_cd -= delta
			if _player_ref != null:
				var strafe_dir: float = -signf(_player_ref.global_position.x - global_position.x)
				if absf(_player_ref.global_position.x - global_position.x) > 6.5:
					strafe_dir = -strafe_dir
				velocity.x = move_toward(velocity.x, strafe_dir * move_spd * 0.65, 28.0 * delta)
				if is_on_wall():
					_try_jump(JUMP_SPEED * 0.95)
			if _orbs_left_in_volley > 0 and _orb_shot_cd <= 0.0:
				_orbs_left_in_volley -= 1
				_orb_shot_cd = 0.52 if phase == 1 else 0.40
				orbs_fired_count += 1
				var dir := Vector3.RIGHT * _facing
				if _player_ref != null:
					var diff: Vector3 = _player_ref.global_position - global_position
					diff.z = 0.0
					if diff.length_squared() > 0.04:
						dir = diff.normalized()
				request_spawn_arc_orb.emit(global_position + dir * 0.95, dir)
			_apply_gravity_and_slide(delta)
			if _state_timer <= 0.0 and _orbs_left_in_volley <= 0:
				_enter_state(BossState.PATROL, 0.85 if phase == 1 else 0.58)
		BossState.CRATE_SHOVE_MOVE:
			var dx_shove: float = _shove_target_pos.x - global_position.x
			velocity.x = move_toward(velocity.x, signf(dx_shove) * move_spd * 1.1, 42.0 * delta)
			_facing = signf(dx_shove) if absf(dx_shove) > 0.1 else _facing
			if is_on_wall():
				_try_jump(JUMP_SPEED)
			_apply_gravity_and_slide(delta)
			if absf(dx_shove) < 0.85 or _state_timer <= 0.0:
				_enter_state(BossState.CRATE_SHOVE_STRIKE, 0.46)
		BossState.CRATE_SHOVE_STRIKE:
			velocity.x = move_toward(velocity.x, 0.0, 26.0 * delta)
			_apply_gravity_and_slide(delta)
			if _state_timer <= 0.0:
				_enter_state(BossState.PATROL, 0.80 if phase == 1 else 0.58)
		BossState.BELL_SPIN_WINDUP:
			velocity.x = move_toward(velocity.x, 0.0, 30.0 * delta)
			_bell_wave_progress = clampf(1.0 - (_state_timer / maxf(0.01, BELL_SPIN_WINDUP_SEC)), 0.0, 1.0)
			_apply_gravity_and_slide(delta)
			if _state_timer <= 0.0:
				var spin_deg: float = _bell_spin_dir_deg
				_bell_spin_dir_deg = -_bell_spin_dir_deg
				bell_spin_count += 1
				request_bell_spin_chamber.emit(spin_deg)
				_enter_state(BossState.PATROL, 1.10 if phase == 1 else 0.82)
		BossState.FLOOR_SLAM_DROP:
			if not _slam_jumped and velocity.y <= 0.5:
				_slam_jumped = true
				velocity.y = -26.0
			if _player_ref != null and not _slam_jumped:
				velocity.x = move_toward(velocity.x, signf(_player_ref.global_position.x - global_position.x) * move_spd * 0.8, 22.0 * delta)
			else:
				velocity.x = move_toward(velocity.x, 0.0, 16.0 * delta)
			_apply_gravity_and_slide(delta, 1.35 if _slam_jumped else 0.95)
			if (_slam_jumped and is_on_floor()) or _state_timer <= 0.0:
				_enter_state(BossState.FLOOR_SLAM_RECOVER, 0.68)
		BossState.FLOOR_SLAM_RECOVER:
			velocity.x = move_toward(velocity.x, 0.0, 26.0 * delta)
			_apply_gravity_and_slide(delta)
			if _state_timer <= 0.0:
				_enter_state(BossState.PATROL, 0.80 if phase == 1 else 0.55)
		BossState.STUNNED:
			var fric: float = 14.0 if is_on_floor() else 2.5
			velocity.x = move_toward(velocity.x, 0.0, fric * delta)
			_apply_gravity_and_slide(delta)
			if stun_timer <= 0.0 and _state_timer <= 0.0:
				_enter_state(BossState.PATROL, 0.75)
		BossState.PHASE_TRANSITION:
			velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
			_apply_gravity_and_slide(delta, 0.45)
			if _state_timer <= 0.0:
				request_phase2_overdrive.emit()
				_enter_state(BossState.PATROL, 0.85)

	_update_visuals(delta)


func _can_boss_rotate_chamber() -> bool:
	if arena_ctrl != null and arena_ctrl.has_method("can_rotate_chamber"):
		return bool(arena_ctrl.call("can_rotate_chamber"))
	return true


func _advance_next_move() -> void:
	var cycle: Array[StringName] = MOVE_CYCLE_P1 if phase == 1 else MOVE_CYCLE_P2
	var move_name: StringName = cycle[_move_idx % cycle.size()]
	_move_idx += 1
	if move_name == &"BELL_SPIN_CHAMBER" and not _can_boss_rotate_chamber():
		move_name = &"ARC_ORB_THROW" if randf() < 0.5 else &"CRATE_SHOVE"
	match move_name:
		&"TONG_SWEEP":
			_enter_state(BossState.TONG_WINDUP, 0.62 if phase == 1 else 0.50)
		&"ARC_ORB_THROW":
			_enter_state(BossState.ARC_ORB_WINDUP, 1.35 if phase == 1 else 1.05)
		&"CRATE_SHOVE":
			_enter_state(BossState.CRATE_SHOVE_MOVE, 1.05)
		&"BELL_SPIN_CHAMBER":
			_enter_state(BossState.BELL_SPIN_WINDUP, BELL_SPIN_WINDUP_SEC)
		&"FLOOR_DROP_SLAM":
			_enter_state(BossState.FLOOR_SLAM_DROP, 1.45)


func _is_close_to_player(radius: float) -> bool:
	if _player_ref == null:
		return false
	var diff: Vector3 = _player_ref.global_position - global_position
	diff.z = 0.0
	return diff.length() <= radius


func _damage_player_if_unparried(dir: Vector3) -> void:
	if _player_ref == null or not _player_ref.has_method("take_damage"):
		return
	var p_parry: Variant = _player_ref.get("_parry_window_timer")
	if p_parry != null and float(p_parry) > 0.0:
		return
	_player_ref.call("take_damage", 1, dir, &"boss_ballast_steward")


# ── EevoPlayer 鸭子类型契约 ──
func get_hit_center() -> Vector3:
	return global_position


func get_hit_half_extents() -> Vector2:
	return Vector2(BOSS_HALF_W, BOSS_HALF_H)


func apply_crate_knockback(impulse: Vector3) -> void:
	if is_defeated:
		return
	velocity.x = impulse.x
	velocity.y = maxf(velocity.y, impulse.y)
	velocity.z = 0.0


func get_attack_weight() -> StringName:
	return attack_weight


func allows_safe_bounce() -> bool:
	return true


func get_heavy_impact_response() -> Dictionary:
	return {"preserve_vx": false, "bounce_vy": 11.5, "grant_overcharge": true}


func take_damage(amount: int, _hit_dir: Vector3 = Vector3.ZERO, cause_stun: bool = false, ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
	if is_defeated or amount <= 0:
		return false
	var is_big: bool = (
		ignore_cooldown
		or hit_source == &"ballast_arc"
		or hit_source == &"ballast_busbar"
		or hit_source == &"crate_drop"
		or hit_source == &"crate_launch"
		or hit_source == &"swallow_shot"
		or String(hit_source).begins_with("ultimate_")
	)
	if not is_big and _hit_cooldown > 0.0:
		return false

	var real_dmg: int = amount
	var interrupted_spin: bool = false
	if hit_source == &"whip":
		# X/J 劈胸炉 2–3 HP；若正在摇铃翻舱则直接打断并奖励 3 HP + 0.85s 硬直！
		if state == BossState.BELL_SPIN_WINDUP:
			interrupted_spin = true
			spin_grab_interrupted_count += 1
			real_dmg = 3
			spawn_popup("打断摇铃! -3", Color(1.0, 0.90, 0.30))
			boss_feedback.emit("漂亮！X/J 打断了铁枢摇铃翻舱！（-3 HP）", Color(1.0, 0.90, 0.34))
		elif state == BossState.STUNNED:
			real_dmg = 3
		else:
			real_dmg = 2
	elif hit_source == &"swallow_shot":
		real_dmg = 5
	elif hit_source == &"crate_launch":
		real_dmg = 8
	elif hit_source == &"crate_drop":
		real_dmg = 5

	if not is_big:
		_hit_cooldown = 0.24

	# 硬锁转阶段（50 HP）：P1 任何单波重创先停在 50 HP 并进入 P2 180° 翻转 + 6 块电容箱
	if phase == 1 and not _phase2_triggered and hp - real_dmg <= PHASE_2_HP:
		real_dmg = maxi(0, hp - PHASE_2_HP)
		hp = PHASE_2_HP
		phase = 2
		_phase2_triggered = true
		last_damage_source = hit_source
		_hurt_flash_timer = 0.30
		spawn_popup("-%d! P2 过载六箱!" % real_dmg, Color(1.0, 0.62, 0.18))
		hp_changed.emit(hp, max_hp, phase)
		phase_changed.emit(phase)
		_enter_state(BossState.PHASE_TRANSITION, 0.72)
		return true

	hp = maxi(0, hp - real_dmg)
	last_damage_source = hit_source
	_hurt_flash_timer = 0.22
	if real_dmg > 0 and not interrupted_spin:
		var col := Color(0.42, 0.98, 1.0) if (hit_source == &"ballast_arc" or hit_source == &"ballast_busbar") else Color(1.0, 0.88, 0.36)
		spawn_popup("-%d" % real_dmg, col)
	if interrupted_spin and hp > 0:
		_enter_state(BossState.STUNNED, 0.85)
	elif cause_stun and hp > 0 and state != BossState.PHASE_TRANSITION:
		stun_timer = maxf(stun_timer, 1.0)
	hp_changed.emit(hp, max_hp, phase)

	if hp <= 0:
		_enter_state(BossState.DEFEATED, 0.0)
	return true


## 轻 LB 弹反成功：震晕 1.3s（TONG_SWEEP 标准回报）
func on_parried(_from_pos: Vector3, _parry_tier: StringName = &"light") -> void:
	if is_defeated:
		return
	spawn_popup("弹反晕 1.3s!", Color(0.42, 0.98, 0.96))
	boss_feedback.emit("叮！液压钳被震开，硬直 1.3s！（X/J 可打 3 HP）", Color(0.42, 0.98, 0.96))
	hitstop_requested.emit(0.06)
	camera_shake_requested.emit(0.26, 0.16)
	_enter_state(BossState.STUNNED, 1.30)


## B+LB 重钟弹反（无冲刺脱轨）：直接震晕铁枢 1.5s + 3 HP
func on_heavy_parried(_from_pos: Vector3, _aim_dir: Vector3 = Vector3.ZERO) -> void:
	if is_defeated:
		return
	spawn_popup("重钟震退!", Color(1.0, 0.78, 0.24))
	boss_feedback.emit("当——！B+LB 熔金重钟震退铁枢！（-3 HP · 硬直 1.5s）", Color(1.0, 0.80, 0.24))
	hitstop_requested.emit(0.06)
	camera_shake_requested.emit(0.32, 0.20)
	take_damage(3, Vector3.UP, true, true, &"heavy_parry_recoil")
	if not is_defeated and state != BossState.PHASE_TRANSITION:
		_enter_state(BossState.STUNNED, 1.50)


func apply_stun(duration: float, _push_dir: Vector3 = Vector3.ZERO) -> void:
	if is_defeated:
		return
	if state == BossState.DEFEATED or state == BossState.PHASE_TRANSITION:
		return
	_enter_state(BossState.STUNNED, maxf(stun_timer, duration))


func spawn_popup(text: String, color: Color) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 52
	lbl.pixel_size = 0.014
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.outline_size = 8
	lbl.outline_modulate = Color(0.06, 0.04, 0.02, 0.96)
	lbl.modulate = color
	if _popup_font != null:
		lbl.font = _popup_font
	lbl.top_level = true
	parent_node.add_child(lbl)
	lbl.global_position = global_position + Vector3(0.0, 1.25, 1.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 1.4, 0.92).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.92).set_delay(0.28)
	tw.chain().tween_callback(lbl.queue_free)


func get_state_label() -> String:
	match state:
		BossState.DEFEATED:
			return "熄炉鞠躬（自由摇铃玩具！）"
		BossState.STUNNED:
			return "过载眩晕（X/J 可打 3 HP！）"
		BossState.TONG_WINDUP, BossState.TONG_SWEEP:
			return "液压钳广角横扫（轻 LB 弹反晕 1.3s）"
		BossState.ARC_ORB_WINDUP:
			return "胸炉电弧双投（LB 吞弹 D-60 反轰 5 HP）"
		BossState.CRATE_SHOVE_MOVE, BossState.CRATE_SHOVE_STRIKE:
			return "推落电容箱（B+LB 重钟弹飞砸回 8 HP！）"
		BossState.BELL_SPIN_WINDUP:
			return "摇响胸前黄铜钟！（X/J 打断 3 HP！）"
		BossState.FLOOR_SLAM_DROP, BossState.FLOOR_SLAM_RECOVER:
			return "落底震地波（D-87 不可弹反 · 跳 A 躲避）"
		BossState.PHASE_TRANSITION:
			return "半血过载！即将 180° 翻转加落 2 箱！"
		_:
			return "避爆游走（把铁枢困在 5.2m 爆圈里再引爆！）"


func _update_visuals(delta: float) -> void:
	if _rig == null:
		return
	# 1. 根据状态平滑旋转身体（低位正立 / 侧壁推箱内向 / 谢幕地板鞠躬）
	var target_rz: float = 0.0
	if state == BossState.DEFEATED:
		target_rz = 0.0
		_rig.rotation.x = lerpf(_rig.rotation.x, deg_to_rad(18.0) * _bow_progress, minf(1.0, delta * 5.0))
	elif state == BossState.CRATE_SHOVE_MOVE or state == BossState.CRATE_SHOVE_STRIKE:
		target_rz = -PI * 0.22 if _shove_target_pos.x < 0.0 else PI * 0.22
		_rig.rotation.x = 0.0
	elif state == BossState.STUNNED:
		_rig.rotation.x = sin(_anim_time * 22.0) * 0.10
		target_rz = sin(_anim_time * 24.0) * 0.24
	else:
		_rig.rotation.x = 0.0
		target_rz = clampf(-cos(_patrol_phase) * 0.08, -0.14, 0.14) if state == BossState.PATROL else 0.0
	_rig.rotation.z = lerp_angle(_rig.rotation.z, target_rz, minf(1.0, delta * 9.0))

	if _rival_ring_mat != null:
		if _evading_blast:
			_rival_ring_mat.albedo_color = Color(1.0, 0.28, 0.18, 0.96)
		elif phase == 2:
			_rival_ring_mat.albedo_color = Color(1.0, 0.42, 0.16, 0.92)
		else:
			_rival_ring_mat.albedo_color = Color(1.0, 0.78, 0.24, 0.90)

	# 2. 吊架滑轮转动与压力表指针晃动
	for w in _trolley_wheels:
		w.rotation.y += delta * 3.2
	if _gauge_needle != null:
		var pressure: float = 0.8 if phase == 1 else 2.2
		_gauge_needle.rotation.z = -0.8 + sin(_anim_time * 8.0 * pressure) * 0.55

	# 3. 炉膛与铸铁机身情绪色彩（受击闪白 / P2 过载炽红 / 谢幕暖奶油）
	if _body_mat != null:
		_body_mat.albedo_color = Color(0.95, 0.88, 0.72) if _hurt_flash_timer > 0.0 else Color(0.19, 0.21, 0.24)
	if _furnace_mat != null:
		if state == BossState.DEFEATED:
			_furnace_mat.albedo_color = Color(1.0, 0.94, 0.78)
			_furnace_mat.emission = Color(1.0, 0.86, 0.56)
			_furnace_mat.emission_energy_multiplier = 1.2
		elif state == BossState.ARC_ORB_WINDUP:
			_furnace_mat.albedo_color = Color(0.45, 0.98, 1.0)
			_furnace_mat.emission = Color(0.32, 0.95, 1.0)
			_furnace_mat.emission_energy_multiplier = 3.2
		elif phase == 2:
			_furnace_mat.albedo_color = Color(1.0, 0.30, 0.12)
			_furnace_mat.emission = Color(1.0, 0.22, 0.08)
			_furnace_mat.emission_energy_multiplier = 3.1
		else:
			_furnace_mat.albedo_color = Color(1.0, 0.48, 0.14)
			_furnace_mat.emission = Color(1.0, 0.42, 0.08)
			_furnace_mat.emission_energy_multiplier = 2.4

	# 4. 胸前黄铜转舱警钟摇摆与金色扩散波
	if _chest_bell_pivot != null and _chest_bell_mat != null:
		if state == BossState.BELL_SPIN_WINDUP:
			_chest_bell_pivot.rotation.z = sin(_anim_time * 34.0) * 0.52
			_chest_bell_mat.emission_energy_multiplier = 2.4 + sin(_anim_time * 28.0) * 0.9
		else:
			_chest_bell_pivot.rotation.z = lerpf(_chest_bell_pivot.rotation.z, sin(_anim_time * 2.2) * 0.08, minf(1.0, delta * 8.0))
			_chest_bell_mat.emission_energy_multiplier = lerpf(_chest_bell_mat.emission_energy_multiplier, 0.45, minf(1.0, delta * 6.0))

	for i in range(_bell_wave_rings.size()):
		var wr: MeshInstance3D = _bell_wave_rings[i]
		var wm: StandardMaterial3D = _bell_wave_mats[i]
		if state == BossState.BELL_SPIN_WINDUP:
			var t_wave: float = fposmod(_bell_wave_progress * 1.45 + float(i) * 0.5, 1.0)
			var sc: float = lerpf(0.65, 3.85, t_wave)
			wr.visible = true
			wr.scale = Vector3(sc, sc, 1.0)
			wm.albedo_color = Color(1.0, 0.86, 0.24, (1.0 - t_wave) * 0.92)
		else:
			wr.visible = false

	# 5. 液压机械钳动作
	if _tong_l_pivot != null and _tong_r_pivot != null:
		var tl: float = 0.20 + sin(_anim_time * 3.4) * 0.18
		var tr: float = -0.20 - sin(_anim_time * 3.4) * 0.18
		if state == BossState.TONG_WINDUP or state == BossState.TONG_SWEEP:
			tl = 1.25 + sin(_anim_time * 18.0) * 0.30
			tr = -1.25 - sin(_anim_time * 18.0) * 0.30
		elif state == BossState.BELL_SPIN_WINDUP:
			tl = 0.65
			tr = -0.65
		elif state == BossState.STUNNED:
			tl = -1.65
			tr = 1.65
		elif state == BossState.DEFEATED:
			tl = -0.55 * _bow_progress
			tr = 0.55 * _bow_progress
		_tong_l_pivot.rotation.z = lerp_angle(_tong_l_pivot.rotation.z, tl, minf(1.0, delta * 12.0))
		_tong_r_pivot.rotation.z = lerp_angle(_tong_r_pivot.rotation.z, tr, minf(1.0, delta * 12.0))

	# 6. 弹反预告光环
	if _warn_ring != null and _warn_ring_mat != null:
		var show_warn: bool = is_telegraphing and is_parryable and not is_defeated
		_warn_ring.visible = show_warn
		if show_warn:
			var pulse: float = 0.96 + 0.14 * sin(_anim_time * 22.0)
			_warn_ring.scale = Vector3(pulse, pulse, 1.0)
			if attack_weight == &"heavy":
				_warn_ring_mat.albedo_color = Color(1.0, 0.32, 0.12, 0.94)
			else:
				_warn_ring_mat.albedo_color = Color(0.42, 0.98, 0.96, 0.90)
