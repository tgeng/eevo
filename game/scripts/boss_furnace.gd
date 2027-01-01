class_name BossFurnace
extends CharacterBody3D

## C-01「曜枢分选炉」（11 · 三色夹炉 Boss · 110 HP = 55 + 55 硬门槛）
## 独立几何工业人设（严禁继承 TestEnemy，零赌博/扑克/麻将术语）：
## - 卧式黄铜离心鼓炉（坐落于滑轨雪橇底架上，宽约 4.5m、高约 3.2m）
## - 顶部白瓷炮塔（发射可 D-60 吞咽的热弹 / 可 LB 弹反或起跳躲避的低矮地渣浪）
## - 左侧大张力黄铜进料漏斗（提示吞芯/抽芯投炉入口）
## - 正面 3 口纵向发光玻璃槽窗（实时呈现几何燃料芯，第 3 槽杂芯悬空退货窗 3.0s）
##
## 三种色盲友好几何燃料芯 + 纯白万能芯（颜色 + 形状 + 音高三重区分）：
## - 0 = 炽橙三角（ORANGE_TRI，▲，C5）
## - 1 = 湖青六角（CYAN_HEX，⬢，E5）
## - 2 = 鎏金八角星（GOLD_STAR，✦，A5）
## - 3 = 纯白万能芯（WILD_WHITE，✧，C6 · P2 偶发掉落 / LT 爆槽直灌）
##
## 组合结算（复用标准 D-60 真时停 1.0s，绝无独门长按 LB 规则）：
## - 杂芯（满 3 槽且未退货）→ 2 HP + 黑烟 + 热渣球
## - 1-2-3 升阶链（▲+⬢+✦，任意顺序）→ 12 HP
## - 三同相（3 枚相同）→ 14 HP 炉爆 + 左右锯齿白瓷安全防爆壁合夹 1.8s（6~10 HP 夹伤，合计 20~24 HP！）+ 1.8s 软甲连斩 3 HP/刀

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal phase_changed(new_phase: int)
signal slots_changed(slots_copy: Array, reject_active: bool, reject_time_left: float)
signal core_eject_requested(core_kind: int, origin: Vector3, launch_vel: Vector3)
signal cannon_orb_requested(origin: Vector3, vel: Vector3)
signal slag_wave_requested(origin: Vector3, dir_x: float)
signal dual_slag_wave_requested(origin: Vector3)
signal triple_same_triggered(core_kind: int, clamp_damage: int, defer_for_phase: bool)
signal swallow_intercept_triple_triggered(core_kind: int)
signal clamp_window_started(duration: float)
signal rising_chain_triggered()
signal mismatch_resolved(origin: Vector3)
signal slot_3_rejected(core_kind: int, origin: Vector3)
signal pressure_ruptured(origin: Vector3, complementary_kinds: Array)
signal boss_feedback(message: String, accent_color: Color)
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)
signal defeated_signal

const CORE_ORANGE_TRI: int = 0
const CORE_CYAN_HEX: int = 1
const CORE_GOLD_STAR: int = 2
const CORE_WILD_WHITE: int = 3

const MAX_HP: int = 110
const PHASE_2_THRESHOLD: int = 55
const RAIL_MIN_X: float = -6.8
const RAIL_MAX_X: float = 9.2
const HIT_CENTER_OFFSET_Y: float = 1.65
const HIT_HALF_EXTENTS := Vector2(2.25, 1.72)

const SLOT_REJECT_WINDOW: float = 3.0
const CLAMP_SOFT_ARMOR_DURATION: float = 1.8
const SHAKE_COOLDOWN: float = 0.45

const WHIP_DAMAGE: int = 2
const WHIP_SOFT_ARMOR_DAMAGE: int = 3
const DEFLECT_CORE_DAMAGE: int = 3
const SWALLOW_ORB_DAMAGE: int = 4
const MISMATCH_DAMAGE: int = 2
const RISING_CHAIN_DAMAGE: int = 12
const TRIPLE_BLAST_DAMAGE: int = 14
const TRIPLE_INTERCEPT_BONUS_DMG: int = 2
const CLAMP_DAMAGE_P1: int = 6
const CLAMP_DAMAGE_P2: int = 10
const PRESSURE_RUPTURE_DAMAGE: int = 6
const LT_SOLO_WILD_DAMAGE: int = 6

const ROLL_SPEED_P1: float = 3.4
const ROLL_SPEED_P2: float = 4.6
const IDLE_DUR_P1: float = 1.05
const IDLE_DUR_P2: float = 0.78
const EJECT_WINDUP_P1: float = 0.55
const EJECT_WINDUP_P2: float = 0.42
const CANNON_WINDUP_P1: float = 0.62
const CANNON_WINDUP_P2: float = 0.48
const PRESSURE_LASER_P1: float = 0.80
const PRESSURE_LASER_P2: float = 0.66
const PRESSURE_SPEED_P1: float = 16.2
const PRESSURE_SPEED_P2: float = 19.8
const PRESSURE_STUN_DURATION: float = 1.65

const MOVE_CYCLE_P1: Array[StringName] = [
	&"EJECT_CORES",
	&"CANNON_VOLLEY",
	&"PRESSURE_CHARGE",
	&"EJECT_CORES",
	&"CANNON_VOLLEY",
]
const MOVE_CYCLE_P2: Array[StringName] = [
	&"EJECT_CORES",
	&"CANNON_VOLLEY",
	&"PRESSURE_CHARGE",
	&"EJECT_CORES",
	&"CANNON_VOLLEY",
	&"PRESSURE_CHARGE",
]

@export var arena_gravity: float = 17.0

var audio_chime: AudioChime = null

# 鸭子类型兼容字段（供 eevo_player.gd 读取，严禁更名）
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

enum BossState {
	DORMANT,
	IDLE_ROLL,
	EJECT_WINDUP,
	EJECT_FIRE,
	CANNON_WINDUP,
	PRESSURE_LASER,
	PRESSURE_RUSH,
	CLAMPED,
	STUNNED,
	PHASE_TRANSITION,
	DEFEATED,
}

# 分选炉核心状态（供总控与冒烟测试查询）
var state: BossState = BossState.DORMANT
var slots: Array[int] = []
var slot_reject_active: bool = false
var slot_reject_timer: float = 0.0
var clamp_vulnerable_timer: float = 0.0
var pressure_charges_blocked_by_reject: int = 0

# 统计指标
var cores_ejected_count: int = 0
var cores_shaken_count: int = 0
var slots_rejected_count: int = 0
var rising_chains_count: int = 0
var triple_sames_count: int = 0
var swallow_intercepts_count: int = 0
var mismatches_count: int = 0
var pressure_ruptures_count: int = 0
var lt_wild_injects_count: int = 0
var deflect_hits_taken: int = 0
var last_combo_kind: StringName = &""
var last_combo_damage: int = 0
var last_fed_core_kind: int = -1

var _player_ref: Node3D = null
var _home_pos := Vector3(4.2, 0.0, 0.0)
var _facing: float = -1.0
var _roll_dir: float = -1.0
var _state_timer: float = 0.0
var _next_move_idx: int = 0
var _shake_cd: float = 0.0
var _hurt_cd: float = 0.0
var _hurt_flash_timer: float = 0.0
var _eject_shots_left: int = 0
var _eject_shot_cd: float = 0.0
var _dual_barrel_toggle: int = 0
var _cannon_use_slag_wave: bool = false
var _cannon_shots_left: int = 0
var _cannon_shot_cd: float = 0.0
var _next_wild_cd: int = 2
var _anim_time: float = 0.0
var _drum_spin_angle: float = 0.0
var _drum_spin_speed: float = 0.65
var _pending_clamp_after_phase: bool = false
var _pending_clamp_dmg: int = 0
var _marble_timer: float = 3.2

# 几何视觉部件
var _visual_root: Node3D
var _body_pivot: Node3D
var _drum_pivot: Node3D
var _brass_mat: StandardMaterial3D
var _porcelain_mat: StandardMaterial3D
var _dark_iron_mat: StandardMaterial3D
var _firebox_mat: StandardMaterial3D
var _funnel_glow_mat: StandardMaterial3D
var _cannon_pivot: Node3D
var _cannon_glow_mat: StandardMaterial3D
var _pressure_gauge_needle: Node3D
var _laser_beam: MeshInstance3D
var _laser_mat: StandardMaterial3D
var _slot_window_mats: Array[StandardMaterial3D] = []
var _slot_core_holders: Array[Node3D] = []
var _slot_hint_label: Label3D
var _slot_hint_ring: MeshInstance3D
var _slot_hint_mat: StandardMaterial3D
var _slot_reject_bar: MeshInstance3D
var _slot_reject_label: Label3D
var _armor_halo: MeshInstance3D
var _status_label: Label3D
var _sys_font: SystemFont


static func get_core_color(kind: int) -> Color:
	match kind:
		CORE_ORANGE_TRI:
			return Color(1.0, 0.36, 0.10)
		CORE_CYAN_HEX:
			return Color(0.14, 0.92, 0.96)
		CORE_GOLD_STAR:
			return Color(1.0, 0.80, 0.16)
		_:
			return Color(0.96, 0.98, 1.0)


static func get_core_name(kind: int) -> String:
	match kind:
		CORE_ORANGE_TRI:
			return "炽橙三角"
		CORE_CYAN_HEX:
			return "湖青六角"
		CORE_GOLD_STAR:
			return "鎏金八角星"
		_:
			return "纯白万能芯"


static func get_core_symbol(kind: int) -> String:
	match kind:
		CORE_ORANGE_TRI:
			return "▲"
		CORE_CYAN_HEX:
			return "⬢"
		CORE_GOLD_STAR:
			return "✦"
		_:
			return "✧"


