extends Node3D

## W-2「双爪夹宝机（港机双巨爪抓娃娃机 Boss · F12 原型）」大厅总控
## 场地：30.0m × 18.0m 港坞玻璃夹宝大厅（X ∈ [-15, 15], Y ∈ [0, 18]）
## 铁律：四周厚 1.5m SOLID(0) 实体墙（绝无 BRITTLE 承重墙，零深渊零尖刺，D-40 安全底栅）
## 镜头：固定全景稳镜 (0.0, 9.0, 25.0), fov = 42.0°
## 高位退门：D-72 独立护栏阳台 (-13.8, 15.2, 0.0)，按 T 脱战，R 秒重打，退出恢复 time_scale = 1.0

const HALL_MIN_X: float = -15.0
const HALL_MAX_X: float = 15.0
const HALL_MIN_Y: float = 0.0
const HALL_MAX_Y: float = 18.0
const RAIL_Y: float = 15.8
const ALLY_IDLE_Y: float = 13.6
const ALLY_CARRY_Y: float = 12.2 # 拎高 ≥ 12m（严格满足 ≥ 10m 凌空踹击验收）
const ALLY_MIN_X: float = -13.1
const ALLY_MAX_X: float = 13.1
const ALLY_MOVE_SPEED: float = 11.2
const ALLY_HOMING_SPEED: float = 13.6
const ALLY_DESCEND_SPEED: float = 24.5
const ALLY_LIFT_SPEED: float = 12.0
const ALLY_CARRY_SPEED: float = 6.2
const ALLY_GRAB_RADIUS_NORMAL: float = 2.45
const ALLY_GRAB_RADIUS_STUNNED: float = 3.25
const ALLY_LOCK_DISPLAY_RADIUS: float = 2.20

const CHUTE_LEFT_X: float = -13.1
const CHUTE_RIGHT_X: float = 13.1
const CHUTE_TRIGGER_Y: float = 2.15
const CHUTE_SLAM_DAMAGE: int = 14
const CHUTE_CONFETTI_COUNT: int = 14

const RED_BUTTON_POSITIONS: Array[Vector3] = [
	Vector3(-4.8, 0.0, 0.0),
	Vector3(4.8, 0.0, 0.0),
]
const RED_BTN_WHIP_REACH: float = 2.45
const RED_BTN_IRON_REACH: float = 1.85

# 4 块单向高层钢制跳台（layer=2，只托住玩家方便跳起踹 12m 高空的 Boss，绝不卡 Boss！）
const JUMP_PLATFORM_SPECS: Array[Dictionary] = [
	{"name": "WalkwayLowL", "pos": Vector3(-7.6, 4.8, 0.0), "size": Vector3(4.6, 0.28, 2.2)},
	{"name": "WalkwayLowR", "pos": Vector3(7.6, 4.8, 0.0), "size": Vector3(4.6, 0.28, 2.2)},
	{"name": "WalkwayHighL", "pos": Vector3(-3.8, 8.8, 0.0), "size": Vector3(4.2, 0.28, 2.2)},
	{"name": "WalkwayHighR", "pos": Vector3(3.8, 8.8, 0.0), "size": Vector3(4.2, 0.28, 2.2)},
]

const RED_IDLE_X: float = 9.5
const RED_IDLE_Y: float = 13.8
const RED_TRACK_SPEED_P1: float = 13.0
const RED_TRACK_SPEED_P2: float = 16.5
const RED_DESCEND_SPEED: float = 22.0
const RED_JAM_DURATION: float = 2.2
const RED_ESCAPE_HOLD_TIME: float = 0.40
const RED_ESCAPE_AUTO_CAP: float = 1.60
const RED_HEAVY_PARRY_RANGE_X: float = 2.85

const PLAYER_START_POS := Vector3(-6.8, 0.85, 0.0)
const BOSS_START_POS := Vector3(5.8, 0.0, 0.0)

enum AllyClawState {
	IDLE,
	DESCENDING,
	GRABBING,
	LIFTING,
	CARRYING,
	DROPPING,
	RETURNING,
}

enum RedClawState {
	IDLE,
	AIMING,
	LOCKED,
	DESCENDING,
	GRABBING,
	HOLDING_PLAYER,
	RETURNING,
	JAMMED,
}

enum PrizeKind {
	HEAL,
	ENERGY,
	BOMB_ORB,
}

@onready var camera: Camera3D = $Camera3D
@onready var hall_light: DirectionalLight3D = $DirectionalLight3D
@onready var audio_chime: AudioChime = $AudioChime
@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: BossClaw = $BossClaw
@onready var decor_root: Node3D = $HallDecor
@onready var parts_root: Node3D = $ClawParts
@onready var escape_zone: Area3D = $ClawParts/EscapeZone
@onready var flash_overlay: ColorRect = $HUD/FlashOverlay
@onready var hp_row: HBoxContainer = $HUD/TopLeft/Panel/VBox/HpRow
@onready var energy_bar: ProgressBar = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyBar
@onready var energy_label: Label = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyValue
@onready var overcharge_text: Label = $HUD/TopLeft/Panel/VBox/OverchargeText
@onready var state_label: Label = $HUD/TopLeft/Panel/VBox/StateLabel
@onready var toast_label: Label = $HUD/TopLeft/Panel/VBox/ToastLabel
@onready var boss_hp_bar: ProgressBar = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpBar
@onready var boss_hp_text: Label = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpText
@onready var boss_phase_label: Label = $HUD/BossBarWrap/Panel/VBox/Header/PhaseLabel
@onready var ally_status_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/AllyStatusLabel
@onready var red_status_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/RedStatusLabel
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var retry_button: Button = $HUD/TopRight/RetryButton

# 友军青蓝巨爪状态（对外可读，便于测试校验）
var ally_claw_state: AllyClawState = AllyClawState.IDLE
var ally_claw_x: float = -2.2
var ally_claw_y: float = ALLY_IDLE_Y
var ally_homing_active: bool = false
var ally_homing_timer: float = 0.0
var ally_locked_on_boss: bool = false
var ally_holding_boss: bool = false
var ally_holding_prize: bool = false
var ally_target_chute_x: float = CHUTE_RIGHT_X
var ally_grab_attempts: int = 0
var ally_grab_success_count: int = 0
var ally_miss_prize_count: int = 0
var chute_slam_count: int = 0
var last_prize_kind: PrizeKind = PrizeKind.HEAL
var _next_prize_idx: int = 0
var _ally_state_timer: float = 0.0
var _ally_drop_fall_y: float = ALLY_CARRY_Y
var _ally_drop_vy: float = 0.0

# 敌方赤红巨爪状态
var red_claw_state: RedClawState = RedClawState.IDLE
var red_claw_x: float = RED_IDLE_X
var red_claw_y: float = RED_IDLE_Y
var red_claw_jam_timer: float = 0.0
var red_claw_parry_count: int = 0
var red_claw_escape_count: int = 0
var _red_state_timer: float = 0.0
var _red_escape_progress: float = 0.0
var _red_grab_elapsed: float = 0.0
var _player_held_by_red: bool = false
var _player_in_escape_zone: bool = false

# 键位边沿与演出状态
var _prev_attack_down: bool = false
var _prev_jump_down: bool = false
var _prev_retry_down: bool = false
var _prev_escape_down: bool = false
var _toast_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_duration: float = 0.0
var _shake_strength: float = 0.0
var _hitstop_active: bool = false
var _anim_time: float = 0.0
var _base_light_color: Color = Color(1.0, 0.96, 0.88)
var _base_light_energy: float = 1.26

# 动态场景节点引用
var _ally_root: Node3D
var _ally_cable: MeshInstance3D
var _ally_jaw_l: Node3D
var _ally_jaw_r: Node3D
var _ally_beam: MeshInstance3D
var _ally_beam_mat: StandardMaterial3D
var _ally_target_ring: MeshInstance3D
var _ally_target_ring_mat: StandardMaterial3D
var _ally_prize_mesh: MeshInstance3D
var _ally_prize_mat: StandardMaterial3D

var _red_root: Node3D
var _red_cable: MeshInstance3D
var _red_jaw_l: Node3D
var _red_jaw_r: Node3D
var _red_beam: MeshInstance3D
var _red_beam_mat: StandardMaterial3D
var _red_target_ring: MeshInstance3D
var _red_target_ring_mat: StandardMaterial3D

var _button_caps: Array[MeshInstance3D] = []
var _button_mats: Array[StandardMaterial3D] = []
var _button_bezel_mats: Array[StandardMaterial3D] = []
var _button_press_timers: Array[float] = [0.0, 0.0]
var _platform_cols: Array[CollisionShape3D] = []
var _platform_top_ys: Array[float] = []
var _chute_glow_mats: Array[StandardMaterial3D] = []
var _confetti_nodes: Array[Dictionary] = []
var _prize_orbs: Array[Node3D] = []
var _hp_pips: Array[ColorRect] = []
var _sys_font: SystemFont


