extends Node3D

## 03 · 翻房电箱 Boss（F9 · 铁枢柜匠 · 摇铃翻舱与预告电爆重做）总控脚本
## 场景规格：
## - 22m × 22m 旋转黄铜压载转轮室（默认 1.0g 增压，支持 set_chamber_gravity / set_vacuum_mode）
## - 3 枚随舱旋转的转舱铜铃（左 +90° / 右 -90° / 顶 180°）：
##   * 玩家按 Y 摇铃翻舱（共享 6.5s 冷却，转完才开始读秒；真空中须站稳地面才能骨导摇铃！）
##   * Boss 摇响胸前黄铜钟触发 90° 翻舱（X/J 挥鞭可打断 3 HP + 晕；冷却中不可强翻）
##   * D-60 吞弹反吐仍可远程轰开铜铃或解扣电容箱（遵守共享冷却）！
## - 4（P1）→ 6（P2）块可站立的 2.2m 电极电容箱：
##   * 静止/落定/壁龛锁扣态附带 SOLID(0) WallSurface 碰撞体，玩家与 Boss 均可稳稳踩上去作跳台！
##   * 下落/高速（>= 3.5 m/s）砸中玩家扣 1 HP（除非 B+LB 重钟弹反 20 m/s 弹飞砸 Boss 8 HP）；
##     砸中 Boss 同样扣 5 HP + 0.85s 眩晕 + 物理击退！
##   * 绝不静默消失！任意 3+ 块间距 <= 1.4m 必先进入 0.90s 明显预告（电弧跳跃 + 红青 5.2m 爆圈 + 脉冲音效）再爆发大爆炸：
##     - 仅当 Boss 处于 5.2m 爆圈内时受 16 / 19 / 22 HP + 2.4s 大眩晕与击退（圈外 0 伤，无全图保底传导！）
##     - 爆圈内玩家：1 HP（LB 精准弹反无伤回满蓝 + 1 爆槽！）
##   * 爆炸后才消失，并在 1.65s 后从壁龛上方排箱口带青光滑入补箱！

const HALL_HALF: float = 11.0
const RAIL_HALF: float = 9.40
const BUSBAR_HALF: float = 10.68
const CRATE_SIZE: float = 2.20
const CRATE_HALF: float = CRATE_SIZE * 0.5
const ARC_LINK_GAP: float = 1.40
const ARC_CLOSE_RADIUS: float = 6.50
const BLAST_RADIUS: float = 5.20
const ARC_TELEGRAPH_DURATION: float = 0.90
const WEDGE_ANGLE_DEG: float = 38.0 # 35°~40° 分流斜楔

const WARNING_DURATION: float = 0.70
const FLIP_DURATION: float = 2.40
const ROTATION_COOLDOWN_SEC: float = 6.50
const CRATE_HAZARD_MIN_SPEED: float = 3.50
const CRATE_LAUNCH_SPEED: float = 20.0
const CRATE_LAUNCH_DAMAGE: int = 8
const CRATE_BOSS_HIT_RADIUS: float = 1.25
const CRATE_RECHARGE_SEC: float = 1.65
const CHUTE_DROP_DURATION: float = 0.36
const BASE_PLAYER_GRAVITY: float = 34.0
const BASE_CRATE_GRAVITY: float = 28.0
const BASE_CRATE_TERMINAL_VEL: float = 20.0

const CAM_NORMAL_Z: float = 33.5
const CAM_FLIP_Z: float = 42.0
const PLAYER_START_POS := Vector3(-4.2, -10.1, 0.0)
const BOSS_START_POS := Vector3(4.2, -9.8, 0.0)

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

# 4 处旋转对称方墩（1.8m × 1.8m，四个 90° 朝向下完全等价可站立！）
const ANCHOR_PIER_HALF: float = 0.90
const ANCHOR_PIER_POS: Array[Vector2] = [
	Vector2(-3.6, -3.6),
	Vector2(3.6, -3.6),
	Vector2(-3.6, 3.6),
	Vector2(3.6, 3.6),
]


## 可配置落地高度的 1 HP 不可弹反震地波（D-87: can_parry=false, can_swallow=false，跳 A 躲避）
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
		can_parry = false
		damage = 1

	func _ready() -> void:
		add_to_group(&"enemy_projectiles")
		can_swallow = false
		can_parry = false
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
@onready var power_toggle_button: Button = $HUD/TopRight/PowerToggleButton
@onready var flash_overlay: ColorRect = $HUD/FlashOverlay

# 核心状态（供 HUD 与无头测试观测）
var chamber_angle_deg: float = 0.0
var chamber_gravity_ratio: float = 1.0
var chamber_in_vacuum: bool = false
var pre_fight_power_enabled: bool = true
var is_warning: bool = false
var is_rotating: bool = false
var warning_timer: float = 0.0
var rotation_count: int = 0
var switches_triggered_count: int = 0
var switch_spark_count: int = 0
var arc_detonation_count: int = 0
var pending_explosion_count: int = 0
var busbar_fallback_count: int = 0
var crate_boss_hit_count: int = 0
var crate_launch_boss_hit_count: int = 0
var crates_deflected_count: int = 0
var vacuum_bell_blocked_count: int = 0
var boss_bell_spin_count: int = 0
var silent_crate_deletions: int = 0
var slam_waves_spawned: int = 0
var p2_extra_crates_dropped: bool = false
var last_arc_summary: Dictionary = {}
var last_player_arc_result: String = ""
var last_crate_player_result: String = ""

# 电容箱集合（每项 Dictionary 含位置、速度、锁扣、倒计时、弹飞状态、材质、SOLID 碰撞体与节点引用）
var crates: Array[Dictionary] = []
# 进行中的 0.90s 预告爆炸（只有完成倒计时爆炸的箱子才会消失！）
var pending_explosions: Array[Dictionary] = []

# 旋转流程状态
var _rot_elapsed: float = 0.0
var _rot_start_rad: float = 0.0
var _rot_prev_rad: float = 0.0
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
var _power_conduit_mats: Array[StandardMaterial3D] = []
var _switch_nodes: Array[Node3D] = []
var _switch_mats: Array[StandardMaterial3D] = []
var _switch_halo_mats: Array[StandardMaterial3D] = []
var _switch_labels: Array[Label3D] = []
var _drop_shadows_root: Node3D = null
var _drop_shadow_meshes: Array[MeshInstance3D] = []
var _arc_vfx_root: Node3D = null

# 共享电容箱几何与材质
var _crate_box_mesh: BoxMesh = null
var _crate_band_mesh: BoxMesh = null
var _crate_stud_mesh: CylinderMesh = null
var _crate_latch_mesh: BoxMesh = null
var _crate_top_plate_mesh: BoxMesh = null
var _crate_col_shape: BoxShape3D = null
var _crate_band_mat: StandardMaterial3D = null


func _ready() -> void:
	_sys_font = _create_cjk_font()
	_init_shared_crate_resources()
	_build_clockwork_gears_gantry_and_busbar()
	_build_outer_wall_markings()
	_build_alcove_brackets_and_diverter_wedges()
	_build_anchor_piers()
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
	player.chime_started.connect(_on_player_bell_chime)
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
	boss.request_bell_spin_chamber.connect(_on_boss_bell_spin_chamber)
	boss.request_phase2_overdrive.connect(_on_boss_phase2_overdrive)
	boss.camera_shake_requested.connect(_on_camera_shake)
	boss.hitstop_requested.connect(_on_hitstop)
	boss.defeated_signal.connect(_on_boss_defeated)

	if escape_zone != null:
		escape_zone.body_entered.connect(_on_escape_zone_entered)
	if retry_button != null:
		retry_button.pressed.connect(full_retry_reset)
	if power_toggle_button != null:
		power_toggle_button.pressed.connect(func(): set_pre_fight_power(not pre_fight_power_enabled))

	_spawn_crates_for_count(4)
	set_pre_fight_power(pre_fight_power_enabled)
	_refresh_all_hud()
	_show_toast("炸弹人翻房战！3+箱聚拢0.9s爆圈(5.2m) · 按Y摇铃慢转(6.5s冷却) · 落箱B+LB弹飞砸8HP · P切无限拉环", Color(1.0, 0.88, 0.42))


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

	# 顶部平坦黄铜踏板 + SOLID(0) 碰撞体（直观传达“静止电容箱可踩上去当跳台！”）
	_crate_top_plate_mesh = BoxMesh.new()
	_crate_top_plate_mesh.size = Vector3(CRATE_SIZE + 0.04, 0.14, 1.84)

	_crate_col_shape = BoxShape3D.new()
	_crate_col_shape.size = Vector3(CRATE_SIZE, CRATE_SIZE, 2.2)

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


