extends Node3D

## 03 · 翻房电箱 Boss（F9 · 铁枢柜匠 · D-75 去皮肤化重做）总控脚本
## 场景规格：
## - 22m × 22m 旋转黄铜压载转轮室（1.0g 增压 · 1.5m 厚 SOLID(0) 承重墙 · 零尖刺 D-40）
## - 巨型黄铜背景齿轮 + 四壁闭合工字钢天车轨 + 四壁导通铜母排（远距保底传导 9–10 HP!）
## - 3 枚始终正立可打的黄铜翻舱开关：左 +90° / 右 -90° / 顶 180°
##   * B 铁球/喷气撞速 >= 5.5 m/s 或 D-60 吞弹反吐可触发翻舱
##   * X/J 围巾挥鞭只迸火星，绝不误触翻舱！
##   * 顶 180° 开关可通过中央/高位 RT 黄铜吊环荡秋千或 D-60 远程轰开（零喷气可达！）
## - 4（P1）→ 6（P2）块中性 2.2m 电极电容箱（栖息于内嵌壁龛 + 38° 分流斜楔）
##   * 落箱前 0.7s 齿轮警示 + 红色落影（D-40 公平预警）
##   * 任意 3+ 块间距 <= 1.4m 自动拉起青白高压电弧短路引爆：
##     - 近距（<= 6.5m）：16 / 19 / 22 HP + 2.4s 大眩晕
##     - 远距（> 6.5m）：四壁铜母排保底传导 9–10 HP + 1.2s 硬直
##     - 电爆波及玩家最多 1 HP 且可用 LB 精准弹反无伤化险！
## - 严守 D-18：大厅平滑旋转时 player.gravity_dir 永锁 (0, -1, 0) 朝屏幕正下方！

const HALL_HALF: float = 11.0
const RAIL_HALF: float = 9.40
const BUSBAR_HALF: float = 10.68
const CRATE_SIZE: float = 2.20
const CRATE_HALF: float = CRATE_SIZE * 0.5
const ARC_LINK_GAP: float = 1.40
const ARC_CLOSE_RADIUS: float = 6.50
const ARC_PLAYER_BLAST_RADIUS: float = 4.20
const WEDGE_ANGLE_DEG: float = 38.0 # 35°~40° 分流斜楔

const WARNING_DURATION: float = 0.70
const FLIP_DURATION: float = 0.80
const SWITCH_COOLDOWN_SEC: float = 1.50
const SWITCH_IRON_MIN_SPEED: float = 5.50
const CRATE_RECHARGE_SEC: float = 1.65

const CAM_NORMAL_Z: float = 33.5
const CAM_FLIP_Z: float = 42.0
const PLAYER_START_POS := Vector3(-4.2, -10.1, 0.0)
const BOSS_START_POS := Vector3(0.0, 9.40, 0.0)

# 3 枚始终正立的黄铜翻舱开关（左 +90° / 右 -90° / 顶 180°）
const SWITCH_SPECS: Array[Dictionary] = [
	{"name": "SwitchLeft", "pos": Vector3(-10.15, -6.5, 0.0), "deg": 90.0, "label": "+90°"},
	{"name": "SwitchRight", "pos": Vector3(10.15, -6.5, 0.0), "deg": -90.0, "label": "-90°"},
	{"name": "SwitchTop", "pos": Vector3(0.0, 9.25, 0.0), "deg": 180.0, "label": "180°"},
]

# 6 处内嵌壁龛（P1 启用 0..3，P2 扩容启用全部 0..5；任意两块间距 > 1.4m 防开局误爆）
const ALCOVE_LOCAL_POS: Array[Vector2] = [
	Vector2(-8.1, 6.2),
	Vector2(-8.1, 1.4),
	Vector2(8.1, 6.2),
	Vector2(8.1, 1.4),
	Vector2(-3.2, 7.6),
	Vector2(3.2, 7.6),
]

# 左右两侧始终水平正立的黄铜踏步台（配合中央/高位 RT 吊环无喷气直达顶 180° 开关）
const STEP_PLATFORM_SPECS: Array[Dictionary] = [
	{"pos": Vector3(-9.25, -7.2, 0.0), "w": 2.4},
	{"pos": Vector3(-9.25, -3.5, 0.0), "w": 2.4},
	{"pos": Vector3(-9.25, 0.4, 0.0), "w": 2.4},
	{"pos": Vector3(-9.25, 4.2, 0.0), "w": 2.4},
	{"pos": Vector3(9.25, -7.2, 0.0), "w": 2.4},
	{"pos": Vector3(9.25, -3.5, 0.0), "w": 2.4},
	{"pos": Vector3(9.25, 0.4, 0.0), "w": 2.4},
	{"pos": Vector3(9.25, 4.2, 0.0), "w": 2.4},
]


## 可配置落地高度的 1 HP 可弹反震地波（can_swallow = false，绝不卡死在 y=0）
class FloorShockWave extends EnemyProjectile:
	var dir_x: float = 1.0
	var move_speed: float = 8.4
	var floor_y: float = -11.0
	var min_x: float = -10.5
	var max_x: float = 10.5
	var _wave_mesh: MeshInstance3D = null
	var _pulse_time: float = 0.0

	func _init() -> void:
		can_swallow = false
		damage = 1

	func _ready() -> void:
		add_to_group(&"enemy_projectiles")
		can_swallow = false
		_life = 4.0
		velocity = Vector3(dir_x * move_speed, 0.0, 0.0)
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.95, 0.96, 2.2)
		col.shape = box
		col.position = Vector3(0.0, 0.48, 0.0)
		add_child(col)
		_wave_mesh = MeshInstance3D.new()
		var prism := PrismMesh.new()
		prism.left_to_right = 0.25 if dir_x >= 0.0 else 0.75
		prism.size = Vector3(1.18, 0.98, 1.4)
		_wave_mesh.mesh = prism
		_wave_mesh.position = Vector3(0.0, 0.48, 0.0)
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.72, 0.18, 0.92)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.62, 0.12)
		mat.emission_energy_multiplier = 2.6
		_wave_mesh.set_surface_override_material(0, mat)
		add_child(_wave_mesh)
		body_entered.connect(_on_wave_body_entered)

	func setup_floor_wave(direction_x: float, speed_val: float, base_floor_y: float, owner_node: Node3D, bound_min_x: float, bound_max_x: float) -> void:
		dir_x = 1.0 if direction_x >= 0.0 else -1.0
		move_speed = speed_val
		floor_y = base_floor_y
		owner_enemy = owner_node
		min_x = bound_min_x
		max_x = bound_max_x
		velocity = Vector3(dir_x * move_speed, 0.0, 0.0)

	func _physics_process(delta: float) -> void:
		_pulse_time += delta
		velocity = Vector3(dir_x * move_speed, 0.0, 0.0)
		position.x += velocity.x * delta
		position.y = floor_y
		position.z = 0.0
		if _wave_mesh != null:
			_wave_mesh.scale.y = 0.94 + sin(_pulse_time * 24.0) * 0.08
		_life -= delta
		if _life <= 0.0 or position.x < min_x or position.x > max_x:
			queue_free()

	func get_hit_center() -> Vector3:
		return global_position + Vector3(0.0, 0.48, 0.0)

	func _on_wave_body_entered(body: Node3D) -> void:
		if is_queued_for_deletion() or body == owner_enemy:
			return
		if body.is_in_group(&"player") and body.has_method("receive_projectile"):
			var _res: String = String(body.call("receive_projectile", self))
			queue_free()


@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: BossConnect4 = $BossConnect4
@onready var camera: Camera3D = $Camera3D
@onready var audio_chime: AudioChime = $AudioChime
@onready var hall_light: DirectionalLight3D = $DirectionalLight3D
@onready var hall_pivot: Node3D = $HallPivot
@onready var ballast_root: Node3D = $HallPivot/BallastRoot
@onready var crates_root: Node3D = $HallPivot/BallastRoot/CratesRoot
@onready var escape_zone: Area3D = $EscapeZone

# HUD 引用
@onready var hp_row: HBoxContainer = $HUD/TopLeft/Panel/VBox/HpRow
@onready var energy_bar: ProgressBar = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyBar
@onready var energy_label: Label = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyValue
@onready var overcharge_text: Label = $HUD/TopLeft/Panel/VBox/OverchargeText
@onready var state_label: Label = $HUD/TopLeft/Panel/VBox/StateLabel
@onready var toast_label: Label = $HUD/TopLeft/Panel/VBox/ToastLabel
@onready var boss_hp_bar: ProgressBar = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpBar
@onready var boss_hp_text: Label = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpText
@onready var boss_phase_label: Label = $HUD/BossBarWrap/Panel/VBox/Header/PhaseLabel
@onready var angle_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/AngleLabel
@onready var crate_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/CrateLabel
@onready var arc_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/ArcLabel
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var retry_button: Button = $HUD/TopRight/RetryButton
@onready var flash_overlay: ColorRect = $HUD/FlashOverlay

