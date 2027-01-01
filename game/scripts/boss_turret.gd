class_name BossTurret
extends CharacterBody3D

## C-03 / 07「衡冠龙门机」（双轨炮台 Boss · 1.0g 精密龙门校准坞）
## 独立工业人设（严禁继承 TestEnemy）：
## - 四足圆穹瓷白 × 黄铜炮台，稳坐于地板 4 个黄铜校准卡位槽（-9, -3, +3, +9）
## - 头顶斜悬黄铜十字游标瞄准冠，胸腔内嵌白瓷护盾瓣与可敞开弱点核
## - 总血量 104 HP = 52 (P1) + 52 (P2)，P1 跨半血硬锁 52 HP 转阶段！
## - 核心破防节奏：受改写机偶命中绝不晕倒，立刻敞核进入 4.0s RAGE_OVERCLOCK 狂暴反扑！
##   期间在卡位槽间疾滑发射交叉校准光束，同时弱点核吃 X/J 3 HP/刀，并释放回收脉冲夺回慢速友方机偶。
## - 温柔谢幕：穹顶降为暖黄工作台灯，游标冠前倾鞠躬熄灯。

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal phase_changed(new_phase: int)
signal spawn_drone_requested(kind: StringName, socket_idx: int)
signal orb_spawned(proj: EnemyProjectile)
signal reclaim_pulse_requested(origin: Vector3)
signal socket_changed(new_socket_idx: int)
signal rage_state_changed(active: bool, time_left: float)
signal boss_feedback(message: String, accent_color: Color)
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)
signal defeated_signal

enum BossState {
	DORMANT,
	IDLE_DOCKED,
	SLIDE_SOCKET,
	TELEGRAPH_RAIL,
	TELEGRAPH_SAW,
	TELEGRAPH_HOPPER,
	FIRE_LOCATOR_ORB,
	RAGE_OVERCLOCK,
	PHASE_TRANSITION,
	DEFEATED,
}

const MAX_HP: int = 104
const PHASE_2_THRESHOLD: int = 52
const SOCKET_XS: Array[float] = [-9.0, -3.0, 3.0, 9.0]
const DEFAULT_SOCKET_IDX: int = 2
const HIT_CENTER_OFFSET_Y: float = 1.95
const HIT_HALF_EXTENTS := Vector2(1.65, 1.95)

const WHIP_SHIELD_DMG: int = 2
const WHIP_RAGE_CORE_DMG: int = 3
const IRON_BALL_SHIELD_DMG: int = 2
const IRON_BALL_RAGE_DMG: int = 3
const SWALLOW_DIRECT_DMG: int = 4
const DEFLECT_GLANCE_DMG: int = 5
const HIJACK_RAIL_SAW_DMG: int = 12
const HIJACK_HOPPER_DMG: int = 14
const CROSS_HIT_DMG: int = 20

const RAGE_DURATION: float = 4.0
const RAGE_SLIDE_SPEED_P1: float = 11.5
const RAGE_SLIDE_SPEED_P2: float = 14.0
const NORMAL_SLIDE_SPEED: float = 9.0
const BEAM_TELEGRAPH_DUR: float = 0.50
const BEAM_ACTIVE_DUR: float = 0.34
const BEAM_COOLDOWN_P1: float = 1.05
const BEAM_COOLDOWN_P2: float = 0.85

const IDLE_DUR_P1: float = 0.90
const IDLE_DUR_P2: float = 0.65
const TELEGRAPH_RAIL_DUR: float = 0.68
const TELEGRAPH_SAW_DUR: float = 0.72
const TELEGRAPH_HOPPER_DUR: float = 0.62
const ORB_WINDUP_DUR: float = 0.48
const ORB_SPEED_P1: float = 7.6
const ORB_SPEED_P2: float = 9.0

const MOVE_CYCLE_P1: Array[StringName] = [
	&"RAIL",
	&"SAW",
	&"ORB",
	&"HOPPER",
	&"SLIDE",
	&"RAIL",
	&"SAW",
]
const MOVE_CYCLE_P2: Array[StringName] = [
	&"SAW",
	&"RAIL",
	&"HOPPER",
	&"ORB",
	&"SLIDE",
	&"RAIL",
	&"HOPPER",
]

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

# 衡冠龙门机专属状态（供控制器与冒烟测试校验）
var state: BossState = BossState.DORMANT
var socket_idx: int = DEFAULT_SOCKET_IDX
var target_socket_idx: int = DEFAULT_SOCKET_IDX
var core_exposed: bool = false
var rage_timer: float = 0.0
var rage_count: int = 0
var reclaim_pulses_emitted: int = 0
var last_damage_dealt: int = 0
var cross_hits_taken: int = 0
var hijack_hits_taken: int = 0
var deflect_hits_taken: int = 0
var whip_shield_hits: int = 0
var whip_core_hits: int = 0
var orbs_fired: int = 0

var _player_ref: Node3D = null
var _incoming_friendly_cb: Callable = Callable()
var _facing: float = -1.0
var _state_timer: float = 0.0
var _next_move_idx: int = 0
var _hurt_cooldown: float = 0.0
var _hurt_flash_timer: float = 0.0
var _orb_fired_in_state: bool = false
var _drone_spawned_in_state: bool = false
var _reclaim_stage: int = 0
var _beam_cycle_timer: float = 0.35
var _beam_phase: int = 0 # 0=cooldown, 1=telegraph, 2=active
var _beam_phase_timer: float = 0.0
var _beam_angle_offset: float = 0.0
var _beam_hit_player_cd: float = 0.0
var _rage_slide_pause: float = 0.0
var _anim_time: float = 0.0

# 视觉部件
var _visual_root: Node3D
var _body_pivot: Node3D
var _crown_pivot: Node3D
var _shield_petals: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _porcelain_mat: StandardMaterial3D
var _brass_mat: StandardMaterial3D
var _dark_steel_mat: StandardMaterial3D
var _core_mat: StandardMaterial3D
var _crown_mat: StandardMaterial3D
var _core_mesh: MeshInstance3D
var _core_glow_light: OmniLight3D
var _cross_beams: Array[MeshInstance3D] = []
var _cross_beam_mats: Array[StandardMaterial3D] = []
var _status_label: Label3D
var _sys_font: SystemFont