static func get_core_chime_step(kind: int) -> int:
	match kind:
		CORE_ORANGE_TRI:
			return 0 # C5
		CORE_CYAN_HEX:
			return 2 # E5
		CORE_GOLD_STAR:
			return 4 # A5
		_:
			return 5 # C6


## 判定 3 枚燃料芯的最高档组合（纯函数，色盲无关，万能芯自动取最优档）
static func evaluate_slots(slot_arr: Array) -> StringName:
	if slot_arr.size() < 3:
		return &""
	var counts: Array[int] = [0, 0, 0]
	var wild_count: int = 0
	for item in slot_arr:
		var k: int = int(item)
		if k == CORE_WILD_WHITE:
			wild_count += 1
		elif k >= 0 and k <= 2:
			counts[k] += 1
	var max_same: int = maxi(counts[0], maxi(counts[1], counts[2]))
	if max_same + wild_count >= 3:
		return &"triple_same"
	var distinct_base: int = 0
	for c in counts:
		if c > 0:
			distinct_base += 1
	if distinct_base + wild_count >= 3:
		return &"rising_chain"
	return &"mismatch"


## 生成色盲友好纯几何核心 3D 网格（三角形棱柱 / 六边形棱柱 / 八角星 / 纯白八面菱晶）
static func build_core_geometry(kind: int, scale_val: float = 1.0) -> Node3D:
	var root := Node3D.new()
	var col: Color = get_core_color(kind)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.22
	mat.metallic = 0.25 if kind != CORE_WILD_WHITE else 0.10
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.1 if kind == CORE_WILD_WHITE else 1.45

	match kind:
		CORE_ORANGE_TRI:
			var tri := MeshInstance3D.new()
			var prism := CylinderMesh.new()
			prism.top_radius = 0.42 * scale_val
			prism.bottom_radius = 0.42 * scale_val
			prism.height = 0.28 * scale_val
			prism.radial_segments = 3
			tri.mesh = prism
			tri.rotation = Vector3(PI * 0.5, 0.0, 0.0)
			tri.set_surface_override_material(0, mat)
			root.add_child(tri)
		CORE_CYAN_HEX:
			var hex := MeshInstance3D.new()
			var prism := CylinderMesh.new()
			prism.top_radius = 0.39 * scale_val
			prism.bottom_radius = 0.39 * scale_val
			prism.height = 0.28 * scale_val
			prism.radial_segments = 6
			hex.mesh = prism
			hex.rotation = Vector3(PI * 0.5, 0.0, 0.0)
			hex.set_surface_override_material(0, mat)
			root.add_child(hex)
		CORE_GOLD_STAR:
			# 两个错位 45° 的方棱柱拼成清晰醒目的 8 角星轮廓
			for i in range(2):
				var sq := MeshInstance3D.new()
				var box := BoxMesh.new()
				box.size = Vector3(0.58 * scale_val, 0.58 * scale_val, 0.26 * scale_val)
				sq.mesh = box
				sq.rotation = Vector3(0.0, 0.0, float(i) * PI * 0.25)
				sq.set_surface_override_material(0, mat)
				root.add_child(sq)
		_:
			# 纯白万能芯：立体八面菱晶 + 发光圆环
			var core := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.46 * scale_val, 0.46 * scale_val, 0.46 * scale_val)
			core.mesh = box
			core.rotation = Vector3(PI * 0.25, PI * 0.25, 0.0)
			core.set_surface_override_material(0, mat)
			root.add_child(core)

			var halo := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 0.36 * scale_val
			torus.outer_radius = 0.44 * scale_val
			torus.rings = 20
			torus.ring_segments = 8
			halo.mesh = torus
			halo.rotation = Vector3(PI * 0.5, 0.0, 0.0)
			halo.set_surface_override_material(0, mat)
			root.add_child(halo)

	return root


func _ready() -> void:
	add_to_group(&"enemies")
	add_to_group(&"bosses")
	add_to_group(&"swallow_targets")
	axis_lock_linear_z = true
	floor_max_angle = deg_to_rad(45.0)
	_home_pos = Vector3(global_position.x, 0.0, 0.0)
	global_position.z = 0.0
	_init_font()
	_build_collider()
	_build_visuals()
	_refresh_slot_visuals()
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


func _build_collider() -> void:
	var col := CollisionShape3D.new()
	col.name = "BodyCollider"
	var box := BoxShape3D.new()
	box.size = Vector3(4.35, 3.25, 2.2)
	col.shape = box
	col.position = Vector3(0.0, 1.62, 0.0)
	add_child(col)
	collision_mask = 1