# 核心状态（供 HUD 与无头测试观测）
var chamber_angle_deg: float = 0.0
var is_warning: bool = false
var is_rotating: bool = false
var warning_timer: float = 0.0
var rotation_count: int = 0
var switches_triggered_count: int = 0
var switch_spark_count: int = 0
var arc_detonation_count: int = 0
var busbar_fallback_count: int = 0
var crate_boss_hit_count: int = 0
var slam_waves_spawned: int = 0
var p2_extra_crates_dropped: bool = false
var last_arc_summary: Dictionary = {}
var last_player_arc_result: String = ""

# 电容箱集合（每项 Dictionary: id, alcove_idx, local_pos, local_vel, latched, falling, settled, drop_warn_timer, recharge_timer, hit_boss_this_drop, node, body_mat, stud_mat, latch_mesh）
var crates: Array[Dictionary] = []

# 旋转流程状态
var _rot_elapsed: float = 0.0
var _rot_start_rad: float = 0.0
var _rot_target_rad: float = 0.0
var _rot_deg_step: float = 0.0
var _rot_start_player_pos: Vector3 = Vector3.ZERO
var _rot_start_boss_pos: Vector3 = Vector3.ZERO
var _rot_pending_reason: String = ""
var _pending_switch_deg: float = 0.0

# 冷却、输入与视觉引用
var _switch_cd: float = 0.0
var _attack_was_down: bool = false
var _anim_time: float = 0.0
var _toast_timer: float = 0.0
var _quit_confirm_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_strength: float = 0.0
var _shake_duration: float = 0.16
var _hitstop_active: bool = false
var _hp_pips: Array[ColorRect] = []
var _sys_font: SystemFont = null
var _base_light_color: Color = Color(1.0, 0.88, 0.68)

var _bg_gears: Array[Node3D] = []
var _busbar_mats: Array[StandardMaterial3D] = []
var _switch_nodes: Array[Node3D] = []
var _switch_mats: Array[StandardMaterial3D] = []
var _oneway_platforms: Array[Dictionary] = []
var _drop_shadows_root: Node3D = null
var _drop_shadow_meshes: Array[MeshInstance3D] = []
var _arc_vfx_root: Node3D = null

# 共享电容箱几何与材质
var _crate_box_mesh: BoxMesh = null
var _crate_band_mesh: BoxMesh = null
var _crate_stud_mesh: CylinderMesh = null
var _crate_latch_mesh: BoxMesh = null
var _crate_band_mat: StandardMaterial3D = null


func _ready() -> void:
	_sys_font = _create_cjk_font()
	_init_shared_crate_resources()
	_build_clockwork_gears_gantry_and_busbar()
	_build_alcove_brackets_and_diverter_wedges()
	_build_gyro_platforms()
	_build_brass_switches()
	_build_drop_shadow_pool()
	_build_hp_pips()
	_apply_cjk_font()

	_arc_vfx_root = Node3D.new()
	_arc_vfx_root.name = "ArcVfxRoot"
	add_child(_arc_vfx_root)

	if hall_light != null:
		_base_light_color = hall_light.light_color

	player.audio_chime = audio_chime
	player.flipper_override_active = false
	player.gravity_dir = Vector3(0.0, -1.0, 0.0) # D-18：屏幕下方永远是重力方向
	player.respawn_position = PLAYER_START_POS
	player.stats_changed.connect(_refresh_player_hud)
	player.state_feedback.connect(_show_toast)
	player.camera_shake_requested.connect(_on_camera_shake)
	player.hitstop_requested.connect(_on_hitstop)
	player.respawn_flash_requested.connect(_on_respawn_flash)

	var sw_positions: Array[Vector3] = []
	for spec in SWITCH_SPECS:
		sw_positions.append(spec["pos"] as Vector3)

	boss.arena_ctrl = self
	boss.audio_chime = audio_chime
	boss.set_player_ref(player)
	boss.set_switch_positions(sw_positions)
	boss.hp_changed.connect(_on_boss_hp_changed)
	boss.phase_changed.connect(_on_boss_phase_changed)
	boss.boss_feedback.connect(_show_toast)
	boss.request_spawn_arc_orb.connect(_on_boss_spawn_arc_orb)
	boss.request_shove_crate.connect(_on_boss_shove_crate)
	boss.request_floor_slam_wave.connect(_on_boss_floor_slam_wave)
	boss.request_spin_switch_attempt.connect(_on_boss_spin_switch_attempt)
	boss.request_derail_switch_flip.connect(_on_boss_derail_switch_flip)
	boss.request_phase2_overdrive.connect(_on_boss_phase2_overdrive)
	boss.camera_shake_requested.connect(_on_camera_shake)
	boss.hitstop_requested.connect(_on_hitstop)
	boss.defeated_signal.connect(_on_boss_defeated)

	if escape_zone != null:
		escape_zone.body_entered.connect(_on_escape_zone_entered)
	if retry_button != null:
		retry_button.pressed.connect(full_retry_reset)

	_spawn_crates_for_count(4)
	_refresh_all_hud()
	_show_toast("翻房电箱室！B 猛撞或 D-60 射开关翻舱 → 3+ 电容箱短路引爆！", Color(1.0, 0.88, 0.42))


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	if player != null and is_instance_valid(player):
		player.set_physics_process(true)


func _init_shared_crate_resources() -> void:
	_crate_box_mesh = BoxMesh.new()
	_crate_box_mesh.size = Vector3(CRATE_SIZE, CRATE_SIZE, 1.72)

	_crate_band_mesh = BoxMesh.new()
	_crate_band_mesh.size = Vector3(CRATE_SIZE + 0.08, 0.36, 1.80)

	_crate_stud_mesh = CylinderMesh.new()
	_crate_stud_mesh.top_radius = 0.22
	_crate_stud_mesh.bottom_radius = 0.26
	_crate_stud_mesh.height = 0.32
	_crate_stud_mesh.radial_segments = 12

	_crate_latch_mesh = BoxMesh.new()
	_crate_latch_mesh.size = Vector3(0.56, 0.26, 0.42)

	_crate_band_mat = StandardMaterial3D.new()
	_crate_band_mat.albedo_color = Color(0.92, 0.72, 0.24)
	_crate_band_mat.metallic = 0.72
	_crate_band_mat.roughness = 0.28


