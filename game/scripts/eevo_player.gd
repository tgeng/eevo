class_name EevoPlayer
extends CharacterBody3D

## eevo 核心角色控制器（锁 XY 平面 z=0 · 自定义重力 · 极简纯几何可变形态）
## 已完整对齐 D-06 / D-17 / D-18 / D-20 / D-30 / D-31 / D-35 / D-36 / D-38 / D-39 / D-41 / D-51 / D-54 / D-55 / D-56 / D-57 / D-60 / D-62 / D-63：
## - A / Space：纯净跳跃（变高跳 + 0.12s 土狼/缓冲）、下落按住开伞漂浮、空中再按水母上冲（0.12~0.35s 节奏窗口 +20% 升力 & 耗能减半！）、拉环弹射
## - B / F：独立重态黑铁球（纯变重不挡命！禁走跳、平地微晃、斜坡滚动、三态撞墙、堵通风口；高速撞敌 2 伤）
## - X / J：专用朱砂红围巾三向鞭击（0 耗蓝，力竭可用！上/下劈/水平；空中下劈命中敌人或尖刺可 pogo 弹起并刷新二段冲刺）
## - RT / U：智能情景二合一（拉环 / 磁吸）——瞄准或在抓钩范围内拉黄铜把手（28/s 耗蓝直拉飞近）；贴近铁墙/导磁面时脚踝磁力环吸附攀爬倒走
## - Y / K：免费敲钟（0 耗蓝），发出扩散金色声波环与程序化合成小铜钟音！
## - LT / Q：爆槽大招（每次耗 1 格 100.0 爆槽，按 N 切换 4 种：洪钟震波 / 裂空鸣炮 / 金钟回春 / 千钧流星！）
## - LB / L：纯缩钟 / 轻弹反（0 耗蓝！力竭可用，成功零后摇回满蓝并解除力竭！0.28s 窗；空挥失败进入 0.16s 短后摇，总间隔 0.44s）
## - B + LB：重钟弹反（0.28s 窗；空挥失败进入 0.24s 后摇，总间隔 0.52s；成功零后摇！支持先按 LB 后 0.12s 内补按 B 升格，总窗封顶 0.32s）
## - RB / Shift：前期短距水平冲刺；后期（默认开启，V 键可切对比）全向冲刺 + 按住持续喷气；LB+RB = 缩钟弹反冲刺；B+RB = 黑铁球全向持续喷气重撞（D-39）！

signal stats_changed
signal state_feedback(message: String, accent_color: Color)
signal chime_started
signal chime_stopped
signal flipper_pulse_triggered
signal camera_shake_requested(strength: float, duration: float)
signal hitstop_requested(duration: float)
signal respawn_flash_requested

const MAX_HP: int = 5
const MAX_NORMAL_ENERGY: float = 100.0
const SWALLOW_AIM_DURATION: float = 1.0
const SWALLOW_SLOW_TIME_SCALE: float = 0.0
const SWALLOW_SPIT_SPEED: float = 17.5
const ATTACK_COOLDOWN: float = 0.28
const ATTACK_POGO_SPEED: float = 12.8
const ULTIMATE_COST: float = 100.0
const ULTIMATE_NAMES: Array[String] = ["洪钟震波", "裂空鸣炮", "金钟回春", "千钧流星"]

# 双层弹反固定数值（轻弹反按 Ori 友好标尺放宽至 0.28s；失败带短后摇，精确成功绝对零后摇！）
const LIGHT_PARRY_WINDOW: float = 0.28
const LIGHT_PARRY_WHIFF_RECOVERY: float = 0.16
const LIGHT_PARRY_COOLDOWN: float = LIGHT_PARRY_WINDOW + LIGHT_PARRY_WHIFF_RECOVERY
const HEAVY_PARRY_WINDOW: float = 0.28
const HEAVY_PARRY_WHIFF_RECOVERY: float = 0.24
const HEAVY_PARRY_COOLDOWN: float = HEAVY_PARRY_WINDOW + HEAVY_PARRY_WHIFF_RECOVERY
const HEAVY_UPGRADE_GRACE: float = 0.12
const HEAVY_UPGRADE_TOTAL_CAP: float = 0.32
const LIGHT_VS_HEAVY_DRAIN_RATIO: float = 0.40
const LIGHT_VS_HEAVY_KNOCK_SPEED: float = 16.0
const LIGHT_VS_HEAVY_KNOCK_TIME: float = 0.25

# 弹球狂欢态（Pinball Rally）物理护栏
const PINBALL_NO_DAMP_UNTIL: float = 2.2
const PINBALL_LINEAR_DAMP: float = 1.6
const PINBALL_DEFAULT_DURATION: float = 3.4
const PINBALL_MAX_DURATION: float = 5.0
const PINBALL_MIN_SPEED: float = 12.0
const PINBALL_MAX_SPEED: float = 32.0
const PINBALL_BANANA_ACCEL: float = 18.0

# 被动弹射统一门槛：必须有真实初速度（下落/冲撞/弹飞）才弹，原地站着按 B 绝不抽搐起弹
const PLAYER_BOUNCE_MIN_SPEED: float = 5.5
const ORANGE_BOUNCE_MIN_NORMAL_SPEED: float = 0.8

# D-76 / D-79：0.0g 零重力瓷铃铛转向与大气双态水母/张伞刹车参数（3D XY 平面正上方为 (0, +1)，注意勿用 2D 的 Vector2.UP=(0,-1)！）
const ZERO_G_UP := Vector2(0.0, 1.0)
const ZERO_G_AIM_TURN_SPEED: float = 16.0
const ZERO_G_AIR_BRAKE_DECEL: float = 28.0 # 有空气 0g 按住 A 张伞高阻力快刹车（0.35s 内 11.4 -> ~2.0 m/s）
const ZERO_G_AIR_COAST_DECEL: float = 2.4 # 有空气 0g 松开 A 收伞空气阻力自然减速（~4.7s 停稳）
const ZERO_G_VACUUM_DAMP: float = 0.0 # 真空 0g 完全无空气阻力，零减速纯惯性漂浮

# 移动与跳跃参数（参考 Ori：起步急刹干脆，空中灵活不发飘）
@export var gravity_dir: Vector3 = Vector3(0.0, -1.0, 0.0)
@export var gravity_strength: float = 34.0
@export var in_vacuum: bool = false # D-79：真空标志（默认 false = 有空气增压态）
@export var run_speed: float = 9.4
@export var ground_accel: float = 84.0
@export var ground_decel: float = 96.0
@export var air_accel: float = 56.0
@export var air_decel: float = 24.0
@export var jump_speed: float = 14.8
@export var coyote_time: float = 0.12
@export var jump_buffer_time: float = 0.12

# 能力参数
@export var glide_max_fall: float = 3.6
@export var glide_drain: float = 22.0
@export var jelly_boost: float = 11.4
@export var jelly_cost: float = 18.0
@export var tuck_drain: float = 0.0
@export var iron_drain: float = 16.0
@export var iron_fall_mult: float = 1.95
@export var iron_block_drain_ratio: float = 0.45
# 白盒弹球厅启用后，按 Y 仅触发轻快铜拨信号（0.15s），屏蔽 2.6s 长钟声与大金环
@export var flipper_override_active: bool = false
# D-56：冲刺/喷气显著高耗能，满蓝距离不超过水母 (~10.5m) / 开伞 (~42.7m)
@export var dash_speed: float = 20.5
@export var dash_duration: float = 0.16
@export var dash_cost: float = 38.0 # 满蓝最多连冲 2 次 (~6.6m)
@export var jet_speed: float = 24.0
@export var jet_duration: float = 0.20
@export var jet_cost: float = 50.0 # 满蓝最多 2 发 (~9.6m)
@export var jet_mode_unlocked: bool = true # D-33：默认开启后期全向持续喷气，按 V 切回前期短冲
@export var jet_continuous_drain: float = 210.0 # 满蓝 ~0.48s ≈ 9.8m（< 水母与开伞！）
@export var iron_jet_continuous_drain: float = 250.0 # 满蓝 ~0.40s ≈ 9.6m（< 水母与开伞！）
@export var magnet_move_speed: float = 5.4
@export var magnet_move_drain: float = 16.0
@export var magnet_detect_distance: float = 0.92
# D-41 / D-51 / D-62 / D-96：朱砂红围巾拉环（RT/U 与磁吸二合一，阻尼弹簧直拉，按住不松则在环周来回弹至停稳）
@export var grapple_range: float = 8.8
@export var grapple_pull_speed: float = 21.0
@export var grapple_pull_accel: float = 95.0
@export var grapple_spring_stiffness: float = 50.0
@export var grapple_spring_damping: float = 4.0
@export var grapple_max_speed: float = 24.0
@export var grapple_pull_drain: float = 28.0
@export var grapple_arrive_distance: float = 1.25
@export var grapple_arrive_pop_up: float = 10.5
@export var swing_jump_up: float = 13.8
# D-62：装备可切换的 4 种爆槽大招（每次耗 1 格 100.0 爆槽）
enum UltimateType { SHOCKWAVE, CANNON, HEAL, METEOR }
@export var equipped_ultimate: UltimateType = UltimateType.SHOCKWAVE

# D-36：可变普通能量上限 & 百分比静止回能参数（默认 5.0 秒从 0% 回满至 100%，即 20% / 秒）
@export var max_normal_energy: float = MAX_NORMAL_ENERGY
@export var base_regen_duration: float = 5.0
@export var regen_duration_multiplier: float = 1.0 # 越小回能越快，例如 0.6 表示回满耗时缩短 40%

enum MoveState { NORMAL, GLIDE, JELLY, BELL_TUCK, IRON_BALL, DASH, IRON_JET, MAGNET, SWING, RESPAWN }

var audio_chime: AudioChime = null

# 角色数值状态
var hp: int = MAX_HP
var normal_energy: float = MAX_NORMAL_ENERGY
var overcharge_max: int = 1
var overcharge_energy: float = 0.0 # 每 100.0 = 1 格爆槽（永不自动消退！）
var in_power_zone: bool = false
var energy_exhausted: bool = false
var is_regenerating: bool = false
var current_state: MoveState = MoveState.NORMAL
var respawn_position: Vector3 = Vector3(-18.5, 1.0, 0.0)
var facing: float = 1.0
var is_chiming: bool = false

# 内部计时器与状态标记
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _energy_regen_delay: float = 0.0
var _parry_window_timer: float = 0.0
var _parry_tier: StringName = &""
var _parry_cooldown_timer: float = 0.0
var _parry_whiff_recovery_timer: float = 0.0
var _parry_hit_success: bool = false
var _parry_elapsed: float = 0.0
var _heavy_upgrade_grace_timer: float = 0.0
var _guard_break_knock_timer: float = 0.0
var _guard_break_knock_vel: Vector3 = Vector3.ZERO
var _resonance_stun_timer: float = 0.0
var _resonance_stun_reason: String = ""
var _pinball_rally_active: bool = false
var _pinball_rally_timer: float = 0.0
var _pinball_rally_duration: float = PINBALL_DEFAULT_DURATION
var _rally_trail_timer: float = 0.0
var _dash_timer: float = 0.0
var _dash_cooldown: float = 0.0
var _air_dash_available: bool = true
var _jet_timer: float = 0.0
var _continuous_jet_active: bool = false
var _continuous_jet_is_iron: bool = false
var _jet_lock_until_release: bool = false
var _dash_was_pressed: bool = false
var _iron_ball_was_pressed: bool = false
var _tuck_was_pressed: bool = false
var _jump_was_pressed: bool = false
var _chime_was_pressed: bool = false
var _jet_dir: Vector3 = Vector3(1.0, 0.0, 0.0)
var _invuln_timer: float = 0.0
var _respawn_timer: float = 0.0
var _chime_timer: float = 0.0
var _jelly_pulse_timer: float = 0.0
var _jelly_rhythm_timer: float = 9.0 # 距上次收翅/结束水母动作的时间
var _was_gliding: bool = false
var _zero_g_aim_dir: Vector2 = ZERO_G_UP # D-76：0.0g 下瓷铃铛指向（松键后保持最后朝向）
var _afterimage_timer: float = 0.0
var _bounce_unsnap_timer: float = 0.0
var _wobble_time: float = 0.0
var _creak_cooldown: float = 0.0
var _enemy_hit_cooldown: float = 0.0
var _chime_ring_progress: float = 0.0
var _anim_time: float = 0.0
var _last_bounce_wall: Node = null
var _bounce_same_wall_cd: float = 0.0
var _bounce_dir_lock_timer: float = 0.0 # D-39：弹墙后短暂锁定反射方向，避免持续推方向键下一帧立刻覆写反弹
var _last_orange_bounce_type: StringName = &"" # 记录最近一次橙墙弹射类型（&"orange_bounce" / &"orange_parry_boost"）
var _iron_impact_cd: float = 0.0 # D-39：持续铁球喷气顶铁墙时防每帧重复触发撞击音效/火星/顿帧
var _magnet_normal: Vector3 = Vector3.UP
var _magnet_surface: WallSurface = null
var _magnet_is_moving: bool = false
var _magnet_jump_warn_cd: float = 0.0
var _magnet_ankle_arc_l: MeshInstance3D = null
var _magnet_ankle_arc_r: MeshInstance3D = null
var _tether_was_pressed: bool = false
var _tether_lock_until_release: bool = false
var _swing_anchor: GrappleAnchor = null
var _scarf_tether: MeshInstance3D = null
# D-62：X/J 三向鞭击与 LT/Q 爆槽大招状态
var _attack_was_pressed: bool = false
var _attack_cooldown: float = 0.0
var _ultimate_was_pressed: bool = false
var _meteor_active: bool = false
var _meteor_hop_timer: float = 0.0
var _meteor_safety_timer: float = 0.0
var _meteor_hit_solid: bool = false
var _meteor_dir: Vector3 = Vector3.DOWN
# D-60：吞弹真时停 360° 瞄准反吐状态（以真实墙上时钟驱动，防 time_scale=0 冻住倒计时）
var has_swallowed_projectile: bool = false
var _swallow_aim_timer: float = 0.0
var _swallow_last_ticks_usec: int = 0
var _swallow_require_tuck_release: bool = false
var _swallow_chime_was_down: bool = false
var _swallow_dash_was_down: bool = false
var _swallow_suppress_chime_frame: bool = false
var _swallow_suppress_dash_frame: bool = false
var _swallow_last_aim_dir: Vector2 = Vector2.RIGHT
var _swallow_aim_arrow: Node3D = null
var _swallow_arrow_mat: StandardMaterial3D = null

# 形态子部件（纯 MeshInstance3D 可变造型）
var _normal_col: CollisionShape3D
var _iron_col: CollisionShape3D
var _visual_root: Node3D
var _normal_rig: Node3D
var _bell_head: MeshInstance3D
var _waist_ring_mat: StandardMaterial3D
var _pendulum_pivot: Node3D
var _eye_mat: StandardMaterial3D
var _body_mesh: MeshInstance3D
var _left_leg: MeshInstance3D
var _right_leg: MeshInstance3D
var _scarf_root: Node3D
var _scarf_wing_l: MeshInstance3D
var _scarf_wing_r: MeshInstance3D
var _iron_ball_root: Node3D
var _iron_wobble_pivot: Node3D
var _iron_bell_cap: Node3D
var _heavy_bell_shield: Node3D = null
var _popup_font: SystemFont = null
var _parry_ring: MeshInstance3D
var _parry_ring_tween: Tween = null
var _jelly_ring: MeshInstance3D
var _jelly_ring_tween: Tween = null
var _chime_ring: MeshInstance3D
var _chime_ring_2: MeshInstance3D
var _jet_cone: MeshInstance3D


func _ready() -> void:
	add_to_group(&"player")
	axis_lock_linear_z = true
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.28
	up_direction = Vector3(0.0, 1.0, 0.0)
	normal_energy = max_normal_energy
	respawn_position = global_position
	_bind_nodes()
	_setup_magnet_ankle_arcs()
	_setup_iron_bell_cap()
	_setup_heavy_bell_shield()
	_setup_scarf_tether()
	_setup_swallow_aim_arrow()
	_init_popup_font()
	_apply_collider_mode(false)
	_update_visuals(0.016)
	stats_changed.emit()


func _exit_tree() -> void:
	if has_swallowed_projectile:
		has_swallowed_projectile = false
		Engine.time_scale = 1.0


func _bind_nodes() -> void:
	_normal_col = get_node_or_null("NormalCollider") as CollisionShape3D
	_iron_col = get_node_or_null("IronBallCollider") as CollisionShape3D
	_visual_root = get_node_or_null("VisualRoot") as Node3D
	_normal_rig = get_node_or_null("VisualRoot/NormalRig") as Node3D
	_bell_head = get_node_or_null("VisualRoot/NormalRig/BellHead") as MeshInstance3D
	var waist := get_node_or_null("VisualRoot/NormalRig/BellHead/KintsugiRing") as MeshInstance3D
	if waist != null:
		_waist_ring_mat = waist.get_surface_override_material(0) as StandardMaterial3D
	_pendulum_pivot = get_node_or_null("VisualRoot/NormalRig/PendulumPivot") as Node3D
	var eye := get_node_or_null("VisualRoot/NormalRig/PendulumPivot/PendulumEye") as MeshInstance3D
	if eye != null:
		_eye_mat = eye.get_surface_override_material(0) as StandardMaterial3D
	_body_mesh = get_node_or_null("VisualRoot/NormalRig/BodyDrop") as MeshInstance3D
	_left_leg = get_node_or_null("VisualRoot/NormalRig/LeftLeg") as MeshInstance3D
	_right_leg = get_node_or_null("VisualRoot/NormalRig/RightLeg") as MeshInstance3D
	_scarf_root = get_node_or_null("VisualRoot/NormalRig/ScarfRoot") as Node3D
	_scarf_wing_l = get_node_or_null("VisualRoot/NormalRig/ScarfRoot/WingLeft") as MeshInstance3D
	_scarf_wing_r = get_node_or_null("VisualRoot/NormalRig/ScarfRoot/WingRight") as MeshInstance3D
	_iron_ball_root = get_node_or_null("VisualRoot/IronBallRoot") as Node3D
	_iron_wobble_pivot = get_node_or_null("VisualRoot/IronBallRoot/WobblePivot") as Node3D
	_parry_ring = get_node_or_null("VFX/ParryRing") as MeshInstance3D
	_jelly_ring = get_node_or_null("VFX/JellyRing") as MeshInstance3D
	_chime_ring = get_node_or_null("VFX/ChimeRing") as MeshInstance3D
	_chime_ring_2 = get_node_or_null("VFX/ChimeRing2") as MeshInstance3D
	_jet_cone = get_node_or_null("VFX/JetCone") as MeshInstance3D
	if _iron_ball_root != null:
		_iron_ball_root.visible = false
	if _parry_ring != null:
		_parry_ring.visible = false
	if _jelly_ring != null:
		_jelly_ring.visible = false
	if _chime_ring != null:
		_chime_ring.visible = false
	if _chime_ring_2 != null:
		_chime_ring_2.visible = false
	if _jet_cone != null:
		_jet_cone.visible = false


## D-53：把瓷白铃铛（含红围巾束带与发光金缮能量环）独立挂在 IronBallRoot 下不随黑球滚动，始终稳稳顶在球正上方！
func _setup_iron_bell_cap() -> void:
	if _iron_ball_root == null:
		return
	# 隐藏旧版绑在 WobblePivot 下会跟着打滚埋地底的 PorcelainCap / TightRedBand
	if _iron_wobble_pivot != null:
		for child_name in ["PorcelainCap", "TightRedBand"]:
			var old_part := _iron_wobble_pivot.get_node_or_null(child_name) as Node3D
			if old_part != null:
				old_part.visible = false
	_iron_bell_cap = Node3D.new()
	_iron_bell_cap.name = "IronBellCap"
	_iron_bell_cap.position = Vector3(0.0, 0.36, 0.0)
	_iron_ball_root.add_child(_iron_bell_cap)

	var bell := MeshInstance3D.new()
	if _bell_head != null and _bell_head.mesh != null:
		bell.mesh = _bell_head.mesh
		var bell_mat := _bell_head.get_surface_override_material(0)
		if bell_mat != null:
			bell.material_override = bell_mat
	else:
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.22
		cyl.bottom_radius = 0.44
		cyl.height = 0.46
		bell.mesh = cyl
	bell.scale = Vector3(0.98, 0.72, 0.98)
	bell.position = Vector3(0.0, 0.14, 0.0)
	_iron_bell_cap.add_child(bell)

	# 顶部小铜提环
	var loop := MeshInstance3D.new()
	var loop_mesh := TorusMesh.new()
	loop_mesh.inner_radius = 0.07
	loop_mesh.outer_radius = 0.11
	loop.mesh = loop_mesh
	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.88, 0.72, 0.34)
	brass_mat.metallic = 0.78
	brass_mat.roughness = 0.28
	loop.material_override = brass_mat
	loop.position = Vector3(0.0, 0.40, 0.0)
	_iron_bell_cap.add_child(loop)

	# 钟沿朱红束带
	var band := MeshInstance3D.new()
	var band_mesh := TorusMesh.new()
	band_mesh.inner_radius = 0.35
	band_mesh.outer_radius = 0.41
	band.mesh = band_mesh
	band.rotation.x = deg_to_rad(90.0)
	var red_mat := StandardMaterial3D.new()
	red_mat.albedo_color = Color(0.79, 0.27, 0.19)
	red_mat.roughness = 0.68
	band.material_override = red_mat
	band.position = Vector3(0.0, -0.02, 0.0)
	_iron_bell_cap.add_child(band)

	# 复用发光金缮能量环（身体即 UI：变球滚动时依然看得见蓝量/力竭/爆槽！）
	var ring := MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.30
	ring_mesh.outer_radius = 0.34
	ring.mesh = ring_mesh
	ring.rotation.x = deg_to_rad(90.0)
	ring.position = Vector3(0.0, 0.06, 0.0)
	if _waist_ring_mat != null:
		ring.material_override = _waist_ring_mat
	_iron_bell_cap.add_child(ring)


## 重钟弹反（B+LB）专属熔金厚钟罩：宽一圈双层发光金环，清晰区分纯 B 小瓷钟与纯 LB 轻铃铛
func _setup_heavy_bell_shield() -> void:
	if _iron_bell_cap == null or _heavy_bell_shield != null:
		return
	_heavy_bell_shield = Node3D.new()
	_heavy_bell_shield.name = "HeavyMoltenBellShield"
	_heavy_bell_shield.visible = false
	_iron_bell_cap.add_child(_heavy_bell_shield)

	var molten_mat := StandardMaterial3D.new()
	molten_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	molten_mat.albedo_color = Color(1.0, 0.78, 0.22, 0.88)
	molten_mat.metallic = 0.78
	molten_mat.roughness = 0.18
	molten_mat.emission_enabled = true
	molten_mat.emission = Color(1.0, 0.68, 0.14)
	molten_mat.emission_energy_multiplier = 3.2

	# 宽大厚重的熔金钟裙半罩（下沿让出半露的黑铁球）
	var hood := MeshInstance3D.new()
	var hood_cyl := CylinderMesh.new()
	hood_cyl.top_radius = 0.34
	hood_cyl.bottom_radius = 0.74
	hood_cyl.height = 0.44
	hood_cyl.radial_segments = 24
	hood.mesh = hood_cyl
	hood.position = Vector3(0.0, 0.14, 0.0)
	hood.set_surface_override_material(0, molten_mat)
	_heavy_bell_shield.add_child(hood)

	# 下缘粗熔金光环
	var rim_lower := MeshInstance3D.new()
	var rim_mesh := TorusMesh.new()
	rim_mesh.inner_radius = 0.68
	rim_mesh.outer_radius = 0.84
	rim_mesh.rings = 28
	rim_mesh.ring_segments = 10
	rim_lower.mesh = rim_mesh
	rim_lower.rotation.x = deg_to_rad(90.0)
	rim_lower.position = Vector3(0.0, -0.05, 0.0)
	rim_lower.set_surface_override_material(0, molten_mat)
	_heavy_bell_shield.add_child(rim_lower)

	# 上腰双道熔金波纹环
	var rim_upper := MeshInstance3D.new()
	var rim_mesh_2 := TorusMesh.new()
	rim_mesh_2.inner_radius = 0.48
	rim_mesh_2.outer_radius = 0.60
	rim_mesh_2.rings = 24
	rim_mesh_2.ring_segments = 10
	rim_upper.mesh = rim_mesh_2
	rim_upper.rotation.x = deg_to_rad(90.0)
	rim_upper.position = Vector3(0.0, 0.18, 0.0)
	rim_upper.set_surface_override_material(0, molten_mat)
	_heavy_bell_shield.add_child(rim_upper)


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