## 在 4 面外墙上安装醒目的旋转方位标识（发光灯带、铆钉槽、斜纹警示带、壁面钢印文字与供电导轨）
func _build_outer_wall_markings() -> void:
	var marks_root := Node3D.new()
	marks_root.name = "OuterWallMarkings"
	hall_pivot.add_child(marks_root)

	_power_conduit_mats.clear()
	var wall_defs: Array[Dictionary] = [
		{"name": "FloorMark", "pos": Vector3(0.0, -10.94, 1.0), "rot": 0.0, "label": "底甲板", "accent": Color(0.32, 0.94, 0.98)},
		{"name": "CeilingMark", "pos": Vector3(0.0, 10.94, 1.0), "rot": PI, "label": "顶穹盖", "accent": Color(0.98, 0.80, 0.30)},
		{"name": "LeftMark", "pos": Vector3(-10.94, 0.0, 1.0), "rot": -PI * 0.5, "label": "左配电", "accent": Color(0.42, 0.90, 0.72)},
		{"name": "RightMark", "pos": Vector3(10.94, 0.0, 1.0), "rot": PI * 0.5, "label": "右熔炉", "accent": Color(1.0, 0.46, 0.22)},
	]

	var trim_mesh := BoxMesh.new()
	trim_mesh.size = Vector3(20.6, 0.22, 0.26)
	var conduit_mesh := BoxMesh.new()
	conduit_mesh.size = Vector3(18.0, 0.16, 0.20)
	var rivet_mesh := BoxMesh.new()
	rivet_mesh.size = Vector3(0.38, 0.38, 0.28)
	var hazard_mesh := BoxMesh.new()
	hazard_mesh.size = Vector3(1.1, 0.28, 0.18)

	var rivet_mat := StandardMaterial3D.new()
	rivet_mat.albedo_color = Color(0.76, 0.58, 0.26)
	rivet_mat.metallic = 0.82
	rivet_mat.roughness = 0.30

	var hazard_mat := StandardMaterial3D.new()
	hazard_mat.albedo_color = Color(0.94, 0.68, 0.18)
	hazard_mat.roughness = 0.45

	for wd in wall_defs:
		var wg := Node3D.new()
		wg.name = String(wd["name"])
		wg.position = wd["pos"] as Vector3
		wg.rotation.z = float(wd["rot"])
		marks_root.add_child(wg)

		var accent: Color = wd["accent"] as Color
		var trim_mat := StandardMaterial3D.new()
		trim_mat.albedo_color = accent
		trim_mat.emission_enabled = true
		trim_mat.emission = accent
		trim_mat.emission_energy_multiplier = 1.45

		var trim := MeshInstance3D.new()
		trim.mesh = trim_mesh
		trim.position = Vector3(0.0, 0.08, 0.35)
		trim.set_surface_override_material(0, trim_mat)
		wg.add_child(trim)

		var conduit_mat := StandardMaterial3D.new()
		conduit_mat.albedo_color = Color(0.38, 0.96, 1.0)
		conduit_mat.emission_enabled = true
		conduit_mat.emission = Color(0.32, 0.94, 1.0)
		conduit_mat.emission_energy_multiplier = 2.0
		_power_conduit_mats.append(conduit_mat)

		var conduit := MeshInstance3D.new()
		conduit.mesh = conduit_mesh
		conduit.position = Vector3(0.0, -0.18, 0.55)
		conduit.set_surface_override_material(0, conduit_mat)
		wg.add_child(conduit)

		for rx in [-9.0, -6.0, -3.0, 0.0, 3.0, 6.0, 9.0]:
			var rv := MeshInstance3D.new()
			rv.mesh = rivet_mesh
			rv.position = Vector3(rx, -0.35, 0.72)
			rv.set_surface_override_material(0, rivet_mat)
			wg.add_child(rv)

		for hx in [-7.6, -5.2, 5.2, 7.6]:
			var hz := MeshInstance3D.new()
			hz.mesh = hazard_mesh
			hz.position = Vector3(hx, 0.24, 0.12)
			hz.rotation.z = deg_to_rad(28.0)
			hz.set_surface_override_material(0, hazard_mat)
			wg.add_child(hz)

		var lbl := Label3D.new()
		lbl.text = String(wd["label"])
		lbl.font_size = 56
		lbl.pixel_size = 0.014
		lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		lbl.modulate = accent
		lbl.outline_size = 8
		lbl.outline_modulate = Color(0.06, 0.04, 0.02, 0.95)
		lbl.position = Vector3(0.0, 0.95, 0.65)
		if _sys_font != null:
			lbl.font = _sys_font
		wg.add_child(lbl)


## 构建 4 处旋转对称黄铜铆铁方墩（1.8m × 1.8m），替代旋转后变竖板的旧水平木板
func _build_anchor_piers() -> void:
	var pier_root := Node3D.new()
	pier_root.name = "AnchorPiers"
	hall_pivot.add_child(pier_root)

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.28, 0.25, 0.22)
	body_mat.metallic = 0.68
	body_mat.roughness = 0.42

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.84, 0.64, 0.26)
	trim_mat.metallic = 0.80
	trim_mat.roughness = 0.28

	var sz := Vector3(ANCHOR_PIER_HALF * 2.0, ANCHOR_PIER_HALF * 2.0, 2.2)
	var box_shape := BoxShape3D.new()
	box_shape.size = sz
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(ANCHOR_PIER_HALF * 2.0, ANCHOR_PIER_HALF * 2.0, 1.9)
	var band_h := BoxMesh.new()
	band_h.size = Vector3(ANCHOR_PIER_HALF * 2.0 + 0.12, 0.22, 2.02)
	var band_v := BoxMesh.new()
	band_v.size = Vector3(0.22, ANCHOR_PIER_HALF * 2.0 + 0.12, 2.02)

	for i in range(ANCHOR_PIER_POS.size()):
		var pp: Vector2 = ANCHOR_PIER_POS[i]
		var body := WallSurface.new()
		body.name = "AnchorPier_%d" % i
		body.surface_kind = WallSurface.SurfaceKind.SOLID
		body.position = Vector3(pp.x, pp.y, 0.0)

		var col := CollisionShape3D.new()
		col.shape = box_shape
		body.add_child(col)

		var mesh := MeshInstance3D.new()
		mesh.mesh = body_mesh
		mesh.set_surface_override_material(0, body_mat)
		body.add_child(mesh)

		var bh := MeshInstance3D.new()
		bh.mesh = band_h
		bh.set_surface_override_material(0, trim_mat)
		body.add_child(bh)

		var bv := MeshInstance3D.new()
		bv.mesh = band_v
		bv.set_surface_override_material(0, trim_mat)
		body.add_child(bv)

		pier_root.add_child(body)


## 构建 3 枚醒目的转舱铜铃（挂在 HallPivot 内随房旋转！）
func _build_brass_switches() -> void:
	var sw_root := Node3D.new()
	sw_root.name = "BrassRotationSwitches"
	hall_pivot.add_child(sw_root)
	_switch_nodes.clear()
	_switch_mats.clear()
	_switch_halo_mats.clear()
	_switch_labels.clear()

	var torus_mesh := TorusMesh.new()
	torus_mesh.inner_radius = 0.62
	torus_mesh.outer_radius = 0.90
	torus_mesh.rings = 24
	torus_mesh.ring_segments = 10
	var halo_mesh := TorusMesh.new()
	halo_mesh.inner_radius = 1.05
	halo_mesh.outer_radius = 1.24
	halo_mesh.rings = 28
	halo_mesh.ring_segments = 8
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
		mat.emission_energy_multiplier = 0.75

		var halo_mat := StandardMaterial3D.new()
		halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		halo_mat.albedo_color = Color(0.45, 0.98, 1.0, 0.0)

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

		var halo := MeshInstance3D.new()
		halo.mesh = halo_mesh
		halo.rotation.x = PI * 0.5
		halo.position = Vector3(0.0, 0.0, 0.26)
		halo.set_surface_override_material(0, halo_mat)
		n.add_child(halo)

		var lbl := Label3D.new()
		lbl.text = "转舱铜铃\n" + String(spec["label"])
		lbl.font_size = 32
		lbl.pixel_size = 0.011
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.outline_size = 6
		lbl.outline_modulate = Color(0.08, 0.05, 0.02, 0.95)
		lbl.modulate = Color(1.0, 0.92, 0.44)
		lbl.position = Vector3(0.0, 1.48, 0.35)
		if _sys_font != null:
			lbl.font = _sys_font
		n.add_child(lbl)

		_switch_nodes.append(n)
		_switch_mats.append(mat)
		_switch_halo_mats.append(halo_mat)
		_switch_labels.append(lbl)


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

	# 顶部与四向加固黄铜踏板（清晰表达静止态可稳稳踩上去作跳台！）
	for tp_y in [CRATE_HALF - 0.05, -CRATE_HALF + 0.05]:
		var plate := MeshInstance3D.new()
		plate.mesh = _crate_top_plate_mesh
		plate.position = Vector3(0.0, tp_y, 0.0)
		plate.set_surface_override_material(0, _crate_band_mat)
		root.add_child(plate)

	# 可站立的 SOLID(0) WallSurface 碰撞体：静止/锁扣态启用，下落/高速飞行/隐藏态禁用以让砸击判定与 B+LB 弹飞干净触发！
	var solid_body := WallSurface.new()
	solid_body.name = "CrateSolidBody"
	solid_body.surface_kind = WallSurface.SurfaceKind.SOLID
	var solid_col := CollisionShape3D.new()
	solid_col.shape = _crate_col_shape
	solid_body.add_child(solid_col)
	root.add_child(solid_body)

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
		"detonating": false,
		"launched_by_player": false,
		"player_ignore_timer": 0.0,
		"hit_player_cd": 0.0,
		"chute_drop_timer": 0.0,
		"drop_warn_timer": 0.0,
		"recharge_timer": 0.0,
		"hit_boss_this_drop": false,
		"node": root,
		"solid_col": solid_col,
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