## 构建巨型背景黄铜齿轮、四壁闭合工字钢天车轨、四壁导通铜母排
func _build_clockwork_gears_gantry_and_busbar() -> void:
	if ballast_root == null:
		return

	# 1. 巨型背景黄铜齿轮（紧贴转动腔背板，旋转时震撼咬合）
	var bg_root := Node3D.new()
	bg_root.name = "GiantBrassGears"
	bg_root.position = Vector3(0.0, 0.0, -5.2)
	hall_pivot.add_child(bg_root)

	var gear_mat := StandardMaterial3D.new()
	gear_mat.albedo_color = Color(0.50, 0.34, 0.14)
	gear_mat.metallic = 0.74
	gear_mat.roughness = 0.38

	var gear_specs: Array[Dictionary] = [
		{"pos": Vector3(0.0, 0.0, -1.6), "r": 11.4, "spokes": 8},
		{"pos": Vector3(-8.4, 7.6, -0.8), "r": 4.8, "spokes": 6},
		{"pos": Vector3(8.6, -7.4, -1.0), "r": 5.2, "spokes": 6},
		{"pos": Vector3(8.2, 7.2, -1.4), "r": 3.8, "spokes": 6},
		{"pos": Vector3(-8.2, -7.0, -1.2), "r": 4.0, "spokes": 6},
	]
	_bg_gears.clear()
	for gs in gear_specs:
		var g := Node3D.new()
		g.position = gs["pos"] as Vector3
		var radius: float = float(gs["r"])
		var spokes: int = int(gs["spokes"])
		var rim := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = radius * 0.80
		t.outer_radius = radius
		t.rings = 32
		t.ring_segments = 8
		rim.mesh = t
		rim.rotation.x = PI * 0.5
		rim.set_surface_override_material(0, gear_mat)
		g.add_child(rim)
		for k in range(spokes):
			var spoke := MeshInstance3D.new()
			var sb := BoxMesh.new()
			sb.size = Vector3(radius * 1.92, 0.42, 0.32)
			spoke.mesh = sb
			spoke.rotation.z = float(k) * PI / float(spokes)
			spoke.set_surface_override_material(0, gear_mat)
			g.add_child(spoke)
		bg_root.add_child(g)
		_bg_gears.append(g)

	# 2. 四壁闭合工字钢天车轨（Boss 倒悬巡轨之所）
	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color(0.28, 0.30, 0.34)
	rail_mat.metallic = 0.82
	rail_mat.roughness = 0.34

	var rail_span: float = RAIL_HALF * 2.0 + 0.6
	var h_rail_mesh := BoxMesh.new()
	h_rail_mesh.size = Vector3(rail_span, 0.34, 0.56)
	var v_rail_mesh := BoxMesh.new()
	v_rail_mesh.size = Vector3(0.34, rail_span, 0.56)

	for ry in [-RAIL_HALF, RAIL_HALF]:
		var r := MeshInstance3D.new()
		r.mesh = h_rail_mesh
		r.position = Vector3(0.0, ry, -0.78)
		r.set_surface_override_material(0, rail_mat)
		ballast_root.add_child(r)
	for rx in [-RAIL_HALF, RAIL_HALF]:
		var r := MeshInstance3D.new()
		r.mesh = v_rail_mesh
		r.position = Vector3(rx, 0.0, -0.78)
		r.set_surface_override_material(0, rail_mat)
		ballast_root.add_child(r)

	# 3. 四壁铜母排（远距短路保底传导 9–10 HP 视觉导体）
	_busbar_mats.clear()
	var h_bus_mesh := BoxMesh.new()
	h_bus_mesh.size = Vector3(BUSBAR_HALF * 2.0, 0.28, 0.34)
	var v_bus_mesh := BoxMesh.new()
	v_bus_mesh.size = Vector3(0.28, BUSBAR_HALF * 2.0, 0.34)
	var bus_defs: Array[Dictionary] = [
		{"pos": Vector3(0.0, -BUSBAR_HALF, -0.45), "mesh": h_bus_mesh},
		{"pos": Vector3(0.0, BUSBAR_HALF, -0.45), "mesh": h_bus_mesh},
		{"pos": Vector3(-BUSBAR_HALF, 0.0, -0.45), "mesh": v_bus_mesh},
		{"pos": Vector3(BUSBAR_HALF, 0.0, -0.45), "mesh": v_bus_mesh},
	]
	for bd in bus_defs:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.86, 0.46, 0.22)
		mat.metallic = 0.88
		mat.roughness = 0.22
		mat.emission_enabled = true
		mat.emission = Color(0.95, 0.50, 0.16)
		mat.emission_energy_multiplier = 0.30
		var bus := MeshInstance3D.new()
		bus.mesh = bd["mesh"] as Mesh
		bus.position = bd["pos"] as Vector3
		bus.set_surface_override_material(0, mat)
		ballast_root.add_child(bus)
		_busbar_mats.append(mat)


## 构建 6 处内嵌壁龛托架 + 四壁对称 38° 分流斜楔（35°~40°，引导落箱向中段聚拢成 3+ 短路簇！）
func _build_alcove_brackets_and_diverter_wedges() -> void:
	if ballast_root == null:
		return
	var alcove_mat := StandardMaterial3D.new()
	alcove_mat.albedo_color = Color(0.32, 0.24, 0.16)
	alcove_mat.metallic = 0.55
	alcove_mat.roughness = 0.52

	var bracket_mesh := BoxMesh.new()
	bracket_mesh.size = Vector3(2.46, 2.46, 0.40)
	for i in range(ALCOVE_LOCAL_POS.size()):
		var ap: Vector2 = ALCOVE_LOCAL_POS[i]
		var br := MeshInstance3D.new()
		br.name = "AlcoveBracket_%d" % i
		br.mesh = bracket_mesh
		br.position = Vector3(ap.x, ap.y, -0.95)
		br.set_surface_override_material(0, alcove_mat)
		ballast_root.add_child(br)

	# 四壁对称 38° 黄铜分流斜楔（非阻塞背景槽板，绝不绊倒玩家，驱动电容箱向中心滑拢！）
	var wedge_mat := StandardMaterial3D.new()
	wedge_mat.albedo_color = Color(0.76, 0.56, 0.24)
	wedge_mat.metallic = 0.72
	wedge_mat.roughness = 0.34
	var w_mesh := BoxMesh.new()
	w_mesh.size = Vector3(5.6, 0.34, 0.72)
	var ang: float = deg_to_rad(WEDGE_ANGLE_DEG)

	var wedge_defs: Array[Dictionary] = [
		# 底壁左右楔
		{"pos": Vector3(-7.8, -8.5, -0.45), "rz": -ang},
		{"pos": Vector3(7.8, -8.5, -0.45), "rz": ang},
		# 顶壁左右楔（180° 翻转生效）
		{"pos": Vector3(-7.8, 8.5, -0.45), "rz": ang},
		{"pos": Vector3(7.8, 8.5, -0.45), "rz": -ang},
		# 左壁上下楔（+90° 翻转生效）
		{"pos": Vector3(-8.5, -7.8, -0.45), "rz": PI * 0.5 + ang},
		{"pos": Vector3(-8.5, 7.8, -0.45), "rz": PI * 0.5 - ang},
		# 右壁上下楔（-90° 翻转生效）
		{"pos": Vector3(8.5, -7.8, -0.45), "rz": PI * 0.5 - ang},
		{"pos": Vector3(8.5, 7.8, -0.45), "rz": PI * 0.5 + ang},
	]
	for wd in wedge_defs:
		var wm := MeshInstance3D.new()
		wm.mesh = w_mesh
		wm.position = wd["pos"] as Vector3
		wm.rotation.z = float(wd["rz"])
		wm.set_surface_override_material(0, wedge_mat)
		ballast_root.add_child(wm)


func _build_gyro_platforms() -> void:
	var plat_root := Node3D.new()
	plat_root.name = "GyroPlatforms"
	add_child(plat_root)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.76, 0.56, 0.24)
	mat.metallic = 0.72
	mat.roughness = 0.30
	_oneway_platforms.clear()
	for i in range(STEP_PLATFORM_SPECS.size()):
		var spec: Dictionary = STEP_PLATFORM_SPECS[i]
		var pos: Vector3 = spec["pos"] as Vector3
		var sz := Vector3(float(spec["w"]), 0.24, 2.2)
		var body := StaticBody3D.new()
		body.name = "StepPlat_%d" % i
		body.position = pos
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = sz
		col.shape = box
		body.add_child(col)
		var mesh := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = sz
		mesh.mesh = bm
		mesh.set_surface_override_material(0, mat)
		body.add_child(mesh)
		plat_root.add_child(body)
		_oneway_platforms.append({"body": body, "col": col, "top_y": pos.y + sz.y * 0.5})


## 构建 3 枚醒目的黄铜翻舱开关（左 +90° / 右 -90° / 顶 180°）
func _build_brass_switches() -> void:
	var sw_root := Node3D.new()
	sw_root.name = "BrassRotationSwitches"
	add_child(sw_root)
	_switch_nodes.clear()
	_switch_mats.clear()

	var torus_mesh := TorusMesh.new()
	torus_mesh.inner_radius = 0.62
	torus_mesh.outer_radius = 0.90
	torus_mesh.rings = 24
	torus_mesh.ring_segments = 10
	var plate_mesh := BoxMesh.new()
	plate_mesh.size = Vector3(1.18, 1.18, 0.28)

	for i in range(SWITCH_SPECS.size()):
		var spec: Dictionary = SWITCH_SPECS[i]
		var n := Node3D.new()
		n.name = String(spec["name"])
		n.position = spec["pos"] as Vector3
		sw_root.add_child(n)

		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.95, 0.72, 0.24)
		mat.metallic = 0.84
		mat.roughness = 0.22
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.76, 0.22)
		mat.emission_energy_multiplier = 0.85

		var plate := MeshInstance3D.new()
		plate.mesh = plate_mesh
		plate.set_surface_override_material(0, mat)
		n.add_child(plate)

		var ring := MeshInstance3D.new()
		ring.mesh = torus_mesh
		ring.rotation.x = PI * 0.5
		ring.position = Vector3(0.0, 0.0, 0.22)
		ring.set_surface_override_material(0, mat)
		n.add_child(ring)

		var lbl := Label3D.new()
		lbl.text = "翻舱开关\n" + String(spec["label"])
		lbl.font_size = 32
		lbl.pixel_size = 0.011
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.outline_size = 6
		lbl.outline_modulate = Color(0.08, 0.05, 0.02, 0.95)
		lbl.modulate = Color(1.0, 0.92, 0.44)
		lbl.position = Vector3(0.0, 1.40, 0.35)
		if _sys_font != null:
			lbl.font = _sys_font
		n.add_child(lbl)

		_switch_nodes.append(n)
		_switch_mats.append(mat)