## 搭建卧式黄铜离心鼓炉 + 顶部白瓷炮 + 左侧进料漏斗 + 正面 3 口发光玻璃槽窗
func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	_visual_root.add_child(_body_pivot)

	_brass_mat = StandardMaterial3D.new()
	_brass_mat.albedo_color = Color(0.84, 0.62, 0.24)
	_brass_mat.metallic = 0.78
	_brass_mat.roughness = 0.30

	_porcelain_mat = StandardMaterial3D.new()
	_porcelain_mat.albedo_color = Color(0.93, 0.94, 0.96)
	_porcelain_mat.roughness = 0.28
	_porcelain_mat.metallic = 0.10

	_dark_iron_mat = StandardMaterial3D.new()
	_dark_iron_mat.albedo_color = Color(0.16, 0.15, 0.17)
	_dark_iron_mat.metallic = 0.72
	_dark_iron_mat.roughness = 0.44

	_firebox_mat = StandardMaterial3D.new()
	_firebox_mat.albedo_color = Color(1.0, 0.44, 0.12)
	_firebox_mat.emission_enabled = true
	_firebox_mat.emission = Color(1.0, 0.38, 0.08)
	_firebox_mat.emission_energy_multiplier = 1.65

	_funnel_glow_mat = StandardMaterial3D.new()
	_funnel_glow_mat.albedo_color = Color(1.0, 0.76, 0.28)
	_funnel_glow_mat.emission_enabled = true
	_funnel_glow_mat.emission = Color(1.0, 0.66, 0.18)
	_funnel_glow_mat.emission_energy_multiplier = 1.15

	# 滑轨雪橇底座
	for side_z in [-0.72, 0.72]:
		var sled := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(4.5, 0.30, 0.38)
		sled.mesh = sm
		sled.position = Vector3(0.0, 0.16, side_z)
		sled.set_surface_override_material(0, _dark_iron_mat)
		_body_pivot.add_child(sled)

	var chassis := MeshInstance3D.new()
	var chm := BoxMesh.new()
	chm.size = Vector3(3.9, 0.44, 1.85)
	chassis.mesh = chm
	chassis.position = Vector3(0.0, 0.50, 0.0)
	chassis.set_surface_override_material(0, _dark_iron_mat)
	_body_pivot.add_child(chassis)

	# 底部炉火暖光带（胜利后转为柔和翡翠暖灯）
	var firebox := MeshInstance3D.new()
	var fbm := BoxMesh.new()
	fbm.size = Vector3(3.2, 0.22, 1.92)
	firebox.mesh = fbm
	firebox.position = Vector3(0.0, 0.72, 0.0)
	firebox.set_surface_override_material(0, _firebox_mat)
	_body_pivot.add_child(firebox)

	# 卧式黄铜离心鼓炉主体（绕 X 轴旋转）
	_drum_pivot = Node3D.new()
	_drum_pivot.name = "CentrifugalDrum"
	_drum_pivot.position = Vector3(0.0, 1.78, 0.0)
	_body_pivot.add_child(_drum_pivot)

	var drum := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 1.12
	dm.bottom_radius = 1.12
	dm.height = 3.55
	dm.radial_segments = 24
	drum.mesh = dm
	drum.rotation = Vector3(0.0, 0.0, PI * 0.5)
	drum.set_surface_override_material(0, _brass_mat)
	_drum_pivot.add_child(drum)

	for rib_x in [-1.52, -0.52, 0.52, 1.52]:
		var rib := MeshInstance3D.new()
		var rm := TorusMesh.new()
		rm.inner_radius = 1.06
		rm.outer_radius = 1.22
		rm.rings = 24
		rm.ring_segments = 10
		rib.mesh = rm
		rib.rotation = Vector3(0.0, PI * 0.5, 0.0)
		rib.position = Vector3(rib_x, 0.0, 0.0)
		rib.set_surface_override_material(0, _dark_iron_mat)
		_drum_pivot.add_child(rib)

	# 鼓身工业铆钉凸块（增强旋转可读性与铸铁质感）
	for ring_x in [-1.02, 0.0, 1.02]:
		for k in range(6):
			var ang: float = float(k) * TAU / 6.0
			var bolt := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.14, 0.14, 0.14)
			bolt.mesh = bm
			bolt.position = Vector3(ring_x, cos(ang) * 1.13, sin(ang) * 1.13)
			bolt.set_surface_override_material(0, _dark_iron_mat)
			_drum_pivot.add_child(bolt)

	# 顶部双排汽铜烟囱（强化熔炉剪影）
	for cx in [-1.25, 1.48]:
		var chim := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.18
		cm.bottom_radius = 0.24
		cm.height = 0.92
		chim.mesh = cm
		chim.position = Vector3(cx, 3.04, -0.45)
		chim.set_surface_override_material(0, _dark_iron_mat)
		_body_pivot.add_child(chim)
		var collar := MeshInstance3D.new()
		var clm := TorusMesh.new()
		clm.inner_radius = 0.16
		clm.outer_radius = 0.26
		collar.mesh = clm
		collar.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		collar.position = Vector3(cx, 3.44, -0.45)
		collar.set_surface_override_material(0, _brass_mat)
		_body_pivot.add_child(collar)

	# 炉顶黄铜压力表（表针随装槽数量与 P2 阶段偏转，身体即 UI）
	var gauge_back := MeshInstance3D.new()
	var gbm := CylinderMesh.new()
	gbm.top_radius = 0.36
	gbm.bottom_radius = 0.36
	gbm.height = 0.14
	gauge_back.mesh = gbm
	gauge_back.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	gauge_back.position = Vector3(-0.96, 2.74, 1.18)
	gauge_back.set_surface_override_material(0, _brass_mat)
	_body_pivot.add_child(gauge_back)

	var gauge_face := MeshInstance3D.new()
	var gfm := CylinderMesh.new()
	gfm.top_radius = 0.29
	gfm.bottom_radius = 0.29
	gfm.height = 0.16
	gauge_face.mesh = gfm
	gauge_face.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	gauge_face.position = Vector3(-0.96, 2.74, 1.19)
	gauge_face.set_surface_override_material(0, _porcelain_mat)
	_body_pivot.add_child(gauge_face)

	_pressure_gauge_needle = Node3D.new()
	_pressure_gauge_needle.position = Vector3(-0.96, 2.74, 1.29)
	_body_pivot.add_child(_pressure_gauge_needle)
	var needle := MeshInstance3D.new()
	var nm := BoxMesh.new()
	nm.size = Vector3(0.05, 0.24, 0.04)
	needle.mesh = nm
	needle.position = Vector3(0.0, 0.10, 0.0)
	var nmat := StandardMaterial3D.new()
	nmat.albedo_color = Color(0.95, 0.22, 0.12)
	nmat.emission_enabled = true
	nmat.emission = Color(1.0, 0.28, 0.14)
	nmat.emission_energy_multiplier = 1.4
	needle.set_surface_override_material(0, nmat)
	_pressure_gauge_needle.add_child(needle)

	# 左侧白瓷/黄铜进料漏斗（引导玩家吞芯或抽芯投炉）
	var funnel_neck := MeshInstance3D.new()
	var fnm := CylinderMesh.new()
	fnm.top_radius = 0.55
	fnm.bottom_radius = 0.96
	fnm.height = 0.92
	fnm.radial_segments = 20
	funnel_neck.mesh = fnm
	funnel_neck.rotation = Vector3(0.0, 0.0, -PI * 0.5)
	funnel_neck.position = Vector3(-2.12, 1.78, 0.0)
	funnel_neck.set_surface_override_material(0, _porcelain_mat)
	_body_pivot.add_child(funnel_neck)

	var funnel_rim := MeshInstance3D.new()
	var frm := TorusMesh.new()
	frm.inner_radius = 0.80
	frm.outer_radius = 0.98
	frm.rings = 20
	frm.ring_segments = 8
	funnel_rim.mesh = frm
	funnel_rim.rotation = Vector3(0.0, PI * 0.5, 0.0)
	funnel_rim.position = Vector3(-2.55, 1.78, 0.0)
	funnel_rim.set_surface_override_material(0, _funnel_glow_mat)
	_body_pivot.add_child(funnel_rim)

	# 右侧辅助进料漏斗环（玩家绕到右侧也可直觉投炉）
	var end_cap := MeshInstance3D.new()
	var ecm := CylinderMesh.new()
	ecm.top_radius = 0.58
	ecm.bottom_radius = 0.98
	ecm.height = 0.78
	ecm.radial_segments = 18
	end_cap.mesh = ecm
	end_cap.rotation = Vector3(0.0, 0.0, PI * 0.5)
	end_cap.position = Vector3(2.08, 1.78, 0.0)
	end_cap.set_surface_override_material(0, _porcelain_mat)
	_body_pivot.add_child(end_cap)

	var valve_wheel := MeshInstance3D.new()
	var vwm := TorusMesh.new()
	vwm.inner_radius = 0.68
	vwm.outer_radius = 0.86
	valve_wheel.mesh = vwm
	valve_wheel.rotation = Vector3(0.0, PI * 0.5, 0.0)
	valve_wheel.position = Vector3(2.44, 1.78, 0.0)
	valve_wheel.set_surface_override_material(0, _funnel_glow_mat)
	_body_pivot.add_child(valve_wheel)

	# 顶部白瓷炮塔（可发射热弹与地渣浪）
	_cannon_pivot = Node3D.new()
	_cannon_pivot.name = "TopCannon"
	_cannon_pivot.position = Vector3(0.15, 2.98, 0.0)
	_body_pivot.add_child(_cannon_pivot)

	var turret_base := MeshInstance3D.new()
	var tbm := CylinderMesh.new()
	tbm.top_radius = 0.68
	tbm.bottom_radius = 0.86
	tbm.height = 0.48
	turret_base.mesh = tbm
	turret_base.set_surface_override_material(0, _porcelain_mat)
	_cannon_pivot.add_child(turret_base)

	var barrel := MeshInstance3D.new()
	var brm := CylinderMesh.new()
	brm.top_radius = 0.24
	brm.bottom_radius = 0.32
	brm.height = 1.45
	barrel.mesh = brm
	barrel.rotation = Vector3(0.0, 0.0, PI * 0.5)
	barrel.position = Vector3(-0.72, 0.16, 0.0)
	barrel.set_surface_override_material(0, _porcelain_mat)
	_cannon_pivot.add_child(barrel)

	_cannon_glow_mat = StandardMaterial3D.new()
	_cannon_glow_mat.albedo_color = Color(0.84, 0.62, 0.24)
	_cannon_glow_mat.metallic = 0.78
	_cannon_glow_mat.roughness = 0.28
	_cannon_glow_mat.emission_enabled = false
	_cannon_glow_mat.emission = Color(1.0, 0.56, 0.14)

	var muzzle := MeshInstance3D.new()
	var mzm := TorusMesh.new()
	mzm.inner_radius = 0.22
	mzm.outer_radius = 0.30
	muzzle.mesh = mzm
	muzzle.rotation = Vector3(0.0, PI * 0.5, 0.0)
	muzzle.position = Vector3(-1.42, 0.16, 0.0)
	muzzle.set_surface_override_material(0, _cannon_glow_mat)
	_cannon_pivot.add_child(muzzle)

	# 正面 3 口纵向发光玻璃槽窗（始终面向观众 Z+，清晰显示当前已装填的几何燃料芯）
	var window_frame := MeshInstance3D.new()
	var wfm := BoxMesh.new()
	wfm.size = Vector3(3.15, 1.18, 0.24)
	window_frame.mesh = wfm
	window_frame.position = Vector3(0.0, 1.78, 1.12)
	window_frame.set_surface_override_material(0, _dark_iron_mat)
	_body_pivot.add_child(window_frame)

	for bar_y in [1.19, 2.37]:
		var trim := MeshInstance3D.new()
		var trm := BoxMesh.new()
		trm.size = Vector3(3.26, 0.10, 0.28)
		trim.mesh = trm
		trim.position = Vector3(0.0, bar_y, 1.15)
		trim.set_surface_override_material(0, _brass_mat)
		_body_pivot.add_child(trim)

	# 槽下短导流铜管（视觉表达三槽汇聚进底部燃烧膛）
	for sx_pipe in [-0.96, 0.0, 0.96]:
		var pipe := MeshInstance3D.new()
		var pipem := CylinderMesh.new()
		pipem.top_radius = 0.10
		pipem.bottom_radius = 0.10
		pipem.height = 0.50
		pipe.mesh = pipem
		pipe.position = Vector3(sx_pipe, 0.94, 1.05)
		pipe.set_surface_override_material(0, _brass_mat)
		_body_pivot.add_child(pipe)

	_slot_window_mats.clear()
	_slot_core_holders.clear()
	for i in range(3):
		var sx: float = -0.96 + float(i) * 0.96
		var glass_mat := StandardMaterial3D.new()
		glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass_mat.albedo_color = Color(0.18, 0.14, 0.10, 0.86)
		glass_mat.emission_enabled = true
		glass_mat.emission = Color(0.32, 0.22, 0.10)
		glass_mat.emission_energy_multiplier = 0.45
		_slot_window_mats.append(glass_mat)

		var pane := MeshInstance3D.new()
		pane.name = "SlotWindow%d" % i
		var pm := BoxMesh.new()
		pm.size = Vector3(0.76, 0.92, 0.08)
		pane.mesh = pm
		pane.position = Vector3(sx, 1.78, 1.24)
		pane.set_surface_override_material(0, glass_mat)
		_body_pivot.add_child(pane)

		var holder := Node3D.new()
		holder.name = "SlotCoreHolder%d" % i
		holder.position = Vector3(sx, 1.78, 1.38)
		_body_pivot.add_child(holder)
		_slot_core_holders.append(holder)

	# 第 3 槽“就差 1 颗！”共振提示圈 + 极简汉字标签（身体即 UI，仅已装 2 枚时亮起）
	_slot_hint_mat = StandardMaterial3D.new()
	_slot_hint_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_slot_hint_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_slot_hint_mat.albedo_color = Color(1.0, 0.86, 0.26, 0.92)
	_slot_hint_ring = MeshInstance3D.new()
	var srm := TorusMesh.new()
	srm.inner_radius = 0.40
	srm.outer_radius = 0.49
	srm.rings = 24
	srm.ring_segments = 8
	_slot_hint_ring.mesh = srm
	_slot_hint_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_slot_hint_ring.position = Vector3(0.96, 1.78, 1.38)
	_slot_hint_ring.set_surface_override_material(0, _slot_hint_mat)
	_slot_hint_ring.visible = false
	_body_pivot.add_child(_slot_hint_ring)

	_slot_hint_label = Label3D.new()
	_slot_hint_label.position = Vector3(0.96, 2.58, 1.48)
	_slot_hint_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_slot_hint_label.no_depth_test = true
	_slot_hint_label.font = _sys_font
	_slot_hint_label.font_size = 22
	_slot_hint_label.pixel_size = 0.0105
	_slot_hint_label.outline_size = 6
	_slot_hint_label.outline_modulate = Color(0.05, 0.04, 0.03, 0.95)
	_slot_hint_label.modulate = Color(1.0, 0.88, 0.34)
	_slot_hint_label.text = ""
	_slot_hint_label.visible = false
	_body_pivot.add_child(_slot_hint_label)

	# 第 3 槽退货倒计时条（平时隐藏）
	_slot_reject_bar = MeshInstance3D.new()
	var rbm := BoxMesh.new()
	rbm.size = Vector3(0.86, 0.12, 0.10)
	_slot_reject_bar.mesh = rbm
	_slot_reject_bar.position = Vector3(0.96, 2.40, 1.38)
	var rb_mat := StandardMaterial3D.new()
	rb_mat.albedo_color = Color(1.0, 0.36, 0.18)
	rb_mat.emission_enabled = true
	rb_mat.emission = Color(1.0, 0.30, 0.12)
	rb_mat.emission_energy_multiplier = 2.6
	_slot_reject_bar.set_surface_override_material(0, rb_mat)
	_slot_reject_bar.visible = false
	_body_pivot.add_child(_slot_reject_bar)

	_slot_reject_label = Label3D.new()
	_slot_reject_label.position = Vector3(0.96, 2.74, 1.45)
	_slot_reject_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_slot_reject_label.no_depth_test = true
	_slot_reject_label.font = _sys_font
	_slot_reject_label.font_size = 24
	_slot_reject_label.pixel_size = 0.011
	_slot_reject_label.outline_size = 6
	_slot_reject_label.outline_modulate = Color(0.05, 0.05, 0.08, 0.95)
	_slot_reject_label.modulate = Color(1.0, 0.78, 0.28)
	_slot_reject_label.text = "X/J 退芯"
	_slot_reject_label.visible = false
	_body_pivot.add_child(_slot_reject_label)

	# D-83 统一红激光预警束（PRESSURE_CHARGE 冲锋前摇）
	_laser_mat = StandardMaterial3D.new()
	_laser_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_laser_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_mat.albedo_color = Color(1.0, 0.16, 0.10, 0.88)
	_laser_beam = MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(14.0, 0.16, 0.16)
	_laser_beam.mesh = lm
	_laser_beam.position = Vector3(-9.0, 1.50, 0.35)
	_laser_beam.set_surface_override_material(0, _laser_mat)
	_laser_beam.visible = false
	_body_pivot.add_child(_laser_beam)

	# 双壁合夹软甲连斩提示光环（3 HP/刀）
	_armor_halo = MeshInstance3D.new()
	var hm := TorusMesh.new()
	hm.inner_radius = 2.05
	hm.outer_radius = 2.28
	hm.rings = 32
	hm.ring_segments = 10
	_armor_halo.mesh = hm
	_armor_halo.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_armor_halo.position = Vector3(0.0, 1.78, 0.0)
	var halo_mat := StandardMaterial3D.new()
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.albedo_color = Color(0.32, 0.98, 0.94, 0.85)
	halo_mat.emission_enabled = true
	halo_mat.emission = Color(0.28, 0.96, 0.92)
	halo_mat.emission_energy_multiplier = 2.6
	_armor_halo.set_surface_override_material(0, halo_mat)
	_armor_halo.visible = false
	_body_pivot.add_child(_armor_halo)

	# 头顶精简状态字标（仅显示关键预警）
	_status_label = Label3D.new()
	_status_label.position = Vector3(0.0, 4.10, 0.6)
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.no_depth_test = true
	_status_label.font = _sys_font
	_status_label.font_size = 28
	_status_label.pixel_size = 0.011
	_status_label.outline_size = 7
	_status_label.outline_modulate = Color(0.05, 0.04, 0.03, 0.95)
	_status_label.modulate = Color(1.0, 0.90, 0.52)
	_status_label.text = ""
	_body_pivot.add_child(_status_label)


