class_name BossConnect4
extends CharacterBody3D

## A1 独立老物件 Boss：「算筹翻盘柜」（80 HP = 40 + 40 硬锁转阶段）
## 绝不继承 TestEnemy！完全独立设计外形、3 组性格小动作、招式与温柔谢幕：
## - 外形：镶铜算盘头巨型胡桃木账房柜 + 绿罩银行家台灯眉檐 + 胸口翻转木牌计数器
##         + 2 只可挥动算珠的木质机械手 + 顶部翻盘铜钟（零撞脸 exp-21 全员！）
## - 招式循环：
##   1. DROP_BEAD    (实时抛珠落列 · 期间本体可被 X/J 直接抽打 2 HP！)
##   2. COPPER_SWEEP (低空俯冲赤铜扫算波 · attack_weight=&"light" · 轻 LB 弹反震晕 + 把赤珠染青投进你站的那列！)
##   3. HEAVY_PUSH   (蓄力重推算盘 · attack_weight=&"heavy" · B+LB 重钟顶飞撞开翻盘闸直接触发 90° 大翻盘！)
##   4. PHASE_2_FLIP (半血 40 HP 硬锁转阶段 · 主动鸣钟触发 180° 上下颠倒大翻盘！)
## - 严守 D-68（Boss 自己连满 4 颗赤珠绝不扣自身血）与 D-06/D-32（permanently_defeated 温柔谢幕）。

signal hp_changed(hp_left: int, max_hp_val: int, phase_val: int)
signal phase_changed(new_phase: int)
signal boss_feedback(message: String, accent_color: Color)
signal request_drop_copper_bead(lane_idx: int)
signal request_dye_player_bead(preferred_lane: int)
signal request_board_flip(deg_step: float, reason: String)
signal request_gate_slam(dir_x: float)
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)
signal defeated_signal

enum BossState {
	DORMANT,
	PATROL,
	DROP_AIM,
	DROP_RECOVER,
	SWEEP_DESCEND,
	SWEEP_TELEGRAPH,
	SWEEP_ACTIVE,
	HEAVY_DESCEND,
	HEAVY_TELEGRAPH,
	HEAVY_LUNGE,
	GATE_KNOCKBACK,
	STUNNED,
	PHASE_FLIP_WINDUP,
	DEFEATED,
}

const MAX_HP: int = 80
const PHASE_2_HP: int = 40
const ARENA_FLOOR_Y: float = -11.0
const ARENA_INNER_LIMIT_X: float = 9.4

