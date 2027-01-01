extends Node3D

## A1「算筹翻盘柜 · 垂直四子棋 × 整厅重力 90°/180° 旋转连消」总控脚本（F9）
## 核心验证目标：
## 1. 7×6 透明琥珀算筹棋槽（每格 2.1m × 2.1m，总槽 14.7m × 12.6m），外围 22×22m 正方腔 + 1.5m 厚 SOLID(0) 承重墙
## 2. 严格遵守 D-18：大厅与棋盘顺滑旋转 0.90s（+90° / -90° / 180°），Camera3D 平滑拉远稳平，
##    世界重力 player.gravity_dir 始终锁定 (0, -1, 0) 朝屏幕正下方（绝不写坏 EevoPlayer！）
## 3. 棋子按新重力方向“哗啦啦！”滑落填底 → 自动检测横/竖/斜 4 连多米诺连消爆炸（12 HP + +4 HP/连！）
## 4. 色盲双编码（青白十字符圆珠 vs 朱砂六角铜珠）+ 3 连呼吸预警 + 满槽自动清最底行防死局
## 5. D-31/D-68：Boss 4 连仅发可跳/可弹反预警金波（绝不扣 Boss 血！）；D-40 零尖刺零深渊零压死；D-72 高位带护栏退门

const BOARD_COLS: int = 7
const BOARD_ROWS: int = 6
const CELL_SIZE: float = 2.1
const BOARD_WIDTH: float = BOARD_COLS * CELL_SIZE  # 14.7m
const BOARD_HEIGHT: float = BOARD_ROWS * CELL_SIZE # 12.6m

const PIECE_EMPTY: int = 0
const PIECE_PLAYER: int = 1
const PIECE_BOSS: int = 2

const HALL_HALF: float = 11.0
const FLIP_DURATION: float = 0.90
const GATE_COOLDOWN_SEC: float = 1.65
const MANUAL_G_COOLDOWN_SEC: float = 1.40
const BASE_MATCH_DAMAGE: int = 12
const EXTRA_CHAIN_DAMAGE: int = 4
const WAVE_DAMAGE_CAP: int = 36
const GATE_SLAM_BONUS_DAMAGE: int = 6

const CAM_NORMAL_Z: float = 33.5
const CAM_FLIP_Z: float = 42.0
const PLAYER_START_POS := Vector3(-4.2, -10.1, 0.0)
const BOSS_START_POS := Vector3(0.0, 8.25, 0.0)

# 3 个始终正立可打的黄铜翻盘闸（左 +90° / 右 -90° / 顶 180°）
const FLIP_GATE_SPECS: Array[Dictionary] = [
	{"name": "GateLeft", "pos": Vector3(-10.15, -6.5, 0.0), "deg": 90.0, "label": "+90°"},
	{"name": "GateRight", "pos": Vector3(10.15, -6.5, 0.0), "deg": -90.0, "label": "-90°"},
	{"name": "GateTop", "pos": Vector3(0.0, 9.65, 0.0), "deg": 180.0, "label": "180°"},
]

# 左右两侧陀螺稳平的黄铜踏步跳台（方便攀上顶轨直接抽 Boss 2 HP 或去高位退门！）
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

@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: BossConnect4 = $BossConnect4
@onready var camera: Camera3D = $Camera3D
@onready var audio_chime: AudioChime = $AudioChime
@onready var hall_light: DirectionalLight3D = $DirectionalLight3D
@onready var hall_pivot: Node3D = $HallPivot
@onready var board_root: Node3D = $HallPivot/BoardRoot
@onready var beads_root: Node3D = $HallPivot/BoardRoot/BeadsRoot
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
@onready var combo_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/ComboLabel
@onready var board_count_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BoardCountLabel
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var retry_button: Button = $HUD/TopRight/RetryButton
@onready var flash_overlay: ColorRect = $HUD/FlashOverlay

# 棋盘核心状态（局部固定 7×6 索引，旋转改变重力方向）
var board_angle_deg: float = 0.0
var is_rotating: bool = false
var rotation_count: int = 0
var player_match_count: int = 0
var boss_match_count: int = 0
var bottom_clear_count: int = 0
var last_cascade_summary: Dictionary = {}
var boss_waves_spawned: int = 0
var gates_triggered_count: int = 0

var _grid: Array = []          # [c][r] -> int (PIECE_EMPTY / PLAYER / BOSS)
var _piece_ids: Array = []     # [c][r] -> int (唯一珠子 ID)
var _next_piece_id: int = 1
var _bead_nodes: Dictionary = {} # piece_id -> Node3D
var _threat_cells: Dictionary = {} # "c,r" -> int (1 or 2，用于 3 连呼吸光圈提示)

# 旋转动画插值状态
var _rot_elapsed: float = 0.0
var _rot_start_rad: float = 0.0
var _rot_target_rad: float = 0.0
var _rot_deg_step: float = 0.0
var _rot_start_player_pos: Vector3 = Vector3.ZERO
var _rot_start_boss_pos: Vector3 = Vector3.ZERO
var _rot_pending_reason: String = ""

# 交互冷却与视觉引用
var _manual_g_cd: float = 0.0
var _gate_cd: float = 0.0
var _drop_cd: float = 0.0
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

var _gate_nodes: Array[Node3D] = []
var _gate_mats: Array[StandardMaterial3D] = []
var _oneway_platforms: Array[Dictionary] = []
var _top_rail_entry: Dictionary = {}
var _lane_highlight_mesh: MeshInstance3D = null
var _lane_highlight_mat: StandardMaterial3D = null
var _flip_arrows_root: Node3D = null
var _bg_gears: Array[Node3D] = []
var _amber_glass_mat: StandardMaterial3D = null
var _threat_rings: Dictionary = {} # "c,r" -> MeshInstance3D
var _base_light_color: Color = Color(1.0, 0.90, 0.72)

# 可复用棋子共享网格与材质（避免反复 new 消耗性能）
var _player_bead_mesh: CylinderMesh = null
var _player_cross_mesh: BoxMesh = null
var _boss_bead_mesh: CylinderMesh = null
var _player_bead_mat: StandardMaterial3D = null
var _player_gold_mat: StandardMaterial3D = null
var _boss_bead_mat: StandardMaterial3D = null
var _boss_ring_mat: StandardMaterial3D = null


func _ready() -> void:
	_sys_font = _create_cjk_font()
	_init_shared_bead_resources()
	_init_empty_grid()
	_build_board_frame_and_amber_hall()
	_build_gyro_platforms_and_top_rail()
	_build_flip_gates()
	_build_lane_highlight_and_flip_arrows()
	_build_hp_pips()
	_apply_cjk_font()

	if hall_light != null:
		_base_light_color = hall_light.light_color

	player.audio_chime = audio_chime
	player.flipper_override_active = false
	player.gravity_dir = Vector3(0.0, -1.0, 0.0) # 严守 D-18：屏幕下方永远是重力方向
	player.respawn_position = PLAYER_START_POS
	player.stats_changed.connect(_refresh_player_hud)
	player.state_feedback.connect(_show_toast)
	player.camera_shake_requested.connect(_on_camera_shake)
	player.hitstop_requested.connect(_on_hitstop)
	player.respawn_flash_requested.connect(_on_respawn_flash)

	boss.arena_ctrl = self
	boss.audio_chime = audio_chime
	boss.set_player_ref(player)
	boss.configure_board_layout(get_boss_track_y(), get_active_lane_count(), CELL_SIZE)
	boss.hp_changed.connect(_on_boss_hp_changed)
	boss.phase_changed.connect(_on_boss_phase_changed)
	boss.boss_feedback.connect(_show_toast)
	boss.request_drop_copper_bead.connect(_on_boss_drop_copper_bead)
	boss.request_dye_player_bead.connect(_on_boss_dye_player_bead)
	boss.request_board_flip.connect(_on_boss_request_flip)
	boss.request_gate_slam.connect(_on_boss_gate_slam)
	boss.camera_shake_requested.connect(_on_camera_shake)
	boss.hitstop_requested.connect(_on_hitstop)
	boss.defeated_signal.connect(_on_boss_defeated)

	if escape_zone != null:
		escape_zone.body_entered.connect(_on_escape_zone_entered)
	if retry_button != null:
		retry_button.pressed.connect(full_retry_reset)

	_seed_opening_board()
	_refresh_all_hud()
	_show_toast("琥珀算珠厅！X/J 投青珠或抽 Boss 2 伤 · G 手动翻盘 90° · B+LB 轰翻盘闸！", Color(1.0, 0.88, 0.42))


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	if player != null and is_instance_valid(player):
		player.set_physics_process(true)