func set_player_ref(player_node: Node3D) -> void:
	_player_ref = player_node


func wake_up() -> void:
	if is_defeated or state != BossState.DORMANT:
		return
	_enter_state(BossState.IDLE_ROLL, IDLE_DUR_P1)
	hp_changed.emit(hp, max_hp, phase)
	slots_changed.emit(slots.duplicate(), slot_reject_active, slot_reject_timer)


func reset_boss(start_pos: Vector3) -> void:
	hp = MAX_HP
	phase = 1
	is_defeated = false
	permanently_defeated = false
	is_grabbed = false
	is_flung = false
	stun_timer = 0.0
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	global_position = Vector3(start_pos.x, 0.0, 0.0)
	velocity = Vector3.ZERO
	_home_pos = global_position
	_facing = -1.0
	_roll_dir = -1.0
	_next_move_idx = 0
	_shake_cd = 0.0
	_hurt_cd = 0.0
	_hurt_flash_timer = 0.0
	_eject_shots_left = 0
	_eject_shot_cd = 0.0
	_dual_barrel_toggle = 0
	_cannon_use_slag_wave = false
	_cannon_shots_left = 0
	_cannon_shot_cd = 0.0
	_next_wild_cd = 2
	_drum_spin_speed = 0.65
	_pending_clamp_after_phase = false
	_pending_clamp_dmg = 0
	_marble_timer = 3.2

	slots.clear()
	slot_reject_active = false
	slot_reject_timer = 0.0
	clamp_vulnerable_timer = 0.0
	pressure_charges_blocked_by_reject = 0

	cores_ejected_count = 0
	cores_shaken_count = 0
	slots_rejected_count = 0
	rising_chains_count = 0
	triple_sames_count = 0
	swallow_intercepts_count = 0
	mismatches_count = 0
	pressure_ruptures_count = 0
	lt_wild_injects_count = 0
	deflect_hits_taken = 0
	last_combo_kind = &""
	last_combo_damage = 0
	last_fed_core_kind = -1

	if _body_pivot != null:
		_body_pivot.rotation = Vector3.ZERO
		_body_pivot.position = Vector3.ZERO
	if _cannon_pivot != null:
		_cannon_pivot.rotation = Vector3.ZERO
	if _laser_beam != null:
		_laser_beam.visible = false
	if _armor_halo != null:
		_armor_halo.visible = false
	if _slot_hint_ring != null:
		_slot_hint_ring.visible = false
	if _slot_hint_label != null:
		_slot_hint_label.visible = false
	if _status_label != null:
		_status_label.text = ""
	if _cannon_glow_mat != null:
		_cannon_glow_mat.emission_enabled = false

	_apply_phase_visuals()
	_refresh_slot_visuals()
	_enter_state(BossState.IDLE_ROLL, IDLE_DUR_P1)
	hp_changed.emit(hp, max_hp, phase)
	slots_changed.emit(slots.duplicate(), slot_reject_active, slot_reject_timer)


func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, HIT_CENTER_OFFSET_Y, 0.0)


func get_hit_half_extents() -> Vector2:
	return HIT_HALF_EXTENTS


func get_attack_weight() -> StringName:
	return attack_weight


func get_heavy_impact_response() -> Dictionary:
	return {
		"preserve_vx": false,
		"bounce_vy": 6.5,
		"grant_overcharge": true,
	}


func get_slots_copy() -> Array[int]:
	return slots.duplicate()


func is_soft_armor_active() -> bool:
	return clamp_vulnerable_timer > 0.0


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_drum_spin_angle += delta * _drum_spin_speed

	if _shake_cd > 0.0:
		_shake_cd = maxf(0.0, _shake_cd - delta)
	if _hurt_cd > 0.0:
		_hurt_cd = maxf(0.0, _hurt_cd - delta)
	if _hurt_flash_timer > 0.0:
		_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	if clamp_vulnerable_timer > 0.0:
		clamp_vulnerable_timer = maxf(0.0, clamp_vulnerable_timer - delta)

	# 第 3 槽退货悬空倒计时（仅非死亡/非过渡期间推进；若时间到未退货则结算杂芯 2 HP！）
	if slot_reject_active and not is_defeated and state != BossState.PHASE_TRANSITION:
		slot_reject_timer = maxf(0.0, slot_reject_timer - delta)
		if slot_reject_timer <= 0.0:
			_resolve_mismatch()
		else:
			slots_changed.emit(slots.duplicate(), true, slot_reject_timer)

	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - delta)

	if not is_on_floor() and arena_gravity > 0.05:
		velocity.y -= arena_gravity * delta
	else:
		velocity.y = 0.0

	_update_state_machine(delta)

	move_and_slide()
	global_position.x = clampf(global_position.x, RAIL_MIN_X, RAIL_MAX_X)
	global_position.z = 0.0
	if global_position.y < 0.0 or arena_gravity <= 0.05:
		global_position.y = 0.0
		velocity.y = 0.0

	_update_visuals(delta)


func _player_side() -> float:
	if _player_ref != null and is_instance_valid(_player_ref):
		var dx: float = _player_ref.global_position.x - global_position.x
		if absf(dx) > 0.35:
			return 1.0 if dx > 0.0 else -1.0
	return -1.0