func _ready() -> void:
	_sys_font = _create_cjk_system_font()
	_base_light_color = hall_light.light_color if hall_light != null else Color.WHITE
	_base_light_energy = hall_light.light_energy if hall_light != null else 1.26

	_build_harbor_decor()
	_build_chutes()
	_build_jump_platforms()
	_build_red_buttons()
	_build_twin_claws()
	_build_hp_pips()
	_apply_cjk_system_font()

	if player != null:
		# 允许玩家踩上第 2 层单向钢台（第 1 层为实体墙，Boss 仅碰撞第 1 层！）
		player.collision_mask = 3
		player.audio_chime = audio_chime
		player.stats_changed.connect(_refresh_player_hud)
		player.state_feedback.connect(_show_toast)
		player.chime_started.connect(_on_player_chime_started)
		player.camera_shake_requested.connect(_on_camera_shake)
		player.hitstop_requested.connect(_on_hitstop)
		player.respawn_flash_requested.connect(_on_respawn_flash)

	if boss != null:
		boss.audio_chime = audio_chime
		boss.set_player_ref(player)
		boss.hp_changed.connect(_on_boss_hp_changed)
		boss.phase_changed.connect(_on_boss_phase_changed)
		boss.red_claw_commanded.connect(_on_red_claw_commanded)
		boss.boss_feedback.connect(_show_toast)
		boss.camera_shake_requested.connect(_on_camera_shake)
		boss.hitstop_requested.connect(_on_hitstop)
		boss.defeated_signal.connect(_on_boss_defeated)
		boss.wake_up()

	if escape_zone != null:
		escape_zone.body_entered.connect(_on_escape_entered)
		escape_zone.body_exited.connect(_on_escape_exited)

	if retry_button != null:
		retry_button.pressed.connect(reset_fight)

	# 锁定固定全景稳镜（D-25 / 任务书要求）
	if camera != null:
		camera.position = Vector3(0.0, 9.0, 25.0)
		camera.rotation = Vector3.ZERO
		camera.fov = 42.0

	_refresh_player_hud()
	_refresh_boss_hud()
	_update_claw_visuals(0.016)
	_show_toast("左右/Y 敲钟对准青蓝巨爪 → X/J·B 砸红钮拎飞 Boss → 跳上台 X/J 狂踹 -3！", Color(0.46, 0.96, 1.0))


func _exit_tree() -> void:
	_release_player_from_red_claw(false)
	Engine.time_scale = 1.0


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_toast_timer = maxf(0.0, _toast_timer - delta)
	if _toast_timer <= 0.0 and toast_label != null and toast_label.text != "":
		toast_label.text = ""

	# R 秒重打边沿检测
	var r_down: bool = Input.is_physical_key_pressed(KEY_R)
	if r_down and not _prev_retry_down:
		reset_fight()
		_prev_retry_down = r_down
		return
	_prev_retry_down = r_down

	# D-72 高位护栏退门：仅站在高位门龛内按 T 才脱战（防止地面操作误触！）
	var t_down: bool = Input.is_physical_key_pressed(KEY_T)
	if t_down and not _prev_escape_down and _player_in_escape_zone:
		_escape_to_hub()
		_prev_escape_down = t_down
		return
	_prev_escape_down = t_down

	# D-60 真时停时冻结舞台逻辑（保证吞弹瞄准绝对静止）
	if player != null and player.has_swallowed_projectile:
		_update_camera_shake(delta)
		return

	var attack_down: bool = Input.is_action_pressed(&"attack")
	var just_attack: bool = (attack_down and not _prev_attack_down) or Input.is_action_just_pressed(&"attack")
	_prev_attack_down = attack_down

	var jump_down: bool = Input.is_action_pressed(&"jump_glide")
	var just_jump: bool = (jump_down and not _prev_jump_down) or Input.is_action_just_pressed(&"jump_glide")
	_prev_jump_down = jump_down

	_update_oneway_platforms()
	_check_red_button_triggers(just_attack)
	_tick_ally_claw(delta)
	_tick_red_claw(delta, just_jump or just_attack, jump_down or attack_down)
	_tick_confetti(delta)
	_update_button_visuals(delta)
	_update_claw_visuals(delta)
	_update_hall_lighting(delta)
	_update_camera_shake(delta)
	_refresh_boss_hud()


## ── 1. 构建 G+E 港坞玻璃夹宝大厅装饰（双轨天梁 + 背景玻璃采光柱 + 彩球池）──
func _build_harbor_decor() -> void:
	if decor_root == null:
		return
	var girder_mat := StandardMaterial3D.new()
	girder_mat.albedo_color = Color(0.20, 0.28, 0.36)
	girder_mat.metallic = 0.62
	girder_mat.roughness = 0.38

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.86, 0.68, 0.30)
	brass_mat.metallic = 0.78
	brass_mat.roughness = 0.28

	# 顶部双轨巨型天梁（前青轨、后赤轨，呼应 ship-master-claw-ark.jpg 双巨爪！）
	var rail_beam := MeshInstance3D.new()
	var rb_mesh := BoxMesh.new()
	rb_mesh.size = Vector3(31.2, 0.90, 2.8)
	rail_beam.mesh = rb_mesh
	rail_beam.position = Vector3(0.0, RAIL_Y + 0.65, -0.25)
	rail_beam.set_surface_override_material(0, girder_mat)
	decor_root.add_child(rail_beam)

	var cyan_rail_mat := StandardMaterial3D.new()
	cyan_rail_mat.albedo_color = Color(0.22, 0.88, 0.94)
	cyan_rail_mat.emission_enabled = true
	cyan_rail_mat.emission = Color(0.20, 0.88, 0.96)
	cyan_rail_mat.emission_energy_multiplier = 1.4
	var cyan_rail := MeshInstance3D.new()
	var cr_mesh := BoxMesh.new()
	cr_mesh.size = Vector3(29.8, 0.22, 0.22)
	cyan_rail.mesh = cr_mesh
	cyan_rail.position = Vector3(0.0, RAIL_Y + 0.12, 0.55)
	cyan_rail.set_surface_override_material(0, cyan_rail_mat)
	decor_root.add_child(cyan_rail)

	var red_rail_mat := StandardMaterial3D.new()
	red_rail_mat.albedo_color = Color(0.96, 0.28, 0.24)
	red_rail_mat.emission_enabled = true
	red_rail_mat.emission = Color(0.98, 0.24, 0.20)
	red_rail_mat.emission_energy_multiplier = 1.4
	var red_rail := MeshInstance3D.new()
	red_rail.mesh = cr_mesh
	red_rail.position = Vector3(0.0, RAIL_Y + 0.12, -0.82)
	red_rail.set_surface_override_material(0, red_rail_mat)
	decor_root.add_child(red_rail)

	# 玻璃拱顶竖向港湾钢柱 + 斜射暖金阳光窗带
	var pillar_mesh := BoxMesh.new()
	pillar_mesh.size = Vector3(0.55, 18.0, 0.55)
	for px in [-10.0, -3.5, 3.5, 10.0]:
		var p := MeshInstance3D.new()
		p.mesh = pillar_mesh
		p.position = Vector3(px, 9.0, -4.0)
		p.set_surface_override_material(0, girder_mat)
		decor_root.add_child(p)

	var shaft_mat := StandardMaterial3D.new()
	shaft_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shaft_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shaft_mat.albedo_color = Color(1.0, 0.90, 0.62, 0.08)
	var shaft_mesh := BoxMesh.new()
	shaft_mesh.size = Vector3(3.2, 22.0, 0.1)
	for sx in [-8.2, 0.0, 8.2]:
		var sh := MeshInstance3D.new()
		sh.mesh = shaft_mesh
		sh.position = Vector3(sx, 9.5, -3.2)
		sh.rotation = Vector3(0.0, 0.0, -0.18)
		sh.set_surface_override_material(0, shaft_mat)
		decor_root.add_child(sh)

	# 大厅背景彩球堆（纯视觉衬托抓娃娃机氛围，放 z = -2.6..-1.5 绝不遮挡战斗！）
	var ball_palette: Array[Color] = [
		Color(1.0, 0.44, 0.38),
		Color(1.0, 0.84, 0.28),
		Color(0.36, 0.90, 0.96),
		Color(0.98, 0.58, 0.82),
		Color(0.44, 0.94, 0.58),
		Color(0.86, 0.68, 0.30),
	]
	var bg_sph := SphereMesh.new()
	bg_sph.radius = 0.72
	bg_sph.height = 1.44
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261231
	for i in range(28):
		var b := MeshInstance3D.new()
		b.mesh = bg_sph
		var c: Color = ball_palette[i % ball_palette.size()]
		var bm := StandardMaterial3D.new()
		bm.albedo_color = c
		bm.roughness = 0.32
		bm.metallic = 0.15
		b.set_surface_override_material(0, bm)
		var bx: float = lerpf(-13.8, 13.8, float(i) / 27.0) + rng.randf_range(-0.4, 0.4)
		var by: float = 0.45 + rng.randf_range(0.0, 0.85)
		var bz: float = rng.randf_range(-3.0, -1.75)
		var s: float = rng.randf_range(0.75, 1.32)
		b.position = Vector3(bx, by, bz)
		b.scale = Vector3(s, s, s)
		decor_root.add_child(b)

	# 12m 高空标尺参考横线（让玩家一眼看出“拎高 12m”高度线！）
	var line_mat := StandardMaterial3D.new()
	line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	line_mat.albedo_color = Color(0.42, 0.94, 1.0, 0.22)
	var line_mesh := BoxMesh.new()
	line_mesh.size = Vector3(29.0, 0.08, 0.06)
	var h_line := MeshInstance3D.new()
	h_line.mesh = line_mesh
	h_line.position = Vector3(0.0, 12.0, -2.5)
	h_line.set_surface_override_material(0, line_mat)
	decor_root.add_child(h_line)

	var h_lbl := Label3D.new()
	h_lbl.text = "12m 凌空踹击区"
	h_lbl.position = Vector3(0.0, 12.45, -2.3)
	h_lbl.modulate = Color(0.56, 0.96, 1.0, 0.58)
	h_lbl.font_size = 26
	h_lbl.pixel_size = 0.011
	h_lbl.add_to_group(&"cjk_label3d")
	decor_root.add_child(h_lbl)

	# D-40 安全底板金色防滑边框
	var trim_mesh := BoxMesh.new()
	trim_mesh.size = Vector3(29.8, 0.14, 2.2)
	var floor_trim := MeshInstance3D.new()
	floor_trim.mesh = trim_mesh
	floor_trim.position = Vector3(0.0, 0.02, 0.0)
	floor_trim.set_surface_override_material(0, brass_mat)
	decor_root.add_child(floor_trim)


