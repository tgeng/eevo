class_name BossRelay
extends CharacterBody3D

## C-02 / 12 号 Boss「律钟继电塔」（102 HP = 51 + 51 硬锁门限 · 永不瘫倒）
## 视觉造型（纯 3D 几何体占位，紧扣彩绘玻璃继电大厅与青瓷绝缘塔概念）：
## - 高约 7.8m 的八角青瓷塔式绝缘体，阶梯状青釉瓷裙 × 暖金黄铜箍环 × 稳重八角铜座
## - 塔冠巨型 T 字黄铜横臂（宽 ~8.4m），左右两端悬吊 2 颗瓷白摆锤球
## - 塔腰 3 道赤金聚能能量环（读条蓄力时逐层炽亮外扩）
## - 塔顶冠灯（敌对态琥珀绯红；击败后横臂放平化作日晷指针，冠灯转翡翠绿开启永久通电区）
##
## 战斗四招（零瘫倒！受击仅短闪/震摆，连爆高光后转赠主角 3.5s 满蓝超频爽拼）：
## 1) RING_CHARGE_CAST（2.8s Ori 友好读条；未切蓝闸则在满值时释放全屋落雷）
## 2) ARM_SWING_DIVE（D-83 红激光锁定；B+LB 重钟弹偏固定 9 HP 并震亮近旁电桩）
## 3) OVERLOAD_ORB_LOB（发射可吞过载电球 can_swallow=true，供 D-60 喂冷却桩满充或反轰 4 HP）
## 4) GROUND_ARC_SWEEP（贴地可跳电弧波；擦过橙/青中立桩会反向加速 Boss 充能！）
## P2（<= 51 HP）：三环读条期间并发贴地扫电弧，保持地面跳跃与高空 RT 拉环双线博弈。

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal phase_changed(new_phase: int)
signal cast_started(duration: float)
signal cast_interrupted(source: StringName)
signal sky_warning_changed(active: bool)
signal opening_demo_started
signal room_lightning_fired
signal ball_deflected(hit_x: float)
signal ground_arc_telegraph_requested(dir_x: float, warn_duration: float)
signal ground_arc_telegraph_cancelled
signal ground_arc_spawned(dir_x: float)
signal projectile_spawned(proj: EnemyProjectile)
signal boss_feedback(message: String, accent_color: Color)
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)
signal defeated_signal

enum BossState {
	DORMANT,
	OPENING_DEMO,
	IDLE_PULSE,
	RING_CHARGE_CAST,
	ARM_WINDUP,
	ARM_SWING_DIVE,
	ARM_RECOIL,
	OVERLOAD_ORB_LOB,
	GROUND_ARC_SWEEP,
	PHASE_TRANSITION,
	DEFEATED,
}

const MAX_HP: int = 102
const PHASE_2_THRESHOLD: int = 51

const WHIP_BASE_DAMAGE: int = 2
const SWALLOW_ORB_DAMAGE: int = 4
const REMOTE_CUT_DAMAGE: int = 5
const CLOSE_CUT_DAMAGE: int = 12
const HEAVY_DEFLECT_DAMAGE: int = 9 # 8–10 HP 适中回报，把高光留给串联跑酷！

const CAST_DURATION: float = 2.8
const CHARGE_SPEED_MAX: float = 2.0
const CHARGE_BOOST_PER_PYLON: float = 0.25
const CHARGE_BOOST_DECAY_PER_SEC: float = 0.08

const OPENING_DEMO_DUR: float = 1.35
const IDLE_DUR_P1: float = 0.95
const IDLE_DUR_P2: float = 0.72
const ARM_WINDUP_P1: float = 0.72
const ARM_WINDUP_P2: float = 0.60
const ARM_SWING_DUR: float = 0.36
const ARM_RECOIL_DUR: float = 0.58
const ORB_WINDUP_P1_DUR: float = 0.60
const ORB_WINDUP_P2_DUR: float = 0.96
const ORB_FIRE_1_AT: float = 0.28
const ORB_FIRE_2_AT: float = 0.66
const ARC_WARN_DUR: float = 0.55
const ARC_WINDUP_DUR: float = 0.78
const P2_CONCURRENT_WARN_AT: float = 0.40
const P2_CONCURRENT_ARC_AT: float = 0.95
const SKY_WARNING_RATIO: float = 0.80
const SWING_REACH_X: float = 5.6
const SWING_REACH_Y: float = 3.6
const LASER_DODGE_X: float = 6.2
const LASER_DODGE_Y: float = 4.2

const MOVE_CYCLE_P1: Array[StringName] = [
	&"RING_CHARGE_CAST",
	&"OVERLOAD_ORB_LOB",
	&"GROUND_ARC_SWEEP",
	&"ARM_SWING_DIVE",
]
const MOVE_CYCLE_P2: Array[StringName] = [
	&"RING_CHARGE_CAST",
	&"ARM_SWING_DIVE",
	&"OVERLOAD_ORB_LOB",
	&"GROUND_ARC_SWEEP",
]

@export var arena_gravity: float = 17.0

var audio_chime: AudioChime = null

# 鸭子类型字段（兼容 eevo_player.gd 读取，严禁更名！）
var hp: int = MAX_HP
var max_hp: int = MAX_HP
var phase: int = 1
var is_defeated: bool = false
var permanently_defeated: bool = false
var is_grabbed: bool = false
var is_flung: bool = false
var stun_timer: float = 0.0 # 律钟继电塔永不瘫倒眩晕，恒为 0.0
var is_telegraphing: bool = false
var is_parryable: bool = false
var attack_weight: StringName = &"light"

# 继电塔专属状态（供舞台总控与冒烟测试查询）
var state: BossState = BossState.DORMANT
var is_collapsed: bool = false # 铁律：恒为 false！永不瘫倒
var cast_elapsed: float = 0.0
var cast_duration: float = CAST_DURATION
var cast_progress: float = 0.0
var charge_speed_mult: float = 1.0
var swing_side: float = -1.0 # -1 左球摆扫 / +1 右球摆扫
var last_damage_dealt: int = 0
var room_lightnings_fired: int = 0
var orbs_fired: int = 0
var ground_arcs_fired: int = 0
var arm_swings_done: int = 0
var arm_deflects_taken: int = 0
var pylon_boosts_received: int = 0
var casts_interrupted: int = 0

var _player_ref: Node3D = null
var _state_timer: float = 0.0
var _next_move_idx: int = 0
var _hurt_cooldown: float = 0.0
var _hurt_flash_timer: float = 0.0
var _orb_phase_elapsed: float = 0.0
var _orbs_fired_this_state: int = 0
var _arc_fired_this_state: bool = false
var _arc_warn_emitted_this_state: bool = false
var _p2_concurrent_warn_fired: bool = false
var _p2_concurrent_arc_fired: bool = false
var _sky_warning_active: bool = false
var _arm_hit_done: bool = false
var _arm_jolt_timer: float = 0.0
var _cascade_flare_timer: float = 0.0
var _skirt_ripple_timer: float = -1.0
var _rings_reverse_timer: float = 0.0
var _anim_time: float = 0.0
var _in_vacuum: bool = false
var _laser_locked: bool = true