func _update_state_machine(delta: float) -> void:
	match state:
		BossState.DORMANT:
			velocity.x = 0.0
		BossState.DEFEATED:
			velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
			_drum_spin_speed = move_toward(_drum_spin_speed, 0.0, 1.5 * delta)
			_marble_timer -= delta
			if _marble_timer <= 0.0:
				_marble_timer = 4.6
				_emit_victory_glass_bead()
		BossState.PHASE_TRANSITION:
			velocity.x = move_toward(velocity.x, 0.0, 26.0 * delta)
			_state_timer -= delta
			if _state_timer <= 0.0:
				_drum_spin_speed = 1.65
				if _pending_clamp_after_phase:
					_pending_clamp_after_phase = false
					apply_clamp_crush(_pending_clamp_dmg, CLAMP_SOFT_ARMOR_DURATION)
				else:
					_enter_state(BossState.IDLE_ROLL, IDLE_DUR_P2)
		BossState.CLAMPED:
			velocity.x = 0.0
			_drum_spin_speed = move_toward(_drum_spin_speed, 0.0, 5.0 * delta)
			is_telegraphing = false
			is_parryable = false
			attack_weight = &"light"
			if clamp_vulnerable_timer <= 0.0:
				stun_timer = 0.0
				_enter_state(BossState.IDLE_ROLL, IDLE_DUR_P2 if phase == 2 else IDLE_DUR_P1)
		BossState.STUNNED:
			velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
			_drum_spin_speed = move_toward(_drum_spin_speed, 0.2, 4.0 * delta)
			is_telegraphing = false
			is_parryable = false
			attack_weight = &"light"
			if stun_timer <= 0.0:
				_enter_state(BossState.IDLE_ROLL, IDLE_DUR_P2 if phase == 2 else IDLE_DUR_P1)
		BossState.IDLE_ROLL:
			var roll_spd: float = ROLL_SPEED_P2 if phase == 2 else ROLL_SPEED_P1
			if global_position.x <= RAIL_MIN_X + 0.6:
				_roll_dir = 1.0
			elif global_position.x >= RAIL_MAX_X - 0.6:
				_roll_dir = -1.0
			velocity.x = _roll_dir * roll_spd
			_drum_spin_speed = 0.85 if phase == 1 else 1.45
			_state_timer -= delta
			if _state_timer <= 0.0:
				_trigger_next_move()
		BossState.EJECT_WINDUP:
			velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
			_drum_spin_speed = 3.8 if phase == 2 else 2.8
			_state_timer -= delta
			if _state_timer <= 0.0:
				_eject_shots_left = 4 if phase == 2 else 3
				_eject_shot_cd = 0.0
				_enter_state(BossState.EJECT_FIRE, 1.8)
		BossState.EJECT_FIRE:
			velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
			_eject_shot_cd -= delta
			if _eject_shots_left > 0 and _eject_shot_cd <= 0.0:
				_fire_next_temptation_core()
				_eject_shots_left -= 1
				_eject_shot_cd = 0.24 if phase == 2 else 0.30
			if _eject_shots_left <= 0:
				_state_timer -= delta
				if _state_timer <= 0.0:
					_enter_state(BossState.IDLE_ROLL, IDLE_DUR_P2 if phase == 2 else IDLE_DUR_P1)
		BossState.CANNON_WINDUP:
			velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
			# 顶部炮口不是近战攻击：严禁置 is_telegraphing=true，避免 LB 隔空误触发近战弹反！
			is_telegraphing = false
			if _cannon_shots_left > 0:
				_cannon_shot_cd -= delta
				if _cannon_shot_cd <= 0.0:
					_fire_thermal_orb_shot()
					_cannon_shots_left -= 1
					_cannon_shot_cd = 0.28
				if _cannon_shots_left <= 0:
					_enter_state(BossState.IDLE_ROLL, IDLE_DUR_P2 if phase == 2 else IDLE_DUR_P1)
			else:
				_state_timer -= delta
				if _state_timer <= 0.0:
					_fire_top_cannon()
					if _cannon_shots_left <= 0:
						_enter_state(BossState.IDLE_ROLL, IDLE_DUR_P2 if phase == 2 else IDLE_DUR_P1)
		BossState.PRESSURE_LASER:
			velocity.x = move_toward(velocity.x, 0.0, 28.0 * delta)
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"heavy"
			_state_timer -= delta
			if _state_timer <= 0.0:
				var spd: float = PRESSURE_SPEED_P2 if phase == 2 else PRESSURE_SPEED_P1
				velocity.x = _facing * spd
				_enter_state(BossState.PRESSURE_RUSH, 0.62)
		BossState.PRESSURE_RUSH:
			is_telegraphing = false
			is_parryable = true
			attack_weight = &"heavy"
			var spd_rush: float = PRESSURE_SPEED_P2 if phase == 2 else PRESSURE_SPEED_P1
			velocity.x = _facing * spd_rush
			_drum_spin_speed = 5.5
			_state_timer -= delta
			var hit_edge: bool = (velocity.x < 0.0 and global_position.x <= RAIL_MIN_X + 0.25) or (velocity.x > 0.0 and global_position.x >= RAIL_MAX_X - 0.25)
			if _state_timer <= 0.0 or hit_edge:
				is_parryable = false
				attack_weight = &"light"
				velocity.x = 0.0
				_enter_state(BossState.IDLE_ROLL, IDLE_DUR_P2 if phase == 2 else IDLE_DUR_P1)


func _enter_state(new_state: BossState, dur: float) -> void:
	state = new_state
	_state_timer = dur
	if new_state == BossState.PRESSURE_LASER or new_state == BossState.PRESSURE_RUSH:
		is_parryable = true
		attack_weight = &"heavy"
		is_telegraphing = (new_state == BossState.PRESSURE_LASER)
	else:
		is_parryable = false
		attack_weight = &"light"
		is_telegraphing = false
	if new_state == BossState.PRESSURE_LASER:
		_update_facing_to_player()
		boss_feedback.emit("红激光重冲！B+LB 震裂泄压阀喷出 3 颗互补新芯！", Color(1.0, 0.42, 0.26))
		if audio_chime != null:
			audio_chime.play_beetle_bell_ring()
	elif new_state == BossState.EJECT_WINDUP:
		if audio_chime != null:
			audio_chime.play_beetle_steam_chug()
	elif new_state == BossState.CANNON_WINDUP:
		_cannon_shots_left = 0
		_cannon_shot_cd = 0.0
		_update_facing_to_player()


func _update_facing_to_player() -> void:
	if _player_ref != null and is_instance_valid(_player_ref):
		var dx: float = _player_ref.global_position.x - global_position.x
		if absf(dx) > 0.2:
			_facing = 1.0 if dx > 0.0 else -1.0
	else:
		_facing = -1.0


func _trigger_next_move() -> void:
	var cycle: Array[StringName] = MOVE_CYCLE_P2 if phase == 2 else MOVE_CYCLE_P1
	var move_id: StringName = cycle[_next_move_idx % cycle.size()]
	_next_move_idx += 1

	# 铁律：第 3 槽 3.0s 退货窗期间严禁发动 PRESSURE_CHARGE！
	if move_id == &"PRESSURE_CHARGE" and slot_reject_active:
		pressure_charges_blocked_by_reject += 1
		move_id = &"CANNON_VOLLEY"

	match move_id:
		&"EJECT_CORES":
			_enter_state(BossState.EJECT_WINDUP, EJECT_WINDUP_P2 if phase == 2 else EJECT_WINDUP_P1)
		&"CANNON_VOLLEY":
			_enter_state(BossState.CANNON_WINDUP, CANNON_WINDUP_P2 if phase == 2 else CANNON_WINDUP_P1)
		&"PRESSURE_CHARGE":
			_enter_state(BossState.PRESSURE_LASER, PRESSURE_LASER_P2 if phase == 2 else PRESSURE_LASER_P1)
		_:
			_enter_state(BossState.IDLE_ROLL, IDLE_DUR_P2 if phase == 2 else IDLE_DUR_P1)


## 主动排芯（偏爱“2 同 + 1 异”诱饵，P2 双筒交替偶发纯白万能芯）
func _pick_temptation_core_kind(shot_idx: int) -> int:
	if phase == 2 and shot_idx == 0:
		_next_wild_cd -= 1
		if _next_wild_cd <= 0:
			_next_wild_cd = 2
			return CORE_WILD_WHITE
	if slots.size() >= 1 and slots[0] >= 0 and slots[0] <= 2:
		var base: int = slots[0]
		if shot_idx == 1:
			return base
		elif shot_idx == 2:
			return (base + 1) % 3
		return (base + 2) % 3
	# 无槽时按 2 同 + 1 异排芯
	var lead: int = (_next_move_idx + phase) % 3
	if shot_idx == 0 or shot_idx == 1:
		return lead
	if shot_idx == 2:
		return (lead + 1) % 3
	return (lead + 2) % 3


func _fire_next_temptation_core() -> void:
	var shot_idx: int = (4 - _eject_shots_left) if phase == 2 else (3 - _eject_shots_left)
	var kind: int = _pick_temptation_core_kind(shot_idx)
	var barrel_x: float = -2.25 if (phase == 1 or (_dual_barrel_toggle % 2 == 0)) else 1.85
	_dual_barrel_toggle += 1
	var origin: Vector3 = global_position + Vector3(barrel_x, 2.25, 0.0)
	var dir_x: float = -1.0 if barrel_x < 0.0 else -0.65
	if _player_ref != null and is_instance_valid(_player_ref):
		dir_x = signf(_player_ref.global_position.x - origin.x)
		if absf(dir_x) < 0.1:
			dir_x = -1.0
	var spread_spd: float = randf_range(5.2, 10.6) if phase == 1 else randf_range(6.4, 12.2)
	var arc_y: float = randf_range(7.2, 10.4) if (phase == 1 or (shot_idx % 2 == 0)) else randf_range(10.8, 13.0)
	var launch := Vector3(dir_x * spread_spd, arc_y, 0.0)
	cores_ejected_count += 1
	core_eject_requested.emit(kind, origin, launch)
	if audio_chime != null:
		audio_chime.play_bumper_pentatonic(get_core_chime_step(kind))