## ── 2. 构建底部左右两座发光「回收 / 熔炼出货槽」（D-40 下方实心安全格栅，绝无深渊！）──
func _build_chutes() -> void:
	_chute_glow_mats.clear()
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.84, 0.64, 0.28)
	frame_mat.metallic = 0.78
	frame_mat.roughness = 0.30

	for cx in [CHUTE_LEFT_X, CHUTE_RIGHT_X]:
		var holder := Node3D.new()
		holder.name = "SmeltChuteL" if cx < 0.0 else "SmeltChuteR"
		holder.position = Vector3(cx, 0.0, 0.0)
		parts_root.add_child(holder)

		# 熔金发光内槽（仅视觉与触发区域，下方 Floor SOLID(0) 完全兜底！）
		var glow_mat := StandardMaterial3D.new()
		glow_mat.albedo_color = Color(1.0, 0.46, 0.10)
		glow_mat.emission_enabled = true
		glow_mat.emission = Color(1.0, 0.38, 0.08)
		glow_mat.emission_energy_multiplier = 2.6
		_chute_glow_mats.append(glow_mat)

		var lava := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(3.15, 0.32, 2.6)
		lava.mesh = lm
		lava.position = Vector3(0.0, 0.18, 0.0)
		lava.set_surface_override_material(0, glow_mat)
		holder.add_child(lava)

		# 两侧矮黄铜斜口护唇（视觉像漏斗出货口，低矮不挡跳）
		var rim_mesh := BoxMesh.new()
		rim_mesh.size = Vector3(0.28, 1.05, 2.8)
		for side in [-1.62, 1.62]:
			var rim := MeshInstance3D.new()
			rim.mesh = rim_mesh
			rim.position = Vector3(side, 0.56, 0.0)
			rim.rotation = Vector3(0.0, 0.0, -signf(side) * 0.22)
			rim.set_surface_override_material(0, frame_mat)
			holder.add_child(rim)

		# 上方醒目熔槽竖牌图标
		var lbl := Label3D.new()
		lbl.text = "▼ 熔炼出货槽 (-14)"
		lbl.position = Vector3(0.0, 1.85, 0.55)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.modulate = Color(1.0, 0.72, 0.24)
		lbl.outline_size = 7
		lbl.outline_modulate = Color(0.08, 0.04, 0.02, 0.95)
		lbl.font_size = 28
		lbl.pixel_size = 0.01
		lbl.add_to_group(&"cjk_label3d")
		holder.add_child(lbl)


## ── 3. 构建 4 块单向钢制高层跳台（layer=2，方便追踢 12m 高空 Boss！）──
func _build_jump_platforms() -> void:
	_platform_cols.clear()
	_platform_top_ys.clear()
	var plat_mat := StandardMaterial3D.new()
	plat_mat.albedo_color = Color(0.26, 0.38, 0.48)
	plat_mat.metallic = 0.60
	plat_mat.roughness = 0.34
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.36, 0.92, 0.96)
	trim_mat.emission_enabled = true
	trim_mat.emission = Color(0.28, 0.88, 0.96)
	trim_mat.emission_energy_multiplier = 0.9

	for spec in JUMP_PLATFORM_SPECS:
		var body := StaticBody3D.new()
		body.name = String(spec["name"])
		body.position = spec["pos"]
		# 专放第 2 层：玩家 mask=3 可踩，Boss mask=1 永不卡住！
		body.collision_layer = 2
		body.collision_mask = 0
		parts_root.add_child(body)

		var sz: Vector3 = spec["size"]
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = sz
		col.shape = box
		body.add_child(col)

		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = sz
		m.mesh = bm
		m.set_surface_override_material(0, plat_mat)
		body.add_child(m)

		var strip := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(sz.x, 0.08, sz.z + 0.08)
		strip.mesh = sm
		strip.position = Vector3(0.0, sz.y * 0.5, 0.0)
		strip.set_surface_override_material(0, trim_mat)
		body.add_child(strip)

		_platform_cols.append(col)
		_platform_top_ys.append(body.position.y + sz.y * 0.5)


func _update_oneway_platforms() -> void:
	if player == null:
		return
	var feet_y: float = player.global_position.y - 0.62
	var dropping_down: bool = Input.is_action_pressed(&"move_down") and Input.is_action_pressed(&"jump_glide")
	for i in range(_platform_cols.size()):
		var can_stand: bool = (not dropping_down) and feet_y >= (_platform_top_ys[i] - 0.20) and player.velocity.y <= 1.2
		_platform_cols[i].disabled = not can_stand


## ── 4. 构建地面左/右 2 个醒目「落爪急降红钮」──
func _build_red_buttons() -> void:
	_button_caps.clear()
	_button_mats.clear()
	_button_bezel_mats.clear()
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.86, 0.68, 0.30)
	base_mat.metallic = 0.78
	base_mat.roughness = 0.28

	for i in range(RED_BUTTON_POSITIONS.size()):
		var pos: Vector3 = RED_BUTTON_POSITIONS[i]
		var holder := Node3D.new()
		holder.name = "DropRedButtonL" if i == 0 else "DropRedButtonR"
		holder.position = pos
		parts_root.add_child(holder)

		var bezel_mat := StandardMaterial3D.new()
		bezel_mat.albedo_color = Color(0.32, 0.90, 0.96)
		bezel_mat.emission_enabled = true
		bezel_mat.emission = Color(0.28, 0.90, 0.96)
		bezel_mat.emission_energy_multiplier = 0.8
		_button_bezel_mats.append(bezel_mat)

		var bezel := MeshInstance3D.new()
		var bz_cyl := CylinderMesh.new()
		bz_cyl.top_radius = 1.02
		bz_cyl.bottom_radius = 1.15
		bz_cyl.height = 0.24
		bezel.mesh = bz_cyl
		bezel.position = Vector3(0.0, 0.12, 0.0)
		bezel.set_surface_override_material(0, bezel_mat)
		holder.add_child(bezel)

		var cap_mat := StandardMaterial3D.new()
		cap_mat.albedo_color = Color(0.96, 0.20, 0.18)
		cap_mat.roughness = 0.28
		cap_mat.emission_enabled = true
		cap_mat.emission = Color(0.98, 0.18, 0.14)
		cap_mat.emission_energy_multiplier = 1.25
		_button_mats.append(cap_mat)

		var cap := MeshInstance3D.new()
		var c_cyl := CylinderMesh.new()
		c_cyl.top_radius = 0.78
		c_cyl.bottom_radius = 0.86
		c_cyl.height = 0.36
		cap.mesh = c_cyl
		cap.position = Vector3(0.0, 0.34, 0.0)
		cap.set_surface_override_material(0, cap_mat)
		holder.add_child(cap)
		_button_caps.append(cap)

		var lbl := Label3D.new()
		lbl.text = "▼ 砸红钮落爪 (X/B)"
		lbl.position = Vector3(0.0, 1.10, 0.55)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.modulate = Color(1.0, 0.88, 0.38)
		lbl.outline_size = 6
		lbl.outline_modulate = Color(0.08, 0.04, 0.04, 0.95)
		lbl.font_size = 22
		lbl.pixel_size = 0.009
		lbl.add_to_group(&"cjk_label3d")
		holder.add_child(lbl)