# 几何视觉部件
var _visual_root: Node3D
var _cross_arm_pivot: Node3D
var _ball_left_rod: Node3D
var _ball_right_rod: Node3D
var _ball_left_mat: StandardMaterial3D
var _ball_right_mat: StandardMaterial3D
var _porcelain_mat: StandardMaterial3D
var _skirt_mats: Array[StandardMaterial3D] = []
var _brass_mat: StandardMaterial3D
var _waist_rings: Array[MeshInstance3D] = []
var _waist_ring_mats: Array[StandardMaterial3D] = []
var _lantern_mat: StandardMaterial3D
var _crown_light: OmniLight3D
var _orb_charge_mesh: MeshInstance3D
var _orb_charge_mat: StandardMaterial3D
var _laser_line: MeshInstance3D
var _laser_mat: StandardMaterial3D
var _swing_zone_strip: MeshInstance3D
var _swing_zone_mat: StandardMaterial3D
var _sundial_halo: MeshInstance3D
var _sundial_halo_mat: StandardMaterial3D
var _status_label: Label3D
var _sys_font: SystemFont


func _ready() -> void:
	add_to_group(&"enemies")
	add_to_group(&"bosses")
	axis_lock_linear_z = true
	collision_layer = 2 # 允许玩家在 0.5g 下自由穿越塔座弧门换边；反吐球由总控防穿透扫描接管
	collision_mask = 1
	global_position = Vector3(0.0, 0.0, 0.0)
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


func _build_collider() -> void:
	var col := CollisionShape3D.new()
	col.name = "TowerCollider"
	var box := BoxShape3D.new()
	box.size = Vector3(2.2, 6.8, 1.8)
	col.shape = box
	col.position = Vector3(0.0, 3.4, 0.0)
	add_child(col)


## 搭建八角青瓷塔式绝缘体 + T 字黄铜横臂 + 2 颗瓷白摆锤球 + 3 道赤金腰环 + 日晷冠灯
func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	# 青瓷釉面（与大厅深靛彩绘背景鲜明区分）
	_porcelain_mat = StandardMaterial3D.new()
	_porcelain_mat.albedo_color = Color(0.70, 0.86, 0.84)
	_porcelain_mat.roughness = 0.22
	_porcelain_mat.metallic = 0.08
	_porcelain_mat.emission_enabled = true
	_porcelain_mat.emission = Color(0.18, 0.42, 0.40)
	_porcelain_mat.emission_energy_multiplier = 0.22

	_brass_mat = StandardMaterial3D.new()
	_brass_mat.albedo_color = Color(0.88, 0.68, 0.26)
	_brass_mat.metallic = 0.84
	_brass_mat.roughness = 0.26

	var dark_bronze_mat := StandardMaterial3D.new()
	dark_bronze_mat.albedo_color = Color(0.24, 0.20, 0.16)
	dark_bronze_mat.metallic = 0.68
	dark_bronze_mat.roughness = 0.42

	var white_porcelain_mat := StandardMaterial3D.new()
	white_porcelain_mat.albedo_color = Color(0.95, 0.96, 0.95)
	white_porcelain_mat.roughness = 0.20
	white_porcelain_mat.emission_enabled = true
	white_porcelain_mat.emission = Color(0.78, 0.90, 0.92)
	white_porcelain_mat.emission_energy_multiplier = 0.28

	# 八角稳重黄铜底座
	var plinth := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 1.65
	pm.bottom_radius = 2.05
	pm.height = 0.95
	pm.radial_segments = 8
	plinth.mesh = pm
	plinth.position = Vector3(0.0, 0.475, -0.15)
	plinth.set_surface_override_material(0, dark_bronze_mat)
	_visual_root.add_child(plinth)

	var base_ring := MeshInstance3D.new()
	var brm := CylinderMesh.new()
	brm.top_radius = 1.48
	brm.bottom_radius = 1.72
	brm.height = 0.24
	brm.radial_segments = 8
	base_ring.mesh = brm
	base_ring.position = Vector3(0.0, 1.02, -0.15)
	base_ring.set_surface_override_material(0, _brass_mat)
	_visual_root.add_child(base_ring)

	# 塔身中心八角芯柱
	var spine := MeshInstance3D.new()
	var spm := CylinderMesh.new()
	spm.top_radius = 0.68
	spm.bottom_radius = 1.02
	spm.height = 5.9
	spm.radial_segments = 8
	spine.mesh = spm
	spine.position = Vector3(0.0, 3.85, -0.15)
	spine.set_surface_override_material(0, _porcelain_mat)
	_visual_root.add_child(spine)

	# 5 层阶梯状八角青瓷绝缘瓷裙（辨识度极高的塔式轮廓！独立材质支持连爆自下而上波纹闪亮）
	_skirt_mats.clear()
	var skirt_specs: Array[Dictionary] = [
		{"y": 1.65, "top": 1.15, "bot": 1.78, "h": 0.48},
		{"y": 2.65, "top": 1.06, "bot": 1.62, "h": 0.44},
		{"y": 3.65, "top": 0.98, "bot": 1.46, "h": 0.42},
		{"y": 4.65, "top": 0.88, "bot": 1.32, "h": 0.38},
		{"y": 5.55, "top": 0.78, "bot": 1.18, "h": 0.36},
	]
	for sp in skirt_specs:
		var sk_mat := _porcelain_mat.duplicate() as StandardMaterial3D
		_skirt_mats.append(sk_mat)
		var skirt := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = float(sp["top"])
		sm.bottom_radius = float(sp["bot"])
		sm.height = float(sp["h"])
		sm.radial_segments = 8
		skirt.mesh = sm
		skirt.position = Vector3(0.0, float(sp["y"]), -0.15)
		skirt.set_surface_override_material(0, sk_mat)
		_visual_root.add_child(skirt)

		var trim := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = float(sp["bot"]) * 1.01
		tm.bottom_radius = float(sp["bot"]) * 1.03
		tm.height = 0.08
		tm.radial_segments = 8
		trim.mesh = tm
		trim.position = Vector3(0.0, float(sp["y"]) - float(sp["h"]) * 0.48, -0.15)
		trim.set_surface_override_material(0, _brass_mat)
		_visual_root.add_child(trim)

	# 3 道赤金腰部聚能能量环（2.8s 读条蓄力核心可视化！）
	_waist_rings.clear()
	_waist_ring_mats.clear()
	var waist_heights: Array[float] = [2.25, 3.30, 4.35]
	var waist_radii: Array[float] = [1.58, 1.44, 1.30]
	for i in range(3):
		var rmat := StandardMaterial3D.new()
		rmat.albedo_color = Color(1.0, 0.42, 0.18)
		rmat.emission_enabled = true
		rmat.emission = Color(1.0, 0.34, 0.12)
		rmat.emission_energy_multiplier = 1.65
		_waist_ring_mats.append(rmat)

		var ring := MeshInstance3D.new()
		ring.name = "WaistEnergyRing_%d" % i
		var rm := TorusMesh.new()
		rm.inner_radius = waist_radii[i] - 0.10
		rm.outer_radius = waist_radii[i] + 0.10
		rm.rings = 32
		rm.ring_segments = 10
		ring.mesh = rm
		ring.position = Vector3(0.0, waist_heights[i], -0.15)
		ring.set_surface_override_material(0, rmat)
		_visual_root.add_child(ring)
		_waist_rings.append(ring)

	# 巨型 T 字黄铜横臂 + 2 颗瓷白摆锤球
	_cross_arm_pivot = Node3D.new()
	_cross_arm_pivot.name = "BrassCrossArm"
	_cross_arm_pivot.position = Vector3(0.0, 6.25, 0.10)
	_visual_root.add_child(_cross_arm_pivot)

	var cross_beam := MeshInstance3D.new()
	var cbm := BoxMesh.new()
	cbm.size = Vector3(8.6, 0.40, 0.48)
	cross_beam.mesh = cbm
	cross_beam.set_surface_override_material(0, _brass_mat)
	_cross_arm_pivot.add_child(cross_beam)

	var hub_cap := MeshInstance3D.new()
	var hcm := CylinderMesh.new()
	hcm.top_radius = 0.56
	hcm.bottom_radius = 0.62
	hcm.height = 0.68
	hcm.radial_segments = 8
	hub_cap.mesh = hcm
	hub_cap.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	hub_cap.set_surface_override_material(0, dark_bronze_mat)
	_cross_arm_pivot.add_child(hub_cap)

	_ball_left_mat = white_porcelain_mat.duplicate() as StandardMaterial3D
	_ball_right_mat = white_porcelain_mat.duplicate() as StandardMaterial3D
	_ball_left_rod = _build_pendulum_ball(-4.05, _brass_mat, _ball_left_mat)
	_ball_right_rod = _build_pendulum_ball(4.05, _brass_mat, _ball_right_mat)
	_ball_left_rod.name = "PendulumBallLeft"
	_ball_right_rod.name = "PendulumBallRight"
	_cross_arm_pivot.add_child(_ball_left_rod)
	_cross_arm_pivot.add_child(_ball_right_rod)

	# 过载电球发射前蓄能光核（让玩家一眼看准单按 LB 吞弹时机）
	_orb_charge_mat = StandardMaterial3D.new()
	_orb_charge_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_orb_charge_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_orb_charge_mat.albedo_color = Color(1.0, 0.56, 0.14, 0.90)
	_orb_charge_mesh = MeshInstance3D.new()
	var ocm := SphereMesh.new()
	ocm.radius = 0.52
	ocm.height = 1.04
	_orb_charge_mesh.mesh = ocm
	_orb_charge_mesh.position = Vector3(0.0, 3.6, 0.42)
	_orb_charge_mesh.set_surface_override_material(0, _orb_charge_mat)
	_orb_charge_mesh.visible = false
	_visual_root.add_child(_orb_charge_mesh)

	# 塔冠日晷灯罩（击败后转翡翠绿）
	var spire_neck := MeshInstance3D.new()
	var snm := CylinderMesh.new()
	snm.top_radius = 0.24
	snm.bottom_radius = 0.48
	snm.height = 0.95
	snm.radial_segments = 8
	spire_neck.mesh = snm
	spire_neck.position = Vector3(0.0, 7.02, -0.15)
	spire_neck.set_surface_override_material(0, _brass_mat)
	_visual_root.add_child(spire_neck)

	_lantern_mat = StandardMaterial3D.new()
	_lantern_mat.albedo_color = Color(1.0, 0.62, 0.18)
	_lantern_mat.emission_enabled = true
	_lantern_mat.emission = Color(1.0, 0.54, 0.14)
	_lantern_mat.emission_energy_multiplier = 2.8

	var crown_orb := MeshInstance3D.new()
	var com := SphereMesh.new()
	com.radius = 0.44
	com.height = 0.88
	crown_orb.mesh = com
	crown_orb.position = Vector3(0.0, 7.72, -0.15)
	crown_orb.set_surface_override_material(0, _lantern_mat)
	_visual_root.add_child(crown_orb)

	_crown_light = OmniLight3D.new()
	_crown_light.position = Vector3(0.0, 7.72, 1.2)
	_crown_light.light_color = Color(1.0, 0.56, 0.20)
	_crown_light.light_energy = 1.9
	_crown_light.omni_range = 16.0
	_visual_root.add_child(_crown_light)

	# D-83 ARM_SWING_DIVE 红色激光预警线（必须 B+LB 弹反或超机动闪开！）
	_laser_mat = StandardMaterial3D.new()
	_laser_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_laser_mat.albedo_color = Color(1.0, 0.14, 0.12, 0.90)
	_laser_line = MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(1.0, 0.13, 0.10)
	_laser_line.mesh = lm
	_laser_line.set_surface_override_material(0, _laser_mat)
	_laser_line.visible = false
	_visual_root.add_child(_laser_line)

	# 摆锤危险区贴地扫击预警带（直观对齐 ±5.6m 落锤范围）
	_swing_zone_mat = StandardMaterial3D.new()
	_swing_zone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_swing_zone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_swing_zone_mat.albedo_color = Color(1.0, 0.22, 0.14, 0.34)
	_swing_zone_strip = MeshInstance3D.new()
	var szm := BoxMesh.new()
	szm.size = Vector3(SWING_REACH_X - 0.6, 0.14, 1.8)
	_swing_zone_strip.mesh = szm
	_swing_zone_strip.position = Vector3(-3.1, 0.10, 0.18)
	_swing_zone_strip.set_surface_override_material(0, _swing_zone_mat)
	_swing_zone_strip.visible = false
	_visual_root.add_child(_swing_zone_strip)

	# 击败后温润日晷永久通电光环
	_sundial_halo_mat = StandardMaterial3D.new()
	_sundial_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sundial_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sundial_halo_mat.albedo_color = Color(0.32, 0.96, 0.72, 0.36)
	_sundial_halo = MeshInstance3D.new()
	var shm := TorusMesh.new()
	shm.inner_radius = 2.6
	shm.outer_radius = 3.1
	shm.rings = 48
	shm.ring_segments = 12
	_sundial_halo.mesh = shm
	_sundial_halo.position = Vector3(0.0, 0.18, 0.0)
	_sundial_halo.set_surface_override_material(0, _sundial_halo_mat)
	_sundial_halo.visible = false
	_visual_root.add_child(_sundial_halo)

	_status_label = Label3D.new()
	_status_label.position = Vector3(0.0, 8.65, 0.4)
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.no_depth_test = true
	_status_label.font_size = 34
	_status_label.pixel_size = 0.012
	_status_label.outline_size = 7
	_status_label.outline_modulate = Color(0.04, 0.06, 0.10, 0.95)
	_status_label.visible = false
	if _sys_font != null:
		_status_label.font = _sys_font
	add_child(_status_label)