func _fire_top_cannon() -> void:
	_cannon_use_slag_wave = not _cannon_use_slag_wave
	if _cannon_use_slag_wave:
		if phase == 2:
			dual_slag_wave_requested.emit(Vector3(global_position.x, 0.35, 0.0))
			boss_feedback.emit("双向地渣浪！不可弹反，按 A 跳躲！", Color(1.0, 0.56, 0.20))
		else:
			slag_wave_requested.emit(Vector3(global_position.x + _facing * 2.2, 0.35, 0.0), _facing)
			boss_feedback.emit("地渣浪！不可弹反，按 A 跳躲！", Color(1.0, 0.56, 0.20))
		if audio_chime != null:
			audio_chime.play_beetle_steam_chug()
	else:
		_fire_thermal_orb_shot()
		if phase == 2:
			_cannon_shots_left = 1
			_cannon_shot_cd = 0.28


func _fire_thermal_orb_shot() -> void:
	var origin: Vector3 = global_position + Vector3(-1.35 if _facing < 0.0 else 1.35, 3.15, 0.0)
	var target := Vector3(global_position.x + _facing * 8.0, 1.05, 0.0)
	if _player_ref != null and is_instance_valid(_player_ref):
		target = _player_ref.global_position + Vector3(0.0, 0.1, 0.0)
	var dir: Vector3 = (target - origin)
	dir.z = 0.0
	if dir.length_squared() < 0.04:
		dir = Vector3(_facing, -0.15, 0.0)
	var spd: float = 9.2 if phase == 2 else 7.6
	cannon_orb_requested.emit(origin, dir.normalized() * spd)
	if audio_chime != null:
		audio_chime.play_cannon_fire()


## 零 RNG 等发牌：平砍炉身主动震出 1 枚新鲜几何芯（朝向玩家一侧，优先补齐当前槽位需要！）
func shake_loose_core(preferred_kind: int = -1) -> int:
	if is_defeated:
		return -1
	var kind: int = preferred_kind
	if kind < 0:
		if slots.size() == 2 and slots[0] == slots[1] and slots[0] <= 2:
			kind = slots[0] if (cores_shaken_count % 2 == 0) else (slots[0] + 1) % 3
		elif slots.size() == 1 and slots[0] <= 2:
			kind = slots[0] if (cores_shaken_count % 2 == 0) else (slots[0] + 1) % 3
		else:
			kind = cores_shaken_count % 3
	cores_shaken_count += 1
	var side: float = _player_side()
	var origin: Vector3 = global_position + Vector3(2.35 * side, 2.25, 0.0)
	var launch := Vector3(side * randf_range(4.6, 8.4), randf_range(7.4, 9.6), 0.0)
	core_eject_requested.emit(kind, origin, launch)
	if audio_chime != null:
		audio_chime.play_bumper_pentatonic(get_core_chime_step(kind))
	return kind


## 投喂燃料芯进正面 3 口玻璃槽窗（若第 3 槽正在退货悬停，新芯直接替换第 3 槽！）
func feed_core(kind: int, bonus_impact_dmg: int = 0, is_swallow_intercept: bool = false) -> StringName:
	if is_defeated or kind < 0 or kind > CORE_WILD_WHITE:
		return &""
	last_fed_core_kind = kind
	if bonus_impact_dmg > 0:
		_apply_damage(bonus_impact_dmg, true)
		if is_defeated:
			return &""

	if slot_reject_active and slots.size() == 3:
		slots[2] = kind
	elif slots.size() < 3:
		slots.append(kind)
	else:
		slots[2] = kind

	if audio_chime != null:
		audio_chime.play_bumper_pentatonic(get_core_chime_step(kind))

	if slots.size() < 3:
		slot_reject_active = false
		slot_reject_timer = 0.0
		_refresh_slot_visuals()
		slots_changed.emit(slots.duplicate(), false, 0.0)
		boss_feedback.emit("装填槽位 %d/3：%s %s" % [slots.size(), get_core_symbol(kind), get_core_name(kind)], get_core_color(kind))
		return &"loaded"

	var result: StringName = evaluate_slots(slots)
	if result == &"triple_same":
		_trigger_triple_same(kind, is_swallow_intercept)
		return &"triple_same"
	elif result == &"rising_chain":
		_trigger_rising_chain()
		return &"rising_chain"
	else:
		slot_reject_active = true
		slot_reject_timer = SLOT_REJECT_WINDOW
		_refresh_slot_visuals()
		slots_changed.emit(slots.duplicate(), true, slot_reject_timer)
		boss_feedback.emit("第 3 槽杂芯悬停 3.0s！X/J 砍炉退芯保前 2 槽！", Color(1.0, 0.68, 0.24))
		return &"mismatch_pending"


## 退掉悬停中的第 3 槽杂芯（保留前 2 槽不丢，朝玩家侧抛出！）
func reject_slot_3() -> int:
	if not slot_reject_active or slots.size() < 3:
		return -1
	var rejected: int = slots.pop_back()
	slot_reject_active = false
	slot_reject_timer = 0.0
	slots_rejected_count += 1
	_refresh_slot_visuals()
	slots_changed.emit(slots.duplicate(), false, 0.0)
	var side: float = _player_side()
	slot_3_rejected.emit(rejected, global_position + Vector3(2.3 * side, 2.0, 0.0))
	if audio_chime != null:
		audio_chime.play_iron_clang()
	boss_feedback.emit("退回第 3 槽【%s】！前 2 槽安全保留！" % get_core_name(rejected), Color(0.46, 0.96, 1.0))
	return rejected


func _resolve_mismatch() -> void:
	slot_reject_active = false
	slot_reject_timer = 0.0
	slots.clear()
	mismatches_count += 1
	last_combo_kind = &"mismatch"
	last_combo_damage = MISMATCH_DAMAGE
	_apply_damage(MISMATCH_DAMAGE, false)
	mismatch_resolved.emit(global_position + Vector3(1.8 * _player_side(), 2.5, 0.0))
	_refresh_slot_visuals()
	slots_changed.emit(slots.duplicate(), false, 0.0)
	if audio_chime != null:
		audio_chime.play_guard_break_clack()
	boss_feedback.emit("混烧错配闷烟 -2 HP（喷出地渣浪，请 A 跳躲！）", Color(0.82, 0.72, 0.62))


func _trigger_rising_chain() -> void:
	slot_reject_active = false
	slot_reject_timer = 0.0
	slots.clear()
	rising_chains_count += 1
	last_combo_kind = &"rising_chain"
	last_combo_damage = RISING_CHAIN_DAMAGE
	_apply_damage(RISING_CHAIN_DAMAGE, false)
	rising_chain_triggered.emit()
	_refresh_slot_visuals()
	slots_changed.emit(slots.duplicate(), false, 0.0)
	camera_shake_requested.emit(0.40, 0.24)
	hitstop_requested.emit(0.055)
	if audio_chime != null:
		audio_chime.play_jackpot_chime()
	boss_feedback.emit("1-2-3 升阶链！▲+⬢+✦ 稳定轰炸 -12 HP！", Color(1.0, 0.88, 0.28))


func _trigger_triple_same(trigger_kind: int, is_swallow_intercept: bool = false) -> void:
	slot_reject_active = false
	slot_reject_timer = 0.0
	slots.clear()
	triple_sames_count += 1
	var clamp_dmg: int = CLAMP_DAMAGE_P2 if phase == 2 else CLAMP_DAMAGE_P1
	var intercept_bonus: int = TRIPLE_INTERCEPT_BONUS_DMG if is_swallow_intercept else 0
	if is_swallow_intercept:
		swallow_intercepts_count += 1
	last_combo_kind = &"triple_same_intercept" if is_swallow_intercept else &"triple_same"
	last_combo_damage = TRIPLE_BLAST_DAMAGE + intercept_bonus + clamp_dmg
	var prev_phase: int = phase
	_apply_damage(TRIPLE_BLAST_DAMAGE + intercept_bonus, false)
	_refresh_slot_visuals()
	slots_changed.emit(slots.duplicate(), false, 0.0)
	camera_shake_requested.emit(0.76 if is_swallow_intercept else 0.62, 0.42 if is_swallow_intercept else 0.36)
	hitstop_requested.emit(0.095 if is_swallow_intercept else 0.075)
	if audio_chime != null:
		if is_swallow_intercept:
			audio_chime.play_porcelain_shatter()
			audio_chime.play_jackpot_chime()
		audio_chime.play_heavy_clash_boom()
	var hit_phase_gate: bool = (prev_phase == 1 and phase == 2)
	triple_same_triggered.emit(trigger_kind, clamp_dmg, hit_phase_gate)
	if is_swallow_intercept:
		swallow_intercept_triple_triggered.emit(trigger_kind)
	if is_defeated:
		return
	if hit_phase_gate:
		# 半血硬锁转阶段（严守 110 = 55 + 55）：P2 满 55 HP 起步，不扣跨阶段延迟夹伤；软甲窗与双壁在转阶段结束瞬间同步闭合！
		_pending_clamp_after_phase = true
		_pending_clamp_dmg = 0
		clamp_vulnerable_timer = 0.0
		boss_feedback.emit("三同相过压！硬锁 55 HP 进 P2，随后双壁合夹开软甲窗！", Color(1.0, 0.86, 0.24))
	else:
		apply_clamp_crush(clamp_dmg, CLAMP_SOFT_ARMOR_DURATION, is_swallow_intercept)