func _build_drop_shadow_pool() -> void:
	_drop_shadows_root = Node3D.new()
	_drop_shadows_root.name = "CrateDropShadows"
	add_child(_drop_shadows_root)
	_drop_shadow_meshes.clear()
	var smat := StandardMaterial3D.new()
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(1.0, 0.16, 0.14, 0.38)
	var sbox := BoxMesh.new()
	sbox.size = Vector3(CRATE_SIZE, 20.0, 0.12)
	for _i in range(ALCOVE_LOCAL_POS.size()):
		var sm := MeshInstance3D.new()
		sm.mesh = sbox
		sm.set_surface_override_material(0, smat)
		sm.visible = false
		_drop_shadows_root.add_child(sm)
		_drop_shadow_meshes.append(sm)


# ── 中性 2.2m 电极电容箱管理 ──

func _clear_all_crates() -> void:
	for c in crates:
		var node := c.get("node") as Node3D
		if node != null and is_instance_valid(node):
			node.queue_free()
	crates.clear()
	_hide_all_drop_shadows()


func _spawn_crates_for_count(count: int) -> void:
	while crates.size() < mini(count, ALCOVE_LOCAL_POS.size()):
		var idx: int = crates.size()
		crates.append(_create_single_crate(idx, idx))
	_refresh_boss_meta_hud()


func _create_single_crate(id: int, alcove_idx: int) -> Dictionary:
	var ap: Vector2 = ALCOVE_LOCAL_POS[alcove_idx % ALCOVE_LOCAL_POS.size()]
	var root := Node3D.new()
	root.name = "BallastCrate_%d" % id

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.30, 0.32, 0.34)
	body_mat.metallic = 0.62
	body_mat.roughness = 0.44

	var stud_mat := StandardMaterial3D.new()
	stud_mat.albedo_color = Color(0.92, 0.56, 0.24)
	stud_mat.metallic = 0.85
	stud_mat.roughness = 0.20
	stud_mat.emission_enabled = true
	stud_mat.emission = Color(0.45, 0.94, 1.0)
	stud_mat.emission_energy_multiplier = 0.45

	var body := MeshInstance3D.new()
	body.mesh = _crate_box_mesh
	body.set_surface_override_material(0, body_mat)
	root.add_child(body)

	var band := MeshInstance3D.new()
	band.mesh = _crate_band_mesh
	band.set_surface_override_material(0, _crate_band_mat)
	root.add_child(band)

	# 四向发光铜电极柱（清晰表达“三箱近距会跳弧短路”）
	for sd in [
		{"pos": Vector3(-1.14, 0.0, 0.15), "rz": PI * 0.5},
		{"pos": Vector3(1.14, 0.0, 0.15), "rz": PI * 0.5},
		{"pos": Vector3(0.0, 1.14, 0.15), "rz": 0.0},
		{"pos": Vector3(0.0, -1.14, 0.15), "rz": 0.0},
	]:
		var stud := MeshInstance3D.new()
		stud.mesh = _crate_stud_mesh
		stud.position = sd["pos"] as Vector3
		stud.rotation.z = float(sd["rz"])
		stud.set_surface_override_material(0, stud_mat)
		root.add_child(stud)

	var latch := MeshInstance3D.new()
	latch.mesh = _crate_latch_mesh
	latch.position = Vector3(0.0, 0.96, 0.92)
	latch.set_surface_override_material(0, _crate_band_mat)
	root.add_child(latch)

	root.position = Vector3(ap.x, ap.y, 0.0)
	crates_root.add_child(root)

	return {
		"id": id,
		"alcove_idx": alcove_idx,
		"local_pos": ap,
		"local_vel": Vector2.ZERO,
		"latched": true,
		"falling": false,
		"settled": false,
		"drop_warn_timer": 0.0,
		"recharge_timer": 0.0,
		"hit_boss_this_drop": false,
		"node": root,
		"body_mat": body_mat,
		"stud_mat": stud_mat,
		"latch_mesh": latch,
	}


func get_active_crate_count() -> int:
	var n: int = 0
	for c in crates:
		if float(c["recharge_timer"]) <= 0.0:
			n += 1
	return n


func get_total_crate_count() -> int:
	return crates.size()


## 返回当前旋转角下的离散局部重力单位向量（保证屏幕下方永远为重力方向 D-18）
func get_chamber_gravity_local() -> Vector2:
	var snapped: int = posmod(int(roundf(chamber_angle_deg / 90.0)) * 90, 360)
	match snapped:
		90: return Vector2(-1.0, 0.0)
		180: return Vector2(0.0, 1.0)
		270: return Vector2(1.0, 0.0)
		_: return Vector2(0.0, -1.0)


func crate_world_pos(c: Dictionary) -> Vector3:
	var lp: Vector2 = c["local_pos"] as Vector2
	return hall_pivot.to_global(Vector3(lp.x, lp.y, 0.0))


func set_crate_local_pos_for_test(idx: int, pos: Vector2, unlatch: bool = true) -> void:
	if idx < 0 or idx >= crates.size():
		return
	crates[idx]["local_pos"] = pos
	crates[idx]["local_vel"] = Vector2.ZERO
	crates[idx]["recharge_timer"] = 0.0
	crates[idx]["drop_warn_timer"] = 0.0
	if unlatch:
		crates[idx]["latched"] = false
		crates[idx]["falling"] = false
		crates[idx]["settled"] = true
	_sync_crate_visual(crates[idx])


func _release_all_latched_crates() -> void:
	for c in crates:
		if float(c["recharge_timer"]) > 0.0:
			continue
		c["latched"] = false
		c["falling"] = true
		c["settled"] = false
		c["drop_warn_timer"] = 0.0
		c["hit_boss_this_drop"] = false


func _unlatch_single_crate(idx: int, with_warning: bool = true) -> bool:
	if idx < 0 or idx >= crates.size():
		return false
	var c: Dictionary = crates[idx]
	if float(c["recharge_timer"]) > 0.0:
		return false
	c["latched"] = false
	c["settled"] = false
	c["hit_boss_this_drop"] = false
	if with_warning:
		c["drop_warn_timer"] = WARNING_DURATION
		c["falling"] = false
	else:
		c["drop_warn_timer"] = 0.0
		c["falling"] = true
	return true


func _ignite_crate(idx: int) -> void:
	if idx < 0 or idx >= crates.size():
		return
	var c: Dictionary = crates[idx]
	if float(c["recharge_timer"]) > 0.0:
		return
	var smat := c["stud_mat"] as StandardMaterial3D
	if smat != null:
		smat.emission_energy_multiplier = 3.8
	_unlatch_single_crate(idx, false)
	_spawn_spark_burst(crate_world_pos(c), Color(0.45, 0.98, 1.0))
	check_and_detonate_arc_clusters()


func _crate_gap(a: Vector2, b: Vector2) -> float:
	var dx: float = maxf(0.0, absf(a.x - b.x) - CRATE_SIZE)
	var dy: float = maxf(0.0, absf(a.y - b.y) - CRATE_SIZE)
	return Vector2(dx, dy).length()


