class_name BossConnect4
extends CharacterBody3D

## 03 · 翻房电箱 Boss：「铁枢柜匠」（F9 · D-75 去皮肤化重做）
## 100 HP = 50 + 50 硬锁转阶段 · 倒悬于封闭工字钢天车轨的铸铁锅炉管家：
## - 外形：铸铁铆钉圆筒锅炉躯体 + 炽橙炉膛胸栅 + 压力表穹顶铁帽 + 顶部双轮轨道吊架 + 双液压机械钳
## - 六大招式：
##   1. TONG_SWEEP       (轻钳横扫 · attack_weight=&"light" · LB 弹反震晕 1.3s)
##   2. ARC_ORB_THROW    (胸炉双发可吞电弧球 · can_swallow=true · D-60 反轰 5 HP / 炸开关 / 点箱堆)
##   3. CRATE_SHOVE      (沿轨重推高处电容箱扣落砸场，提前 0.7s 齿轮警示 + 红影)
##   4. GANTRY_RAM       (D-83 红色激光死锁重冲 · attack_weight=&"heavy" · B+LB 借轨势脱轨撞墙/开关 6 HP + 1.8s 晕 + 免费翻舱)
##   5. FLOOR_DROP_SLAM  (落底重砸发出 1 HP 可跳/可 LB 弹反地波)
##   6. MANUAL_SPIN_CLAW (主动伸钳抢拉黄铜翻舱开关 · X/J 挥鞭可直接打断并造成 3 HP!)
## - P2（50 HP 硬锁）：炉心炽红、触发 1 次免费 180° 翻转并加落 2 块电容箱（全场 4 → 6 块）。

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal phase_changed(new_phase: int)
signal boss_feedback(message: String, accent_color: Color)
signal request_spawn_arc_orb(origin: Vector3, dir: Vector3)
signal request_shove_crate(boss_world_pos: Vector3)
signal request_floor_slam_wave(origin_x: float)
signal request_spin_switch_attempt(switch_idx: int)
signal request_derail_switch_flip(switch_idx: int)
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
	RAM_LASER_TELEGRAPH,
	GANTRY_RAM,
	FLOOR_SLAM_DROP,
	FLOOR_SLAM_RECOVER,
	MANUAL_SPIN_MOVE,
	MANUAL_SPIN_CLAW,
	DERAIL_KNOCKBACK,
	STUNNED,
	PHASE_TRANSITION,
	DEFEATED,
}

const MAX_HP: int = 100
const PHASE_2_HP: int = 50
const RAIL_HALF: float = 9.40
const ARENA_FLOOR_Y: float = -11.0
const BOSS_WALL_CLEARANCE: float = 1.60

const MOVE_CYCLE_P1: Array[StringName] = [
	&"TONG_SWEEP",
	&"ARC_ORB_THROW",
	&"CRATE_SHOVE",
	&"GANTRY_RAM",
	&"MANUAL_SPIN_CLAW",
	&"FLOOR_DROP_SLAM",
]