const MOVE_CYCLE: Array[StringName] = [
	&"DROP_BEAD",
	&"DROP_BEAD",
	&"COPPER_SWEEP",
	&"DROP_BEAD",
	&"HEAVY_PUSH",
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
var has_holding_copper_orb: bool = false
var sweep_dyed_count: int = 0
var heavy_slam_count: int = 0
var beads_dropped_count: int = 0
var last_drop_lane: int = -1

# 场景注入引用与回调
var arena_ctrl: Node = null
var _player_ref: Node3D = null
var _top_track_y: float = 8.4
var _active_lanes: int = 7
var _cell_size: float = 2.1

# 内部计时与动作状态
var _state_timer: float = 0.0
var _anim_time: float = 0.0
var _hit_cooldown: float = 0.0
var _hurt_flash_timer: float = 0.0
var _move_idx: int = 0
var _target_lane: int = 3
var _target_x: float = 0.0
var _facing: float = -1.0
var _pending_flip_deg: float = 180.0
var _drops_since_auto_flip: int = 0
var _knock_dir_x: float = 1.0
var _sweep_hit_done: bool = false
var _heavy_hit_done: bool = false
var _phase_flip_triggered: bool = false
var _bow_progress: float = 0.0

# 纯 3D 程序化老物件建模子部件
var _rig: Node3D = null
var _cabinet_body: MeshInstance3D = null
var _lamp_mat: StandardMaterial3D = null
var _abacus_beads: Array[MeshInstance3D] = []
var _hand_l_pivot: Node3D = null
var _hand_r_pivot: Node3D = null
var _held_copper_bead: MeshInstance3D = null
var _top_bell: Node3D = null
var _bell_mat: StandardMaterial3D = null
var _warn_ring: MeshInstance3D = null
var _warn_ring_mat: StandardMaterial3D = null
var _counter_plate: MeshInstance3D = null
var _body_mat: StandardMaterial3D = null
var _popup_font: SystemFont = null


func _ready() -> void:
	add_to_group(&"enemies")
	collision_layer = 2
	collision_mask = 0
	_popup_font = _create_cjk_font()
	_build_collider()
	_build_abacus_cabinet_rig()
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
	box.size = Vector3(2.5, 2.2, 1.8)
	col.shape = box
	col.position = Vector3(0.0, 0.0, 0.0)
	add_child(col)


## 构建复古老物件：「镶铜算盘头巨柜 + 绿罩银行台灯 + 2 只木质机械手 + 翻盘铜钟」
func _build_abacus_cabinet_rig() -> void:
	_rig = Node3D.new()
	_rig.name = "AbacusCabinetRig"
	add_child(_rig)

	# 材质调色盘：温润胡桃木 + 古旧黄铜 + 绿罩台灯 + 朱砂红木珠
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = Color(0.42, 0.24, 0.13)
	_body_mat.roughness = 0.58
	_body_mat.metallic = 0.12

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.88, 0.68, 0.30)
	brass_mat.metallic = 0.82
	brass_mat.roughness = 0.26

	var dark_wood_mat := StandardMaterial3D.new()
	dark_wood_mat.albedo_color = Color(0.24, 0.14, 0.08)
	dark_wood_mat.roughness = 0.72

	var wood_hand_mat := StandardMaterial3D.new()
	wood_hand_mat.albedo_color = Color(0.70, 0.50, 0.30)
	wood_hand_mat.roughness = 0.55

	var cinnabar_mat := StandardMaterial3D.new()
	cinnabar_mat.albedo_color = Color(0.84, 0.30, 0.16)
	cinnabar_mat.roughness = 0.42
	cinnabar_mat.metallic = 0.28

	_lamp_mat = StandardMaterial3D.new()
	_lamp_mat.albedo_color = Color(0.18, 0.68, 0.44)
	_lamp_mat.roughness = 0.30
	_lamp_mat.emission_enabled = true
	_lamp_mat.emission = Color(0.32, 0.92, 0.58)
	_lamp_mat.emission_energy_multiplier = 1.05

	_bell_mat = brass_mat.duplicate() as StandardMaterial3D
	_bell_mat.emission_enabled = true
	_bell_mat.emission = Color(0.95, 0.76, 0.28)
	_bell_mat.emission_energy_multiplier = 0.25

	# 主柜体（厚实的账房木柜 + 黄铜包角框）
	_cabinet_body = MeshInstance3D.new()
	var cab_box := BoxMesh.new()
	cab_box.size = Vector3(2.35, 1.85, 1.35)
	_cabinet_body.mesh = cab_box
	_cabinet_body.set_surface_override_material(0, _body_mat)
	_rig.add_child(_cabinet_body)

	var frame_top := MeshInstance3D.new()
	var ft_box := BoxMesh.new()
	ft_box.size = Vector3(2.58, 0.22, 1.50)
	frame_top.mesh = ft_box
	frame_top.position = Vector3(0.0, 0.92, 0.0)
	frame_top.set_surface_override_material(0, brass_mat)
	_rig.add_child(frame_top)

	var frame_bot := MeshInstance3D.new()
	frame_bot.mesh = ft_box
	frame_bot.position = Vector3(0.0, -0.92, 0.0)
	frame_bot.set_surface_override_material(0, brass_mat)
	_rig.add_child(frame_bot)

	# 绿罩台灯眉檐（老式账房标志剪影！）
	var lamp_visor := MeshInstance3D.new()
	var visor_cyl := CylinderMesh.new()
	visor_cyl.top_radius = 0.42
	visor_cyl.bottom_radius = 0.92
	visor_cyl.height = 0.36
	visor_cyl.radial_segments = 18
	lamp_visor.mesh = visor_cyl
	lamp_visor.position = Vector3(0.0, 0.46, 0.62)
	lamp_visor.rotation.x = deg_to_rad(18.0)
	lamp_visor.set_surface_override_material(0, _lamp_mat)
	_rig.add_child(lamp_visor)

	# 胸口翻转木牌计数器（会随 Phase/受击翻动）
	_counter_plate = MeshInstance3D.new()
	var plate_box := BoxMesh.new()
	plate_box.size = Vector3(1.18, 0.56, 0.14)
	_counter_plate.mesh = plate_box
	_counter_plate.position = Vector3(0.0, -0.26, 0.70)
	var plate_mat := StandardMaterial3D.new()
	plate_mat.albedo_color = Color(0.95, 0.90, 0.76)
	plate_mat.roughness = 0.62
	_counter_plate.set_surface_override_material(0, plate_mat)
	_rig.add_child(_counter_plate)

	# 算盘头横框 + 7 颗可左右拨动的算珠
	var abacus_frame := MeshInstance3D.new()
	var ab_box := BoxMesh.new()
	ab_box.size = Vector3(2.85, 0.62, 0.32)
	abacus_frame.mesh = ab_box
	abacus_frame.position = Vector3(0.0, 1.32, 0.08)
	abacus_frame.set_surface_override_material(0, dark_wood_mat)
	_rig.add_child(abacus_frame)

	var rod := MeshInstance3D.new()
	var rod_cyl := CylinderMesh.new()
	rod_cyl.top_radius = 0.045
	rod_cyl.bottom_radius = 0.045
	rod_cyl.height = 2.65
	rod.mesh = rod_cyl
	rod.rotation.z = PI * 0.5
	rod.position = Vector3(0.0, 1.32, 0.16)
	rod.set_surface_override_material(0, brass_mat)
	_rig.add_child(rod)

	_abacus_beads.clear()
	var bead_mesh := CylinderMesh.new()
	bead_mesh.top_radius = 0.16
	bead_mesh.bottom_radius = 0.16
	bead_mesh.height = 0.24
	bead_mesh.radial_segments = 12
	for i in range(7):
		var b := MeshInstance3D.new()
		b.mesh = bead_mesh
		b.rotation.z = PI * 0.5
		b.position = Vector3(-1.05 + float(i) * 0.35, 1.32, 0.18)
		b.set_surface_override_material(0, cinnabar_mat if i % 2 == 0 else brass_mat)
		_rig.add_child(b)
		_abacus_beads.append(b)

	# 顶部翻盘铜钟（转盘前剧烈摇晃发光！）
	_top_bell = Node3D.new()
	_top_bell.name = "TurnoverBell"
	_top_bell.position = Vector3(0.0, 1.88, 0.0)
	_rig.add_child(_top_bell)

	var dome := MeshInstance3D.new()
	var dome_mesh := CylinderMesh.new()
	dome_mesh.top_radius = 0.18
	dome_mesh.bottom_radius = 0.44
	dome_mesh.height = 0.52
	dome_mesh.radial_segments = 18
	dome.mesh = dome_mesh
	dome.set_surface_override_material(0, _bell_mat)
	_top_bell.add_child(dome)

	var knob := MeshInstance3D.new()
	var knob_mesh := SphereMesh.new()
	knob_mesh.radius = 0.14
	knob_mesh.height = 0.28
	knob.mesh = knob_mesh
	knob.position = Vector3(0.0, 0.32, 0.0)
	knob.set_surface_override_material(0, brass_mat)
	_top_bell.add_child(knob)

	# 左右 2 只机械木手（会拨算珠、倒手抛赤珠、受惊护台灯！）
	_hand_l_pivot = Node3D.new()
	_hand_l_pivot.position = Vector3(-1.42, 0.15, 0.22)
	_rig.add_child(_hand_l_pivot)
	_hand_r_pivot = Node3D.new()
	_hand_r_pivot.position = Vector3(1.42, 0.15, 0.22)
	_rig.add_child(_hand_r_pivot)

	var arm_box := BoxMesh.new()
	arm_box.size = Vector3(0.32, 1.05, 0.28)
	var palm_box := BoxMesh.new()
	palm_box.size = Vector3(0.56, 0.42, 0.34)
	for pivot in [_hand_l_pivot, _hand_r_pivot]:
		var arm := MeshInstance3D.new()
		arm.mesh = arm_box
		arm.position = Vector3(0.0, -0.52, 0.0)
		arm.set_surface_override_material(0, brass_mat)
		pivot.add_child(arm)
		var palm := MeshInstance3D.new()
		palm.mesh = palm_box
		palm.position = Vector3(0.0, -1.06, 0.12)
		palm.set_surface_override_material(0, wood_hand_mat)
		pivot.add_child(palm)

	# 手里抛接/瞄准的赤铜预览算珠
	_held_copper_bead = MeshInstance3D.new()
	var orb_mesh := CylinderMesh.new()
	orb_mesh.top_radius = 0.44
	orb_mesh.bottom_radius = 0.44
	orb_mesh.height = 0.28
	orb_mesh.radial_segments = 6 # 六角赤铜子：色盲双编码！
	_held_copper_bead.mesh = orb_mesh
	_held_copper_bead.rotation.x = PI * 0.5
	_held_copper_bead.position = Vector3(0.0, -1.45, 0.55)
	var orb_mat := StandardMaterial3D.new()
	orb_mat.albedo_color = Color(0.95, 0.38, 0.18)
	orb_mat.metallic = 0.45
	orb_mat.roughness = 0.28
	orb_mat.emission_enabled = true
	orb_mat.emission = Color(1.0, 0.42, 0.16)
	orb_mat.emission_energy_multiplier = 1.65
	_held_copper_bead.set_surface_override_material(0, orb_mat)
	_held_copper_bead.visible = false
	_rig.add_child(_held_copper_bead)

	# 弹反预告光环（轻 LB 青亮金 vs 重 B+LB 炽橙金，一眼读招！）
	_warn_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.55
	torus.outer_radius = 1.82
	torus.rings = 32
	torus.ring_segments = 10
	_warn_ring.mesh = torus
	_warn_ring.rotation.x = PI * 0.5
	_warn_ring.position = Vector3(0.0, 0.0, 0.85)
	_warn_ring_mat = StandardMaterial3D.new()
	_warn_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_warn_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_warn_ring_mat.albedo_color = Color(1.0, 0.86, 0.28, 0.0)
	_warn_ring.set_surface_override_material(0, _warn_ring_mat)
	_warn_ring.visible = false
	_rig.add_child(_warn_ring)