## 左右锯齿白瓷安全防爆壁合夹结算（6~10 HP + 1.8s 软甲 3 HP/刀，期间关接触伤害安心连斩）
func apply_clamp_crush(clamp_dmg: int, duration: float = CLAMP_SOFT_ARMOR_DURATION, is_swallow_intercept: bool = false) -> void:
	if is_defeated:
		return
	clamp_vulnerable_timer = maxf(clamp_vulnerable_timer, duration)
	stun_timer = maxf(stun_timer, duration)
	is_parryable = false
	attack_weight = &"light"
	is_telegraphing = false
	velocity.x = 0.0
	_apply_damage(clamp_dmg, false)
	if not is_defeated and state != BossState.PHASE_TRANSITION:
		_enter_state(BossState.CLAMPED, duration)
	clamp_window_started.emit(duration)
	camera_shake_requested.emit(0.55, 0.28)
	if is_swallow_intercept and clamp_dmg > 0:
		boss_feedback.emit("吞芯截胡爆夹！共 -%d HP（含 +2 截胡暴击）· 软甲 3 伤/刀！" % (TRIPLE_BLAST_DAMAGE + TRIPLE_INTERCEPT_BONUS_DMG + clamp_dmg), Color(0.52, 1.0, 0.96))
	elif clamp_dmg > 0:
		boss_feedback.emit("双壁合夹！炉爆+夹伤共 -%d HP · 1.8s 软甲连斩 3 HP/刀！" % (TRIPLE_BLAST_DAMAGE + clamp_dmg), Color(0.42, 0.98, 0.94))
	else:
		boss_feedback.emit("双壁合夹！1.8s 软甲连斩 3 HP/刀！", Color(0.42, 0.98, 0.94))


## LT 爆槽直灌纯白万能芯：按当前槽位最优最高档瞬爆！
func trigger_lt_wild_inject() -> StringName:
	if is_defeated:
		return &""
	lt_wild_injects_count += 1
	if slot_reject_active and slots.size() == 3:
		return feed_core(CORE_WILD_WHITE)
	if slots.size() == 2:
		return feed_core(CORE_WILD_WHITE)
	if slots.size() == 1:
		# 单槽 + 万能芯直接补全当前最高稳爆 1-2-3 升阶链（12 HP），鼓励攒 2 同相冲击三同相！
		slots.append(CORE_WILD_WHITE)
		var filler: int = (slots[0] + 1) % 3 if slots[0] <= 2 else CORE_CYAN_HEX
		return feed_core(filler)
	# 空槽直接施放纯白过载脉冲（6 HP + 清场，绝不空按浪费爆槽）
	last_combo_kind = &"wild_pulse"
	last_combo_damage = LT_SOLO_WILD_DAMAGE
	_apply_damage(LT_SOLO_WILD_DAMAGE, false)
	camera_shake_requested.emit(0.38, 0.22)
	hitstop_requested.emit(0.05)
	if audio_chime != null:
		audio_chime.play_ultimate_blast()
	boss_feedback.emit("纯白万能芯过载脉冲！-6 HP（先装 2 枚同相再用 LT 直炸三同相！）", Color(0.95, 0.98, 1.0))
	return &"wild_pulse"


## 对外受击入口（兼容 4/5 参数调用，遵循 eevo_player.gd 鸭子类型契约）
func take_damage(amount: int, _hit_dir: Vector3, _cause_stun: bool = false, ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
	if is_defeated:
		return false
	# 1) 平砍撞见第 3 槽退货悬停 → 直接退第 3 槽保前 2 槽！
	if hit_source == &"whip" and slot_reject_active:
		reject_slot_3()
		return true
	if not ignore_cooldown and _hurt_cd > 0.0 and hit_source != &"core_deflect" and hit_source != &"swallow_shot":
		return false

	var dmg: int = amount
	if hit_source == &"whip":
		dmg = WHIP_SOFT_ARMOR_DAMAGE if clamp_vulnerable_timer > 0.0 else WHIP_DAMAGE
		_hurt_cd = 0.14
		# 主动砍炉震出 1 枚新芯（软甲连斩期不连吐过量芯，平时绝对零干等！）
		if clamp_vulnerable_timer <= 0.0 and _shake_cd <= 0.0:
			_shake_cd = SHAKE_COOLDOWN
			shake_loose_core()
	elif hit_source == &"core_deflect":
		dmg = DEFLECT_CORE_DAMAGE
		deflect_hits_taken += 1
	elif hit_source == &"swallow_shot":
		dmg = SWALLOW_ORB_DAMAGE
	elif hit_source == &"ultimate_shockwave" or hit_source == &"ultimate_cannon" or hit_source == &"ultimate_meteor":
		dmg = max(amount, 4)

	_apply_damage(dmg, true)
	return true


func on_parried(_from_pos: Vector3, parry_tier: StringName = &"light") -> void:
	if is_defeated:
		return
	if parry_tier == &"heavy":
		on_heavy_parried(_from_pos, Vector3(-_facing, 0.25, 0.0))
		return
	stun_timer = 0.75
	_enter_state(BossState.STUNNED, 0.75)


## D-83：B+LB 重钟弹反高压冲锋筒 → 震裂泄压阀喷出 3 颗互补新芯！
func on_heavy_parried(_from_pos: Vector3, _aim_dir: Vector3) -> void:
	if is_defeated:
		return
	pressure_ruptures_count += 1
	is_parryable = false
	attack_weight = &"light"
	is_telegraphing = false
	velocity.x = -_facing * 4.5
	stun_timer = PRESSURE_STUN_DURATION
	var comp: Array[int] = _build_complementary_core_triplet()
	_apply_damage(PRESSURE_RUPTURE_DAMAGE, false)
	if not is_defeated and state != BossState.PHASE_TRANSITION:
		_enter_state(BossState.STUNNED, PRESSURE_STUN_DURATION)
	pressure_ruptured.emit(global_position + Vector3(1.4 * _player_side(), 2.5, 0.0), comp)
	camera_shake_requested.emit(0.48, 0.26)
	hitstop_requested.emit(0.065)
	if audio_chime != null:
		audio_chime.play_porcelain_shatter()
	boss_feedback.emit("重钟震裂泄压阀！-6 HP · 喷出 3 颗互补新芯！", Color(1.0, 0.88, 0.28))


func _build_complementary_core_triplet() -> Array[int]:
	if slots.size() >= 2 and slots[0] == slots[1] and slots[0] <= 2:
		var a: int = slots[0]
		return [a, a, (a + 1) % 3]
	if slots.size() >= 2 and slots[0] != slots[1] and slots[0] <= 2 and slots[1] <= 2:
		var missing: int = 3 - slots[0] - slots[1]
		return [missing, slots[0], slots[1]]
	if slots.size() == 1 and slots[0] <= 2:
		var s: int = slots[0]
		return [s, s, (s + 1) % 3]
	if slots.size() >= 1 and (slots[0] == CORE_WILD_WHITE or (slots.size() >= 2 and slots[1] == CORE_WILD_WHITE)):
		var non_wild: int = -1
		for s_val in slots:
			if s_val <= 2:
				non_wild = s_val
				break
		if non_wild >= 0:
			return [non_wild, non_wild, (non_wild + 1) % 3]
	return [CORE_ORANGE_TRI, CORE_CYAN_HEX, CORE_GOLD_STAR]


func _apply_damage(dmg: int, allow_flash: bool) -> void:
	if is_defeated or dmg <= 0:
		return
	var next_hp: int = maxi(0, hp - dmg)
	# 110 = 55 + 55 铁律硬锁半血门槛
	if phase == 1 and next_hp < PHASE_2_THRESHOLD:
		next_hp = PHASE_2_THRESHOLD
	hp = next_hp
	if allow_flash:
		_hurt_flash_timer = 0.14
	hp_changed.emit(hp, max_hp, phase)

	if hp <= 0:
		_enter_defeated()
	elif phase == 1 and hp <= PHASE_2_THRESHOLD:
		phase = 2
		_next_move_idx = 0
		_apply_phase_visuals()
		phase_changed.emit(2)
		_enter_state(BossState.PHASE_TRANSITION, 1.05)
		boss_feedback.emit("P2 双筒增压！偶掉纯白万能芯 · 双壁夹伤升至 10 HP（三同相总计 24 HP）！", Color(1.0, 0.72, 0.24))
		if audio_chime != null:
			audio_chime.play_brass_band_snap()


func _enter_defeated() -> void:
	is_defeated = true
	permanently_defeated = true
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	slot_reject_active = false
	slot_reject_timer = 0.0
	clamp_vulnerable_timer = 0.0
	stun_timer = 0.0
	velocity = Vector3.ZERO
	_marble_timer = 2.0
	_enter_state(BossState.DEFEATED, 99.0)
	_refresh_slot_visuals()
	if _cannon_glow_mat != null:
		_cannon_glow_mat.emission_enabled = false
	if _firebox_mat != null:
		_firebox_mat.albedo_color = Color(0.42, 0.90, 0.68)
		_firebox_mat.emission = Color(0.36, 0.86, 0.62)
		_firebox_mat.emission_energy_multiplier = 0.85
	if _funnel_glow_mat != null:
		_funnel_glow_mat.emission = Color(0.45, 0.92, 0.68)
		_funnel_glow_mat.emission_energy_multiplier = 0.55
	if audio_chime != null:
		audio_chime.play_beetle_pass_sigh()
	defeated_signal.emit()
	boss_feedback.emit("曜枢分选炉停机归位！暖灯亮起 · 按 R 秒重打", Color(0.48, 0.96, 0.70))


## 战后暖灯小彩蛋：每隔几秒吐出一颗无害的亮彩玻璃珠（零碰撞，纯粹余温）
func _emit_victory_glass_bead() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var bead := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.32
	bead.mesh = sm
	var col: Color = get_core_color(randi() % 3)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col.r, col.g, col.b, 0.9)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 1.6
	bead.set_surface_override_material(0, mat)
	parent_node.add_child(bead)
	var start_pos: Vector3 = global_position + Vector3(-2.45, 1.80, 0.45)
	bead.global_position = start_pos
	var tw := bead.create_tween()
	tw.set_parallel(true)
	tw.tween_property(bead, "global_position:x", start_pos.x - randf_range(2.2, 4.0), 1.4).set_trans(Tween.TRANS_LINEAR)
	tw.tween_property(bead, "global_position:y", 0.18, 1.4).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.8).set_delay(1.8)
	tw.chain().tween_callback(bead.queue_free)