const MOVE_CYCLE_P2: Array[StringName] = [
	&"GANTRY_RAM",
	&"ARC_ORB_THROW",
	&"MANUAL_SPIN_CLAW",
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
var derail_count: int = 0
var orbs_fired_count: int = 0
var slams_fired_count: int = 0
var shoves_fired_count: int = 0
var last_damage_source: StringName = &""
var rail_wall_index: int = 0 # 0=顶 1=右 2=底 3=左
var target_switch_idx: int = 0

# 内部运行状态
var _player_ref: Node3D = null
var _state_timer: float = 0.0
var _anim_time: float = 0.0
var _hit_cooldown: float = 0.0
var _hurt_flash_timer: float = 0.0
var _move_idx: int = 0
var _rail_s: float = 0.5 # 顺时针环绕工字轨进度 [0..4): [0,1)=顶 [1,2)=右 [2,3)=底 [3,4)=左
var _rail_speed: float = 0.34
var _rail_dir: float = 1.0
var _target_rail_s: float = 0.5
var _facing: float = 1.0
var _hit_done_this_attack: bool = false
var _orbs_left_in_volley: int = 0
var _orb_shot_cd: float = 0.0
var _ram_dir: Vector3 = Vector3.RIGHT
var _ram_start_pos: Vector3 = Vector3.ZERO
var _derail_dir: Vector3 = Vector3.RIGHT
var _derail_switch_idx: int = 1
var _phase2_triggered: bool = false
var _bow_progress: float = 0.0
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
var _tong_l_pivot: Node3D = null
var _tong_r_pivot: Node3D = null
var _trolley_wheels: Array[MeshInstance3D] = []
var _gauge_needle: MeshInstance3D = null
var _warn_ring: MeshInstance3D = null
var _warn_ring_mat: StandardMaterial3D = null
var _laser_beam: MeshInstance3D = null
var _laser_mat: StandardMaterial3D = null
var _spin_tether_beam: MeshInstance3D = null
var _popup_font: SystemFont = null


func _ready() -> void:
	add_to_group(&"enemies")
	collision_layer = 2
	collision_mask = 0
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
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 2.3, 1.8)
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

	# 双液压机械钳（左右对称，会横扫、推箱、伸爪抢开关）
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

	# D-83 红色激光锁定线（GANTRY_RAM 重冲预告）
	_laser_beam = MeshInstance3D.new()
	_laser_beam.top_level = true
	var lb_mesh := BoxMesh.new()
	lb_mesh.size = Vector3(1.0, 0.16, 0.16)
	_laser_beam.mesh = lb_mesh
	_laser_mat = StandardMaterial3D.new()
	_laser_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_laser_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_mat.albedo_color = Color(1.0, 0.12, 0.10, 0.90)
	_laser_beam.set_surface_override_material(0, _laser_mat)
	_laser_beam.visible = false
	add_child(_laser_beam)

	# MANUAL_SPIN_CLAW 抢拉开关警示钢索
	_spin_tether_beam = MeshInstance3D.new()
	_spin_tether_beam.top_level = true
	var st_mesh := BoxMesh.new()
	st_mesh.size = Vector3(1.0, 0.20, 0.18)
	_spin_tether_beam.mesh = st_mesh
	var st_mat := StandardMaterial3D.new()
	st_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	st_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	st_mat.albedo_color = Color(1.0, 0.80, 0.16, 0.92)
	_spin_tether_beam.set_surface_override_material(0, st_mat)
	_spin_tether_beam.visible = false
	add_child(_spin_tether_beam)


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
	derail_count = 0
	orbs_fired_count = 0
	slams_fired_count = 0
	shoves_fired_count = 0
	last_damage_source = &""
	_move_idx = 0
	_rail_s = 0.5
	_rail_dir = 1.0
	_phase2_triggered = false
	_hit_cooldown = 0.0
	_hurt_flash_timer = 0.0
	_bow_progress = 0.0
	_orbs_left_in_volley = 0
	_orb_shot_cd = 0.0
	velocity = Vector3.ZERO
	global_position = Vector3(start_pos.x, start_pos.y, 0.0)
	_enter_state(BossState.PATROL, 1.05)
	_reset_visuals()
	hp_changed.emit(hp, max_hp, phase)


func _reset_visuals() -> void:
	if _rig != null:
		_rig.rotation = Vector3(0.0, 0.0, PI) # 默认顶轨倒悬
		_rig.position = Vector3.ZERO
		_rig.scale = Vector3.ONE
	if _furnace_mat != null:
		_furnace_mat.albedo_color = Color(1.0, 0.48, 0.14)
		_furnace_mat.emission = Color(1.0, 0.42, 0.08)
		_furnace_mat.emission_energy_multiplier = 2.4
	if _warn_ring != null:
		_warn_ring.visible = false
	if _laser_beam != null:
		_laser_beam.visible = false
	if _spin_tether_beam != null:
		_spin_tether_beam.visible = false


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


func _nearest_switch_to(pos: Vector3) -> int:
	var best_idx: int = 0
	var best_dist: float = INF
	for i in range(_switch_positions.size()):
		var d: float = pos.distance_to(_switch_positions[i])
		if d < best_dist:
			best_dist = d
			best_idx = i
	return best_idx