func _ready() -> void:
	add_to_group(&"enemies")
	add_to_group(&"bosses")
	axis_lock_linear_z = true
	floor_max_angle = deg_to_rad(50.0)
	socket_idx = DEFAULT_SOCKET_IDX
	target_socket_idx = DEFAULT_SOCKET_IDX
	global_position = Vector3(SOCKET_XS[socket_idx], 0.0, 0.0)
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
	col.name = "BodyCollider"
	var box := BoxShape3D.new()
	box.size = Vector3(2.9, 3.6, 2.2)
	col.shape = box
	col.position = Vector3(0.0, 1.85, 0.0)
	add_child(col)
	collision_mask = 1


## 搭建四足圆穹瓷白 × 黄铜「衡冠龙门机」（斜悬黄铜十字游标冠 + 可敞开白瓷盾瓣 + 发光弱点核）
func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	_visual_root.add_child(_body_pivot)

	_porcelain_mat = StandardMaterial3D.new()
	_porcelain_mat.albedo_color = Color(0.94, 0.92, 0.88)
	_porcelain_mat.roughness = 0.28
	_porcelain_mat.metallic = 0.10

	_brass_mat = StandardMaterial3D.new()
	_brass_mat.albedo_color = Color(0.86, 0.66, 0.26)
	_brass_mat.metallic = 0.84
	_brass_mat.roughness = 0.26

	_dark_steel_mat = StandardMaterial3D.new()
	_dark_steel_mat.albedo_color = Color(0.19, 0.21, 0.25)
	_dark_steel_mat.metallic = 0.72
	_dark_steel_mat.roughness = 0.40

	_core_mat = StandardMaterial3D.new()
	_core_mat.albedo_color = Color(1.0, 0.78, 0.30)
	_core_mat.emission_enabled = true
	_core_mat.emission = Color(1.0, 0.72, 0.22)
	_core_mat.emission_energy_multiplier = 1.65

	_crown_mat = StandardMaterial3D.new()
	_crown_mat.albedo_color = Color(0.95, 0.76, 0.30)
	_crown_mat.metallic = 0.88
	_crown_mat.roughness = 0.20
	_crown_mat.emission_enabled = true
	_crown_mat.emission = Color(0.95, 0.70, 0.20)
	_crown_mat.emission_energy_multiplier = 0.35

	# 四足黄铜校准支架（卡扣在黄铜地槽内）
	_legs.clear()
	var leg_angles: Array[float] = [deg_to_rad(38.0), deg_to_rad(142.0), deg_to_rad(218.0), deg_to_rad(322.0)]
	var upper_m := BoxMesh.new()
	upper_m.size = Vector3(0.32, 1.35, 0.34)
	var foot_m := CylinderMesh.new()
	foot_m.top_radius = 0.24
	foot_m.bottom_radius = 0.32
	foot_m.height = 0.24
	for ang in leg_angles:
		var leg := Node3D.new()
		var dir_x: float = cos(ang)
		var dir_z: float = sin(ang)
		leg.position = Vector3(dir_x * 1.15, 0.92, dir_z * 0.68)
		var strut := MeshInstance3D.new()
		strut.mesh = upper_m
		strut.position = Vector3(dir_x * 0.22, -0.30, dir_z * 0.14)
		strut.rotation = Vector3(dir_z * 0.28, 0.0, -dir_x * 0.36)
		strut.set_surface_override_material(0, _brass_mat)
		leg.add_child(strut)
		var pad := MeshInstance3D.new()
		pad.mesh = foot_m
		pad.position = Vector3(dir_x * 0.42, -0.82, dir_z * 0.26)
		pad.set_surface_override_material(0, _dark_steel_mat)
		leg.add_child(pad)
		_body_pivot.add_child(leg)
		_legs.append(leg)

	# 底座黄铜转盘环
	var base_ring := MeshInstance3D.new()
	var brm := CylinderMesh.new()
	brm.top_radius = 1.28
	brm.bottom_radius = 1.54
	brm.height = 0.44
	brm.radial_segments = 24
	base_ring.mesh = brm
	base_ring.position = Vector3(0.0, 1.05, 0.0)
	base_ring.set_surface_override_material(0, _dark_steel_mat)
	_body_pivot.add_child(base_ring)

	var base_trim := MeshInstance3D.new()
	var btm := TorusMesh.new()
	btm.inner_radius = 1.20
	btm.outer_radius = 1.40
	btm.rings = 28
	btm.ring_segments = 10
	base_trim.mesh = btm
	base_trim.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	base_trim.position = Vector3(0.0, 1.26, 0.0)
	base_trim.set_surface_override_material(0, _brass_mat)
	_body_pivot.add_child(base_trim)

	# 胸腔内嵌发光弱点核（平时被白瓷护盾瓣合拢遮蔽，RAGE_OVERCLOCK 敞开吃 3 HP/刀！）
	_core_mesh = MeshInstance3D.new()
	var cm := SphereMesh.new()
	cm.radius = 0.72
	cm.height = 1.44
	cm.radial_segments = 24
	cm.rings = 16
	_core_mesh.mesh = cm
	_core_mesh.position = Vector3(0.0, 2.02, 0.0)
	_core_mesh.set_surface_override_material(0, _core_mat)
	_body_pivot.add_child(_core_mesh)

	_core_glow_light = OmniLight3D.new()
	_core_glow_light.position = Vector3(0.0, 2.02, 0.85)
	_core_glow_light.light_color = Color(1.0, 0.78, 0.30)
	_core_glow_light.light_energy = 1.1
	_core_glow_light.omni_range = 6.5
	_body_pivot.add_child(_core_glow_light)

	# 4 片圆穹白瓷护盾瓣（RAGE 时向外翻开暴露核心！）
	_shield_petals.clear()
	var petal_m := BoxMesh.new()
	petal_m.size = Vector3(1.12, 1.45, 0.32)
	for i in range(4):
		var petal_pivot := Node3D.new()
		var yaw: float = float(i) * PI * 0.5
		petal_pivot.rotation = Vector3(0.0, yaw, 0.0)
		petal_pivot.position = Vector3(0.0, 1.55, 0.0)
		var petal := MeshInstance3D.new()
		petal.mesh = petal_m
		petal.position = Vector3(0.0, 0.52, 0.92)
		petal.rotation = Vector3(-0.14, 0.0, 0.0)
		petal.set_surface_override_material(0, _porcelain_mat)
		petal_pivot.add_child(petal)
		var stripe := MeshInstance3D.new()
		var stm := BoxMesh.new()
		stm.size = Vector3(0.24, 1.40, 0.36)
		stripe.mesh = stm
		stripe.position = Vector3(0.0, 0.52, 0.94)
		stripe.rotation = Vector3(-0.14, 0.0, 0.0)
		stripe.set_surface_override_material(0, _brass_mat)
		petal_pivot.add_child(stripe)
		_body_pivot.add_child(petal_pivot)
		_shield_petals.append(petal_pivot)

	# 顶部圆穹瓷盖
	var dome := MeshInstance3D.new()
	var dm := SphereMesh.new()
	dm.radius = 1.05
	dm.height = 1.05
	dm.radial_segments = 24
	dm.rings = 12
	dome.mesh = dm
	dome.position = Vector3(0.0, 2.75, 0.0)
	dome.scale = Vector3(1.06, 0.72, 1.06)
	dome.set_surface_override_material(0, _porcelain_mat)
	_body_pivot.add_child(dome)

	# 左右定位钢珠发射耳（黄铜短炮筒）
	var ear_m := CylinderMesh.new()
	ear_m.top_radius = 0.22
	ear_m.bottom_radius = 0.28
	ear_m.height = 0.72
	for sx in [-1.0, 1.0]:
		var ear := MeshInstance3D.new()
		ear.mesh = ear_m
		ear.rotation = Vector3(0.0, 0.0, PI * 0.5)
		ear.position = Vector3(sx * 1.42, 2.22, 0.22)
		ear.set_surface_override_material(0, _brass_mat)
		_body_pivot.add_child(ear)

	# 头顶斜悬黄铜十字游标瞄准冠（衡冠龙门机招牌剪影）
	_crown_pivot = Node3D.new()
	_crown_pivot.name = "CrosshairCrown"
	_crown_pivot.position = Vector3(0.0, 3.75, 0.0)
	_crown_pivot.rotation = Vector3(0.08, 0.0, -0.22)
	_body_pivot.add_child(_crown_pivot)

	var outer_ring := MeshInstance3D.new()
	var orm := TorusMesh.new()
	orm.inner_radius = 0.78
	orm.outer_radius = 0.96
	orm.rings = 32
	orm.ring_segments = 10
	outer_ring.mesh = orm
	outer_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	outer_ring.set_surface_override_material(0, _crown_mat)
	_crown_pivot.add_child(outer_ring)

	var inner_ring := MeshInstance3D.new()
	var irm := TorusMesh.new()
	irm.inner_radius = 0.34
	irm.outer_radius = 0.44
	irm.rings = 24
	irm.ring_segments = 8
	inner_ring.mesh = irm
	inner_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	inner_ring.set_surface_override_material(0, _crown_mat)
	_crown_pivot.add_child(inner_ring)

	var cross_bar_h := MeshInstance3D.new()
	var cbh := BoxMesh.new()
	cbh.size = Vector3(2.38, 0.14, 0.14)
	cross_bar_h.mesh = cbh
	cross_bar_h.set_surface_override_material(0, _crown_mat)
	_crown_pivot.add_child(cross_bar_h)

	var cross_bar_v := MeshInstance3D.new()
	var cbv := BoxMesh.new()
	cbv.size = Vector3(0.14, 0.14, 2.38)
	cross_bar_v.mesh = cbv
	cross_bar_v.set_surface_override_material(0, _crown_mat)
	_crown_pivot.add_child(cross_bar_v)

	# 狂暴反扑交叉校准光束（严格最多 2 条交叉光束！）
	_cross_beams.clear()
	_cross_beam_mats.clear()
	for i in range(2):
		var bmat := StandardMaterial3D.new()
		bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bmat.albedo_color = Color(1.0, 0.32, 0.16, 0.35)
		var beam := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(38.0, 0.24, 0.12)
		beam.mesh = bm
		beam.position = Vector3(0.0, 2.02, 0.35)
		beam.set_surface_override_material(0, bmat)
		beam.visible = false
		_visual_root.add_child(beam)
		_cross_beams.append(beam)
		_cross_beam_mats.append(bmat)

	# 头顶短状态提示（仅在狂暴敞核 / 谢幕时显现）
	_status_label = Label3D.new()
	_status_label.position = Vector3(0.0, 4.95, 0.45)
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.no_depth_test = true
	_status_label.font_size = 34
	_status_label.pixel_size = 0.011
	_status_label.outline_size = 7
	_status_label.outline_modulate = Color(0.04, 0.06, 0.10, 0.95)
	_status_label.visible = false
	if _sys_font != null:
		_status_label.font = _sys_font
	add_child(_status_label)