func _build_pendulum_ball(ox: float, rod_mat: StandardMaterial3D, ball_mat: StandardMaterial3D) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(ox, -0.10, 0.0)
	pivot.add_to_group(&"relay_pendulum_balls")

	var rod := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.09
	rm.bottom_radius = 0.09
	rm.height = 3.45
	rod.mesh = rm
	rod.position = Vector3(0.0, -1.72, 0.0)
	rod.set_surface_override_material(0, rod_mat)
	pivot.add_child(rod)

	var collar := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.34
	cm.bottom_radius = 0.44
	cm.height = 0.24
	collar.mesh = cm
	collar.position = Vector3(0.0, -3.20, 0.0)
	collar.set_surface_override_material(0, rod_mat)
	pivot.add_child(collar)

	var ball := MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.72
	bm.height = 1.44
	bm.radial_segments = 24
	bm.rings = 14
	ball.mesh = bm
	ball.position = Vector3(0.0, -3.85, 0.0)
	ball.set_surface_override_material(0, ball_mat)
	pivot.add_child(ball)

	return pivot


func set_player_ref(player_node: Node3D) -> void:
	_player_ref = player_node


func set_vacuum_mode(vac: bool) -> void:
	_in_vacuum = vac


func wake_up() -> void:
	if is_defeated or state != BossState.DORMANT:
		return
	_enter_state(BossState.OPENING_DEMO, OPENING_DEMO_DUR)
	opening_demo_started.emit()
	hp_changed.emit(hp, max_hp, phase)