func _switch_to_rail_s(sw_idx: int) -> float:
	match sw_idx:
		0: return 3.22 # 左壁开关 (-10.15, -6.5)
		1: return 1.78 # 右壁开关 (+10.15, -6.5)
		_: return 0.50 # 顶部开关 (0, +9.25)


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
	if _laser_beam != null:
		_laser_beam.visible = false
	if _spin_tether_beam != null:
		_spin_tether_beam.visible = false

	match next_state:
		BossState.TONG_WINDUP:
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"light"
			if _player_ref != null:
				_facing = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0
			if audio_chime != null:
				audio_chime.play_beetle_bell_ring()
			boss_feedback.emit("铁枢液压钳横扫！轻 LB 弹反震晕 1.3s！", Color(0.45, 0.96, 1.0))
		BossState.TONG_SWEEP:
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"light"
		BossState.ARC_ORB_WINDUP:
			_orbs_left_in_volley = 2
			_orb_shot_cd = 0.25
			if audio_chime != null:
				audio_chime.play_orb_pickup()
			boss_feedback.emit("胸炉电弧双投！LB 吞弹 → D-60 反轰 5 HP / 炸开顶闸！", Color(0.46, 0.98, 1.0))
		BossState.CRATE_SHOVE_MOVE:
			_target_rail_s = 0.25 if randf() < 0.5 else 0.75
		BossState.CRATE_SHOVE_STRIKE:
			shoves_fired_count += 1
			if audio_chime != null:
				audio_chime.play_iron_clang()
			request_shove_crate.emit(global_position)
			boss_feedback.emit("铁枢重推电容箱！注意地面红色落影！", Color(1.0, 0.72, 0.28))
		BossState.RAM_LASER_TELEGRAPH:
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"heavy"
			_ram_start_pos = global_position
			if _player_ref != null:
				var to_p: Vector3 = _player_ref.global_position - global_position
				to_p.z = 0.0
				_ram_dir = to_p.normalized() if to_p.length_squared() > 0.04 else Vector3.DOWN
			else:
				_ram_dir = Vector3.DOWN
			if audio_chime != null:
				audio_chime.play_beetle_steam_chug()
			boss_feedback.emit("红激光锁定重冲！[B+LB] 脱轨撞开关（6 HP + 1.8s 晕 + 翻舱）！", Color(1.0, 0.36, 0.20))
		BossState.GANTRY_RAM:
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"heavy"
			if _player_ref != null:
				var to_p2: Vector3 = _player_ref.global_position - global_position
				to_p2.z = 0.0
				if to_p2.length_squared() > 0.04:
					_ram_dir = to_p2.normalized()
		BossState.FLOOR_SLAM_DROP:
			if audio_chime != null:
				audio_chime.play_beetle_steam_chug()
		BossState.FLOOR_SLAM_RECOVER:
			slams_fired_count += 1
			if audio_chime != null:
				audio_chime.play_beetle_ear_slam()
			camera_shake_requested.emit(0.32, 0.22)
			request_floor_slam_wave.emit(global_position.x)
			boss_feedback.emit("震地电波！按 A 跳起或轻 LB 弹反！", Color(1.0, 0.80, 0.26))
		BossState.MANUAL_SPIN_MOVE:
			target_switch_idx = randi() % maxi(1, _switch_positions.size())
			_target_rail_s = _switch_to_rail_s(target_switch_idx)
		BossState.MANUAL_SPIN_CLAW:
			boss_feedback.emit("铁枢抢拉转舱开关！快用 X/J 挥鞭打断（3 HP）！", Color(1.0, 0.86, 0.22))
			if audio_chime != null:
				audio_chime.play_brass_band_snap()
		BossState.DERAIL_KNOCKBACK:
			velocity = _derail_dir * 26.0
		BossState.STUNNED:
			stun_timer = dur
			velocity = Vector3.ZERO
		BossState.PHASE_TRANSITION:
			if audio_chime != null:
				audio_chime.play_heavy_clash_boom()
				audio_chime.play_brass_band_snap()
			boss_feedback.emit("半血过载！铁枢柜匠触发 180° 翻转并加落 2 块电容箱（共 6 块）！", Color(1.0, 0.62, 0.18))
		BossState.DEFEATED:
			is_defeated = true
			permanently_defeated = true
			velocity = Vector3.ZERO
			if audio_chime != null:
				audio_chime.play_beetle_pass_sigh()
			boss_feedback.emit("铁枢柜匠熄炉鞠躬！压载转轮室已转为自由翻舱机关！", Color(1.0, 0.92, 0.56))
			defeated_signal.emit()


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
	_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - delta)

	# 翻舱预警/旋转期间暂停行动防止冷箭冤死
	if arena_ctrl != null and (arena_ctrl.get("is_rotating") == true or arena_ctrl.get("is_warning") == true):
		_update_visuals(delta)
		return

	if state == BossState.DEFEATED:
		_bow_progress = minf(1.0, _bow_progress + delta * 1.4)
		global_position = global_position.lerp(Vector3(0.0, RAIL_HALF - 0.15, 0.0), minf(1.0, delta * 3.0))
		_update_visuals(delta)
		return

	if state == BossState.DORMANT:
		_update_visuals(delta)
		return

	_state_timer -= delta
	match state:
		BossState.PATROL:
			var spd: float = (_rail_speed * (1.28 if phase == 2 else 1.0)) * _rail_dir
			_rail_s = fposmod(_rail_s + spd * delta, 4.0)
			global_position = global_position.lerp(rail_s_to_pos(_rail_s), minf(1.0, delta * 7.0))
			if _state_timer <= 0.0:
				_advance_next_move()
		BossState.TONG_WINDUP:
			var approach_pos: Vector3 = global_position
			if _player_ref != null:
				approach_pos = Vector3(clampf(_player_ref.global_position.x - _facing * 2.6, -RAIL_HALF, RAIL_HALF), clampf(_player_ref.global_position.y + 0.6, -RAIL_HALF, RAIL_HALF), 0.0)
			global_position = global_position.lerp(approach_pos, minf(1.0, delta * 4.5))
			if _state_timer <= 0.0:
				_enter_state(BossState.TONG_SWEEP, 0.44)
		BossState.TONG_SWEEP:
			global_position.x = clampf(global_position.x + _facing * 14.5 * delta, -RAIL_HALF, RAIL_HALF)
			if not _hit_done_this_attack and _is_close_to_player(2.0):
				_hit_done_this_attack = true
				_damage_player_if_unparried(Vector3(_facing, 0.35, 0.0))
			if _state_timer <= 0.0:
				_enter_state(BossState.PATROL, 0.85 if phase == 1 else 0.58)
		BossState.ARC_ORB_WINDUP:
			_orb_shot_cd -= delta
			if _orbs_left_in_volley > 0 and _orb_shot_cd <= 0.0:
				_orbs_left_in_volley -= 1
				_orb_shot_cd = 0.55 if phase == 1 else 0.42
				orbs_fired_count += 1
				var dir := Vector3.DOWN
				if _player_ref != null:
					var diff: Vector3 = _player_ref.global_position - global_position
					diff.z = 0.0
					if diff.length_squared() > 0.04:
						dir = diff.normalized()
				request_spawn_arc_orb.emit(global_position + dir * 1.4, dir)
			if _state_timer <= 0.0 and _orbs_left_in_volley <= 0:
				_enter_state(BossState.PATROL, 0.90 if phase == 1 else 0.60)
		BossState.CRATE_SHOVE_MOVE:
			var tpos: Vector3 = rail_s_to_pos(_target_rail_s)
			global_position = global_position.move_toward(tpos, 11.5 * delta)
			_rail_s = _target_rail_s
			if global_position.distance_to(tpos) < 0.35 or _state_timer <= 0.0:
				_enter_state(BossState.CRATE_SHOVE_STRIKE, 0.52)
		BossState.CRATE_SHOVE_STRIKE:
			if _state_timer <= 0.0:
				_enter_state(BossState.PATROL, 0.85 if phase == 1 else 0.60)
		BossState.RAM_LASER_TELEGRAPH:
			# D-83：蓄力阶段红激光紧咬玩家，除非玩家 B+LB 弹反或超机动脱锁
			if _player_ref != null:
				var to_p: Vector3 = _player_ref.global_position - global_position
				to_p.z = 0.0
				if to_p.length_squared() > 0.04:
					_ram_dir = _ram_dir.lerp(to_p.normalized(), minf(1.0, delta * 9.0)).normalized()
			_update_laser_beam(global_position, global_position + _ram_dir * 22.0)
			if _state_timer <= 0.0:
				_enter_state(BossState.GANTRY_RAM, 0.72)
		BossState.GANTRY_RAM:
			var spd_ram: float = 21.5 if phase == 1 else 25.0
			global_position += _ram_dir * spd_ram * delta
			global_position.x = clampf(global_position.x, -RAIL_HALF, RAIL_HALF)
			global_position.y = clampf(global_position.y, -RAIL_HALF, RAIL_HALF)
			if not _hit_done_this_attack and _is_close_to_player(2.05):
				_hit_done_this_attack = true
				_damage_player_if_unparried(_ram_dir + Vector3(0.0, 0.3, 0.0))
			if absf(global_position.x) >= RAIL_HALF - 0.05 or absf(global_position.y) >= RAIL_HALF - 0.05 or _state_timer <= 0.0:
				_enter_state(BossState.PATROL, 0.95 if phase == 1 else 0.68)
		BossState.FLOOR_SLAM_DROP:
			global_position.y = move_toward(global_position.y, -RAIL_HALF, 23.0 * delta)
			if global_position.y <= -RAIL_HALF + 0.08 or _state_timer <= 0.0:
				global_position.y = -RAIL_HALF
				_enter_state(BossState.FLOOR_SLAM_RECOVER, 0.72)
		BossState.FLOOR_SLAM_RECOVER:
			if _state_timer <= 0.0:
				_rail_s = 2.5
				_enter_state(BossState.PATROL, 0.85 if phase == 1 else 0.58)
		BossState.MANUAL_SPIN_MOVE:
			var sw_pos: Vector3 = _switch_positions[clampi(target_switch_idx, 0, _switch_positions.size() - 1)]
			var approach := Vector3(clampf(sw_pos.x, -RAIL_HALF, RAIL_HALF), clampf(sw_pos.y, -RAIL_HALF, RAIL_HALF), 0.0)
			global_position = global_position.move_toward(approach, 10.5 * delta)
			_rail_s = _target_rail_s
			if global_position.distance_to(approach) < 0.65 or _state_timer <= 0.0:
				_enter_state(BossState.MANUAL_SPIN_CLAW, 1.15 if phase == 1 else 0.95)
		BossState.MANUAL_SPIN_CLAW:
			var sw_p: Vector3 = _switch_positions[clampi(target_switch_idx, 0, _switch_positions.size() - 1)]
			_update_spin_tether(global_position, sw_p)
			if _state_timer <= 0.0:
				request_spin_switch_attempt.emit(target_switch_idx)
				_enter_state(BossState.PATROL, 1.10)
		BossState.DERAIL_KNOCKBACK:
			# B+LB 借轨势脱轨撞墙/撞开关 → 6 HP + 1.8s 眩晕 + 免费翻舱！
			global_position += _derail_dir * 26.0 * delta
			var hit_wall: bool = absf(global_position.x) >= RAIL_HALF - 0.1 or absf(global_position.y) >= RAIL_HALF - 0.1
			if hit_wall or _state_timer <= 0.0:
				global_position.x = clampf(global_position.x, -RAIL_HALF, RAIL_HALF)
				global_position.y = clampf(global_position.y, -RAIL_HALF, RAIL_HALF)
				_derail_switch_idx = _nearest_switch_to(global_position)
				derail_count += 1
				camera_shake_requested.emit(0.45, 0.28)
				if audio_chime != null:
					audio_chime.play_beetle_ear_slam()
				take_damage(6, -_derail_dir, true, true, &"ballast_derail")
				request_derail_switch_flip.emit(_derail_switch_idx)
				if not is_defeated and state != BossState.PHASE_TRANSITION:
					_enter_state(BossState.STUNNED, 1.80)
		BossState.STUNNED:
			if stun_timer <= 0.0 and _state_timer <= 0.0:
				_enter_state(BossState.PATROL, 0.80)
		BossState.PHASE_TRANSITION:
			global_position = global_position.lerp(Vector3(0.0, RAIL_HALF, 0.0), minf(1.0, delta * 8.0))
			if _state_timer <= 0.0:
				request_phase2_overdrive.emit()
				_enter_state(BossState.PATROL, 0.90)

	global_position.z = 0.0
	_update_visuals(delta)