## ── 5. 构建左青蓝「友军回收爪」与右赤红「敌方抓宝爪」──
func _build_twin_claws() -> void:
	# 友军青蓝巨爪
	var cyan_data: Dictionary = _create_claw_rig(
		"AllyCyanClaw",
		Color(0.22, 0.92, 0.96),
		Color(0.18, 0.42, 0.52),
		0.15
	)
	_ally_root = cyan_data["root"]
	_ally_cable = cyan_data["cable"]
	_ally_jaw_l = cyan_data["jaw_l"]
	_ally_jaw_r = cyan_data["jaw_r"]
	_ally_beam = cyan_data["beam"]
	_ally_beam_mat = cyan_data["beam_mat"]
	_ally_target_ring = cyan_data["ring"]
	_ally_target_ring_mat = cyan_data["ring_mat"]

	# 抓空彩蛋球临时挂在青蓝爪下展示
	_ally_prize_mesh = MeshInstance3D.new()
	var pm := SphereMesh.new()
	pm.radius = 0.58
	pm.height = 1.16
	_ally_prize_mesh.mesh = pm
	_ally_prize_mat = StandardMaterial3D.new()
	_ally_prize_mat.albedo_color = Color(1.0, 0.84, 0.28)
	_ally_prize_mat.emission_enabled = true
	_ally_prize_mat.emission = Color(1.0, 0.80, 0.24)
	_ally_prize_mat.emission_energy_multiplier = 2.0
	_ally_prize_mesh.set_surface_override_material(0, _ally_prize_mat)
	_ally_prize_mesh.position = Vector3(0.0, -0.95, 0.0)
	_ally_prize_mesh.visible = false
	_ally_root.add_child(_ally_prize_mesh)

	# 敌方赤红巨爪
	var red_data: Dictionary = _create_claw_rig(
		"EnemyRedClaw",
		Color(1.0, 0.22, 0.20),
		Color(0.32, 0.16, 0.18),
		-0.25
	)
	_red_root = red_data["root"]
	_red_cable = red_data["cable"]
	_red_jaw_l = red_data["jaw_l"]
	_red_jaw_r = red_data["jaw_r"]
	_red_beam = red_data["beam"]
	_red_beam_mat = red_data["beam_mat"]
	_red_target_ring = red_data["ring"]
	_red_target_ring_mat = red_data["ring_mat"]


func _create_claw_rig(rig_name: String, glow_col: Color, metal_col: Color, z_off: float) -> Dictionary:
	var holder := Node3D.new()
	holder.name = rig_name
	holder.position = Vector3(0.0, ALLY_IDLE_Y, z_off)
	parts_root.add_child(holder)

	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = metal_col
	metal_mat.metallic = 0.72
	metal_mat.roughness = 0.34

	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = glow_col
	glow_mat.emission_enabled = true
	glow_mat.emission = glow_col
	glow_mat.emission_energy_multiplier = 1.8

	# 悬挂钢索（顶连 RAIL_Y）
	var cable := MeshInstance3D.new()
	var cb := CylinderMesh.new()
	cb.top_radius = 0.14
	cb.bottom_radius = 0.14
	cb.height = 1.0
	cable.mesh = cb
	cable.set_surface_override_material(0, metal_mat)
	parts_root.add_child(cable)

	# 巨爪主毂箱
	var hub := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(1.85, 0.72, 1.05)
	hub.mesh = hm
	hub.set_surface_override_material(0, metal_mat)
	holder.add_child(hub)

	var beacon := MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.32
	bm.height = 0.64
	beacon.mesh = bm
	beacon.position = Vector3(0.0, 0.05, 0.56)
	beacon.set_surface_override_material(0, glow_mat)
	holder.add_child(beacon)

	# 左右两片厚重巨型机械钳爪
	var jaw_l := _build_claw_jaw(-1.0, metal_mat, glow_mat)
	var jaw_r := _build_claw_jaw(1.0, metal_mat, glow_mat)
	holder.add_child(jaw_l)
	holder.add_child(jaw_r)

	# 垂直落点投影光柱 + 地面光圈
	var beam_mat := StandardMaterial3D.new()
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.albedo_color = Color(glow_col.r, glow_col.g, glow_col.b, 0.16)
	var beam := MeshInstance3D.new()
	var beam_cyl := CylinderMesh.new()
	beam_cyl.top_radius = 0.42
	beam_cyl.bottom_radius = 1.45
	beam_cyl.height = 1.0
	beam.mesh = beam_cyl
	beam.set_surface_override_material(0, beam_mat)
	parts_root.add_child(beam)

	var ring_mat := StandardMaterial3D.new()
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(glow_col.r, glow_col.g, glow_col.b, 0.72)
	var ring := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 1.15
	rm.outer_radius = 1.48
	ring.mesh = rm
	ring.position = Vector3(0.0, 0.12, z_off)
	ring.set_surface_override_material(0, ring_mat)
	parts_root.add_child(ring)

	return {
		"root": holder,
		"cable": cable,
		"jaw_l": jaw_l,
		"jaw_r": jaw_r,
		"beam": beam,
		"beam_mat": beam_mat,
		"ring": ring,
		"ring_mat": ring_mat,
	}


func _build_claw_jaw(side: float, metal_mat: StandardMaterial3D, glow_mat: StandardMaterial3D) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(side * 0.78, -0.22, 0.0)

	var upper := MeshInstance3D.new()
	var ub := BoxMesh.new()
	ub.size = Vector3(0.32, 1.35, 0.42)
	upper.mesh = ub
	upper.position = Vector3(side * 0.34, -0.58, 0.0)
	upper.rotation = Vector3(0.0, 0.0, side * 0.50)
	upper.set_surface_override_material(0, metal_mat)
	pivot.add_child(upper)

	var lower := MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(0.28, 1.22, 0.42)
	lower.mesh = lb
	lower.position = Vector3(side * 0.28, -1.52, 0.0)
	lower.rotation = Vector3(0.0, 0.0, -side * 0.58)
	lower.set_surface_override_material(0, glow_mat)
	pivot.add_child(lower)
	return pivot


## ── 6. 红钮触发检测（支持 X/J 挥鞭、B 黑铁球砸钮、以及 D-60 吞弹反吐远程轰钮！）──
func _check_red_button_triggers(just_attack: bool) -> void:
	if ally_claw_state != AllyClawState.IDLE or player == null:
		return
	var p_pos: Vector3 = player.global_position
	var is_iron: bool = (
		player.current_state == EevoPlayer.MoveState.IRON_BALL
		or player.current_state == EevoPlayer.MoveState.IRON_JET
	)

	for i in range(RED_BUTTON_POSITIONS.size()):
		var bp: Vector3 = RED_BUTTON_POSITIONS[i]
		var dx: float = absf(p_pos.x - bp.x)
		var dy: float = absf(p_pos.y - bp.y)
		if just_attack and dx <= RED_BTN_WHIP_REACH and dy <= 3.1:
			_press_red_button(i, &"whip")
			return
		if is_iron and dx <= RED_BTN_IRON_REACH and dy <= 2.4 and player.velocity.length() >= 3.5:
			_press_red_button(i, &"iron_ball")
			return

	# 允许 D-60 反吐光弹远程击中红钮！
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if node is EnemyProjectile and (node as EnemyProjectile).is_player_reflected:
			var proj := node as EnemyProjectile
			for i in range(RED_BUTTON_POSITIONS.size()):
				var bp: Vector3 = RED_BUTTON_POSITIONS[i]
				if absf(proj.global_position.x - bp.x) <= 1.45 and absf(proj.global_position.y - bp.y) <= 1.35:
					proj.queue_free()
					_press_red_button(i, &"swallow_shot")
					return


func _press_red_button(idx: int, source: StringName) -> void:
	if idx >= 0 and idx < _button_press_timers.size():
		_button_press_timers[idx] = 0.28
	trigger_ally_claw_drop(source)


## 公开触发友军青蓝巨爪急降抓取（供红钮与冒烟测试统一调用）
func trigger_ally_claw_drop(_source: StringName = &"button") -> bool:
	if ally_claw_state != AllyClawState.IDLE:
		return false
	ally_homing_active = false
	ally_claw_state = AllyClawState.DESCENDING
	ally_grab_attempts += 1
	if audio_chime != null:
		audio_chime.play_iron_clang()
		audio_chime.play_beetle_bell_ring()
	_on_camera_shake(0.14, 0.10)
	_show_toast("咣当！青蓝巨爪急降抓宝！", Color(0.42, 0.96, 1.0))
	return true


## Y/K 敲钟免费隔空导轨校准：让青蓝爪自动平滑滑向 Boss 头顶金皇冠！
func _on_player_chime_started() -> void:
	if ally_claw_state != AllyClawState.IDLE or boss == null or boss.is_defeated:
		return
	ally_homing_active = true
	ally_homing_timer = 2.6
	_show_toast("敲钟校轨！青蓝巨爪隔空自动对准 Boss！", Color(0.46, 0.98, 1.0))