func _apply_phase_visuals() -> void:
	if _brass_mat != null:
		_brass_mat.albedo_color = Color(0.92, 0.56, 0.20) if phase == 2 else Color(0.84, 0.62, 0.24)
	if _firebox_mat != null and not is_defeated:
		_firebox_mat.albedo_color = Color(1.0, 0.30, 0.12) if phase == 2 else Color(1.0, 0.44, 0.12)
		_firebox_mat.emission = Color(1.0, 0.24, 0.08) if phase == 2 else Color(1.0, 0.38, 0.08)
		_firebox_mat.emission_energy_multiplier = 2.4 if phase == 2 else 1.65


func _refresh_slot_visuals() -> void:
	for i in range(_slot_core_holders.size()):
		var holder: Node3D = _slot_core_holders[i]
		for child in holder.get_children():
			child.queue_free()
		var glass_mat: StandardMaterial3D = _slot_window_mats[i]
		if i < slots.size():
			var kind: int = slots[i]
			var core_vis: Node3D = build_core_geometry(kind, 0.72)
			holder.add_child(core_vis)
			var col: Color = get_core_color(kind)
			glass_mat.albedo_color = Color(col.r, col.g, col.b, 0.42)
			glass_mat.emission = col
			glass_mat.emission_energy_multiplier = 1.6 if (i == 2 and slot_reject_active) else 0.95
			holder.position.y = 2.02 if (i == 2 and slot_reject_active) else 1.78
		else:
			glass_mat.albedo_color = Color(0.18, 0.14, 0.10, 0.86)
			glass_mat.emission = Color(0.32, 0.22, 0.10)
			glass_mat.emission_energy_multiplier = 0.42
			holder.position.y = 1.78
	_refresh_slot_hint()


## 槽内已装 2 枚且未进退货窗时，仅在炉体第 3 槽本身给出“就差 1 颗！”的共振提示（身体即 UI，不污染全场）
func _refresh_slot_hint() -> void:
	if _slot_hint_ring == null or _slot_hint_label == null:
		return
	if is_defeated or slot_reject_active or slots.size() != 2:
		_slot_hint_ring.visible = false
		_slot_hint_label.visible = false
		return
	var a: int = slots[0]
	var b: int = slots[1]
	_slot_hint_ring.visible = true
	_slot_hint_label.visible = true
	if a == CORE_WILD_WHITE and b == CORE_WILD_WHITE:
		_slot_hint_mat.albedo_color = Color(0.96, 0.98, 1.0, 0.96)
		_slot_hint_label.modulate = Color(1.0, 0.98, 0.78)
		_slot_hint_label.text = "任意芯夹爆!"
	elif a == CORE_WILD_WHITE or b == CORE_WILD_WHITE:
		var base_k: int = a if b == CORE_WILD_WHITE else b
		var col_w: Color = get_core_color(base_k)
		_slot_hint_mat.albedo_color = Color(col_w.r, col_w.g, col_w.b, 0.95)
		_slot_hint_label.modulate = Color(1.0, 0.96, 0.65)
		_slot_hint_label.text = "再塞 %s 夹爆" % get_core_symbol(base_k)
	elif a == b:
		var col_s: Color = get_core_color(a)
		_slot_hint_mat.albedo_color = Color(col_s.r, col_s.g, col_s.b, 0.96)
		_slot_hint_label.modulate = Color(1.0, 0.92, 0.36)
		_slot_hint_label.text = "差 %s 合夹!" % get_core_symbol(a)
	else:
		var missing: int = 3 - a - b
		var col_m: Color = get_core_color(missing)
		_slot_hint_mat.albedo_color = Color(col_m.r, col_m.g, col_m.b, 0.90)
		_slot_hint_label.modulate = col_m.lightened(0.25)
		_slot_hint_label.text = "差 %s 升阶" % get_core_symbol(missing)


func _update_visuals(delta: float) -> void:
	if _drum_pivot != null:
		_drum_pivot.rotation.x = _drum_spin_angle

	if _body_pivot != null:
		if state == BossState.DEFEATED:
			_body_pivot.position.y = move_toward(_body_pivot.position.y, -0.22, 1.2 * delta)
			_body_pivot.rotation.z = move_toward(_body_pivot.rotation.z, 0.04, 0.6 * delta)
		elif state == BossState.CLAMPED:
			_body_pivot.position.x = sin(_anim_time * 42.0) * 0.08
			_body_pivot.position.y = 0.0
		elif state == BossState.STUNNED:
			_body_pivot.rotation.z = sin(_anim_time * 12.0) * 0.06
			_body_pivot.position.x = 0.0
		else:
			_body_pivot.position.x = 0.0
			_body_pivot.position.y = sin(_anim_time * 3.8) * 0.04 if absf(velocity.x) > 0.2 else 0.0
			_body_pivot.rotation.z = move_toward(_body_pivot.rotation.z, 0.0, 5.0 * delta)

	if _cannon_pivot != null:
		var target_tilt: float = -0.35 if is_defeated else (0.18 if state == BossState.CANNON_WINDUP else 0.0)
		_cannon_pivot.rotation.z = move_toward(_cannon_pivot.rotation.z, target_tilt, 2.5 * delta)
	if _cannon_glow_mat != null:
		var charging_cannon: bool = (state == BossState.CANNON_WINDUP and not is_defeated)
		_cannon_glow_mat.emission_enabled = charging_cannon
		if charging_cannon:
			_cannon_glow_mat.emission_energy_multiplier = 2.0 + 1.4 * absf(sin(_anim_time * 18.0))
	if _pressure_gauge_needle != null:
		var base_ang: float = 1.15 - float(slots.size()) * 0.65 - (0.35 if phase == 2 else 0.0)
		if is_defeated:
			base_ang = 1.35
		elif state == BossState.PRESSURE_LASER or state == BossState.PRESSURE_RUSH:
			base_ang = -1.25
		_pressure_gauge_needle.rotation.z = lerpf(_pressure_gauge_needle.rotation.z, base_ang, minf(1.0, delta * 8.0))
	if _slot_hint_ring != null and _slot_hint_ring.visible:
		var hsc: float = 1.0 + 0.12 * sin(_anim_time * 10.0)
		_slot_hint_ring.scale = Vector3(hsc, hsc, 1.0)

	if _laser_beam != null:
		var show_laser: bool = (state == BossState.PRESSURE_LASER or state == BossState.PRESSURE_RUSH)
		_laser_beam.visible = show_laser
		if show_laser:
			_laser_beam.position.x = _facing * 8.2
			var pulse: float = 0.65 + 0.35 * sin(_anim_time * 28.0)
			_laser_mat.albedo_color = Color(1.0, 0.16, 0.08, pulse)

	if _armor_halo != null:
		_armor_halo.visible = clamp_vulnerable_timer > 0.0 and not is_defeated
		if _armor_halo.visible:
			var sc: float = 1.0 + 0.08 * sin(_anim_time * 14.0)
			_armor_halo.scale = Vector3(sc, sc, 1.0)

	if _slot_reject_bar != null and _slot_reject_label != null:
		_slot_reject_bar.visible = slot_reject_active and not is_defeated
		_slot_reject_label.visible = slot_reject_active and not is_defeated
		if slot_reject_active:
			var ratio: float = clampf(slot_reject_timer / SLOT_REJECT_WINDOW, 0.0, 1.0)
			_slot_reject_bar.scale = Vector3(maxf(0.05, ratio), 1.0, 1.0)
			_slot_reject_label.text = "X/J 退芯 %.1fs" % slot_reject_timer

	if _status_label != null:
		if state == BossState.DEFEATED:
			_status_label.text = "已归位 · 暖灯常亮"
			_status_label.modulate = Color(0.50, 0.96, 0.72)
		elif state == BossState.PRESSURE_LASER or state == BossState.PRESSURE_RUSH:
			_status_label.text = "红激光冲锋！B+LB 裂阀！"
			_status_label.modulate = Color(1.0, 0.36, 0.22)
		elif clamp_vulnerable_timer > 0.0:
			_status_label.text = "软甲合夹！3 HP/刀 (%.1fs)" % clamp_vulnerable_timer
			_status_label.modulate = Color(0.42, 0.98, 0.94)
		elif state == BossState.STUNNED:
			_status_label.text = "泄压硬直 %.1fs" % stun_timer
			_status_label.modulate = Color(1.0, 0.88, 0.34)
		else:
			_status_label.text = ""

	if _hurt_flash_timer > 0.0 and _brass_mat != null:
		_brass_mat.emission_enabled = true
		_brass_mat.emission = Color(1.0, 0.92, 0.72)
		_brass_mat.emission_energy_multiplier = 1.6
	elif _brass_mat != null:
		_brass_mat.emission_enabled = false