func set_player_ref(player_node: Node3D) -> void:
	_player_ref = player_node


func set_incoming_friendly_checker(cb: Callable) -> void:
	_incoming_friendly_cb = cb


func wake_up() -> void:
	if is_defeated or state != BossState.DORMANT:
		return
	_enter_state(BossState.IDLE_DOCKED, 0.45)
	hp_changed.emit(hp, max_hp, phase)
	socket_changed.emit(socket_idx)


func force_socket(idx: int) -> void:
	socket_idx = clampi(idx, 0, SOCKET_XS.size() - 1)
	target_socket_idx = socket_idx
	global_position = Vector3(SOCKET_XS[socket_idx], 0.0, 0.0)
	socket_changed.emit(socket_idx)


func is_rage_active() -> bool:
	return state == BossState.RAGE_OVERCLOCK and not is_defeated


func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, HIT_CENTER_OFFSET_Y, 0.0)


func get_hit_half_extents() -> Vector2:
	return HIT_HALF_EXTENTS


func get_attack_weight() -> StringName:
	return attack_weight


func allows_safe_bounce() -> bool:
	return true


func get_heavy_impact_response() -> Dictionary:
	return {"preserve_vx": false, "bounce_vy": 6.5, "grant_overcharge": true}


func get_state_display_text() -> String:
	match state:
		BossState.DORMANT:
			return "炮台待机中"
		BossState.IDLE_DOCKED:
			return "停在 #%d 槽（护盾很硬 X/J 只扣 2 · 敲 [Y] 策反机偶砸 12~20！）" % (socket_idx + 1)
		BossState.SLIDE_SOCKET:
			return "沿轨滑向 #%d 槽（我方机偶飞来时不会滑走）" % (target_socket_idx + 1)
		BossState.TELEGRAPH_RAIL:
			return "红轨预警：横冲撞车要出来了（靠近按 [Y] 敲铃反砸 12！）"
		BossState.TELEGRAPH_SAW:
			return "青斜线预警：弹墙圆锯（弹 1 次，靠近按 [Y] 敲铃反砸 12！）"
		BossState.TELEGRAPH_HOPPER:
			return "高弧预警：跳砸铁锤（靠近按 [Y] 敲铃砸顶 14！）"
		BossState.FIRE_LOCATOR_ORB:
			return "发射蓝球：单按 [LB] 吞弹进时停 → 反吐隔空敲远铃！"
		BossState.RAGE_OVERCLOCK:
			return "敞核狂暴 %.1fs！躲红激光 · [X/J] 砍胸核 3 HP/刀！" % maxf(0.0, rage_timer)
		BossState.PHASE_TRANSITION:
			return "半血转 P2！双轨出车提速 · 回收脉冲翻倍！"
		BossState.DEFEATED:
			return "✓ 衡冠龙门机 · 暖灯鞠躬安息"
	return "运行中"


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hurt_cooldown = maxf(0.0, _hurt_cooldown - delta)
	_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	_beam_hit_player_cd = maxf(0.0, _beam_hit_player_cd - delta)
	stun_timer = maxf(0.0, stun_timer - delta)

	if is_defeated:
		_update_visuals(delta)
		return

	_face_player()
	_state_timer = maxf(0.0, _state_timer - delta)

	match state:
		BossState.DORMANT:
			velocity = Vector3.ZERO
		BossState.IDLE_DOCKED:
			velocity = Vector3.ZERO
			if _state_timer <= 0.0:
				_pick_next_move()
		BossState.SLIDE_SOCKET:
			# 严守公平规则：友方机偶飞来期间严禁滑走耍赖！
			if _has_incoming_friendly():
				velocity = Vector3.ZERO
				_enter_state(BossState.IDLE_DOCKED, 0.35)
			else:
				_tick_slide_to_socket(delta, NORMAL_SLIDE_SPEED, true)
		BossState.TELEGRAPH_RAIL:
			velocity = Vector3.ZERO
			if not _drone_spawned_in_state and _state_timer <= 0.0:
				_drone_spawned_in_state = true
				spawn_drone_requested.emit(&"rail", socket_idx)
				_enter_state(BossState.IDLE_DOCKED, IDLE_DUR_P1 if phase == 1 else IDLE_DUR_P2)
		BossState.TELEGRAPH_SAW:
			velocity = Vector3.ZERO
			if not _drone_spawned_in_state and _state_timer <= 0.0:
				_drone_spawned_in_state = true
				spawn_drone_requested.emit(&"saw", socket_idx)
				_enter_state(BossState.IDLE_DOCKED, IDLE_DUR_P1 if phase == 1 else IDLE_DUR_P2)
		BossState.TELEGRAPH_HOPPER:
			velocity = Vector3.ZERO
			if not _drone_spawned_in_state and _state_timer <= 0.0:
				_drone_spawned_in_state = true
				spawn_drone_requested.emit(&"hopper", socket_idx)
				_enter_state(BossState.IDLE_DOCKED, IDLE_DUR_P1 if phase == 1 else IDLE_DUR_P2)
		BossState.FIRE_LOCATOR_ORB:
			velocity = Vector3.ZERO
			if not _orb_fired_in_state and _state_timer <= 0.22:
				_orb_fired_in_state = true
				_fire_locator_orb()
			if _state_timer <= 0.0:
				_enter_state(BossState.IDLE_DOCKED, 0.72 if phase == 1 else 0.55)
		BossState.RAGE_OVERCLOCK:
			_tick_rage_overclock(delta)
		BossState.PHASE_TRANSITION:
			velocity = Vector3.ZERO
			if _state_timer <= 0.0:
				_enter_state(BossState.IDLE_DOCKED, 0.55)

	global_position.y = 0.0
	global_position.z = 0.0
	_update_visuals(delta)