## ── 7. 友军青蓝巨爪 7 状态机（对准 → 急降 → 抓取 → 拎高 12m → 横移 → 抛槽 / 抓空奖励球！）──
func _tick_ally_claw(delta: float) -> void:
	var boss_x: float = boss.global_position.x if boss != null else 0.0
	var boss_ok: bool = boss != null and boss.is_grabbable_by_ally_claw()

	match ally_claw_state:
		AllyClawState.IDLE:
			var move_x: float = Input.get_axis(&"move_left", &"move_right")
			if ally_homing_active and boss_ok:
				ally_homing_timer = maxf(0.0, ally_homing_timer - delta)
				var target_x: float = clampf(boss_x, ALLY_MIN_X, ALLY_MAX_X)
				ally_claw_x = move_toward(ally_claw_x, target_x, ALLY_HOMING_SPEED * delta)
				if absf(ally_claw_x - target_x) <= 0.08 or ally_homing_timer <= 0.0:
					ally_homing_active = false
			elif absf(move_x) > 0.08:
				# 略微接近 Boss 正上方时加轻柔磁吸阻尼，跑去附近拍红钮时不易歪爪！
				var speed: float = ALLY_MOVE_SPEED
				if boss_ok and absf(ally_claw_x - boss_x) <= 1.2:
					speed *= 0.68
				ally_claw_x = clampf(ally_claw_x + move_x * speed * delta, ALLY_MIN_X, ALLY_MAX_X)
			ally_claw_y = move_toward(ally_claw_y, ALLY_IDLE_Y, 10.0 * delta)
			ally_locked_on_boss = boss_ok and absf(ally_claw_x - boss_x) <= ALLY_LOCK_DISPLAY_RADIUS
			if boss != null:
				boss.set_crown_locked(ally_locked_on_boss)

		AllyClawState.DESCENDING:
			ally_locked_on_boss = false
			var stop_y: float = 2.05
			if boss_ok and absf(ally_claw_x - boss_x) <= _get_effective_grab_radius():
				stop_y = maxf(2.05, boss.get_crown_hook_world_pos().y + 0.55)
			ally_claw_y = move_toward(ally_claw_y, stop_y, ALLY_DESCEND_SPEED * delta)
			if ally_claw_y <= stop_y + 0.02:
				ally_claw_state = AllyClawState.GRABBING
				_ally_state_timer = 0.22
				_attempt_ally_grab()

		AllyClawState.GRABBING:
			_ally_state_timer -= delta
			if ally_holding_boss and boss != null:
				_sync_boss_to_ally_claw()
			if _ally_state_timer <= 0.0:
				ally_claw_state = AllyClawState.LIFTING

		AllyClawState.LIFTING:
			ally_claw_y = move_toward(ally_claw_y, ALLY_CARRY_Y, ALLY_LIFT_SPEED * delta)
			if ally_holding_boss and boss != null:
				_sync_boss_to_ally_claw()
			if ally_claw_y >= ALLY_CARRY_Y - 0.02:
				if ally_holding_boss:
					# 选择更远那侧的熔炼出货槽，给足玩家高空追打 X/J 的狂踹爽窗！
					ally_target_chute_x = CHUTE_LEFT_X if ally_claw_x >= 0.0 else CHUTE_RIGHT_X
					ally_claw_state = AllyClawState.CARRYING
					_show_toast("拎高 12m！跳上高台 X/J 狂踹 -3，即将扔进熔槽 -14！", Color(1.0, 0.88, 0.30))
				else:
					_deliver_missed_prize_orb()
					ally_claw_state = AllyClawState.RETURNING

		AllyClawState.CARRYING:
			# 若玩家把 Boss 凌空踹至归零血，直接温柔谢幕！
			if boss == null or boss.is_defeated:
				ally_holding_boss = false
				ally_claw_state = AllyClawState.RETURNING
				return
			ally_claw_x = move_toward(ally_claw_x, ally_target_chute_x, ALLY_CARRY_SPEED * delta)
			_sync_boss_to_ally_claw()
			if absf(ally_claw_x - ally_target_chute_x) <= 0.06:
				ally_claw_state = AllyClawState.DROPPING
				_ally_drop_fall_y = boss.global_position.y
				_ally_drop_vy = -2.0
				ally_holding_boss = false
				boss.release_into_chute()
				if audio_chime != null:
					audio_chime.play_brass_band_snap()

		AllyClawState.DROPPING:
			if boss == null or boss.is_defeated:
				ally_claw_state = AllyClawState.RETURNING
				return
			_ally_drop_vy -= 36.0 * delta
			_ally_drop_fall_y += _ally_drop_vy * delta
			boss.global_position = Vector3(ally_target_chute_x, maxf(0.4, _ally_drop_fall_y), 0.0)
			if _ally_drop_fall_y <= CHUTE_TRIGGER_Y:
				_resolve_chute_slam()
				ally_claw_state = AllyClawState.RETURNING

		AllyClawState.RETURNING:
			ally_claw_y = move_toward(ally_claw_y, ALLY_IDLE_Y, 12.0 * delta)
			if absf(ally_claw_y - ALLY_IDLE_Y) <= 0.05:
				ally_claw_y = ALLY_IDLE_Y
				ally_claw_state = AllyClawState.IDLE


func _get_effective_grab_radius() -> float:
	if boss != null and boss.stun_timer > 0.0:
		return ALLY_GRAB_RADIUS_STUNNED
	return ALLY_GRAB_RADIUS_NORMAL


func _attempt_ally_grab() -> void:
	if boss != null and boss.is_grabbable_by_ally_claw() and absf(ally_claw_x - boss.global_position.x) <= _get_effective_grab_radius():
		ally_holding_boss = true
		ally_holding_prize = false
		ally_grab_success_count += 1
		boss.begin_claw_carry()
		if audio_chime != null:
			audio_chime.play_parry_ding()
		_on_camera_shake(0.24, 0.16)
		_show_toast("咔嚓！抓中扭蛋顽童！！一路拎上 12m 高空！", Color(1.0, 0.90, 0.30))
	else:
		# 抓空绝不挫败：捞起一颗彩蛋球（回血 / 充能 / 可反吐炸弹球）！
		ally_holding_boss = false
		ally_holding_prize = true
		ally_miss_prize_count += 1
		last_prize_kind = (_next_prize_idx % 3) as PrizeKind
		_next_prize_idx += 1
		if _ally_prize_mat != null:
			match last_prize_kind:
				PrizeKind.HEAL:
					_ally_prize_mat.albedo_color = Color(0.38, 0.96, 0.62)
					_ally_prize_mat.emission = Color(0.32, 0.96, 0.56)
				PrizeKind.ENERGY:
					_ally_prize_mat.albedo_color = Color(0.36, 0.94, 1.0)
					_ally_prize_mat.emission = Color(0.32, 0.92, 1.0)
				PrizeKind.BOMB_ORB:
					_ally_prize_mat.albedo_color = Color(1.0, 0.44, 0.24)
					_ally_prize_mat.emission = Color(1.0, 0.36, 0.18)
		if audio_chime != null:
			audio_chime.play_star_pickup()


func _sync_boss_to_ally_claw() -> void:
	if boss == null:
		return
	# 把 Boss 挂在巨爪正下方：夹到 12.2m 时，Boss 中心正好位于 ~12.2m（头顶皇冠咬在爪口里！）
	boss.global_position = Vector3(ally_claw_x, ally_claw_y - BossClaw.CROWN_HOOK_OFFSET_Y + 1.25, 0.0)


func _deliver_missed_prize_orb() -> void:
	ally_holding_prize = false
	var drop_origin := Vector3(ally_claw_x, ally_claw_y - 1.2, 0.0)
	match last_prize_kind:
		PrizeKind.HEAL:
			if player != null:
				player.hp = mini(EevoPlayer.MAX_HP, player.hp + 1)
				player.stats_changed.emit()
			_show_toast("抓空彩蛋！捞出「翡翠回血糖果」+1 HP！", Color(0.42, 0.98, 0.64))
		PrizeKind.ENERGY:
			if player != null:
				player.normal_energy = player.max_normal_energy
				player.energy_exhausted = false
				player.gain_overcharge(1)
				player.stats_changed.emit()
			_show_toast("抓空彩蛋！捞出「高能充能球」回满蓝 +1 爆槽！", Color(0.42, 0.96, 1.0))
		PrizeKind.BOMB_ORB:
			_spawn_prize_bomb_projectile(drop_origin)
			_show_toast("抓空彩蛋！抛出「可反吐炸弹球」快 LB 吞弹轰 Boss！", Color(1.0, 0.64, 0.28))
	_spawn_confetti_burst(drop_origin, 6)
	if audio_chime != null:
		audio_chime.play_orb_pickup()