func get_hit_center() -> Vector3:
	if state == BossState.ARM_WINDUP or state == BossState.ARM_SWING_DIVE:
		return global_position + Vector3(swing_side * 3.1, 2.15, 0.0)
	return global_position + Vector3(0.0, 2.35, 0.0)


func get_hit_half_extents() -> Vector2:
	if state == BossState.ARM_WINDUP or state == BossState.ARM_SWING_DIVE:
		return Vector2(2.75, 2.25)
	return Vector2(1.70, 3.15)


func get_attack_weight() -> StringName:
	return attack_weight


func allows_safe_bounce() -> bool:
	return true


func get_heavy_impact_response() -> Dictionary:
	return {"preserve_vx": false, "bounce_vy": 6.5, "grant_overcharge": true}


func get_state_display_text() -> String:
	match state:
		BossState.DORMANT:
			return "继电塔待机"
		BossState.OPENING_DEMO:
			return "开场演示：铜线通向亮蓝闸！"
		BossState.IDLE_PULSE:
			return "律钟巡频（充能倍速 ×%.2f）" % charge_speed_mult
		BossState.RING_CHARGE_CAST:
			var pct: int = int(roundf(cast_progress * 100.0))
			return "三环聚能 %d%%！（速切蓝闸 X/J 12 · Y远敲 5）" % pct
		BossState.ARM_WINDUP, BossState.ARM_SWING_DIVE:
			return "红激光摆锤扫！（B+LB 弹偏 9 HP + 震亮电桩）"
		BossState.ARM_RECOIL:
			return "横臂回摆调校中"
		BossState.OVERLOAD_ORB_LOB:
			return "过载电球！（单按 LB 吞弹喂暗桩满充 / 轰塔 4）"
		BossState.GROUND_ARC_SWEEP:
			return "贴地扫电弧！（跳过防蹭桩给塔加速！）"
		BossState.PHASE_TRANSITION:
			return "P2 并发激活！读条同步预告扫地电弧！"
		BossState.DEFEATED:
			return "✓ 日晷灯安息 · 永久通电区开启"
	return "运行中"


## ── 外部交互 API（供舞台总控与冒烟测试调用）──

## 当扫地电弧擦过中立橙/青电桩时，反向给 Boss 聚能加速！
func boost_charge_speed(amount: float = CHARGE_BOOST_PER_PYLON) -> void:
	if is_defeated:
		return
	pylon_boosts_received += 1
	charge_speed_mult = minf(CHARGE_SPEED_MAX, charge_speed_mult + amount)
	_spawn_popup("充能 ×%.2f!" % charge_speed_mult, Color(1.0, 0.42, 0.16))
	boss_feedback.emit("扫地电弧蹭到电桩！继电塔充能倍速升至 ×%.2f！" % charge_speed_mult, Color(1.0, 0.50, 0.20))


## 切断蓝闸时打断三环聚能读条（X/J 贴身 12 HP，Y ≤14m 远敲 5 HP）
func interrupt_cast(damage: int, source: StringName) -> int:
	if is_defeated:
		return 0
	var was_casting: bool = (state == BossState.RING_CHARGE_CAST)
	if was_casting:
		casts_interrupted += 1
		cast_elapsed = 0.0
		cast_progress = 0.0
		_p2_concurrent_warn_fired = false
		_p2_concurrent_arc_fired = false
		_set_sky_warning(false)
		ground_arc_telegraph_cancelled.emit()
		_rings_reverse_timer = 0.55
		_arm_jolt_timer = 0.45
		_skirt_ripple_timer = 0.0
		_enter_state(BossState.IDLE_PULSE, 0.90 if phase == 1 else 0.72)
		cast_interrupted.emit(source)

	var applied: int = _apply_damage_with_phase_gate(damage)
	_hurt_flash_timer = 0.24
	if source == &"breaker_close":
		_rings_reverse_timer = maxf(_rings_reverse_timer, 0.55)
		_arm_jolt_timer = maxf(_arm_jolt_timer, 0.45)
		_skirt_ripple_timer = 0.0
		hitstop_requested.emit(0.08)
		_spawn_popup("-%d 断闸串联!!" % applied, Color(0.36, 0.96, 1.0))
	else:
		_spawn_popup("-%d 远敲断招" % applied, Color(0.72, 0.92, 1.0))

	if audio_chime != null:
		audio_chime.play_iron_clang()
	camera_shake_requested.emit(0.24 if source == &"breaker_close" else 0.14, 0.16)

	if hp <= 0:
		_trigger_defeat()
	elif phase == 1 and hp <= PHASE_2_THRESHOLD:
		_enter_phase_2()
	return applied


## 串联白炽母排脉冲伤害（律钟塔永不瘫倒！仅激荡青白辉光）
func apply_cascade_pulse(damage: int, is_final: bool = false) -> int:
	if is_defeated:
		return 0
	_cascade_flare_timer = 0.45 if is_final else 0.22
	_hurt_flash_timer = 0.22
	_skirt_ripple_timer = 0.0
	if is_final:
		_rings_reverse_timer = 0.65
		_arm_jolt_timer = 0.42
		hitstop_requested.emit(0.06)
	var applied: int = _apply_damage_with_phase_gate(damage)
	if is_final:
		# 连爆高光后稍微泄掉敌方充能加速倍率，不躺尸不眩晕！
		charge_speed_mult = maxf(1.0, charge_speed_mult - 0.5)
		_spawn_popup("-%d 母排连爆!" % applied, Color(0.42, 0.98, 1.0))
	else:
		_spawn_popup("-%d" % applied, Color(0.78, 0.98, 1.0))
	if audio_chime != null:
		audio_chime.play_bumper_pentatonic(2 if is_final else 0)
	camera_shake_requested.emit(0.26 if is_final else 0.14, 0.18 if is_final else 0.10)

	if hp <= 0:
		_trigger_defeat()
	elif phase == 1 and hp <= PHASE_2_THRESHOLD:
		_enter_phase_2()
	return applied


## 强制进入三环读条（方便冒烟测试与事件驱动调用）
func start_ring_charge_cast() -> void:
	if is_defeated:
		return
	cast_elapsed = 0.0
	cast_duration = CAST_DURATION
	cast_progress = 0.0
	_p2_concurrent_warn_fired = false
	_p2_concurrent_arc_fired = false
	_set_sky_warning(false)
	ground_arc_telegraph_cancelled.emit()
	_enter_state(BossState.RING_CHARGE_CAST, CAST_DURATION)
	cast_started.emit(CAST_DURATION)


func _set_sky_warning(active: bool) -> void:
	if _sky_warning_active == active:
		return
	_sky_warning_active = active
	sky_warning_changed.emit(active)


## 强制触发摆锤红激光俯扫（方便冒烟测试与 P1/P2 节拍）
func start_arm_swing_dive(side: float = -1.0) -> void:
	if is_defeated:
		return
	swing_side = -1.0 if side < 0.0 else 1.0
	_arm_hit_done = false
	_laser_locked = true
	var wu: float = ARM_WINDUP_P1 if phase == 1 else ARM_WINDUP_P2
	_enter_state(BossState.ARM_WINDUP, wu)
	is_telegraphing = true
	is_parryable = true
	attack_weight = &"heavy"