func _has_incoming_friendly() -> bool:
	return _incoming_friendly_cb.is_valid() and bool(_incoming_friendly_cb.call())


func _pick_next_move() -> void:
	var cycle: Array[StringName] = MOVE_CYCLE_P2 if phase == 2 else MOVE_CYCLE_P1
	var move_name: StringName = cycle[_next_move_idx % cycle.size()]
	_next_move_idx += 1

	match move_name:
		&"RAIL":
			_drone_spawned_in_state = false
			_enter_state(BossState.TELEGRAPH_RAIL, TELEGRAPH_RAIL_DUR)
		&"SAW":
			_drone_spawned_in_state = false
			_enter_state(BossState.TELEGRAPH_SAW, TELEGRAPH_SAW_DUR)
		&"HOPPER":
			_drone_spawned_in_state = false
			_enter_state(BossState.TELEGRAPH_HOPPER, TELEGRAPH_HOPPER_DUR)
		&"ORB":
			_orb_fired_in_state = false
			_enter_state(BossState.FIRE_LOCATOR_ORB, ORB_WINDUP_DUR)
		&"SLIDE":
			if _has_incoming_friendly():
				_drone_spawned_in_state = false
				_enter_state(BossState.TELEGRAPH_RAIL, TELEGRAPH_RAIL_DUR)
			else:
				target_socket_idx = _pick_alternate_socket()
				_enter_state(BossState.SLIDE_SOCKET, 2.2)