func _spawn_prize_bomb_projectile(origin: Vector3) -> void:
	var proj := EnemyProjectile.new()
	proj.name = "PrizeBombOrb"
	proj.can_swallow = true
	proj.owner_enemy = boss

	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.42
	col.shape = sph
	proj.add_child(col)

	var orb := MeshInstance3D.new()
	orb.name = "OrbMesh"
	var m := SphereMesh.new()
	m.radius = 0.42
	m.height = 0.84
	orb.mesh = m
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.44, 0.20)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.34, 0.14)
	mat.emission_energy_multiplier = 2.6
	orb.set_surface_override_material(0, mat)
	proj.add_child(orb)

	add_child(proj)
	proj.global_position = Vector3(origin.x, maxf(1.25, minf(origin.y, 6.0)), 0.0)
	var dir_to_player: Vector3 = Vector3(-1.0, 0.0, 0.0)
	if player != null:
		dir_to_player = (player.global_position + Vector3(0.0, 0.2, 0.0) - proj.global_position)
		dir_to_player.z = 0.0
		if dir_to_player.length_squared() < 0.01:
			dir_to_player = Vector3(-1.0, 0.0, 0.0)
	proj.velocity = dir_to_player.normalized() * 6.8
	_prize_orbs.append(proj)


## 熔槽暴击结算：固定 14 HP + 爆 14 颗彩球 + 玩家蓝量瞬间回满！
func _resolve_chute_slam() -> void:
	chute_slam_count += 1
	var chute_pos := Vector3(ally_target_chute_x, 1.4, 0.0)
	if boss != null:
		boss.apply_chute_slam(CHUTE_SLAM_DAMAGE, ally_target_chute_x)
	if player != null:
		player.normal_energy = player.max_normal_energy
		player.energy_exhausted = false
		player.stats_changed.emit()
	_spawn_confetti_burst(chute_pos, CHUTE_CONFETTI_COUNT)
	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()
		audio_chime.play_jackpot_chime()
		for k in range(4):
			audio_chime.play_bumper_pentatonic(k * 2)
	_on_camera_shake(0.48, 0.30)
	_on_hitstop(0.065)
	_show_toast("轰隆！熔炼出货槽 -14 HP！爆满屏彩球 & 蓝量回满！", Color(1.0, 0.72, 0.22))


func _spawn_confetti_burst(origin: Vector3, count: int) -> void:
	var palette: Array[Color] = [
		Color(1.0, 0.36, 0.34),
		Color(1.0, 0.86, 0.24),
		Color(0.36, 0.96, 1.0),
		Color(1.0, 0.56, 0.82),
		Color(0.46, 0.98, 0.56),
		Color(1.0, 0.60, 0.20),
	]
	var mesh := SphereMesh.new()
	mesh.radius = 0.36
	mesh.height = 0.72
	for i in range(count):
		var ball := MeshInstance3D.new()
		ball.mesh = mesh
		var c: Color = palette[i % palette.size()]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = c
		mat.emission_enabled = true
		mat.emission = c
		mat.emission_energy_multiplier = 1.6
		ball.material_override = mat
		add_child(ball)
		ball.global_position = origin + Vector3(randf_range(-0.6, 0.6), 0.3, randf_range(-0.4, 0.6))
		var inward: float = -1.0 if origin.x >= 0.0 else 1.0
		var vel := Vector3(inward * randf_range(3.0, 14.0) + randf_range(-2.5, 2.5), randf_range(10.0, 21.0), randf_range(-1.5, 1.5))
		_confetti_nodes.append({"node": ball, "vel": vel, "life": 1.6})


func _tick_confetti(delta: float) -> void:
	var i: int = _confetti_nodes.size() - 1
	while i >= 0:
		var item: Dictionary = _confetti_nodes[i]
		var n: MeshInstance3D = item["node"]
		item["life"] = float(item["life"]) - delta
		if not is_instance_valid(n) or float(item["life"]) <= 0.0:
			if is_instance_valid(n):
				n.queue_free()
			_confetti_nodes.remove_at(i)
			i -= 1
			continue
		var v: Vector3 = item["vel"]
		v.y -= 28.0 * delta
		n.global_position += v * delta
		if n.global_position.y < 0.36:
			n.global_position.y = 0.36
			v.y = absf(v.y) * 0.58
			v.x *= 0.85
		item["vel"] = v
		var life_ratio: float = clampf(float(item["life"]) / 0.45, 0.0, 1.0)
		n.scale = Vector3.ONE * maxf(0.1, life_ratio)
		_confetti_nodes[i] = item
		i -= 1


## ── 8. 敌方赤红巨爪状态机（红光锁地 → B+LB 弹飞卡壳 2.2s → 抓人 0.4s 无伤挣脱）──
func _on_red_claw_commanded(phase_val: int) -> void:
	if red_claw_state != RedClawState.IDLE or (boss != null and boss.is_defeated):
		return
	red_claw_state = RedClawState.AIMING
	_red_state_timer = 0.90 if phase_val == 1 else 0.72
	if audio_chime != null:
		audio_chime.play_beetle_bell_ring()


## 检查当前是否能被玩家 B+LB 重钟弹飞卡壳（供实时检测与冒烟测试统一调用！）
func try_heavy_parry_red_claw(player_pos: Vector3) -> bool:
	var can_counter: bool = (
		red_claw_state == RedClawState.AIMING
		or red_claw_state == RedClawState.LOCKED
		or red_claw_state == RedClawState.DESCENDING
		or red_claw_state == RedClawState.GRABBING
	)
	if not can_counter:
		return false
	if absf(player_pos.x - red_claw_x) > RED_HEAVY_PARRY_RANGE_X:
		return false
	# 弹飞赤红巨爪并卡壳 2.2s + 震晕 Boss 1.8s！
	red_claw_state = RedClawState.JAMMED
	red_claw_jam_timer = RED_JAM_DURATION
	red_claw_parry_count += 1
	red_claw_x = clampf(red_claw_x + (3.2 if player_pos.x <= red_claw_x else -3.2), -12.8, 12.8)
	red_claw_y = minf(RED_IDLE_Y, red_claw_y + 2.8)
	if player != null:
		player._consume_parry_success()
		player._refill_normal_energy(player.max_normal_energy)
		player.gain_overcharge(1)
		player._flash_parry_ring(true, &"heavy")
		player.stats_changed.emit()
	if boss != null and not boss.is_defeated and not boss.is_claw_carried:
		boss.apply_stun(1.8, Vector3.ZERO)
	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()
		audio_chime.play_brass_band_snap()
	_on_camera_shake(0.38, 0.24)
	_on_hitstop(0.065)
	_spawn_confetti_burst(Vector3(red_claw_x, maxf(4.0, red_claw_y), 0.0), 6)
	_show_toast("当——！B+LB 重钟把赤红敌爪弹飞卡壳 2.2s！Boss 露出破绽！", Color(1.0, 0.86, 0.28))
	return true


func _tick_red_claw(delta: float, just_mash: bool, holding_mash: bool) -> void:
	# 实时监听玩家 B+LB 重钟弹反迎击赤红敌爪
	if player != null and player.get_active_parry_tier() == &"heavy":
		if try_heavy_parry_red_claw(player.global_position):
			return

	var p_x: float = player.global_position.x if player != null else 0.0
	var p_phase: int = boss.phase if boss != null else 1
	var track_spd: float = RED_TRACK_SPEED_P1 if p_phase == 1 else RED_TRACK_SPEED_P2

	match red_claw_state:
		RedClawState.IDLE:
			red_claw_x = move_toward(red_claw_x, RED_IDLE_X, 5.5 * delta)
			red_claw_y = move_toward(red_claw_y, RED_IDLE_Y, 8.0 * delta)

		RedClawState.AIMING:
			red_claw_x = move_toward(red_claw_x, clampf(p_x, -12.6, 12.6), track_spd * delta)
			red_claw_y = move_toward(red_claw_y, RED_IDLE_Y - 1.2, 6.0 * delta)
			_red_state_timer -= delta
			if _red_state_timer <= 0.0:
				red_claw_state = RedClawState.LOCKED
				_red_state_timer = 0.28

		RedClawState.LOCKED:
			_red_state_timer -= delta
			if _red_state_timer <= 0.0:
				red_claw_state = RedClawState.DESCENDING
				if audio_chime != null:
					audio_chime.play_iron_clang()

		RedClawState.DESCENDING:
			red_claw_y = move_toward(red_claw_y, 1.9, RED_DESCEND_SPEED * delta)
			if red_claw_y <= 1.92:
				red_claw_state = RedClawState.GRABBING
				_red_state_timer = 0.20
				_attempt_red_grab()

		RedClawState.GRABBING:
			_red_state_timer -= delta
			if _red_state_timer <= 0.0:
				if _player_held_by_red:
					red_claw_state = RedClawState.HOLDING_PLAYER
				else:
					red_claw_state = RedClawState.RETURNING

		RedClawState.HOLDING_PLAYER:
			red_claw_y = move_toward(red_claw_y, 7.6, 6.2 * delta)
			_red_grab_elapsed += delta
			if player != null:
				player.global_position = Vector3(red_claw_x, red_claw_y - 1.35, 0.0)
				player.velocity = Vector3.ZERO
			# 狂按 A/X 0.4s 瞬间无伤挣脱（点按 3 下或按住 0.4s 均稳妥挣脱，绝不罚站！）
			if just_mash:
				_red_escape_progress += 0.36
			elif holding_mash:
				_red_escape_progress += delta / RED_ESCAPE_HOLD_TIME
			if _red_escape_progress >= 1.0 or _red_grab_elapsed >= RED_ESCAPE_AUTO_CAP:
				_release_player_from_red_claw(true)
				red_claw_escape_count += 1
				red_claw_state = RedClawState.RETURNING
				if audio_chime != null:
					audio_chime.play_jelly_pulse(true)
				_show_toast("呼啦！0 伤敏捷挣脱赤红敌爪！", Color(0.46, 0.98, 1.0))

		RedClawState.RETURNING:
			red_claw_y = move_toward(red_claw_y, RED_IDLE_Y, 10.5 * delta)
			if absf(red_claw_y - RED_IDLE_Y) <= 0.05:
				red_claw_y = RED_IDLE_Y
				red_claw_state = RedClawState.IDLE

		RedClawState.JAMMED:
			red_claw_jam_timer = maxf(0.0, red_claw_jam_timer - delta)
			if red_claw_jam_timer <= 0.0:
				red_claw_state = RedClawState.RETURNING