func set_player_ref(p: Node3D) -> void:
	_player_ref = p


## 由场景控制器在每次旋转前后同步当前顶轨高度与活动列数
func configure_board_layout(top_track_y: float, active_lanes: int, cell_size: float) -> void:
	_top_track_y = top_track_y
	_active_lanes = active_lanes
	_cell_size = cell_size
	if state == BossState.PATROL or state == BossState.DROP_AIM or state == BossState.DROP_RECOVER:
		global_position.y = lerpf(global_position.y, _top_track_y, 0.5)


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
	has_holding_copper_orb = false
	sweep_dyed_count = 0
	heavy_slam_count = 0
	beads_dropped_count = 0
	last_drop_lane = -1
	_move_idx = 0
	_drops_since_auto_flip = 0
	_phase_flip_triggered = false
	_hit_cooldown = 0.0
	_hurt_flash_timer = 0.0
	_bow_progress = 0.0
	velocity = Vector3.ZERO
	global_position = Vector3(start_pos.x, start_pos.y, 0.0)
	_enter_state(BossState.PATROL, 1.05)
	_reset_visuals()
	hp_changed.emit(hp, max_hp, phase)


func _reset_visuals() -> void:
	if _rig != null:
		_rig.rotation = Vector3.ZERO
		_rig.position = Vector3.ZERO
		_rig.scale = Vector3.ONE
	if _lamp_mat != null:
		_lamp_mat.albedo_color = Color(0.18, 0.68, 0.44)
		_lamp_mat.emission = Color(0.32, 0.92, 0.58)
		_lamp_mat.emission_energy_multiplier = 1.05
	if _warn_ring != null:
		_warn_ring.visible = false
	if _held_copper_bead != null:
		_held_copper_bead.visible = false