func _pick_alternate_socket() -> int:
	var best_idx: int = (socket_idx + 1) % SOCKET_XS.size()
	if _player_ref != null and is_instance_valid(_player_ref):
		# 选择离玩家适中距离的新卡位槽（既不贴脸也不躲死角）
		var best_score: float = -999.0
		for i in range(SOCKET_XS.size()):
			if i == socket_idx:
				continue
			var dist: float = absf(SOCKET_XS[i] - _player_ref.global_position.x)
			var score: float = -absf(dist - 8.5)
			if score > best_score:
				best_score = score
				best_idx = i
	return best_idx


func _tick_slide_to_socket(delta: float, speed: float, return_idle: bool) -> void:
	var goal_x: float = SOCKET_XS[clampi(target_socket_idx, 0, SOCKET_XS.size() - 1)]
	var next_x: float = move_toward(global_position.x, goal_x, speed * delta)
	velocity.x = (next_x - global_position.x) / maxf(0.0001, delta)
	global_position.x = next_x
	if absf(global_position.x - goal_x) <= 0.06:
		global_position.x = goal_x
		velocity.x = 0.0
		if socket_idx != target_socket_idx:
			socket_idx = target_socket_idx
			socket_changed.emit(socket_idx)
		if return_idle:
			_enter_state(BossState.IDLE_DOCKED, IDLE_DUR_P1 if phase == 1 else IDLE_DUR_P2)


## 破盾后绝不晕倒！立刻进入 4.0s 高速狂暴反扑：疾滑卡位槽 + 交叉校准光束 + 敞核吃 3 HP/刀 + 回收脉冲
func trigger_rage_overclock() -> void:
	if is_defeated:
		return
	rage_count += 1
	core_exposed = true
	rage_timer = RAGE_DURATION
	_reclaim_stage = 0
	_beam_phase = 1
	_beam_phase_timer = BEAM_TELEGRAPH_DUR
	_beam_angle_offset = deg_to_rad(30.0 if (rage_count % 2 == 0) else 22.0)
	_rage_slide_pause = 0.15
	target_socket_idx = _pick_alternate_socket()
	_enter_state(BossState.RAGE_OVERCLOCK, RAGE_DURATION)
	rage_state_changed.emit(true, rage_timer)
	_spawn_popup("敞核狂暴 4.0s! 快砍!", Color(1.0, 0.42, 0.16))
	boss_feedback.emit("破盾未晕！衡冠 4.0s 高速狂暴：胸核敞开 X/J 3 HP/刀，警惕光束与回收脉冲！", Color(1.0, 0.56, 0.20))


func _tick_rage_overclock(delta: float) -> void:
	rage_timer = maxf(0.0, rage_timer - delta)
	_beam_cycle_timer = maxf(0.0, _beam_cycle_timer - delta)
	_rage_slide_pause = maxf(0.0, _rage_slide_pause - delta)

	# 1. 在 4 个卡位槽之间疾滑
	var spd: float = RAGE_SLIDE_SPEED_P2 if phase == 2 else RAGE_SLIDE_SPEED_P1
	if _rage_slide_pause <= 0.0:
		var goal_x: float = SOCKET_XS[target_socket_idx]
		global_position.x = move_toward(global_position.x, goal_x, spd * delta)
		if absf(global_position.x - goal_x) <= 0.08:
			global_position.x = goal_x
			if socket_idx != target_socket_idx:
				socket_idx = target_socket_idx
				socket_changed.emit(socket_idx)
			target_socket_idx = _pick_alternate_socket()
			_rage_slide_pause = 0.22 if phase == 1 else 0.12

	# 2. 发射交叉校准光束（预警 -> 瞬闪伤害 -> 冷却）
	_beam_phase_timer -= delta
	if _beam_phase == 1:
		if _beam_phase_timer <= 0.0:
			_beam_phase = 2
			_beam_phase_timer = BEAM_ACTIVE_DUR
			_beam_angle_offset = deg_to_rad(28.0 if (int(floorf(_anim_time * 3.0)) % 2 == 0) else 42.0)
			if audio_chime != null:
				audio_chime.play_iron_clang()
			camera_shake_requested.emit(0.14, 0.09)
	elif _beam_phase == 2:
		_check_cross_beam_hit_player()
		if _beam_phase_timer <= 0.0:
			_beam_phase = 0
			_beam_phase_timer = BEAM_COOLDOWN_P2 if phase == 2 else BEAM_COOLDOWN_P1
	else:
		if _beam_phase_timer <= 0.0:
			_beam_phase = 1
			_beam_phase_timer = BEAM_TELEGRAPH_DUR

	# 3. 释放回收脉冲尝试夺回慢速友方机偶
	var elapsed: float = RAGE_DURATION - rage_timer
	if _reclaim_stage == 0 and elapsed >= 1.35:
		_reclaim_stage = 1
		reclaim_pulses_emitted += 1
		reclaim_pulse_requested.emit(global_position + Vector3(0.0, 2.0, 0.0))
		_spawn_popup("回收脉冲!", Color(1.0, 0.68, 0.18))
	elif phase == 2 and _reclaim_stage == 1 and elapsed >= 2.90:
		_reclaim_stage = 2
		reclaim_pulses_emitted += 1
		reclaim_pulse_requested.emit(global_position + Vector3(0.0, 2.0, 0.0))
		_spawn_popup("回收脉冲!", Color(1.0, 0.56, 0.16))

	# 4. 狂暴 4.0s 结束，重扣白瓷护盾回槽待机
	if rage_timer <= 0.0:
		core_exposed = false
		_beam_phase = 0
		rage_state_changed.emit(false, 0.0)
		_enter_state(BossState.IDLE_DOCKED, 0.55)