## 在主角头顶生成极短的世界空间提示飘字（例如破钟警示 [B+LB]）
func _spawn_world_popup(text: String, color: Color, y_offset: float = 1.45, duration: float = 0.92) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 44
	lbl.pixel_size = 0.011
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.outline_size = 8
	lbl.outline_modulate = Color(0.05, 0.07, 0.11, 0.95)
	lbl.modulate = color
	if _popup_font != null:
		lbl.font = _popup_font
	lbl.top_level = true
	parent_node.add_child(lbl)
	lbl.global_position = Vector3(global_position.x, global_position.y + y_offset, 0.65)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 0.95, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, duration).set_delay(duration * 0.35)
	tw.chain().tween_callback(lbl.queue_free)


## 在左右脚踝底端挂上极简青蓝发光圆环（平时隐藏，进入 MAGNET 时亮起，零 .tscn 改动）
func _setup_magnet_ankle_arcs() -> void:
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.052
	ring_mesh.outer_radius = 0.088
	ring_mesh.rings = 16
	ring_mesh.ring_segments = 8

	var ring_mat := StandardMaterial3D.new()
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(0.28, 0.92, 0.90, 0.92)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(0.24, 0.88, 0.86)
	ring_mat.emission_energy_multiplier = 2.0

	if _left_leg != null and _magnet_ankle_arc_l == null:
		_magnet_ankle_arc_l = MeshInstance3D.new()
		_magnet_ankle_arc_l.name = "MagnetAnkleArcL"
		_magnet_ankle_arc_l.mesh = ring_mesh
		_magnet_ankle_arc_l.position = Vector3(0.0, -0.14, 0.0)
		_magnet_ankle_arc_l.set_surface_override_material(0, ring_mat)
		_magnet_ankle_arc_l.visible = false
		_left_leg.add_child(_magnet_ankle_arc_l)

	if _right_leg != null and _magnet_ankle_arc_r == null:
		_magnet_ankle_arc_r = MeshInstance3D.new()
		_magnet_ankle_arc_r.name = "MagnetAnkleArcR"
		_magnet_ankle_arc_r.mesh = ring_mesh
		_magnet_ankle_arc_r.position = Vector3(0.0, -0.14, 0.0)
		_magnet_ankle_arc_r.set_surface_override_material(0, ring_mat)
		_magnet_ankle_arc_r.visible = false
		_right_leg.add_child(_magnet_ankle_arc_r)


## 动态创建朱砂红围巾拉环绳索（top_level 世界空间绘制，零 .tscn 改动）
func _setup_scarf_tether() -> void:
	if _scarf_tether == null:
		_scarf_tether = MeshInstance3D.new()
		_scarf_tether.name = "ScarfTether"
		_scarf_tether.top_level = true
		var box := BoxMesh.new()
		box.size = Vector3(1.0, 0.11, 0.07)
		_scarf_tether.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.79, 0.27, 0.19)
		mat.roughness = 0.65
		mat.emission_enabled = true
		mat.emission = Color(0.95, 0.72, 0.28)
		mat.emission_energy_multiplier = 0.65
		_scarf_tether.set_surface_override_material(0, mat)
		_scarf_tether.visible = false
		add_child(_scarf_tether)


## D-60：动态创建吞弹 360° 瞄准发光金青箭头（零 .tscn 改动）
func _setup_swallow_aim_arrow() -> void:
	if _swallow_aim_arrow != null:
		return
	_swallow_aim_arrow = Node3D.new()
	_swallow_aim_arrow.name = "SwallowAimArrow"
	_swallow_aim_arrow.visible = false
	add_child(_swallow_aim_arrow)

	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.92, 0.34, 0.95)
	mat.emission_enabled = true
	mat.emission = Color(0.46, 0.96, 0.90)
	mat.emission_energy_multiplier = 2.8
	_swallow_arrow_mat = mat

	# 钟口内闪烁的吞入光弹核心
	var core := MeshInstance3D.new()
	core.name = "SwallowedOrbCore"
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.22
	core_mesh.height = 0.44
	core.mesh = core_mesh
	core.position = Vector3(0.56, 0.0, 0.46)
	core.set_surface_override_material(0, mat)
	_swallow_aim_arrow.add_child(core)

	# 箭杆
	var shaft := MeshInstance3D.new()
	shaft.name = "ArrowShaft"
	var shaft_mesh := BoxMesh.new()
	shaft_mesh.size = Vector3(1.12, 0.14, 0.08)
	shaft.mesh = shaft_mesh
	shaft.position = Vector3(1.14, 0.0, 0.46)
	shaft.set_surface_override_material(0, mat)
	_swallow_aim_arrow.add_child(shaft)

	# 箭头尖端
	var tip := MeshInstance3D.new()
	tip.name = "ArrowTip"
	var tip_mesh := CylinderMesh.new()
	tip_mesh.top_radius = 0.0
	tip_mesh.bottom_radius = 0.30
	tip_mesh.height = 0.50
	tip.mesh = tip_mesh
	tip.rotation = Vector3(0.0, 0.0, -PI * 0.5)
	tip.position = Vector3(1.86, 0.0, 0.46)
	tip.set_surface_override_material(0, mat)
	_swallow_aim_arrow.add_child(tip)


func _process(_delta: float) -> void:
	# D-60：time_scale == 0.0 时 delta 也是 0.0，所以必须用真实墙上时钟推进时停倒计时与箭头缩短！
	if has_swallowed_projectile and current_state != MoveState.RESPAWN:
		var now_usec: int = Time.get_ticks_usec()
		var raw_dt: float = clampf(float(now_usec - _swallow_last_ticks_usec) / 1000000.0, 0.0, 0.1)
		_swallow_last_ticks_usec = now_usec
		_tick_swallow_freeze(raw_dt)


func _physics_process(delta: float) -> void:
	_anim_time += delta

	# 掉刺 / 归零血量的 0.35s 无损闪光复活流程（D-06）
	if current_state == MoveState.RESPAWN:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_finish_respawn()
		_update_visuals(delta)
		return

	# 真时停期间同步采样一次方向与松键边沿（不重复扣墙上时间，确保无头测试帧内秒响应）
	if has_swallowed_projectile:
		_tick_swallow_freeze(0.0)
		if has_swallowed_projectile:
			_update_visuals(0.0)
			return

	_tick_timers(delta)

	# 骨牌连锁共振定身：期间禁止主动移动/跳跃/冲刺/攻击，但保留重力平稳落地
	if _resonance_stun_timer > 0.0:
		velocity.x = move_toward(velocity.x, 0.0, 48.0 * delta)
		if not _is_zero_g():
			velocity += gravity_dir * gravity_strength * delta
			velocity.y = maxf(velocity.y, -28.0)
		move_and_slide()
		if _visual_root != null:
			_visual_root.position.x = sin(_resonance_stun_timer * 58.0) * 0.08
		_update_visuals(delta)
		return
	elif _visual_root != null and absf(_visual_root.position.x) > 0.001:
		_visual_root.position.x = 0.0

	if not in_power_zone and not energy_exhausted and (normal_energy + overcharge_energy) <= 0.001:
		normal_energy = 0.0
		overcharge_energy = 0.0
		_enter_exhausted_state()

	var move_x: float = Input.get_axis(&"move_left", &"move_right")
	var aim_input: Vector2 = get_dash_aim_vector()
	_update_zero_g_aim(delta, aim_input)
	var holding_down: bool = Input.is_action_pressed(&"move_down")
	var holding_iron_ball: bool = is_holding_iron_ball()
	var just_iron_ball: bool = Input.is_action_just_pressed(&"iron_ball") or (holding_iron_ball and not _iron_ball_was_pressed)
	_iron_ball_was_pressed = holding_iron_ball
	var holding_tuck: bool = Input.is_action_pressed(&"bell_tuck")
	var just_tuck: bool = Input.is_action_just_pressed(&"bell_tuck") or (holding_tuck and not _tuck_was_pressed)
	_tuck_was_pressed = holding_tuck
	var holding_dash: bool = Input.is_action_pressed(&"dash_jet")
	var just_dash: bool = Input.is_action_just_pressed(&"dash_jet") or (holding_dash and not _dash_was_pressed)
	_dash_was_pressed = holding_dash
	var holding_chime: bool = Input.is_action_pressed(&"chime")
	var just_chime: bool = Input.is_action_just_pressed(&"chime") or (holding_chime and not _chime_was_pressed)
	_chime_was_pressed = holding_chime
	var holding_jump: bool = Input.is_action_pressed(&"jump_glide")
	# 严格单边沿检测：避免无头测试/高帧率下 is_action_just_pressed 跨帧重复触发（保留 <1 帧超短点按兜底）
	var just_jump: bool = (not _jump_was_pressed) and (holding_jump or Input.is_action_just_pressed(&"jump_glide"))
	_jump_was_pressed = holding_jump
	var released_jump: bool = Input.is_action_just_released(&"jump_glide")
	var holding_tether_magnet: bool = Input.is_action_pressed(&"tether_magnet")
	var just_tether_magnet: bool = (not _tether_was_pressed) and (holding_tether_magnet or Input.is_action_just_pressed(&"tether_magnet"))
	_tether_was_pressed = holding_tether_magnet
	var holding_attack: bool = Input.is_action_pressed(&"attack")
	var just_attack: bool = (not _attack_was_pressed) and (holding_attack or Input.is_action_just_pressed(&"attack"))
	_attack_was_pressed = holding_attack
	var holding_ultimate: bool = Input.is_action_pressed(&"ultimate")
	var just_ultimate: bool = (not _ultimate_was_pressed) and (holding_ultimate or Input.is_action_just_pressed(&"ultimate"))
	_ultimate_was_pressed = holding_ultimate

	if not holding_dash:
		_jet_lock_until_release = false
	if not holding_tether_magnet:
		_tether_lock_until_release = false

	# D-60：消费由真时停结束瞬时触发的单帧按键屏蔽标记
	var suppress_chime: bool = _swallow_suppress_chime_frame
	var suppress_dash: bool = _swallow_suppress_dash_frame
	_swallow_suppress_chime_frame = false
	_swallow_suppress_dash_frame = false

	var in_whiff_recovery: bool = is_parry_whiff_locked()

	if not suppress_chime:
		_handle_chime_input(just_chime)

	if absf(move_x) > 0.1 and not in_whiff_recovery and current_state != MoveState.IRON_BALL and current_state != MoveState.BELL_TUCK and current_state != MoveState.MAGNET:
		facing = 1.0 if move_x > 0.0 else -1.0

	# D-62：X / J 专用朱砂红围巾三向鞭击（0 耗蓝，力竭亦可随时挥鞭；弹反空挥后摇期间禁止出招！）
	if just_attack and _attack_cooldown <= 0.0 and not in_whiff_recovery:
		_perform_whip_attack(aim_input)

	# D-62：LT / Q 爆槽大招（每次耗 1 格 100.0 爆槽，按 N 切换 4 种！）
	if just_ultimate and not in_whiff_recovery:
		trigger_ultimate(aim_input)

	# 每帧刷新黄铜把手锁定准星（与 RT/U 智能二合一判定保持 100% 一致）
	var tether_choice: Dictionary = _resolve_tether_magnet_choice(aim_input)
	_refresh_anchor_reticles(tether_choice.get("anchor") as GrappleAnchor)

	# 1.5 D-62：RT / U 智能二合一（优先瞄准/空中的黄铜把手拉扯，否则贴墙吸附导磁/铁墙）
	var can_use_energy: bool = _has_any_energy()
	if just_tether_magnet and not in_whiff_recovery and not _tether_lock_until_release and current_state != MoveState.SWING and current_state != MoveState.MAGNET:
		if not can_use_energy:
			if not tether_choice.is_empty():
				state_feedback.emit("能量耗尽中，需完全静止回满才可拉环或磁吸", Color(0.95, 0.42, 0.36))
		elif tether_choice.get("mode", "") == "anchor":
			_begin_swing(tether_choice.get("anchor") as GrappleAnchor)
		elif tether_choice.get("mode", "") == "magnet":
			_enter_magnet(tether_choice.get("hit") as Dictionary)

	# 记录土狼时间 & 跳跃缓冲（D-57：有能量时 B/LB/磁吸/拉环禁跳；力竭时 LB 不锁跳跃；空挥后摇期间禁跳）
	var allow_tuck_block_jump: bool = in_whiff_recovery or ((holding_iron_ball or holding_tuck) and can_use_energy) or (current_state == MoveState.MAGNET and holding_tether_magnet and can_use_energy) or current_state == MoveState.SWING
	if is_on_floor():
		_coyote_timer = coyote_time
		_air_dash_available = true
	if just_jump and not allow_tuck_block_jump:
		_jump_buffer_timer = jump_buffer_time
	elif allow_tuck_block_jump:
		_jump_buffer_timer = 0.0

	var want_iron_ball: bool = can_use_energy and holding_iron_ball
	# 轻弹反（单按 LB）0 耗蓝且力竭时仍可用！但力竭时按住 B+LB 依然禁用重铁球/重钟
	var want_bell_tuck: bool = holding_tuck and not holding_iron_ball

	# 1. 按下 LB / L：永远免费掐停 Y/K 钟声；精确成功零后摇，空挥失败进入短后摇期间禁止再开弹反窗
	if just_tuck:
		_handle_parry_button_press(holding_iron_ball, can_use_energy)

	# 1.2. 双向升格宽容窗：仍按住 LB 且 0.12s 内补按 B（有能量时），自动升格为重钟窗（总有效窗封顶 0.32s）
	if _can_upgrade_light_parry(holding_tuck, holding_iron_ball, can_use_energy):
		_upgrade_light_to_heavy_parry()
		_check_melee_parry_enemy()

	# 1.5 弹球狂欢态仅在按住 B 时维持：松开 B 立刻退出并恢复自由操控（Boss 仍继续乱弹）
	if _pinball_rally_active and not holding_iron_ball:
		exit_pinball_rally(true)

	# 2. 冲刺 / 喷气触发（D-33 / D-57：空挥后摇期间禁止起冲/喷气！）
	var combo_jet: bool = (not suppress_dash) and ((holding_iron_ball and just_dash) or (holding_dash and just_iron_ball))
	if not _pinball_rally_active:
		if jet_mode_unlocked:
			if not holding_dash:
				if _continuous_jet_active:
					_stop_continuous_jet(false, holding_iron_ball, holding_tuck)
			elif not in_whiff_recovery and not suppress_dash and not _jet_lock_until_release and not _continuous_jet_active and _has_any_energy():
				_start_continuous_jet(aim_input, holding_iron_ball)
			elif not in_whiff_recovery and not suppress_dash and just_dash and not _has_any_energy():
				state_feedback.emit("能量耗尽中，需完全静止回满才可喷气", Color(0.95, 0.42, 0.36))
		else:
			if not in_whiff_recovery and combo_jet and _dash_cooldown <= 0.0 and _has_any_energy():
				_start_iron_jet(move_x, holding_down)
			elif not in_whiff_recovery and not suppress_dash and just_dash and _dash_cooldown <= 0.0 and (_air_dash_available or is_on_floor()) and _has_any_energy() and not holding_iron_ball:
				_start_dash(move_x)
			elif not in_whiff_recovery and not suppress_dash and just_dash and not _has_any_energy():
				state_feedback.emit("能量耗尽中，需完全静止回满才可冲刺", Color(0.95, 0.42, 0.36))

	# 3. 执行当前状态机与物理运动
	if _meteor_active:
		_process_meteor_slam(delta)
	elif _pinball_rally_active:
		_process_pinball_rally(delta, aim_input)
	elif _guard_break_knock_timer > 0.0:
		_process_guard_break_knockback(delta, want_bell_tuck)
	elif in_whiff_recovery:
		_process_parry_whiff_recovery(delta, want_iron_ball)
	elif _continuous_jet_active and jet_mode_unlocked:
		var is_iron_jet: bool = holding_iron_ball
		_continuous_jet_is_iron = is_iron_jet
		var drain_rate: float = iron_jet_continuous_drain if is_iron_jet else jet_continuous_drain
		var spent_ok: bool = _spend_energy(drain_rate * delta)
		if not spent_ok or not _has_any_energy():
			_stop_continuous_jet(true, holding_iron_ball, holding_tuck)
		else:
			if _bounce_dir_lock_timer <= 0.0 and aim_input.length_squared() > 0.0225:
				_jet_dir = Vector3(aim_input.x, aim_input.y, 0.0).normalized()
			if absf(_jet_dir.x) > 0.15:
				facing = 1.0 if _jet_dir.x > 0.0 else -1.0
			_apply_collider_mode(is_iron_jet)
			current_state = MoveState.IRON_JET if is_iron_jet else MoveState.DASH
			var active_speed: float = jet_speed if is_iron_jet else dash_speed
			velocity = _jet_dir * active_speed
			floor_snap_length = 0.0
	elif _jet_timer > 0.0:
		current_state = MoveState.IRON_JET
		_jet_timer -= delta
		floor_snap_length = 0.0
		if _jet_timer <= 0.0:
			velocity.x *= 0.65
			if want_iron_ball:
				_apply_collider_mode(true)
				current_state = MoveState.IRON_BALL
			elif want_bell_tuck:
				_apply_collider_mode(false)
				current_state = MoveState.BELL_TUCK
			else:
				_apply_collider_mode(false)
				current_state = MoveState.NORMAL
	elif _dash_timer > 0.0:
		current_state = MoveState.DASH
		_dash_timer -= delta
		floor_snap_length = 0.0
		if _dash_timer <= 0.0:
			velocity.x *= 0.55
			if want_iron_ball:
				_apply_collider_mode(true)
				current_state = MoveState.IRON_BALL
			elif want_bell_tuck:
				_apply_collider_mode(false)
				current_state = MoveState.BELL_TUCK
			else:
				_apply_collider_mode(false)
				current_state = MoveState.NORMAL
	elif want_iron_ball:
		# D-57 / D-60：按住 B / F 独立进入重态黑铁球；重窗 0.28s 过后哪怕死按 B+LB 也立刻回到无盾黑铁球！
		if current_state != MoveState.IRON_BALL:
			_enter_iron_ball()
		if not _spend_energy(iron_drain * delta) or energy_exhausted:
			_exit_iron_ball()
			if not energy_exhausted:
				state_feedback.emit("能量耗尽，铁球弹回常态", Color(0.65, 0.85, 0.90))
		else:
			_process_iron_ball(delta, move_x)
	elif want_bell_tuck:
		# 轻弹反（单按 LB）0 耗蓝且力竭可用；按住停在 BELL_TUCK 禁静止回蓝（D-35）；力竭时不锁跳跃！
		if current_state != MoveState.BELL_TUCK:
			_enter_bell_tuck()
		if tuck_drain > 0.0 and can_use_energy:
			_spend_energy(tuck_drain * delta)
		_process_bell_tuck(delta, not can_use_energy)
	elif current_state == MoveState.SWING:
		_process_swing(delta, holding_tether_magnet, just_jump)
	elif _should_process_magnet(holding_tether_magnet, aim_input):
		_process_magnet(delta, move_x, aim_input, just_jump)
	else:
		if current_state == MoveState.IRON_BALL:
			_exit_iron_ball()
		elif current_state == MoveState.BELL_TUCK:
			_exit_bell_tuck()
		_process_normal_air_ground(delta, move_x, just_jump and not allow_tuck_block_jump, holding_jump and not allow_tuck_block_jump, released_jump)

	# 4. 移动与碰撞（高速铁球/喷气启用多子步防穿墙 + 撞前速度判定三态/棘刺墙！）
	_perform_move_and_collide(delta, move_x)

	# 4.2. 千钧流星大招落地 / 撞实墙时引爆 5.5m 震波
	if _meteor_active and _meteor_hop_timer <= 0.0:
		var landed_slam: bool = _meteor_hit_solid or (gravity_strength > 0.001 and is_on_floor())
		if landed_slam or _meteor_safety_timer <= 0.0:
			_detonate_meteor_impact(want_iron_ball)

	# 4.5. 静止慢回能（D-35：在状态机与碰撞落地/速度更新后判定，避免 1 帧闪烁；含 0g 空中悬停静止）
	_handle_energy_regen(delta, move_x, aim_input)

	# 5. 检查是否碰触到练习偶（踩头/铁球撞/冲刺撞/受伤）
	_check_enemy_overlap()

	# 6. 弹反窗内持续扫描近身预告小怪与一般弹射物（容错超友好；磁吸时不触发）
	if _parry_window_timer > 0.0 and current_state != MoveState.MAGNET:
		_check_melee_parry_enemy()
		_check_projectile_parry()

	# 7. 残影生成（狂欢态冷亮青色拖尾 #58F5FF，冲刺/喷气保持原色）
	if _pinball_rally_active:
		_rally_trail_timer -= delta
		if _rally_trail_timer <= 0.0:
			_rally_trail_timer = 0.025
			_spawn_rally_trail()
	elif current_state == MoveState.DASH or current_state == MoveState.IRON_JET:
		_afterimage_timer -= delta
		if _afterimage_timer <= 0.0:
			_afterimage_timer = 0.04
			_spawn_afterimage(current_state == MoveState.IRON_JET)

	# 8. 掉出测试世界兜底秒复活
	if global_position.y < -12.0:
		hit_spike()

	_update_visuals(delta)
	stats_changed.emit()


func _tick_timers(delta: float) -> void:
	_coyote_timer = maxf(0.0, _coyote_timer - delta)
	_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)
	_energy_regen_delay = maxf(0.0, _energy_regen_delay - delta)
	if _parry_window_timer > 0.0:
		_parry_elapsed += delta
		_parry_window_timer = maxf(0.0, _parry_window_timer - delta)
		if _parry_window_timer <= 0.0:
			var ended_tier: StringName = _parry_tier
			var hit_ok: bool = _parry_hit_success
			# D-60：弹反窗到期瞬间立刻清空 tier，哪怕死按 B+LB 也回到无盾黑铁球！
			_parry_tier = &""
			_parry_hit_success = false
			_heavy_upgrade_grace_timer = 0.0
			# 弹反失败（窗口走完仍未弹中任何攻击/抛射物）→ 进入短后摇！成功绝不会进这里（零后摇）
			if _should_enter_parry_whiff(hit_ok):
				var recovery: float = HEAVY_PARRY_WHIFF_RECOVERY if ended_tier == &"heavy" else LIGHT_PARRY_WHIFF_RECOVERY
				_parry_whiff_recovery_timer = recovery
				_parry_cooldown_timer = maxf(_parry_cooldown_timer, recovery)
				_flash_parry_ring(false, &"cooldown")
				state_feedback.emit("弹反空挥 · 小破绽（%.2fs 后摇）" % recovery, Color(0.76, 0.78, 0.86))
	_parry_cooldown_timer = maxf(0.0, _parry_cooldown_timer - delta)
	_parry_whiff_recovery_timer = maxf(0.0, _parry_whiff_recovery_timer - delta)
	_heavy_upgrade_grace_timer = maxf(0.0, _heavy_upgrade_grace_timer - delta)
	_guard_break_knock_timer = maxf(0.0, _guard_break_knock_timer - delta)
	if _resonance_stun_timer > 0.0:
		_resonance_stun_timer = maxf(0.0, _resonance_stun_timer - delta)
		if _resonance_stun_timer <= 0.0:
			_resonance_stun_reason = ""
			stats_changed.emit()
	_dash_cooldown = maxf(0.0, _dash_cooldown - delta)
	_invuln_timer = maxf(0.0, _invuln_timer - delta)
	_jelly_pulse_timer = maxf(0.0, _jelly_pulse_timer - delta)
	_jelly_rhythm_timer = minf(9.0, _jelly_rhythm_timer + delta)
	_bounce_unsnap_timer = maxf(0.0, _bounce_unsnap_timer - delta)
	_creak_cooldown = maxf(0.0, _creak_cooldown - delta)
	_enemy_hit_cooldown = maxf(0.0, _enemy_hit_cooldown - delta)
	_bounce_same_wall_cd = maxf(0.0, _bounce_same_wall_cd - delta)
	_bounce_dir_lock_timer = maxf(0.0, _bounce_dir_lock_timer - delta)
	_iron_impact_cd = maxf(0.0, _iron_impact_cd - delta)
	_magnet_jump_warn_cd = maxf(0.0, _magnet_jump_warn_cd - delta)
	_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	if _meteor_active:
		_meteor_safety_timer = maxf(0.0, _meteor_safety_timer - delta)
	if _bounce_same_wall_cd <= 0.0:
		_last_bounce_wall = null
	if is_chiming:
		_chime_timer -= delta
		_chime_ring_progress += delta
		if _chime_timer <= 0.0:
			stop_chime(false)