func _init_shared_bead_resources() -> void:
	# 色盲双编码：玩家 = 青白瓷圆珠 + 金十字；Boss = 朱砂六角铜珠 + 暗铜圆环
	_player_bead_mesh = CylinderMesh.new()
	_player_bead_mesh.top_radius = 0.78
	_player_bead_mesh.bottom_radius = 0.78
	_player_bead_mesh.height = 0.34
	_player_bead_mesh.radial_segments = 28

	_player_cross_mesh = BoxMesh.new()
	_player_cross_mesh.size = Vector3(0.92, 0.18, 0.42)

	_boss_bead_mesh = CylinderMesh.new()
	_boss_bead_mesh.top_radius = 0.80
	_boss_bead_mesh.bottom_radius = 0.80
	_boss_bead_mesh.height = 0.36
	_boss_bead_mesh.radial_segments = 6

	_player_bead_mat = StandardMaterial3D.new()
	_player_bead_mat.albedo_color = Color(0.56, 0.96, 0.94)
	_player_bead_mat.roughness = 0.22
	_player_bead_mat.metallic = 0.18
	_player_bead_mat.emission_enabled = true
	_player_bead_mat.emission = Color(0.32, 0.92, 0.90)
	_player_bead_mat.emission_energy_multiplier = 0.65

	_player_gold_mat = StandardMaterial3D.new()
	_player_gold_mat.albedo_color = Color(1.0, 0.88, 0.38)
	_player_gold_mat.metallic = 0.85
	_player_gold_mat.roughness = 0.22
	_player_gold_mat.emission_enabled = true
	_player_gold_mat.emission = Color(1.0, 0.82, 0.28)
	_player_gold_mat.emission_energy_multiplier = 0.85

	_boss_bead_mat = StandardMaterial3D.new()
	_boss_bead_mat.albedo_color = Color(0.86, 0.28, 0.14)
	_boss_bead_mat.roughness = 0.32
	_boss_bead_mat.metallic = 0.56
	_boss_bead_mat.emission_enabled = true
	_boss_bead_mat.emission = Color(0.98, 0.34, 0.14)
	_boss_bead_mat.emission_energy_multiplier = 0.45

	_boss_ring_mat = StandardMaterial3D.new()
	_boss_ring_mat.albedo_color = Color(0.30, 0.12, 0.06)
	_boss_ring_mat.roughness = 0.55


func _init_empty_grid() -> void:
	_grid.clear()
	_piece_ids.clear()
	for _c in range(BOARD_COLS):
		var col_vals: Array[int] = []
		var col_ids: Array[int] = []
		for _r in range(BOARD_ROWS):
			col_vals.append(PIECE_EMPTY)
			col_ids.append(0)
		_grid.append(col_vals)
		_piece_ids.append(col_ids)


## 开局摆好 6 颗诱饵珠（零预设 4 连，让玩家第一眼看懂青/红双珠并立刻想翻盘连消！）
func _seed_opening_board() -> void:
	set_cell(1, 0, PIECE_PLAYER)
	set_cell(2, 0, PIECE_PLAYER)
	set_cell(4, 0, PIECE_PLAYER)
	set_cell(3, 0, PIECE_BOSS)
	set_cell(3, 1, PIECE_BOSS)
	set_cell(2, 1, PIECE_BOSS)
	_refresh_threat_halos()