func _advance_next_move() -> void:
	var cycle: Array[StringName] = MOVE_CYCLE_P1 if phase == 1 else MOVE_CYCLE_P2
	var move_name: StringName = cycle[_move_idx % cycle.size()]
	_move_idx += 1
	match move_name:
		&"TONG_SWEEP":
			_enter_state(BossState.TONG_WINDUP, 0.72 if phase == 1 else 0.58)
		&"ARC_ORB_THROW":
			_enter_state(BossState.ARC_ORB_WINDUP, 1.45 if phase == 1 else 1.15)
		&"CRATE_SHOVE":
			_enter_state(BossState.CRATE_SHOVE_MOVE, 1.10)
		&"GANTRY_RAM":
			_enter_state(BossState.RAM_LASER_TELEGRAPH, 0.95 if phase == 1 else 0.80)
		&"FLOOR_DROP_SLAM":
			_enter_state(BossState.FLOOR_SLAM_DROP, 1.05)
		&"MANUAL_SPIN_CLAW":
			_enter_state(BossState.MANUAL_SPIN_MOVE, 1.35)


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
	return Vector2(1.25, 1.25)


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
		or hit_source == &"ballast_derail"
		or hit_source == &"crate_drop"
		or hit_source == &"swallow_shot"
		or String(hit_source).begins_with("ultimate_")
	)
	if not is_big and _hit_cooldown > 0.0:
		return false

	var real_dmg: int = amount
	var interrupted_spin: bool = false
	if hit_source == &"whip":
		# X/J 劈胸炉 2–3 HP；若正在抢拉转舱开关则直接打断并奖励 3 HP + 0.85s 硬直！
		if state == BossState.MANUAL_SPIN_CLAW:
			interrupted_spin = true
			spin_grab_interrupted_count += 1
			real_dmg = 3
			spawn_popup("打断抢闸! -3", Color(1.0, 0.90, 0.30))
			boss_feedback.emit("漂亮！X/J 打断了铁枢抢拉开关！（-3 HP）", Color(1.0, 0.90, 0.34))
		elif state == BossState.STUNNED:
			real_dmg = 3
		else:
			real_dmg = 2
	elif hit_source == &"swallow_shot":
		real_dmg = 5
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