func _handle_energy_regen(delta: float, move_x: float, aim_input: Vector2) -> void:
	# 通电区：普通能量锁死 100%，解除力竭（不攒爆槽、不免爆槽消耗）
	if in_power_zone:
		normal_energy = max_normal_energy
		energy_exhausted = false
		is_regenerating = false
		return

	# D-35 / D-36：未力竭时仅完全静止按百分比总耗时缓慢恢复普通蓝（含 0g 空中无输入且静止悬停）
	var is_zero_g: bool = gravity_strength <= 0.001
	var has_move_input: bool = absf(move_x) > 0.05 or (is_zero_g and aim_input.length_squared() > 0.0025)
	var grounded_ok: bool = is_zero_g or is_on_floor()
	var is_stationary: bool = (
		not has_move_input
		and grounded_ok
		and velocity.length() <= 0.15
		and current_state == MoveState.NORMAL
		and not _continuous_jet_active
		and _dash_timer <= 0.0
		and _jet_timer <= 0.0
	)

	# D-78：力竭兜底——进入 energy_exhausted 后无论是否移动/漂浮/空中/0g/按住 LB，均立刻按百分比自动回满至 100%
	var can_regen: bool = energy_exhausted or (_energy_regen_delay <= 0.0 and is_stationary)
	if can_regen and (normal_energy < max_normal_energy or energy_exhausted):
		is_regenerating = true
		normal_energy = minf(max_normal_energy, normal_energy + get_regen_rate_per_second() * delta)
		if normal_energy >= max_normal_energy - 0.01:
			normal_energy = max_normal_energy
			is_regenerating = false
			if energy_exhausted:
				energy_exhausted = false
				state_feedback.emit("能量已回满！技能恢复", Color(0.42, 0.94, 0.88))
	else:
		is_regenerating = false


## 计算当前从 0% 回满普通能量所需的总秒数（保底 0.15s 防除零）
func get_full_regen_duration() -> float:
	return maxf(0.15, base_regen_duration * regen_duration_multiplier)


## 计算当前每秒恢复的普通能量点数（按总上限百分比折算，加长蓝条也不降回满速度）
func get_regen_rate_per_second() -> float:
	return maxf(1.0, max_normal_energy) / get_full_regen_duration()


## 叠加回能耗时倍率道具（factor < 1.0 表示加速回能，总倍率保底 0.15）
func apply_regen_duration_multiplier(factor: float) -> void:
	regen_duration_multiplier = maxf(0.15, regen_duration_multiplier * clampf(factor, 0.2, 2.0))
	stats_changed.emit()


func _handle_chime_input(just_chime: bool) -> void:
	if not just_chime:
		return
	if flipper_override_active:
		# 弹球白盒专用：Y 仅触发清脆短铜拨拍击拨板（0.15s），屏蔽 2.6s 长钟声与 5.2x 大金环！
		if audio_chime != null:
			audio_chime.play_flipper_snap()
		flipper_pulse_triggered.emit()
		return
	# Y / K 敲钟彻底免费 0 耗蓝！
	is_chiming = true
	_chime_timer = 2.6
	_chime_ring_progress = 0.0
	if audio_chime != null:
		audio_chime.play_chime(2.6)
	chime_started.emit()
	state_feedback.emit("敲钟中（0 耗蓝）· 按 LB 可立刻掐停", Color(1.0, 0.84, 0.34))


## 立刻停止敲钟（by_mute = true 表示按了 LB 哑钟）
func stop_chime(by_mute: bool) -> void:
	if not is_chiming:
		return
	is_chiming = false
	_chime_timer = 0.0
	if by_mute and audio_chime != null:
		audio_chime.mute_chime()
		state_feedback.emit("哑钟掐停！机关定住", Color(0.96, 0.78, 0.34))
	chime_stopped.emit()


func _process_normal_air_ground(delta: float, move_x: float, just_jump: bool, holding_jump: bool, released_jump: bool) -> void:
	_apply_collider_mode(false)
	if _is_zero_g():
		_process_zero_g(delta, move_x, just_jump, holding_jump)
		return

	var target_vx: float = move_x * run_speed
	var accel: float = ground_accel if is_on_floor() else air_accel
	var decel: float = ground_decel if is_on_floor() else air_decel
	if absf(move_x) > 0.05:
		velocity.x = move_toward(velocity.x, target_vx, accel * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, decel * delta)

	# 跳跃（含 0.12s 土狼时间与跳跃缓冲）
	var jumped_this_frame: bool = false
	if _jump_buffer_timer > 0.0 and _coyote_timer > 0.0:
		velocity.y = jump_speed
		_coyote_timer = 0.0
		_jump_buffer_timer = 0.0
		floor_snap_length = 0.0
		jumped_this_frame = true
		_was_gliding = false
		current_state = MoveState.NORMAL

	# 松开跳跃键提前截断上升（变高跳）
	if released_jump and velocity.y > 5.0:
		velocity.y *= 0.52

	# 空中再次点按 jump_glide → 水母上冲！（含 0.12~0.35s 节奏窗口奖励！）
	var is_gliding: bool = false
	if not is_on_floor() and not jumped_this_frame and just_jump and _has_any_energy():
		var perfect: bool = _jelly_rhythm_timer >= 0.12 and _jelly_rhythm_timer <= 0.35
		var cost: float = jelly_cost * (0.5 if perfect else 1.0)
		var boost: float = jelly_boost * (1.20 if perfect else 1.0)
		if _spend_energy(cost):
			velocity.y = maxf(velocity.y * 0.25, boost)
			_jelly_pulse_timer = 0.18
			_jelly_rhythm_timer = 0.0 # 重新计时，下一拍 0.12~0.35s 可继续卡节奏！
			_was_gliding = false
			current_state = MoveState.JELLY
			_flash_jelly_ring(perfect)
			if audio_chime != null:
				audio_chime.play_jelly_pulse(perfect)
			if perfect:
				state_feedback.emit("水母上冲 · 节奏完美！+20% / 省一半蓝", Color(0.88, 0.96, 1.0))
			else:
				state_feedback.emit("水母上冲！收翅后 0.12~0.35s 再按更省蓝", Color(0.54, 0.88, 0.95))

	# 空中下落按住 jump_glide → 开伞漂浮！
	if not is_on_floor() and holding_jump and velocity.y < 0.0 and _jelly_pulse_timer <= 0.0 and _has_any_energy():
		if _spend_energy(glide_drain * delta) and not energy_exhausted:
			is_gliding = true
			current_state = MoveState.GLIDE
			velocity.y = maxf(velocity.y - gravity_strength * 0.35 * delta, -glide_max_fall)
		elif not energy_exhausted:
			state_feedback.emit("能量耗尽，开伞自动收拢", Color(0.65, 0.85, 0.90))
	if not is_gliding:
		# 自定义重力
		velocity += gravity_dir * gravity_strength * delta
		velocity.y = maxf(velocity.y, -26.0)
		if _jelly_pulse_timer > 0.0:
			current_state = MoveState.JELLY
		else:
			current_state = MoveState.NORMAL

	# 收翅瞬间开始计入水母节奏窗口（0.12 ~ 0.35s）
	if _was_gliding and not is_gliding:
		_jelly_rhythm_timer = 0.0
	_was_gliding = is_gliding


## D-76 / D-79：0.0g 失重双态物理
## - 方向键只改变玩家自身朝向（_zero_g_aim_dir），绝不直接改变移动方向/速度
## - 有空气（not in_vacuum）：点按 A 水母沿朝向推进；按住 A 张伞高阻力快刹车；松开 A 受空气阻力自然减速
## - 真空（in_vacuum）：水母失效不扣蓝，完全无阻力（零减速纯惯性），只能靠 RB 喷气或外力改变速度
func _process_zero_g(delta: float, _move_x: float, just_jump: bool, holding_jump: bool) -> void:
	floor_snap_length = 0.0
	var is_gliding: bool = false

	if in_vacuum:
		if just_jump:
			_jump_buffer_timer = 0.0
			_coyote_timer = 0.0
			state_feedback.emit("真空中无空气，水母无法推进（请用 RB 喷气）", Color(0.84, 0.88, 0.96))
		_jelly_pulse_timer = 0.0
		current_state = MoveState.NORMAL
		if ZERO_G_VACUUM_DAMP > 0.0:
			velocity = velocity.move_toward(Vector3.ZERO, ZERO_G_VACUUM_DAMP * delta)
		_was_gliding = false
		return

	if just_jump and _has_any_energy():
		var perfect: bool = _jelly_rhythm_timer >= 0.12 and _jelly_rhythm_timer <= 0.35
		var cost: float = jelly_cost * (0.5 if perfect else 1.0)
		var boost: float = jelly_boost * (1.20 if perfect else 1.0)
		if _spend_energy(cost):
			var thrust_dir := Vector3(_zero_g_aim_dir.x, _zero_g_aim_dir.y, 0.0).normalized()
			velocity = thrust_dir * boost
			_jump_buffer_timer = 0.0
			_coyote_timer = 0.0
			_jelly_pulse_timer = 0.18
			_jelly_rhythm_timer = 0.0
			_was_gliding = false
			current_state = MoveState.JELLY
			_flash_jelly_ring(perfect)
			if audio_chime != null:
				audio_chime.play_jelly_pulse(perfect)
			if perfect:
				state_feedback.emit("0g 水母推进 · 节奏完美！+20% / 省一半蓝", Color(0.88, 0.96, 1.0))
			else:
				state_feedback.emit("0g 水母推进！按住 A 张伞刹车 · 松开远滑", Color(0.54, 0.88, 0.95))
			return

	if holding_jump:
		is_gliding = true
		_jelly_pulse_timer = 0.0
		current_state = MoveState.GLIDE
		velocity = velocity.move_toward(Vector3.ZERO, ZERO_G_AIR_BRAKE_DECEL * delta)
	else:
		# 松开 A 收拢伞灯：仅受空气阻力自然减速；方向键只转朝向，不影响移动方向
		velocity = velocity.move_toward(Vector3.ZERO, ZERO_G_AIR_COAST_DECEL * delta)
		current_state = MoveState.JELLY if _jelly_pulse_timer > 0.0 else MoveState.NORMAL

	if _was_gliding and not is_gliding:
		_jelly_rhythm_timer = 0.0
	_was_gliding = is_gliding


func _process_bell_tuck(delta: float, allow_exhausted_jump: bool = false) -> void:
	# 纯 LB：轻巧缩钟防身/弹反（0 耗蓝、禁走）；力竭时放行跳跃防卡坑！
	if allow_exhausted_jump and _jump_buffer_timer > 0.0 and _coyote_timer > 0.0:
		velocity.y = jump_speed
		_coyote_timer = 0.0
		_jump_buffer_timer = 0.0
		floor_snap_length = 0.0
		current_state = MoveState.NORMAL
		return
	velocity.x = move_toward(velocity.x, 0.0, 48.0 * delta)
	if not is_on_floor():
		if _parry_window_timer > 0.0:
			velocity.y = maxf(velocity.y - gravity_strength * 0.14 * delta, -1.6)
		else:
			velocity.y = maxf(velocity.y - gravity_strength * 0.68 * delta, -14.0)
	else:
		velocity.y = 0.0


## 开启轻/重双层弹反窗口，并从按键瞬间起算固定冷却（松键也走完窗口再判空挥后摇，精确成功零后摇！）
func _open_parry_window(tier: StringName) -> void:
	_parry_tier = tier
	_parry_elapsed = 0.0
	_parry_hit_success = false
	_parry_whiff_recovery_timer = 0.0
	if tier == &"heavy":
		_parry_window_timer = HEAVY_PARRY_WINDOW
		_parry_cooldown_timer = HEAVY_PARRY_COOLDOWN
		_heavy_upgrade_grace_timer = 0.0
		_flash_parry_ring(false, &"heavy")
	else:
		_parry_window_timer = LIGHT_PARRY_WINDOW
		_parry_cooldown_timer = LIGHT_PARRY_COOLDOWN
		_heavy_upgrade_grace_timer = HEAVY_UPGRADE_GRACE
		_flash_parry_ring(false, &"light")


## 先按 LB 后 0.12s 内补按 B → 升格为重钟弹反（总有效窗封顶 0.32s 防叠窗白嫖）
func _upgrade_light_to_heavy_parry() -> void:
	_parry_tier = &"heavy"
	_parry_window_timer = minf(HEAVY_PARRY_WINDOW, maxf(0.0, HEAVY_UPGRADE_TOTAL_CAP - _parry_elapsed))
	_parry_cooldown_timer = maxf(_parry_cooldown_timer, maxf(0.0, HEAVY_PARRY_COOLDOWN - _parry_elapsed))
	_heavy_upgrade_grace_timer = 0.0
	_flash_parry_ring(false, &"heavy")
	state_feedback.emit("重钟升格！（B+LB 熔金厚钟罩）", Color(1.0, 0.80, 0.24))


## 查询当前生效中的弹反等级（兼容旧测试直接给 _parry_window_timer 赋值时按 &"light" 处理）
func get_active_parry_tier() -> StringName:
	if _parry_window_timer <= 0.0:
		return &""
	if _parry_tier == &"heavy":
		return &"heavy"
	return &"light"


## 统一查询：当前是否按住 B 变重（黑铁球意图）
func is_holding_iron_ball() -> bool:
	return Input.is_action_pressed(&"iron_ball")


## 统一卫语句：能否触发被动弹射机关（蓝垫/撞柱/三角板/青瓷板）
## 必须同时满足：未处于复活态 + 按住 B + 有真实初速度（原地站着按 B 绝不弹起）
func can_bounce_off_pad(min_speed: float = PLAYER_BOUNCE_MIN_SPEED, min_down_speed: float = 0.0) -> bool:
	if current_state == MoveState.RESPAWN or not is_holding_iron_ball():
		return false
	if min_down_speed > 0.0:
		# 地板型弹垫：正在高速向上飞时不压回；向下砸落够快或高速斜撞进来才弹
		if velocity.y > 1.5:
			return false
		if velocity.y <= -min_down_speed:
			return true
	return min_speed > 0.0 and velocity.length() >= min_speed


## 统一卫语句：是否处于弹反空挥失败后的短后摇（锁再弹反/攻击/跳/冲；精确成功零后摇）
func is_parry_whiff_locked() -> bool:
	return _parry_whiff_recovery_timer > 0.0


## 统一处理按下 LB：免费掐停钟声后，扁平早退判断是否开轻/重弹反窗
func _handle_parry_button_press(holding_iron_ball: bool, can_use_energy: bool) -> void:
	stop_chime(true)
	if current_state == MoveState.MAGNET:
		return
	if is_parry_whiff_locked() or _parry_cooldown_timer > 0.0:
		if is_parry_whiff_locked() or _parry_window_timer <= 0.0:
			_flash_parry_ring(false, &"cooldown")
			state_feedback.emit("弹反空挥后摇中，稍等再按 LB", Color(0.74, 0.80, 0.88))
		return
	if holding_iron_ball and not can_use_energy:
		state_feedback.emit("能量耗尽中，无法开启 B+LB 重钟弹反（单按 LB 轻弹反仍可用）", Color(0.95, 0.42, 0.36))
		return
	_open_parry_window(&"heavy" if holding_iron_ball else &"light")
	_check_melee_parry_enemy()
	_check_projectile_parry()


func _can_upgrade_light_parry(holding_tuck: bool, holding_iron_ball: bool, can_use_energy: bool) -> bool:
	return (
		_heavy_upgrade_grace_timer > 0.0
		and _parry_window_timer > 0.0
		and _parry_tier == &"light"
		and holding_tuck
		and holding_iron_ball
		and can_use_energy
	)


func _should_enter_parry_whiff(hit_ok: bool) -> bool:
	if hit_ok or _pinball_rally_active:
		return false
	return current_state != MoveState.RESPAWN and current_state != MoveState.MAGNET and current_state != MoveState.SWING


## 精确弹反成功统一清空窗口/冷却/后摇（保证零后摇可立刻连弹或追砍）
func _consume_parry_success() -> void:
	_parry_window_timer = 0.0
	_parry_tier = &""
	_parry_cooldown_timer = 0.0
	_parry_whiff_recovery_timer = 0.0
	_parry_hit_success = true
	_heavy_upgrade_grace_timer = 0.0


## 弹反失败（空挥）后的短后摇：水平急刹，空中仍受正常重力下落不浮空僵死，期间禁止攻击/再弹反/冲刺/起跳
## 若玩家仍按住 B（黑铁球），保持 IRON_BALL 实体不误松开通风口/中断滚球，仅让头顶瓷钟歪斜暗灰提示小破绽
func _process_parry_whiff_recovery(delta: float, keep_iron_ball: bool = false) -> void:
	if keep_iron_ball:
		if current_state != MoveState.IRON_BALL:
			_enter_iron_ball()
		if not _spend_energy(iron_drain * delta) or energy_exhausted:
			_exit_iron_ball()
		else:
			_apply_collider_mode(true)
			current_state = MoveState.IRON_BALL
	else:
		_apply_collider_mode(false)
		current_state = MoveState.NORMAL
	velocity.x = move_toward(velocity.x, 0.0, 36.0 * delta)
	if not is_on_floor():
		var fall_mult: float = iron_fall_mult if keep_iron_ball else 1.0
		velocity += gravity_dir * gravity_strength * fall_mult * delta
		velocity.y = maxf(velocity.y, -34.0 if keep_iron_ball else -26.0)
	elif velocity.y < 0.0:
		velocity.y = 0.0


## 轻 LB 接重冲失败后的短暂击退控制（确保稳定震飞约 4.0m）
func _process_guard_break_knockback(delta: float, want_bell_tuck: bool) -> void:
	velocity.x = _guard_break_knock_vel.x
	velocity.y = maxf(velocity.y - gravity_strength * 0.45 * delta, -12.0)
	current_state = MoveState.BELL_TUCK if want_bell_tuck else MoveState.NORMAL
	floor_snap_length = 0.0


## 进入双向弹球狂欢态（0~2.2s 无阻尼，2.2s 起线性阻尼 1.6/s，3.4s 硬收尾，全程 0 碰撞伤）
func enter_pinball_rally(launch_vel: Vector3, duration: float = PINBALL_DEFAULT_DURATION) -> void:
	_exit_magnet()
	_exit_swing()
	_meteor_active = false
	_continuous_jet_active = false
	_continuous_jet_is_iron = false
	_dash_timer = 0.0
	_jet_timer = 0.0
	_guard_break_knock_timer = 0.0
	_pinball_rally_active = true
	_pinball_rally_timer = 0.0
	_pinball_rally_duration = clampf(duration, 0.5, PINBALL_MAX_DURATION)
	_rally_trail_timer = 0.0
	_air_dash_available = true
	floor_snap_length = 0.0
	var v := Vector3(launch_vel.x, launch_vel.y, 0.0)
	if v.length_squared() < 0.01:
		v = Vector3(-facing, 0.75, 0.0)
	var spd: float = clampf(v.length(), PINBALL_MIN_SPEED, PINBALL_MAX_SPEED)
	velocity = v.normalized() * spd
	_apply_collider_mode(false)
	current_state = MoveState.NORMAL
	state_feedback.emit("双向弹球狂欢！摇杆可拉香蕉弧 · 松 B 立刻停弹", Color(0.35, 0.96, 1.0))


## 延长当前狂欢态时长（命中高能弹射机关 +1.0s，封顶 5.0s）
func extend_pinball_rally(extra_sec: float = 1.0) -> void:
	if _pinball_rally_active:
		_pinball_rally_duration = minf(PINBALL_MAX_DURATION, _pinball_rally_duration + extra_sec)


## 退出双向弹球狂欢态，平滑压回可操控速率并恢复 NORMAL 控制
func exit_pinball_rally(by_release: bool = false) -> void:
	if not _pinball_rally_active:
		return
	_pinball_rally_active = false
	_pinball_rally_timer = 0.0
	_rally_trail_timer = 0.0
	if velocity.length() > 10.5:
		velocity = velocity.normalized() * 10.5
	_apply_collider_mode(false)
	if current_state != MoveState.RESPAWN:
		current_state = MoveState.NORMAL
	if by_release:
		state_feedback.emit("已松开 B，立刻停止弹球（Boss 继续乱弹！）", Color(0.76, 0.92, 0.98))


func is_pinball_rally_active() -> bool:
	return _pinball_rally_active


func _process_pinball_rally(delta: float, aim_input: Vector2) -> void:
	# 双保险：哪怕外部直接调用，只要松开 B 就立刻停弹
	if not is_holding_iron_ball():
		exit_pinball_rally(true)
		return
	_pinball_rally_timer += delta
	if _pinball_rally_timer >= _pinball_rally_duration:
		exit_pinball_rally()
		return
	_apply_collider_mode(false)
	current_state = MoveState.NORMAL
	floor_snap_length = 0.0
	var v := Vector3(velocity.x, velocity.y, 0.0)
	var spd: float = v.length()
	if spd < 0.01:
		v = Vector3(facing, 0.6, 0.0)
		spd = PINBALL_MIN_SPEED
	# 2.2s 起施加 1.6/s 线性阻尼，期间速度钳死 [12.0, 32.0]
	if _pinball_rally_timer >= PINBALL_NO_DAMP_UNTIL:
		spd = spd * maxf(0.0, 1.0 - PINBALL_LINEAR_DAMP * delta)
	spd = clampf(spd, PINBALL_MIN_SPEED, PINBALL_MAX_SPEED)
	var dir: Vector3 = v.normalized()
	# 香蕉弧微调：仅沿垂直于当前速度方向施加 18.0 m/s² 侧向加速度，保持速率大小防扎墙反转
	if aim_input.length_squared() > 0.01:
		var aim_3d := Vector3(aim_input.x, aim_input.y, 0.0)
		var perp: Vector3 = aim_3d - dir * aim_3d.dot(dir)
		if perp.length_squared() > 0.0001:
			var steer_mag: float = minf(1.0, perp.length())
			dir = (dir * spd + perp.normalized() * (steer_mag * PINBALL_BANANA_ACCEL * delta)).normalized()
	velocity = dir * spd
	if absf(velocity.x) > 0.2:
		facing = 1.0 if velocity.x > 0.0 else -1.0


func _enter_bell_tuck() -> void:
	_exit_magnet()
	_exit_swing()
	if current_state == MoveState.IRON_BALL:
		_exit_iron_ball()
	_last_orange_bounce_type = &""
	current_state = MoveState.BELL_TUCK
	_was_gliding = false
	_jelly_pulse_timer = 0.0
	_jump_buffer_timer = 0.0
	_apply_collider_mode(false)
	_wobble_time = 0.0


func _exit_bell_tuck() -> void:
	if current_state == MoveState.BELL_TUCK:
		current_state = MoveState.NORMAL
	_apply_collider_mode(false)
	_wobble_time = 0.0


func _enter_iron_ball() -> void:
	# 保留进入前的全部水平动能，并清空跳跃缓冲与水母/滑翔/磁吸/拉环残留！
	if current_state == MoveState.MAGNET or current_state == MoveState.SWING:
		_tether_lock_until_release = true
	_exit_magnet()
	_exit_swing()
	current_state = MoveState.IRON_BALL
	_was_gliding = false
	_jelly_pulse_timer = 0.0
	_jump_buffer_timer = 0.0
	_apply_collider_mode(true)
	state_feedback.emit("黑铁球形态（B/F 纯变重不挡命 · 滚动中按 LB 可缩钟弹反！）", Color(0.84, 0.86, 0.92))


func _exit_iron_ball() -> void:
	current_state = MoveState.NORMAL
	_last_orange_bounce_type = &""
	_apply_collider_mode(false)
	_wobble_time = 0.0


## 判断本帧是否进入或维持磁吸状态；松开 RT/U 或没能量时立即干净退出
func _should_process_magnet(holding_tether: bool, aim_input: Vector2 = Vector2.ZERO) -> bool:
	if current_state == MoveState.MAGNET:
		if not holding_tether or not _has_any_energy():
			_exit_magnet()
			return false
		return true
	if holding_tether and not _tether_lock_until_release and _has_any_energy():
		var pref_normal: Vector3 = -Vector3(aim_input.x, aim_input.y, 0.0) if aim_input.length_squared() > 0.04 else Vector3.ZERO
		var hit: Dictionary = _find_magnetic_surface(global_position, pref_normal)
		if not hit.is_empty():
			_enter_magnet(hit)
			return true
	return false