## 返回当前连续旋转角下的局部重力单位向量（保证屏幕下方永远为重力方向 D-18）
func get_chamber_gravity_local() -> Vector2:
	var rad: float = hall_pivot.rotation.z
	return Vector2(-sin(rad), -cos(rad)).normalized()


func crate_world_pos(c: Dictionary) -> Vector3:
	var lp: Vector2 = c["local_pos"] as Vector2
	return hall_pivot.to_global(Vector3(lp.x, lp.y, 0.0))


## 对外接口：调节舱室重力比例（默认 1.0g；低/微重力如 0.25/0.0 供 RoomEnv 接入）
func set_chamber_gravity(g_ratio: float) -> void:
	chamber_gravity_ratio = clampf(g_ratio, 0.0, 2.5)
	if player != null:
		player.gravity_strength = BASE_PLAYER_GRAVITY * chamber_gravity_ratio
	if boss != null and boss.has_method("set_gravity_ratio"):
		boss.set_gravity_ratio(chamber_gravity_ratio)
	_refresh_boss_meta_hud()


## 对外接口：切换舱室真空模式（真空时 A 水母失效，Y 摇铃须站稳地面才能骨导翻舱！）
func set_vacuum_mode(vac: bool) -> void:
	chamber_in_vacuum = vac
	if player != null:
		player.set_in_vacuum(vac)
	_refresh_boss_meta_hud()


## 对外接口：切换战前通电/断电模式（true = 无限拉环；false = 断电高难，拉环耗蓝）
func set_pre_fight_power(enabled: bool) -> void:
	pre_fight_power_enabled = enabled
	if player != null:
		player.set_in_power_zone(enabled)
	for mat in _power_conduit_mats:
		if enabled:
			mat.albedo_color = Color(0.38, 0.96, 1.0)
			mat.emission = Color(0.32, 0.94, 1.0)
			mat.emission_energy_multiplier = 2.0
		else:
			mat.albedo_color = Color(0.24, 0.22, 0.20)
			mat.emission = Color(0.18, 0.14, 0.10)
			mat.emission_energy_multiplier = 0.08
	if power_toggle_button != null:
		power_toggle_button.text = "供电：已合闸（无限拉环） [P]" if enabled else "供电：断电高难（拉环耗蓝） [P]"
	_refresh_player_hud()


func set_crate_local_pos_for_test(idx: int, pos: Vector2, unlatch: bool = true) -> void:
	if idx < 0 or idx >= crates.size():
		return
	crates[idx]["local_pos"] = pos
	crates[idx]["local_vel"] = Vector2.ZERO
	crates[idx]["recharge_timer"] = 0.0
	crates[idx]["drop_warn_timer"] = 0.0
	crates[idx]["chute_drop_timer"] = 0.0
	crates[idx]["detonating"] = false
	crates[idx]["launched_by_player"] = false
	crates[idx]["player_ignore_timer"] = 0.0
	crates[idx]["hit_player_cd"] = 0.0
	if unlatch:
		crates[idx]["latched"] = false
		crates[idx]["falling"] = false
		crates[idx]["settled"] = true
	_sync_crate_visual(crates[idx])


func set_crate_hazard_for_test(idx: int, pos: Vector2, local_vel: Vector2) -> void:
	if idx < 0 or idx >= crates.size():
		return
	crates[idx]["local_pos"] = pos
	crates[idx]["local_vel"] = local_vel
	crates[idx]["latched"] = false
	crates[idx]["falling"] = true
	crates[idx]["settled"] = false
	crates[idx]["detonating"] = false
	crates[idx]["launched_by_player"] = false
	crates[idx]["player_ignore_timer"] = 0.0
	crates[idx]["hit_player_cd"] = 0.0
	crates[idx]["drop_warn_timer"] = 0.0
	crates[idx]["recharge_timer"] = 0.0
	crates[idx]["chute_drop_timer"] = 0.0
	crates[idx]["hit_boss_this_drop"] = false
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