## B+LB 重钟爆弹：借轨势脱轨撞向最近黄铜开关/墙壁 → 6 HP + 1.8s 晕 + 免费翻舱！
func on_heavy_parried(from_pos: Vector3, aim_dir: Vector3 = Vector3.ZERO) -> void:
	if is_defeated:
		return
	var dir := Vector3(aim_dir.x, aim_dir.y, 0.0)
	if dir.length_squared() < 0.04:
		dir = global_position - from_pos
		dir.z = 0.0
	if dir.length_squared() < 0.04:
		dir = Vector3.RIGHT
	_derail_dir = dir.normalized()
	spawn_popup("脱轨撞闸!", Color(1.0, 0.78, 0.24))
	boss_feedback.emit("当——！B+LB 借轨势把铁枢柜匠震脱轨撞向转舱开关！", Color(1.0, 0.80, 0.24))
	hitstop_requested.emit(0.07)
	camera_shake_requested.emit(0.42, 0.24)
	_enter_state(BossState.DERAIL_KNOCKBACK, 0.75)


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
	lbl.global_position = global_position + Vector3(0.0, 2.05, 1.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 1.4, 0.92).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.92).set_delay(0.28)
	tw.chain().tween_callback(lbl.queue_free)


func get_state_label() -> String:
	match state:
		BossState.DEFEATED:
			return "熄炉鞠躬（自由翻舱玩具！）"
		BossState.STUNNED:
			return "过载眩晕（X/J 可打 3 HP！）"
		BossState.TONG_WINDUP, BossState.TONG_SWEEP:
			return "液压钳横扫（轻 LB 弹反晕 1.3s）"
		BossState.ARC_ORB_WINDUP:
			return "胸炉电弧双投（LB 吞弹 D-60 反轰 5 HP）"
		BossState.CRATE_SHOVE_MOVE, BossState.CRATE_SHOVE_STRIKE:
			return "推落电容箱（盯地面红色落影）"
		BossState.RAM_LASER_TELEGRAPH, BossState.GANTRY_RAM:
			return "D-83 激光重冲（B+LB 脱轨 6 HP + 翻舱！）"
		BossState.FLOOR_SLAM_DROP, BossState.FLOOR_SLAM_RECOVER:
			return "落底震地波（跳 A 或轻 LB 弹反）"
		BossState.MANUAL_SPIN_MOVE, BossState.MANUAL_SPIN_CLAW:
			return "抢拉转舱开关（X/J 打断 3 HP！）"
		BossState.DERAIL_KNOCKBACK:
			return "脱轨轰撞开关中！"
		BossState.PHASE_TRANSITION:
			return "半血过载！即将 180° 翻转加落 2 箱！"
		_:
			return "倒悬巡轨（撞开关翻舱引爆 3+ 电容箱！）"