## 在 XY 平面内做 8 向射线探测，寻找最近的可磁吸 WallSurface
func _find_magnetic_surface(origin: Vector3, preferred_normal: Vector3 = Vector3.ZERO) -> Dictionary:
	var world_3d := get_world_3d()
	if world_3d == null:
		return {}
	var space_state := world_3d.direct_space_state
	if space_state == null:
		return {}

	var ray_origin := Vector3(origin.x, origin.y, 0.0)
	var dirs: Array[Vector3] = [
		Vector3.UP,
		Vector3.DOWN,
		Vector3.LEFT,
		Vector3.RIGHT,
		Vector3(1.0, 1.0, 0.0).normalized(),
		Vector3(-1.0, 1.0, 0.0).normalized(),
		Vector3(1.0, -1.0, 0.0).normalized(),
		Vector3(-1.0, -1.0, 0.0).normalized(),
	]
	var has_pref: bool = preferred_normal.length_squared() > 0.01
	var pref_norm: Vector3 = preferred_normal.normalized() if has_pref else Vector3.ZERO
	var probe_dist: float = magnet_detect_distance + (0.25 if has_pref else 0.0)
	var exclude_rids: Array[RID] = [get_rid()]

	var best_hit: Dictionary = {}
	var best_score: float = INF
	for dir in dirs:
		var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_origin + dir * probe_dist)
		query.exclude = exclude_rids
		var res: Dictionary = space_state.intersect_ray(query)
		if res.is_empty():
			continue
		var collider_obj: Object = res.get("collider")
		if not (collider_obj is WallSurface):
			continue
		var wall := collider_obj as WallSurface
		if not wall.is_magnetic or wall.is_broken:
			continue
		var raw_n: Vector3 = res.get("normal", Vector3.ZERO)
		var hit_normal := Vector3(raw_n.x, raw_n.y, 0.0)
		if hit_normal.length_squared() < 0.0001:
			continue
		hit_normal = hit_normal.normalized()
		var hit_pos: Vector3 = res.get("position", ray_origin)
		var dist: float = ray_origin.distance_to(hit_pos)
		var score: float = dist
		if has_pref:
			score -= hit_normal.dot(pref_norm) * 0.12
		if score < best_score:
			best_score = score
			best_hit = {
				"surface": wall,
				"normal": hit_normal,
				"position": hit_pos,
			}
	return best_hit


func _enter_magnet(hit: Dictionary) -> void:
	current_state = MoveState.MAGNET
	_last_orange_bounce_type = &""
	_magnet_surface = hit.get("surface") as WallSurface
	var n: Vector3 = hit.get("normal", Vector3.UP)
	_magnet_normal = n.normalized() if n.length_squared() > 0.0001 else Vector3.UP
	_magnet_is_moving = false
	_was_gliding = false
	_jelly_pulse_timer = 0.0
	_jump_buffer_timer = 0.0
	_coyote_timer = 0.0
	_parry_window_timer = 0.0
	_parry_tier = &""
	_parry_hit_success = false
	_parry_whiff_recovery_timer = 0.0
	velocity = Vector3.ZERO
	_apply_collider_mode(false)
	floor_snap_length = 0.0
	state_feedback.emit("磁力吸附！移动耗蓝 · 静止 0 耗蓝 · 禁跳", Color(0.28, 0.92, 0.90))


func _exit_magnet() -> void:
	if current_state == MoveState.MAGNET:
		current_state = MoveState.NORMAL
	_magnet_surface = null
	_magnet_is_moving = false
	_magnet_normal = Vector3.UP
	_jump_buffer_timer = 0.0


func _process_magnet(delta: float, move_x: float, aim_input: Vector2, just_jump: bool) -> void:
	_apply_collider_mode(false)
	floor_snap_length = 0.0

	# 磁吸铁律：吸住时绝对禁跳！
	if just_jump:
		_jump_buffer_timer = 0.0
		if _magnet_jump_warn_cd <= 0.0:
			_magnet_jump_warn_cd = 1.0
			state_feedback.emit("磁吸时不能跳！松开 RT/U 下落再跳", Color(0.98, 0.78, 0.32))

	var input_vec := Vector3(move_x, aim_input.y, 0.0)
	var ray_origin := Vector3(global_position.x, global_position.y, 0.0)
	var world_3d := get_world_3d()
	var space_state: PhysicsDirectSpaceState3D = world_3d.direct_space_state if world_3d != null else null
	var exclude_rids: Array[RID] = [get_rid()]

	# 1. 内角平滑过渡：往前推方向碰到垂直的下一面导磁墙/天花板时顺滑拐过去
	var wrapped: bool = false
	if input_vec.length_squared() > 0.04 and space_state != null:
		var wrap_query := PhysicsRayQueryParameters3D.create(
			ray_origin,
			ray_origin + input_vec.normalized() * (magnet_detect_distance + 0.15)
		)
		wrap_query.exclude = exclude_rids
		var wrap_hit: Dictionary = space_state.intersect_ray(wrap_query)
		if not wrap_hit.is_empty():
			var hit_col: Object = wrap_hit.get("collider")
			if hit_col is WallSurface and (hit_col as WallSurface).is_magnetic and not (hit_col as WallSurface).is_broken:
				var raw_n: Vector3 = wrap_hit.get("normal", Vector3.ZERO)
				var hit_normal := Vector3(raw_n.x, raw_n.y, 0.0)
				if hit_normal.length_squared() > 0.0001:
					hit_normal = hit_normal.normalized()
					if hit_normal.dot(_magnet_normal) < 0.35:
						_magnet_normal = hit_normal
						_magnet_surface = hit_col as WallSurface
						wrapped = true

	# 2. 持续确认当前吸附表面仍在脚下（若脱离且附近无导磁面则退出磁吸）
	if not wrapped:
		var still_attached: bool = false
		if space_state != null:
			var hold_query := PhysicsRayQueryParameters3D.create(
				ray_origin,
				ray_origin - _magnet_normal * (magnet_detect_distance + 0.25)
			)
			hold_query.exclude = exclude_rids
			var hold_hit: Dictionary = space_state.intersect_ray(hold_query)
			if not hold_hit.is_empty():
				var hit_col: Object = hold_hit.get("collider")
				if hit_col is WallSurface and (hit_col as WallSurface).is_magnetic and not (hit_col as WallSurface).is_broken:
					var raw_n: Vector3 = hold_hit.get("normal", _magnet_normal)
					var hit_normal := Vector3(raw_n.x, raw_n.y, 0.0)
					if hit_normal.length_squared() > 0.0001:
						_magnet_normal = hit_normal.normalized()
					_magnet_surface = hit_col as WallSurface
					still_attached = true
		if not still_attached:
			var fallback: Dictionary = _find_magnetic_surface(global_position, _magnet_normal)
			if fallback.is_empty():
				_exit_magnet()
				return
			_magnet_normal = fallback["normal"] as Vector3
			_magnet_surface = fallback["surface"] as WallSurface

	# 3. 沿切线移动（耗蓝）vs 完全静止挂壁（0 耗蓝、0 漂移）
	var tangent := Vector3(_magnet_normal.y, -_magnet_normal.x, 0.0)
	if tangent.length_squared() < 0.0001:
		tangent = Vector3.RIGHT
	else:
		tangent = tangent.normalized()

	var tangent_input: float = input_vec.dot(tangent)
	if absf(tangent_input) > 0.08:
		_magnet_is_moving = true
		if not _spend_energy(magnet_move_drain * delta) or not _has_any_energy():
			_exit_magnet()
			return
		var move_dir: Vector3 = tangent * clampf(tangent_input, -1.0, 1.0)
		velocity = move_dir * magnet_move_speed - _magnet_normal * 2.2
		floor_snap_length = 0.0
		if absf(_magnet_normal.y) > 0.5 and absf(tangent_input) > 0.1:
			facing = 1.0 if move_dir.x > 0.0 else -1.0
	else:
		_magnet_is_moving = false
		velocity = Vector3.ZERO
		floor_snap_length = 0.0


func _process_iron_ball(delta: float, move_x: float) -> void:
	# 不可自己走跳！平地停稳推左右只做滑稽微晃 + 咯吱声
	if is_on_floor():
		var n: Vector3 = get_floor_normal()
		# 斜坡切线方向（朝下坡方向为正）
		var tangent := Vector3(n.y, -n.x, 0.0)
		if tangent.length_squared() > 0.001:
			tangent = tangent.normalized()
			var slope_pull: float = gravity_dir.dot(tangent) * gravity_strength * 1.48
			if absf(n.x) > 0.12:
				# 在斜坡上加速滚动！
				velocity += tangent * slope_pull * delta
				velocity.x = clampf(velocity.x, -26.0, 26.0)
			else:
				# 平地自然阻尼停稳（保留进球动能滑行一段！）
				velocity.x = move_toward(velocity.x, 0.0, 12.0 * delta)
				if velocity.length() < 5.5:
					_last_orange_bounce_type = &""
				if absf(velocity.x) < 1.3 and absf(move_x) > 0.1:
					_wobble_time += delta * 18.0
					if _creak_cooldown <= 0.0:
						_creak_cooldown = 0.36
						if audio_chime != null:
							audio_chime.play_wobble_creak()
				else:
					_wobble_time = 0.0
		velocity += gravity_dir * gravity_strength * 0.25 * delta
	else:
		# 空中下坠超快！
		_wobble_time = 0.0
		velocity += gravity_dir * gravity_strength * iron_fall_mult * delta
		var spd: float = velocity.length()
		if spd > 34.0:
			velocity = velocity.normalized() * 34.0


## 读取完整二维方向输入（支持左摇杆 360° 与键盘 8 向）
func get_dash_aim_vector() -> Vector2:
	return Input.get_vector(&"move_left", &"move_right", &"move_down", &"move_up")


func _is_zero_g() -> bool:
	return gravity_strength <= 0.01


## D-79：切换当前是否处于真空环境（供大气分区或测试场景调用）
func set_in_vacuum(vacuum: bool) -> void:
	in_vacuum = vacuum


## D-76：查询 0.0g 下瓷铃铛当前的指向单位向量（有重力时固定为 3D XY 正上方 (0, +1)）
func get_zero_g_aim_dir() -> Vector2:
	return _zero_g_aim_dir


## D-76：0.0g 时让瓷铃铛平滑转向摇杆/方向键方向，松开后保留最后指向方便连按 A 巡航
func _update_zero_g_aim(delta: float, aim_input: Vector2) -> void:
	if not _is_zero_g():
		_zero_g_aim_dir = ZERO_G_UP
		return
	if aim_input.length_squared() <= 0.04:
		return
	var cur_ang: float = _zero_g_aim_dir.angle()
	var tgt_ang: float = aim_input.normalized().angle()
	var max_step: float = ZERO_G_AIM_TURN_SPEED * delta
	var next_ang: float = cur_ang + clampf(angle_difference(cur_ang, tgt_ang), -max_step, max_step)
	_zero_g_aim_dir = Vector2(cos(next_ang), sin(next_ang)).normalized()


## 将二维方向输入解析为单位三维冲刺向量（未推方向时沿当前水平朝向 facing 冲出）
func resolve_dash_direction(aim_input: Vector2) -> Vector3:
	if aim_input.length_squared() > 0.0225:
		return Vector3(aim_input.x, aim_input.y, 0.0).normalized()
	return Vector3(facing, 0.0, 0.0)


func _is_iron_jet_active() -> bool:
	return _jet_timer > 0.0 or (_continuous_jet_active and _continuous_jet_is_iron)


## D-62：RT / U 智能二合一目标解析（瞄准或空中无贴墙时选黄铜把手，贴导磁/铁墙时优先吸附墙面）
func _resolve_tether_magnet_choice(aim_input: Vector2) -> Dictionary:
	if current_state == MoveState.SWING and _swing_anchor != null and is_instance_valid(_swing_anchor):
		return {"mode": "anchor", "anchor": _swing_anchor}

	var has_aim: bool = aim_input.length_squared() > 0.04
	var aim_norm: Vector2 = aim_input.normalized() if has_aim else Vector2(facing, 0.35).normalized()

	# 1. 有方向输入时：优先找与摇杆/方向键同向的黄铜把手 (align > 0.25)
	if has_aim:
		var aimed_anchor: GrappleAnchor = _find_best_grapple_anchor(aim_norm, 0.25)
		if aimed_anchor != null:
			return {"mode": "anchor", "anchor": aimed_anchor}
		var aimed_mag: Dictionary = _find_magnetic_surface(global_position, -Vector3(aim_norm.x, aim_norm.y, 0.0))
		if not aimed_mag.is_empty():
			return {"mode": "magnet", "hit": aimed_mag}
		return {}

	# 2. 无方向输入（中性按键）时：若脚边/身边正贴着导磁墙则就近磁吸，否则抓取范围内的黄铜把手（偏好面朝+斜上）
	var neutral_mag: Dictionary = _find_magnetic_surface(global_position)
	if not neutral_mag.is_empty():
		return {"mode": "magnet", "hit": neutral_mag}
	var neutral_anchor: GrappleAnchor = _find_best_grapple_anchor(aim_norm, -1.0)
	if neutral_anchor != null:
		return {"mode": "anchor", "anchor": neutral_anchor}
	return {}


## 扫描 XY 平面抓钩范围内最契合方向的黄铜把手
func _find_best_grapple_anchor(pref_dir: Vector2, min_align: float = -1.0) -> GrappleAnchor:
	var best_anchor: GrappleAnchor = null
	var best_score: float = INF
	var player_pos := Vector2(global_position.x, global_position.y)

	for node in get_tree().get_nodes_in_group(&"grapple_anchors"):
		var anchor := node as GrappleAnchor
		if anchor == null or not is_instance_valid(anchor):
			continue
		var offset := Vector2(anchor.global_position.x, anchor.global_position.y) - player_pos
		var dist: float = offset.length()
		if dist > grapple_range or dist < 0.05:
			continue
		var align: float = (offset / dist).dot(pref_dir)
		if align < min_align:
			continue
		var score: float = dist - align * 3.8
		if score < best_score:
			best_score = score
			best_anchor = anchor
	return best_anchor


func _refresh_anchor_reticles(targeted: GrappleAnchor) -> void:
	for node in get_tree().get_nodes_in_group(&"grapple_anchors"):
		var anchor := node as GrappleAnchor
		if anchor != null:
			anchor.set_targeted(anchor == targeted)


func _begin_swing(anchor: GrappleAnchor) -> void:
	_exit_magnet()
	_continuous_jet_active = false
	_continuous_jet_is_iron = false
	_last_orange_bounce_type = &""
	_dash_timer = 0.0
	_jet_timer = 0.0
	_was_gliding = false
	_jelly_pulse_timer = 0.0
	_jump_buffer_timer = 0.0
	_coyote_timer = 0.0
	_apply_collider_mode(false)
	floor_snap_length = 0.0
	_swing_anchor = anchor
	var to_anchor := Vector2(anchor.global_position.x - global_position.x, anchor.global_position.y - global_position.y)
	if absf(to_anchor.x) > 0.05:
		facing = 1.0 if to_anchor.x > 0.0 else -1.0
	current_state = MoveState.SWING
	state_feedback.emit("红围巾拉环！按住来回弹至停稳 · A/Space 弹射 · 松手脱钩", Color(0.95, 0.72, 0.34))


func _exit_swing() -> void:
	_swing_anchor = null
	if current_state == MoveState.SWING:
		current_state = MoveState.NORMAL


func _process_swing(delta: float, holding_tether: bool, just_jump: bool) -> void:
	if _swing_anchor == null or not is_instance_valid(_swing_anchor):
		_exit_swing()
		return

	# 1. 按 A / Space：干脆向上弹射取消拉扯！
	if just_jump:
		velocity.y = maxf(velocity.y, swing_jump_up)
		velocity.x *= 1.1
		_air_dash_available = true
		_coyote_timer = 0.0
		_jump_buffer_timer = 0.0
		_tether_lock_until_release = true
		_exit_swing()
		state_feedback.emit("红围巾弹射！", Color(0.98, 0.80, 0.38))
		return

	# 2. 松开 RT / U：保留顺滑前冲脱钩！
	if not holding_tether:
		velocity *= 0.92
		var rel_spd: float = velocity.length()
		if rel_spd > 24.0:
			velocity = velocity.normalized() * 24.0
		_air_dash_available = true
		_exit_swing()
		return

	# 3. 持续拉扯消耗能量（先扣普通蓝条，不够再扣爆槽；力竭或耗尽时干净脱钩）
	if not _spend_energy(grapple_pull_drain * delta) or not _has_any_energy():
		velocity *= 0.65
		_tether_lock_until_release = true
		_exit_swing()
		if not energy_exhausted:
			state_feedback.emit("能量不足，红围巾脱钩", Color(0.65, 0.85, 0.90))
		return

	_apply_collider_mode(false)
	floor_snap_length = 0.0

	# 4. D-96：阻尼弹簧直拉向把手（无向上弹飞，从上往下拉也会笔直拉向拉环）
	# 按住 RT/U 不松手时绝不自动脱钩，会在把手附近来回弹性抖动并逐渐停稳；松手或按 A 才会脱离。
	var anchor_pos := Vector3(_swing_anchor.global_position.x, _swing_anchor.global_position.y, 0.0)
	var to_anchor := Vector3(anchor_pos.x - global_position.x, anchor_pos.y - global_position.y, 0.0)
	var dist: float = to_anchor.length()

	if dist <= grapple_arrive_distance:
		_air_dash_available = true

	if absf(to_anchor.x) > 0.05:
		facing = 1.0 if to_anchor.x > 0.0 else -1.0

	if dist < 0.06 and velocity.length() < 0.20:
		velocity = Vector3.ZERO
		global_position = Vector3(anchor_pos.x, anchor_pos.y, global_position.z)
		return

	var pull_accel: Vector3 = to_anchor * grapple_spring_stiffness - velocity * grapple_spring_damping
	if pull_accel.length() > grapple_pull_accel:
		pull_accel = pull_accel.normalized() * grapple_pull_accel
	velocity += pull_accel * delta
	if velocity.length() > grapple_max_speed:
		velocity = velocity.normalized() * grapple_max_speed


## D-62：X / J 专用三向朱砂红围巾鞭击（0 耗蓝，力竭可用；空中下劈命中敌人或尖刺可弹起并刷新冲刺）
func _perform_whip_attack(aim_input: Vector2) -> void:
	_attack_cooldown = ATTACK_COOLDOWN
	var slash_dir: Vector3 = Vector3(facing if absf(facing) > 0.05 else 1.0, 0.0, 0.0)
	if Input.is_action_pressed(&"move_up") or aim_input.y > 0.5:
		slash_dir = Vector3.UP
	elif (Input.is_action_pressed(&"move_down") or aim_input.y < -0.5) and not is_on_floor():
		slash_dir = Vector3.DOWN

	_spawn_whip_slash_vfx(slash_dir)
	if audio_chime != null:
		audio_chime.play_whip_slash()

	# 宽容的攻击判定框（水平约 2.4m × 1.6m，垂直方向略放宽横向容错让下劈手感更爽）
	var box_center: Vector3
	var half_extents: Vector2
	if absf(slash_dir.y) > 0.5:
		box_center = global_position + Vector3(0.0, slash_dir.y * 1.20, 0.0)
		half_extents = Vector2(0.95, 1.20)
	else:
		box_center = global_position + Vector3(slash_dir.x * 1.25, 0.05, 0.0)
		half_extents = Vector2(1.20, 0.80)

	var pogo_triggered: bool = false
	var hit_any_enemy: bool = false
	var hit_armored_enemy: bool = false

	for node in get_tree().get_nodes_in_group(&"enemies"):
		if not (node is Node3D) or not is_instance_valid(node) or not node.has_method("take_damage"):
			continue
		var enemy := node as Node3D
		if _enemy_is_defeated(enemy):
			continue
		var e_center: Vector3 = _enemy_hit_center(enemy)
		var e_half: Vector2 = _enemy_hit_half_extents(enemy, Vector2(0.46, 0.72))
		var dx: float = absf(e_center.x - box_center.x)
		var dy: float = absf(e_center.y - box_center.y)
		if dx <= half_extents.x + e_half.x and dy <= half_extents.y + e_half.y:
			var knock_vec: Vector3 = slash_dir
			if absf(slash_dir.y) > 0.5:
				knock_vec = Vector3(signf(e_center.x - global_position.x) * 0.45, slash_dir.y * 0.2, 0.0)
			var dealt: bool = _deal_enemy_damage(enemy, 1, knock_vec, false, false, &"whip")
			if dealt:
				hit_any_enemy = true
				hitstop_requested.emit(0.025)
				camera_shake_requested.emit(0.12, 0.09)
				if slash_dir.y < -0.5 and global_position.y > e_center.y - maxf(0.5, e_half.y * 0.65):
					pogo_triggered = true
			elif slash_dir.y < -0.5 and not is_on_floor() and _enemy_allows_safe_bounce(enemy) and global_position.y > e_center.y - maxf(0.5, e_half.y * 0.65):
				# 打在 Boss 完整铜箍背壳虽 0 伤，但仍允许空中下劈 pogo 借位！
				pogo_triggered = true
				hit_armored_enemy = true
				camera_shake_requested.emit(0.09, 0.06)

	# 空中下劈命中尖刺亦可 pogo 弹起（经典空洞骑士下劈手感！）
	if slash_dir.y < -0.5 and not is_on_floor() and not pogo_triggered:
		for node in get_tree().get_nodes_in_group(&"spike_hazards"):
			var spike := node as Area3D
			if spike == null or not is_instance_valid(spike):
				continue
			var s_half := Vector2(1.95, 0.58)
			var col_node := spike.get_node_or_null("CollisionShape3D") as CollisionShape3D
			if col_node != null and col_node.shape is BoxShape3D:
				var bs := col_node.shape as BoxShape3D
				s_half = Vector2(bs.size.x * 0.5, bs.size.y * 0.5)
			if absf(spike.global_position.x - box_center.x) <= half_extents.x + s_half.x and absf(spike.global_position.y - box_center.y) <= half_extents.y + s_half.y:
				pogo_triggered = true
				if audio_chime != null:
					audio_chime.play_iron_clang()
				_flash_expanding_ring(spike.global_position + Vector3(0.0, 0.45, 0.2), Color(1.0, 0.88, 0.34), 1.4, 0.18)
				state_feedback.emit("下劈弹刺！", Color(1.0, 0.88, 0.34))
				break

	if pogo_triggered:
		velocity.y = ATTACK_POGO_SPEED
		_air_dash_available = true
		_coyote_timer = 0.0
		floor_snap_length = 0.0
		if hit_any_enemy:
			state_feedback.emit("下劈弹跳！（刷新空中冲刺）", Color(1.0, 0.72, 0.28))
		elif hit_armored_enemy:
			state_feedback.emit("下劈借位弹起！（背壳太硬，用铁球/反吐）", Color(1.0, 0.80, 0.34))
	elif hit_any_enemy:
		state_feedback.emit("围巾鞭击命中！（1 伤 · 0 耗蓝）", Color(0.96, 0.48, 0.30))


## 生成 crisp 的朱砂红金边弧形鞭击光弧（0.16s 扫过淡出）
func _spawn_whip_slash_vfx(slash_dir: Vector3) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var pivot := Node3D.new()
	pivot.name = "WhipSlashArc"
	pivot.top_level = true
	parent_node.add_child(pivot)
	pivot.global_position = Vector3(global_position.x, global_position.y + 0.05, 0.35)
	pivot.rotation = Vector3(0.0, 0.0, atan2(slash_dir.y, slash_dir.x))

	var mat_red := StandardMaterial3D.new()
	mat_red.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_red.albedo_color = Color(0.96, 0.30, 0.20, 0.92)

	var mat_gold := StandardMaterial3D.new()
	mat_gold.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_gold.albedo_color = Color(1.0, 0.88, 0.34, 0.96)

	var seg_count: int = 7
	var radius: float = 1.68
	var seg_box := BoxMesh.new()
	seg_box.size = Vector3(0.24, 0.48, 0.06)
	var edge_box := BoxMesh.new()
	edge_box.size = Vector3(0.10, 0.50, 0.08)

	for i in range(seg_count):
		var t: float = float(i) / float(seg_count - 1)
		var ang: float = lerpf(-0.92, 0.92, t)
		var width_scale: float = sin(t * PI) * 0.85 + 0.25
		var seg := MeshInstance3D.new()
		seg.mesh = seg_box
		seg.set_surface_override_material(0, mat_red)
		seg.position = Vector3(cos(ang) * radius, sin(ang) * radius, 0.0)
		seg.rotation = Vector3(0.0, 0.0, ang)
		seg.scale = Vector3(width_scale, 1.0, 1.0)
		pivot.add_child(seg)

		var edge := MeshInstance3D.new()
		edge.mesh = edge_box
		edge.set_surface_override_material(0, mat_gold)
		edge.position = Vector3(cos(ang) * (radius + 0.14), sin(ang) * (radius + 0.14), 0.02)
		edge.rotation = Vector3(0.0, 0.0, ang)
		edge.scale = Vector3(width_scale, 1.0, 1.0)
		pivot.add_child(edge)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(pivot, "scale", Vector3(1.22, 1.12, 1.0), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat_red, "albedo_color:a", 0.0, 0.16)
	tw.tween_property(mat_gold, "albedo_color:a", 0.0, 0.16)
	tw.chain().tween_callback(pivot.queue_free)