func _build_board_frame_and_amber_hall() -> void:
	if board_root == null:
		return
	# 1. 琥珀透明玻璃背板
	var glass := MeshInstance3D.new()
	glass.name = "AmberGlassBack"
	var gbox := BoxMesh.new()
	gbox.size = Vector3(BOARD_WIDTH + 0.25, BOARD_HEIGHT + 0.25, 0.22)
	glass.mesh = gbox
	glass.position = Vector3(0.0, 0.0, -0.45)
	_amber_glass_mat = StandardMaterial3D.new()
	_amber_glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_amber_glass_mat.albedo_color = Color(0.88, 0.62, 0.24, 0.24)
	_amber_glass_mat.roughness = 0.14
	_amber_glass_mat.emission_enabled = true
	_amber_glass_mat.emission = Color(0.92, 0.64, 0.20)
	_amber_glass_mat.emission_energy_multiplier = 0.22
	glass.set_surface_override_material(0, _amber_glass_mat)
	board_root.add_child(glass)

	# 2. 胡桃木与黄铜外框 + 7×6 网格分隔算杆
	var walnut_mat := StandardMaterial3D.new()
	walnut_mat.albedo_color = Color(0.32, 0.18, 0.09)
	walnut_mat.roughness = 0.62
	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.88, 0.68, 0.28)
	brass_mat.metallic = 0.80
	brass_mat.roughness = 0.26

	var hw: float = BOARD_WIDTH * 0.5
	var hh: float = BOARD_HEIGHT * 0.5
	var borders: Array[Dictionary] = [
		{"pos": Vector3(0.0, -hh - 0.22, -0.15), "size": Vector3(BOARD_WIDTH + 0.88, 0.44, 0.72)},
		{"pos": Vector3(0.0, hh + 0.22, -0.15), "size": Vector3(BOARD_WIDTH + 0.88, 0.44, 0.72)},
		{"pos": Vector3(-hw - 0.22, 0.0, -0.15), "size": Vector3(0.44, BOARD_HEIGHT + 0.88, 0.72)},
		{"pos": Vector3(hw + 0.22, 0.0, -0.15), "size": Vector3(0.44, BOARD_HEIGHT + 0.88, 0.72)},
	]
	for b in borders:
		var m := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = b["size"] as Vector3
		m.mesh = bx
		m.position = b["pos"] as Vector3
		m.set_surface_override_material(0, walnut_mat)
		board_root.add_child(m)

	# 竖向分隔黄铜杆（8 条）
	var v_rod := CylinderMesh.new()
	v_rod.top_radius = 0.055
	v_rod.bottom_radius = 0.055
	v_rod.height = BOARD_HEIGHT
	for c in range(BOARD_COLS + 1):
		var rx: float = -hw + float(c) * CELL_SIZE
		var rod := MeshInstance3D.new()
		rod.mesh = v_rod
		rod.position = Vector3(rx, 0.0, -0.12)
		rod.set_surface_override_material(0, brass_mat)
		board_root.add_child(rod)

	# 横向分隔黄铜杆（7 条）
	var h_rod := CylinderMesh.new()
	h_rod.top_radius = 0.055
	h_rod.bottom_radius = 0.055
	h_rod.height = BOARD_WIDTH
	for r in range(BOARD_ROWS + 1):
		var ry: float = -hh + float(r) * CELL_SIZE
		var rod := MeshInstance3D.new()
		rod.mesh = h_rod
		rod.rotation.z = PI * 0.5
		rod.position = Vector3(0.0, ry, -0.12)
		rod.set_surface_override_material(0, brass_mat)
		board_root.add_child(rod)

	# 4 个黄铜包角铆钉 + 每格微弱圆环槽位（清晰读出 7×6 布局）
	var slot_ring := TorusMesh.new()
	slot_ring.inner_radius = 0.80
	slot_ring.outer_radius = 0.88
	slot_ring.rings = 24
	slot_ring.ring_segments = 6
	var slot_mat := StandardMaterial3D.new()
	slot_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	slot_mat.albedo_color = Color(0.95, 0.78, 0.36, 0.24)
	for c in range(BOARD_COLS):
		for r in range(BOARD_ROWS):
			var ring := MeshInstance3D.new()
			ring.mesh = slot_ring
			ring.rotation.x = PI * 0.5
			ring.position = cell_to_local_pos(c, r) + Vector3(0.0, 0.0, -0.32)
			ring.set_surface_override_material(0, slot_mat)
			board_root.add_child(ring)

	# 3. 远景旋转古铜齿轮 & 斜射暖阳光束（G+E 温暖质感！）
	var bg_root := Node3D.new()
	bg_root.name = "HallClockworkDecor"
	bg_root.position = Vector3(0.0, 0.0, -5.5)
	hall_pivot.add_child(bg_root)

	var gear_mat := StandardMaterial3D.new()
	gear_mat.albedo_color = Color(0.46, 0.31, 0.14)
	gear_mat.metallic = 0.65
	gear_mat.roughness = 0.42
	var gear_specs: Array[Dictionary] = [
		{"pos": Vector3(-8.5, 7.2, -1.0), "r": 4.2},
		{"pos": Vector3(9.0, -7.0, -1.4), "r": 4.8},
		{"pos": Vector3(8.2, 6.8, -1.8), "r": 3.4},
		{"pos": Vector3(-8.0, -6.5, -1.6), "r": 3.6},
	]
	_bg_gears.clear()
	for gs in gear_specs:
		var g := Node3D.new()
		g.position = gs["pos"] as Vector3
		var radius: float = float(gs["r"])
		var rim := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = radius * 0.78
		t.outer_radius = radius
		t.rings = 24
		t.ring_segments = 8
		rim.mesh = t
		rim.rotation.x = PI * 0.5
		rim.set_surface_override_material(0, gear_mat)
		g.add_child(rim)
		for k in range(6):
			var spoke := MeshInstance3D.new()
			var sb := BoxMesh.new()
			sb.size = Vector3(radius * 1.85, 0.32, 0.25)
			spoke.mesh = sb
			spoke.rotation.z = float(k) * PI / 3.0
			spoke.set_surface_override_material(0, gear_mat)
			g.add_child(spoke)
		bg_root.add_child(g)
		_bg_gears.append(g)

	# 暖阳斜射光束（纯透明渐变光片）
	var beam_mat := StandardMaterial3D.new()
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.albedo_color = Color(1.0, 0.84, 0.42, 0.08)
	for i in range(3):
		var beam := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = Vector3(3.2, 26.0, 0.05)
		beam.mesh = bb
		beam.position = Vector3(-6.0 + float(i) * 6.0, 0.0, -3.4)
		beam.rotation.z = deg_to_rad(-18.0)
		beam.set_surface_override_material(0, beam_mat)
		hall_pivot.add_child(beam)


## 构建陀螺稳平的左右踏步平台 + 可穿行顶轨（始终水平正立，随角度自动调高顶轨！）
func _build_gyro_platforms_and_top_rail() -> void:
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
		var w: float = float(spec["w"])
		var entry: Dictionary = _make_oneway_platform(plat_root, "StepPlat_%d" % i, pos, Vector3(w, 0.24, 2.2), mat)
		_oneway_platforms.append(entry)

	_top_rail_entry = _make_oneway_platform(plat_root, "TopWalkRail", Vector3(0.0, get_board_half_vertical_span() + 0.55, 0.0), Vector3(13.6, 0.26, 2.2), mat)
	_oneway_platforms.append(_top_rail_entry)


func _make_oneway_platform(parent: Node3D, node_name: String, pos: Vector3, sz: Vector3, mat: Material) -> Dictionary:
	var body := StaticBody3D.new()
	body.name = node_name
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
	parent.add_child(body)
	return {"body": body, "col": col, "top_y": pos.y + sz.y * 0.5}


## 构建 3 个醒目的黄铜翻盘闸（左 +90° / 右 -90° / 顶 180°）
func _build_flip_gates() -> void:
	var gate_root := Node3D.new()
	gate_root.name = "BrassFlipGates"
	add_child(gate_root)
	_gate_nodes.clear()
	_gate_mats.clear()

	var torus_mesh := TorusMesh.new()
	torus_mesh.inner_radius = 0.62
	torus_mesh.outer_radius = 0.88
	torus_mesh.rings = 24
	torus_mesh.ring_segments = 10

	var plate_mesh := BoxMesh.new()
	plate_mesh.size = Vector3(1.15, 1.15, 0.26)

	for i in range(FLIP_GATE_SPECS.size()):
		var spec: Dictionary = FLIP_GATE_SPECS[i]
		var n := Node3D.new()
		n.name = String(spec["name"])
		n.position = spec["pos"] as Vector3
		gate_root.add_child(n)

		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.95, 0.72, 0.24)
		mat.metallic = 0.82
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
		lbl.text = "翻盘闸\n" + String(spec["label"])
		lbl.font_size = 34
		lbl.pixel_size = 0.011
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.outline_size = 6
		lbl.outline_modulate = Color(0.08, 0.05, 0.02, 0.95)
		lbl.modulate = Color(1.0, 0.92, 0.44)
		lbl.position = Vector3(0.0, 1.35, 0.35)
		if _sys_font != null:
			lbl.font = _sys_font
		n.add_child(lbl)

		_gate_nodes.append(n)
		_gate_mats.append(mat)


func _build_lane_highlight_and_flip_arrows() -> void:
	_lane_highlight_mesh = MeshInstance3D.new()
	_lane_highlight_mesh.name = "ActiveLaneHighlight"
	var bx := BoxMesh.new()
	bx.size = Vector3(CELL_SIZE - 0.14, 15.2, 0.08)
	_lane_highlight_mesh.mesh = bx
	_lane_highlight_mesh.position = Vector3(0.0, 0.0, 0.12)
	_lane_highlight_mat = StandardMaterial3D.new()
	_lane_highlight_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_lane_highlight_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_lane_highlight_mat.albedo_color = Color(0.45, 0.96, 0.92, 0.13)
	_lane_highlight_mesh.set_surface_override_material(0, _lane_highlight_mat)
	add_child(_lane_highlight_mesh)

	# 翻盘时周围亮起巨型金色旋转方向指示箭环
	_flip_arrows_root = Node3D.new()
	_flip_arrows_root.name = "FlipArrowsRing"
	_flip_arrows_root.visible = false
	add_child(_flip_arrows_root)
	var arrow_mat := StandardMaterial3D.new()
	arrow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	arrow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	arrow_mat.albedo_color = Color(1.0, 0.88, 0.30, 0.88)
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 10.2
	ring_mesh.outer_radius = 10.65
	ring_mesh.rings = 48
	ring_mesh.ring_segments = 8
	var ring := MeshInstance3D.new()
	ring.mesh = ring_mesh
	ring.rotation.x = PI * 0.5
	ring.set_surface_override_material(0, arrow_mat)
	_flip_arrows_root.add_child(ring)

	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.0
	cone_mesh.bottom_radius = 0.65
	cone_mesh.height = 1.65
	for i in range(4):
		var a: float = float(i) * PI * 0.5
		var arrow := MeshInstance3D.new()
		arrow.mesh = cone_mesh
		arrow.position = Vector3(cos(a) * 10.42, sin(a) * 10.42, 0.4)
		arrow.rotation.z = a
		arrow.set_surface_override_material(0, arrow_mat)
		_flip_arrows_root.add_child(arrow)