func _lane_to_world_x(lane: int) -> float:
	return (float(lane) - float(_active_lanes - 1) * 0.5) * _cell_size


func _world_x_to_lane(wx: float) -> int:
	var raw: int = int(roundf(wx / _cell_size + float(_active_lanes - 1) * 0.5))
	return clampi(raw, 0, maxi(0, _active_lanes - 1))


func _pick_smart_lane() -> int:
	if arena_ctrl != null and arena_ctrl.has_method("pick_smart_boss_lane"):
		return clampi(int(arena_ctrl.call("pick_smart_boss_lane")), 0, maxi(0, _active_lanes - 1))
	return randi() % maxi(1, _active_lanes)


func _enter_state(next_state: BossState, dur: float) -> void:
	state = next_state
	_state_timer = dur
	is_telegraphing = false
	is_parryable = false
	has_holding_copper_orb = false
	attack_weight = &"light"
	_sweep_hit_done = false
	_heavy_hit_done = false
	if _warn_ring != null:
		_warn_ring.visible = false

	match next_state:
		BossState.DROP_AIM:
			_target_lane = _pick_smart_lane()
			_target_x = _lane_to_world_x(_target_lane)
			has_holding_copper_orb = true
		BossState.SWEEP_DESCEND:
			has_holding_copper_orb = true
			if _player_ref != null:
				_facing = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0
				_target_x = clampf(_player_ref.global_position.x - _facing * 2.8, -ARENA_INNER_LIMIT_X + 1.0, ARENA_INNER_LIMIT_X - 1.0)
			else:
				_target_x = 0.0
		BossState.SWEEP_TELEGRAPH:
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"light"
			has_holding_copper_orb = true
			if audio_chime != null:
				audio_chime.play_beetle_bell_ring()
			boss_feedback.emit("赤铜扫算波！快按轻 LB（0耗）染青反投！", Color(0.45, 0.96, 1.0))
		BossState.SWEEP_ACTIVE:
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"light"
			has_holding_copper_orb = true
		BossState.HEAVY_DESCEND:
			if _player_ref != null:
				_facing = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0
				_target_x = clampf(_player_ref.global_position.x - _facing * 4.2, -ARENA_INNER_LIMIT_X + 0.8, ARENA_INNER_LIMIT_X - 0.8)
			else:
				_target_x = 5.0
				_facing = -1.0
		BossState.HEAVY_TELEGRAPH:
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"heavy"
			if audio_chime != null:
				audio_chime.play_beetle_steam_chug()
			boss_feedback.emit("蓄力重推算盘！快按 [B+LB] 顶飞撞翻盘闸！", Color(1.0, 0.62, 0.20))
		BossState.HEAVY_LUNGE:
			is_telegraphing = true
			is_parryable = true
			attack_weight = &"heavy"
		BossState.STUNNED:
			stun_timer = dur
			velocity = Vector3.ZERO
		BossState.PHASE_FLIP_WINDUP:
			if audio_chime != null:
				audio_chime.play_brass_band_snap()
				audio_chime.play_heavy_clash_boom()
			boss_feedback.emit("半血翻盘！算筹翻盘柜启动 180° 上下大颠倒！", Color(1.0, 0.78, 0.22))
		BossState.DEFEATED:
			is_defeated = true
			permanently_defeated = true
			velocity = Vector3.ZERO
			if audio_chime != null:
				audio_chime.play_beetle_pass_sigh()
			boss_feedback.emit("算筹翻盘柜拱手致意！大厅已变为可自由翻玩的四子棋玩具！", Color(1.0, 0.92, 0.56))
			defeated_signal.emit()