## 更新所有电容箱的重力滑落、38° 分流斜楔汇聚、堆叠分离、砸击 Boss 与重充回位
func _tick_crates_physics(delta: float) -> void:
	var g_dir: Vector2 = get_chamber_gravity_local()
	var right_dir := Vector2(-g_dir.y, g_dir.x)
	var wedge_push_speed: float = 10.5 * cos(deg_to_rad(WEDGE_ANGLE_DEG))
	var any_just_settled: bool = false

	for i in range(crates.size()):
		var c: Dictionary = crates[i]
		var rec: float = float(c["recharge_timer"])
		if rec > 0.0:
			rec = maxf(0.0, rec - delta)
			c["recharge_timer"] = rec
			if rec <= 0.0:
				var ap: Vector2 = ALCOVE_LOCAL_POS[int(c["alcove_idx"]) % ALCOVE_LOCAL_POS.size()]
				c["local_pos"] = ap
				c["local_vel"] = Vector2.ZERO
				c["latched"] = true
				c["falling"] = false
				c["settled"] = false
				c["hit_boss_this_drop"] = false
			_sync_crate_visual(c)
			continue

		var warn_t: float = float(c["drop_warn_timer"])
		if warn_t > 0.0:
			warn_t = maxf(0.0, warn_t - delta)
			c["drop_warn_timer"] = warn_t
			if warn_t <= 0.0:
				c["falling"] = true
			_sync_crate_visual(c)
			continue

		if bool(c["latched"]):
			_sync_crate_visual(c)
			continue

		var lp: Vector2 = c["local_pos"] as Vector2
		var lv: Vector2 = c["local_vel"] as Vector2
		var u: float = lp.dot(right_dir)
		var v: float = lp.dot(g_dir)
		var vu: float = lv.dot(right_dir)
		var vv: float = lv.dot(g_dir)

		vv = minf(20.0, vv + 28.0 * delta)
		# 38° 分流斜楔效应：贴近侧边下落时滑向当前底壁中心，方便 3+ 箱聚拢短路！
		if v > 1.8 and absf(u) > 2.2:
			var inward: float = -signf(u)
			vu = lerpf(vu, inward * wedge_push_speed, minf(1.0, delta * 9.0))
		else:
			vu = lerpf(vu, 0.0, minf(1.0, delta * 6.0))

		u += vu * delta
		v += vv * delta

		var floor_limit: float = HALL_HALF - CRATE_HALF
		if v >= floor_limit:
			v = floor_limit
			if bool(c["falling"]) and vv > 2.0:
				any_just_settled = true
				c["falling"] = false
				c["settled"] = true
				if audio_chime != null:
					audio_chime.play_iron_clang()
			vv = 0.0
			vu *= 0.65

		u = clampf(u, -floor_limit, floor_limit)
		v = clampf(v, -floor_limit, floor_limit)
		c["local_pos"] = right_dir * u + g_dir * v
		c["local_vel"] = right_dir * vu + g_dir * vv

		# 落箱砸中 Boss → 5 HP！
		if not bool(c["hit_boss_this_drop"]) and boss != null and not boss.is_defeated:
			if (c["local_vel"] as Vector2).length() >= 4.0:
				var wpos: Vector3 = crate_world_pos(c)
				if wpos.distance_to(boss.global_position) <= 2.35:
					c["hit_boss_this_drop"] = true
					crate_boss_hit_count += 1
					boss.take_damage(5, Vector3.DOWN, true, true, &"crate_drop")
					boss.apply_stun(0.75, Vector3.ZERO)
					_on_camera_shake(0.28, 0.16)
					_show_toast("电容箱砸中铁枢！-5 HP！", Color(1.0, 0.84, 0.34))

	# 箱体间 AABB 防重叠分离（支持干净堆叠）
	for _pass in range(2):
		for i in range(crates.size()):
			if float(crates[i]["recharge_timer"]) > 0.0 or bool(crates[i]["latched"]):
				continue
			for j in range(i + 1, crates.size()):
				if float(crates[j]["recharge_timer"]) > 0.0 or bool(crates[j]["latched"]):
					continue
				var pi: Vector2 = crates[i]["local_pos"] as Vector2
				var pj: Vector2 = crates[j]["local_pos"] as Vector2
				var d: Vector2 = pj - pi
				var ox: float = CRATE_SIZE - absf(d.x)
				var oy: float = CRATE_SIZE - absf(d.y)
				if ox > 0.0 and oy > 0.0:
					if ox < oy:
						var s: float = 1.0 if d.x >= 0.0 else -1.0
						pi.x -= s * ox * 0.5
						pj.x += s * ox * 0.5
					else:
						var s2: float = 1.0 if d.y >= 0.0 else -1.0
						pi.y -= s2 * oy * 0.5
						pj.y += s2 * oy * 0.5
						var vi: Vector2 = crates[i]["local_vel"] as Vector2
						var vj: Vector2 = crates[j]["local_vel"] as Vector2
						# 哪块处于重力方向的“上方”，就清零它的重力下落速度并稳稳落栈
						var i_above: bool = pi.dot(g_dir) < pj.dot(g_dir)
						if i_above:
							var v_down_i: float = vi.dot(g_dir)
							if v_down_i > 0.0:
								crates[i]["local_vel"] = vi - g_dir * v_down_i
						else:
							var v_down_j: float = vj.dot(g_dir)
							if v_down_j > 0.0:
								crates[j]["local_vel"] = vj - g_dir * v_down_j
						if bool(crates[i]["falling"]) or bool(crates[j]["falling"]):
							any_just_settled = true
							crates[i]["falling"] = false
							crates[j]["falling"] = false
							crates[i]["settled"] = true
							crates[j]["settled"] = true
					var lim: float = HALL_HALF - CRATE_HALF
					pi.x = clampf(pi.x, -lim, lim)
					pi.y = clampf(pi.y, -lim, lim)
					pj.x = clampf(pj.x, -lim, lim)
					pj.y = clampf(pj.y, -lim, lim)
					crates[i]["local_pos"] = pi
					crates[j]["local_pos"] = pj

	for c in crates:
		_sync_crate_visual(c)

	if any_just_settled or _has_settled_arc_candidate():
		check_and_detonate_arc_clusters()
	_refresh_drop_shadows()


func _has_settled_arc_candidate() -> bool:
	var settled_count: int = 0
	for c in crates:
		if float(c["recharge_timer"]) <= 0.0 and not bool(c["latched"]) and bool(c["settled"]):
			settled_count += 1
	return settled_count >= 3


func _sync_crate_visual(c: Dictionary) -> void:
	var node := c["node"] as Node3D
	if node == null or not is_instance_valid(node):
		return
	var rec: float = float(c["recharge_timer"])
	node.visible = rec <= 0.0
	if rec > 0.0:
		return
	var lp: Vector2 = c["local_pos"] as Vector2
	var jitter := Vector3.ZERO
	if float(c["drop_warn_timer"]) > 0.0 or (is_warning and bool(c["latched"])):
		jitter = Vector3(sin(_anim_time * 48.0) * 0.08, cos(_anim_time * 42.0) * 0.06, 0.0)
	node.position = Vector3(lp.x, lp.y, 0.0) + jitter
	var latch := c["latch_mesh"] as Node3D
	if latch != null:
		latch.visible = bool(c["latched"])
	var smat := c["stud_mat"] as StandardMaterial3D
	if smat != null:
		var pulse: float = 0.45 + 0.35 * sin(_anim_time * 6.0)
		if float(c["drop_warn_timer"]) > 0.0:
			smat.emission = Color(1.0, 0.25, 0.16)
			smat.emission_energy_multiplier = 2.2
		else:
			smat.emission = Color(0.45, 0.94, 1.0)
			smat.emission_energy_multiplier = lerpf(smat.emission_energy_multiplier, pulse, 0.15)


func _hide_all_drop_shadows() -> void:
	for sm in _drop_shadow_meshes:
		if sm != null:
			sm.visible = false


func _refresh_drop_shadows() -> void:
	_hide_all_drop_shadows()
	var g_future: Vector2 = get_chamber_gravity_local()
	if is_warning:
		var future_deg: float = fposmod(chamber_angle_deg + _rot_deg_step, 360.0)
		match int(roundf(future_deg / 90.0)) * 90:
			90: g_future = Vector2(-1.0, 0.0)
			180: g_future = Vector2(0.0, 1.0)
			270: g_future = Vector2(1.0, 0.0)
			_: g_future = Vector2(0.0, -1.0)

	var future_rad: float = deg_to_rad(fposmod(chamber_angle_deg + (_rot_deg_step if is_warning else 0.0), 360.0))
	for i in range(mini(crates.size(), _drop_shadow_meshes.size())):
		var c: Dictionary = crates[i]
		var show: bool = (is_warning and float(c["recharge_timer"]) <= 0.0) or float(c["drop_warn_timer"]) > 0.0
		var sm := _drop_shadow_meshes[i]
		sm.visible = show
		if show:
			var lp: Vector2 = c["local_pos"] as Vector2
			var projected: Vector3 = Vector3(lp.x, lp.y, 0.0).rotated(Vector3.BACK, future_rad)
			sm.global_position = Vector3(clampf(projected.x, -9.8, 9.8), -1.0, -0.20)
			var _unused: Vector2 = g_future


## ★ 核心高爆机制：检测任意 3+ 块间距 <= 1.4m 的电容箱簇 → 青白高压电弧连锁引爆！
## 近距（<= 6.5m）: 3箱=16 / 4箱=19 / 5+箱=22 HP + 2.4s 眩晕；
## 远距（> 6.5m）: 四壁铜母排保底传导 9 HP (3箱) / 10 HP (4+箱) + 1.2s 硬直！
func check_and_detonate_arc_clusters() -> Dictionary:
	var active_indices: Array[int] = []
	for i in range(crates.size()):
		if float(crates[i]["recharge_timer"]) <= 0.0 and not bool(crates[i]["latched"]):
			active_indices.append(i)

	var visited: Dictionary = {}
	var best_summary: Dictionary = {}
	for start_idx in active_indices:
		if visited.has(start_idx):
			continue
		var cluster: Array[int] = []
		var queue: Array[int] = [start_idx]
		visited[start_idx] = true
		while not queue.is_empty():
			var cur: int = queue.pop_front()
			cluster.append(cur)
			var pos_cur: Vector2 = crates[cur]["local_pos"] as Vector2
			for other in active_indices:
				if visited.has(other):
					continue
				if _crate_gap(pos_cur, crates[other]["local_pos"] as Vector2) <= ARC_LINK_GAP:
					visited[other] = true
					queue.append(other)

		if cluster.size() >= 3:
			best_summary = _detonate_cluster(cluster)

	return best_summary