# ── 核心棋盘坐标与重力映射 ──

func cell_to_local_pos(c: int, r: int) -> Vector3:
	var x: float = (float(c) - float(BOARD_COLS - 1) * 0.5) * CELL_SIZE
	var y: float = (float(r) - float(BOARD_ROWS - 1) * 0.5) * CELL_SIZE
	return Vector3(x, y, -0.05)


## 返回当前棋盘局部坐标系里的离散重力步进方向（保证屏幕永远朝正下方 D-18！）
func get_board_gravity_local() -> Vector2i:
	var snapped: int = posmod(int(roundf(board_angle_deg / 90.0)) * 90, 360)
	match snapped:
		90:
			return Vector2i(-1, 0) # HallPivot 转 +90°(CCW)：局部 -X 朝世界正下
		180:
			return Vector2i(0, 1)  # HallPivot 转 180°：局部 +Y 朝世界正下
		270:
			return Vector2i(1, 0)  # HallPivot 转 -90°(CW)：局部 +X 朝世界正下
		_:
			return Vector2i(0, -1) # 0°：局部 -Y 朝世界正下


func get_active_lane_count() -> int:
	var g: Vector2i = get_board_gravity_local()
	return BOARD_COLS if g.y != 0 else BOARD_ROWS


func get_board_half_vertical_span() -> float:
	var g: Vector2i = get_board_gravity_local()
	return BOARD_HEIGHT * 0.5 if g.y != 0 else BOARD_WIDTH * 0.5


func get_boss_track_y() -> float:
	return get_board_half_vertical_span() + 1.95


## 将屏幕从左到右的逻辑列索引 [0..lanes-1] 映射为当前角度下的 (起始落入格, 重力步进方向)
func _lane_to_bottom_and_step(lane_idx: int) -> Dictionary:
	var g: Vector2i = get_board_gravity_local()
	var lanes: int = get_active_lane_count()
	var idx: int = clampi(lane_idx, 0, lanes - 1)
	if g == Vector2i(0, -1): # 0°：c=0 左 → c=6 右，底 r=0
		return {"bottom": Vector2i(idx, 0), "step_up": Vector2i(0, 1), "len": BOARD_ROWS}
	elif g == Vector2i(0, 1): # 180°：c=6 左 → c=0 右，底 r=5
		return {"bottom": Vector2i(BOARD_COLS - 1 - idx, BOARD_ROWS - 1), "step_up": Vector2i(0, -1), "len": BOARD_ROWS}
	elif g == Vector2i(-1, 0): # 90° CCW：r=5 左 → r=0 右，底 c=0
		return {"bottom": Vector2i(0, BOARD_ROWS - 1 - idx), "step_up": Vector2i(1, 0), "len": BOARD_COLS}
	else: # 270° CW：r=0 左 → r=5 右，底 c=6
		return {"bottom": Vector2i(BOARD_COLS - 1, idx), "step_up": Vector2i(-1, 0), "len": BOARD_COLS}


func world_x_to_active_lane(wx: float) -> int:
	var lanes: int = get_active_lane_count()
	var raw: int = int(roundf(wx / CELL_SIZE + float(lanes - 1) * 0.5))
	return clampi(raw, 0, lanes - 1)


func get_cell(c: int, r: int) -> int:
	if c < 0 or c >= BOARD_COLS or r < 0 or r >= BOARD_ROWS:
		return PIECE_EMPTY
	return int(_grid[c][r])


func get_piece_count() -> int:
	var total: int = 0
	for c in range(BOARD_COLS):
		for r in range(BOARD_ROWS):
			if int(_grid[c][r]) != PIECE_EMPTY:
				total += 1
	return total


func is_board_full() -> bool:
	return get_piece_count() >= BOARD_COLS * BOARD_ROWS


## 直接在指定网格坐标放入或清空算珠（测试与初始化共用）
func set_cell(c: int, r: int, piece_kind: int) -> void:
	if c < 0 or c >= BOARD_COLS or r < 0 or r >= BOARD_ROWS:
		return
	var old_id: int = int(_piece_ids[c][r])
	if old_id != 0:
		_remove_bead_visual(old_id)
		_piece_ids[c][r] = 0
	_grid[c][r] = piece_kind
	if piece_kind != PIECE_EMPTY:
		var new_id: int = _next_piece_id
		_next_piece_id += 1
		_piece_ids[c][r] = new_id
		var bead: Node3D = _create_bead_visual(piece_kind)
		bead.position = cell_to_local_pos(c, r)
		beads_root.add_child(bead)
		_bead_nodes[new_id] = bead


func clear_board() -> void:
	for k in _bead_nodes.keys():
		var n := _bead_nodes[k] as Node3D
		if n != null and is_instance_valid(n):
			n.queue_free()
	_bead_nodes.clear()
	_clear_threat_halos()
	_init_empty_grid()


## ── 核心落子、清底防死局、重力重排与多米诺 4 连连消 ──

func drop_piece(lane_idx: int, piece_kind: int, from_player: bool = true) -> Dictionary:
	if is_board_full():
		clear_bottom_lane()

	var mapping: Dictionary = _lane_to_bottom_and_step(lane_idx)
	var bottom: Vector2i = mapping["bottom"] as Vector2i
	var step_up: Vector2i = mapping["step_up"] as Vector2i
	var lane_len: int = int(mapping["len"])

	var target := Vector2i(-1, -1)
	for k in range(lane_len):
		var p: Vector2i = bottom + step_up * k
		if int(_grid[p.x][p.y]) == PIECE_EMPTY:
			target = p
			break

	# 若该列已满，自动清最底整行防死局，再重新寻找空位！
	if target.x == -1:
		clear_bottom_lane()
		for k in range(lane_len):
			var p2: Vector2i = bottom + step_up * k
			if int(_grid[p2.x][p2.y]) == PIECE_EMPTY:
				target = p2
				break

	if target.x == -1:
		return {"ok": false}

	var new_id: int = _next_piece_id
	_next_piece_id += 1
	_grid[target.x][target.y] = piece_kind
	_piece_ids[target.x][target.y] = new_id

	var bead: Node3D = _create_bead_visual(piece_kind)
	var end_pos: Vector3 = cell_to_local_pos(target.x, target.y)
	var start_cell: Vector2i = bottom + step_up * lane_len
	bead.position = cell_to_local_pos(start_cell.x, start_cell.y)
	beads_root.add_child(bead)
	_bead_nodes[new_id] = bead
	_animate_bead_move(bead, end_pos, 0.18 + float(lane_len) * 0.015)

	if audio_chime != null:
		if from_player:
			audio_chime.play_orb_pickup()
		else:
			audio_chime.play_wobble_creak()

	var summary: Dictionary = resolve_gravity_and_matches(false)
	summary["ok"] = true
	summary["cell"] = target
	summary["lane"] = lane_idx
	if is_board_full():
		clear_bottom_lane()
	_refresh_boss_meta_hud()
	return summary