## D-62：获取当前装备大招的中文名
func get_ultimate_name() -> String:
	var idx: int = clampi(int(equipped_ultimate), 0, ULTIMATE_NAMES.size() - 1)
	return ULTIMATE_NAMES[idx]


## D-62：按 N 键循环切换 4 种爆槽大招
func cycle_ultimate() -> void:
	var next_idx: int = (int(equipped_ultimate) + 1) % ULTIMATE_NAMES.size()
	equipped_ultimate = next_idx as UltimateType
	state_feedback.emit("大招已切换为：%s（LT/Q 耗 1 格爆槽）" % get_ultimate_name(), Color(1.0, 0.86, 0.34))
	stats_changed.emit()


## D-62：LT / Q 释放当前装备的爆槽大招（每次耗 1 格 100.0 爆槽）
func trigger_ultimate(aim_input: Vector2 = Vector2.ZERO) -> bool:
	if current_state == MoveState.RESPAWN:
		return false
	if overcharge_energy < ULTIMATE_COST - 0.001:
		state_feedback.emit("需要至少 1 格爆槽才能施放大招（弹反或重撞可攒！）", Color(0.95, 0.42, 0.36))
		return false

	overcharge_energy = maxf(0.0, overcharge_energy - ULTIMATE_COST)
	stats_changed.emit()

	match equipped_ultimate:
		UltimateType.SHOCKWAVE:
			_cast_ultimate_shockwave()
		UltimateType.CANNON:
			_cast_ultimate_cannon(aim_input)
		UltimateType.HEAL:
			_cast_ultimate_heal()
		UltimateType.METEOR:
			_cast_ultimate_meteor(aim_input)
	return true


func _cast_ultimate_shockwave() -> void:
	_apply_radial_blast(global_position, 6.2, 3, 2.5, Color(1.0, 0.88, 0.28), &"ultimate_shockwave")
	if audio_chime != null:
		audio_chime.play_ultimate_blast()
		audio_chime.play_parry_ding()
	hitstop_requested.emit(0.06)
	camera_shake_requested.emit(0.45, 0.28)
	state_feedback.emit("洪钟震波！3 伤 + 震晕 2.5s · 碎脆墙清弹幕！", Color(1.0, 0.88, 0.28))


func _cast_ultimate_cannon(aim_input: Vector2) -> void:
	var dir_3d: Vector3 = resolve_dash_direction(aim_input)
	if absf(dir_3d.x) > 0.1:
		facing = 1.0 if dir_3d.x > 0.0 else -1.0
	var parent_node: Node = get_parent()
	if parent_node != null:
		var proj := EnemyProjectile.new()
		proj.name = "PlayerCannonProjectile"
		proj.owner_enemy = null

		var shape_node := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 0.36
		shape_node.shape = sph
		proj.add_child(shape_node)

		var orb := MeshInstance3D.new()
		orb.name = "OrbMesh"
		var mesh := SphereMesh.new()
		mesh.radius = 0.36
		mesh.height = 0.72
		orb.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.96, 0.56)
		mat.emission_enabled = true
		mat.emission = Color(0.40, 0.98, 0.92)
		mat.emission_energy_multiplier = 4.0
		orb.set_surface_override_material(0, mat)
		proj.add_child(orb)

		parent_node.add_child(proj)
		proj.global_position = Vector3(global_position.x, global_position.y, 0.0) + dir_3d * 0.95
		proj.hit_source = &"ultimate_cannon"
		proj.setup_player_reflected(dir_3d, 24.0, 3, true, 1.8)

	_flash_expanding_ring(global_position + Vector3(0.0, 0.0, 0.2), Color(0.46, 0.98, 0.92), 2.8, 0.26)
	if audio_chime != null:
		audio_chime.play_ultimate_blast()
		audio_chime.play_parry_ding()
	camera_shake_requested.emit(0.32, 0.20)
	state_feedback.emit("裂空鸣炮！穿透金青重炮轰击！", Color(0.46, 0.98, 0.92))


func _cast_ultimate_heal() -> void:
	hp = mini(MAX_HP, hp + 2)
	_flash_expanding_ring(global_position + Vector3(0.0, 0.0, 0.2), Color(0.38, 0.96, 0.62), 3.4, 0.42)
	if audio_chime != null:
		audio_chime.play_save_bell()
	stats_changed.emit()
	state_feedback.emit("金钟回春！恢复 +2 HP（当前 %d / %d）" % [hp, MAX_HP], Color(0.44, 0.98, 0.66))


func _cast_ultimate_meteor(aim_input: Vector2) -> void:
	if current_state == MoveState.MAGNET or current_state == MoveState.SWING:
		_tether_lock_until_release = true
	_exit_magnet()
	_exit_swing()
	_continuous_jet_active = false
	_continuous_jet_is_iron = false
	_last_orange_bounce_type = &""
	_dash_timer = 0.0
	_jet_timer = 0.0
	_was_gliding = false
	_jelly_pulse_timer = 0.0
	_jump_buffer_timer = 0.0
	_meteor_active = true
	_meteor_hit_solid = false
	_meteor_safety_timer = 1.5
	_apply_collider_mode(true)
	current_state = MoveState.IRON_BALL
	floor_snap_length = 0.0
	if gravity_strength <= 0.001:
		_meteor_dir = resolve_dash_direction(aim_input)
		_meteor_hop_timer = 0.0
		velocity = _meteor_dir * 28.0
	else:
		_meteor_dir = Vector3.DOWN
		_meteor_hop_timer = 0.10
		velocity = Vector3(0.0, 9.5, 0.0)
	if audio_chime != null:
		audio_chime.play_ultimate_blast()
	state_feedback.emit("千钧流星！蓄势陨落！", Color(1.0, 0.68, 0.22))


func _process_meteor_slam(delta: float) -> void:
	_apply_collider_mode(true)
	current_state = MoveState.IRON_BALL
	floor_snap_length = 0.0
	if _meteor_hop_timer > 0.0:
		_meteor_hop_timer -= delta
		velocity.x *= 0.85
		velocity.y = maxf(2.0, velocity.y - 36.0 * delta)
		if _meteor_hop_timer <= 0.0:
			velocity = _meteor_dir * 28.0
	else:
		velocity = _meteor_dir * 28.0


func _detonate_meteor_impact(holding_iron_ball: bool) -> void:
	_meteor_active = false
	_meteor_hop_timer = 0.0
	_meteor_hit_solid = false
	_apply_radial_blast(global_position, 5.5, 3, 2.0, Color(1.0, 0.70, 0.22), &"ultimate_meteor")
	if audio_chime != null:
		audio_chime.play_iron_clang()
		audio_chime.play_ultimate_blast()
	hitstop_requested.emit(0.07)
	camera_shake_requested.emit(0.50, 0.30)
	velocity = Vector3.ZERO
	if holding_iron_ball and _has_any_energy():
		_apply_collider_mode(true)
		current_state = MoveState.IRON_BALL
	else:
		_apply_collider_mode(false)
		current_state = MoveState.NORMAL
	state_feedback.emit("千钧流星轰地！5.5m 震波重创 & 碎墙！", Color(1.0, 0.72, 0.22))


## 大招通用范围冲击：震伤/震晕敌人、震碎脆墙、清除敌方光弹并扩散光环
func _apply_radial_blast(center: Vector3, radius: float, damage: int, stun_sec: float, ring_color: Color, hit_source: StringName = &"") -> void:
	_flash_expanding_ring(center + Vector3(0.0, 0.0, 0.25), ring_color, radius, 0.38)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if not (node is Node3D) or not is_instance_valid(node) or not node.has_method("take_damage"):
			continue
		var enemy := node as Node3D
		if _enemy_is_defeated(enemy):
			continue
		var diff: Vector3 = _enemy_hit_center(enemy) - center
		diff.z = 0.0
		if diff.length() <= radius:
			var push_dir: Vector3 = diff.normalized() if diff.length_squared() > 0.01 else Vector3.RIGHT
			_deal_enemy_damage(enemy, damage, push_dir, true, true, hit_source)
			if enemy.has_method("apply_stun"):
				enemy.call("apply_stun", stun_sec, push_dir)
	for node in get_tree().get_nodes_in_group(&"brittle_walls"):
		var wall := node as WallSurface
		if wall == null or not is_instance_valid(wall) or wall.is_broken:
			continue
		var diff: Vector3 = wall.global_position - center
		diff.z = 0.0
		if diff.length() <= radius:
			var blast_dir: Vector3 = diff.normalized() if diff.length_squared() > 0.01 else Vector3.RIGHT
			wall.shatter(blast_dir)
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		var proj := node as EnemyProjectile
		if proj == null or not is_instance_valid(proj) or proj.is_player_reflected:
			continue
		var diff: Vector3 = proj.global_position - center
		diff.z = 0.0
		if diff.length() <= radius:
			proj.queue_free()


func _flash_expanding_ring(world_pos: Vector3, color: Color, target_radius: float, duration: float) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var ring := MeshInstance3D.new()
	ring.top_level = true
	var torus := TorusMesh.new()
	torus.inner_radius = 0.86
	torus.outer_radius = 1.0
	torus.rings = 40
	torus.ring_segments = 10
	ring.mesh = torus
	ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(color.r, color.g, color.b, 0.92)
	ring.set_surface_override_material(0, mat)
	parent_node.add_child(ring)
	ring.global_position = world_pos
	ring.scale = Vector3(0.4, 0.4, 0.4)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(target_radius, target_radius, target_radius), duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, duration)
	tw.chain().tween_callback(ring.queue_free)


func _update_scarf_tether() -> void:
	if _scarf_tether == null:
		return
	var has_end: bool = (
		current_state == MoveState.SWING
		and _swing_anchor != null
		and is_instance_valid(_swing_anchor)
		and current_state != MoveState.RESPAWN
	)
	if not has_end:
		_scarf_tether.visible = false
		return
	var end_pos: Vector3 = _swing_anchor.global_position
	var start_pos := global_position + Vector3(0.0, 0.04, 0.0)
	var delta_xy := Vector3(end_pos.x - start_pos.x, end_pos.y - start_pos.y, 0.0)
	var dist: float = delta_xy.length()
	if dist < 0.05:
		_scarf_tether.visible = false
	else:
		_scarf_tether.visible = true
		_scarf_tether.global_position = Vector3((start_pos.x + end_pos.x) * 0.5, (start_pos.y + end_pos.y) * 0.5, 0.10)
		_scarf_tether.rotation = Vector3(0.0, 0.0, atan2(delta_xy.y, delta_xy.x))
		_scarf_tether.scale = Vector3(dist, 1.0, 1.0)


func _start_continuous_jet(aim_input: Vector2, is_iron: bool) -> void:
	if current_state == MoveState.MAGNET or current_state == MoveState.SWING:
		_tether_lock_until_release = true
	_exit_magnet()
	_exit_swing()
	_jet_dir = resolve_dash_direction(aim_input)
	if absf(_jet_dir.x) > 0.15:
		facing = 1.0 if _jet_dir.x > 0.0 else -1.0
	_continuous_jet_active = true
	_continuous_jet_is_iron = is_iron
	_afterimage_timer = 0.0
	if _dash_cooldown <= 0.0:
		_dash_cooldown = 0.42
		_invuln_timer = maxf(_invuln_timer, 0.18)
	_apply_collider_mode(is_iron)
	current_state = MoveState.IRON_JET if is_iron else MoveState.DASH
	if is_iron:
		camera_shake_requested.emit(0.18, 0.14)
		state_feedback.emit("铁球全向持续喷气！(B+RB)", Color(1.0, 0.72, 0.24))
	elif _parry_window_timer > 0.0:
		state_feedback.emit("缩钟弹反冲刺！(LB+RB)", Color(1.0, 0.88, 0.28))
	else:
		state_feedback.emit("全向持续喷气！（按住 RB 任意方向）", Color(0.50, 0.88, 0.92))


func _stop_continuous_jet(exhausted: bool, holding_iron_ball: bool, holding_tuck: bool) -> void:
	_continuous_jet_active = false
	_continuous_jet_is_iron = false
	_bounce_dir_lock_timer = 0.0
	var stay_iron_ball: bool = not exhausted and _has_any_energy() and holding_iron_ball
	var stay_bell_tuck: bool = not exhausted and _has_any_energy() and (not stay_iron_ball) and holding_tuck
	velocity *= 0.65 if stay_iron_ball else 0.55
	if stay_iron_ball:
		_apply_collider_mode(true)
		if current_state == MoveState.DASH or current_state == MoveState.IRON_JET:
			current_state = MoveState.IRON_BALL
	elif stay_bell_tuck:
		_apply_collider_mode(false)
		if current_state == MoveState.DASH or current_state == MoveState.IRON_JET:
			current_state = MoveState.BELL_TUCK
	else:
		_apply_collider_mode(false)
		if current_state == MoveState.DASH or current_state == MoveState.IRON_JET:
			current_state = MoveState.NORMAL
	if exhausted:
		_jet_lock_until_release = true
		if not energy_exhausted:
			state_feedback.emit("能量耗尽，喷气停止", Color(0.65, 0.85, 0.90))


func _start_dash(move_x: float) -> void:
	if not _spend_energy(dash_cost):
		return
	if current_state == MoveState.MAGNET or current_state == MoveState.SWING:
		_tether_lock_until_release = true
	_exit_magnet()
	_exit_swing()
	var dir_x: float = signf(move_x) if absf(move_x) > 0.1 else facing
	facing = dir_x
	_jet_dir = Vector3(dir_x, 0.0, 0.0)
	_dash_timer = dash_duration
	_dash_cooldown = 0.42
	_invuln_timer = maxf(_invuln_timer, dash_duration + 0.06)
	if not is_on_floor():
		_air_dash_available = false
	velocity = Vector3(dir_x * dash_speed, 0.0, 0.0)
	current_state = MoveState.DASH
	_afterimage_timer = 0.0
	state_feedback.emit("短距冲刺！", Color(0.50, 0.88, 0.92))


func _start_iron_jet(move_x: float, holding_down: bool) -> void:
	if not _spend_energy(jet_cost):
		return
	if current_state == MoveState.MAGNET or current_state == MoveState.SWING:
		_tether_lock_until_release = true
	_exit_magnet()
	_exit_swing()
	var dir_x: float = signf(move_x) if absf(move_x) > 0.1 else facing
	facing = dir_x
	_jet_timer = jet_duration
	_dash_cooldown = 0.50
	_invuln_timer = maxf(_invuln_timer, jet_duration + 0.08)
	var dir := Vector3(dir_x, -0.18 if (holding_down and not is_on_floor()) else 0.0, 0.0).normalized()
	_jet_dir = dir
	velocity = dir * jet_speed
	_apply_collider_mode(true)
	current_state = MoveState.IRON_JET
	_afterimage_timer = 0.0
	camera_shake_requested.emit(0.18, 0.14)
	state_feedback.emit("铁球喷气冲撞！(B+RB)", Color(1.0, 0.72, 0.24))


## 执行带多子步防穿墙的移动，并在碰撞前后用「碰撞前一帧速度」判定三态撞墙！
func _perform_move_and_collide(delta: float, move_x: float) -> void:
	if _is_zero_g() or current_state == MoveState.MAGNET or current_state == MoveState.SWING or _bounce_unsnap_timer > 0.0 or _dash_timer > 0.0 or _jet_timer > 0.0 or _continuous_jet_active or velocity.y > 0.5:
		floor_snap_length = 0.0
	elif current_state == MoveState.IRON_BALL and is_on_floor():
		floor_snap_length = 0.42
	else:
		floor_snap_length = 0.28

	# 高速铁球、喷气或弹球狂欢态统一强开多子步（上限 6），彻底杜绝 32 m/s 穿墙
	var speed: float = velocity.length()
	var substeps: int = 1
	if (_pinball_rally_active or current_state == MoveState.IRON_BALL or current_state == MoveState.IRON_JET) and speed > 13.0:
		substeps = clampi(int(ceilf((speed * delta) / 0.16)), 2, 6)

	var is_ball_or_jet: bool = current_state == MoveState.IRON_BALL or current_state == MoveState.IRON_JET
	var full_delta: float = delta

	if substeps == 1:
		var pre_vel: Vector3 = velocity
		velocity.z = 0.0
		move_and_slide()
		global_position.z = 0.0
		velocity.z = 0.0
		_handle_wall_collisions(pre_vel, move_x)
	else:
		# 多子步 move_and_collide 精确检测每一小步的撞墙法线和撞前速度
		var step_dt: float = full_delta / float(substeps)
		for _s in range(substeps):
			var pre_vel: Vector3 = velocity
			var motion: Vector3 = pre_vel * step_dt
			motion.z = 0.0
			var col: KinematicCollision3D = move_and_collide(motion)
			global_position.z = 0.0
			if col != null:
				var handled: bool = _resolve_single_collision(col.get_collider(), col.get_normal(), col.get_position(), pre_vel, move_x)
				if handled:
					break
				# 普通滑动：消掉法线分量后继续用 move_and_slide 更新落地状态，并补检二次撞墙
				var slid_vel: Vector3 = velocity.slide(col.get_normal())
				slid_vel.z = 0.0
				velocity = slid_vel
				move_and_slide()
				global_position.z = 0.0
				velocity.z = 0.0
				_handle_wall_collisions(slid_vel, move_x)
				break


func _handle_wall_collisions(pre_vel: Vector3, move_x: float) -> void:
	for i in range(get_slide_collision_count()):
		var col: KinematicCollision3D = get_slide_collision(i)
		if _resolve_single_collision(col.get_collider(), col.get_normal(), col.get_position(), pre_vel, move_x):
			return


## 返回 true 表示已触发特殊墙面响应（碎墙/停铁/弹橙/棘刺弹反），应停止继续覆盖 velocity
func _resolve_single_collision(collider_obj: Object, raw_normal: Vector3, contact_pos: Vector3, pre_vel: Vector3, move_x: float) -> bool:
	var n := Vector3(raw_normal.x, raw_normal.y, 0.0)
	if n.length_squared() < 0.0001:
		return false
	n = n.normalized()

	var is_ball_or_jet: bool = current_state == MoveState.IRON_BALL or current_state == MoveState.IRON_JET

	# 直接高速撞到敌人（仅黑铁球/喷气态）：鸭子类型兼容小怪与 Boss！
	if is_ball_or_jet and collider_obj is Node3D and (collider_obj as Node3D).is_in_group(&"enemies") and (collider_obj as Node3D).has_method("take_damage"):
		var enemy := collider_obj as Node3D
		if not _enemy_is_defeated(enemy) and (pre_vel.length() >= 6.8 or _is_iron_jet_active()):
			var hit_src: StringName = _last_orange_bounce_type if _last_orange_bounce_type != &"" else &"iron_ball"
			if _deal_enemy_damage(enemy, 2, pre_vel, true, false, hit_src):
				_on_heavy_enemy_impact(enemy)
			elif enemy.has_method("get_rejected_heavy_bounce_vel"):
				var rej_vel: Vector3 = enemy.call("get_rejected_heavy_bounce_vel") as Vector3
				if rej_vel.length_squared() > 0.01:
					velocity = Vector3(rej_vel.x, rej_vel.y, 0.0)
					_bounce_unsnap_timer = 0.16
			elif enemy.has_method("get_rejected_heavy_bounce_vy"):
				var rej_vy: float = float(enemy.call("get_rejected_heavy_bounce_vy"))
				if rej_vy > 0.0:
					velocity.y = maxf(velocity.y, rej_vy)
		return false

	# 狂欢态仅在按住 B 且有初速度时撞实体墙体保持高速弹性反弹（速率钳死 [12.0, 32.0]），松 B 绝不反弹
	var is_solid_rally_wall: bool = (collider_obj is StaticBody3D) and not (collider_obj is WallSurface and (collider_obj as WallSurface).surface_kind == WallSurface.SurfaceKind.BRITTLE)
	if _pinball_rally_active and is_holding_iron_ball() and pre_vel.length() >= PLAYER_BOUNCE_MIN_SPEED and is_solid_rally_wall:
		if _last_bounce_wall == collider_obj and _bounce_same_wall_cd > 0.0:
			return true
		var r_dir: Vector3 = pre_vel.bounce(n)
		if r_dir.length_squared() < 0.01 or r_dir.dot(n) < 0.12 * r_dir.length():
			r_dir = n + Vector3(0.0, 0.25 if absf(n.y) < 0.5 else 0.0, 0.0)
		var rally_spd: float = clampf(pre_vel.length(), PINBALL_MIN_SPEED, PINBALL_MAX_SPEED)
		velocity = r_dir.normalized() * rally_spd
		global_position += n * 0.08
		_bounce_unsnap_timer = 0.12
		_last_bounce_wall = collider_obj as Node
		_bounce_same_wall_cd = 0.04
		if audio_chime != null:
			audio_chime.play_bounce_boing()
		return true

	if not (collider_obj is WallSurface):
		return false
	var wall := collider_obj as WallSurface
	var impact_normal_speed: float = -pre_vel.dot(n)
	var total_speed: float = pre_vel.length()

	# D-63：绯红金棘刺弹反墙（任何形态撞上都触发！必须卡瞬间按 LB 弹反，否则中断弹射并受罚！）
	if wall.surface_kind == WallSurface.SurfaceKind.HAZARD_BOUNCE:
		if _last_bounce_wall == wall and _bounce_same_wall_cd > 0.0:
			return false
		if impact_normal_speed >= 0.6 or total_speed >= 1.2:
			_bounce_unsnap_timer = 0.16
			global_position += n * 0.08
			if _parry_window_timer > 0.0:
				_consume_parry_success()
				var reflected: Vector3 = pre_vel.bounce(n)
				if reflected.length_squared() < 1.0 or reflected.dot(n) < 0.2 * reflected.length():
					reflected = n
				var base_clamped: float = clampf(total_speed, wall.bounce_speed_min, wall.bounce_speed_max)
				var launch_speed: float = maxf(base_clamped * 1.25, 19.5)
				velocity = reflected.normalized() * launch_speed
				_air_dash_available = true
				normal_energy = max_normal_energy
				energy_exhausted = false
				gain_overcharge(1)
				if _continuous_jet_active and _has_any_energy():
					_jet_dir = reflected.normalized()
					_bounce_dir_lock_timer = 0.16
				_last_bounce_wall = wall
				_bounce_same_wall_cd = 0.08
				wall.trigger_hazard_bounce(contact_pos, n, true)
				_flash_parry_ring(true)
				if audio_chime != null:
					audio_chime.play_parry_ding()
				hitstop_requested.emit(0.06)
				camera_shake_requested.emit(0.28, 0.16)
				state_feedback.emit("叮！棘刺弹反成功 · 满蓝+超速连弹", Color(1.0, 0.90, 0.28))
				stats_changed.emit()
				return true
			# 未卡住 LB 弹反窗：弹势中断，缩钟硬扛耗 45% 能量，否则掉 1 HP！
			_jet_timer = 0.0
			_continuous_jet_active = false
			_continuous_jet_is_iron = false
			_jet_lock_until_release = true
			_restore_state_after_jet_wall_stop()
			_last_bounce_wall = wall
			_bounce_same_wall_cd = 0.16
			wall.trigger_hazard_bounce(contact_pos, n, false)
			if current_state == MoveState.BELL_TUCK and _has_any_energy():
				_spend_energy(max_normal_energy * iron_block_drain_ratio)
				if audio_chime != null:
					audio_chime.play_iron_clang()
				camera_shake_requested.emit(0.20, 0.14)
				if energy_exhausted:
					_exit_bell_tuck()
			else:
				take_damage(1, n)
			velocity = n * 6.5 + Vector3(0.0, 4.0, 0.0)
			state_feedback.emit("棘刺弹反墙！须在撞击瞬间按 LB 弹反！", Color(1.0, 0.34, 0.30))
			return true
		return false

	# 以下三态响应仅黑铁球/喷气态生效；千钧流星坠击落地时标记实墙引爆！
	if _meteor_active and _meteor_hop_timer <= 0.0 and wall.surface_kind != WallSurface.SurfaceKind.BRITTLE:
		_meteor_hit_solid = true

	if not is_ball_or_jet:
		return false

	# 1. 乳白脆墙：高速撞碎穿过去 + 回普通蓝 + 短顿帧！
	if wall.surface_kind == WallSurface.SurfaceKind.BRITTLE and not wall.is_broken:
		if impact_normal_speed >= 8.2 or total_speed >= 10.0 or _is_iron_jet_active():
			wall.shatter(pre_vel)
			velocity = pre_vel * 0.80
			_refill_normal_energy(28.0)
			if audio_chime != null:
				audio_chime.play_brittle_shatter()
			hitstop_requested.emit(0.055)
			camera_shake_requested.emit(0.28, 0.18)
			state_feedback.emit("脆墙碎穿！+28 普通能量", Color(0.75, 0.96, 1.0))
			return true
		elif impact_normal_speed >= 2.2:
			velocity = pre_vel.bounce(n) * 0.25
			if audio_chime != null:
				audio_chime.play_wobble_creak()
			state_feedback.emit("速度太慢没撞碎（斜坡滚球或 B+RB 喷气！）", Color(0.92, 0.90, 0.82))
			return true
		return false

	# 2. 深炭金属墙：「咣！」停住迸火星（D-39：持续 B+RB 铁球喷气顶墙保持 IRON_JET，不踢出喷气也不锁死！）
	if wall.surface_kind == WallSurface.SurfaceKind.IRON:
		if impact_normal_speed >= 3.2:
			if _continuous_jet_active and _continuous_jet_is_iron and _has_any_energy():
				_apply_collider_mode(true)
				current_state = MoveState.IRON_JET
				velocity = pre_vel.slide(n) * 0.25 + n * minf(0.8, impact_normal_speed * 0.06)
				if _iron_impact_cd <= 0.0:
					_iron_impact_cd = 0.25
					wall.trigger_iron_impact(contact_pos, n)
					if audio_chime != null:
						audio_chime.play_iron_clang()
					hitstop_requested.emit(0.04)
					camera_shake_requested.emit(0.32, 0.20)
					state_feedback.emit("「咣！」深炭铁墙阻挡（持续喷气中）", Color(0.98, 0.78, 0.36))
				return true
			wall.trigger_iron_impact(contact_pos, n)
			_jet_timer = 0.0
			_continuous_jet_active = false
			_continuous_jet_is_iron = false
			_jet_lock_until_release = true
			_restore_state_after_jet_wall_stop()
			velocity = pre_vel.slide(n) * 0.15 + n * minf(1.8, impact_normal_speed * 0.10)
			if audio_chime != null:
				audio_chime.play_iron_clang()
			hitstop_requested.emit(0.04)
			camera_shake_requested.emit(0.32, 0.20)
			state_feedback.emit("「咣！」深炭铁墙死死停住", Color(0.98, 0.78, 0.36))
			return true
		return false

	# 3. 亮柿子橙弹性墙：铁球/喷气须有真实初速度（>= 5.5）且法向真正撞上（>= 0.8），防原地紧贴按 B 飞出！
	# 注意：普通形态踩上去绝对不会乱弹！
	if wall.surface_kind == WallSurface.SurfaceKind.ORANGE_BOUNCE and is_ball_or_jet:
		if _last_bounce_wall == wall and _bounce_same_wall_cd > 0.0:
			return false
		if total_speed < PLAYER_BOUNCE_MIN_SPEED or impact_normal_speed < ORANGE_BOUNCE_MIN_NORMAL_SPEED:
			return false
		var reflected: Vector3 = pre_vel.bounce(n)
		if reflected.length_squared() < 1.0:
			reflected = n * wall.bounce_speed_min
		# 方向键微偏 ±12°，方便精准爬弹球塔
		if absf(move_x) > 0.1:
			var steer_rad: float = deg_to_rad(-12.0 * signf(move_x))
			reflected = reflected.rotated(Vector3.BACK, steer_rad)
			# 保证反弹依然朝墙外飞，不能扎回墙里！
			if reflected.dot(n) < 0.22 * reflected.length():
				reflected = pre_vel.bounce(n)
		var clamped_speed: float = clampf(reflected.length(), wall.bounce_speed_min, wall.bounce_speed_max)
		var is_perfect_bounce: bool = _parry_window_timer > 0.0
		if is_perfect_bounce:
			_consume_parry_success()
			clamped_speed = minf(clamped_speed * 1.20, wall.bounce_speed_max * 1.25)
			_refill_normal_energy(24.0)
			_flash_parry_ring(true)
		_last_orange_bounce_type = &"orange_parry_boost" if is_perfect_bounce else &"orange_bounce"
		velocity = reflected.normalized() * clamped_speed
		global_position += n * 0.08
		_bounce_unsnap_timer = 0.16
		_air_dash_available = true
		if _continuous_jet_active and _continuous_jet_is_iron and _has_any_energy():
			# D-39：持续 B+RB 铁球喷气撞橙墙后不断流、不锁键，改向并短暂锁住反射方向继续飞！
			_jet_dir = reflected.normalized()
			_bounce_dir_lock_timer = 0.16
			_apply_collider_mode(true)
			current_state = MoveState.IRON_JET
		else:
			_jet_timer = 0.0
			_continuous_jet_active = false
			_continuous_jet_is_iron = false
			_jet_lock_until_release = true
			_restore_state_after_jet_wall_stop()
		_last_bounce_wall = wall
		_bounce_same_wall_cd = 0.08
		wall.trigger_bounce(contact_pos, n)
		if audio_chime != null:
			if is_perfect_bounce:
				audio_chime.play_parry_ding()
			else:
				audio_chime.play_bounce_boing()
		hitstop_requested.emit(0.045 if is_perfect_bounce else 0.03)
		camera_shake_requested.emit(0.24 if is_perfect_bounce else 0.18, 0.14 if is_perfect_bounce else 0.12)
		if is_perfect_bounce:
			state_feedback.emit("卡点弹反！超速连弹 +24 蓝", Color(1.0, 0.88, 0.28))
		else:
			state_feedback.emit("橙墙 100% 弹性反弹！（撞击瞬间按 LB 可超速 +24 蓝）", Color(1.0, 0.56, 0.18))
		return true

	return false