func _update_laser_beam(from_pos: Vector3, to_pos: Vector3) -> void:
	if _laser_beam == null:
		return
	_laser_beam.visible = true
	var diff: Vector3 = to_pos - from_pos
	diff.z = 0.0
	var dist: float = maxf(0.1, diff.length())
	_laser_beam.global_position = (from_pos + to_pos) * 0.5 + Vector3(0.0, 0.0, 0.65)
	_laser_beam.rotation = Vector3(0.0, 0.0, atan2(diff.y, diff.x))
	_laser_beam.scale = Vector3(dist, 0.8 + sin(_anim_time * 36.0) * 0.35, 1.0)


func _update_spin_tether(from_pos: Vector3, to_pos: Vector3) -> void:
	if _spin_tether_beam == null:
		return
	_spin_tether_beam.visible = true
	var diff: Vector3 = to_pos - from_pos
	diff.z = 0.0
	var dist: float = maxf(0.1, diff.length())
	_spin_tether_beam.global_position = (from_pos + to_pos) * 0.5 + Vector3(0.0, 0.0, 0.55)
	_spin_tether_beam.rotation = Vector3(0.0, 0.0, atan2(diff.y, diff.x))
	_spin_tether_beam.scale = Vector3(dist, 0.8 + sin(_anim_time * 24.0) * 0.25, 1.0)