## 清空当前重力方向的“最底一整行/列”，防止棋槽彻底塞满形成死局！
func clear_bottom_lane() -> int:
	var g: Vector2i = get_board_gravity_local()
	var cleared: int = 0
	if g == Vector2i(0, -1):
		for c in range(BOARD_COLS):
			if int(_grid[c][0]) != PIECE_EMPTY:
				_explode_cell(c, 0, Color(1.0, 0.84, 0.42))
				cleared += 1
	elif g == Vector2i(0, 1):
		for c in range(BOARD_COLS):
			if int(_grid[c][BOARD_ROWS - 1]) != PIECE_EMPTY:
				_explode_cell(c, BOARD_ROWS - 1, Color(1.0, 0.84, 0.42))
				cleared += 1
	elif g == Vector2i(-1, 0):
		for r in range(BOARD_ROWS):
			if int(_grid[0][r]) != PIECE_EMPTY:
				_explode_cell(0, r, Color(1.0, 0.84, 0.42))
				cleared += 1
	else:
		for r in range(BOARD_ROWS):
			if int(_grid[BOARD_COLS - 1][r]) != PIECE_EMPTY:
				_explode_cell(BOARD_COLS - 1, r, Color(1.0, 0.84, 0.42))
				cleared += 1

	bottom_clear_count += 1
	_settle_pieces_under_gravity(0.22)
	if audio_chime != null:
		audio_chime.play_brittle_shatter()
	_show_toast("满槽泄珠！自动清空最底一整排防死局！", Color(1.0, 0.84, 0.36))
	return cleared


## 按当前局部重力把所有悬空算珠紧凑滑落填底，并返回移动颗数
func _settle_pieces_under_gravity(anim_dur: float = 0.28) -> int:
	var lanes: int = get_active_lane_count()
	var moved: int = 0
	for lane_idx in range(lanes):
		var mapping: Dictionary = _lane_to_bottom_and_step(lane_idx)
		var bottom: Vector2i = mapping["bottom"] as Vector2i
		var step_up: Vector2i = mapping["step_up"] as Vector2i
		var lane_len: int = int(mapping["len"])

		var survivors: Array[Dictionary] = []
		for k in range(lane_len):
			var p: Vector2i = bottom + step_up * k
			var kind: int = int(_grid[p.x][p.y])
			if kind != PIECE_EMPTY:
				survivors.append({"kind": kind, "id": int(_piece_ids[p.x][p.y]), "from": p})
			_grid[p.x][p.y] = PIECE_EMPTY
			_piece_ids[p.x][p.y] = 0

		for idx in range(survivors.size()):
			var dest: Vector2i = bottom + step_up * idx
			var s: Dictionary = survivors[idx]
			_grid[dest.x][dest.y] = int(s["kind"])
			_piece_ids[dest.x][dest.y] = int(s["id"])
			if dest != (s["from"] as Vector2i):
				moved += 1
				var bead := _bead_nodes.get(int(s["id"])) as Node3D
				if bead != null and is_instance_valid(bead):
					var dist_cells: float = float((dest - (s["from"] as Vector2i)).length())
					var dur: float = clampf(anim_dur + dist_cells * 0.04, 0.14, 0.52)
					_animate_bead_move(bead, cell_to_local_pos(dest.x, dest.y), dur)

	if moved > 0 and audio_chime != null:
		# “哗啦啦！”逐级木珠落槽清脆声
		for i in range(mini(moved, 4)):
			audio_chime.play_bumper_pentatonic(i)
	return moved


## 检查横/竖/斜（/ 与 \）所有 >=4 连成一线的位置并去重返回
func check_all_four_in_a_row(piece_kind: int) -> Dictionary:
	var dirs: Array[Vector2i] = [
		Vector2i(1, 0),
		Vector2i(0, 1),
		Vector2i(1, 1),
		Vector2i(1, -1),
	]
	var cells_map: Dictionary = {}
	var line_count: int = 0
	for c in range(BOARD_COLS):
		for r in range(BOARD_ROWS):
			if int(_grid[c][r]) != piece_kind:
				continue
			for d in dirs:
				# 只在一条连续线的起点统计一次，避免 5 连被重复计为 2 条
				var prev := Vector2i(c - d.x, r - d.y)
				if prev.x >= 0 and prev.x < BOARD_COLS and prev.y >= 0 and prev.y < BOARD_ROWS:
					if int(_grid[prev.x][prev.y]) == piece_kind:
						continue
				var run: Array[Vector2i] = []
				var cur := Vector2i(c, r)
				while cur.x >= 0 and cur.x < BOARD_COLS and cur.y >= 0 and cur.y < BOARD_ROWS and int(_grid[cur.x][cur.y]) == piece_kind:
					run.append(cur)
					cur += d
				if run.size() >= 4:
					line_count += 1
					for p in run:
						cells_map["%d,%d" % [p.x, p.y]] = p
	var matched_cells: Array[Vector2i] = []
	for k in cells_map.keys():
		matched_cells.append(cells_map[k] as Vector2i)
	return {"cells": matched_cells, "line_count": line_count}


## 执行重力滑落 + 无限多米诺连消循环（直到盘面再无任何 4 连！）
func resolve_gravity_and_matches(from_rotation: bool = false) -> Dictionary:
	var moved_initial: int = _settle_pieces_under_gravity(0.30 if from_rotation else 0.16)
	var chain_step: int = 0
	var total_lines: int = 0
	var total_damage: int = 0
	var boss_waves_this_wave: int = 0
	var guard: int = 0

	while guard < 12:
		guard += 1
		var p_match: Dictionary = check_all_four_in_a_row(PIECE_PLAYER)
		var b_match: Dictionary = check_all_four_in_a_row(PIECE_BOSS)
		var p_cells: Array[Vector2i] = p_match["cells"]
		var b_cells: Array[Vector2i] = b_match["cells"]
		if p_cells.is_empty() and b_cells.is_empty():
			break

		if not p_cells.is_empty():
			chain_step += 1
			player_match_count += 1
			var lines_now: int = int(p_match["line_count"])
			total_lines += lines_now
			for p in p_cells:
				_explode_cell(p.x, p.y, Color(0.45, 0.98, 0.96))

			# 伤害公式：单线首消 12 HP；同时多线或旋转引发多米诺每连 +4 HP！
			var raw_dmg: int = BASE_MATCH_DAMAGE + (lines_now - 1) * EXTRA_CHAIN_DAMAGE + (chain_step - 1) * EXTRA_CHAIN_DAMAGE
			var remaining_cap: int = maxi(0, WAVE_DAMAGE_CAP - total_damage)
			var dealt: int = mini(raw_dmg, remaining_cap)
			total_damage += dealt

			if boss != null and not boss.is_defeated and dealt > 0:
				boss.take_damage(dealt, Vector3.UP, true, true, &"connect4_match")
			# 炸消回蓝 + +1 爆槽！
			if player != null:
				player._refill_normal_energy(player.max_normal_energy if chain_step >= 2 else 45.0)
				player.gain_overcharge(1)
			if audio_chime != null:
				audio_chime.play_jackpot_chime()
				audio_chime.play_bumper_pentatonic(chain_step + 2)
			_on_camera_shake(0.32 + float(chain_step) * 0.08, 0.24)
			_on_hitstop(0.05)

		if not b_cells.is_empty():
			# D-31 / D-68：Boss 连成 4 颗赤珠绝不扣 Boss 血，只清珠并发一道好躲的预警金波！
			boss_match_count += 1
			boss_waves_this_wave += 1
			for p in b_cells:
				_explode_cell(p.x, p.y, Color(1.0, 0.56, 0.22))
			_spawn_boss_warning_wave()

		_settle_pieces_under_gravity(0.24)

	_refresh_threat_halos()
	last_cascade_summary = {
		"moved": moved_initial,
		"chains": chain_step,
		"lines": total_lines,
		"total_damage": total_damage,
		"boss_waves": boss_waves_this_wave,
		"from_rotation": from_rotation,
	}

	if chain_step > 0:
		if from_rotation or chain_step >= 2:
			_show_toast("翻盘多米诺 ×%d 连消！狂轰算筹柜 -%d HP · 满蓝+爆槽！" % [chain_step, total_damage], Color(0.42, 0.98, 0.96))
		else:
			_show_toast("青白四连炸消！-%d HP · +45 蓝 · +1 爆槽！" % total_damage, Color(0.42, 0.98, 0.96))
	elif boss_waves_this_wave > 0:
		_show_toast("Boss 四连！发出预警金波（跳 A 或轻 LB 弹反！）", Color(1.0, 0.78, 0.24))

	_refresh_boss_meta_hud()
	return last_cascade_summary