## 喷气撞上铁墙或弹性墙中断后，若玩家仍按住 B 保持黑铁球，若仅按住 LB 保持缩钟（不闪烁、不重发提示）
func _restore_state_after_jet_wall_stop() -> void:
	if _has_any_energy():
		if is_holding_iron_ball():
			_apply_collider_mode(true)
			current_state = MoveState.IRON_BALL
		elif Input.is_action_pressed(&"bell_tuck"):
			_apply_collider_mode(false)
			current_state = MoveState.BELL_TUCK


func _check_enemy_overlap() -> void:
	if current_state == MoveState.RESPAWN:
		return
	var is_iron_form: bool = current_state == MoveState.IRON_BALL or current_state == MoveState.IRON_JET
	var enemies := get_tree().get_nodes_in_group(&"enemies")
	for node in enemies:
		if not (node is Node3D) or not is_instance_valid(node) or not node.has_method("take_damage"):
			continue
		var enemy := node as Node3D
		if _enemy_is_defeated(enemy) or _enemy_is_flung(enemy):
			continue
		var e_center: Vector3 = _enemy_hit_center(enemy)
		var diff: Vector3 = global_position - e_center
		diff.z = 0.0
		if enemy.has_method("get_hit_half_extents"):
			var e_half: Vector2 = enemy.call("get_hit_half_extents") as Vector2
			var p_rx: float = 0.46 if is_iron_form else 0.34
			var p_ry: float = 0.46 if is_iron_form else 0.62
			if absf(diff.x) > e_half.x + p_rx or absf(diff.y) > e_half.y + p_ry:
				continue
		else:
			if absf(diff.x) > 1.05 or absf(diff.y) > 1.15:
				continue

		var stun_left: float = _enemy_stun_timer(enemy)
		var atk_weight: StringName = _enemy_attack_weight(enemy)
		var parry_tier: StringName = get_active_parry_tier()
		# Priority 1: 精准弹反窗（轻 LB 遇重冲触发破钟震飞；重 B+LB 遇重冲触发双向爆弹！）
		if _parry_window_timer > 0.0 and stun_left <= 0.0:
			if atk_weight == &"heavy" and parry_tier != &"heavy":
				_trigger_light_vs_heavy_guard_break(enemy)
			else:
				_trigger_parry_success(enemy, true, parry_tier)
			continue

		# 狂欢态全程 0 碰撞伤（防止弹球乱飞擦碰 Boss 误扣血）
		if _pinball_rally_active:
			continue

		# Priority 2: 仅轻态缩钟防御（BELL_TUCK，弹反窗过期后）：重冲同样震飞破钟，轻击维持 D-54（耗 45% 蓝或扣 1 HP）
		if current_state == MoveState.BELL_TUCK and _parry_window_timer <= 0.0 and stun_left <= 0.0 and _enemy_hit_cooldown <= 0.0:
			if atk_weight == &"heavy":
				_trigger_light_vs_heavy_guard_break(enemy)
				continue
			_enemy_hit_cooldown = 0.55
			var push_dir: float = signf(diff.x) if absf(diff.x) > 0.05 else -facing
			if absf(push_dir) < 0.1:
				push_dir = -1.0
			if not energy_exhausted and _has_any_energy():
				_spend_energy(max_normal_energy * iron_block_drain_ratio)
				if audio_chime != null:
					audio_chime.play_iron_clang()
				camera_shake_requested.emit(0.16, 0.12)
				velocity = Vector3(push_dir * 5.5, maxf(velocity.y, 3.0), 0.0)
				state_feedback.emit("缩钟硬扛！大幅消耗能量（未卡准弹反窗）", Color(0.95, 0.72, 0.42))
				if energy_exhausted:
					_exit_bell_tuck()
			else:
				take_damage(1, Vector3(push_dir, 0.5, 0.0))
			continue

		# 1. 跳踩头顶（友好平台手感；Boss 完整背壳也允许安全弹起）
		if not is_iron_form and velocity.y < -0.5 and diff.y > 0.35:
			var stomp_hit: bool = _deal_enemy_damage(enemy, 1, Vector3(signf(-diff.x), -1.0, 0.0), false, false, &"stomp")
			if stomp_hit or _enemy_allows_safe_bounce(enemy):
				velocity.y = 12.2
				_air_dash_available = true
				if stomp_hit:
					hitstop_requested.emit(0.035)
					state_feedback.emit("跳踩命中！（试试 LB 弹反或 B/F 铁球重撞）", Color(0.95, 0.85, 0.42))
				if audio_chime != null:
					audio_chime.play_bounce_boing()
			continue

		# 2. 黑铁球 / 喷气冲撞（优先携带显式橙墙来源；Boss 翻肚皮重砸由 Boss 自行结算 6 伤与 vy=11.5！）
		if is_iron_form and (velocity.length() >= 6.0 or _is_iron_jet_active()):
			var hit_src: StringName = _last_orange_bounce_type if _last_orange_bounce_type != &"" else &"iron_ball"
			var hit_dir := Vector3(velocity.x, velocity.y, 0.0)
			if hit_dir.length_squared() < 0.04:
				hit_dir = Vector3(signf(-diff.x) if absf(diff.x) > 0.05 else facing, 0.3, 0.0)
			if _deal_enemy_damage(enemy, 2, hit_dir, true, false, hit_src):
				_on_heavy_enemy_impact(enemy)
			elif enemy.has_method("get_rejected_heavy_bounce_vel"):
				var rej_vel: Vector3 = enemy.call("get_rejected_heavy_bounce_vel") as Vector3
				if rej_vel.length_squared() > 0.01:
					velocity = Vector3(rej_vel.x, rej_vel.y, 0.0)
					_bounce_unsnap_timer = 0.16
			elif enemy.has_method("get_rejected_heavy_bounce_vy"):
				var rej_vy: float = float(enemy.call("get_rejected_heavy_bounce_vy"))
				if rej_vy > 0.0:
					velocity.y = maxf(velocity.y, rej_vy)
			continue

		# 3. RB 冲刺近身撞击（无围巾也能测战斗）
		if current_state == MoveState.DASH:
			if _deal_enemy_damage(enemy, 1, Vector3(facing, 0.2, 0.0), false, false, &"dash"):
				hitstop_requested.emit(0.035)
				camera_shake_requested.emit(0.16, 0.12)
				state_feedback.emit("冲刺撞击！", Color(0.55, 0.90, 0.96))
			continue

		# 4. 普通碰触（未晕的敌人）→ 玩家受伤
		if stun_left <= 0.0 and _invuln_timer <= 0.0 and _enemy_hit_cooldown <= 0.0:
			_enemy_hit_cooldown = 0.6
			take_damage(1, Vector3(signf(diff.x) if absf(diff.x) > 0.05 else -1.0, 0.5, 0.0))


func _check_melee_parry_enemy() -> void:
	var enemies := get_tree().get_nodes_in_group(&"enemies")
	for node in enemies:
		if not (node is Node3D) or not is_instance_valid(node) or not node.has_method("take_damage"):
			continue
		var enemy := node as Node3D
		if _enemy_is_defeated(enemy) or _enemy_stun_timer(enemy) > 0.0 or _enemy_is_grabbed(enemy):
			continue
		if not _enemy_is_parryable(enemy):
			continue
		var e_center: Vector3 = _enemy_hit_center(enemy)
		var atk_weight: StringName = _enemy_attack_weight(enemy)
		var parry_tier: StringName = get_active_parry_tier()
		var parry_reach: float = 3.1
		if enemy.has_method("get_hit_half_extents"):
			var e_half: Vector2 = enemy.call("get_hit_half_extents") as Vector2
			parry_reach = maxf(3.1, e_half.x + 1.85)
		# 误按轻 LB 遇重冲时收紧到近身才触发破钟，避免老远提前误震飞
		if atk_weight == &"heavy" and parry_tier != &"heavy":
			var tight_reach: float = 2.1
			if enemy.has_method("get_hit_half_extents"):
				var e_half2: Vector2 = enemy.call("get_hit_half_extents") as Vector2
				tight_reach = maxf(2.1, e_half2.x + 0.95)
			if (global_position - e_center).length() <= tight_reach:
				_trigger_light_vs_heavy_guard_break(enemy)
				return
			continue
		var dist: float = (global_position - e_center).length()
		if dist <= parry_reach:
			_trigger_parry_success(enemy, true, parry_tier)
			return


## 通用弹射物主动弹反扫描（与 _check_melee_parry_enemy 对称：消除晚 1 帧按 LB 回调抢跑，零 Boss 特例耦合）
func _check_projectile_parry() -> void:
	if _parry_window_timer <= 0.0 or has_swallowed_projectile or current_state == MoveState.MAGNET or current_state == MoveState.RESPAWN:
		return
	var best_proj: EnemyProjectile = null
	var best_dist: float = 1.45
	var p_pos := Vector2(global_position.x, global_position.y)
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if not (node is EnemyProjectile) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var proj := node as EnemyProjectile
		if proj.is_player_reflected or proj.is_reflected or not proj.can_parry:
			continue
		var hit_c: Vector3 = proj.get_hit_center() if proj.has_method("get_hit_center") else proj.global_position
		var dist: float = p_pos.distance_to(Vector2(hit_c.x, hit_c.y))
		if dist <= best_dist:
			best_dist = dist
			best_proj = proj
	if best_proj != null:
		var handled: String = receive_projectile(best_proj)
		# 重钟 (B+LB) 震碎可吞炮弹时返回 "blocked"，一并销毁防止残留连帧重复响铃
		if handled == "parried" or handled == "blocked":
			best_proj.queue_free()


func _on_heavy_enemy_impact(enemy: Node3D) -> void:
	var preserve_vx: bool = false
	var bounce_vy: float = -1.0
	var grant_oc: bool = true
	if enemy.has_method("get_heavy_impact_response"):
		var resp: Dictionary = enemy.call("get_heavy_impact_response") as Dictionary
		preserve_vx = bool(resp.get("preserve_vx", false))
		bounce_vy = float(resp.get("bounce_vy", -1.0))
		grant_oc = bool(resp.get("grant_overcharge", true))
	_last_orange_bounce_type = &""
	if grant_oc:
		gain_overcharge(1)
	if audio_chime != null:
		audio_chime.play_iron_clang()
	hitstop_requested.emit(0.06)
	camera_shake_requested.emit(0.32, 0.20)
	if preserve_vx:
		if bounce_vy > 0.0:
			velocity.y = bounce_vy
	else:
		var push_dir: float = signf(global_position.x - _enemy_hit_center(enemy).x)
		if absf(push_dir) < 0.1:
			push_dir = -facing
		velocity.x = push_dir * 6.5
		if bounce_vy > 0.0:
			velocity.y = bounce_vy
	if grant_oc:
		state_feedback.emit("黑铁重击！震晕敌人 & +1 爆槽能量！", Color(1.0, 0.80, 0.24))


## 轻 LB 硬接重冲（无论窗内窗外）：震飞 4.0m + 飘字 [B+LB] + 扣 40% 普通蓝最低留 1.0（不烧爆槽不打力竭）；空蓝扣 1 HP
func _trigger_light_vs_heavy_guard_break(enemy: Node3D) -> void:
	if _enemy_hit_cooldown > 0.0:
		return
	_enemy_hit_cooldown = 0.55
	_parry_window_timer = 0.0
	_parry_tier = &""
	_heavy_upgrade_grace_timer = 0.0
	var push_x: float = signf(global_position.x - _enemy_hit_center(enemy).x)
	if absf(push_x) < 0.1:
		push_x = -facing if absf(facing) > 0.1 else -1.0
	_guard_break_knock_timer = LIGHT_VS_HEAVY_KNOCK_TIME
	_guard_break_knock_vel = Vector3(push_x * LIGHT_VS_HEAVY_KNOCK_SPEED, 4.5, 0.0)
	floor_snap_length = 0.0
	if normal_energy > 0.001:
		# 最低保留 1.0 普通蓝：绝不误烧爆槽、绝不打入力竭！
		normal_energy = maxf(1.0, normal_energy - max_normal_energy * LIGHT_VS_HEAVY_DRAIN_RATIO)
	else:
		take_damage(1, Vector3(push_x, 0.45, 0.0), &"heavy_guard_break")
	velocity = _guard_break_knock_vel
	if audio_chime != null:
		audio_chime.play_guard_break_clack()
	hitstop_requested.emit(0.06)
	camera_shake_requested.emit(0.26, 0.18)
	_spawn_world_popup("[B+LB]", Color(1.0, 0.78, 0.24), 1.45, 0.95)
	state_feedback.emit("弹不住重冲！快按 [B+LB] 重钟顶回！", Color(1.0, 0.54, 0.24))
	stats_changed.emit()


func _trigger_parry_success(enemy: Node3D = null, emit_hitstop: bool = true, parry_tier: StringName = &"light") -> void:
	# 任一弹反成功：绝对零后摇！立刻清空窗口、冷却、后摇（0.0s），仅给极短 0.08s 防同帧叠伤（三连弹仍须连续弹反 3 次！），回满蓝、解除力竭并 +1 爆槽！
	_consume_parry_success()
	_invuln_timer = maxf(_invuln_timer, 0.08)
	_air_dash_available = true
	gain_overcharge(1)
	_refill_normal_energy(max_normal_energy)
	var custom_parried: bool = false
	if enemy != null:
		if parry_tier == &"heavy" and enemy.has_method("on_heavy_parried"):
			custom_parried = true
			var aim_2d: Vector2 = get_dash_aim_vector()
			var aim_dir := Vector3(aim_2d.x, aim_2d.y, 0.0)
			if aim_dir.length_squared() < 0.04:
				var to_enemy: Vector3 = _enemy_hit_center(enemy) - global_position
				to_enemy.z = 0.0
				if to_enemy.length_squared() < 0.04:
					to_enemy = Vector3(facing if absf(facing) > 0.1 else 1.0, 0.72, 0.0)
				elif absf(to_enemy.y) < 0.35:
					# 水平贴地重冲未推方向时，微抬向上斜角，方便轰向顶棚撞柱与金钟
					var away_x: float = signf(to_enemy.x)
					if absf(away_x) < 0.1:
						away_x = facing if absf(facing) > 0.1 else 1.0
					to_enemy = Vector3(away_x * 0.68, 0.73, 0.0)
				aim_dir = to_enemy
			enemy.call("on_heavy_parried", global_position, aim_dir.normalized())
		elif enemy.has_method("on_parried"):
			custom_parried = true
			if enemy.get_method_argument_count(&"on_parried") >= 2:
				enemy.call("on_parried", global_position, parry_tier)
			else:
				enemy.call("on_parried", global_position)
		elif enemy.has_method("apply_stun"):
			enemy.call("apply_stun", 2.0, enemy.global_position - global_position)
	_flash_parry_ring(true)
	if audio_chime != null:
		if parry_tier == &"heavy":
			audio_chime.play_heavy_clash_boom()
		else:
			audio_chime.play_parry_ding()
	if emit_hitstop:
		hitstop_requested.emit(0.06 if parry_tier == &"heavy" else 0.075)
	camera_shake_requested.emit(0.38 if parry_tier == &"heavy" else 0.28, 0.22 if parry_tier == &"heavy" else 0.18)
	if parry_tier == &"heavy":
		state_feedback.emit("当——！重钟爆弹成功！回满蓝 & +1 爆槽！", Color(1.0, 0.88, 0.28))
	elif custom_parried:
		state_feedback.emit("精准弹反！普通能量回满 & +1 爆槽能量！", Color(1.0, 0.88, 0.28))
	elif enemy != null or emit_hitstop:
		state_feedback.emit("精准弹反！普通能量回满 & 震晕 2.0s & +1 爆槽能量！", Color(1.0, 0.88, 0.28))
	stats_changed.emit()


# ── 鸭子类型敌人辅助方法（兼容 TestEnemy 与独立 Boss 脚本，零强耦合，注意 null 安全！）──
func _enemy_attack_weight(enemy: Node) -> StringName:
	if enemy.has_method("get_attack_weight"):
		var w: StringName = StringName(enemy.call("get_attack_weight"))
		if w == &"heavy":
			return &"heavy"
	elif "attack_weight" in enemy:
		var w2: Variant = enemy.get("attack_weight")
		if w2 != null and StringName(w2) == &"heavy":
			return &"heavy"
	return &"light"


func _enemy_is_defeated(enemy: Node) -> bool:
	return enemy.get("is_defeated") == true


func _enemy_is_flung(enemy: Node) -> bool:
	return enemy.get("is_flung") == true


func _enemy_is_grabbed(enemy: Node) -> bool:
	return enemy.get("is_grabbed") == true


func _enemy_stun_timer(enemy: Node) -> float:
	var val: Variant = enemy.get("stun_timer")
	return float(val) if val != null else 0.0


func _enemy_is_parryable(enemy: Node) -> bool:
	return enemy.get("is_telegraphing") == true or enemy.get("is_parryable") == true


func _enemy_allows_safe_bounce(enemy: Node) -> bool:
	return enemy.has_method("allows_safe_bounce") and bool(enemy.call("allows_safe_bounce"))


func _enemy_hit_center(enemy: Node3D) -> Vector3:
	if enemy.has_method("get_hit_center"):
		return enemy.call("get_hit_center") as Vector3
	return enemy.global_position


func _enemy_hit_half_extents(enemy: Node3D, fallback: Vector2) -> Vector2:
	if enemy.has_method("get_hit_half_extents"):
		return enemy.call("get_hit_half_extents") as Vector2
	return fallback


func _deal_enemy_damage(enemy: Node, amount: int, hit_dir: Vector3, cause_stun: bool, ignore_cooldown: bool, hit_source: StringName) -> bool:
	if not enemy.has_method("take_damage"):
		return false
	if enemy.get_method_argument_count(&"take_damage") >= 5:
		return bool(enemy.call("take_damage", amount, hit_dir, cause_stun, ignore_cooldown, hit_source))
	return bool(enemy.call("take_damage", amount, hit_dir, cause_stun, ignore_cooldown))


## D-60：将弹反到的光弹吞入瓷钟内，开启真正时间静止（time_scale = 0.0）与 360° 缩短箭头瞄准
func _begin_projectile_swallow() -> void:
	has_swallowed_projectile = true
	_swallow_aim_timer = SWALLOW_AIM_DURATION
	_swallow_last_ticks_usec = Time.get_ticks_usec()
	_swallow_require_tuck_release = Input.is_action_pressed(&"bell_tuck")
	_swallow_chime_was_down = Input.is_action_pressed(&"chime")
	_swallow_dash_was_down = Input.is_action_pressed(&"dash_jet")
	_swallow_suppress_chime_frame = false
	_swallow_suppress_dash_frame = false
	var init_dir: Vector3 = _get_swallow_aim_dir()
	_swallow_last_aim_dir = Vector2(init_dir.x, init_dir.y)
	Engine.time_scale = SWALLOW_SLOW_TIME_SCALE
	_update_swallow_arrow_visual()
	state_feedback.emit("铛！吞弹时停！摇杆 360° 瞄准，松 LB / 按 Y·RB 或箭头缩没自动发射！", Color(0.54, 0.98, 0.92))