## 测试与场景直控：直接切换状态便于冒烟测试验证单一招式
func force_state_for_test(target_state: BossState, dur: float = 0.9) -> void:
	_enter_state(target_state, dur)


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
	_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - delta)

	# 棋盘旋转期间 Boss 暂歇并随场景安全停驻（不发冷箭，防转厅冤死！）
	if arena_ctrl != null and arena_ctrl.get("is_rotating") == true:
		_update_visuals(delta)
		return

	if state == BossState.DEFEATED:
		_bow_progress = minf(1.0, _bow_progress + delta * 1.4)
		global_position = global_position.lerp(Vector3(0.0, _top_track_y - 0.15, 0.0), minf(1.0, delta * 3.0))
		_update_visuals(delta)
		return

	if state == BossState.DORMANT:
		_update_visuals(delta)
		return

	_state_timer -= delta
	match state:
		BossState.PATROL:
			global_position.y = lerpf(global_position.y, _top_track_y, minf(1.0, delta * 6.0))
			global_position.x = lerpf(global_position.x, sin(_anim_time * 1.35) * 4.5, minf(1.0, delta * 2.5))
			if _state_timer <= 0.0:
				_advance_next_move()
		BossState.DROP_AIM:
			global_position.y = lerpf(global_position.y, _top_track_y, minf(1.0, delta * 7.0))
			global_position.x = lerpf(global_position.x, _target_x, minf(1.0, delta * 8.5))
			if _state_timer <= 0.0:
				beads_dropped_count += 1
				last_drop_lane = _target_lane
				_drops_since_auto_flip += 1
				request_drop_copper_bead.emit(_target_lane)
				_enter_state(BossState.DROP_RECOVER, 0.72 if phase == 1 else 0.54)
		BossState.DROP_RECOVER:
			global_position.y = lerpf(global_position.y, _top_track_y, minf(1.0, delta * 6.0))
			if _state_timer <= 0.0:
				# P2 每投 4 颗珠会主动来一次随机 ±90° 捣蛋转盘！
				if phase == 2 and _drops_since_auto_flip >= 4:
					_drops_since_auto_flip = 0
					_pending_flip_deg = 90.0 if randf() >= 0.5 else -90.0
					_enter_state(BossState.PHASE_FLIP_WINDUP, 0.95)
				else:
					_enter_state(BossState.PATROL, 0.65 if phase == 1 else 0.42)
		BossState.SWEEP_DESCEND:
			var desc_y: float = ARENA_FLOOR_Y + 1.35
			global_position.x = lerpf(global_position.x, _target_x, minf(1.0, delta * 6.5))
			global_position.y = lerpf(global_position.y, desc_y, minf(1.0, delta * 6.5))
			if _state_timer <= 0.0:
				_enter_state(BossState.SWEEP_TELEGRAPH, 0.78 if phase == 1 else 0.65)
		BossState.SWEEP_TELEGRAPH:
			global_position.y = ARENA_FLOOR_Y + 1.35
			if _player_ref != null:
				_facing = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0
			if _state_timer <= 0.0:
				_enter_state(BossState.SWEEP_ACTIVE, 0.48)
		BossState.SWEEP_ACTIVE:
			global_position.x = clampf(global_position.x + _facing * 14.5 * delta, -ARENA_INNER_LIMIT_X, ARENA_INNER_LIMIT_X)
			global_position.y = ARENA_FLOOR_Y + 1.35
			if not _sweep_hit_done and _is_close_to_player(1.85):
				_sweep_hit_done = true
				_damage_player_if_unparried(Vector3(_facing, 0.35, 0.0))
			if _state_timer <= 0.0:
				_enter_state(BossState.PATROL, 0.95)
		BossState.HEAVY_DESCEND:
			var desc_y2: float = ARENA_FLOOR_Y + 1.40
			global_position.x = lerpf(global_position.x, _target_x, minf(1.0, delta * 6.5))
			global_position.y = lerpf(global_position.y, desc_y2, minf(1.0, delta * 6.5))
			if _state_timer <= 0.0:
				_enter_state(BossState.HEAVY_TELEGRAPH, 1.05 if phase == 1 else 0.90)
		BossState.HEAVY_TELEGRAPH:
			global_position.y = ARENA_FLOOR_Y + 1.40
			if _player_ref != null:
				_facing = 1.0 if _player_ref.global_position.x >= global_position.x else -1.0
			global_position.x = clampf(global_position.x - _facing * 1.4 * delta, -ARENA_INNER_LIMIT_X, ARENA_INNER_LIMIT_X)
			if _state_timer <= 0.0:
				_enter_state(BossState.HEAVY_LUNGE, 0.62)
		BossState.HEAVY_LUNGE:
			var spd: float = 21.0 if phase == 1 else 24.5
			global_position.x = clampf(global_position.x + _facing * spd * delta, -ARENA_INNER_LIMIT_X, ARENA_INNER_LIMIT_X)
			global_position.y = ARENA_FLOOR_Y + 1.40
			if not _heavy_hit_done and _is_close_to_player(1.95):
				_heavy_hit_done = true
				_damage_player_if_unparried(Vector3(_facing, 0.45, 0.0))
			if _state_timer <= 0.0:
				_enter_state(BossState.PATROL, 1.05)
		BossState.GATE_KNOCKBACK:
			# B+LB 弹飞直撞翻盘闸！抵达墙壁即轰然敲开翻盘闸！
			global_position.x += _knock_dir_x * 26.0 * delta
			global_position.y = ARENA_FLOOR_Y + 1.60
			if absf(global_position.x) >= ARENA_INNER_LIMIT_X - 0.15 or _state_timer <= 0.0:
				global_position.x = clampf(global_position.x, -ARENA_INNER_LIMIT_X, ARENA_INNER_LIMIT_X)
				heavy_slam_count += 1
				request_gate_slam.emit(_knock_dir_x)
				_enter_state(BossState.STUNNED, 1.25)
		BossState.STUNNED:
			if stun_timer <= 0.0 and _state_timer <= 0.0:
				_enter_state(BossState.PATROL, 0.90)
		BossState.PHASE_FLIP_WINDUP:
			global_position.y = lerpf(global_position.y, _top_track_y, minf(1.0, delta * 8.0))
			global_position.x = lerpf(global_position.x, 0.0, minf(1.0, delta * 6.0))
			if _state_timer <= 0.0:
				var deg: float = _pending_flip_deg
				request_board_flip.emit(deg, "boss_flip")
				_enter_state(BossState.PATROL, 1.15)

	global_position.z = 0.0
	_update_visuals(delta)