## ── D-18：平滑旋转整座大厅与棋盘（+90° / -90° / 180°） ──

func rotate_board(deg_step: float, instant: bool = false, reason: String = "gate") -> bool:
	if is_rotating:
		return false
	if player != null and player.has_swallowed_projectile and not instant:
		return false
	var step_snapped: float = roundf(deg_step / 90.0) * 90.0
	if absf(step_snapped) < 1.0:
		return false

	_rot_deg_step = step_snapped
	_rot_pending_reason = reason

	if instant:
		board_angle_deg = fmod(board_angle_deg + step_snapped, 360.0)
		if board_angle_deg < 0.0:
			board_angle_deg += 360.0
		hall_pivot.rotation.z = deg_to_rad(board_angle_deg)
		player.gravity_dir = Vector3(0.0, -1.0, 0.0) # D-18 铁律
		camera.rotation.z = 0.0
		rotation_count += 1
		_update_top_rail_height()
		boss.configure_board_layout(get_boss_track_y(), get_active_lane_count(), CELL_SIZE)
		resolve_gravity_and_matches(true)
		_refresh_boss_meta_hud()
		return true

	is_rotating = true
	_rot_elapsed = 0.0
	_rot_start_rad = hall_pivot.rotation.z
	_rot_target_rad = _rot_start_rad + deg_to_rad(step_snapped)
	_rot_start_player_pos = player.global_position
	_rot_start_boss_pos = boss.global_position
	player.velocity = Vector3.ZERO
	player.set_physics_process(false) # 转厅期间磁槽保护主角，绝不被转墙挤飞压死（D-40）！
	if _flip_arrows_root != null:
		_flip_arrows_root.visible = true
	if audio_chime != null:
		audio_chime.play_brass_band_snap()
		audio_chime.play_heavy_clash_boom()
	_show_toast("嘎哒——轰！整厅重力旋转 %+.0f°！（屏幕下方始终为重力 D-18）" % step_snapped, Color(1.0, 0.84, 0.28))
	return true


func _tick_board_rotation(delta: float) -> void:
	_rot_elapsed += delta
	var t: float = clampf(_rot_elapsed / FLIP_DURATION, 0.0, 1.0)
	# 平滑 S 曲线缓入缓出（防眩晕）
	var s: float = t * t * (3.0 - 2.0 * t)
	var cur_rad: float = lerpf(_rot_start_rad, _rot_target_rad, s)
	var delta_rad: float = cur_rad - _rot_start_rad
	hall_pivot.rotation.z = cur_rad

	# 主角踩在磁槽里同步安全旋转，绝不穿墙也不压死（D-40）
	var rotated_p: Vector3 = _rot_start_player_pos.rotated(Vector3.BACK, delta_rad)
	player.global_position = Vector3(
		clampf(rotated_p.x, -10.1, 10.1),
		clampf(rotated_p.y, -10.0, 10.0),
		0.0
	)
	player._invuln_timer = maxf(player._invuln_timer, 0.45)

	# 镜头同步拉远包住旋转四角 + 轻微动态迎合倾角后回正（D-18 落定屏幕下方=重力！）
	var zoom_wave: float = sin(t * PI)
	camera.position.z = lerpf(CAM_NORMAL_Z, CAM_FLIP_Z, zoom_wave)
	camera.rotation.z = sin(t * TAU) * deg_to_rad(3.8) * signf(_rot_deg_step)
	if _flip_arrows_root != null:
		_flip_arrows_root.rotation.z = cur_rad * 1.5

	if t >= 1.0:
		is_rotating = false
		board_angle_deg = fmod(board_angle_deg + _rot_deg_step, 360.0)
		if board_angle_deg < 0.0:
			board_angle_deg += 360.0
		hall_pivot.rotation.z = deg_to_rad(board_angle_deg)
		camera.position.z = CAM_NORMAL_Z
		camera.rotation.z = 0.0
		player.gravity_dir = Vector3(0.0, -1.0, 0.0)
		player.set_physics_process(true)
		player.velocity = Vector3.ZERO
		if _flip_arrows_root != null:
			_flip_arrows_root.visible = false
		rotation_count += 1
		_update_top_rail_height()
		boss.configure_board_layout(get_boss_track_y(), get_active_lane_count(), CELL_SIZE)
		resolve_gravity_and_matches(true)
		_refresh_boss_meta_hud()


func _update_top_rail_height() -> void:
	if _top_rail_entry.is_empty():
		return
	var new_y: float = get_board_half_vertical_span() + 0.55
	var body := _top_rail_entry["body"] as StaticBody3D
	body.position.y = new_y
	_top_rail_entry["top_y"] = new_y + 0.13


## 触发第 gate_idx 号黄铜翻盘闸（0=左+90°, 1=右-90°, 2=顶180°）
func trigger_flip_gate(gate_idx: int) -> bool:
	if is_rotating or _gate_cd > 0.0:
		return false
	if gate_idx < 0 or gate_idx >= FLIP_GATE_SPECS.size():
		return false
	var spec: Dictionary = FLIP_GATE_SPECS[gate_idx]
	_gate_cd = GATE_COOLDOWN_SEC
	gates_triggered_count += 1
	_pulse_gate(gate_idx)
	return rotate_board(float(spec["deg"]), false, "gate")


func _pulse_gate(idx: int) -> void:
	if idx < 0 or idx >= _gate_nodes.size():
		return
	var n: Node3D = _gate_nodes[idx]
	var tw := create_tween()
	tw.tween_property(n, "scale", Vector3(1.38, 1.38, 1.38), 0.08)
	tw.tween_property(n, "scale", Vector3.ONE, 0.24)
	if idx < _gate_mats.size():
		_gate_mats[idx].emission_energy_multiplier = 3.2


## ── Boss 信号联动 ──

func _on_boss_drop_copper_bead(lane_idx: int) -> void:
	if is_rotating or boss.is_defeated:
		return
	drop_piece(lane_idx, PIECE_BOSS, false)


func _on_boss_dye_player_bead(preferred_lane: int) -> void:
	dye_and_drop_player_bead(preferred_lane)


## 轻 LB 弹反赤珠染青 → 立即向玩家当前列投入一颗青白算珠！
func dye_and_drop_player_bead(preferred_lane: int = -1) -> int:
	var lane: int = preferred_lane
	if lane < 0 or lane >= get_active_lane_count():
		lane = world_x_to_active_lane(player.global_position.x)
	drop_piece(lane, PIECE_PLAYER, true)
	return lane


func _on_boss_request_flip(deg_step: float, reason: String) -> void:
	if not is_rotating:
		rotate_board(deg_step, false, reason)