func _check_cross_beam_hit_player() -> void:
	if _player_ref == null or not is_instance_valid(_player_ref) or _beam_hit_player_cd > 0.0:
		return
	var origin := Vector2(global_position.x, 2.02)
	var p := Vector2(_player_ref.global_position.x, _player_ref.global_position.y)
	var rel := p - origin
	if rel.length() > 19.0:
		return
	for sign_v in [-1.0, 1.0]:
		var ang: float = _beam_angle_offset * sign_v
		var dir := Vector2(cos(ang), sin(ang))
		var perp: float = absf(rel.x * dir.y - rel.y * dir.x)
		if perp <= 0.42:
			_beam_hit_player_cd = 0.75
			if _player_ref.has_method("take_damage"):
				var knock := Vector3(signf(rel.x) if absf(rel.x) > 0.1 else -1.0, 0.35, 0.0)
				_player_ref.call("take_damage", 1, knock, &"turret_cross_beam")
			return


func _fire_locator_orb() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var proj := EnemyProjectile.new()
	proj.name = "LocatorSteelOrb"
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
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.84, 0.90, 0.96)
	mat.metallic = 0.88
	mat.roughness = 0.20
	mat.emission_enabled = true
	mat.emission = Color(0.38, 0.90, 1.0)
	mat.emission_energy_multiplier = 2.0
	orb.set_surface_override_material(0, mat)
	proj.add_child(orb)

	parent_node.add_child(proj)
	var spawn_x: float = global_position.x + _facing * 1.55
	proj.global_position = Vector3(spawn_x, 1.45, 0.0)
	var target_pos := Vector2(spawn_x + _facing * 6.0, 1.25)
	if _player_ref != null and is_instance_valid(_player_ref):
		target_pos = Vector2(_player_ref.global_position.x, clampf(_player_ref.global_position.y, 0.95, 5.2))
	var dir_2d := (target_pos - Vector2(spawn_x, 1.45)).normalized()
	if dir_2d.length_squared() < 0.01:
		dir_2d = Vector2(_facing, 0.0)
	var spd: float = ORB_SPEED_P2 if phase == 2 else ORB_SPEED_P1
	proj.velocity = Vector3(dir_2d.x * spd, dir_2d.y * spd, 0.0)
	orbs_fired += 1
	if audio_chime != null:
		audio_chime.play_flipper_snap()
	orb_spawned.emit(proj)


## 改写机偶 / 应急弹开 / 十字交叉双撞击统一结算入口
func apply_drone_impact(damage: int, hit_kind: StringName, is_cross_hit: bool, triggers_rage: bool) -> int:
	if is_defeated:
		return 0
	var applied: int = _apply_damage_with_phase_gate(damage)
	_hurt_flash_timer = 0.34 if is_cross_hit else 0.22
	if is_cross_hit:
		cross_hits_taken += 1
		_spawn_popup("十字交叉双撞击! -%d!!" % applied, Color(1.0, 0.92, 0.24))
		camera_shake_requested.emit(0.46, 0.30)
		hitstop_requested.emit(0.075)
		if audio_chime != null:
			audio_chime.play_jackpot_chime()
	elif hit_kind == &"deflect_glance":
		deflect_hits_taken += 1
		_spawn_popup("-%d 擦撞 (Y 改道更狠!)" % applied, Color(0.84, 0.80, 0.72))
		camera_shake_requested.emit(0.14, 0.10)
		if audio_chime != null:
			audio_chime.play_iron_clang()
	else:
		hijack_hits_taken += 1
		var label_str: String = "-%d 灌顶重砸!" % applied if hit_kind == &"hopper" else ("-%d 倒戈穿心!" % applied)
		_spawn_popup(label_str, Color(0.32, 0.98, 1.0))
		camera_shake_requested.emit(0.26, 0.18)
		hitstop_requested.emit(0.05)
		if audio_chime != null:
			audio_chime.play_heavy_clash_boom()

	if hp <= 0:
		_trigger_defeat()
		return applied
	if phase == 1 and hp <= PHASE_2_THRESHOLD:
		_enter_phase_2()
		return applied
	if triggers_rage:
		trigger_rage_overclock()
	return applied