func _detonate_cluster(cluster: Array[int]) -> Dictionary:
	var count: int = cluster.size()
	var center_sum := Vector3.ZERO
	var world_pts: Array[Vector3] = []
	for idx in cluster:
		var wp: Vector3 = crate_world_pos(crates[idx])
		world_pts.append(wp)
		center_sum += wp
	var center: Vector3 = center_sum / float(count)

	# 绘出厚实青白电弧跳跃在箱簇铜电极之间
	for i in range(world_pts.size()):
		var next_i: int = (i + 1) % world_pts.size()
		_spawn_arc_beam(world_pts[i], world_pts[next_i], Color(0.76, 0.99, 1.0), 0.28)
		_spawn_spark_burst(world_pts[i], Color(0.42, 0.98, 1.0))

	var dist_to_boss: float = center.distance_to(boss.global_position) if boss != null else 99.0
	var is_close: bool = dist_to_boss <= ARC_CLOSE_RADIUS
	var dmg: int = 0
	var stun_sec: float = 0.0
	var src: StringName = &"ballast_arc"

	if is_close:
		if count >= 5:
			dmg = 22
		elif count == 4:
			dmg = 19
		else:
			dmg = 16
		stun_sec = 2.40
		src = &"ballast_arc"
		_spawn_arc_beam(center, boss.global_position, Color(0.86, 1.0, 1.0), 0.36)
	else:
		# 四壁铜母排保底传导 9–10 HP！
		dmg = 10 if count >= 4 else 9
		stun_sec = 1.20
		src = &"ballast_busbar"
		busbar_fallback_count += 1
		_energize_perimeter_busbars()
		_spawn_arc_beam(Vector3(center.x, -BUSBAR_HALF, 0.0), boss.global_position, Color(0.48, 0.96, 1.0), 0.30)

	arc_detonation_count += 1
	if boss != null and not boss.is_defeated:
		boss.take_damage(dmg, (boss.global_position - center).normalized(), true, true, src)
		if boss.state != BossConnect4.BossState.PHASE_TRANSITION and not boss.is_defeated:
			boss.apply_stun(stun_sec, Vector3.ZERO)

	# 玩家波及保护：最多 1 HP，且可 LB 精准弹反无伤化险！
	last_player_arc_result = ""
	if player != null and player.global_position.distance_to(center) <= ARC_PLAYER_BLAST_RADIUS:
		var proxy := EnemyProjectile.new()
		proxy.can_swallow = false
		proxy.damage = 1
		proxy.velocity = (player.global_position - center).normalized() * 6.0
		last_player_arc_result = String(player.receive_projectile(proxy))
		proxy.free()

	# 引爆后进入重充，1.65s 后自动回位壁龛确保永不断箱
	for idx in cluster:
		crates[idx]["recharge_timer"] = CRATE_RECHARGE_SEC
		crates[idx]["latched"] = true
		crates[idx]["falling"] = false
		crates[idx]["settled"] = false
		_sync_crate_visual(crates[idx])

	if audio_chime != null:
		audio_chime.play_jackpot_chime()
		audio_chime.play_heavy_clash_boom()
	_on_camera_shake(0.44 if is_close else 0.28, 0.26)
	_on_hitstop(0.06)

	var summary := {
		"crate_count": count,
		"damage": dmg,
		"is_close": is_close,
		"distance": dist_to_boss,
		"stun_sec": stun_sec,
		"source": String(src),
	}
	last_arc_summary = summary
	if is_close:
		_show_toast("短路高压连爆！（%d 箱近距）-%d HP · 大眩晕 2.4s！" % [count, dmg], Color(0.45, 0.98, 1.0))
	else:
		_show_toast("铜母排远距传导！（%d 箱）保底 -%d HP！" % [count, dmg], Color(0.45, 0.94, 0.96))
	_refresh_boss_meta_hud()
	return summary


func _energize_perimeter_busbars() -> void:
	for mat in _busbar_mats:
		mat.emission = Color(0.45, 0.98, 1.0)
		mat.emission_energy_multiplier = 3.6


# ── 翻舱开关与 D-18 旋转流程（含 0.7s 齿轮警示 + 红影） ──

func trigger_switch(switch_idx: int, instant: bool = false, bypass_cooldown: bool = false) -> bool:
	if switch_idx < 0 or switch_idx >= SWITCH_SPECS.size():
		return false
	if (is_rotating or is_warning) and not instant:
		return false
	if not bypass_cooldown and _switch_cd > 0.0 and not instant:
		return false
	_switch_cd = SWITCH_COOLDOWN_SEC
	switches_triggered_count += 1
	_pulse_switch(switch_idx)
	var deg: float = float(SWITCH_SPECS[switch_idx]["deg"])
	return request_chamber_rotation(deg, instant, "switch")


func request_chamber_rotation(deg_step: float, instant: bool = false, reason: String = "switch") -> bool:
	if (is_rotating or is_warning) and not instant:
		return false
	var step_snapped: float = roundf(deg_step / 90.0) * 90.0
	if absf(step_snapped) < 1.0:
		return false

	_rot_deg_step = step_snapped
	_rot_pending_reason = reason
	_pending_switch_deg = step_snapped

	if instant:
		is_warning = false
		is_rotating = false
		warning_timer = 0.0
		chamber_angle_deg = fposmod(chamber_angle_deg + step_snapped, 360.0)
		hall_pivot.rotation.z = deg_to_rad(chamber_angle_deg)
		player.gravity_dir = Vector3(0.0, -1.0, 0.0)
		camera.rotation.z = 0.0
		rotation_count += 1
		_release_all_latched_crates()
		_refresh_boss_meta_hud()
		return true

	# 先进入 0.7s 齿轮警示 + 红色落影（D-40 公平预警）
	is_warning = true
	warning_timer = WARNING_DURATION
	if audio_chime != null:
		audio_chime.play_beetle_steam_chug()
		audio_chime.play_brass_band_snap()
	_show_toast("齿轮预鸣 0.7s！准备翻转 %+.0f°！（盯红色落影！）" % step_snapped, Color(1.0, 0.80, 0.24))
	_refresh_drop_shadows()
	return true


func _begin_actual_rotation() -> void:
	is_warning = false
	is_rotating = true
	_rot_elapsed = 0.0
	_rot_start_rad = hall_pivot.rotation.z
	_rot_target_rad = _rot_start_rad + deg_to_rad(_rot_deg_step)
	_rot_start_player_pos = player.global_position
	_rot_start_boss_pos = boss.global_position
	player.velocity = Vector3.ZERO
	player.set_physics_process(false)
	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()


func _tick_rotation(delta: float) -> void:
	_rot_elapsed += delta
	var t: float = clampf(_rot_elapsed / FLIP_DURATION, 0.0, 1.0)
	var s: float = t * t * (3.0 - 2.0 * t)
	var cur_rad: float = lerpf(_rot_start_rad, _rot_target_rad, s)
	var delta_rad: float = cur_rad - _rot_start_rad
	hall_pivot.rotation.z = cur_rad

	# 主角安全随转，严禁穿墙挤死（D-40）且屏幕下方永远为重力（D-18）
	var rp: Vector3 = _rot_start_player_pos.rotated(Vector3.BACK, delta_rad)
	player.global_position = Vector3(clampf(rp.x, -10.1, 10.1), clampf(rp.y, -10.0, 10.0), 0.0)
	player._invuln_timer = maxf(player._invuln_timer, 0.45)

	var zoom_wave: float = sin(t * PI)
	camera.position.z = lerpf(CAM_NORMAL_Z, CAM_FLIP_Z, zoom_wave)
	camera.rotation.z = sin(t * TAU) * deg_to_rad(3.5) * signf(_rot_deg_step)

	if t >= 1.0:
		is_rotating = false
		chamber_angle_deg = fposmod(chamber_angle_deg + _rot_deg_step, 360.0)
		hall_pivot.rotation.z = deg_to_rad(chamber_angle_deg)
		camera.position.z = CAM_NORMAL_Z
		camera.rotation.z = 0.0
		player.gravity_dir = Vector3(0.0, -1.0, 0.0)
		player.set_physics_process(true)
		player.velocity = Vector3.ZERO
		rotation_count += 1
		_release_all_latched_crates()
		_hide_all_drop_shadows()
		_refresh_boss_meta_hud()