## B+LB 把 Boss 轰飞撞响左右翻盘闸：额外 +6 HP 撞闸伤并立刻触发 90° 大翻盘！
func _on_boss_gate_slam(dir_x: float) -> void:
	var gate_idx: int = 1 if dir_x >= 0.0 else 0
	if audio_chime != null:
		audio_chime.play_beetle_ear_slam()
	_on_camera_shake(0.45, 0.28)
	boss.take_damage(GATE_SLAM_BONUS_DAMAGE, Vector3(-dir_x, 0.3, 0.0), true, true, &"connect4_gate_slam")
	_pulse_gate(gate_idx)
	gates_triggered_count += 1
	var deg: float = float(FLIP_GATE_SPECS[gate_idx]["deg"])
	if not is_rotating:
		rotate_board(deg, false, "heavy_gate_slam")


## 智能挑列：优先凑 Boss 3 连 → 其次封堵玩家 3 连 → 最后随机
func pick_smart_boss_lane() -> int:
	var lanes: int = get_active_lane_count()
	for target_kind in [PIECE_BOSS, PIECE_PLAYER]:
		for l in range(lanes):
			var empty_cell: Vector2i = _peek_drop_cell(l)
			if empty_cell.x == -1:
				continue
			_grid[empty_cell.x][empty_cell.y] = target_kind
			var hit: bool = int(check_all_four_in_a_row(target_kind)["line_count"]) > 0
			_grid[empty_cell.x][empty_cell.y] = PIECE_EMPTY
			if hit:
				return l
	return randi() % maxi(1, lanes)


func _peek_drop_cell(lane_idx: int) -> Vector2i:
	var mapping: Dictionary = _lane_to_bottom_and_step(lane_idx)
	var bottom: Vector2i = mapping["bottom"] as Vector2i
	var step_up: Vector2i = mapping["step_up"] as Vector2i
	var lane_len: int = int(mapping["len"])
	for k in range(lane_len):
		var p: Vector2i = bottom + step_up * k
		if int(_grid[p.x][p.y]) == PIECE_EMPTY:
			return p
	return Vector2i(-1, -1)


## Boss 4 连赤珠发射好躲的预警金波（绝不冤死、绝不扣 Boss 血！）
func _spawn_boss_warning_wave() -> void:
	boss_waves_spawned += 1
	var wave := BossGroundWave.new()
	wave.name = "Connect4WarnWave_%d" % boss_waves_spawned
	add_child(wave)
	var dir_x: float = 1.0 if player.global_position.x >= 0.0 else -1.0
	wave.global_position = Vector3(0.0, -HALL_HALF, 0.0)
	wave.setup_wave(dir_x, 8.2, boss, -HALL_HALF + 0.5, HALL_HALF - 0.5)
	if audio_chime != null:
		audio_chime.play_beetle_bell_ring()


# ── 每帧运行：单向台、输入投珠/敲闸、提示光圈与镜头抖动 ──

func _physics_process(delta: float) -> void:
	_anim_time += delta
	_manual_g_cd = maxf(0.0, _manual_g_cd - delta)
	_gate_cd = maxf(0.0, _gate_cd - delta)
	_drop_cd = maxf(0.0, _drop_cd - delta)

	if is_rotating:
		_tick_board_rotation(delta)
	else:
		_update_oneway_platforms()
		_handle_player_drop_or_gate_input()
		_update_lane_highlight()
		_check_gate_iron_ball_slam()

	_update_decor_and_shake(delta)


func _update_oneway_platforms() -> void:
	var p_foot_y: float = player.global_position.y - 0.62
	var drop_down: bool = Input.is_action_pressed(&"move_down") and Input.is_action_pressed(&"jump_glide")
	for entry in _oneway_platforms:
		var col := entry["col"] as CollisionShape3D
		var top_y: float = float(entry["top_y"])
		# 只有主角脚底位于台面上方且未主动下穿时开启碰撞（丝滑从下往上跳穿！）
		col.disabled = drop_down or p_foot_y < top_y - 0.22


func _handle_player_drop_or_gate_input() -> void:
	var holding_atk: bool = Input.is_action_pressed(&"attack")
	var just_atk: bool = (not _attack_was_down) and (holding_atk or Input.is_action_just_pressed(&"attack"))
	_attack_was_down = holding_atk
	if not just_atk or _drop_cd > 0.0 or player.is_parry_whiff_locked():
		return

	# 1. 若主角就在黄铜翻盘闸旁（2.4m 内），优先拍响翻盘闸！
	for i in range(FLIP_GATE_SPECS.size()):
		var gpos: Vector3 = FLIP_GATE_SPECS[i]["pos"] as Vector3
		if player.global_position.distance_to(gpos) <= 2.4:
			trigger_flip_gate(i)
			_drop_cd = 0.30
			return

	# 2. 若主角正贴身抽打 Boss（2.6m 内），让给 EevoPlayer 原生围巾鞭击（固定 2 HP 直伤！）
	if boss != null and not boss.is_defeated and player.global_position.distance_to(boss.global_position) <= 2.75:
		return

	# 3. 否则立刻向当前站立列投射一颗青白瓷算珠！（跑在地面或顶轨都能秒投！）
	_drop_cd = 0.28
	var lane: int = world_x_to_active_lane(player.global_position.x)
	drop_piece(lane, PIECE_PLAYER, true)


func _check_gate_iron_ball_slam() -> void:
	if _gate_cd > 0.0:
		return
	var is_iron: bool = (player.current_state == EevoPlayer.MoveState.IRON_BALL or player.current_state == EevoPlayer.MoveState.IRON_JET)
	if not is_iron or player.velocity.length() < 6.0:
		return
	for i in range(FLIP_GATE_SPECS.size()):
		var gpos: Vector3 = FLIP_GATE_SPECS[i]["pos"] as Vector3
		if player.global_position.distance_to(gpos) <= 1.85:
			trigger_flip_gate(i)
			return


func _update_lane_highlight() -> void:
	if _lane_highlight_mesh == null:
		return
	var lane: int = world_x_to_active_lane(player.global_position.x)
	var lanes: int = get_active_lane_count()
	var lane_x: float = (float(lane) - float(lanes - 1) * 0.5) * CELL_SIZE
	_lane_highlight_mesh.position.x = lerpf(_lane_highlight_mesh.position.x, lane_x, 0.35)
	_lane_highlight_mesh.scale.y = 1.0 if get_board_gravity_local().y != 0 else 1.12


func _update_decor_and_shake(delta: float) -> void:
	for i in range(_bg_gears.size()):
		var speed: float = (0.18 if i % 2 == 0 else -0.15) * (4.2 if is_rotating else 1.0)
		_bg_gears[i].rotation.z += speed * delta
	for i in range(_gate_mats.size()):
		_gate_mats[i].emission_energy_multiplier = lerpf(_gate_mats[i].emission_energy_multiplier, 0.85, minf(1.0, delta * 5.0))
	for k in _threat_rings.keys():
		var ring := _threat_rings[k] as MeshInstance3D
		if ring != null and is_instance_valid(ring):
			var s: float = 1.0 + sin(_anim_time * 7.0) * 0.08
			ring.scale = Vector3(s, s, 1.0)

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
		KEY_G:
			if not is_rotating and _manual_g_cd <= 0.0:
				_manual_g_cd = MANUAL_G_COOLDOWN_SEC
				rotate_board(90.0, false, "manual_g")
			get_viewport().set_input_as_handled()
		KEY_R:
			full_retry_reset()
			get_viewport().set_input_as_handled()
		KEY_T:
			escape_reset()
			get_viewport().set_input_as_handled()


# ── 视觉特效与 3 连预警光环 ──