## 严格 5 参数兼容 eevo_player.gd 与 EnemyProjectile
func take_damage(amount: int, _hit_dir: Vector3, _cause_stun: bool = false, ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
	if is_defeated:
		return false
	if not ignore_cooldown and _hurt_cooldown > 0.0:
		return false

	var in_rage: bool = is_rage_active() or core_exposed
	var final_dmg: int = amount
	match hit_source:
		&"whip":
			final_dmg = WHIP_RAGE_CORE_DMG if in_rage else WHIP_SHIELD_DMG
			if in_rage:
				whip_core_hits += 1
				_spawn_popup("-%d 弱点核!" % final_dmg, Color(1.0, 0.86, 0.24))
			else:
				whip_shield_hits += 1
				_spawn_popup("-%d 护盾" % final_dmg, Color(0.95, 0.92, 0.86))
		&"swallow_shot":
			final_dmg = SWALLOW_DIRECT_DMG
			_spawn_popup("-%d 钢珠直轰" % final_dmg, Color(0.46, 0.98, 0.92))
		&"iron_ball", &"orange_bounce", &"orange_parry_boost":
			final_dmg = IRON_BALL_RAGE_DMG if in_rage else IRON_BALL_SHIELD_DMG
			_spawn_popup("-%d" % final_dmg, Color(1.0, 0.78, 0.34))
		_:
			_spawn_popup("-%d" % final_dmg, Color(1.0, 0.90, 0.42))

	var applied: int = _apply_damage_with_phase_gate(final_dmg)
	_hurt_cooldown = 0.20
	_hurt_flash_timer = 0.14
	if audio_chime != null:
		audio_chime.play_iron_clang()
	camera_shake_requested.emit(0.11 if in_rage else 0.07, 0.08)

	if hp <= 0:
		_trigger_defeat()
		return applied > 0
	if phase == 1 and hp <= PHASE_2_THRESHOLD:
		_enter_phase_2()
		return true
	return true


func on_parried(_from_pos: Vector3, _parry_tier: StringName = &"light") -> void:
	# 衡冠本身不出近战抓挥，轻弹反仅播金属叮声
	if audio_chime != null:
		audio_chime.play_parry_ding()


func on_heavy_parried(_from_pos: Vector3, _aim_dir: Vector3) -> void:
	if audio_chime != null:
		audio_chime.play_iron_clang()


func apply_stun(_duration: float, _push_dir: Vector3 = Vector3.ZERO) -> void:
	# 设计铁律：衡冠龙门机绝不晕倒！
	pass


func _apply_damage_with_phase_gate(dmg: int) -> int:
	var prev_hp: int = hp
	var target_hp: int = maxi(0, hp - dmg)
	if phase == 1 and target_hp < PHASE_2_THRESHOLD:
		target_hp = PHASE_2_THRESHOLD
	hp = target_hp
	last_damage_dealt = prev_hp - hp
	hp_changed.emit(hp, max_hp, phase)
	return last_damage_dealt


func _enter_phase_2() -> void:
	phase = 2
	core_exposed = false
	_beam_phase = 0
	_next_move_idx = 0
	_apply_phase_visuals()
	_enter_state(BossState.PHASE_TRANSITION, 1.0)
	rage_state_changed.emit(false, 0.0)
	_spawn_popup("P2 交叉超频!", Color(1.0, 0.42, 0.18))
	phase_changed.emit(phase)
	boss_feedback.emit("半血硬锁 52 HP！进入 P2（更密集双轨交叉 + 双重回收脉冲！）", Color(1.0, 0.50, 0.24))


func _trigger_defeat() -> void:
	is_defeated = true
	permanently_defeated = true
	core_exposed = false
	rage_timer = 0.0
	_beam_phase = 0
	velocity = Vector3.ZERO
	state = BossState.DEFEATED
	rage_state_changed.emit(false, 0.0)
	if _core_mat != null:
		_core_mat.albedo_color = Color(1.0, 0.86, 0.46)
		_core_mat.emission = Color(1.0, 0.78, 0.34)
		_core_mat.emission_energy_multiplier = 1.45
	if _core_glow_light != null:
		_core_glow_light.light_color = Color(1.0, 0.82, 0.44)
		_core_glow_light.light_energy = 1.8
		_core_glow_light.omni_range = 10.0
	if _status_label != null:
		_status_label.text = "✓ 暖黄工作台灯 · 鞠躬安息"
		_status_label.modulate = Color(1.0, 0.90, 0.56)
		_status_label.visible = true
	if audio_chime != null:
		audio_chime.play_beetle_pass_sigh()
	defeated_signal.emit()


func force_retry_reset() -> void:
	hp = MAX_HP
	max_hp = MAX_HP
	phase = 1
	is_defeated = false
	permanently_defeated = false
	is_grabbed = false
	is_flung = false
	stun_timer = 0.0
	is_telegraphing = false
	is_parryable = false
	attack_weight = &"light"
	socket_idx = DEFAULT_SOCKET_IDX
	target_socket_idx = DEFAULT_SOCKET_IDX
	core_exposed = false
	rage_timer = 0.0
	rage_count = 0
	reclaim_pulses_emitted = 0
	last_damage_dealt = 0
	cross_hits_taken = 0
	hijack_hits_taken = 0
	deflect_hits_taken = 0
	whip_shield_hits = 0
	whip_core_hits = 0
	orbs_fired = 0
	_next_move_idx = 0
	_hurt_cooldown = 0.0
	_hurt_flash_timer = 0.0
	_orb_fired_in_state = false
	_drone_spawned_in_state = false
	_reclaim_stage = 0
	_beam_phase = 0
	_beam_phase_timer = 0.0
	_beam_hit_player_cd = 0.0
	_rage_slide_pause = 0.0
	_facing = -1.0
	global_position = Vector3(SOCKET_XS[socket_idx], 0.0, 0.0)
	velocity = Vector3.ZERO
	if _status_label != null:
		_status_label.visible = false
	for beam in _cross_beams:
		beam.visible = false
	_apply_phase_visuals()
	_enter_state(BossState.IDLE_DOCKED, 0.45)
	hp_changed.emit(hp, max_hp, phase)
	socket_changed.emit(socket_idx)
	rage_state_changed.emit(false, 0.0)


func _enter_state(new_state: BossState, duration: float) -> void:
	state = new_state
	_state_timer = duration


func _face_player() -> void:
	if _player_ref != null and is_instance_valid(_player_ref):
		_facing = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0


func _apply_phase_visuals() -> void:
	if _porcelain_mat != null:
		_porcelain_mat.albedo_color = Color(0.94, 0.92, 0.88) if phase == 1 else Color(0.92, 0.84, 0.78)
	if _core_mat != null and not is_defeated:
		_core_mat.albedo_color = Color(1.0, 0.78, 0.30) if phase == 1 else Color(1.0, 0.48, 0.16)
		_core_mat.emission = Color(1.0, 0.72, 0.22) if phase == 1 else Color(1.0, 0.36, 0.10)
		_core_mat.emission_energy_multiplier = 1.65 if phase == 1 else 2.2


func _update_visuals(delta: float) -> void:
	# 1. 白瓷护盾瓣：平时合拢保护胸核，RAGE_OVERCLOCK 向外敞开暴露弱点核！
	var petal_open: float = 0.72 if (core_exposed or is_rage_active()) else 0.0
	for p in _shield_petals:
		p.rotation.x = lerpf(p.rotation.x, 0.0, minf(1.0, delta * 10.0))
		var inner_petal := p.get_child(0) as MeshInstance3D
		var inner_stripe := p.get_child(1) as MeshInstance3D
		if inner_petal != null:
			var target_z: float = 0.92 + petal_open
			inner_petal.position.z = lerpf(inner_petal.position.z, target_z, minf(1.0, delta * 12.0))
			inner_petal.rotation.x = lerpf(inner_petal.rotation.x, -0.14 + petal_open * 0.65, minf(1.0, delta * 12.0))
		if inner_stripe != null:
			var target_sz: float = 0.94 + petal_open
			inner_stripe.position.z = lerpf(inner_stripe.position.z, target_sz, minf(1.0, delta * 12.0))
			inner_stripe.rotation.x = lerpf(inner_stripe.rotation.x, -0.14 + petal_open * 0.65, minf(1.0, delta * 12.0))

	# 2. 受击闪烁 & 敞核发光
	if _porcelain_mat != null:
		if _hurt_flash_timer > 0.0:
			_porcelain_mat.emission_enabled = true
			_porcelain_mat.emission = Color(1.0, 0.92, 0.56)
			_porcelain_mat.emission_energy_multiplier = 2.2
		elif state == BossState.PHASE_TRANSITION:
			_porcelain_mat.emission_enabled = true
			_porcelain_mat.emission = Color(1.0, 0.44, 0.16)
			_porcelain_mat.emission_energy_multiplier = 1.6
		else:
			_porcelain_mat.emission_enabled = false

	if _core_mat != null and not is_defeated:
		if core_exposed or is_rage_active():
			var pulse: float = 3.2 + 1.2 * sin(_anim_time * 22.0)
			_core_mat.albedo_color = Color(0.54, 0.98, 1.0)
			_core_mat.emission = Color(1.0, 0.48, 0.16).lerp(Color(0.32, 0.96, 1.0), 0.5 + 0.5 * sin(_anim_time * 16.0))
			_core_mat.emission_energy_multiplier = pulse
			if _core_glow_light != null:
				_core_glow_light.light_color = Color(1.0, 0.52, 0.18)
				_core_glow_light.light_energy = 2.8
		else:
			_apply_phase_visuals()
			if _core_glow_light != null:
				_core_glow_light.light_color = Color(1.0, 0.78, 0.30)
				_core_glow_light.light_energy = 1.1

	# 3. 温柔跪地鞠躬 / 待机呼吸
	if _body_pivot != null:
		if is_defeated:
			_body_pivot.position.y = lerpf(_body_pivot.position.y, -0.58, minf(1.0, delta * 4.5))
			_body_pivot.rotation.z = lerpf(_body_pivot.rotation.z, 0.18, minf(1.0, delta * 4.5))
		elif is_rage_active():
			_body_pivot.position.y = sin(_anim_time * 20.0) * 0.08
			_body_pivot.rotation.z = clampf(-velocity.x * 0.012, -0.14, 0.14)
		else:
			_body_pivot.position.y = lerpf(_body_pivot.position.y, sin(_anim_time * 2.8) * 0.05, minf(1.0, delta * 8.0))
			_body_pivot.rotation.z = lerp_angle(_body_pivot.rotation.z, 0.0, minf(1.0, delta * 10.0))

	# 4. 斜悬黄铜十字游标冠旋转
	if _crown_pivot != null:
		if is_defeated:
			_crown_pivot.position.y = lerpf(_crown_pivot.position.y, 3.25, minf(1.0, delta * 4.0))
			_crown_pivot.rotation.z = lerpf(_crown_pivot.rotation.z, 0.42, minf(1.0, delta * 4.0))
		else:
			_crown_pivot.position.y = 3.75 + sin(_anim_time * 3.4) * 0.08
			var spin_spd: float = 3.8 if is_rage_active() else 0.9
			_crown_pivot.rotation.y += spin_spd * delta
			_crown_pivot.rotation.z = -0.22 + (sin(_anim_time * 18.0) * 0.08 if is_rage_active() else 0.0)

	# 5. 交叉校准光束显示（严格 2 条！遵循 D-83 统一红激光预警语言）
	var show_beams: bool = is_rage_active() and (_beam_phase == 1 or _beam_phase == 2)
	for i in range(_cross_beams.size()):
		var beam := _cross_beams[i]
		var bmat := _cross_beam_mats[i]
		beam.visible = show_beams
		if show_beams:
			var sign_v: float = -1.0 if i == 0 else 1.0
			beam.rotation = Vector3(0.0, 0.0, _beam_angle_offset * sign_v)
			if _beam_phase == 1:
				# D-83 红激光锁定细闪预警（清晰区别于青色我方机偶）
				bmat.albedo_color = Color(1.0, 0.16, 0.12, 0.36 + 0.28 * absf(sin(_anim_time * 32.0)))
				beam.scale = Vector3(1.0, 0.42, 1.0)
			else:
				bmat.albedo_color = Color(1.0, 0.12, 0.10, 0.96)
				beam.scale = Vector3(1.0, 1.75, 1.0)

	# 6. 敞核狂暴飘牌提示
	if _status_label != null and not is_defeated:
		if is_rage_active():
			var beam_hint: String = "红激光!" if _beam_phase == 1 else "砍核 3!"
			_status_label.text = "敞核 %.1fs · %s" % [maxf(0.0, rage_timer), beam_hint]
			_status_label.modulate = Color(1.0, 0.28, 0.18) if _beam_phase == 1 else Color(1.0, 0.90, 0.28)
			_status_label.visible = true
		else:
			_status_label.visible = false


func _spawn_popup(text: String, color: Color) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 40
	lbl.pixel_size = 0.011
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.outline_size = 7
	lbl.outline_modulate = Color(0.04, 0.06, 0.10, 0.95)
	lbl.modulate = color
	if _sys_font != null:
		lbl.font = _sys_font
	lbl.top_level = true
	parent_node.add_child(lbl)
	lbl.global_position = Vector3(global_position.x, global_position.y + 4.45, 0.75)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 0.95, 0.82).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.82).set_delay(0.28)
	tw.chain().tween_callback(lbl.queue_free)