func _pulse_switch(idx: int) -> void:
	if idx < 0 or idx >= _switch_nodes.size():
		return
	var n: Node3D = _switch_nodes[idx]
	var tw := create_tween()
	tw.tween_property(n, "scale", Vector3(1.36, 1.36, 1.36), 0.08)
	tw.tween_property(n, "scale", Vector3.ONE, 0.24)
	if idx < _switch_mats.size():
		_switch_mats[idx].emission_energy_multiplier = 3.2


# ── 主循环：平台、开关判定、D-60 射弹侦测、电容箱物理 ──

func _physics_process(delta: float) -> void:
	_anim_time += delta
	_switch_cd = maxf(0.0, _switch_cd - delta)

	if is_warning:
		warning_timer -= delta
		_refresh_drop_shadows()
		if warning_timer <= 0.0:
			_begin_actual_rotation()
	elif is_rotating:
		_tick_rotation(delta)
	else:
		_update_oneway_platforms()
		_check_switch_iron_ball_slam()
		_check_switch_whip_spark_only()
		_check_reflected_projectile_hits()
		_tick_crates_physics(delta)

	_update_decor_and_shake(delta)


func _update_oneway_platforms() -> void:
	var p_foot_y: float = player.global_position.y - 0.62
	var drop_down: bool = Input.is_action_pressed(&"move_down") and Input.is_action_pressed(&"jump_glide")
	for entry in _oneway_platforms:
		var col := entry["col"] as CollisionShape3D
		var top_y: float = float(entry["top_y"])
		col.disabled = drop_down or p_foot_y < top_y - 0.22


## B（铁球/铁球喷气）撞击速度 >= 5.5 m/s 触发黄铜翻舱开关
func _check_switch_iron_ball_slam() -> void:
	if _switch_cd > 0.0:
		return
	var is_iron: bool = (player.current_state == EevoPlayer.MoveState.IRON_BALL or player.current_state == EevoPlayer.MoveState.IRON_JET)
	if not is_iron or player.velocity.length() < SWITCH_IRON_MIN_SPEED:
		return
	for i in range(SWITCH_SPECS.size()):
		var spos: Vector3 = SWITCH_SPECS[i]["pos"] as Vector3
		if player.global_position.distance_to(spos) <= 1.85:
			trigger_switch(i)
			return


## X/J 挥鞭打开关：只迸火花提示“需 B 猛撞或 D-60 射弹”，绝不误触翻舱！
func _check_switch_whip_spark_only() -> void:
	var holding_atk: bool = Input.is_action_pressed(&"attack")
	var just_atk: bool = (not _attack_was_down) and (holding_atk or Input.is_action_just_pressed(&"attack"))
	_attack_was_down = holding_atk
	if not just_atk:
		return
	# 若 Boss 正在抢拉开关附近则优先让给 EevoPlayer 打断 Boss！
	if boss != null and not boss.is_defeated and boss.state == BossConnect4.BossState.MANUAL_SPIN_CLAW:
		if player.global_position.distance_to(boss.global_position) <= 3.0:
			return
	for i in range(SWITCH_SPECS.size()):
		var spos: Vector3 = SWITCH_SPECS[i]["pos"] as Vector3
		if player.global_position.distance_to(spos) <= 2.45:
			spark_switch_without_flip(i)
			return


func spark_switch_without_flip(switch_idx: int) -> void:
	if switch_idx < 0 or switch_idx >= SWITCH_SPECS.size():
		return
	switch_spark_count += 1
	var spos: Vector3 = SWITCH_SPECS[switch_idx]["pos"] as Vector3
	_spawn_spark_burst(spos, Color(1.0, 0.88, 0.34))
	if audio_chime != null:
		audio_chime.play_iron_clang()
	_show_toast("叮！（X/J 只迸火花不翻舱）请用 B 猛撞(≥5.5)或 D-60 射开！", Color(1.0, 0.84, 0.38))


## D-60 吞弹反吐侦测：命中 3 枚黄铜开关远程翻舱，或命中电容箱解扣引爆！
func _check_reflected_projectile_hits() -> void:
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if not (node is EnemyProjectile) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var proj := node as EnemyProjectile
		if not proj.is_player_reflected:
			continue
		var ppos: Vector3 = proj.global_position

		# 1. 远程轰开黄铜开关（含顶 180°！）
		var hit_switch: bool = false
		for i in range(SWITCH_SPECS.size()):
			var spos: Vector3 = SWITCH_SPECS[i]["pos"] as Vector3
			if ppos.distance_to(spos) <= 1.85:
				trigger_switch(i)
				proj.queue_free()
				hit_switch = true
				break
		if hit_switch:
			continue

		# 2. 远程点燃/解扣电容箱
		for c_idx in range(crates.size()):
			if float(crates[c_idx]["recharge_timer"]) > 0.0:
				continue
			if ppos.distance_to(crate_world_pos(crates[c_idx])) <= 1.55:
				_ignite_crate(c_idx)
				proj.queue_free()
				break


# ── Boss 信号联动 ──

func _on_boss_spawn_arc_orb(origin: Vector3, dir: Vector3) -> void:
	var proj := EnemyProjectile.new()
	proj.name = "StewardArcOrb"
	proj.can_swallow = true # D-60 可吞可反吐 5 HP / 炸开关 / 点箱堆！
	proj.damage = 1
	proj.hit_source = &"arc_orb"
	proj.owner_enemy = boss
	proj.velocity = dir.normalized() * 8.2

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
	mat.albedo_color = Color(0.62, 0.98, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.32, 0.94, 1.0)
	mat.emission_energy_multiplier = 3.0
	orb.set_surface_override_material(0, mat)
	proj.add_child(orb)

	add_child(proj)
	proj.global_position = Vector3(origin.x, origin.y, 0.0)


func _on_boss_shove_crate(boss_world_pos: Vector3) -> void:
	var best_idx: int = -1
	var best_dist: float = INF
	for i in range(crates.size()):
		if float(crates[i]["recharge_timer"]) > 0.0 or not bool(crates[i]["latched"]):
			continue
		var d: float = crate_world_pos(crates[i]).distance_to(boss_world_pos)
		if d < best_dist:
			best_dist = d
			best_idx = i
	if best_idx >= 0:
		_unlatch_single_crate(best_idx, true)


func _on_boss_floor_slam_wave(origin_x: float) -> void:
	slam_waves_spawned += 1
	for dir_x in [-1.0, 1.0]:
		var wave := FloorShockWave.new()
		wave.name = "BallastSlamWave_%d_%d" % [slam_waves_spawned, int(dir_x)]
		add_child(wave)
		wave.global_position = Vector3(origin_x, -HALL_HALF, 0.0)
		wave.setup_floor_wave(dir_x, 8.4, -HALL_HALF, boss, -HALL_HALF + 0.4, HALL_HALF - 0.4)


func _on_boss_spin_switch_attempt(switch_idx: int) -> void:
	trigger_switch(switch_idx, false, true)


func _on_boss_derail_switch_flip(switch_idx: int) -> void:
	trigger_switch(switch_idx, false, true)


func _on_boss_phase2_overdrive() -> void:
	if not p2_extra_crates_dropped:
		p2_extra_crates_dropped = true
		_spawn_crates_for_count(6)
	request_chamber_rotation(180.0, false, "phase2_free_flip")


# ── 特效与装饰更新 ──

func _spawn_arc_beam(from_pos: Vector3, to_pos: Vector3, color: Color, dur: float) -> void:
	if _arc_vfx_root == null:
		return
	var diff: Vector3 = to_pos - from_pos
	diff.z = 0.0
	var dist: float = maxf(0.1, diff.length())
	var beam := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(dist, 0.24, 0.20)
	beam.mesh = bx
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(color.r, color.g, color.b, 0.96)
	beam.set_surface_override_material(0, mat)
	_arc_vfx_root.add_child(beam)
	beam.global_position = (from_pos + to_pos) * 0.5 + Vector3(0.0, 0.0, 0.65)
	beam.rotation = Vector3(0.0, 0.0, atan2(diff.y, diff.x))
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(beam, "scale:y", 0.15, dur)
	tw.tween_property(mat, "albedo_color:a", 0.0, dur)
	tw.chain().tween_callback(beam.queue_free)