## 更新所有电容箱的重力滑落、排箱口补箱、38° 分流斜楔汇聚、堆叠传递动量、砸击 Boss 与预告爆炸
func _tick_crates_physics(delta: float) -> void:
	var g_dir: Vector2 = get_chamber_gravity_local()
	var right_dir := Vector2(-g_dir.y, g_dir.x)
	var is_zero_g: bool = chamber_gravity_ratio <= 0.01
	var g_accel: float = BASE_CRATE_GRAVITY * chamber_gravity_ratio
	var max_fall_spd: float = BASE_CRATE_TERMINAL_VEL * maxf(0.18, sqrt(maxf(0.01, chamber_gravity_ratio)))
	var wedge_push_speed: float = (0.0 if is_zero_g else 10.5 * cos(deg_to_rad(WEDGE_ANGLE_DEG)) * maxf(0.28, sqrt(maxf(0.01, chamber_gravity_ratio))))
	var any_just_settled: bool = false

	for i in range(crates.size()):
		var c: Dictionary = crates[i]
		c["player_ignore_timer"] = maxf(0.0, float(c["player_ignore_timer"]) - delta)
		c["hit_player_cd"] = maxf(0.0, float(c["hit_player_cd"]) - delta)

		var rec: float = float(c["recharge_timer"])
		if rec > 0.0:
			rec = maxf(0.0, rec - delta)
			c["recharge_timer"] = rec
			if rec <= 0.0:
				var ap: Vector2 = ALCOVE_LOCAL_POS[int(c["alcove_idx"]) % ALCOVE_LOCAL_POS.size()]
				var chute_start := Vector2(ap.x, minf(HALL_HALF - CRATE_HALF, ap.y + 2.2))
				c["local_pos"] = chute_start
				c["local_vel"] = Vector2.ZERO
				c["latched"] = true
				c["falling"] = false
				c["settled"] = false
				c["detonating"] = false
				c["launched_by_player"] = false
				c["hit_boss_this_drop"] = false
				c["chute_drop_timer"] = CHUTE_DROP_DURATION
				_spawn_spark_burst(hall_pivot.to_global(Vector3(ap.x, ap.y + 1.2, 0.0)), Color(0.45, 0.98, 1.0))
			_sync_crate_visual(c)
			continue

		var chute_t: float = float(c["chute_drop_timer"])
		if chute_t > 0.0:
			chute_t = maxf(0.0, chute_t - delta)
			c["chute_drop_timer"] = chute_t
			var ap_dst: Vector2 = ALCOVE_LOCAL_POS[int(c["alcove_idx"]) % ALCOVE_LOCAL_POS.size()]
			var ap_src := Vector2(ap_dst.x, minf(HALL_HALF - CRATE_HALF, ap_dst.y + 2.2))
			var p: float = 1.0 - (chute_t / maxf(0.01, CHUTE_DROP_DURATION))
			c["local_pos"] = ap_src.lerp(ap_dst, p * p)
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

		if is_zero_g:
			vu = lerpf(vu, 0.0, minf(1.0, delta * 0.45))
			vv = lerpf(vv, 0.0, minf(1.0, delta * 0.45))
		else:
			# 被 B+LB 弹飞的电容箱处于低重力高平飞态（如炮弹般直轰铁枢，不会被重力秒拖接地）
			var grav_mult: float = 0.25 if bool(c["launched_by_player"]) else 1.0
			vv = minf(max_fall_spd, vv + g_accel * grav_mult * delta)
			# 38° 分流斜楔效应：仅在箱子下落滑行期（falling=true）向中心滑拢，落定后稳稳停住方便踩踏！
			if bool(c["falling"]) and not bool(c["launched_by_player"]) and v > 1.8 and absf(u) > 2.2:
				var inward: float = -signf(u)
				vu = lerpf(vu, inward * wedge_push_speed, minf(1.0, delta * 9.0))
			elif not bool(c["launched_by_player"]):
				vu = lerpf(vu, 0.0, minf(1.0, delta * 6.0))
			else:
				vu = lerpf(vu, 0.0, minf(1.0, delta * 0.35))

		u += vu * delta
		v += vv * delta

		var floor_limit: float = HALL_HALF - CRATE_HALF
		var hit_wall_any: bool = false
		if v >= floor_limit:
			v = floor_limit
			if bool(c["launched_by_player"]):
				# 浅擦地面不取消弹飞判定，只有失速后才转为普通落地箱
				if vv > 4.0:
					vv = -vv * 0.32
					hit_wall_any = true
				else:
					vv = 0.0
				vu *= 0.88
				if Vector2(vu, vv).length() < 7.5:
					c["launched_by_player"] = false
			else:
				if bool(c["falling"]) and vv > 2.0:
					any_just_settled = true
					c["falling"] = false
					c["settled"] = true
					if audio_chime != null:
						audio_chime.play_iron_clang()
				vv = 0.0
				vu *= 0.65
		elif v <= -floor_limit:
			v = -floor_limit
			vv = absf(vv) * 0.42
			if Vector2(vu, vv).length() < 7.5:
				c["launched_by_player"] = false
			hit_wall_any = true

		if u >= floor_limit:
			u = floor_limit
			vu = -absf(vu) * 0.42
			if Vector2(vu, vv).length() < 7.5:
				c["launched_by_player"] = false
			hit_wall_any = true
		elif u <= -floor_limit:
			u = -floor_limit
			vu = absf(vu) * 0.42
			if Vector2(vu, vv).length() < 7.5:
				c["launched_by_player"] = false
			hit_wall_any = true

		if hit_wall_any and audio_chime != null:
			audio_chime.play_iron_clang()

		u = clampf(u, -floor_limit, floor_limit)
		v = clampf(v, -floor_limit, floor_limit)
		c["local_pos"] = right_dir * u + g_dir * v
		c["local_vel"] = right_dir * vu + g_dir * vv

		# 电容箱砸中 Boss：B+LB 弹飞箱 (speed >= 4.0) = 8 HP + 1.6s 晕 + 强击退；普通落/滑箱 (speed >= 5.0) = 5 HP + 0.85s 晕 + 击退
		if not bool(c["hit_boss_this_drop"]) and boss != null and not boss.is_defeated:
			var speed_now: float = (c["local_vel"] as Vector2).length()
			var min_boss_spd: float = 4.0 if bool(c["launched_by_player"]) else 5.0
			if speed_now >= min_boss_spd:
				var wpos: Vector3 = crate_world_pos(c)
				var boss_center: Vector3 = boss.get_hit_center()
				if wpos.distance_to(boss_center) <= CRATE_BOSS_HIT_RADIUS:
					c["hit_boss_this_drop"] = true
					crate_boss_hit_count += 1
					var kb_dir: Vector3 = boss_center - wpos
					kb_dir.z = 0.0
					if kb_dir.length_squared() < 0.01:
						var lv_now: Vector2 = c["local_vel"] as Vector2
						kb_dir = Vector3(lv_now.x, 0.0, 0.0)
					if kb_dir.length_squared() < 0.01:
						kb_dir = Vector3.RIGHT
					kb_dir = kb_dir.normalized()
					if bool(c["launched_by_player"]):
						crate_launch_boss_hit_count += 1
						c["launched_by_player"] = false
						c["local_vel"] = -(c["local_vel"] as Vector2) * 0.40
						boss.take_damage(CRATE_LAUNCH_DAMAGE, kb_dir, true, true, &"crate_launch")
						if not boss.is_defeated and boss.state != BossConnect4.BossState.PHASE_TRANSITION:
							boss.apply_stun(1.60, Vector3.ZERO)
							boss.apply_crate_knockback(kb_dir * 15.0 + Vector3.UP * 8.5)
						_spawn_spark_burst(boss_center, Color(1.0, 0.86, 0.24))
						_on_camera_shake(0.38, 0.22)
						_show_toast("弹飞重箱狠砸铁枢！-%d HP · 大硬直 1.6s！" % CRATE_LAUNCH_DAMAGE, Color(1.0, 0.86, 0.24))
					else:
						boss.take_damage(5, kb_dir, true, true, &"crate_drop")
						if not boss.is_defeated and boss.state != BossConnect4.BossState.PHASE_TRANSITION:
							boss.apply_stun(0.85, Vector3.ZERO)
							boss.apply_crate_knockback(kb_dir * 10.5 + Vector3.UP * 6.5)
						_spawn_spark_burst(boss_center, Color(1.0, 0.84, 0.34))
						_on_camera_shake(0.28, 0.16)
						_show_toast("电容箱砸中铁枢！-5 HP · 击退眩晕！", Color(1.0, 0.84, 0.34))

	# 箱体与 4 处旋转对称方墩的 AABB 滑移碰撞（防止穿透方墩）
	var pier_sum: float = CRATE_HALF + ANCHOR_PIER_HALF
	for i in range(crates.size()):
		if float(crates[i]["recharge_timer"]) > 0.0 or bool(crates[i]["latched"]):
			continue
		var cp: Vector2 = crates[i]["local_pos"] as Vector2
		var cv: Vector2 = crates[i]["local_vel"] as Vector2
		var modified: bool = false
		for pp in ANCHOR_PIER_POS:
			var d: Vector2 = cp - pp
			var ox: float = pier_sum - absf(d.x)
			var oy: float = pier_sum - absf(d.y)
			if ox > 0.0 and oy > 0.0:
				modified = true
				if ox < oy:
					var sx: float = 1.0 if d.x >= 0.0 else -1.0
					cp.x += sx * ox
					if cv.x * sx < 0.0:
						cv.x = -cv.x * 0.28
				else:
					var sy: float = 1.0 if d.y >= 0.0 else -1.0
					cp.y += sy * oy
					if cv.y * sy < 0.0:
						cv.y = -cv.y * 0.28
		if modified:
			var lim_p: float = HALL_HALF - CRATE_HALF
			cp.x = clampf(cp.x, -lim_p, lim_p)
			cp.y = clampf(cp.y, -lim_p, lim_p)
			crates[i]["local_pos"] = cp
			crates[i]["local_vel"] = cv

	# 箱体间 AABB 防重叠分离 + 碰撞动量传递（弹飞箱撞击其他箱可把它们推进 3+ 爆簇！）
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
					var vi: Vector2 = crates[i]["local_vel"] as Vector2
					var vj: Vector2 = crates[j]["local_vel"] as Vector2
					if ox < oy:
						var s: float = 1.0 if d.x >= 0.0 else -1.0
						pi.x -= s * ox * 0.5
						pj.x += s * ox * 0.5
						if absf(vi.x - vj.x) > 3.0:
							var avg_vx: float = (vi.x + vj.x) * 0.5
							vi.x = avg_vx
							vj.x = avg_vx
							crates[i]["local_vel"] = vi
							crates[j]["local_vel"] = vj
					else:
						var s2: float = 1.0 if d.y >= 0.0 else -1.0
						pi.y -= s2 * oy * 0.5
						pj.y += s2 * oy * 0.5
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

	_tick_crate_player_hazard_hits()

	for c in crates:
		_sync_crate_visual(c)

	if any_just_settled or _has_settled_arc_candidate():
		check_and_detonate_arc_clusters()
	_tick_pending_explosions(delta)
	_refresh_drop_shadows()


## 判断某个电容箱此刻是否处于高速/下落危险态（危险态关闭站立碰撞以便命中伤害或 B+LB 弹飞！）
func _is_crate_hazard(c: Dictionary) -> bool:
	if float(c["recharge_timer"]) > 0.0 or float(c["chute_drop_timer"]) > 0.0 or bool(c["latched"]):
		return false
	var lv: Vector2 = c["local_vel"] as Vector2
	return bool(c["falling"]) or lv.length() >= CRATE_HAZARD_MIN_SPEED