func _advance_next_move() -> void:
	var move_name: StringName = MOVE_CYCLE[_move_idx % MOVE_CYCLE.size()]
	_move_idx += 1
	match move_name:
		&"DROP_BEAD":
			_enter_state(BossState.DROP_AIM, 0.65 if phase == 1 else 0.50)
		&"COPPER_SWEEP":
			_enter_state(BossState.SWEEP_DESCEND, 0.58)
		&"HEAVY_PUSH":
			_enter_state(BossState.HEAVY_DESCEND, 0.62)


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
	_player_ref.call("take_damage", 1, dir, &"boss_connect4")


## ── EevoPlayer 鸭子类型接口 ──
func get_hit_center() -> Vector3:
	return global_position


func get_hit_half_extents() -> Vector2:
	return Vector2(1.25, 1.15)


func get_attack_weight() -> StringName:
	return attack_weight


func allows_safe_bounce() -> bool:
	return true


func get_heavy_impact_response() -> Dictionary:
	return {"preserve_vx": false, "bounce_vy": 11.5, "grant_overcharge": true}


## 接收直接伤害（含 X/J 抽打本体固定 2 HP、连消爆炸伤害、重闸碰撞伤害、D-60 反吐 / 大招！）
func take_damage(amount: int, _hit_dir: Vector3 = Vector3.ZERO, cause_stun: bool = false, ignore_cooldown: bool = false, hit_source: StringName = &"") -> bool:
	if is_defeated or amount <= 0:
		return false
	var is_board_or_big: bool = (
		ignore_cooldown
		or hit_source == &"connect4_match"
		or hit_source == &"connect4_gate_slam"
		or hit_source == &"swallow_shot"
		or String(hit_source).begins_with("ultimate_")
	)
	if not is_board_or_big and _hit_cooldown > 0.0:
		return false

	# X/J 围巾抽本体统一固定造成 2 HP 直伤（契合需求：同时可 X/J 抽它本体 2 HP！）
	var real_dmg: int = 2 if hit_source == &"whip" else amount
	if not is_board_or_big:
		_hit_cooldown = 0.24

	# 硬锁转阶段（40 HP）：P1 任何单波重创都先停在 40 HP 并触发 P2 180° 大翻盘！
	if phase == 1 and not _phase_flip_triggered and hp - real_dmg <= PHASE_2_HP:
		real_dmg = maxi(0, hp - PHASE_2_HP)
		hp = PHASE_2_HP
		phase = 2
		_phase_flip_triggered = true
		_hurt_flash_timer = 0.28
		spawn_popup("-%d! P2 大翻盘!" % real_dmg, Color(1.0, 0.78, 0.22))
		hp_changed.emit(hp, max_hp, phase)
		phase_changed.emit(phase)
		_pending_flip_deg = 180.0
		_enter_state(BossState.PHASE_FLIP_WINDUP, 0.90)
		return true

	hp = maxi(0, hp - real_dmg)
	_hurt_flash_timer = 0.22
	if real_dmg > 0:
		var col := Color(0.42, 0.98, 0.96) if hit_source == &"connect4_match" else Color(1.0, 0.88, 0.36)
		spawn_popup("-%d" % real_dmg, col)
	if cause_stun and hp > 0 and state != BossState.PHASE_FLIP_WINDUP:
		stun_timer = maxf(stun_timer, 1.0)
	hp_changed.emit(hp, max_hp, phase)

	if hp <= 0:
		_enter_state(BossState.DEFEATED, 0.0)
	return true