func _spawn_spark_burst(pos: Vector3, color: Color) -> void:
	if _arc_vfx_root == null:
		return
	var burst := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.45
	t.outer_radius = 0.72
	burst.mesh = t
	burst.rotation.x = PI * 0.5
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(color.r, color.g, color.b, 0.95)
	burst.set_surface_override_material(0, mat)
	_arc_vfx_root.add_child(burst)
	burst.global_position = pos + Vector3(0.0, 0.0, 0.55)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(burst, "scale", Vector3(2.2, 2.2, 1.0), 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.28)
	tw.chain().tween_callback(burst.queue_free)


func _update_decor_and_shake(delta: float) -> void:
	for i in range(_bg_gears.size()):
		var mult: float = 4.6 if is_rotating else (2.8 if is_warning else 1.0)
		var speed: float = (0.14 if i % 2 == 0 else -0.12) * mult
		_bg_gears[i].rotation.z += speed * delta
	for mat in _switch_mats:
		mat.emission_energy_multiplier = lerpf(mat.emission_energy_multiplier, 0.85, minf(1.0, delta * 5.0))
	for bmat in _busbar_mats:
		bmat.emission_energy_multiplier = lerpf(bmat.emission_energy_multiplier, 0.30, minf(1.0, delta * 4.0))
		bmat.emission = bmat.emission.lerp(Color(0.95, 0.50, 0.16), minf(1.0, delta * 4.0))

	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var amp: float = _shake_strength * (_shake_timer / maxf(0.01, _shake_duration))
		camera.position.x = randf_range(-amp, amp)
		camera.position.y = randf_range(-amp, amp)
	else:
		camera.position.x = lerpf(camera.position.x, 0.0, minf(1.0, delta * 12.0))
		camera.position.y = lerpf(camera.position.y, 0.0, minf(1.0, delta * 12.0))

	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer == 0.0 and toast_label != null:
			toast_label.text = ""
	if _quit_confirm_timer > 0.0:
		_quit_confirm_timer = maxf(0.0, _quit_confirm_timer - delta)
	if Input.is_action_just_pressed(&"pause"):
		if _quit_confirm_timer > 0.0:
			get_tree().quit()
			return
		_quit_confirm_timer = 1.5
		_show_toast("1.5 秒内再按一次 Esc / Start 退出（按 T 可脱战回满血）", Color(1.0, 0.82, 0.36))


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	match ke.physical_keycode:
		KEY_R:
			full_retry_reset()
			get_viewport().set_input_as_handled()
		KEY_T:
			escape_reset()
			get_viewport().set_input_as_handled()


# ── 重置 / 脱战 / 回调 ──

func full_retry_reset() -> void:
	Engine.time_scale = 1.0
	is_warning = false
	is_rotating = false
	warning_timer = 0.0
	chamber_angle_deg = 0.0
	hall_pivot.rotation.z = 0.0
	camera.position = Vector3(0.0, 0.0, CAM_NORMAL_Z)
	camera.rotation.z = 0.0
	if hall_light != null:
		hall_light.light_color = _base_light_color
	_switch_cd = 0.0
	_attack_was_down = false
	rotation_count = 0
	switches_triggered_count = 0
	switch_spark_count = 0
	arc_detonation_count = 0
	busbar_fallback_count = 0
	crate_boss_hit_count = 0
	slam_waves_spawned = 0
	p2_extra_crates_dropped = false
	last_arc_summary.clear()
	last_player_arc_result = ""
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if is_instance_valid(node):
			node.queue_free()
	if _arc_vfx_root != null:
		for ch in _arc_vfx_root.get_children():
			ch.queue_free()
	_clear_all_crates()
	_spawn_crates_for_count(4)
	player.set_physics_process(true)
	player.gravity_dir = Vector3(0.0, -1.0, 0.0)
	player.reset_for_playground(PLAYER_START_POS)
	boss.reset_boss(BOSS_START_POS)
	_refresh_all_hud()
	_show_toast("已秒重置压载转轮室！100 HP · 0° · 4 块电容箱！", Color(1.0, 0.88, 0.42))


func escape_reset() -> void:
	full_retry_reset()
	_show_toast("已安全退出战斗（D-32 双方恢复满血）", Color(0.45, 0.94, 1.0))


func _on_escape_zone_entered(body: Node3D) -> void:
	if is_rotating or is_warning:
		return
	if body == player:
		escape_reset()


func _on_boss_hp_changed(_hp_left: int, _max_hp_val: int, _phase_val: int) -> void:
	_refresh_boss_meta_hud()


func _on_boss_phase_changed(new_phase: int) -> void:
	if new_phase == 2 and hall_light != null:
		hall_light.light_color = Color(1.0, 0.62, 0.36)
	_refresh_boss_meta_hud()


func _on_boss_defeated() -> void:
	_refresh_boss_meta_hud()
	if hall_light != null:
		hall_light.light_color = Color(1.0, 0.95, 0.82)
	if retry_button != null:
		retry_button.text = "已通关！R 再玩一次"


func _on_camera_shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = maxf(0.08, duration)
	_shake_timer = _shake_duration


func _on_hitstop(duration: float) -> void:
	if _hitstop_active or (player != null and player.has_swallowed_projectile):
		return
	_hitstop_active = true
	Engine.time_scale = 0.08
	await get_tree().create_timer(duration, true, false, true).timeout
	if player == null or not player.has_swallowed_projectile:
		Engine.time_scale = 1.0
	_hitstop_active = false


func _on_respawn_flash() -> void:
	if flash_overlay == null:
		return
	var tw := create_tween()
	flash_overlay.color = Color(1.0, 0.94, 0.80, 0.72)
	tw.tween_property(flash_overlay, "color:a", 0.0, 0.35)


# ── HUD 与字体 ──

func _create_cjk_font() -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray([
		"PingFang SC", "Hiragino Sans GB", "Heiti SC", "STHeiti", "Noto Sans CJK SC", "Arial Unicode MS"
	])
	return f


func _apply_cjk_font() -> void:
	if _sys_font == null:
		return
	for node in find_children("*", "Label", true, false):
		(node as Label).add_theme_font_override("font", _sys_font)
	for node in find_children("*", "Button", true, false):
		(node as Button).add_theme_font_override("font", _sys_font)
	for node in get_tree().get_nodes_in_group(&"cjk_label3d"):
		if node is Label3D and is_ancestor_of(node):
			(node as Label3D).font = _sys_font


func _build_hp_pips() -> void:
	if hp_row == null:
		return
	for c in hp_row.get_children():
		c.queue_free()
	_hp_pips.clear()
	for _i in range(EevoPlayer.MAX_HP):
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(22, 12)
		pip.color = Color(0.95, 0.36, 0.24)
		hp_row.add_child(pip)
		_hp_pips.append(pip)


func _refresh_all_hud() -> void:
	_refresh_player_hud()
	_refresh_boss_meta_hud()


func _refresh_player_hud() -> void:
	if player == null:
		return
	for i in range(_hp_pips.size()):
		_hp_pips[i].color = Color(0.95, 0.36, 0.24) if i < player.hp else Color(0.20, 0.16, 0.14)
	if energy_bar != null:
		energy_bar.max_value = player.max_normal_energy
		energy_bar.value = player.normal_energy
	if energy_label != null:
		energy_label.text = "%d" % int(roundf(player.normal_energy))
	if overcharge_text != null:
		overcharge_text.text = "爆槽 %.1f / %d" % [player.overcharge_energy / 100.0, player.overcharge_max]
	if state_label != null:
		state_label.text = "状态：" + player.get_state_label_text()


func _refresh_boss_meta_hud() -> void:
	if boss == null:
		return
	if boss_hp_bar != null:
		boss_hp_bar.max_value = boss.max_hp
		boss_hp_bar.value = boss.hp
	if boss_hp_text != null:
		boss_hp_text.text = "%d / %d" % [boss.hp, boss.max_hp]
	if boss_phase_label != null:
		boss_phase_label.text = "P1 · 压载工字轨" if boss.phase == 1 else "P2 · 过载六箱"
	if angle_label != null:
		angle_label.text = "角度 %d°" % int(roundf(chamber_angle_deg))
	if crate_label != null:
		crate_label.text = "电容箱 %d / %d" % [get_active_crate_count(), get_total_crate_count()]
	if arc_label != null:
		arc_label.text = "翻舱 %d · 短路 %d" % [rotation_count, arc_detonation_count]
	if boss_state_label != null:
		boss_state_label.text = boss.get_state_label()
	if retry_button != null and not boss.is_defeated:
		retry_button.text = "R 秒重打 (%d/%d)" % [boss.hp, boss.max_hp]


func _show_toast(msg: String, accent: Color) -> void:
	if toast_label == null:
		return
	toast_label.text = msg
	toast_label.add_theme_color_override("font_color", accent)
	_toast_timer = 3.2