func _attempt_red_grab() -> void:
	if player == null:
		return
	var in_reach: bool = absf(player.global_position.x - red_claw_x) <= 1.75 and player.global_position.y <= 3.2
	if not in_reach:
		return
	if player._invuln_timer > 0.0 or player.current_state == EevoPlayer.MoveState.DASH or player.current_state == EevoPlayer.MoveState.IRON_JET:
		_show_toast("冲刺闪过赤红敌爪！", Color(0.54, 0.96, 1.0))
		return
	# 零伤害抓取（D-06 无挫败）
	_player_held_by_red = true
	_red_escape_progress = 0.0
	_red_grab_elapsed = 0.0
	player.set_physics_process(false)
	player.velocity = Vector3.ZERO
	player.floor_snap_length = 0.0
	_show_toast("被抓住了！狂按 A / X（0.4s 无伤挣脱）！", Color(1.0, 0.56, 0.36))


func _release_player_from_red_claw(boost_up: bool) -> void:
	if not _player_held_by_red:
		return
	_player_held_by_red = false
	_red_escape_progress = 0.0
	_red_grab_elapsed = 0.0
	if player != null and is_instance_valid(player):
		player.set_physics_process(true)
		if boost_up:
			player.velocity = Vector3(0.0, 11.2, 0.0)
			player._air_dash_available = true
			player._invuln_timer = maxf(player._invuln_timer, 0.65)


## ── 9. 视觉刷新（钢索、钳口开合、落点光柱、红钮亮脉冲、氛围灯）──
func _update_button_visuals(delta: float) -> void:
	var pulse_gold: bool = ally_locked_on_boss and ally_claw_state == AllyClawState.IDLE
	for i in range(_button_caps.size()):
		_button_press_timers[i] = maxf(0.0, _button_press_timers[i] - delta)
		var pressed: bool = _button_press_timers[i] > 0.0
		_button_caps[i].position.y = lerpf(_button_caps[i].position.y, 0.16 if pressed else 0.34, minf(1.0, delta * 22.0))
		if pulse_gold:
			_button_bezel_mats[i].emission = Color(1.0, 0.88, 0.24)
			_button_bezel_mats[i].emission_energy_multiplier = 2.6 + 0.8 * sin(_anim_time * 16.0)
			_button_mats[i].emission_energy_multiplier = 2.4 + 0.6 * sin(_anim_time * 16.0)
		else:
			_button_bezel_mats[i].emission = Color(0.28, 0.90, 0.96)
			_button_bezel_mats[i].emission_energy_multiplier = 0.85
			_button_mats[i].emission_energy_multiplier = 1.25


func _update_claw_visuals(delta: float) -> void:
	# 友军青蓝巨爪
	if _ally_root != null:
		_ally_root.position = Vector3(ally_claw_x, ally_claw_y, 0.15)
		var cable_h: float = maxf(0.5, RAIL_Y - ally_claw_y)
		_ally_cable.scale = Vector3(1.0, cable_h, 1.0)
		_ally_cable.position = Vector3(ally_claw_x, ally_claw_y + cable_h * 0.5, 0.15)

		var ally_closed: bool = (
			ally_claw_state == AllyClawState.GRABBING
			or ally_claw_state == AllyClawState.LIFTING
			or ally_claw_state == AllyClawState.CARRYING
		)
		var target_jaw: float = 0.20 if ally_closed else -0.46
		_ally_jaw_l.rotation.z = lerp_angle(_ally_jaw_l.rotation.z, target_jaw, minf(1.0, delta * 18.0))
		_ally_jaw_r.rotation.z = lerp_angle(_ally_jaw_r.rotation.z, -target_jaw, minf(1.0, delta * 18.0))
		_ally_prize_mesh.visible = ally_holding_prize

		var show_ally_beam: bool = ally_claw_state == AllyClawState.IDLE or ally_claw_state == AllyClawState.DESCENDING
		_ally_beam.visible = show_ally_beam
		_ally_target_ring.visible = show_ally_beam
		if show_ally_beam:
			var beam_h: float = maxf(0.5, ally_claw_y)
			_ally_beam.scale = Vector3(1.0, beam_h, 1.0)
			_ally_beam.position = Vector3(ally_claw_x, beam_h * 0.5, 0.15)
			_ally_target_ring.position = Vector3(ally_claw_x, 0.12, 0.15)
			if ally_locked_on_boss:
				_ally_beam_mat.albedo_color = Color(1.0, 0.90, 0.28, 0.28 + 0.08 * sin(_anim_time * 18.0))
				_ally_target_ring_mat.albedo_color = Color(1.0, 0.90, 0.28, 0.95)
			else:
				_ally_beam_mat.albedo_color = Color(0.24, 0.92, 0.98, 0.16)
				_ally_target_ring_mat.albedo_color = Color(0.24, 0.92, 0.98, 0.72)

	# 敌方赤红巨爪
	if _red_root != null:
		var red_z: float = -0.25 if red_claw_state == RedClawState.IDLE else 0.0
		_red_root.position = Vector3(red_claw_x, red_claw_y, red_z)
		_red_root.rotation.z = sin(_anim_time * 18.0) * 0.28 if red_claw_state == RedClawState.JAMMED else 0.0
		var r_cable_h: float = maxf(0.5, RAIL_Y - red_claw_y)
		_red_cable.scale = Vector3(1.0, r_cable_h, 1.0)
		_red_cable.position = Vector3(red_claw_x, red_claw_y + r_cable_h * 0.5, red_z)

		var red_closed: bool = (
			red_claw_state == RedClawState.GRABBING
			or red_claw_state == RedClawState.HOLDING_PLAYER
		)
		var r_target_jaw: float = 0.20 if red_closed else -0.46
		_red_jaw_l.rotation.z = lerp_angle(_red_jaw_l.rotation.z, r_target_jaw, minf(1.0, delta * 18.0))
		_red_jaw_r.rotation.z = lerp_angle(_red_jaw_r.rotation.z, -r_target_jaw, minf(1.0, delta * 18.0))

		var show_red_beam: bool = (
			red_claw_state == RedClawState.AIMING
			or red_claw_state == RedClawState.LOCKED
			or red_claw_state == RedClawState.DESCENDING
		)
		_red_beam.visible = show_red_beam
		_red_target_ring.visible = show_red_beam
		if show_red_beam:
			var rb_h: float = maxf(0.5, red_claw_y)
			_red_beam.scale = Vector3(1.0, rb_h, 1.0)
			_red_beam.position = Vector3(red_claw_x, rb_h * 0.5, 0.0)
			_red_target_ring.position = Vector3(red_claw_x, 0.14, 0.0)
			var lock_flash: bool = red_claw_state == RedClawState.LOCKED or red_claw_state == RedClawState.DESCENDING
			var alpha: float = (0.34 + 0.12 * sin(_anim_time * 32.0)) if lock_flash else 0.18
			_red_beam_mat.albedo_color = Color(1.0, 0.18, 0.16, alpha)
			_red_target_ring_mat.albedo_color = Color(1.0, 0.24, 0.18, 0.96 if lock_flash else 0.72)


func _update_hall_lighting(delta: float) -> void:
	var pulse: float = 2.4 + 0.6 * sin(_anim_time * 4.5)
	for gm in _chute_glow_mats:
		gm.emission_energy_multiplier = pulse
	if hall_light != null:
		var target_col: Color = Color(1.0, 0.78, 0.74) if (boss != null and boss.phase == 2) else _base_light_color
		hall_light.light_color = hall_light.light_color.lerp(target_col, minf(1.0, delta * 3.0))