func _update_visuals(delta: float) -> void:
	if _rig == null:
		return
	# 1. 根据当前工字轨位置平滑旋转身体（顶轨倒悬 / 侧壁内向 / 底轨正立）
	var target_rz: float = _rail_s_wall_angle(_rail_s)
	if state == BossState.DEFEATED:
		target_rz = PI
		_rig.rotation.x = lerpf(_rig.rotation.x, deg_to_rad(18.0) * _bow_progress, minf(1.0, delta * 5.0))
	elif state == BossState.STUNNED:
		_rig.rotation.x = 0.0
		target_rz += sin(_anim_time * 18.0) * 0.16
	else:
		_rig.rotation.x = 0.0
	_rig.rotation.z = lerp_angle(_rig.rotation.z, target_rz, minf(1.0, delta * 9.0))

	# 2. 吊架滑轮转动与压力表指针晃动
	for w in _trolley_wheels:
		w.rotation.y += delta * (12.0 if state == BossState.GANTRY_RAM else 3.2)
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

	# 4. 液压机械钳动作
	if _tong_l_pivot != null and _tong_r_pivot != null:
		var tl: float = 0.20 + sin(_anim_time * 3.4) * 0.18
		var tr: float = -0.20 - sin(_anim_time * 3.4) * 0.18
		if state == BossState.TONG_WINDUP or state == BossState.TONG_SWEEP:
			tl = 1.25 + sin(_anim_time * 18.0) * 0.30
			tr = -1.25 - sin(_anim_time * 18.0) * 0.30
		elif state == BossState.MANUAL_SPIN_CLAW:
			tl = 0.55 + sin(_anim_time * 22.0) * 0.22
			tr = -0.55
		elif state == BossState.STUNNED:
			tl = -1.65
			tr = 1.65
		elif state == BossState.DEFEATED:
			tl = -0.55 * _bow_progress
			tr = 0.55 * _bow_progress
		_tong_l_pivot.rotation.z = lerp_angle(_tong_l_pivot.rotation.z, tl, minf(1.0, delta * 12.0))
		_tong_r_pivot.rotation.z = lerp_angle(_tong_r_pivot.rotation.z, tr, minf(1.0, delta * 12.0))

	# 5. 弹反预告光环
	if _warn_ring != null and _warn_ring_mat != null:
		var show_warn: bool = is_telegraphing and not is_defeated
		_warn_ring.visible = show_warn
		if show_warn:
			var pulse: float = 0.96 + 0.14 * sin(_anim_time * 22.0)
			_warn_ring.scale = Vector3(pulse, pulse, 1.0)
			if attack_weight == &"heavy":
				_warn_ring_mat.albedo_color = Color(1.0, 0.32, 0.12, 0.94)
			else:
				_warn_ring_mat.albedo_color = Color(0.42, 0.98, 0.96, 0.90)