## 下落/高速电容箱命中玩家判定：默认 1 HP 击退；B+LB 重钟弹反无伤并 20 m/s 弹飞砸向 Boss！
func _tick_crate_player_hazard_hits() -> void:
	if player == null or player.current_state == EevoPlayer.MoveState.RESPAWN:
		return
	var p_pos: Vector3 = player.global_position
	var hall_inv_basis: Basis = hall_pivot.global_transform.basis.inverse()

	for i in range(crates.size()):
		var c: Dictionary = crates[i]
		if not _is_crate_hazard(c):
			continue
		if float(c["player_ignore_timer"]) > 0.0 or float(c["hit_player_cd"]) > 0.0:
			continue
		var c_pos: Vector3 = crate_world_pos(c)
		var dx: float = p_pos.x - c_pos.x
		var dy: float = p_pos.y - c_pos.y
		if not (absf(dx) < CRATE_HALF + 0.36 and absf(dy) < CRATE_HALF + 0.64):
			continue

		var parry_tier: StringName = player.get_active_parry_tier()
		if parry_tier == &"heavy":
			# B+LB 重钟弹反：0 伤害、满蓝、+1 爆槽、20 m/s 弹飞电容箱！
			player._consume_parry_success()
			player._invuln_timer = maxf(player._invuln_timer, 0.25)
			player._refill_normal_energy(player.max_normal_energy)
			player.gain_overcharge(1)
			player._air_dash_available = true
			player._flash_parry_ring(true, &"heavy")

			var aim := Vector3(
				Input.get_axis(&"move_left", &"move_right"),
				Input.get_axis(&"move_down", &"move_up"),
				0.0
			)
			var launch_dir := Vector3.ZERO
			if aim.length_squared() > 0.12:
				launch_dir = aim.normalized()
			elif boss != null and not boss.is_defeated:
				var to_boss: Vector3 = boss.global_position - c_pos
				to_boss.z = 0.0
				launch_dir = to_boss.normalized() if to_boss.length_squared() > 0.04 else Vector3(player.facing, 0.5, 0.0).normalized()
			else:
				launch_dir = Vector3(signf(dx) * -1.0 if absf(dx) > 0.1 else player.facing, 0.45, 0.0).normalized()

			var local_launch3: Vector3 = hall_inv_basis * (launch_dir * CRATE_LAUNCH_SPEED)
			c["local_vel"] = Vector2(local_launch3.x, local_launch3.y)
			c["latched"] = false
			c["falling"] = true
			c["settled"] = false
			c["drop_warn_timer"] = 0.0
			c["launched_by_player"] = true
			c["hit_boss_this_drop"] = false
			c["player_ignore_timer"] = 0.45
			crates_deflected_count += 1
			last_crate_player_result = "heavy_parried"
			if audio_chime != null:
				audio_chime.play_heavy_clash_boom()
				audio_chime.play_parry_ding()
			_spawn_spark_burst(c_pos, Color(1.0, 0.86, 0.24))
			_on_camera_shake(0.36, 0.20)
			_on_hitstop(0.055)
			_show_toast("当——！B+LB 重钟弹飞电容箱！（砸铁枢 -%d HP！）" % CRATE_LAUNCH_DAMAGE, Color(1.0, 0.88, 0.28))
		else:
			var kb_x: float = signf(dx) if absf(dx) > 0.12 else (1.0 if player.global_position.x >= c_pos.x else -1.0)
			player.take_damage(1, Vector3(kb_x, 0.44, 0.0), &"falling_crate")
			c["hit_player_cd"] = 0.55
			last_crate_player_result = "hit"
			if parry_tier == &"light":
				_show_toast("重箱砸落需按 [B+LB] 熔金重钟才能弹飞！", Color(1.0, 0.56, 0.24))
			var cand_x: float = c_pos.x + kb_x * (CRATE_HALF + 0.50)
			if absf(cand_x) > 10.0:
				cand_x = c_pos.x - kb_x * (CRATE_HALF + 0.50)
			player.global_position.x = clampf(cand_x, -10.1, 10.1)


func _has_settled_arc_candidate() -> bool:
	var settled_count: int = 0
	for c in crates:
		if float(c["recharge_timer"]) <= 0.0 and not bool(c["latched"]) and bool(c["settled"]) and not bool(c["detonating"]):
			settled_count += 1
	return settled_count >= 3


func _sync_crate_visual(c: Dictionary) -> void:
	var node := c["node"] as Node3D
	if node == null or not is_instance_valid(node):
		return
	var rec: float = float(c["recharge_timer"])
	var visible_now: bool = rec <= 0.0
	node.visible = visible_now
	var solid_col := c.get("solid_col") as CollisionShape3D
	if solid_col != null:
		# 静止/落定/壁龛锁扣态可稳稳站立踩踏；隐藏/补箱/下落高速态关闭碰撞体以防挤走砸击判定！
		solid_col.disabled = (not visible_now) or float(c["chute_drop_timer"]) > 0.0 or _is_crate_hazard(c)
	if not visible_now:
		return
	var lp: Vector2 = c["local_pos"] as Vector2
	var jitter := Vector3.ZERO
	if bool(c["detonating"]):
		jitter = Vector3(sin(_anim_time * 72.0) * 0.14, cos(_anim_time * 66.0) * 0.12, 0.0)
	elif float(c["drop_warn_timer"]) > 0.0 or (is_warning and bool(c["latched"])):
		jitter = Vector3(sin(_anim_time * 48.0) * 0.08, cos(_anim_time * 42.0) * 0.06, 0.0)
	node.position = Vector3(lp.x, lp.y, 0.0) + jitter
	var latch := c["latch_mesh"] as Node3D
	if latch != null:
		latch.visible = bool(c["latched"]) and float(c["chute_drop_timer"]) <= 0.0
	var smat := c["stud_mat"] as StandardMaterial3D
	if smat != null:
		if bool(c["detonating"]):
			var flash_red: bool = fmod(_anim_time * 16.0, 1.0) > 0.5
			smat.emission = Color(1.0, 0.24, 0.18) if flash_red else Color(0.68, 1.0, 1.0)
			smat.emission_energy_multiplier = 4.2
		elif float(c["drop_warn_timer"]) > 0.0:
			smat.emission = Color(1.0, 0.25, 0.16)
			smat.emission_energy_multiplier = 2.2
		else:
			var pulse: float = 0.45 + 0.35 * sin(_anim_time * 6.0)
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


## ★ 核心高爆机制：检测任意 3+ 块间距 <= 1.4m 的未标记电容箱簇 → 先排入 0.90s 明显预告倒计时！
## （绝不瞬间静默消失；箱子只在完成 0.90s 预告大爆炸后才进入 1.65s 补箱！）
func check_and_detonate_arc_clusters() -> Dictionary:
	var active_indices: Array[int] = []
	for i in range(crates.size()):
		if float(crates[i]["recharge_timer"]) <= 0.0 and not bool(crates[i]["latched"]) and not bool(crates[i]["detonating"]):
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
			best_summary = _schedule_cluster_explosion(cluster)

	return best_summary


func _schedule_cluster_explosion(cluster: Array[int]) -> Dictionary:
	for idx in cluster:
		crates[idx]["detonating"] = true

	var vfx_group := Node3D.new()
	vfx_group.name = "ExplosionTelegraph_%d" % pending_explosion_count
	_arc_vfx_root.add_child(vfx_group)

	# 爆圈底盘（红青半透明预警区 BLAST_RADIUS = 5.2m）
	var disc := MeshInstance3D.new()
	var d_cyl := CylinderMesh.new()
	d_cyl.top_radius = BLAST_RADIUS
	d_cyl.bottom_radius = BLAST_RADIUS
	d_cyl.height = 0.05
	d_cyl.radial_segments = 40
	disc.mesh = d_cyl
	disc.rotation.x = PI * 0.5
	var disc_mat := StandardMaterial3D.new()
	disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	disc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc_mat.albedo_color = Color(1.0, 0.24, 0.22, 0.16)
	disc.set_surface_override_material(0, disc_mat)
	vfx_group.add_child(disc)

	# 外圈边界环
	var outer_ring := MeshInstance3D.new()
	var ot := TorusMesh.new()
	ot.inner_radius = BLAST_RADIUS - 0.18
	ot.outer_radius = BLAST_RADIUS
	ot.rings = 40
	ot.ring_segments = 8
	outer_ring.mesh = ot
	outer_ring.rotation.x = PI * 0.5
	var outer_mat := StandardMaterial3D.new()
	outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outer_mat.albedo_color = Color(0.45, 0.98, 1.0, 0.82)
	outer_ring.set_surface_override_material(0, outer_mat)
	vfx_group.add_child(outer_ring)

	# 倒计时收缩环（让玩家精确卡点按 LB 弹反！）
	var shrink_ring := MeshInstance3D.new()
	shrink_ring.mesh = ot
	shrink_ring.rotation.x = PI * 0.5
	var shrink_mat := StandardMaterial3D.new()
	shrink_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shrink_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shrink_mat.albedo_color = Color(1.0, 0.34, 0.18, 0.92)
	shrink_ring.set_surface_override_material(0, shrink_mat)
	vfx_group.add_child(shrink_ring)

	# 爆圈敌我辨识 3D 标签（直观显示 Boss 此刻是否在 5.2m 杀伤圈内）
	var status_label := Label3D.new()
	status_label.text = "引爆倒计时..."
	status_label.font_size = 34
	status_label.pixel_size = 0.013
	status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	status_label.no_depth_test = true
	status_label.outline_size = 6
	status_label.outline_modulate = Color(0.06, 0.04, 0.02, 0.95)
	status_label.position = Vector3(0.0, 2.25, 0.65)
	if _sys_font != null:
		status_label.font = _sys_font
	vfx_group.add_child(status_label)

	var exp_entry := {
		"cluster": cluster,
		"timer": ARC_TELEGRAPH_DURATION,
		"tick_stage": 0,
		"vfx_group": vfx_group,
		"disc_mat": disc_mat,
		"outer_mat": outer_mat,
		"shrink_ring": shrink_ring,
		"status_label": status_label,
		"arc_cd": 0.0,
	}
	pending_explosions.append(exp_entry)
	pending_explosion_count += 1
	if audio_chime != null:
		audio_chime.play_orb_pickup()
	_show_toast("警告！%d 箱电弧即将引爆（0.9s）！快退或卡点 LB 弹反！" % cluster.size(), Color(1.0, 0.42, 0.28))
	return {
		"state": "telegraphing",
		"crate_count": cluster.size(),
		"timer": ARC_TELEGRAPH_DURATION,
		"radius": BLAST_RADIUS,
		"cluster": cluster.duplicate(),
	}