## 严格 5 参数兼容 eevo_player.gd 与 EnemyProjectile
func take_damage(amount: int, _hit_dir: Vector3, _cause_stun: bool = false, ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
	if is_defeated:
		return false
	if not ignore_cooldown and _hurt_cooldown > 0.0:
		return false

	var final_dmg: int = amount
	match hit_source:
		&"whip":
			final_dmg = WHIP_BASE_DAMAGE
			_spawn_popup("-%d" % final_dmg, Color(1.0, 0.96, 0.84))
		&"swallow_shot":
			final_dmg = SWALLOW_ORB_DAMAGE
			_spawn_popup("-%d 电球反轰!" % final_dmg, Color(0.46, 1.0, 0.92))
		_:
			_spawn_popup("-%d" % final_dmg, Color(1.0, 0.84, 0.36))

	var applied: int = _apply_damage_with_phase_gate(final_dmg)
	_hurt_cooldown = 0.20
	_hurt_flash_timer = 0.16
	if audio_chime != null:
		audio_chime.play_iron_clang()
	camera_shake_requested.emit(0.11, 0.08)

	if hp <= 0:
		_trigger_defeat()
		return applied > 0
	if phase == 1 and hp <= PHASE_2_THRESHOLD:
		_enter_phase_2()
	return true


## 轻 LB 无法弹偏重摆锤（仅兼容接口不瘫倒）
func on_parried(_from_pos: Vector3, _parry_tier: StringName = &"light") -> void:
	if is_defeated:
		return
	_spawn_popup("需 B+LB 重弹!", Color(1.0, 0.78, 0.28))


## B+LB 重钟弹偏白瓷摆锤球 → 9 HP 适中回报 + 震亮近旁电桩 + 绝不瘫倒！
func on_heavy_parried(from_pos: Vector3, _aim_dir: Vector3) -> void:
	if is_defeated:
		return
	arm_deflects_taken += 1
	var applied: int = _apply_damage_with_phase_gate(HEAVY_DEFLECT_DAMAGE)
	_hurt_flash_timer = 0.28
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	_enter_state(BossState.ARM_RECOIL, ARM_RECOIL_DUR)
	_spawn_popup("-%d 弹偏摆锤!" % applied, Color(1.0, 0.88, 0.28))
	boss_feedback.emit("B+LB 弹偏白瓷球 -%d HP，顺势震亮近旁电桩！" % applied, Color(1.0, 0.88, 0.32))
	ball_deflected.emit(from_pos.x)
	hitstop_requested.emit(0.05)
	if hp <= 0:
		_trigger_defeat()
	elif phase == 1 and hp <= PHASE_2_THRESHOLD:
		_enter_phase_2()


func _apply_damage_with_phase_gate(dmg: int) -> int:
	var prev_hp: int = hp
	var target_hp: int = maxi(0, hp - dmg)
	if phase == 1 and target_hp < PHASE_2_THRESHOLD:
		target_hp = PHASE_2_THRESHOLD
	hp = target_hp
	last_damage_dealt = prev_hp - hp
	hp_changed.emit(hp, max_hp, phase)
	return last_damage_dealt


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hurt_cooldown = maxf(0.0, _hurt_cooldown - delta)
	_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	_cascade_flare_timer = maxf(0.0, _cascade_flare_timer - delta)
	_arm_jolt_timer = maxf(0.0, _arm_jolt_timer - delta)
	_rings_reverse_timer = maxf(0.0, _rings_reverse_timer - delta)
	if _skirt_ripple_timer >= 0.0:
		_skirt_ripple_timer += delta
		if _skirt_ripple_timer > 0.65:
			_skirt_ripple_timer = -1.0
	stun_timer = 0.0 # 永不进入瘫倒眩晕态
	is_collapsed = false

	if charge_speed_mult > 1.0 and not is_defeated:
		charge_speed_mult = maxf(1.0, charge_speed_mult - CHARGE_BOOST_DECAY_PER_SEC * delta)

	if is_defeated:
		_update_visuals(delta)
		return

	_state_timer = maxf(0.0, _state_timer - delta)

	match state:
		BossState.DORMANT:
			pass
		BossState.OPENING_DEMO:
			if _state_timer <= 0.0:
				_enter_state(BossState.IDLE_PULSE, 0.55)
		BossState.IDLE_PULSE:
			if _state_timer <= 0.0:
				_trigger_next_move()
		BossState.RING_CHARGE_CAST:
			cast_elapsed += delta * charge_speed_mult
			cast_progress = clampf(cast_elapsed / maxf(0.1, cast_duration), 0.0, 1.0)
			if cast_progress >= SKY_WARNING_RATIO:
				_set_sky_warning(true)
			# P2 铁律：并发贴地扫电弧前必须先亮 0.55s 地面预警轨，绝不瞬发偷袭！
			if phase == 2 and not _p2_concurrent_warn_fired and cast_elapsed >= P2_CONCURRENT_WARN_AT:
				_p2_concurrent_warn_fired = true
				ground_arc_telegraph_requested.emit(-1.0, ARC_WARN_DUR)
				ground_arc_telegraph_requested.emit(1.0, ARC_WARN_DUR)
			if phase == 2 and not _p2_concurrent_arc_fired and cast_elapsed >= P2_CONCURRENT_ARC_AT:
				_p2_concurrent_arc_fired = true
				_emit_ground_arc_pair()
			if cast_elapsed >= cast_duration:
				_finish_ring_charge_lightning()
		BossState.ARM_WINDUP:
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"heavy"
			if _player_ref != null and is_instance_valid(_player_ref):
				var px: float = absf(_player_ref.global_position.x)
				var py: float = _player_ref.global_position.y
				_laser_locked = (px <= LASER_DODGE_X and py <= LASER_DODGE_Y)
			if _state_timer <= 0.0:
				_arm_hit_done = false
				_enter_state(BossState.ARM_SWING_DIVE, ARM_SWING_DUR)
				is_telegraphing = true
				is_parryable = true
				attack_weight = &"heavy"
				arm_swings_done += 1
				if audio_chime != null:
					audio_chime.play_whip_slash()
		BossState.ARM_SWING_DIVE:
			if not _arm_hit_done and _state_timer <= ARM_SWING_DUR * 0.55:
				_arm_hit_done = true
				_check_arm_hit_player()
			if _state_timer <= 0.0:
				is_telegraphing = false
				is_parryable = false
				attack_weight = &"light"
				_enter_state(BossState.IDLE_PULSE, IDLE_DUR_P1 if phase == 1 else IDLE_DUR_P2)
		BossState.ARM_RECOIL:
			is_telegraphing = false
			is_parryable = false
			if _state_timer <= 0.0:
				_enter_state(BossState.IDLE_PULSE, 0.70 if phase == 1 else 0.52)
		BossState.OVERLOAD_ORB_LOB:
			_orb_phase_elapsed += delta
			if _orbs_fired_this_state == 0 and _orb_phase_elapsed >= ORB_FIRE_1_AT:
				_orbs_fired_this_state = 1
				_fire_overload_orb(0.0, -0.14 if phase == 2 else 0.0)
			elif phase == 2 and _orbs_fired_this_state == 1 and _orb_phase_elapsed >= ORB_FIRE_2_AT:
				_orbs_fired_this_state = 2
				_fire_overload_orb(0.45, 0.14)
			if _state_timer <= 0.0:
				_enter_state(BossState.IDLE_PULSE, IDLE_DUR_P1 if phase == 1 else IDLE_DUR_P2)
		BossState.GROUND_ARC_SWEEP:
			if not _arc_warn_emitted_this_state:
				_arc_warn_emitted_this_state = true
				ground_arc_telegraph_requested.emit(-1.0, ARC_WARN_DUR)
				ground_arc_telegraph_requested.emit(1.0, ARC_WARN_DUR)
			if not _arc_fired_this_state and _state_timer <= ARC_WINDUP_DUR - ARC_WARN_DUR:
				_arc_fired_this_state = true
				_emit_ground_arc_pair()
			if _state_timer <= 0.0:
				_enter_state(BossState.IDLE_PULSE, IDLE_DUR_P1 if phase == 1 else IDLE_DUR_P2)
		BossState.PHASE_TRANSITION:
			if _state_timer <= 0.0:
				_enter_state(BossState.IDLE_PULSE, 0.65)

	_update_visuals(delta)


func _trigger_next_move() -> void:
	var cycle: Array[StringName] = MOVE_CYCLE_P2 if phase == 2 else MOVE_CYCLE_P1
	var move: StringName = cycle[_next_move_idx % cycle.size()]
	_next_move_idx += 1
	match move:
		&"RING_CHARGE_CAST":
			start_ring_charge_cast()
		&"ARM_SWING_DIVE":
			var side: float = -1.0
			if _player_ref != null and is_instance_valid(_player_ref) and _player_ref.global_position.x > 0.0:
				side = 1.0
			start_arm_swing_dive(side)
		&"OVERLOAD_ORB_LOB":
			_orb_phase_elapsed = 0.0
			_orbs_fired_this_state = 0
			_enter_state(BossState.OVERLOAD_ORB_LOB, ORB_WINDUP_P2_DUR if phase == 2 else ORB_WINDUP_P1_DUR)
		&"GROUND_ARC_SWEEP":
			_arc_fired_this_state = false
			_arc_warn_emitted_this_state = false
			_enter_state(BossState.GROUND_ARC_SWEEP, ARC_WINDUP_DUR)


func _finish_ring_charge_lightning() -> void:
	room_lightnings_fired += 1
	cast_elapsed = 0.0
	cast_progress = 0.0
	_p2_concurrent_warn_fired = false
	_p2_concurrent_arc_fired = false
	_set_sky_warning(false)
	ground_arc_telegraph_cancelled.emit()
	room_lightning_fired.emit()
	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()
	camera_shake_requested.emit(0.42, 0.30)
	_spawn_popup("全屋落雷!!", Color(1.0, 0.30, 0.22))
	if _player_ref != null and is_instance_valid(_player_ref) and _player_ref.has_method("take_damage"):
		var away_dir: float = -1.0 if _player_ref.global_position.x < 0.0 else 1.0
		_player_ref.call("take_damage", 1, Vector3(away_dir, 0.45, 0.0), &"room_lightning")
	_enter_state(BossState.IDLE_PULSE, 1.05 if phase == 1 else 0.78)


func _check_arm_hit_player() -> void:
	if _player_ref == null or not is_instance_valid(_player_ref):
		return
	var px: float = _player_ref.global_position.x
	var py: float = _player_ref.global_position.y
	if signf(px) == swing_side or absf(px) <= 1.2:
		if absf(px) <= SWING_REACH_X and py <= SWING_REACH_Y:
			if _player_ref.has_method("take_damage"):
				_player_ref.call("take_damage", 1, Vector3(swing_side, 0.35, 0.0), &"pendulum_arm")


func _fire_overload_orb(y_offset: float, angle_offset_rad: float = 0.0) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var proj := EnemyProjectile.new()
	proj.name = "OverloadOrb"
	proj.can_parry = true
	proj.can_swallow = true
	proj.owner_enemy = self

	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.38
	col.shape = sph
	proj.add_child(col)

	var orb := MeshInstance3D.new()
	orb.name = "OrbMesh"
	var mesh := SphereMesh.new()
	mesh.radius = 0.38
	mesh.height = 0.76
	orb.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.98, 0.56, 0.16)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.46, 0.12)
	mat.emission_energy_multiplier = 2.8
	orb.set_surface_override_material(0, mat)
	proj.add_child(orb)

	parent_node.add_child(proj)
	var spawn_pos := Vector3(0.0, 3.6 + y_offset, 0.0)
	proj.global_position = spawn_pos

	var target_pos := Vector3(-7.0, 1.35, 0.0)
	if _player_ref != null and is_instance_valid(_player_ref):
		target_pos = Vector3(_player_ref.global_position.x, clampf(_player_ref.global_position.y, 1.0, 7.5), 0.0)
	var dir: Vector3 = target_pos - spawn_pos
	dir.z = 0.0
	if dir.length_squared() < 0.04:
		dir = Vector3.LEFT
	var base_dir: Vector3 = dir.normalized()
	if absf(angle_offset_rad) > 0.001:
		var cs: float = cos(angle_offset_rad)
		var sn: float = sin(angle_offset_rad)
		base_dir = Vector3(base_dir.x * cs - base_dir.y * sn, base_dir.x * sn + base_dir.y * cs, 0.0).normalized()
	var spd: float = 8.4 if phase == 1 else 10.0
	proj.velocity = base_dir * spd
	orbs_fired += 1
	if audio_chime != null:
		audio_chime.play_flipper_snap()
	projectile_spawned.emit(proj)