## 用真实墙上时间推进吞弹时停（支持松 LB / 按 Y·RB 提前发射；箭头缩到 0 立刻解冻发射！）
func _tick_swallow_freeze(raw_dt: float) -> void:
	if not has_swallowed_projectile:
		return
	var aim_2d: Vector2 = get_dash_aim_vector()
	if aim_2d.length_squared() > 0.0225:
		var assisted: Vector3 = _resolve_swallow_aim_dir(aim_2d)
		_swallow_last_aim_dir = Vector2(assisted.x, assisted.y).normalized()
	else:
		# 未推方向键时默认持续锁向附近高价值目标（Boss / 标注机关）
		var auto_dir: Vector3 = _resolve_swallow_aim_dir(Vector2.ZERO)
		_swallow_last_aim_dir = Vector2(auto_dir.x, auto_dir.y).normalized()

	var holding_tuck: bool = Input.is_action_pressed(&"bell_tuck")
	if holding_tuck:
		_swallow_require_tuck_release = true
	var released_tuck_fire: bool = _swallow_require_tuck_release and not holding_tuck

	var holding_chime: bool = Input.is_action_pressed(&"chime")
	var just_chime: bool = holding_chime and not _swallow_chime_was_down
	_swallow_chime_was_down = holding_chime

	var holding_dash: bool = Input.is_action_pressed(&"dash_jet")
	var just_dash: bool = holding_dash and not _swallow_dash_was_down
	_swallow_dash_was_down = holding_dash
	if not holding_dash and _continuous_jet_active:
		_stop_continuous_jet(false, is_holding_iron_ball(), holding_tuck)

	if raw_dt > 0.0:
		_swallow_aim_timer = maxf(0.0, _swallow_aim_timer - raw_dt)

	_update_swallow_arrow_visual()

	if released_tuck_fire or just_chime or just_dash or _swallow_aim_timer <= 0.0:
		if just_chime:
			_swallow_suppress_chime_frame = true
		if just_dash:
			_swallow_suppress_dash_frame = true
			if holding_dash:
				_jet_lock_until_release = true
		_fire_swallowed_projectile(_swallow_last_aim_dir)


## 箭头随剩余时停比例线性缩短（1.0 满长亮金 → 0.0 消失橙红，一眼看懂剩余出手时间！）
func get_swallow_arrow_ratio() -> float:
	if not has_swallowed_projectile:
		return 0.0
	return clampf(_swallow_aim_timer / maxf(0.01, SWALLOW_AIM_DURATION), 0.0, 1.0)


func _update_swallow_arrow_visual() -> void:
	if _swallow_aim_arrow == null:
		return
	var show_arrow: bool = has_swallowed_projectile and current_state != MoveState.RESPAWN
	_swallow_aim_arrow.visible = show_arrow
	if not show_arrow:
		return
	var ratio: float = get_swallow_arrow_ratio()
	var aim_dir: Vector3 = _get_swallow_aim_dir()
	_swallow_aim_arrow.rotation = Vector3(0.0, 0.0, atan2(aim_dir.y, aim_dir.x))
	# 箭头长度沿 X 轴随剩余时间线性缩短直到 0，颜色从亮金渐变至橙红提醒即将射出
	_swallow_aim_arrow.scale = Vector3(ratio, lerpf(0.68, 1.0, ratio), 1.0)
	if _swallow_arrow_mat != null:
		var col: Color = Color(1.0, 0.30, 0.14, 0.98).lerp(Color(1.0, 0.92, 0.34, 0.95), ratio)
		_swallow_arrow_mat.albedo_color = col
		_swallow_arrow_mat.emission = Color(1.0, 0.42, 0.16).lerp(Color(0.46, 0.96, 0.90), ratio)
		_swallow_arrow_mat.emission_energy_multiplier = lerpf(3.8, 2.6, ratio)


func _clear_swallow_state() -> void:
	if has_swallowed_projectile:
		has_swallowed_projectile = false
		_swallow_aim_timer = 0.0
		_swallow_last_ticks_usec = 0
		_swallow_require_tuck_release = false
		_swallow_chime_was_down = false
		_swallow_dash_was_down = false
		Engine.time_scale = 1.0
	if _swallow_aim_arrow != null:
		_swallow_aim_arrow.visible = false
		_swallow_aim_arrow.scale = Vector3.ONE


func _get_swallow_aim_dir() -> Vector3:
	var aim_2d: Vector2 = get_dash_aim_vector()
	if aim_2d.length_squared() > 0.0225:
		return _resolve_swallow_aim_dir(aim_2d)
	if has_swallowed_projectile and _swallow_last_aim_dir.length_squared() > 0.0225:
		return Vector3(_swallow_last_aim_dir.x, _swallow_last_aim_dir.y, 0.0).normalized()
	return _resolve_swallow_aim_dir(Vector2.ZERO)


## 通用吞弹高价值目标默认瞄准 & 软瞄准辅助（cos 18° ≈ 0.951；无方向键自动锁高价值目标，有方向键轻度磁吸！）
func _resolve_swallow_aim_dir(manual_dir: Vector2) -> Vector3:
	var has_manual: bool = manual_dir.length_squared() > 0.0225
	var m_norm: Vector2 = manual_dir.normalized() if has_manual else Vector2.ZERO
	var p_origin := Vector2(global_position.x, global_position.y)
	var best_dir := Vector2.ZERO
	var best_score: float = -1.0
	var max_dist: float = 34.0
	var assist_cos: float = 0.951 # ±18° 轻度磁吸辅助

	var candidates: Array[Dictionary] = []
	for grp in [&"swallow_targets", &"high_value_targets"]:
		for node in get_tree().get_nodes_in_group(grp):
			if node is Node3D and is_instance_valid(node) and not node.is_queued_for_deletion():
				candidates.append({"node": node as Node3D, "priority": 2.0})
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if _enemy_is_defeated(node):
			continue
		var enemy := node as Node3D
		var is_boss: bool = enemy.is_in_group(&"bosses")
		if not is_boss and "max_hp" in enemy:
			var mh: Variant = enemy.get("max_hp")
			if mh != null and int(mh) >= 10:
				is_boss = true
		candidates.append({"node": enemy, "priority": 3.0 if is_boss else 1.5})

	for entry in candidates:
		var target := entry["node"] as Node3D
		var target_c: Vector3 = _enemy_hit_center(target)
		var delta_2d := Vector2(target_c.x - p_origin.x, target_c.y - p_origin.y)
		var dist: float = delta_2d.length()
		if dist < 0.05 or dist > max_dist:
			continue
		var dir: Vector2 = delta_2d / dist
		var priority: float = float(entry["priority"])
		if has_manual:
			var align: float = m_norm.dot(dir)
			if align < assist_cos:
				continue
			var score: float = align * 10.0 + priority - dist * 0.02
			if score > best_score:
				best_score = score
				best_dir = dir
		else:
			var score: float = priority * 10.0 - dist * 0.15
			if score > best_score:
				best_score = score
				best_dir = dir

	if best_dir.length_squared() > 0.01:
		return Vector3(best_dir.x, best_dir.y, 0.0).normalized()
	if has_manual:
		return Vector3(m_norm.x, m_norm.y, 0.0).normalized()
	return Vector3(facing if absf(facing) > 0.05 else 1.0, 0.0, 0.0)


## D-60：朝指定 2D 方向反吐金青高亮光弹（伤敌 2 HP + 震退 + 可击碎脆墙）
func _fire_swallowed_projectile(dir: Vector2) -> EnemyProjectile:
	_clear_swallow_state()
	var aim_2d: Vector2 = dir if dir.length_squared() > 0.0225 else Vector2(facing if absf(facing) > 0.05 else 1.0, 0.0)
	var dir_3d := Vector3(aim_2d.x, aim_2d.y, 0.0).normalized()
	if absf(dir_3d.x) > 0.1:
		facing = 1.0 if dir_3d.x > 0.0 else -1.0

	var proj: EnemyProjectile = null
	var parent_node: Node = get_parent()
	if parent_node != null:
		proj = EnemyProjectile.new()
		proj.name = "PlayerReflectedProjectile"
		proj.owner_enemy = null

		var shape_node := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 0.32
		shape_node.shape = sph
		proj.add_child(shape_node)

		var orb := MeshInstance3D.new()
		orb.name = "OrbMesh"
		var mesh := SphereMesh.new()
		mesh.radius = 0.32
		mesh.height = 0.64
		orb.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.86, 0.98, 0.62)
		mat.emission_enabled = true
		mat.emission = Color(0.42, 0.96, 0.88)
		mat.emission_energy_multiplier = 3.4
		orb.set_surface_override_material(0, mat)
		proj.add_child(orb)

		parent_node.add_child(proj)
		proj.global_position = Vector3(global_position.x, global_position.y, 0.0) + dir_3d * 0.85
		proj.hit_source = &"swallow_shot"
		proj.setup_player_reflected(dir_3d, SWALLOW_SPIT_SPEED)

	_flash_parry_ring(true)
	if audio_chime != null:
		audio_chime.play_parry_ding()
	camera_shake_requested.emit(0.22, 0.14)
	state_feedback.emit("铛！吞弹反吐！", Color(1.0, 0.90, 0.30))
	return proj


## 光弹撞击回调（返回 "parried" / "blocked" / "hit"）
func receive_projectile(proj: EnemyProjectile) -> String:
	if current_state == MoveState.RESPAWN:
		return "blocked"
	# D-87：地波等不可弹反抛射物（can_parry = false）绕过全部弹反/缩钟格挡，只能跳躲（仅狂欢态或无敌帧免伤）
	var can_parry_proj: bool = true
	if "can_parry" in proj:
		can_parry_proj = bool(proj.can_parry)
	if not can_parry_proj:
		if _pinball_rally_active or _invuln_timer > 0.0:
			return "blocked"
		var wave_knock_x: float = signf(proj.velocity.x) if absf(proj.velocity.x) > 0.1 else -1.0
		take_damage(1, Vector3(wave_knock_x, 0.45, 0.0), &"unparryable_wave")
		state_feedback.emit("地波无法弹反！请跳躲！", Color(1.0, 0.42, 0.28))
		return "hit"
	# Priority 1: 精准弹反窗（D-87：炮弹仅轻弹反 LB 可捕获进 D-60 时停；重钟 B+LB 仅震碎弹开，无吞弹/无爆槽/无时停）
	# 非吞弹型可弹反抛射物（can_parry == true, can_swallow == false）仍走满蓝 + 1 爆槽消弹
	if _parry_window_timer > 0.0:
		var allow_swallow: bool = true
		if "can_swallow" in proj:
			allow_swallow = bool(proj.can_swallow)
		var tier: StringName = get_active_parry_tier()
		if allow_swallow:
			if tier == &"heavy":
				if audio_chime != null:
					audio_chime.play_iron_clang()
				camera_shake_requested.emit(0.16, 0.12)
				state_feedback.emit("重钟(B+LB)无法捕获炮弹！请单按 LB 轻弹反！", Color(1.0, 0.68, 0.28))
				return "blocked"
			_trigger_parry_success(null, false, tier)
			_begin_projectile_swallow()
		else:
			_trigger_parry_success(null, true, tier)
			state_feedback.emit("叮！弹反震波！普通能量回满 & +1 爆槽！", Color(1.0, 0.88, 0.28))
		return "parried"
	# 狂欢态或刚弹反成功的短保护无敌帧：全程 0 碰撞伤、不误扣能量（防同波紧贴的多发弹幕偷血！）
	if _pinball_rally_active or _invuln_timer > 0.0:
		return "blocked"
	# Priority 2: 仅轻态缩钟防御（BELL_TUCK，弹反窗过期后）硬扛耗 45% 能量保命，空能量则扣 1 HP（D-54 / D-57 / D-60）
	# Priority 3: 纯黑铁球（IRON_BALL 无 LB 弹反窗）不再挡弹，直接落入下方扣 1 HP 受伤返回 "hit"！
	if current_state == MoveState.BELL_TUCK:
		if not energy_exhausted and _has_any_energy():
			_spend_energy(max_normal_energy * iron_block_drain_ratio)
			if audio_chime != null:
				audio_chime.play_iron_clang()
			camera_shake_requested.emit(0.16, 0.12)
			state_feedback.emit("缩钟硬扛！大幅消耗能量（未卡准弹反窗）", Color(0.95, 0.72, 0.42))
			if energy_exhausted:
				_exit_bell_tuck()
			return "blocked"
	elif current_state == MoveState.IRON_JET or current_state == MoveState.DASH:
		if audio_chime != null:
			audio_chime.play_iron_clang()
		state_feedback.emit("硬扛光弹！（想拿爆槽请按 LB 精准弹反）", Color(0.84, 0.88, 0.94))
		return "blocked"
	var knock_x: float = signf(proj.velocity.x) if absf(proj.velocity.x) > 0.1 else -1.0
	take_damage(1, Vector3(knock_x, 0.45, 0.0))
	return "hit"


func take_damage(amount: int, knock_dir: Vector3, _hit_source: StringName = &"") -> void:
	if _invuln_timer > 0.0 or current_state == MoveState.RESPAWN:
		return
	hp = maxi(0, hp - amount)
	_invuln_timer = 0.95
	if audio_chime != null:
		audio_chime.play_hit()
	camera_shake_requested.emit(0.25, 0.18)
	hitstop_requested.emit(0.04)
	if hp <= 0:
		_start_respawn("血量归零！0.35s 无损闪回存档钟（保留收集星）")
	else:
		velocity = knock_dir.normalized() * 8.5
		state_feedback.emit("受到伤害！剩余 %d / %d HP" % [hp, MAX_HP], Color(1.0, 0.42, 0.36))
	stats_changed.emit()


func hit_spike() -> void:
	if current_state == MoveState.RESPAWN:
		return
	if audio_chime != null:
		audio_chime.play_hit()
	_start_respawn("掉进尖刺！0.35s 无损秒复活（保留收集星）")


func _start_respawn(msg: String) -> void:
	stop_chime(false)
	_clear_swallow_state()
	_exit_magnet()
	_exit_swing()
	_meteor_active = false
	_meteor_hop_timer = 0.0
	_meteor_hit_solid = false
	current_state = MoveState.RESPAWN
	_respawn_timer = 0.35
	velocity = Vector3.ZERO
	_jet_timer = 0.0
	_dash_timer = 0.0
	_dash_cooldown = 0.0
	_continuous_jet_active = false
	_continuous_jet_is_iron = false
	_jet_lock_until_release = false
	_bounce_dir_lock_timer = 0.0
	_last_orange_bounce_type = &""
	_iron_impact_cd = 0.0
	_parry_window_timer = 0.0
	_parry_tier = &""
	_parry_cooldown_timer = 0.0
	_parry_whiff_recovery_timer = 0.0
	_parry_hit_success = false
	_parry_elapsed = 0.0
	_heavy_upgrade_grace_timer = 0.0
	_guard_break_knock_timer = 0.0
	_resonance_stun_timer = 0.0
	_resonance_stun_reason = ""
	_enemy_hit_cooldown = 0.0
	_pinball_rally_active = false
	_pinball_rally_timer = 0.0
	is_regenerating = false
	respawn_flash_requested.emit()
	state_feedback.emit(msg, Color(1.0, 0.88, 0.62))


func _finish_respawn() -> void:
	global_position = respawn_position
	global_position.z = 0.0
	velocity = Vector3.ZERO
	hp = MAX_HP
	normal_energy = max_normal_energy
	energy_exhausted = false
	is_regenerating = false
	current_state = MoveState.NORMAL
	_invuln_timer = 0.7
	_air_dash_available = true
	_apply_collider_mode(false)
	stats_changed.emit()


## 存档钟激活：更新复活点 + 回满血与普通蓝
func on_saved_at(new_pos: Vector3) -> void:
	respawn_position = new_pos
	hp = MAX_HP
	normal_energy = max_normal_energy
	energy_exhausted = false
	is_regenerating = false
	if audio_chime != null:
		audio_chime.play_save_bell()
	stats_changed.emit()


func set_in_power_zone(active: bool) -> void:
	in_power_zone = active
	if active:
		normal_energy = max_normal_energy
		energy_exhausted = false
		is_regenerating = false
		state_feedback.emit("进入通电区：普通能量锁死 100%（不攒爆槽）", Color(1.0, 0.84, 0.32))
	stats_changed.emit()


func collect_energy_orb(amount: float) -> void:
	var was_exhausted: bool = energy_exhausted
	_refill_normal_energy(amount)
	_air_dash_available = true
	if audio_chime != null:
		audio_chime.play_orb_pickup()
	if not (was_exhausted and not energy_exhausted):
		state_feedback.emit("吃下回蓝球！+%.0f 普通能量" % amount, Color(0.42, 0.94, 0.88))


func gain_overcharge(slots: int) -> void:
	var cap: float = float(overcharge_max) * 100.0
	overcharge_energy = minf(cap, overcharge_energy + float(slots) * 100.0)
	stats_changed.emit()


func cycle_overcharge_max() -> void:
	overcharge_max = 1 if overcharge_max >= 5 else overcharge_max + 1
	overcharge_energy = minf(overcharge_energy, float(overcharge_max) * 100.0)
	state_feedback.emit("测试：爆槽上限已切换为 %d 格" % overcharge_max, Color(1.0, 0.84, 0.28))
	stats_changed.emit()


## 切换 D-33 测试模式：前期短距冲刺 <-> 后期全向持续喷气
func toggle_jet_mode() -> void:
	jet_mode_unlocked = not jet_mode_unlocked
	if not jet_mode_unlocked and _continuous_jet_active:
		_stop_continuous_jet(false, is_holding_iron_ball(), Input.is_action_pressed(&"bell_tuck"))
	_jet_lock_until_release = false
	if jet_mode_unlocked:
		state_feedback.emit("模式切换：后期全向持续喷气（按住 RB 任意方向一直冲！）", Color(0.46, 0.94, 0.96))
	else:
		state_feedback.emit("模式切换：前期短距冲刺（点按 RB 短冲）", Color(0.82, 0.88, 0.94))
	stats_changed.emit()


func reset_for_playground(start_pos: Vector3) -> void:
	respawn_position = start_pos
	global_position = start_pos
	global_position.z = 0.0
	velocity = Vector3.ZERO
	hp = MAX_HP
	normal_energy = max_normal_energy
	energy_exhausted = false
	is_regenerating = false
	_energy_regen_delay = 0.0
	_coyote_timer = 0.0
	_jump_buffer_timer = 0.0
	_jelly_pulse_timer = 0.0
	_jelly_rhythm_timer = 9.0
	_was_gliding = false
	_zero_g_aim_dir = ZERO_G_UP
	_dash_was_pressed = false
	_iron_ball_was_pressed = false
	_tuck_was_pressed = false
	_jump_was_pressed = false
	_chime_was_pressed = false
	current_state = MoveState.NORMAL
	_jet_timer = 0.0
	_dash_timer = 0.0
	_dash_cooldown = 0.0
	_continuous_jet_active = false
	_continuous_jet_is_iron = false
	_jet_lock_until_release = false
	_bounce_dir_lock_timer = 0.0
	_last_orange_bounce_type = &""
	_iron_impact_cd = 0.0
	_jet_dir = Vector3(facing, 0.0, 0.0)
	_parry_window_timer = 0.0
	_parry_tier = &""
	_parry_cooldown_timer = 0.0
	_parry_whiff_recovery_timer = 0.0
	_parry_hit_success = false
	_parry_elapsed = 0.0
	_heavy_upgrade_grace_timer = 0.0
	_guard_break_knock_timer = 0.0
	_resonance_stun_timer = 0.0
	_resonance_stun_reason = ""
	_enemy_hit_cooldown = 0.0
	_pinball_rally_active = false
	_pinball_rally_timer = 0.0
	_rally_trail_timer = 0.0
	_invuln_timer = 0.0
	_air_dash_available = true
	_tether_was_pressed = false
	_tether_lock_until_release = false
	_attack_was_pressed = false
	_attack_cooldown = 0.0
	_ultimate_was_pressed = false
	_meteor_active = false
	_meteor_hop_timer = 0.0
	_meteor_hit_solid = false
	_magnet_jump_warn_cd = 0.0
	_exit_magnet()
	_exit_swing()
	if _scarf_tether != null:
		_scarf_tether.visible = false
	if _normal_rig != null:
		_normal_rig.rotation.z = 0.0
	if _jelly_ring_tween != null and _jelly_ring_tween.is_valid():
		_jelly_ring_tween.kill()
	if _jelly_ring != null:
		_jelly_ring.visible = false
		_jelly_ring.position = Vector3.ZERO
		_jelly_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	stop_chime(false)
	_clear_swallow_state()
	_apply_collider_mode(false)
	stats_changed.emit()


func _enter_exhausted_state() -> void:
	energy_exhausted = true
	_parry_window_timer = 0.0
	_dash_timer = 0.0
	_jet_timer = 0.0
	_continuous_jet_active = false
	_continuous_jet_is_iron = false
	_bounce_dir_lock_timer = 0.0
	_exit_magnet()
	_exit_swing()
	state_feedback.emit("能量耗尽！自动回满至 100% 后恢复技能", Color(0.95, 0.42, 0.36))


func _has_any_energy() -> bool:
	return in_power_zone or (not energy_exhausted and (normal_energy > 0.001 or overcharge_energy > 0.001))


## 优先花普通能量条；普通能量归零瞬间立刻消耗 1 格爆槽补满普通能量（D-54 备用电池制）
func _spend_energy(cost: float) -> bool:
	if in_power_zone:
		normal_energy = max_normal_energy
		energy_exhausted = false
		return true
	if energy_exhausted:
		return false
	if cost <= 0.0:
		return true
	if normal_energy <= 0.001 and overcharge_energy <= 0.001:
		normal_energy = 0.0
		overcharge_energy = 0.0
		_enter_exhausted_state()
		return false

	_energy_regen_delay = 0.25
	var remaining_cost: float = cost
	var guard: int = 0
	var overcharge_activated: bool = false

	while remaining_cost > 0.0001 and guard < 6:
		guard += 1
		if normal_energy > 0.001:
			var spent: float = minf(normal_energy, remaining_cost)
			normal_energy -= spent
			remaining_cost -= spent
		if normal_energy <= 0.001:
			normal_energy = 0.0
			if overcharge_energy > 0.001:
				if overcharge_energy >= 100.0:
					overcharge_energy -= 100.0
					normal_energy = max_normal_energy
				else:
					normal_energy = (overcharge_energy / 100.0) * max_normal_energy
					overcharge_energy = 0.0
				overcharge_activated = true
			else:
				break

	if overcharge_activated:
		state_feedback.emit("爆槽激活！普通能量瞬间补满", Color(1.0, 0.84, 0.28))
		if audio_chime != null:
			audio_chime.play_orb_pickup()

	if normal_energy <= 0.001 and overcharge_energy <= 0.001:
		normal_energy = 0.0
		overcharge_energy = 0.0
		_enter_exhausted_state()
	return true


func _refill_normal_energy(amount: float) -> void:
	normal_energy = minf(max_normal_energy, normal_energy + amount)
	if energy_exhausted and normal_energy >= max_normal_energy - 0.01:
		normal_energy = max_normal_energy
		energy_exhausted = false
		is_regenerating = false
		state_feedback.emit("能量已回满！技能恢复", Color(0.42, 0.94, 0.88))


func _apply_collider_mode(use_iron_ball: bool) -> void:
	if _normal_col != null:
		_normal_col.disabled = use_iron_ball
	if _iron_col != null:
		_iron_col.disabled = not use_iron_ball


## 施加共振定身（例如骨牌连锁撞击产生的全桥共振波）：短暂禁止移动与主动操作，保留重力平稳落地
func apply_resonance_stun(duration: float, reason_text: String = "共振定身") -> void:
	if duration <= 0.0:
		return
	_resonance_stun_timer = maxf(_resonance_stun_timer, duration)
	_resonance_stun_reason = reason_text
	_continuous_jet_active = false
	_jet_timer = 0.0
	_dash_timer = 0.0
	_pinball_rally_active = false
	_exit_magnet()
	_exit_swing()
	_apply_collider_mode(false)
	current_state = MoveState.NORMAL
	velocity.x = 0.0
	state_feedback.emit("%s（%.1fs 无法移动）" % [reason_text, _resonance_stun_timer], Color(1.0, 0.72, 0.24))
	stats_changed.emit()