func _tick_pending_explosions(delta: float) -> void:
	if pending_explosions.is_empty():
		return
	var remaining: Array[Dictionary] = []
	for exp_entry in pending_explosions:
		var cluster: Array[int] = exp_entry["cluster"] as Array[int]
		# 若有新箱滑入正在倒计时的簇附近，自动并入升级 3→4→5+ 伤害！
		for i in range(crates.size()):
			if float(crates[i]["recharge_timer"]) > 0.0 or bool(crates[i]["latched"]) or bool(crates[i]["detonating"]):
				continue
			var pos_i: Vector2 = crates[i]["local_pos"] as Vector2
			for existing_idx in cluster:
				if _crate_gap(pos_i, crates[existing_idx]["local_pos"] as Vector2) <= ARC_LINK_GAP:
					crates[i]["detonating"] = true
					cluster.append(i)
					break

		var center_sum := Vector3.ZERO
		var world_pts: Array[Vector3] = []
		for idx in cluster:
			var wp: Vector3 = crate_world_pos(crates[idx])
			world_pts.append(wp)
			center_sum += wp
		var center: Vector3 = center_sum / float(maxi(1, world_pts.size()))

		var t_left: float = float(exp_entry["timer"]) - delta
		exp_entry["timer"] = t_left
		var prog: float = clampf(1.0 - t_left / ARC_TELEGRAPH_DURATION, 0.0, 1.0)

		var vfx_group := exp_entry["vfx_group"] as Node3D
		if vfx_group != null and is_instance_valid(vfx_group):
			vfx_group.global_position = Vector3(center.x, center.y, 0.35)
		var shrink_ring := exp_entry["shrink_ring"] as MeshInstance3D
		if shrink_ring != null and is_instance_valid(shrink_ring):
			var sc: float = maxf(0.08, 1.0 - prog)
			shrink_ring.scale = Vector3(sc, sc, 1.0)
		var boss_in_zone: bool = boss != null and not boss.is_defeated and boss.get_hit_center().distance_to(center) <= BLAST_RADIUS
		var est_dmg: int = 22 if cluster.size() >= 5 else (19 if cluster.size() == 4 else 16)
		var disc_mat := exp_entry["disc_mat"] as StandardMaterial3D
		if disc_mat != null:
			if boss_in_zone:
				disc_mat.albedo_color = Color(0.28, 0.96, 1.0, 0.18 + 0.22 * prog)
			else:
				disc_mat.albedo_color = Color(1.0, 0.24 + 0.30 * (1.0 - prog), 0.18, 0.12 + 0.16 * prog)
		var outer_mat := exp_entry["outer_mat"] as StandardMaterial3D
		if outer_mat != null:
			if boss_in_zone:
				outer_mat.albedo_color = Color(1.0, 0.92, 0.28, 0.95) if fmod(_anim_time * 16.0, 1.0) > 0.5 else Color(0.45, 0.98, 1.0, 0.92)
			else:
				outer_mat.albedo_color = Color(1.0, 0.32, 0.20, 0.88) if fmod(_anim_time * 12.0, 1.0) > 0.5 else Color(0.75, 0.22, 0.16, 0.62)
		var s_lbl := exp_entry.get("status_label") as Label3D
		if s_lbl != null and is_instance_valid(s_lbl):
			if boss_in_zone:
				s_lbl.text = "锁定铁枢! -%d (%.1fs)" % [est_dmg, maxf(0.0, t_left)]
				s_lbl.modulate = Color(0.45, 1.0, 0.98)
			else:
				s_lbl.text = "爆圈外! 快困住它 (%.1fs)" % maxf(0.0, t_left)
				s_lbl.modulate = Color(1.0, 0.58, 0.32)

		# 持续在箱簇之间跃动亮青白电弧
		var arc_cd: float = float(exp_entry["arc_cd"]) - delta
		if arc_cd <= 0.0 and world_pts.size() >= 2:
			arc_cd = 0.09
			for k in range(world_pts.size()):
				var nk: int = (k + 1) % world_pts.size()
				_spawn_arc_beam(world_pts[k], world_pts[nk], Color(0.82, 1.0, 1.0), 0.12)
		exp_entry["arc_cd"] = arc_cd

		# 分段升调警报音提示
		var stage: int = int(exp_entry["tick_stage"])
		if stage == 0 and t_left <= 0.60:
			exp_entry["tick_stage"] = 1
			if audio_chime != null:
				audio_chime.play_beetle_bell_ring()
		elif stage == 1 and t_left <= 0.30:
			exp_entry["tick_stage"] = 2
			if audio_chime != null:
				audio_chime.play_parry_ding()

		if t_left <= 0.0:
			if vfx_group != null and is_instance_valid(vfx_group):
				vfx_group.queue_free()
			_complete_pending_explosion(cluster)
		else:
			remaining.append(exp_entry)
	pending_explosions = remaining