func _emit_ground_arc_pair() -> void:
	ground_arcs_fired += 1
	if audio_chime != null:
		audio_chime.play_iron_clang()
	ground_arc_spawned.emit(-1.0)
	ground_arc_spawned.emit(1.0)


func _enter_phase_2() -> void:
	phase = 2
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	cast_elapsed = 0.0
	cast_progress = 0.0
	_p2_concurrent_warn_fired = false
	_p2_concurrent_arc_fired = false
	_set_sky_warning(false)
	ground_arc_telegraph_cancelled.emit()
	_next_move_idx = 0
	_apply_phase_visuals()
	_enter_state(BossState.PHASE_TRANSITION, 1.0)
	_spawn_popup("P2 双环并发!", Color(1.0, 0.36, 0.18))
	phase_changed.emit(phase)
	boss_feedback.emit("半血硬锁 51 HP！P2 开启：读条先亮预警再放扫地电弧！", Color(1.0, 0.44, 0.24))


func _trigger_defeat() -> void:
	is_defeated = true
	permanently_defeated = true
	is_collapsed = false
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	cast_elapsed = 0.0
	cast_progress = 0.0
	stun_timer = 0.0
	_set_sky_warning(false)
	ground_arc_telegraph_cancelled.emit()
	state = BossState.DEFEATED
	if _orb_charge_mesh != null:
		_orb_charge_mesh.visible = false
	if _swing_zone_strip != null:
		_swing_zone_strip.visible = false
	if _laser_line != null:
		_laser_line.visible = false
	if _lantern_mat != null:
		_lantern_mat.albedo_color = Color(0.32, 0.96, 0.72)
		_lantern_mat.emission = Color(0.28, 0.98, 0.68)
		_lantern_mat.emission_energy_multiplier = 2.4
	if _crown_light != null:
		_crown_light.light_color = Color(0.36, 0.98, 0.74)
		_crown_light.light_energy = 2.4
	if _sundial_halo != null:
		_sundial_halo.visible = true
	if _status_label != null:
		_status_label.text = "✓ 日晷灯安息 · 永久通电"
		_status_label.modulate = Color(0.42, 0.98, 0.74)
		_status_label.visible = true
	if audio_chime != null:
		audio_chime.play_save_bell()
	defeated_signal.emit()