func _update_camera_shake(delta: float) -> void:
	if camera == null:
		return
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var falloff: float = _shake_timer / maxf(0.01, _shake_duration)
		camera.h_offset = randf_range(-1.0, 1.0) * _shake_strength * falloff
		camera.v_offset = randf_range(-1.0, 1.0) * _shake_strength * falloff
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0


## ── 10. 重打复位 / D-72 高位脱战 / 信号回调 ──
func reset_fight() -> void:
	_release_player_from_red_claw(false)
	Engine.time_scale = 1.0
	_hitstop_active = false

	# 清理所有飞散彩球与残留弹幕
	for item in _confetti_nodes:
		var n: Node = item.get("node")
		if is_instance_valid(n):
			n.queue_free()
	_confetti_nodes.clear()
	for orb in _prize_orbs:
		if is_instance_valid(orb):
			orb.queue_free()
	_prize_orbs.clear()
	for p in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if is_instance_valid(p):
			p.queue_free()

	ally_claw_state = AllyClawState.IDLE
	ally_claw_x = -2.2
	ally_claw_y = ALLY_IDLE_Y
	ally_homing_active = false
	ally_homing_timer = 0.0
	ally_locked_on_boss = false
	ally_holding_boss = false
	ally_holding_prize = false
	ally_grab_attempts = 0
	ally_grab_success_count = 0
	ally_miss_prize_count = 0
	chute_slam_count = 0
	_next_prize_idx = 0
	_ally_state_timer = 0.0

	red_claw_state = RedClawState.IDLE
	red_claw_x = RED_IDLE_X
	red_claw_y = RED_IDLE_Y
	red_claw_jam_timer = 0.0
	red_claw_parry_count = 0
	red_claw_escape_count = 0
	_red_state_timer = 0.0

	if player != null:
		player.reset_for_playground(PLAYER_START_POS)
		player.collision_mask = 3
	if boss != null:
		boss.force_retry_reset()

	_update_claw_visuals(0.016)
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("已重置双爪夹宝厅！左右/Y 校轨 → 砸红钮夹飞 Boss！", Color(0.46, 0.96, 1.0))


func _on_escape_entered(body: Node3D) -> void:
	if body == player:
		_player_in_escape_zone = true
		_show_toast("高位安全退门：按 [T] 脱战返回大厅", Color(0.46, 0.96, 1.0))


func _on_escape_exited(body: Node3D) -> void:
	if body == player:
		_player_in_escape_zone = false


func _escape_to_hub() -> void:
	_release_player_from_red_claw(false)
	Engine.time_scale = 1.0
	if boss != null and not boss.permanently_defeated:
		boss.force_retry_reset()
	var switcher := get_node_or_null("/root/SceneSwitcher")
	if switcher != null and switcher.has_method("goto_scene"):
		switcher.call("goto_scene", "res://scenes/proto_hub.tscn")
	else:
		get_tree().change_scene_to_file("res://scenes/proto_hub.tscn")


func _on_camera_shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = duration
	_shake_timer = maxf(_shake_timer, duration)


func _on_hitstop(duration: float) -> void:
	if _hitstop_active or (player != null and player.has_swallowed_projectile):
		return
	_hitstop_active = true
	Engine.time_scale = 0.08
	await get_tree().create_timer(duration, true, false, true).timeout
	_hitstop_active = false
	if player == null or not player.has_swallowed_projectile:
		Engine.time_scale = 1.0


func _on_respawn_flash() -> void:
	if flash_overlay == null:
		return
	var tw := create_tween()
	flash_overlay.color = Color(0.92, 0.96, 1.0, 0.0)
	tw.tween_property(flash_overlay, "color:a", 0.72, 0.14)
	tw.tween_property(flash_overlay, "color:a", 0.0, 0.24)


func _on_boss_hp_changed(_hp: int, _max_hp: int, _phase: int) -> void:
	_refresh_boss_hud()


func _on_boss_phase_changed(_new_phase: int) -> void:
	_refresh_boss_hud()


func _on_boss_defeated() -> void:
	_refresh_boss_hud()
	_spawn_confetti_burst(Vector3(0.0, 4.5, 0.0), 20)
	_show_toast("★ 夹宝通关！扭蛋顽童送出纪念彩球（按 R 可再玩）", Color(1.0, 0.92, 0.36))


## ── 11. HUD 刷新 ──
func _build_hp_pips() -> void:
	if hp_row == null:
		return
	for child in hp_row.get_children():
		child.queue_free()
	_hp_pips.clear()
	for _i in range(EevoPlayer.MAX_HP):
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(22, 13)
		pip.color = Color(0.35, 0.95, 1.0)
		hp_row.add_child(pip)
		_hp_pips.append(pip)


func _refresh_player_hud() -> void:
	if player == null:
		return
	for i in range(_hp_pips.size()):
		_hp_pips[i].color = Color(0.92, 0.35, 0.26) if i < player.hp else Color(0.22, 0.25, 0.32, 0.7)
	if energy_bar != null:
		energy_bar.max_value = maxf(1.0, player.max_normal_energy)
		energy_bar.value = player.normal_energy
	if energy_label != null:
		energy_label.text = "%d" % int(roundf(player.normal_energy))
	if overcharge_text != null:
		overcharge_text.text = "爆槽 %.1f / %d" % [player.overcharge_energy / 100.0, player.overcharge_max]
	if state_label != null:
		if _player_held_by_red:
			state_label.text = "状态：被红爪抓起！狂按 A / X 无伤挣脱！"
		else:
			state_label.text = "状态：" + player.get_state_label_text()


func _refresh_boss_hud() -> void:
	if boss == null:
		return
	if boss_hp_bar != null:
		boss_hp_bar.max_value = boss.max_hp
		boss_hp_bar.value = boss.hp
	if boss_hp_text != null:
		boss_hp_text.text = "%d / %d" % [boss.hp, boss.max_hp]
	if boss_phase_label != null:
		if boss.is_defeated:
			boss_phase_label.text = "✓ 夹宝通关"
			boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.38))
		elif boss.phase == 2:
			boss_phase_label.text = "P2 · 绯红双爪"
			boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.36, 0.26))
		else:
			boss_phase_label.text = "P1 · 碧港试抓"
			boss_phase_label.add_theme_color_override("font_color", Color(0.42, 0.96, 0.88))
	if ally_status_label != null:
		if ally_holding_boss:
			ally_status_label.text = "青爪：拎高 12m! 踹击!"
			ally_status_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.28))
		elif ally_locked_on_boss:
			ally_status_label.text = "青爪：★已锁 Boss!"
			ally_status_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.30))
		else:
			ally_status_label.text = "青爪：就绪 (左右/Y 移)"
			ally_status_label.add_theme_color_override("font_color", Color(0.42, 0.96, 1.0))
	if red_status_label != null:
		match red_claw_state:
			RedClawState.JAMMED:
				red_status_label.text = "红爪：卡壳 %.1fs!" % red_claw_jam_timer
				red_status_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.28))
			RedClawState.AIMING, RedClawState.LOCKED, RedClawState.DESCENDING:
				red_status_label.text = "红爪：预警! [B+LB]!"
				red_status_label.add_theme_color_override("font_color", Color(1.0, 0.32, 0.26))
			RedClawState.HOLDING_PLAYER:
				red_status_label.text = "红爪：狂按 A/X 挣脱!"
				red_status_label.add_theme_color_override("font_color", Color(1.0, 0.56, 0.30))
			_:
				red_status_label.text = "红爪：待机"
				red_status_label.add_theme_color_override("font_color", Color(0.86, 0.62, 0.62))
	if boss_state_label != null:
		boss_state_label.text = boss.get_state_display_text()


func _show_toast(message: String, color: Color) -> void:
	if toast_label == null:
		return
	toast_label.text = message
	toast_label.add_theme_color_override("font_color", color)
	_toast_timer = 3.2


func _create_cjk_system_font() -> SystemFont:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray([
		"PingFang SC",
		"Hiragino Sans GB",
		"Heiti SC",
		"STHeiti",
		"Noto Sans CJK SC",
		"Arial Unicode MS",
	])
	return sf


func _apply_cjk_system_font() -> void:
	if _sys_font == null:
		return
	var hud_node := get_node_or_null("HUD")
	if hud_node != null:
		_apply_font_recursive(hud_node, _sys_font)
	for n in get_tree().get_nodes_in_group(&"cjk_label3d"):
		if n is Label3D:
			(n as Label3D).font = _sys_font


func _apply_font_recursive(node: Node, font: Font) -> void:
	if node is Label:
		(node as Label).add_theme_font_override("font", font)
	elif node is Button:
		(node as Button).add_theme_font_override("font", font)
	for child in node.get_children():
		_apply_font_recursive(child, font)