func _create_bead_visual(piece_kind: int) -> Node3D:
	var root := Node3D.new()
	if piece_kind == PIECE_PLAYER:
		var body := MeshInstance3D.new()
		body.mesh = _player_bead_mesh
		body.rotation.x = PI * 0.5
		body.set_surface_override_material(0, _player_bead_mat)
		root.add_child(body)
		# 金十字纹章（色盲双编码！）
		var h := MeshInstance3D.new()
		h.mesh = _player_cross_mesh
		h.set_surface_override_material(0, _player_gold_mat)
		root.add_child(h)
		var v := MeshInstance3D.new()
		v.mesh = _player_cross_mesh
		v.rotation.z = PI * 0.5
		v.set_surface_override_material(0, _player_gold_mat)
		root.add_child(v)
	else:
		# 六角赤铜算珠 + 内嵌暗铜圆环（色盲双编码！）
		var body := MeshInstance3D.new()
		body.mesh = _boss_bead_mesh
		body.rotation.x = PI * 0.5
		body.set_surface_override_material(0, _boss_bead_mat)
		root.add_child(body)
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.28
		tm.outer_radius = 0.42
		ring.mesh = tm
		ring.rotation.x = PI * 0.5
		ring.position = Vector3(0.0, 0.0, 0.16)
		ring.set_surface_override_material(0, _boss_ring_mat)
		root.add_child(ring)
	return root


func _animate_bead_move(bead: Node3D, target_pos: Vector3, dur: float) -> void:
	var tw := create_tween()
	tw.tween_property(bead, "position", target_pos, dur).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


func _explode_cell(c: int, r: int, color: Color) -> void:
	var id: int = int(_piece_ids[c][r])
	_grid[c][r] = PIECE_EMPTY
	_piece_ids[c][r] = 0
	if id != 0:
		_remove_bead_visual(id)
	var pos: Vector3 = cell_to_local_pos(c, r)
	var burst := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.65
	t.outer_radius = 0.95
	burst.mesh = t
	burst.rotation.x = PI * 0.5
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(color.r, color.g, color.b, 0.95)
	burst.set_surface_override_material(0, mat)
	board_root.add_child(burst)
	burst.position = pos + Vector3(0.0, 0.0, 0.35)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(burst, "scale", Vector3(2.2, 2.2, 1.0), 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.32)
	tw.chain().tween_callback(burst.queue_free)


func _remove_bead_visual(id: int) -> void:
	if _bead_nodes.has(id):
		var n := _bead_nodes[id] as Node3D
		if n != null and is_instance_valid(n):
			n.queue_free()
		_bead_nodes.erase(id)


func _clear_threat_halos() -> void:
	for k in _threat_rings.keys():
		var r := _threat_rings[k] as Node3D
		if r != null and is_instance_valid(r):
			r.queue_free()
	_threat_rings.clear()
	_threat_cells.clear()


## 高亮所有已成 3 连的威胁珠（玩家一眼读局：再补 1 颗就炸！）
func _refresh_threat_halos() -> void:
	_clear_threat_halos()
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]
	for kind in [PIECE_PLAYER, PIECE_BOSS]:
		for c in range(BOARD_COLS):
			for r in range(BOARD_ROWS):
				if int(_grid[c][r]) != kind:
					continue
				for d in dirs:
					var run: Array[Vector2i] = []
					for k in range(3):
						var p := Vector2i(c + d.x * k, r + d.y * k)
						if p.x < 0 or p.x >= BOARD_COLS or p.y < 0 or p.y >= BOARD_ROWS or int(_grid[p.x][p.y]) != kind:
							break
						run.append(p)
					if run.size() == 3:
						for p in run:
							_threat_cells["%d,%d" % [p.x, p.y]] = kind
	var halo_mesh := TorusMesh.new()
	halo_mesh.inner_radius = 0.84
	halo_mesh.outer_radius = 0.96
	for key in _threat_cells.keys():
		var parts: PackedStringArray = String(key).split(",")
		var p := Vector2i(int(parts[0]), int(parts[1]))
		var kind: int = int(_threat_cells[key])
		var ring := MeshInstance3D.new()
		ring.mesh = halo_mesh
		ring.rotation.x = PI * 0.5
		ring.position = cell_to_local_pos(p.x, p.y) + Vector3(0.0, 0.0, 0.25)
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.45, 1.0, 0.96, 0.72) if kind == PIECE_PLAYER else Color(1.0, 0.42, 0.16, 0.72)
		ring.set_surface_override_material(0, mat)
		board_root.add_child(ring)
		_threat_rings[key] = ring


# ── 重置 / 脱战 / 胜利回调 ──

func full_retry_reset() -> void:
	Engine.time_scale = 1.0
	is_rotating = false
	board_angle_deg = 0.0
	hall_pivot.rotation.z = 0.0
	camera.position = Vector3(0.0, 0.0, CAM_NORMAL_Z)
	camera.rotation.z = 0.0
	if _flip_arrows_root != null:
		_flip_arrows_root.visible = false
	if hall_light != null:
		hall_light.light_color = _base_light_color
	if _amber_glass_mat != null:
		_amber_glass_mat.albedo_color = Color(0.88, 0.62, 0.24, 0.24)
		_amber_glass_mat.emission = Color(0.92, 0.64, 0.20)
	_manual_g_cd = 0.0
	_gate_cd = 0.0
	_drop_cd = 0.0
	rotation_count = 0
	player_match_count = 0
	boss_match_count = 0
	bottom_clear_count = 0
	boss_waves_spawned = 0
	gates_triggered_count = 0
	last_cascade_summary.clear()
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if is_instance_valid(node):
			node.queue_free()
	clear_board()
	_seed_opening_board()
	_update_top_rail_height()
	player.set_physics_process(true)
	player.gravity_dir = Vector3(0.0, -1.0, 0.0)
	player.reset_for_playground(PLAYER_START_POS)
	boss.reset_boss(BOSS_START_POS)
	boss.configure_board_layout(get_boss_track_y(), get_active_lane_count(), CELL_SIZE)
	_refresh_all_hud()
	_show_toast("已秒重置算珠厅！80 HP · 0° 满血重打！", Color(1.0, 0.88, 0.42))


func escape_reset() -> void:
	# D-32 / D-72：脱战回满 Boss 与主角血量
	full_retry_reset()
	_show_toast("已安全退出战斗（D-32 双方恢复满血）", Color(0.45, 0.94, 1.0))


func _on_escape_zone_entered(body: Node3D) -> void:
	if is_rotating:
		return
	if body == player:
		escape_reset()


func _on_boss_hp_changed(_hp_left: int, _max_hp_val: int, _phase_val: int) -> void:
	_refresh_boss_meta_hud()


func _on_boss_phase_changed(new_phase: int) -> void:
	if new_phase == 2:
		if hall_light != null:
			hall_light.light_color = Color(1.0, 0.62, 0.36)
		if _amber_glass_mat != null:
			_amber_glass_mat.albedo_color = Color(0.96, 0.42, 0.16, 0.28)
			_amber_glass_mat.emission = Color(1.0, 0.42, 0.14)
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


# ── HUD 与中文字体 ──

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
		boss_phase_label.text = "P1 · 蜜琥珀算局" if boss.phase == 1 else "P2 · 流火大翻盘"
	if angle_label != null:
		angle_label.text = "角度 %d° (%d列)" % [int(roundf(board_angle_deg)), get_active_lane_count()]
	if combo_label != null:
		var ch: int = int(last_cascade_summary.get("chains", 0))
		combo_label.text = "连消 ×%d · 翻盘 %d" % [ch, rotation_count]
	if board_count_label != null:
		board_count_label.text = "算珠 %d / %d" % [get_piece_count(), BOARD_COLS * BOARD_ROWS]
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