func force_retry_reset() -> void:
	hp = MAX_HP
	max_hp = MAX_HP
	phase = 1
	is_defeated = false
	permanently_defeated = false
	is_grabbed = false
	is_flung = false
	is_collapsed = false
	stun_timer = 0.0
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	cast_elapsed = 0.0
	cast_duration = CAST_DURATION
	cast_progress = 0.0
	charge_speed_mult = 1.0
	last_damage_dealt = 0
	room_lightnings_fired = 0
	orbs_fired = 0
	ground_arcs_fired = 0
	arm_swings_done = 0
	arm_deflects_taken = 0
	pylon_boosts_received = 0
	casts_interrupted = 0
	_next_move_idx = 0
	_hurt_cooldown = 0.0
	_hurt_flash_timer = 0.0
	_orb_phase_elapsed = 0.0
	_orbs_fired_this_state = 0
	_arc_fired_this_state = false
	_arc_warn_emitted_this_state = false
	_p2_concurrent_warn_fired = false
	_p2_concurrent_arc_fired = false
	_set_sky_warning(false)
	ground_arc_telegraph_cancelled.emit()
	_arm_hit_done = false
	_arm_jolt_timer = 0.0
	_cascade_flare_timer = 0.0
	_skirt_ripple_timer = -1.0
	_rings_reverse_timer = 0.0
	_laser_locked = true
	global_position = Vector3(0.0, 0.0, 0.0)
	velocity = Vector3.ZERO
	if _sundial_halo != null:
		_sundial_halo.visible = false
	if _laser_line != null:
		_laser_line.visible = false
	if _swing_zone_strip != null:
		_swing_zone_strip.visible = false
	if _orb_charge_mesh != null:
		_orb_charge_mesh.visible = false
	if _status_label != null:
		_status_label.visible = false
	_apply_phase_visuals()
	_enter_state(BossState.IDLE_PULSE, IDLE_DUR_P1)
	hp_changed.emit(hp, max_hp, phase)


func _enter_state(new_state: BossState, duration: float) -> void:
	state = new_state
	_state_timer = duration
	if new_state != BossState.ARM_WINDUP and new_state != BossState.ARM_SWING_DIVE:
		is_telegraphing = false
		is_parryable = false
		attack_weight = &"light"


func _apply_phase_visuals() -> void:
	if _porcelain_mat != null:
		_porcelain_mat.albedo_color = Color(0.70, 0.86, 0.84) if phase == 1 else Color(0.64, 0.80, 0.82)
	if _lantern_mat != null and not is_defeated:
		_lantern_mat.albedo_color = Color(1.0, 0.62, 0.18) if phase == 1 else Color(1.0, 0.28, 0.14)
		_lantern_mat.emission = Color(1.0, 0.54, 0.14) if phase == 1 else Color(1.0, 0.22, 0.10)
		_lantern_mat.emission_energy_multiplier = 2.8 if phase == 1 else 3.6
	if _crown_light != null and not is_defeated:
		_crown_light.light_color = Color(1.0, 0.56, 0.20) if phase == 1 else Color(1.0, 0.30, 0.16)