## 查询当前是否处于共振定身状态
func is_resonance_stunned() -> bool:
	return _resonance_stun_timer > 0.0


func get_state_label_text() -> String:
	if _resonance_stun_timer > 0.0:
		var rlabel: String = _resonance_stun_reason if _resonance_stun_reason != "" else "共振定身"
		return "%s（%.1fs 无法移动）" % [rlabel, _resonance_stun_timer]
	var base_text: String = ""
	match current_state:
		MoveState.GLIDE:
			base_text = "0g 张伞刹车（松开 A 滑行）" if _is_zero_g() else "开伞漂浮（持续耗能）"
		MoveState.JELLY:
			base_text = "水母上冲！"
		MoveState.BELL_TUCK:
			if _parry_window_timer > 0.0:
				base_text = "缩钟弹反窗！（金环防身）"
			else:
				base_text = "缩钟防御（轻态 · 硬扛耗蓝 45%）"
		MoveState.IRON_BALL:
			if _parry_window_timer > 0.0:
				base_text = "黑铁球 · 弹反窗！（金钟护体）"
			else:
				base_text = "黑铁球（纯变重不挡命 · 三态撞墙）"
		MoveState.DASH:
			if _parry_window_timer > 0.0:
				base_text = "缩钟弹反冲刺！（LB+RB）"
			elif jet_mode_unlocked and _continuous_jet_active:
				base_text = "全向持续喷气！（按住 RB 任意方向）"
			else:
				base_text = "短距冲刺！"
		MoveState.IRON_JET:
			if jet_mode_unlocked and _continuous_jet_active:
				base_text = "铁球全向持续喷气！（B+RB）"
			else:
				base_text = "铁球喷气冲撞！（B+RB）"
		MoveState.MAGNET:
			if _magnet_is_moving:
				base_text = "磁力吸附 · 移动（耗蓝 · 禁跳）"
			else:
				base_text = "磁力吸附 · 静止（0 耗蓝 · 禁跳）"
		MoveState.SWING:
			base_text = "红围巾拉扯飞近！（耗蓝 · A/Space 弹射 · 松手脱钩）"
		MoveState.RESPAWN:
			base_text = "无损闪回中..."
		_:
			if is_chiming:
				base_text = "敲钟发声中...（按 LB 掐停）"
			elif not is_on_floor():
				base_text = "空中（再按 A/Space 水母上冲）"
			elif absf(velocity.x) > 0.5:
				base_text = "常态 · 奔跑"
			else:
				base_text = "常态 · 待机"
	if has_swallowed_projectile:
		base_text += " · 吞弹瞄准中（松 LB / 按 Y·RB 反吐）"
	if is_parry_whiff_locked():
		base_text += " · 弹反空挥后摇"
	if energy_exhausted:
		base_text += " (力竭·自动回满)"
	if is_regenerating:
		base_text += " · 自动回能中" if energy_exhausted else " · 静止回能中"
	return base_text


func _update_visuals(delta: float) -> void:
	# D-55 / D-57 / D-59：仅 IRON_BALL / IRON_JET 显示黑铁球；纯 LB 缩钟(BELL_TUCK)绝不变球，改为普通身躯缩藏进瓷铃铛！
	var show_iron_rig: bool = current_state == MoveState.IRON_BALL or current_state == MoveState.IRON_JET
	var is_tuck_only: bool = current_state == MoveState.BELL_TUCK
	var in_parry_tuck: bool = _parry_window_timer > 0.0 and (show_iron_rig or is_tuck_only)
	var dash_parry_glow: bool = (current_state == MoveState.DASH) and _parry_window_timer > 0.0
	if _normal_rig != null:
		_normal_rig.visible = not show_iron_rig
	if _iron_ball_root != null:
		_iron_ball_root.visible = show_iron_rig

	# 受伤无敌轻微闪烁
	if _visual_root != null:
		if _invuln_timer > 0.0 and current_state != MoveState.DASH and current_state != MoveState.IRON_JET:
			_visual_root.visible = fmod(_invuln_timer * 18.0, 1.0) > 0.35
		else:
			_visual_root.visible = true

	if _magnet_ankle_arc_l != null:
		_magnet_ankle_arc_l.visible = current_state == MoveState.MAGNET
	if _magnet_ankle_arc_r != null:
		_magnet_ankle_arc_r.visible = current_state == MoveState.MAGNET

	# 身体金缮细腰环直接显示能量高低（常态与顶钟共用同一材质；整个弹反窗内都保持亮金，轻点 LB 也清晰可见！）
	if _waist_ring_mat != null:
		var ratio: float = clampf(normal_energy / maxf(1.0, max_normal_energy), 0.0, 1.0)
		if in_parry_tuck or dash_parry_glow or _parry_window_timer > 0.0:
			_waist_ring_mat.emission = Color(1.0, 0.96, 0.72) if get_active_parry_tier() != &"heavy" else Color(1.0, 0.84, 0.22)
			_waist_ring_mat.emission_energy_multiplier = 3.4
		elif is_parry_whiff_locked():
			# 弹反空挥后摇：金缮环短暂暗灰，提示小破绽
			_waist_ring_mat.emission = Color(0.46, 0.44, 0.42)
			_waist_ring_mat.emission_energy_multiplier = 0.25
		elif energy_exhausted:
			var pulse: float = 0.55 + 0.35 * sin(_anim_time * 6.0)
			_waist_ring_mat.emission = Color(0.88, 0.30, 0.22)
			_waist_ring_mat.emission_energy_multiplier = pulse
		elif current_state == MoveState.MAGNET:
			var mag_glow: float = 1.4 + 0.35 * sin(_anim_time * 6.0)
			_waist_ring_mat.emission = Color(0.24, 0.90, 0.88)
			_waist_ring_mat.emission_energy_multiplier = mag_glow
		elif is_regenerating:
			var glow: float = 1.25 + 0.35 * sin(_anim_time * 4.5)
			_waist_ring_mat.emission = Color(0.36, 0.90, 0.92)
			_waist_ring_mat.emission_energy_multiplier = glow
		elif overcharge_energy > 1.0:
			_waist_ring_mat.emission = Color(1.0, 0.86, 0.24)
			_waist_ring_mat.emission_energy_multiplier = 2.6
		elif in_power_zone:
			_waist_ring_mat.emission = Color(1.0, 0.80, 0.30)
			_waist_ring_mat.emission_energy_multiplier = 2.0
		else:
			_waist_ring_mat.emission = Color(0.32, 0.82, 0.86)
			_waist_ring_mat.emission_energy_multiplier = 0.2 + ratio * 1.3

	if show_iron_rig:
		var in_heavy_shield: bool = in_parry_tuck and get_active_parry_tier() == &"heavy"
		if _heavy_bell_shield != null:
			_heavy_bell_shield.visible = in_heavy_shield
		if _normal_rig != null:
			_normal_rig.rotation.z = lerp_angle(_normal_rig.rotation.z, 0.0, minf(1.0, delta * 14.0))
		if _iron_wobble_pivot != null:
			# B+LB 重窗：黑铁球半露（scale 0.78、偏下 -0.05），头顶宽大发光熔金厚钟罩；纯 B：黑铁球原大 + 常态小瓷钟！
			var target_ball_scale: Vector3 = Vector3(0.78, 0.78, 0.78) if in_heavy_shield else (Vector3(0.14, 0.14, 0.14) if in_parry_tuck else Vector3.ONE)
			var target_ball_y: float = -0.05 if in_heavy_shield else (0.22 if in_parry_tuck else 0.0)
			_iron_wobble_pivot.scale = _iron_wobble_pivot.scale.lerp(target_ball_scale, minf(1.0, delta * 26.0))
			_iron_wobble_pivot.position.y = lerpf(_iron_wobble_pivot.position.y, target_ball_y, minf(1.0, delta * 26.0))
			_iron_wobble_pivot.visible = in_heavy_shield or (not in_parry_tuck) or _iron_wobble_pivot.scale.x > 0.26
			# 滚动时顺速度旋转；平地推左右时滑稽微晃！
			if _wobble_time > 0.0:
				_iron_wobble_pivot.rotation.z = sin(_wobble_time) * 0.24
			else:
				_iron_wobble_pivot.rotation.z -= (velocity.x * 1.65) * delta
		if _iron_bell_cap != null:
			# B+LB 重窗：钟沿位置压在 0.16（露出下方半颗黑铁球），同时亮出宽一圈熔金厚钟罩；空挥后摇则歪斜微晃
			var whiff_iron: bool = is_parry_whiff_locked()
			var target_cap_y: float = 0.16 if in_heavy_shield else (-0.04 if in_parry_tuck else (0.30 if whiff_iron else 0.36))
			var target_cap_scale: Vector3 = Vector3(1.24, 1.18, 1.24) if in_parry_tuck else (Vector3(1.06, 0.88, 1.06) if whiff_iron else Vector3.ONE)
			_iron_bell_cap.position.y = lerpf(_iron_bell_cap.position.y, target_cap_y, minf(1.0, delta * 24.0))
			_iron_bell_cap.scale = _iron_bell_cap.scale.lerp(target_cap_scale, minf(1.0, delta * 24.0))
			var target_cap_tilt: float = 0.0 if in_parry_tuck else ((-facing * 0.24 + sin(_anim_time * 32.0) * 0.12) if whiff_iron else (sin(_wobble_time) * 0.14 if _wobble_time > 0.0 else clampf(-velocity.x * 0.012, -0.14, 0.14)))
			_iron_bell_cap.rotation.z = lerp_angle(_iron_bell_cap.rotation.z, target_cap_tilt, minf(1.0, delta * 16.0))
	else:
		if _heavy_bell_shield != null:
			_heavy_bell_shield.visible = false
		# 磁吸对齐贴面法线；0.0g 常态/水母态让瓷铃铛平滑朝向摇杆（UP=0, RIGHT=-PI/2, LEFT=+PI/2, DOWN=PI）；有重力立正
		if _normal_rig != null:
			var target_rig_rot: float = 0.0
			if current_state == MoveState.MAGNET:
				target_rig_rot = atan2(-_magnet_normal.x, _magnet_normal.y)
			elif _is_zero_g() and (current_state == MoveState.NORMAL or current_state == MoveState.JELLY or current_state == MoveState.GLIDE):
				target_rig_rot = atan2(-_zero_g_aim_dir.x, _zero_g_aim_dir.y)
			_normal_rig.rotation.z = lerp_angle(_normal_rig.rotation.z, target_rig_rot, minf(1.0, delta * 18.0))

		# 瓷钟罩变形：开伞向下外展成伞灯、缩钟压低护身(不变成黑球！)、空挥后摇微歪收拢晃一下、常态饱满
		if _bell_head != null:
			var target_scale := Vector3.ONE
			var target_y: float = 0.26
			var target_rot_z: float = 0.0
			if current_state == MoveState.GLIDE:
				target_scale = Vector3(1.52, 0.70, 1.52)
				target_y = 0.14
			elif current_state == MoveState.JELLY:
				target_scale = Vector3(1.36, 0.84, 1.36)
				target_y = 0.30
			elif is_parry_whiff_locked():
				target_scale = Vector3(1.08, 0.86, 1.08)
				target_y = 0.18
				target_rot_z = -facing * 0.24 + sin(_anim_time * 32.0) * 0.12
			elif is_tuck_only:
				if in_parry_tuck:
					target_scale = Vector3(1.26, 1.12, 1.26)
					target_y = -0.02
				else:
					target_scale = Vector3(1.14, 0.90, 1.14)
					target_y = 0.08
			elif dash_parry_glow:
				target_scale = Vector3(1.22, 0.84, 1.22)
				target_y = 0.08
			_bell_head.scale = _bell_head.scale.lerp(target_scale, minf(1.0, delta * 18.0))
			_bell_head.position.y = lerpf(_bell_head.position.y, target_y, minf(1.0, delta * 18.0))
			_bell_head.rotation.z = lerp_angle(_bell_head.rotation.z, target_rot_z, minf(1.0, delta * 20.0))

		# 纯缩钟(BELL_TUCK)弹反窗内把身体与双腿缩藏进瓷铃铛里；窗过后微微露出身子（绝不变黑铁球！）
		var hide_limbs_in_tuck: bool = is_tuck_only and in_parry_tuck
		if _body_mesh != null:
			_body_mesh.visible = not hide_limbs_in_tuck
		if _left_leg != null:
			_left_leg.visible = not hide_limbs_in_tuck
		if _right_leg != null:
			_right_leg.visible = not hide_limbs_in_tuck
		if _scarf_root != null:
			_scarf_root.visible = not hide_limbs_in_tuck

		# 摆锤单眸随重力与横向加速摆动
		if _pendulum_pivot != null:
			var swing_target: float = clampf(-velocity.x * 0.042 + sin(_anim_time * 2.6) * 0.04, -0.68, 0.68)
			_pendulum_pivot.rotation.z = lerpf(_pendulum_pivot.rotation.z, swing_target, minf(1.0, delta * 10.0))
		if _eye_mat != null:
			# 收翅节奏奖励窗口闪一抹柔和浅白微光
			if _jelly_rhythm_timer >= 0.12 and _jelly_rhythm_timer <= 0.35 and not is_on_floor():
				_eye_mat.emission = Color(0.92, 0.98, 1.0)
				_eye_mat.emission_energy_multiplier = 2.4
			else:
				_eye_mat.emission = Color(0.98, 0.74, 0.24)
				_eye_mat.emission_energy_multiplier = 1.2

		# 水滴身子与细腿摆动
		if _body_mesh != null:
			_body_mesh.position.y = lerpf(_body_mesh.position.y, -0.18 if current_state == MoveState.BELL_TUCK else -0.24, minf(1.0, delta * 14.0))
		if _left_leg != null and _right_leg != null:
			var speed_ratio: float = clampf(absf(velocity.x) / run_speed, 0.0, 1.0)
			if current_state == MoveState.BELL_TUCK:
				_left_leg.rotation.z = lerpf(_left_leg.rotation.z, 0.25, minf(1.0, delta * 14.0))
				_right_leg.rotation.z = lerpf(_right_leg.rotation.z, -0.25, minf(1.0, delta * 14.0))
				_left_leg.position.y = lerpf(_left_leg.position.y, -0.34, minf(1.0, delta * 14.0))
				_right_leg.position.y = lerpf(_right_leg.position.y, -0.34, minf(1.0, delta * 14.0))
			elif current_state == MoveState.MAGNET:
				if _magnet_is_moving:
					var mag_swing: float = sin(_anim_time * 16.0) * 0.52
					_left_leg.rotation.z = mag_swing
					_right_leg.rotation.z = -mag_swing
				else:
					_left_leg.rotation.z = lerpf(_left_leg.rotation.z, 0.0, minf(1.0, delta * 14.0))
					_right_leg.rotation.z = lerpf(_right_leg.rotation.z, 0.0, minf(1.0, delta * 14.0))
				_left_leg.position.y = lerpf(_left_leg.position.y, -0.45, minf(1.0, delta * 14.0))
				_right_leg.position.y = lerpf(_right_leg.position.y, -0.45, minf(1.0, delta * 14.0))
			elif is_on_floor() and speed_ratio > 0.08:
				var leg_swing: float = sin(_anim_time * 16.0) * 0.55 * speed_ratio
				_left_leg.rotation.z = leg_swing
				_right_leg.rotation.z = -leg_swing
				_left_leg.position.y = -0.45
				_right_leg.position.y = -0.45
			else:
				_left_leg.rotation.z = lerpf(_left_leg.rotation.z, -0.18 if velocity.y > 0.0 else 0.14, minf(1.0, delta * 10.0))
				_right_leg.rotation.z = lerpf(_right_leg.rotation.z, 0.18 if velocity.y > 0.0 else -0.14, minf(1.0, delta * 10.0))
				_left_leg.position.y = lerpf(_left_leg.position.y, -0.45, minf(1.0, delta * 12.0))
				_right_leg.position.y = lerpf(_right_leg.position.y, -0.45, minf(1.0, delta * 12.0))

		# 朱砂红围巾：平时随面朝向轻飘，开伞/水母展开成宽翼！
		if _scarf_root != null and _scarf_wing_l != null and _scarf_wing_r != null:
			var spread: float = 1.0 if (current_state == MoveState.GLIDE or current_state == MoveState.JELLY) else 0.0
			_scarf_wing_l.scale = _scarf_wing_l.scale.lerp(Vector3(1.15 if spread > 0.5 else 0.35, 1.0, 1.0), minf(1.0, delta * 14.0))
			_scarf_wing_r.scale = _scarf_wing_r.scale.lerp(Vector3(1.15 if spread > 0.5 else 0.35, 1.0, 1.0), minf(1.0, delta * 14.0))
			_scarf_wing_l.position.x = lerpf(_scarf_wing_l.position.x, -0.82 if spread > 0.5 else -facing * 0.42, minf(1.0, delta * 14.0))
			_scarf_wing_r.position.x = lerpf(_scarf_wing_r.position.x, 0.82 if spread > 0.5 else -facing * 0.62, minf(1.0, delta * 14.0))
			var flutter: float = sin(_anim_time * 10.0) * 0.12
			_scarf_wing_l.rotation.z = lerpf(_scarf_wing_l.rotation.z, 0.22 + flutter if spread > 0.5 else -facing * 0.15 + flutter, minf(1.0, delta * 12.0))
			_scarf_wing_r.rotation.z = lerpf(_scarf_wing_r.rotation.z, -0.22 - flutter if spread > 0.5 else -facing * 0.24 - flutter, minf(1.0, delta * 12.0))

	# 喷气尾焰（铁球喷气或后期持续喷气均显示，并沿 360° 反方向喷出）
	if _jet_cone != null:
		var show_jet_cone: bool = current_state == MoveState.IRON_JET or (_continuous_jet_active and current_state == MoveState.DASH)
		_jet_cone.visible = show_jet_cone
		if show_jet_cone:
			var cone_dir: Vector3 = _jet_dir if _jet_dir.length_squared() > 0.01 else Vector3(facing, 0.0, 0.0)
			if not _continuous_jet_active and _jet_timer <= 0.0:
				cone_dir = Vector3(facing, 0.0, 0.0)
			cone_dir = cone_dir.normalized()
			_jet_cone.position = -cone_dir * 0.78
			_jet_cone.rotation.z = atan2(-cone_dir.x, cone_dir.y)

	# 敲钟扩散金色声波环（按下 LB 立刻收拢隐藏）
	if _chime_ring != null and _chime_ring_2 != null:
		_chime_ring.visible = is_chiming
		_chime_ring_2.visible = is_chiming
		if is_chiming:
			var p1: float = fmod(_chime_ring_progress * 0.95, 1.0)
			var p2: float = fmod(_chime_ring_progress * 0.95 + 0.5, 1.0)
			_chime_ring.scale = Vector3.ONE * lerpf(0.6, 5.2, p1)
			_chime_ring_2.scale = Vector3.ONE * lerpf(0.6, 5.2, p2)
			var m1 := _chime_ring.get_surface_override_material(0) as StandardMaterial3D
			var m2 := _chime_ring_2.get_surface_override_material(0) as StandardMaterial3D
			if m1 != null:
				m1.albedo_color.a = (1.0 - p1) * 0.75
			if m2 != null:
				m2.albedo_color.a = (1.0 - p2) * 0.75

	_update_scarf_tether()

	_update_swallow_arrow_visual()


func _flash_parry_ring(success: bool = false, tier: StringName = &"light") -> void:
	if _parry_ring == null:
		return
	if _parry_ring_tween != null and _parry_ring_tween.is_valid():
		_parry_ring_tween.kill()
	_parry_ring.visible = true
	var mat := _parry_ring.get_surface_override_material(0) as StandardMaterial3D
	var target_s: float = 2.25
	var dur: float = LIGHT_PARRY_WINDOW
	if success:
		_parry_ring.scale = Vector3.ONE * 0.9
		if mat != null:
			mat.albedo_color = Color(1.0, 0.92, 0.35, 0.96)
		target_s = 3.4
		dur = 0.34
	elif tier == &"heavy":
		_parry_ring.scale = Vector3.ONE * 0.8
		if mat != null:
			mat.albedo_color = Color(1.0, 0.78, 0.22, 0.94)
		target_s = 2.55
		dur = HEAVY_PARRY_WINDOW
	elif tier == &"cooldown":
		_parry_ring.scale = Vector3.ONE * 0.7
		if mat != null:
			mat.albedo_color = Color(0.72, 0.78, 0.88, 0.45)
		target_s = 1.25
		dur = 0.12
	else:
		# 轻弹反窗：醒目瓷白金光环，拉远全景镜头也一眼看清
		_parry_ring.scale = Vector3.ONE * 0.78
		if mat != null:
			mat.albedo_color = Color(1.0, 0.96, 0.76, 0.94)
		target_s = 2.25
		dur = LIGHT_PARRY_WINDOW
	_parry_ring_tween = create_tween()
	_parry_ring_tween.set_parallel(true)
	_parry_ring_tween.tween_property(_parry_ring, "scale", Vector3(target_s, target_s, 1.0), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if mat != null:
		_parry_ring_tween.tween_property(mat, "albedo_color:a", 0.0, dur)
	_parry_ring_tween.chain().tween_callback(func() -> void: _parry_ring.visible = false)


func _flash_jelly_ring(perfect: bool) -> void:
	if _jelly_ring == null:
		return
	if _jelly_ring_tween != null and _jelly_ring_tween.is_valid():
		_jelly_ring_tween.kill()
	_jelly_ring.visible = true
	var mat := _jelly_ring.get_surface_override_material(0) as StandardMaterial3D
	if mat != null:
		mat.albedo_color = Color(0.95, 0.98, 1.0, 0.95) if perfect else Color(0.65, 0.92, 0.96, 0.55)
	var target_s: float = 2.8 if perfect else 1.7
	_jelly_ring_tween = create_tween()
	_jelly_ring_tween.set_parallel(true)
	if _is_zero_g():
		# D-76：0.0g 下水母光环沿推进反方向垂直展开并向后喷散，一眼看懂推进方向
		var back_dir := Vector3(-_zero_g_aim_dir.x, -_zero_g_aim_dir.y, 0.0).normalized()
		var align_z: float = atan2(-_zero_g_aim_dir.x, _zero_g_aim_dir.y)
		_jelly_ring.position = back_dir * 0.45
		_jelly_ring.basis = Basis(Vector3.BACK, align_z) * Basis(Vector3.RIGHT, PI * 0.5)
		_jelly_ring.scale = Vector3(0.55, 0.55, 0.30)
		_jelly_ring_tween.tween_property(_jelly_ring, "position", back_dir * 0.95, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_jelly_ring_tween.tween_property(_jelly_ring, "scale", Vector3(target_s, 1.0, 0.42 * target_s), 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		_jelly_ring.position = Vector3.ZERO
		_jelly_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		_jelly_ring.scale = Vector3(0.55, 0.55, 1.0)
		_jelly_ring_tween.tween_property(_jelly_ring, "scale", Vector3(target_s, target_s, 1.0), 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if mat != null:
		_jelly_ring_tween.tween_property(mat, "albedo_color:a", 0.0, 0.28)
	_jelly_ring_tween.chain().tween_callback(func() -> void: _jelly_ring.visible = false)


func _spawn_afterimage(is_jet: bool) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var ghost := MeshInstance3D.new()
	if is_jet:
		var sph := SphereMesh.new()
		sph.radius = 0.44
		sph.height = 0.88
		ghost.mesh = sph
	else:
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.20
		cyl.bottom_radius = 0.44
		cyl.height = 0.72
		ghost.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.68, 0.22, 0.45) if is_jet else Color(0.50, 0.88, 0.92, 0.42)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.68, 0.22) if is_jet else Color(0.45, 0.88, 0.92)
	mat.emission_energy_multiplier = 1.2
	ghost.set_surface_override_material(0, mat)
	parent_node.add_child(ghost)
	ghost.global_position = global_position + Vector3(0.0, 0.0 if is_jet else 0.14, -0.05)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ghost, "scale", Vector3(0.4, 0.4, 0.4), 0.20)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.20)
	tw.chain().tween_callback(ghost.queue_free)


## 狂欢态冷亮青色拖尾（#58F5FF，与 Boss 橙红火星 #FF5420 强配色隔离）
func _spawn_rally_trail() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var orb := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.30
	sph.height = 0.60
	orb.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.345, 0.961, 1.0, 0.72) # #58F5FF
	orb.set_surface_override_material(0, mat)
	parent_node.add_child(orb)
	orb.global_position = Vector3(global_position.x, global_position.y, -0.04)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(orb, "scale", Vector3(0.22, 0.22, 0.22), 0.22)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.22)
	tw.chain().tween_callback(orb.queue_free)