## 轻 LB 弹反成功：震晕 1.8s + 把手里赤铜珠“洗白染青”直接投进玩家所在列！
func on_parried(from_pos: Vector3, _parry_tier: StringName = &"light") -> void:
	if is_defeated:
		return
	var player_lane: int = _world_x_to_lane(from_pos.x)
	if state == BossState.SWEEP_TELEGRAPH or state == BossState.SWEEP_ACTIVE or has_holding_copper_orb:
		sweep_dyed_count += 1
		has_holding_copper_orb = false
		spawn_popup("赤珠染青!", Color(0.42, 0.98, 0.92))
		boss_feedback.emit("叮！赤铜算珠已染成青白珠，精准投入第 %d 列！" % (player_lane + 1), Color(0.42, 0.98, 0.92))
		request_dye_player_bead.emit(player_lane)
	else:
		spawn_popup("震晕!", Color(1.0, 0.90, 0.32))
	hitstop_requested.emit(0.06)
	camera_shake_requested.emit(0.26, 0.16)
	_enter_state(BossState.STUNNED, 1.80)


## B+LB 重钟爆弹弹反成功：轰飞 Boss 直撞最近黄铜翻盘闸，触发 90° 大翻盘！
func on_heavy_parried(from_pos: Vector3, aim_dir: Vector3 = Vector3.ZERO) -> void:
	if is_defeated:
		return
	var dir_x: float = signf(aim_dir.x)
	if absf(dir_x) < 0.1:
		dir_x = 1.0 if global_position.x >= from_pos.x else -1.0
	if absf(dir_x) < 0.1:
		dir_x = 1.0
	_knock_dir_x = dir_x
	spawn_popup("顶飞撞闸!", Color(1.0, 0.78, 0.24))
	boss_feedback.emit("当——！重钟轰飞算筹柜直撞翻盘闸！", Color(1.0, 0.80, 0.24))
	hitstop_requested.emit(0.07)
	camera_shake_requested.emit(0.40, 0.24)
	_enter_state(BossState.GATE_KNOCKBACK, 0.65)


func apply_stun(duration: float, _push_dir: Vector3 = Vector3.ZERO) -> void:
	if is_defeated:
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
	lbl.global_position = global_position + Vector3(0.0, 2.0, 1.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 1.4, 0.88).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.88).set_delay(0.28)
	tw.chain().tween_callback(lbl.queue_free)


func get_state_label() -> String:
	match state:
		BossState.DEFEATED:
			return "拱手致意（自由翻盘玩具！）"
		BossState.STUNNED:
			return "晕眩晃台灯（X/J 可白打 2 HP！）"
		BossState.DROP_AIM:
			return "瞄准第 %d 列投赤珠（X/J 可抽本体 2 伤）" % (_target_lane + 1)
		BossState.SWEEP_DESCEND, BossState.SWEEP_TELEGRAPH, BossState.SWEEP_ACTIVE:
			return "赤铜扫算波（轻 LB 弹反染青！）"
		BossState.HEAVY_DESCEND, BossState.HEAVY_TELEGRAPH, BossState.HEAVY_LUNGE:
			return "蓄力重推算盘（B+LB 顶飞撞闸！）"
		BossState.GATE_KNOCKBACK:
			return "轰飞撞翻盘闸中！"
		BossState.PHASE_FLIP_WINDUP:
			return "摇响翻盘铜钟！即将翻转大厅！"
		_:
			return "拨珠巡轨（X/J 投珠或抽本体 2 伤）"