func get_nearest_pending_explosion(from_pos: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_dist: float = INF
	for exp_entry in pending_explosions:
		var cluster: Array[int] = exp_entry["cluster"] as Array[int]
		if cluster.is_empty():
			continue
		var c_sum := Vector3.ZERO
		for idx in cluster:
			c_sum += crate_world_pos(crates[idx])
		var center: Vector3 = c_sum / float(cluster.size())
		var d: float = from_pos.distance_to(center)
		if d < best_dist:
			best_dist = d
			best = {
				"center": center,
				"distance": d,
				"timer": float(exp_entry["timer"]),
				"radius": BLAST_RADIUS,
			}
	return best


func _complete_pending_explosion(cluster: Array[int]) -> Dictionary:
	var count: int = cluster.size()
	var center_sum := Vector3.ZERO
	var world_pts: Array[Vector3] = []
	for idx in cluster:
		var wp: Vector3 = crate_world_pos(crates[idx])
		world_pts.append(wp)
		center_sum += wp
	var center: Vector3 = center_sum / float(maxi(1, count))

	# 大爆炸视觉：白青强光闪环 + 冲击波 + 粒子爆散
	_spawn_explosion_flash(center)
	for wp in world_pts:
		_spawn_spark_burst(wp, Color(0.55, 1.0, 1.0))
	for i in range(world_pts.size()):
		var next_i: int = (i + 1) % world_pts.size()
		_spawn_arc_beam(world_pts[i], world_pts[next_i], Color(0.90, 1.0, 1.0), 0.32)

	var boss_center: Vector3 = boss.get_hit_center() if boss != null else Vector3(999.0, 999.0, 0.0)
	var dist_to_boss: float = center.distance_to(boss_center) if boss != null else 99.0
	var is_close: bool = dist_to_boss <= BLAST_RADIUS
	var dmg: int = 0
	var stun_sec: float = 0.0
	var src: StringName = &"none"

	if is_close:
		if count >= 5:
			dmg = 22
		elif count == 4:
			dmg = 19
		else:
			dmg = 16
		stun_sec = 2.40
		src = &"ballast_arc"
		_spawn_arc_beam(center, boss_center, Color(0.92, 1.0, 1.0), 0.38)
	else:
		# 无全图免费传导伤害：铁枢不在 5.2m 爆圈内 → 0 伤害、0 眩晕！
		dmg = 0
		stun_sec = 0.0
		src = &"none"
		_spawn_spark_burst(center, Color(1.0, 0.60, 0.28))

	arc_detonation_count += 1
	if is_close and boss != null and not boss.is_defeated:
		var kb_dir: Vector3 = boss_center - center
		kb_dir.z = 0.0
		kb_dir = kb_dir.normalized() if kb_dir.length_squared() > 0.01 else Vector3.UP
		boss.take_damage(dmg, kb_dir, true, true, src)
		if boss.state != BossConnect4.BossState.PHASE_TRANSITION and not boss.is_defeated:
			boss.apply_stun(stun_sec, Vector3.ZERO)
			boss.apply_crate_knockback(kb_dir * 12.0 + Vector3.UP * 6.0)

	# 玩家波及（BLAST_RADIUS = 5.2m）：无 LB 扣 1 HP，有 LB 精准弹反无伤回满蓝 + 1 爆槽！
	last_player_arc_result = ""
	if player != null and player.global_position.distance_to(center) <= BLAST_RADIUS:
		var push: Vector3 = player.global_position - center
		push.z = 0.0
		if push.length_squared() < 0.01:
			push = Vector3.RIGHT
		var proxy := EnemyProjectile.new()
		proxy.can_swallow = false
		proxy.damage = 1
		proxy.velocity = push.normalized() * 6.0
		last_player_arc_result = String(player.receive_projectile(proxy))
		proxy.free()

	# 只有已完成 0.90s 预告大爆炸的箱子才消失，并在 1.65s 后从排箱口带青光补箱！
	for idx in cluster:
		crates[idx]["recharge_timer"] = CRATE_RECHARGE_SEC
		crates[idx]["latched"] = true
		crates[idx]["falling"] = false
		crates[idx]["settled"] = false
		crates[idx]["detonating"] = false
		crates[idx]["launched_by_player"] = false
		_sync_crate_visual(crates[idx])

	if audio_chime != null:
		audio_chime.play_jackpot_chime()
		audio_chime.play_heavy_clash_boom()
	_on_camera_shake(0.52 if is_close else 0.24, 0.30 if is_close else 0.18)
	if is_close:
		_on_hitstop(0.065)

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
		_show_toast("短路高压大爆炸！（%d 箱命中爆圈）-%d HP · 大眩晕 2.4s！" % [count, dmg], Color(0.45, 0.98, 1.0))
	else:
		_show_toast("爆炸未波及铁枢！把它困在 5.2m 爆圈里再引爆！", Color(1.0, 0.62, 0.28))
	_refresh_boss_meta_hud()
	return summary


func _spawn_explosion_flash(pos: Vector3) -> void:
	if _arc_vfx_root == null:
		return
	var core := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 1.6
	sph.height = 3.2
	core.mesh = sph
	var cmat := StandardMaterial3D.new()
	cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.albedo_color = Color(0.88, 1.0, 1.0, 0.95)
	core.set_surface_override_material(0, cmat)
	_arc_vfx_root.add_child(core)
	core.global_position = pos + Vector3(0.0, 0.0, 0.9)

	var shock := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 1.2
	t.outer_radius = 1.65
	t.rings = 32
	shock.mesh = t
	shock.rotation.x = PI * 0.5
	var smat := StandardMaterial3D.new()
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(1.0, 0.52, 0.24, 0.95)
	shock.set_surface_override_material(0, smat)
	_arc_vfx_root.add_child(shock)
	shock.global_position = pos + Vector3(0.0, 0.0, 0.8)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(core, "scale", Vector3(3.4, 3.4, 0.8), 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(cmat, "albedo_color:a", 0.0, 0.34)
	tw.tween_property(shock, "scale", Vector3(3.6, 3.6, 1.0), 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(smat, "albedo_color:a", 0.0, 0.42)
	tw.chain().tween_callback(core.queue_free)
	tw.chain().tween_callback(shock.queue_free)

	# 8 颗辐射电火星粒子
	for k in range(8):
		var ang: float = float(k) * TAU / 8.0
		var dir := Vector3(cos(ang), sin(ang), 0.0)
		var p := MeshInstance3D.new()
		var pbox := BoxMesh.new()
		pbox.size = Vector3(0.45, 0.22, 0.22)
		p.mesh = pbox
		p.rotation.z = ang
		var pmat := StandardMaterial3D.new()
		pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pmat.albedo_color = Color(1.0, 0.90, 0.32, 1.0) if k % 2 == 0 else Color(0.45, 0.98, 1.0, 1.0)
		p.set_surface_override_material(0, pmat)
		_arc_vfx_root.add_child(p)
		p.global_position = pos + Vector3(0.0, 0.0, 0.7)
		var ptw := create_tween()
		ptw.set_parallel(true)
		ptw.tween_property(p, "global_position", pos + dir * 5.2 + Vector3(0.0, 0.0, 0.7), 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		ptw.tween_property(pmat, "albedo_color:a", 0.0, 0.38)
		ptw.chain().tween_callback(p.queue_free)


func _clear_pending_explosions() -> void:
	for exp_entry in pending_explosions:
		var vg := exp_entry.get("vfx_group") as Node3D
		if vg != null and is_instance_valid(vg):
			vg.queue_free()
	pending_explosions.clear()


func _energize_perimeter_busbars() -> void:
	for mat in _busbar_mats:
		mat.emission = Color(0.45, 0.98, 1.0)
		mat.emission_energy_multiplier = 3.6


# ── 摇铃翻舱规则（含 4.5s 冷却、真空骨导限制与 0.7s 齿轮警示） ──

func get_active_bell_switch_idx() -> int:
	if player == null:
		return 0
	if player.global_position.y >= 3.2:
		return 2 # 顶区 → 180°
	if player.global_position.x < -1.5:
		return 0 # 左侧 → +90°
	if player.global_position.x > 1.5:
		return 1 # 右侧 → -90°
	return 0 if player.facing < 0.0 else 1


func can_rotate_chamber() -> bool:
	return (not is_rotating) and (not is_warning) and _switch_cd <= 0.0


func can_player_ring_to_rotate() -> bool:
	if player == null or not can_rotate_chamber():
		return false
	if player.in_vacuum and not player.is_on_floor():
		return false
	return true


func _on_player_bell_chime() -> void:
	if player == null:
		return
	if player.in_vacuum and not player.is_on_floor():
		player.stop_chime(false)
		vacuum_bell_blocked_count += 1
		if audio_chime != null:
			audio_chime.play_wobble_creak()
		_spawn_spark_burst(player.global_position, Color(0.76, 0.78, 0.82))
		_show_toast("真空中必须站稳地面才能骨导摇铃！", Color(1.0, 0.62, 0.30))
		return
	if is_rotating or is_warning:
		return
	if _switch_cd > 0.0:
		_show_toast("转舱铜铃冷却中（%.1fs）！" % _switch_cd, Color(0.95, 0.80, 0.44))
		return
	trigger_switch(get_active_bell_switch_idx())


func trigger_switch(switch_idx: int, instant: bool = false, bypass_cooldown: bool = false) -> bool:
	if switch_idx < 0 or switch_idx >= SWITCH_SPECS.size():
		return false
	if (is_rotating or is_warning) and not instant:
		return false
	if not bypass_cooldown and _switch_cd > 0.0 and not instant:
		return false
	switches_triggered_count += 1
	_pulse_switch(switch_idx)
	var deg: float = float(SWITCH_SPECS[switch_idx]["deg"])
	return request_chamber_rotation(deg, instant, "switch", bypass_cooldown)


func request_chamber_rotation(deg_step: float, instant: bool = false, reason: String = "switch", bypass_cooldown: bool = false) -> bool:
	if (is_rotating or is_warning) and not instant:
		return false
	if not instant and not bypass_cooldown and _switch_cd > 0.0:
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
	_rot_prev_rad = _rot_start_rad
	_rot_target_rad = _rot_start_rad + deg_to_rad(_rot_deg_step)
	_rot_start_player_pos = player.global_position
	_rot_start_boss_pos = boss.global_position
	# 旋转一开始立刻释放锁扣电容箱，让它们在缓慢旋转中真实滑落翻滚！
	_release_all_latched_crates()
	# 保持 player 物理启用，允许在缓慢旋转中移动并主动使用 RT 拉环！
	player.set_physics_process(true)
	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()


func _tick_rotation(delta: float) -> void:
	_rot_elapsed += delta
	var t: float = clampf(_rot_elapsed / FLIP_DURATION, 0.0, 1.0)
	var s: float = t * t * (3.0 - 2.0 * t)
	var cur_rad: float = lerpf(_rot_start_rad, _rot_target_rad, s)
	var d_rad: float = cur_rad - _rot_prev_rad
	_rot_prev_rad = cur_rad
	hall_pivot.rotation.z = cur_rad

	# 主角增量随转（仍可自由移动与 RT 拉环），严禁穿墙挤死（D-40）
	var rp: Vector3 = player.global_position.rotated(Vector3.BACK, d_rad)
	player.global_position = Vector3(clampf(rp.x, -10.0, 10.0), clampf(rp.y, -9.9, 9.9), 0.0)
	player._invuln_timer = maxf(player._invuln_timer, 0.45)

	# Boss 增量随转（与主角同口径对称贴边防瞬移穿墩/穿箱！）
	if boss != null and is_instance_valid(boss):
		var bp: Vector3 = boss.global_position.rotated(Vector3.BACK, d_rad)
		boss.global_position = Vector3(clampf(bp.x, -10.0, 10.0), clampf(bp.y, -9.9, 9.9), 0.0)

	# 旋转期间持续驱动电容箱真实物理滑落、翻滚、碰撞与预告爆炸！
	_tick_crates_physics(delta)

	var zoom_wave: float = sin(t * PI)
	camera.position.z = lerpf(CAM_NORMAL_Z, CAM_FLIP_Z, zoom_wave)
	camera.rotation.z = sin(t * TAU) * deg_to_rad(3.0) * signf(_rot_deg_step)

	if t >= 1.0:
		is_rotating = false
		chamber_angle_deg = fposmod(chamber_angle_deg + _rot_deg_step, 360.0)
		hall_pivot.rotation.z = deg_to_rad(chamber_angle_deg)
		camera.position.z = CAM_NORMAL_Z
		camera.rotation.z = 0.0
		player.gravity_dir = Vector3(0.0, -1.0, 0.0)
		player.set_physics_process(true)
		rotation_count += 1
		_switch_cd = ROTATION_COOLDOWN_SEC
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
		_check_switch_whip_spark_only()
		_check_reflected_projectile_hits()
		_tick_crates_physics(delta)

	_update_decor_and_shake(delta)
	if _switch_cd > 0.0 or is_warning or is_rotating:
		_refresh_angle_label()


## X/J 挥鞭打转舱铜铃：只迸火花提示“按 Y 摇铃或 D-60 射开”，绝不误触翻舱！
func _check_switch_whip_spark_only() -> void:
	var holding_atk: bool = Input.is_action_pressed(&"attack")
	var just_atk: bool = (not _attack_was_down) and (holding_atk or Input.is_action_just_pressed(&"attack"))
	_attack_was_down = holding_atk
	if not just_atk:
		return
	# 若 Boss 正在摇铃翻舱附近则优先让给 EevoPlayer 打断 Boss！
	if boss != null and not boss.is_defeated and boss.state == BossConnect4.BossState.BELL_SPIN_WINDUP:
		if player.global_position.distance_to(boss.global_position) <= 3.0:
			return
	for i in range(SWITCH_SPECS.size()):
		var spos: Vector3 = _switch_nodes[i].global_position if i < _switch_nodes.size() else (SWITCH_SPECS[i]["pos"] as Vector3)
		if player.global_position.distance_to(spos) <= 2.45:
			spark_switch_without_flip(i)
			return


func spark_switch_without_flip(switch_idx: int) -> void:
	if switch_idx < 0 or switch_idx >= SWITCH_SPECS.size():
		return
	switch_spark_count += 1
	var spos: Vector3 = _switch_nodes[switch_idx].global_position if switch_idx < _switch_nodes.size() else (SWITCH_SPECS[switch_idx]["pos"] as Vector3)
	_spawn_spark_burst(spos, Color(1.0, 0.88, 0.34))
	if audio_chime != null:
		audio_chime.play_iron_clang()
	_show_toast("叮！（X/J 不翻舱）请按 Y 摇铃翻舱，或用 D-60 射开！", Color(1.0, 0.84, 0.38))


## D-60 吞弹反吐侦测：命中 3 枚转舱铜铃远程翻舱，或命中电容箱解扣引爆！
func _check_reflected_projectile_hits() -> void:
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if not (node is EnemyProjectile) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var proj := node as EnemyProjectile
		if not proj.is_player_reflected:
			continue
		var ppos: Vector3 = proj.global_position

		# 1. 远程轰开转舱铜铃（含顶 180°！严格遵守 6.5s 共享冷却）
		var hit_switch: bool = false
		for i in range(SWITCH_SPECS.size()):
			var spos: Vector3 = _switch_nodes[i].global_position if i < _switch_nodes.size() else (SWITCH_SPECS[i]["pos"] as Vector3)
			if ppos.distance_to(spos) <= 1.85:
				trigger_switch(i, false, false)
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


func _on_boss_bell_spin_chamber(deg_step: float) -> void:
	if not can_rotate_chamber():
		return
	boss_bell_spin_count += 1
	var target_idx: int = 0 if deg_step >= 0.0 else 1
	_pulse_switch(target_idx)
	request_chamber_rotation(deg_step, false, "boss_bell", false)


func _on_boss_phase2_overdrive() -> void:
	if not p2_extra_crates_dropped:
		p2_extra_crates_dropped = true
		_spawn_crates_for_count(6)
	request_chamber_rotation(180.0, false, "phase2_free_flip", true)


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
	var active_sw: int = get_active_bell_switch_idx()
	var vac_blocked: bool = player != null and player.in_vacuum and not player.is_on_floor()
	for i in range(_switch_mats.size()):
		var is_active: bool = (i == active_sw)
		var base_e: float = 2.05 + 0.55 * sin(_anim_time * 8.0) if (is_active and _switch_cd <= 0.0 and not vac_blocked) else 0.55
		_switch_mats[i].emission_energy_multiplier = lerpf(_switch_mats[i].emission_energy_multiplier, base_e, minf(1.0, delta * 6.0))
		if i < _switch_halo_mats.size():
			if is_active and _switch_cd <= 0.0 and not vac_blocked:
				_switch_halo_mats[i].albedo_color = Color(0.45, 0.98, 1.0, 0.58 + 0.25 * sin(_anim_time * 8.0))
			elif is_active and vac_blocked:
				_switch_halo_mats[i].albedo_color = Color(0.75, 0.42, 0.34, 0.40)
			else:
				_switch_halo_mats[i].albedo_color = Color(0.45, 0.98, 1.0, 0.0)
		if i < _switch_labels.size():
			var deg_txt: String = String(SWITCH_SPECS[i]["label"])
			if _switch_cd > 0.0:
				_switch_labels[i].text = "冷却 %.1fs\n%s" % [_switch_cd, deg_txt]
				_switch_labels[i].modulate = Color(0.86, 0.74, 0.52) if is_active else Color(0.70, 0.60, 0.44, 0.78)
			elif is_active:
				if vac_blocked:
					_switch_labels[i].text = "需站稳地面!\n" + deg_txt
					_switch_labels[i].modulate = Color(1.0, 0.54, 0.40)
				else:
					_switch_labels[i].text = "【Y 摇铃】\n" + deg_txt
					_switch_labels[i].modulate = Color(0.45, 1.0, 0.98)
			else:
				_switch_labels[i].text = "转舱铜铃\n" + deg_txt
				_switch_labels[i].modulate = Color(1.0, 0.88, 0.44, 0.72)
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
		KEY_P:
			set_pre_fight_power(not pre_fight_power_enabled)
			_show_toast("供电已合闸（无限拉环）！" if pre_fight_power_enabled else "供电已断开（高难模式 · 拉环耗蓝）！", Color(0.45, 0.96, 1.0) if pre_fight_power_enabled else Color(1.0, 0.56, 0.24))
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
	pending_explosion_count = 0
	busbar_fallback_count = 0
	crate_boss_hit_count = 0
	crate_launch_boss_hit_count = 0
	crates_deflected_count = 0
	vacuum_bell_blocked_count = 0
	boss_bell_spin_count = 0
	silent_crate_deletions = 0
	slam_waves_spawned = 0
	p2_extra_crates_dropped = false
	last_arc_summary.clear()
	last_player_arc_result = ""
	last_crate_player_result = ""
	_clear_pending_explosions()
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
	set_chamber_gravity(1.0)
	set_vacuum_mode(false)
	player.reset_for_playground(PLAYER_START_POS)
	set_pre_fight_power(pre_fight_power_enabled)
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
		_refresh_angle_label()
	if crate_label != null:
		crate_label.text = "电容箱 %d / %d" % [get_active_crate_count(), get_total_crate_count()]
	if arc_label != null:
		arc_label.text = "翻舱 %d · 短路 %d" % [rotation_count, arc_detonation_count]
	if boss_state_label != null:
		boss_state_label.text = boss.get_state_label()
	if retry_button != null and not boss.is_defeated:
		retry_button.text = "R 秒重打 (%d/%d)" % [boss.hp, boss.max_hp]


func _refresh_angle_label() -> void:
	if angle_label == null:
		return
	var env_tag: String = " · 真空" if chamber_in_vacuum else ""
	var g_tag: String = "" if is_equal_approx(chamber_gravity_ratio, 1.0) else " · %.2fg" % chamber_gravity_ratio
	var cd_tag: String = " · 翻舱冷却 %.1fs" % _switch_cd if _switch_cd > 0.0 else ""
	angle_label.text = "角度 %d°%s%s%s" % [int(roundf(chamber_angle_deg)), g_tag, env_tag, cd_tag]


func _show_toast(msg: String, accent: Color) -> void:
	if toast_label == null:
		return
	toast_label.text = msg
	toast_label.add_theme_color_override("font_color", accent)
	_toast_timer = 3.2