func _update_visuals(delta: float) -> void:
	# 青瓷受击与连爆辉光
	if _porcelain_mat != null:
		if _cascade_flare_timer > 0.0:
			_porcelain_mat.emission = Color(0.45, 0.98, 1.0)
			_porcelain_mat.emission_energy_multiplier = 2.2
		elif _hurt_flash_timer > 0.0:
			_porcelain_mat.emission = Color(1.0, 0.94, 0.72)
			_porcelain_mat.emission_energy_multiplier = 1.6
		elif is_defeated:
			_porcelain_mat.emission = Color(0.24, 0.86, 0.62)
			_porcelain_mat.emission_energy_multiplier = 0.75
		else:
			_porcelain_mat.emission = Color(0.18, 0.42, 0.40)
			_porcelain_mat.emission_energy_multiplier = 0.22

	# 5 层青瓷裙自下而上波纹闪亮（连爆 / 剪闸打击反馈！）
	for s_i in range(_skirt_mats.size()):
		var sm := _skirt_mats[s_i]
		var wave_hit: bool = _skirt_ripple_timer >= 0.0 and absf(_skirt_ripple_timer - float(s_i) * 0.08) < 0.14
		if wave_hit:
			sm.emission = Color(0.56, 1.0, 1.0)
			sm.emission_energy_multiplier = 3.2
		elif is_defeated:
			sm.emission = Color(0.24, 0.86, 0.62)
			sm.emission_energy_multiplier = 0.72
		elif _hurt_flash_timer > 0.0:
			sm.emission = Color(1.0, 0.94, 0.72)
			sm.emission_energy_multiplier = 1.4
		else:
			sm.emission = Color(0.18, 0.42, 0.40)
			sm.emission_energy_multiplier = 0.22

	# 3 道赤金腰环（读条时逐层炽亮膨胀！被剪闸/连爆打断时短暂逆旋）
	var rot_sign: float = -3.8 if _rings_reverse_timer > 0.0 else 1.0
	for i in range(_waist_rings.size()):
		var ring := _waist_rings[i]
		var rmat := _waist_ring_mats[i]
		if is_defeated:
			rmat.albedo_color = Color(0.32, 0.92, 0.68)
			rmat.emission = Color(0.28, 0.96, 0.68)
			rmat.emission_energy_multiplier = 0.95
			ring.scale = Vector3.ONE
			ring.rotation.y += delta * 0.4
		elif state == BossState.OPENING_DEMO:
			var demo_p: float = 1.0 + 0.09 * sin(_anim_time * 14.0 + float(i))
			ring.scale = Vector3(demo_p, 1.0, demo_p)
			rmat.albedo_color = Color(0.52, 0.94, 1.0)
			rmat.emission = Color(0.36, 0.92, 1.0)
			rmat.emission_energy_multiplier = 2.4
			ring.rotation.y += delta * 2.2
		elif state == BossState.RING_CHARGE_CAST:
			var lit: bool = cast_progress >= float(i) * 0.30
			var pulse: float = 1.0 + 0.14 * sin(_anim_time * (12.0 + cast_progress * 18.0) + float(i))
			ring.scale = Vector3(pulse * (1.0 + cast_progress * 0.22), 1.0, pulse * (1.0 + cast_progress * 0.22))
			rmat.albedo_color = Color(1.0, 0.92, 0.56) if lit else Color(1.0, 0.36, 0.16)
			rmat.emission = Color(1.0, 0.52, 0.14) if lit else Color(0.85, 0.22, 0.12)
			rmat.emission_energy_multiplier = 3.8 if lit else 1.4
			ring.rotation.y += delta * (1.8 + cast_progress * 4.5) * rot_sign
		else:
			var idle_pulse: float = 1.0 + 0.04 * sin(_anim_time * 3.2 + float(i))
			ring.scale = Vector3(idle_pulse, 1.0, idle_pulse)
			rmat.albedo_color = Color(0.42, 0.96, 1.0) if _rings_reverse_timer > 0.0 else (Color(1.0, 0.42, 0.18) if phase == 1 else Color(1.0, 0.28, 0.14))
			rmat.emission = Color(0.38, 0.96, 1.0) if _rings_reverse_timer > 0.0 else Color(1.0, 0.34, 0.12)
			rmat.emission_energy_multiplier = 2.8 if _rings_reverse_timer > 0.0 else (1.4 + (charge_speed_mult - 1.0) * 1.6)
			ring.rotation.y += delta * (0.9 * charge_speed_mult) * rot_sign

	# T 字横臂与双白瓷摆锤球动画（击败后水平安息化作日晷指针；受剪闸震撼时剧烈颤抖）
	if _cross_arm_pivot != null:
		var target_arm_rot: float = 0.0
		var left_rod_rot: float = sin(_anim_time * 1.4) * 0.08
		var right_rod_rot: float = -sin(_anim_time * 1.4) * 0.08
		if is_defeated:
			target_arm_rot = 0.0
			left_rod_rot = 0.0
			right_rod_rot = 0.0
		elif _arm_jolt_timer > 0.0:
			target_arm_rot = sin(_anim_time * 58.0) * 0.16 * (_arm_jolt_timer / 0.45)
			left_rod_rot = sin(_anim_time * 44.0) * 0.22
			right_rod_rot = -sin(_anim_time * 44.0) * 0.22
		elif state == BossState.ARM_WINDUP:
			target_arm_rot = -swing_side * 0.34
			if swing_side < 0.0:
				left_rod_rot = -0.62
			else:
				right_rod_rot = 0.62
		elif state == BossState.ARM_SWING_DIVE:
			target_arm_rot = swing_side * 0.40
			if swing_side < 0.0:
				left_rod_rot = 0.58
			else:
				right_rod_rot = -0.58
		elif state == BossState.ARM_RECOIL:
			target_arm_rot = -swing_side * 0.22
		elif state == BossState.RING_CHARGE_CAST:
			target_arm_rot = sin(_anim_time * 7.5) * 0.06
		_cross_arm_pivot.rotation.z = lerpf(_cross_arm_pivot.rotation.z, target_arm_rot, minf(1.0, delta * 9.0))
		if _ball_left_rod != null:
			_ball_left_rod.rotation.z = lerpf(_ball_left_rod.rotation.z, left_rod_rot, minf(1.0, delta * 11.0))
		if _ball_right_rod != null:
			_ball_right_rod.rotation.z = lerpf(_ball_right_rod.rotation.z, right_rod_rot, minf(1.0, delta * 11.0))

	# 活跃摆锤球预警发光（一眼分清左右哪颗球要砸下来）
	var arm_active: bool = (state == BossState.ARM_WINDUP or state == BossState.ARM_SWING_DIVE) and not is_defeated
	for side_pair in [[_ball_left_mat, -1.0], [_ball_right_mat, 1.0]]:
		var bmat := side_pair[0] as StandardMaterial3D
		if bmat == null:
			continue
		var is_hot: bool = arm_active and signf(float(side_pair[1])) == signf(swing_side)
		if is_hot:
			bmat.albedo_color = Color(1.0, 0.72, 0.56)
			bmat.emission = Color(1.0, 0.26, 0.14)
			bmat.emission_energy_multiplier = 2.6 + 0.9 * sin(_anim_time * 28.0)
		else:
			bmat.albedo_color = Color(0.95, 0.96, 0.95)
			bmat.emission = Color(0.78, 0.90, 0.92)
			bmat.emission_energy_multiplier = 0.28

	# 过载电球蓄能核视觉预告
	if _orb_charge_mesh != null:
		var show_orb_charge: bool = (state == BossState.OVERLOAD_ORB_LOB) and not is_defeated and (
			(_orbs_fired_this_state == 0 and _orb_phase_elapsed < ORB_FIRE_1_AT)
			or (phase == 2 and _orbs_fired_this_state == 1 and _orb_phase_elapsed >= ORB_FIRE_1_AT + 0.10 and _orb_phase_elapsed < ORB_FIRE_2_AT)
		)
		_orb_charge_mesh.visible = show_orb_charge
		if show_orb_charge:
			var frac: float = clampf(_orb_phase_elapsed / ORB_FIRE_1_AT, 0.2, 1.15) if _orbs_fired_this_state == 0 else clampf((_orb_phase_elapsed - ORB_FIRE_1_AT) / (ORB_FIRE_2_AT - ORB_FIRE_1_AT), 0.2, 1.15)
			_orb_charge_mesh.position.y = 3.6 if _orbs_fired_this_state == 0 else 4.05
			_orb_charge_mesh.scale = Vector3.ONE * lerpf(0.35, 1.05, frac)

	# D-83 红色激光预警束 + 摆锤地面危险区预告带
	if _laser_line != null:
		var show_laser: bool = arm_active
		_laser_line.visible = show_laser
		if show_laser:
			var origin := Vector3(swing_side * 4.05, 2.35, 0.45)
			var target := Vector3(swing_side * 4.8, 1.0, 0.45)
			if _player_ref != null and is_instance_valid(_player_ref):
				target = Vector3(clampf(_player_ref.global_position.x, -7.5, 7.5), clampf(_player_ref.global_position.y, 0.8, 3.8), 0.45)
			var diff: Vector3 = target - origin
			var dist: float = maxf(0.4, diff.length())
			_laser_line.position = (origin + target) * 0.5
			_laser_line.rotation = Vector3(0.0, 0.0, atan2(diff.y, diff.x))
			_laser_line.scale = Vector3(dist, 1.0 + 0.35 * sin(_anim_time * 32.0), 1.0)
			if _laser_locked:
				_laser_mat.albedo_color = Color(1.0, 0.14, 0.12, 0.92)
			else:
				_laser_mat.albedo_color = Color(0.95, 0.96, 1.0, 0.36)
	if _swing_zone_strip != null:
		_swing_zone_strip.visible = arm_active
		if arm_active:
			_swing_zone_strip.position = Vector3(swing_side * 3.1, 0.10, 0.18)
			_swing_zone_mat.albedo_color.a = 0.24 + 0.18 * absf(sin(_anim_time * 18.0))

	# 击败后日晷光环轻柔呼吸
	if _sundial_halo != null and _sundial_halo.visible:
		var s: float = 1.0 + 0.06 * sin(_anim_time * 2.1)
		_sundial_halo.scale = Vector3(s, 1.0, s)

	if _status_label != null and not is_defeated:
		if state == BossState.OPENING_DEMO:
			_status_label.text = "顺铜线 → 剪亮蓝闸!"
			_status_label.modulate = Color(0.46, 0.98, 1.0)
			_status_label.visible = true
		elif state == BossState.RING_CHARGE_CAST:
			_status_label.text = "落雷预警! 快切蓝闸!" if cast_progress >= SKY_WARNING_RATIO else "聚能 %d%% · 快切蓝闸!" % int(roundf(cast_progress * 100.0))
			_status_label.modulate = Color(1.0, 0.34, 0.22) if cast_progress >= SKY_WARNING_RATIO else Color(1.0, 0.88, 0.34)
			_status_label.visible = true
		elif state == BossState.ARM_WINDUP:
			_status_label.text = "[B+LB 弹偏摆锤]" if _laser_locked else "已闪开激光范围"
			_status_label.modulate = Color(1.0, 0.30, 0.22) if _laser_locked else Color(0.84, 0.92, 0.96)
			_status_label.visible = true
		elif state == BossState.OVERLOAD_ORB_LOB:
			_status_label.text = "[单按 LB 吞电球喂暗桩]"
			_status_label.modulate = Color(1.0, 0.72, 0.26)
			_status_label.visible = true
		elif state == BossState.GROUND_ARC_SWEEP:
			_status_label.text = "跳躲地电弧! (防蹭桩加速)"
			_status_label.modulate = Color(1.0, 0.62, 0.18)
			_status_label.visible = true
		elif _cascade_flare_timer > 0.0:
			_status_label.text = "超频窗 3.5s!"
			_status_label.modulate = Color(0.40, 0.98, 1.0)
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
	lbl.outline_size = 7
	lbl.outline_modulate = Color(0.04, 0.06, 0.10, 0.95)
	lbl.modulate = color
	if _sys_font != null:
		lbl.font = _sys_font
	lbl.top_level = true
	parent_node.add_child(lbl)
	lbl.global_position = Vector3(global_position.x, 7.6, 0.9)
	var tw := lbl.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 1.1, 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.85).set_delay(0.25)
	tw.chain().tween_callback(lbl.queue_free)