func _update_visuals(delta: float) -> void:
	if _rig == null:
		return
	# 1. 性格小动作：头顶 7 颗算珠左右咔哒滑动
	for i in range(_abacus_beads.size()):
		var sway: float = sin(_anim_time * (2.2 + float(i) * 0.25) + float(i)) * 0.09
		if state == BossState.STUNNED or _hurt_flash_timer > 0.0:
			sway = sin(_anim_time * 24.0 + float(i)) * 0.16
		_abacus_beads[i].position.x = -1.05 + float(i) * 0.35 + sway

	# 2. 两只木质机械手：待机抛接 / 受惊护住绿台灯 / 谢幕拱手致意
	if _hand_l_pivot != null and _hand_r_pivot != null:
		var target_l: float = 0.25 + sin(_anim_time * 3.8) * 0.22
		var target_r: float = -0.25 - sin(_anim_time * 3.8) * 0.22
		if state == BossState.STUNNED or _hurt_flash_timer > 0.0:
			target_l = 2.05
			target_r = -2.05
		elif state == BossState.DEFEATED:
			target_l = -0.62 * _bow_progress
			target_r = 0.62 * _bow_progress
		elif state == BossState.PHASE_FLIP_WINDUP:
			target_l = 0.95 + sin(_anim_time * 22.0) * 0.3
			target_r = -0.95 - sin(_anim_time * 22.0) * 0.3
		_hand_l_pivot.rotation.z = lerp_angle(_hand_l_pivot.rotation.z, target_l, minf(1.0, delta * 12.0))
		_hand_r_pivot.rotation.z = lerp_angle(_hand_r_pivot.rotation.z, target_r, minf(1.0, delta * 12.0))

	# 3. 柜体受击闪白与绿台灯情绪色（P1 翡翠绿 → P2 夕阳赤金 → 谢幕暖奶油）
	if _body_mat != null:
		_body_mat.albedo_color = Color(1.0, 0.90, 0.72) if _hurt_flash_timer > 0.0 else Color(0.42, 0.24, 0.13)
	if _lamp_mat != null:
		if state == BossState.DEFEATED:
			_lamp_mat.albedo_color = Color(1.0, 0.94, 0.78)
			_lamp_mat.emission = Color(1.0, 0.88, 0.56)
			_lamp_mat.emission_energy_multiplier = 1.4
		elif phase == 2:
			_lamp_mat.albedo_color = Color(1.0, 0.48, 0.18)
			_lamp_mat.emission = Color(1.0, 0.38, 0.12)
			_lamp_mat.emission_energy_multiplier = 1.55
		else:
			_lamp_mat.albedo_color = Color(0.18, 0.68, 0.44)
			_lamp_mat.emission = Color(0.32, 0.92, 0.58)
			_lamp_mat.emission_energy_multiplier = 1.05

	# 4. 顶部翻盘铜钟摇晃
	if _top_bell != null and _bell_mat != null:
		if state == BossState.PHASE_FLIP_WINDUP:
			_top_bell.rotation.z = sin(_anim_time * 28.0) * 0.48
			_bell_mat.emission_energy_multiplier = 2.8
		elif state == BossState.STUNNED:
			_top_bell.rotation.z = sin(_anim_time * 14.0) * 0.24
			_bell_mat.emission_energy_multiplier = 0.8
		else:
			_top_bell.rotation.z = lerpf(_top_bell.rotation.z, 0.0, minf(1.0, delta * 8.0))
			_bell_mat.emission_energy_multiplier = 0.25

	# 5. 手里赤铜算珠预览
	if _held_copper_bead != null:
		_held_copper_bead.visible = has_holding_copper_orb and not is_defeated
		if _held_copper_bead.visible:
			_held_copper_bead.position.x = sin(_anim_time * 6.5) * 0.45
			_held_copper_bead.rotation.z += delta * 2.5

	# 6. 弹反预告光环（轻 LB 亮青金 vs 重 B+LB 炽橙金）
	if _warn_ring != null and _warn_ring_mat != null:
		var show_warn: bool = is_telegraphing and not is_defeated
		_warn_ring.visible = show_warn
		if show_warn:
			var pulse: float = 0.96 + 0.14 * sin(_anim_time * 20.0)
			_warn_ring.scale = Vector3(pulse, pulse, 1.0)
			if attack_weight == &"heavy":
				_warn_ring_mat.albedo_color = Color(1.0, 0.46, 0.14, 0.92)
			else:
				_warn_ring_mat.albedo_color = Color(0.42, 0.98, 0.92, 0.88)

	# 7. 柜体微倾/谢幕鞠躬/翻转木牌抖动
	if state == BossState.DEFEATED:
		_rig.rotation.x = lerpf(_rig.rotation.x, deg_to_rad(18.0) * _bow_progress, minf(1.0, delta * 6.0))
		_rig.rotation.z = lerpf(_rig.rotation.z, 0.0, minf(1.0, delta * 6.0))
	elif state == BossState.STUNNED:
		_rig.rotation.x = 0.0
		_rig.rotation.z = sin(_anim_time * 16.0) * 0.14
	else:
		_rig.rotation.x = 0.0
		_rig.rotation.z = clampf(-global_position.x * 0.008, -0.08, 0.08)
	if _counter_plate != null:
		_counter_plate.rotation.x = sin(_anim_time * 18.0) * 0.35 if _hurt_flash_timer > 0.0 else 0.0
