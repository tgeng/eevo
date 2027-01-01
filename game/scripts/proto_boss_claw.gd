extends Node3D

## F12「爪子 Boss（D-83 / D-84 单只中立摇铃巨爪版）」工业修船大厅总控
## 场地：34.0m × 18.0m 1.0g 增压工业修船舱（X ∈ [-17, 17], Y ∈ [0, 18]）
## - 左坑（x = -13.0）：「高压电弧槽」（青蓝电栅）；右坑（x = +13.0）：「高温压机槽」（橙红热熔）
## - 两侧内缘均设 D-40 黄铜防滚挡边（x = ±11.15, h = 0.58m），滚铁球永不误掉坑！
## - 顶部唯一黄色龙门天车导轨（y = 14.8m，全覆盖 [-16.8, +16.8] 零盲区）+ 1 只 100% 中立巨爪
## - D-84：撞击 Boss（B+RB / 黑铁球 / B+LB / 废料箱撞爆）且爪子就绪 → 立刻红激光锁玩家；
##   慢速走跳无法甩脱，仅高速爆发位移（RB/B+RB/弹橙墙/RT/≥14 m/s）能钉住激光反诱砸 Boss！
## - 高位退门（D-77）：(-15.7, 11.4, 0.0) 按住 RT 0.6s 撤离，地面零误触出口！

const HALL_MIN_X: float = -17.0
const HALL_MAX_X: float = 17.0
const DECK_SAFE_MIN_X: float = -10.2
const DECK_SAFE_MAX_X: float = 10.2
const RAIL_Y: float = 14.8
const CLAW_MIN_X: float = -13.0
const CLAW_MAX_X: float = 13.0
const CLAW_IDLE_Y: float = 12.2
const CLAW_REST_LENGTH: float = 2.6
const CLAW_DROP_Y: float = 2.05
const CLAW_DRAG_Y: float = 2.05
const CLAW_DESCEND_SPEED: float = 68.0
const CLAW_RISE_SPEED: float = 17.5
const CLAW_MAX_AIM_ANGLE_DEG: float = 58.0
const CLAW_MAX_AIM_ANGLE: float = deg_to_rad(CLAW_MAX_AIM_ANGLE_DEG)

const PIT_LEFT_X: float = -13.0
const PIT_RIGHT_X: float = 13.0
const CURB_LEFT_X: float = -11.15
const CURB_RIGHT_X: float = 11.15
const CURB_HEIGHT: float = 0.58

const CLAW_PATROL_SPEED_P1: float = 3.2
const CLAW_PATROL_SPEED_P2: float = 4.2
const CLAW_SEEK_SPEED_P1: float = 9.5
const CLAW_SEEK_SPEED_P2: float = 12.0
const SEEK_HOLD_DURATION: float = 1.30
const CLAW_ANGLE_TRACK_SPEED: float = 13.5
const CLAW_LOCK_TRACK_SPEED: float = 28.0
const LOCK_HOLD_P1: float = 0.68
const LOCK_HOLD_P2: float = 0.55
const DROP_WINDUP_P1: float = 0.50
const DROP_WINDUP_P2: float = 0.44
const BREAK_LOCK_DROP_WINDUP_P1: float = 0.42
const BREAK_LOCK_DROP_WINDUP_P2: float = 0.36
const PARRY_FLASH_P1: float = 0.38
const PARRY_FLASH_P2: float = 0.34
const DRAG_DURATION: float = 1.35

const COOLDOWN_MISS_P1: float = 3.0
const COOLDOWN_MISS_P2: float = 2.4
const COOLDOWN_CRATE: float = 4.5
const COOLDOWN_PLAYER_OR_PARRIED: float = 4.0
const COOLDOWN_BOSS: float = 5.5

const CLAW_TARGET_FRAME_WIDTH: float = 4.2
const CLAW_GRAB_HALF_WIDTH: float = 2.1
const CLAW_PARRY_DEFLECT_DIST: float = 4.5
const BREAK_LOCK_SPEED_THRESHOLD: float = 15.5
const BREAK_LOCK_VERTICAL_BURST_SPEED: float = 18.0
const OVERLOAD_SWITCH_INTERVAL: float = 6.0
const OVERHEAD_BELL_RADIUS: float = 2.4
const OVERHEAD_BELL_COOLDOWN_P1: float = 4.8
const OVERHEAD_BELL_COOLDOWN_P2: float = 3.6

const CRATE_HALF_W: float = 0.78
const CRATE_HALF_H: float = 0.65
const CRATE_RESPAWN_DELAY: float = 7.0
const CRATE_HIT_BOSS_SPEED: float = 4.5
const CRATE_DEFAULT_SPAWNS: Array[float] = [-2.4, 1.4]

const BASE_CHAMBER_GRAVITY: float = 34.0
const PLAYER_START_POS := Vector3(-7.4, 0.85, 0.0)
const PLAYER_SAFE_CENTER := Vector3(0.0, 1.45, 0.0)
const ESCAPE_HOLD_DURATION: float = 0.60
const OPENING_DEMO_DURATION: float = 1.85

enum ClawState {
	PATROL,
	SEEK_NOISE,
	LASER_LOCK_PLAYER,
	DROP_WINDUP,
	GRAB_CHECK,
	DRAG_TO_PIT,
	COOLDOWN,
}

@onready var camera: Camera3D = $Camera3D
@onready var hall_light: DirectionalLight3D = $DirectionalLight3D
@onready var audio_chime: AudioChime = $AudioChime
@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: BossClaw = $BossClaw
@onready var decor_root: Node3D = $BayDecor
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
@onready var claw_status_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/ClawStatusLabel
@onready var pit_status_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/PitStatusLabel
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var retry_button: Button = $HUD/TopRight/RetryButton
@onready var primary_hint_label: Label = $HUD/TopCenterBanner/Panel/VBox/PrimaryHintLabel
@onready var env_badge_label: Label = $HUD/TopCenterBanner/Panel/VBox/EnvBadgeLabel
@onready var escape_text_label: Label3D = $ClawParts/EscapeZone/EscapeText

# 唯一中立摇铃巨爪状态（对外可读，供冒烟测试与 HUD 查询）
var claw_state: ClawState = ClawState.PATROL
var claw_x: float = 0.0 # 天车导轨滑车 X（锁定时冻结不动！）
var claw_y: float = CLAW_IDLE_Y # 爪毂实时世界 Y
var claw_aim_angle: float = 0.0 # 0 = 垂直向下；+右斜，-左斜（限制 ±58°）
var claw_ext_len: float = CLAW_REST_LENGTH # 伸缩臂当前伸出长度
var is_angled_lock: bool = false # true = 锁定目标斜瞄；false = 空抓/Y 垂直直落
var claw_tip_pos: Vector3 = Vector3(0.0, CLAW_IDLE_Y, 0.0) # 爪毂当前世界坐标
var grab_target_pos: Vector3 = Vector3(0.0, 0.0, 0.0) # 激光/爪尖实际落点坐标
var claw_patrol_dir: float = 1.0
var claw_holding: StringName = &"" # &"" / &"boss" / &"crate"
var claw_cooldown_timer: float = 0.0
var claw_noise_target_x: float = 0.0
var claw_drop_windup_left: float = 0.0
var claw_descending: bool = false
var claw_laser_pinned: bool = false
var claw_lock_timer: float = 0.0
var claw_drag_elapsed: float = 0.0
var claw_drag_start_x: float = 0.0
var claw_drag_target_pit_x: float = PIT_RIGHT_X
var claw_held_crate_idx: int = -1

# P2 轮流过载槽位（-1 表示 P1 无过载，0 = 左电弧槽，1 = 右压机槽）
var overloaded_pit_idx: int = -1
var overload_switch_timer: float = OVERLOAD_SWITCH_INTERVAL

# D-85 / D-92 舱室生态参数（默认 1.0g 增压）
var chamber_gravity_ratio: float = 1.0
var chamber_in_vacuum: bool = false

# 统计指标（方便 HUD 与冒烟测试校验）
var claw_drop_count: int = 0
var chime_ignored_busy_count: int = 0
var laser_lock_count: int = 0
var laser_break_count: int = 0
var noise_seek_count: int = 0
var player_slam_noise_count: int = 0
var parry_dodge_count: int = 0
var heavy_deflect_count: int = 0
var boss_grab_count: int = 0
var player_grab_count: int = 0
var crate_grab_count: int = 0
var crate_boss_hit_count: int = 0
var pit_slam_count: int = 0
var last_pit_slam_damage: int = 0

var _seek_hold_timer: float = 0.0
var _target_ext_len: float = 12.75
var _lock_break_grace_timer: float = 0.0
var _pendulum_swing_timer: float = 0.0
var _pendulum_swing_dir: float = 1.0
var _prev_player_on_floor: bool = true
var _prev_player_vy: float = 0.0
var _prev_player_heavy: bool = false
var _player_slam_cooldown: float = 0.0
var _overhead_bell_cd: float = 0.0
var _prev_retry_down: bool = false
var _prev_attack_down: bool = false
var _parry_flash_pinged: bool = false
var _opening_demo_timer: float = OPENING_DEMO_DURATION
var _player_in_escape_zone: bool = false
var _escape_hold_timer: float = 0.0
var _intro_timer: float = 3.5
var _toast_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_duration: float = 0.0
var _shake_strength: float = 0.0
var _hitstop_active: bool = false
var _anim_time: float = 0.0
var _spark_timer: float = 0.0
var _base_light_color: Color = Color(1.0, 0.94, 0.84)

# 带轮废料箱池（最多 2 个，均带亮橙色标准吊环！）
var _crates: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _noise_rings: Array[Dictionary] = []
var _hp_pips: Array[ColorRect] = []
var _sys_font: SystemFont

# 场景动态节点引用（天车滑车 → 旋转炮塔 → 伸缩臂/钢索/红激光 + 爪毂，数学上 100% 共线不断裂！）
var _claw_carriage: Node3D
var _claw_turret: Node3D
var _claw_sleeve: MeshInstance3D
var _claw_root: Node3D
var _claw_cable: MeshInstance3D
var _claw_jaw_l: Node3D
var _claw_jaw_r: Node3D
var _claw_beacon_mat: StandardMaterial3D
var _claw_laser_col: MeshInstance3D
var _claw_laser_mat: StandardMaterial3D
var _claw_parry_ring: MeshInstance3D
var _claw_parry_ring_target: MeshInstance3D
var _claw_parry_ring_mat: StandardMaterial3D
var _claw_floor_frame: Node3D
var _claw_floor_frame_mat: StandardMaterial3D
var _claw_brass_arc: MeshInstance3D
var _claw_brass_arc_mat: StandardMaterial3D
var _claw_y_hint: Label3D
var _demo_guide_beam: MeshInstance3D
var _demo_guide_mat: StandardMaterial3D
var _demo_badge: Label3D
var _rail_arrows: Array[MeshInstance3D] = []
var _rail_arrow_mat: StandardMaterial3D
var _pit_mats: Array[StandardMaterial3D] = []
var _pit_labels: Array[Label3D] = []


func _ready() -> void:
	_sys_font = _create_cjk_system_font()
	_base_light_color = hall_light.light_color if hall_light != null else Color.WHITE

	_build_industrial_bay()
	_build_pits_and_curbs()
	_build_gantry_rail()
	_build_single_neutral_claw()
	_build_scrap_crates()
	_build_hp_pips()
	_apply_cjk_system_font()

	if player != null:
		player.collision_mask = 1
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
		boss.set_claw_busy_checker(_is_claw_busy_for_boss)
		boss.hp_changed.connect(_on_boss_hp_changed)
		boss.phase_changed.connect(_on_boss_phase_changed)
		boss.noise_emitted.connect(notify_noise)
		boss.bell_rung.connect(_on_boss_bell_rung)
		boss.impact_hit_received.connect(_on_boss_impact_hit)
		boss.boss_feedback.connect(_show_toast)
		boss.camera_shake_requested.connect(_on_camera_shake)
		boss.hitstop_requested.connect(_on_hitstop)
		boss.shockwave_requested.connect(_spawn_floor_shockwave)
		boss.defeated_signal.connect(_on_boss_defeated)
		boss.wake_up()

	if escape_zone != null:
		escape_zone.body_entered.connect(_on_escape_entered)
		escape_zone.body_exited.connect(_on_escape_exited)

	if retry_button != null:
		retry_button.pressed.connect(reset_fight)

	if camera != null:
		camera.position = Vector3(0.0, 8.8, 28.5)
		camera.rotation = Vector3.ZERO
		camera.fov = 42.0

	_refresh_player_hud()
	_refresh_boss_hud()
	_update_env_badge()
	_update_claw_visuals(0.016)
	_show_toast("单爪天车：[Y] 垂直落 · [B] 砸地引红激光锁 · 撞击/摇铃停步斜瞄！", Color(1.0, 0.88, 0.34))


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_intro_timer = maxf(0.0, _intro_timer - delta)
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

	# D-77 高位撤离门：仅站在高位门龛并持续按住 RT 0.6s 才退出（附进度显示防误解）
	if _player_in_escape_zone and Input.is_action_pressed(&"tether_magnet"):
		_escape_hold_timer += delta
		if escape_text_label != null:
			escape_text_label.text = "撤离中 %d%%" % int(roundf(clampf(_escape_hold_timer / ESCAPE_HOLD_DURATION, 0.0, 1.0) * 100.0))
		if _escape_hold_timer >= ESCAPE_HOLD_DURATION:
			_escape_to_hub()
			return
	else:
		_escape_hold_timer = 0.0
		if escape_text_label != null and escape_text_label.text != "按住 RT 撤离":
			escape_text_label.text = "按住 RT 撤离"

	# D-60 真时停时冻结舞台逻辑，确保 360° 瞄准绝对稳定
	if player != null and player.has_swallowed_projectile:
		_update_camera_shake(delta)
		return

	_opening_demo_timer = maxf(0.0, _opening_demo_timer - delta)
	_tick_overload_pits(delta)
	_check_player_heavy_slam(delta)
	_tick_claw(delta)
	_tick_crates(delta)
	_tick_sparks(delta)
	_tick_noise_rings(delta)
	_update_claw_visuals(delta)
	_update_rail_arrows(delta)
	_update_hall_lighting(delta)
	_update_camera_shake(delta)
	_refresh_boss_hud()


## ── 1. 构建 34×18m 硬核修船工业舱装饰（去玩具化，零扭蛋球！）──
func _build_industrial_bay() -> void:
	if decor_root == null:
		return
	var girder_mat := StandardMaterial3D.new()
	girder_mat.albedo_color = Color(0.16, 0.20, 0.25)
	girder_mat.metallic = 0.64
	girder_mat.roughness = 0.44

	var pipe_mat := StandardMaterial3D.new()
	pipe_mat.albedo_color = Color(0.28, 0.26, 0.22)
	pipe_mat.metallic = 0.52
	pipe_mat.roughness = 0.52

	# 工业工字钢立柱
	var pillar_mesh := BoxMesh.new()
	pillar_mesh.size = Vector3(0.68, 18.0, 0.72)
	for px in [-14.0, -7.0, 0.0, 7.0, 14.0]:
		var p := MeshInstance3D.new()
		p.mesh = pillar_mesh
		p.position = Vector3(px, 9.0, -4.1)
		p.set_surface_override_material(0, girder_mat)
		decor_root.add_child(p)

	# 水平管道与检修桁架
	var pipe_mesh := CylinderMesh.new()
	pipe_mesh.top_radius = 0.24
	pipe_mesh.bottom_radius = 0.24
	pipe_mesh.height = 35.0
	for py in [5.4, 9.8, 16.6]:
		var pipe := MeshInstance3D.new()
		pipe.mesh = pipe_mesh
		pipe.rotation = Vector3(0.0, 0.0, PI * 0.5)
		pipe.position = Vector3(0.0, py, -3.5)
		pipe.set_surface_override_material(0, pipe_mat)
		decor_root.add_child(pipe)

	# 柔和暖钠顶灯光束
	var shaft_mat := StandardMaterial3D.new()
	shaft_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shaft_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shaft_mat.albedo_color = Color(1.0, 0.84, 0.52, 0.065)
	var shaft_mesh := BoxMesh.new()
	shaft_mesh.size = Vector3(3.6, 20.0, 0.1)
	for sx in [-8.5, 0.0, 8.5]:
		var sh := MeshInstance3D.new()
		sh.mesh = shaft_mesh
		sh.position = Vector3(sx, 9.2, -3.2)
		sh.rotation = Vector3(0.0, 0.0, -0.14)
		sh.set_surface_override_material(0, shaft_mat)
		decor_root.add_child(sh)

	# 中央油污甲板标线（提示 B+LB 借力滑退防滑区）
	var oil_mat := StandardMaterial3D.new()
	oil_mat.albedo_color = Color(0.09, 0.11, 0.13)
	oil_mat.roughness = 0.18
	oil_mat.metallic = 0.45
	var oil_strip := MeshInstance3D.new()
	var om := BoxMesh.new()
	om.size = Vector3(19.6, 0.05, 3.0)
	oil_strip.mesh = om
	oil_strip.position = Vector3(0.0, 0.025, 0.0)
	oil_strip.set_surface_override_material(0, oil_mat)
	decor_root.add_child(oil_strip)


## ── 2. 构建左右双工业槽 + D-40 黄铜防滚挡边（绝无深渊摔死！）──
func _build_pits_and_curbs() -> void:
	_pit_mats.clear()
	_pit_labels.clear()

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.88, 0.68, 0.26)
	brass_mat.metallic = 0.82
	brass_mat.roughness = 0.26

	var specs: Array[Dictionary] = [
		{"name": "HighArcPitL", "x": PIT_LEFT_X, "curb_x": CURB_LEFT_X, "outer_x": -15.0, "color": Color(0.18, 0.86, 1.0), "label": "高压电弧槽"},
		{"name": "HighTempPitR", "x": PIT_RIGHT_X, "curb_x": CURB_RIGHT_X, "outer_x": 15.0, "color": Color(1.0, 0.36, 0.10), "label": "高温压机槽"},
	]

	for i in range(specs.size()):
		var sp: Dictionary = specs[i]
		var holder := Node3D.new()
		holder.name = String(sp["name"])
		holder.position = Vector3(float(sp["x"]), 0.0, 0.0)
		parts_root.add_child(holder)

		var gmat := StandardMaterial3D.new()
		var base_c: Color = sp["color"]
		gmat.albedo_color = base_c
		gmat.emission_enabled = true
		gmat.emission = base_c
		gmat.emission_energy_multiplier = 2.2
		_pit_mats.append(gmat)

		var grate := MeshInstance3D.new()
		var gm := BoxMesh.new()
		gm.size = Vector3(3.4, 0.26, 2.8)
		grate.mesh = gm
		grate.position = Vector3(0.0, 0.13, 0.0)
		grate.set_surface_override_material(0, gmat)
		holder.add_child(grate)

		# 工业护栏栅条
		var bar_mat := StandardMaterial3D.new()
		bar_mat.albedo_color = Color(0.14, 0.16, 0.19)
		bar_mat.metallic = 0.72
		bar_mat.roughness = 0.42
		var bar_m := BoxMesh.new()
		bar_m.size = Vector3(0.12, 0.30, 2.9)
		for bx in [-1.2, -0.4, 0.4, 1.2]:
			var bar := MeshInstance3D.new()
			bar.mesh = bar_m
			bar.position = Vector3(bx, 0.17, 0.0)
			bar.set_surface_override_material(0, bar_mat)
			holder.add_child(bar)

		# D-40 黄铜防滚安全挡边（物理 SOLID(0)，铁球滚到这里稳稳刹住！）
		var curb := WallSurface.new()
		curb.name = "BrassSafetyCurbL" if i == 0 else "BrassSafetyCurbR"
		curb.surface_kind = WallSurface.SurfaceKind.SOLID
		curb.add_to_group(&"d40_safety_curbs")
		curb.position = Vector3(float(sp["curb_x"]), CURB_HEIGHT * 0.5, 0.0)
		parts_root.add_child(curb)

		var c_col := CollisionShape3D.new()
		var c_box := BoxShape3D.new()
		c_box.size = Vector3(0.38, CURB_HEIGHT, 3.2)
		c_col.shape = c_box
		curb.add_child(c_col)

		var c_mesh := MeshInstance3D.new()
		var c_bm := BoxMesh.new()
		c_bm.size = Vector3(0.38, CURB_HEIGHT, 3.2)
		c_mesh.mesh = c_bm
		c_mesh.set_surface_override_material(0, brass_mat)
		curb.add_child(c_mesh)

		# 外侧装饰黄铜收边
		var outer_lip := MeshInstance3D.new()
		var ol_m := BoxMesh.new()
		ol_m.size = Vector3(0.28, 0.42, 3.0)
		outer_lip.mesh = ol_m
		outer_lip.position = Vector3(float(sp["outer_x"]), 0.21, 0.0)
		outer_lip.set_surface_override_material(0, brass_mat)
		parts_root.add_child(outer_lip)

		var lbl := Label3D.new()
		lbl.text = "%s (-18)" % String(sp["label"])
		lbl.position = Vector3(0.0, 1.45, 0.55)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.modulate = base_c.lightened(0.35)
		lbl.outline_size = 6
		lbl.outline_modulate = Color(0.04, 0.06, 0.08, 0.95)
		lbl.font_size = 24
		lbl.pixel_size = 0.01
		lbl.add_to_group(&"cjk_label3d")
		holder.add_child(lbl)
		_pit_labels.append(lbl)


## ── 3. 顶部唯一黄色龙门天车导轨（y = 14.8m，全覆盖 [-16.8, +16.8] 零盲区）──
func _build_gantry_rail() -> void:
	_rail_arrows.clear()
	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color(0.95, 0.72, 0.14)
	rail_mat.metallic = 0.54
	rail_mat.roughness = 0.34

	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.14, 0.17, 0.21)
	dark_mat.metallic = 0.72
	dark_mat.roughness = 0.42

	var beam := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(33.6, 0.95, 1.8)
	beam.mesh = bm
	beam.position = Vector3(0.0, RAIL_Y + 0.52, 0.0)
	beam.set_surface_override_material(0, rail_mat)
	decor_root.add_child(beam)

	var flange := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(33.6, 0.24, 2.2)
	flange.mesh = fm
	flange.position = Vector3(0.0, RAIL_Y - 0.06, 0.0)
	flange.set_surface_override_material(0, dark_mat)
	decor_root.add_child(flange)

	# 沿轨流动方向指示箭头（零文字展示巨爪行进方向！）
	_rail_arrow_mat = StandardMaterial3D.new()
	_rail_arrow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rail_arrow_mat.albedo_color = Color(1.0, 0.94, 0.58, 0.95)
	var arrow_mesh := CylinderMesh.new()
	arrow_mesh.top_radius = 0.0
	arrow_mesh.bottom_radius = 0.30
	arrow_mesh.height = 0.56
	for i in range(11):
		var a := MeshInstance3D.new()
		a.mesh = arrow_mesh
		a.position = Vector3(lerpf(-15.0, 15.0, float(i) / 10.0), RAIL_Y + 0.52, 0.96)
		a.rotation = Vector3(0.0, 0.0, -PI * 0.5)
		a.set_surface_override_material(0, _rail_arrow_mat)
		decor_root.add_child(a)
		_rail_arrows.append(a)


## ── 4. 构建全场唯一 1 只中立摇铃天车巨爪（滑车 + 可旋转斜瞄炮塔 + 伸缩液压臂/钢索）──
func _build_single_neutral_claw() -> void:
	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.24, 0.28, 0.34)
	metal_mat.metallic = 0.78
	metal_mat.roughness = 0.30

	var yellow_mat := StandardMaterial3D.new()
	yellow_mat.albedo_color = Color(0.95, 0.70, 0.14)
	yellow_mat.metallic = 0.45
	yellow_mat.roughness = 0.32

	_claw_beacon_mat = StandardMaterial3D.new()
	_claw_beacon_mat.albedo_color = Color(0.32, 0.96, 1.0)
	_claw_beacon_mat.emission_enabled = true
	_claw_beacon_mat.emission = Color(0.26, 0.94, 1.0)
	_claw_beacon_mat.emission_energy_multiplier = 2.2

	# 顶部滑车（沿 RAIL_Y 导轨水平移动；锁定目标时停步不动！）
	_claw_carriage = Node3D.new()
	_claw_carriage.name = "GantryCarriage"
	_claw_carriage.position = Vector3(claw_x, RAIL_Y, 0.0)
	parts_root.add_child(_claw_carriage)

	var carriage_body := MeshInstance3D.new()
	var cbm := BoxMesh.new()
	cbm.size = Vector3(2.45, 0.62, 1.72)
	carriage_body.mesh = cbm
	carriage_body.position = Vector3(0.0, 0.12, 0.0)
	carriage_body.set_surface_override_material(0, metal_mat)
	_claw_carriage.add_child(carriage_body)

	var pivot_drum := MeshInstance3D.new()
	var pdm := CylinderMesh.new()
	pdm.top_radius = 0.56
	pdm.bottom_radius = 0.56
	pdm.height = 1.48
	pivot_drum.mesh = pdm
	pivot_drum.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	pivot_drum.position = Vector3(0.0, -0.04, 0.0)
	pivot_drum.set_surface_override_material(0, yellow_mat)
	_claw_carriage.add_child(pivot_drum)

	var carriage_beacon := MeshInstance3D.new()
	var c_bm := SphereMesh.new()
	c_bm.radius = 0.28
	c_bm.height = 0.56
	carriage_beacon.mesh = c_bm
	carriage_beacon.position = Vector3(0.0, 0.26, 0.88)
	carriage_beacon.set_surface_override_material(0, _claw_beacon_mat)
	_claw_carriage.add_child(carriage_beacon)

	# 旋转炮塔枢纽：rotation.z = claw_aim_angle，确保伸缩臂/激光/爪头 100% 共线！
	_claw_turret = Node3D.new()
	_claw_turret.name = "ClawTurretPivot"
	_claw_carriage.add_child(_claw_turret)

	# 外层液压套筒（强化“斜向伸缩机械臂”视觉）
	_claw_sleeve = MeshInstance3D.new()
	var slm := CylinderMesh.new()
	slm.top_radius = 0.30
	slm.bottom_radius = 0.26
	slm.height = 1.85
	_claw_sleeve.mesh = slm
	_claw_sleeve.position = Vector3(0.0, -0.92, 0.0)
	_claw_sleeve.set_surface_override_material(0, yellow_mat)
	_claw_turret.add_child(_claw_sleeve)

	# 伸缩钢索/主臂杆（局部从 pivot(0,0) 精准连到爪毂(0, -claw_ext_len)）
	_claw_cable = MeshInstance3D.new()
	var cb := CylinderMesh.new()
	cb.top_radius = 0.16
	cb.bottom_radius = 0.16
	cb.height = 1.0
	_claw_cable.mesh = cb
	_claw_cable.set_surface_override_material(0, metal_mat)
	_claw_turret.add_child(_claw_cable)

	# 沿炮塔瞄准线直出的斜向红激光束（平时隐藏，锁定/蓄力亮红，闪窗转白金！）
	_claw_laser_mat = StandardMaterial3D.new()
	_claw_laser_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_claw_laser_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_claw_laser_mat.albedo_color = Color(1.0, 0.14, 0.12, 0.44)
	_claw_laser_col = MeshInstance3D.new()
	var lcm := CylinderMesh.new()
	lcm.top_radius = 0.22
	lcm.bottom_radius = 0.38
	lcm.height = 1.0
	_claw_laser_col.mesh = lcm
	_claw_laser_col.set_surface_override_material(0, _claw_laser_mat)
	_claw_laser_col.visible = false
	_claw_turret.add_child(_claw_laser_col)

	# 爪毂本体（挂在 _claw_turret 局部 (0, -claw_ext_len, 0)）
	_claw_root = Node3D.new()
	_claw_root.name = "NeutralBellClaw"
	_claw_root.add_to_group(&"neutral_claws")
	_claw_root.position = Vector3(0.0, -claw_ext_len, 0.0)
	_claw_turret.add_child(_claw_root)

	# 工业抓毂箱 + 中央状态指示灯（就绪=青亮，忙碌/冷却=暗灰琥珀，锁定=炽红，白金窗=爆白金！）
	var hub := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(2.15, 0.82, 1.18)
	hub.mesh = hm
	hub.set_surface_override_material(0, yellow_mat)
	_claw_root.add_child(hub)

	var beacon := MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.36
	bm.height = 0.72
	beacon.mesh = bm
	beacon.position = Vector3(0.0, 0.04, 0.62)
	beacon.set_surface_override_material(0, _claw_beacon_mat)
	_claw_root.add_child(beacon)

	_claw_jaw_l = _build_claw_jaw(-1.0, metal_mat, yellow_mat)
	_claw_jaw_r = _build_claw_jaw(1.0, metal_mat, yellow_mat)
	_claw_root.add_child(_claw_jaw_l)
	_claw_root.add_child(_claw_jaw_r)

	# 末段 0.38s/0.34s 白金弹反闪环（双环：1 个紧贴爪头，1 个紧贴斜线落点！）
	_claw_parry_ring_mat = StandardMaterial3D.new()
	_claw_parry_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_claw_parry_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_claw_parry_ring_mat.albedo_color = Color(1.0, 0.96, 0.78, 0.95)
	_claw_parry_ring = MeshInstance3D.new()
	var prm := TorusMesh.new()
	prm.inner_radius = 1.78
	prm.outer_radius = 2.15
	prm.rings = 40
	prm.ring_segments = 10
	_claw_parry_ring.mesh = prm
	_claw_parry_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_claw_parry_ring.set_surface_override_material(0, _claw_parry_ring_mat)
	_claw_parry_ring.visible = false
	_claw_root.add_child(_claw_parry_ring)

	_claw_parry_ring_target = MeshInstance3D.new()
	_claw_parry_ring_target.mesh = prm
	_claw_parry_ring_target.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_claw_parry_ring_target.set_surface_override_material(0, _claw_parry_ring_mat)
	_claw_parry_ring_target.visible = false
	parts_root.add_child(_claw_parry_ring_target)

	# 地面微弱黄铜目标框（~4.2m 宽，严格对齐 grab_target_pos 落点！）
	_claw_floor_frame = Node3D.new()
	_claw_floor_frame.name = "ClawFloorTargetFrame"
	parts_root.add_child(_claw_floor_frame)
	_claw_floor_frame_mat = StandardMaterial3D.new()
	_claw_floor_frame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_claw_floor_frame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_claw_floor_frame_mat.albedo_color = Color(0.92, 0.72, 0.28, 0.34)
	var strip_long := BoxMesh.new()
	strip_long.size = Vector3(CLAW_TARGET_FRAME_WIDTH, 0.06, 0.14)
	for z_off in [-1.1, 1.1]:
		var s := MeshInstance3D.new()
		s.mesh = strip_long
		s.position = Vector3(0.0, 0.06, z_off)
		s.set_surface_override_material(0, _claw_floor_frame_mat)
		_claw_floor_frame.add_child(s)
	var strip_side := BoxMesh.new()
	strip_side.size = Vector3(0.14, 0.06, 2.34)
	for x_off in [-CLAW_GRAB_HALF_WIDTH, CLAW_GRAB_HALF_WIDTH]:
		var s := MeshInstance3D.new()
		s.mesh = strip_side
		s.position = Vector3(x_off, 0.06, 0.0)
		s.set_surface_override_material(0, _claw_floor_frame_mat)
		_claw_floor_frame.add_child(s)

	# B+LB 荡偏弧影提示（Boss 在可荡偏反抓范围内时淡显！）
	_claw_brass_arc_mat = StandardMaterial3D.new()
	_claw_brass_arc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_claw_brass_arc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_claw_brass_arc_mat.albedo_color = Color(1.0, 0.84, 0.30, 0.36)
	_claw_brass_arc = MeshInstance3D.new()
	var arc_m := BoxMesh.new()
	arc_m.size = Vector3(1.0, 0.08, 0.28)
	_claw_brass_arc.mesh = arc_m
	_claw_brass_arc.set_surface_override_material(0, _claw_brass_arc_mat)
	_claw_brass_arc.visible = false
	parts_root.add_child(_claw_brass_arc)

	# [Y] 无文字脉动微提示（空闲路过 Boss/废料箱头顶时亮起）
	_claw_y_hint = Label3D.new()
	_claw_y_hint.text = "[Y]"
	_claw_y_hint.position = Vector3(0.0, 1.15, 0.72)
	_claw_y_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_claw_y_hint.no_depth_test = true
	_claw_y_hint.font_size = 44
	_claw_y_hint.pixel_size = 0.012
	_claw_y_hint.modulate = Color(1.0, 0.92, 0.34)
	_claw_y_hint.outline_size = 7
	_claw_y_hint.outline_modulate = Color(0.05, 0.06, 0.10, 0.95)
	_claw_y_hint.visible = false
	_claw_root.add_child(_claw_y_hint)

	# 开场 1.85s 非阻塞无害演示：青金垂直导光柱 + “中立单爪 · 同色橙环可抓”短标
	_demo_guide_mat = StandardMaterial3D.new()
	_demo_guide_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_demo_guide_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_demo_guide_mat.albedo_color = Color(0.32, 0.95, 1.0, 0.24)
	_demo_guide_beam = MeshInstance3D.new()
	var dgm := CylinderMesh.new()
	dgm.top_radius = 0.22
	dgm.bottom_radius = 0.95
	dgm.height = RAIL_Y - CLAW_REST_LENGTH
	_demo_guide_beam.mesh = dgm
	_demo_guide_beam.position = Vector3(0.0, (RAIL_Y - CLAW_REST_LENGTH) * 0.5, -0.25)
	_demo_guide_beam.set_surface_override_material(0, _demo_guide_mat)
	_demo_guide_beam.visible = false
	parts_root.add_child(_demo_guide_beam)

	_demo_badge = Label3D.new()
	_demo_badge.text = "中立单爪 · 同色橙环可抓"
	_demo_badge.position = Vector3(0.0, -2.55, 0.72)
	_demo_badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_demo_badge.no_depth_test = true
	_demo_badge.font_size = 30
	_demo_badge.pixel_size = 0.011
	_demo_badge.modulate = Color(0.42, 0.96, 1.0)
	_demo_badge.outline_size = 6
	_demo_badge.outline_modulate = Color(0.04, 0.06, 0.10, 0.95)
	_demo_badge.visible = false
	_claw_root.add_child(_demo_badge)


func _build_claw_jaw(side: float, metal_mat: StandardMaterial3D, tip_mat: StandardMaterial3D) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(side * 0.92, -0.28, 0.0)
	var upper := MeshInstance3D.new()
	var ub := BoxMesh.new()
	ub.size = Vector3(0.32, 1.48, 0.48)
	upper.mesh = ub
	upper.position = Vector3(side * 0.36, -0.62, 0.0)
	upper.rotation = Vector3(0.0, 0.0, side * 0.48)
	upper.set_surface_override_material(0, metal_mat)
	pivot.add_child(upper)

	var lower := MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(0.28, 1.24, 0.48)
	lower.mesh = lb
	lower.position = Vector3(side * 0.28, -1.60, 0.0)
	lower.rotation = Vector3(0.0, 0.0, -side * 0.54)
	lower.set_surface_override_material(0, tip_mat)
	pivot.add_child(lower)
	return pivot


## ── 5. 构建 2 个带轮废料箱（亮橙色标准吊环！可推撞 Boss 6 HP / 吞弹引爆 / 被爪抓走）──
func _build_scrap_crates() -> void:
	_crates.clear()
	var box_mat := StandardMaterial3D.new()
	box_mat.albedo_color = Color(0.28, 0.32, 0.36)
	box_mat.metallic = 0.62
	box_mat.roughness = 0.44

	var orange_mat := StandardMaterial3D.new()
	orange_mat.albedo_color = Color(1.0, 0.44, 0.08)
	orange_mat.emission_enabled = true
	orange_mat.emission = Color(1.0, 0.38, 0.06)
	orange_mat.emission_energy_multiplier = 0.72
	orange_mat.roughness = 0.28

	var wheel_mat := StandardMaterial3D.new()
	wheel_mat.albedo_color = Color(0.10, 0.12, 0.14)
	wheel_mat.roughness = 0.85

	for i in range(CRATE_DEFAULT_SPAWNS.size()):
		var root_node := Node3D.new()
		root_node.name = "ScrapCrate_%d" % i
		root_node.add_to_group(&"scrap_crates")
		root_node.position = Vector3(CRATE_DEFAULT_SPAWNS[i], 0.0, 0.0)
		parts_root.add_child(root_node)

		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(CRATE_HALF_W * 2.0, CRATE_HALF_H * 2.0 - 0.18, 1.35)
		body.mesh = bm
		body.position = Vector3(0.0, CRATE_HALF_H + 0.09, 0.0)
		body.set_surface_override_material(0, box_mat)
		root_node.add_child(body)

		# 顶部亮橙色标准吊环（与 Boss 肩环完全一致！）
		var bar := MeshInstance3D.new()
		var brm := BoxMesh.new()
		brm.size = Vector3(0.68, 0.12, 0.16)
		bar.mesh = brm
		bar.position = Vector3(0.0, CRATE_HALF_H * 2.0 + 0.22, 0.0)
		bar.set_surface_override_material(0, orange_mat)
		root_node.add_child(bar)
		var post_m := CylinderMesh.new()
		post_m.top_radius = 0.06
		post_m.bottom_radius = 0.06
		post_m.height = 0.28
		for sx in [-0.26, 0.26]:
			var p := MeshInstance3D.new()
			p.mesh = post_m
			p.position = Vector3(sx, CRATE_HALF_H * 2.0 + 0.10, 0.0)
			p.set_surface_override_material(0, orange_mat)
			root_node.add_child(p)

		# 底部 2 只小滚轮
		var w_m := CylinderMesh.new()
		w_m.top_radius = 0.18
		w_m.bottom_radius = 0.18
		w_m.height = 1.44
		for wx in [-0.46, 0.46]:
			var w := MeshInstance3D.new()
			w.mesh = w_m
			w.rotation = Vector3(PI * 0.5, 0.0, 0.0)
			w.position = Vector3(wx, 0.18, 0.0)
			w.set_surface_override_material(0, wheel_mat)
			root_node.add_child(w)

		_crates.append({
			"node": root_node,
			"x": CRATE_DEFAULT_SPAWNS[i],
			"y": 0.0,
			"vx": 0.0,
			"active": true,
			"held": false,
			"respawn_timer": 0.0,
			"spawn_x": CRATE_DEFAULT_SPAWNS[i],
		})


func _is_claw_busy_for_boss() -> bool:
	return claw_state != ClawState.PATROL and claw_state != ClawState.SEEK_NOISE


func _is_claw_ready() -> bool:
	return claw_state == ClawState.PATROL or claw_state == ClawState.SEEK_NOISE


func _get_current_windup_duration() -> float:
	return DROP_WINDUP_P1 if (boss == null or boss.phase == 1) else DROP_WINDUP_P2


func _get_current_parry_flash_duration() -> float:
	return PARRY_FLASH_P1 if (boss == null or boss.phase == 1) else PARRY_FLASH_P2


func is_in_claw_parry_flash() -> bool:
	if claw_state != ClawState.DROP_WINDUP:
		return false
	return claw_descending or claw_drop_windup_left <= _get_current_parry_flash_duration()


func get_overloaded_pit_damage(pit_x: float) -> int:
	if boss != null and boss.phase == 2:
		var idx: int = 0 if pit_x < 0.0 else 1
		if idx == overloaded_pit_idx:
			return BossClaw.PIT_SLAM_DAMAGE_OVERLOADED
	return BossClaw.PIT_SLAM_DAMAGE


## ── 6. 舱室生态挂钩（D-85 / D-92）与摇铃/巨响触发入口（100% 中立，绝不自己乱掉！）──

## 对外接口：调节舱室重力倍率（1.0 = 34.0 m/s²，0.0 = 失重；与 proto_boss_connect4 对齐）
func set_chamber_gravity(g_ratio: float) -> void:
	chamber_gravity_ratio = clampf(g_ratio, 0.0, 2.5)
	if player != null:
		player.gravity_strength = BASE_CHAMBER_GRAVITY * chamber_gravity_ratio
	if boss != null and boss.has_method("set_gravity_ratio"):
		boss.set_gravity_ratio(chamber_gravity_ratio)
	_update_env_badge()


## 对外接口：切换舱室真空模式（D-13/D-79：真空下无空气传音，玩家须踩稳甲板骨导摇铃，且 0g 真空零阻力纯惯性）
func set_vacuum_mode(vac: bool) -> void:
	chamber_in_vacuum = vac
	if player != null:
		player.set_in_vacuum(vac)
	_update_env_badge()


func _update_env_badge() -> void:
	if env_badge_label == null:
		return
	var tags: Array[String] = []
	if not is_equal_approx(chamber_gravity_ratio, 1.0):
		tags.append("失重 0.0g · 方向键只转朝向" if chamber_gravity_ratio <= 0.01 else "重力 %.2fg" % chamber_gravity_ratio)
	if chamber_in_vacuum:
		tags.append("真空 · 须踩地骨导摇铃")
	if tags.is_empty():
		env_badge_label.visible = false
		env_badge_label.text = ""
	else:
		env_badge_label.visible = true
		env_badge_label.text = " · ".join(tags)


func _on_player_chime_started() -> void:
	request_bell_drop(&"player_y")


func _on_boss_bell_rung(_world_x: float, is_fake: bool) -> void:
	if is_fake:
		return
	if not _is_claw_ready():
		return
	# Boss 真摇铃：立刻停步并斜瞄锁定玩家（红激光追踪 → 落爪）
	_begin_laser_lock(&"boss_bell")


## 供玩家 [Y]、与冒烟测试统一调用的摇铃落爪请求（未锁定状态下为垂直空抓直落！）
func request_bell_drop(source: StringName = &"player_y") -> bool:
	if not _is_claw_ready():
		if source == &"player_y":
			chime_ignored_busy_count += 1
			if audio_chime != null:
				audio_chime.play_wobble_creak()
			_show_toast("巨爪忙碌/冷却中（暗灯忽略 [Y]！）", Color(0.68, 0.72, 0.78))
		return false
	if source == &"boss_bell":
		return _begin_laser_lock(&"boss_bell")
	# D-13 / D-88：真空环境下没有空气介质，悬空摇铃无法传声到天车；踩稳甲板可骨导摇铃！
	if source == &"player_y" and chamber_in_vacuum and player != null:
		if not player.is_on_floor() and player.global_position.y > 0.98:
			_spawn_spark_burst(player.global_position + Vector3(0.0, 0.5, 0.2), 4, Color(0.42, 0.92, 1.0))
			_show_toast("真空无空气传音！请贴地踩稳甲板骨导摇铃！", Color(0.42, 0.92, 1.0))
			return false
	# 玩家 [Y] 在 PATROL / SEEK_NOISE 期间触发：严格 0° 垂直空抓直落！
	is_angled_lock = false
	claw_aim_angle = 0.0
	_recompute_aim_endpoints()
	_start_drop_windup(false)
	return true


## 巨响吸引空闲巨爪加速滑向指定 X（发出地面声波脉冲环，绝不自动落爪！）
func notify_noise(world_x: float) -> void:
	var clamped_x: float = clampf(world_x, CLAW_MIN_X, CLAW_MAX_X)
	_spawn_noise_ring(clamped_x, Color(0.32, 0.96, 1.0))
	if not _is_claw_ready():
		return
	noise_seek_count += 1
	claw_noise_target_x = clamped_x
	claw_state = ClawState.SEEK_NOISE
	_seek_hold_timer = SEEK_HOLD_DURATION
	if audio_chime != null:
		audio_chime.play_flipper_snap()
	_show_toast("巨响引爪！", Color(0.46, 0.98, 1.0))


## D-84：撞击 Boss 且爪子就绪时，停步旋转斜瞄红激光锁玩家！
func _on_boss_impact_hit(_source: StringName) -> void:
	trigger_laser_lock_player()


func trigger_laser_lock_player(source: StringName = &"impact") -> bool:
	return _begin_laser_lock(source)


func _begin_laser_lock(source: StringName) -> bool:
	if not _is_claw_ready() or player == null or (boss != null and boss.is_defeated):
		return false
	claw_state = ClawState.LASER_LOCK_PLAYER
	is_angled_lock = true
	claw_laser_pinned = false
	claw_lock_timer = LOCK_HOLD_P1 if (boss == null or boss.phase == 1) else LOCK_HOLD_P2
	_lock_break_grace_timer = 0.18
	laser_lock_count += 1
	# 停步后立即高速朝向玩家脚下/本体中心旋转初瞄（贴地时直瞄地面，消除脚下偏移！）
	var aim_y: float = 0.0 if player.is_on_floor() else maxf(0.0, player.global_position.y)
	var desired_ang: float = _compute_angle_to_point(player.global_position.x, aim_y)
	claw_aim_angle = move_toward(claw_aim_angle, desired_ang, 1.05)
	_recompute_aim_endpoints()
	if source != &"boss_bell" and source != &"player_slam" and boss != null:
		boss.trigger_forced_bell_ring()
	if audio_chime != null:
		audio_chime.play_iron_clang()
	if source == &"player_slam":
		_show_toast("重砸惊动巨爪！停步斜瞄锁定你！（小心用 B 下砸！）", Color(1.0, 0.30, 0.22))
	else:
		_show_toast("停步斜瞄锁定！高速爆发定住角度 → 闪白金 [LB]/[B+LB]！", Color(1.0, 0.28, 0.22))
	return true


func _start_drop_windup(pinned_from_laser: bool, fast_break_snap: bool = false) -> void:
	claw_state = ClawState.DROP_WINDUP
	var p2: bool = boss != null and boss.phase == 2
	if fast_break_snap:
		claw_drop_windup_left = BREAK_LOCK_DROP_WINDUP_P2 if p2 else BREAK_LOCK_DROP_WINDUP_P1
	else:
		claw_drop_windup_left = _get_current_windup_duration()
	claw_descending = false
	_parry_flash_pinged = false
	claw_drop_count += 1
	_recompute_aim_endpoints()
	if pinned_from_laser and boss != null:
		boss.play_bell_ring_pulse()
	if audio_chime != null:
		audio_chime.play_iron_clang()
	# 垂直 [Y] 直落威胁未硬直 Boss 时，Boss 主动喷射闪避；
	# 斜瞄红激光已钉死时收窄判定（1.65m），避免 Boss 读心躲掉玩家刻意诱偏的 B+LB 反抓！
	if boss != null and not boss.is_defeated:
		var dodge_rad: float = 1.65 if is_angled_lock else (CLAW_GRAB_HALF_WIDTH + 1.05)
		boss.try_dodge_claw(grab_target_pos.x, dodge_rad)


## 计算天车挂点 (claw_x, RAIL_Y) 指向目标点 (tx, ty) 的倾角（0=垂直向下，+右/-左，限 ±58°）
func _compute_angle_to_point(tx: float, ty: float) -> float:
	var dx: float = tx - claw_x
	var dy: float = maxf(RAIL_Y - ty, 1.0)
	return clampf(atan2(dx, dy), -CLAW_MAX_AIM_ANGLE, CLAW_MAX_AIM_ANGLE)


## 根据当前 claw_x 与 claw_aim_angle 同步计算激光落点 grab_target_pos 与伸缩臂最大长度 _target_ext_len
func _recompute_aim_endpoints() -> void:
	var s: float = sin(claw_aim_angle)
	var c: float = maxf(0.15, cos(claw_aim_angle))
	var t_floor_zero: float = RAIL_Y / c
	var t_floor_hub: float = maxf(CLAW_REST_LENGTH, (RAIL_Y - CLAW_DROP_Y) / c)
	var t_wall: float = 999.0
	if s > 0.001:
		t_wall = maxf(CLAW_REST_LENGTH, (HALL_MAX_X - 0.8 - claw_x) / s)
	elif s < -0.001:
		t_wall = maxf(CLAW_REST_LENGTH, (HALL_MIN_X + 0.8 - claw_x) / s)
	var t_laser: float = clampf(minf(t_floor_zero, t_wall), CLAW_REST_LENGTH, 28.0)
	grab_target_pos = Vector3(
		clampf(claw_x + s * t_laser, HALL_MIN_X + 0.8, HALL_MAX_X - 0.8),
		maxf(0.0, RAIL_Y - c * t_laser),
		0.0
	)
	_target_ext_len = clampf(minf(t_floor_hub, maxf(CLAW_REST_LENGTH, t_wall - 0.6)), CLAW_REST_LENGTH, 26.0)
	claw_tip_pos = Vector3(claw_x + s * claw_ext_len, RAIL_Y - c * claw_ext_len, 0.0)
	claw_y = claw_tip_pos.y


## 玩家变重砸地巨响探测（零修改 eevo_player.gd！）
func _check_player_heavy_slam(delta: float) -> void:
	_player_slam_cooldown = maxf(0.0, _player_slam_cooldown - delta)
	if player == null or player.current_state == EevoPlayer.MoveState.RESPAWN:
		_prev_player_on_floor = true
		_prev_player_vy = 0.0
		_prev_player_heavy = false
		return
	var on_floor_now: bool = player.is_on_floor()
	var holding_b: bool = player.is_holding_iron_ball()
	var heavy_now: bool = (
		holding_b
		or player.current_state == EevoPlayer.MoveState.IRON_BALL
		or player.current_state == EevoPlayer.MoveState.IRON_JET
	)
	var landed_edge: bool = not _prev_player_on_floor and on_floor_now
	# eevo 高速黑铁球下落走多子步 move_and_collide 时，落地前 is_on_floor() 可能保持旧值 true；
	# 因此同时探测“贴地瞬间垂直速度从 ≤ -5.5 急刹到 ≥ -1.2”，确保 B 砸地 100% 可靠引爪！
	var abrupt_floor_stop: bool = (
		on_floor_now
		and _prev_player_vy <= -5.5
		and player.velocity.y >= -1.2
		and player.global_position.y <= 1.25
	)
	var landed_heavy: bool = (
		_player_slam_cooldown <= 0.0
		and (landed_edge or abrupt_floor_stop)
		and (
			((heavy_now or _prev_player_heavy) and _prev_player_vy <= -5.5)
			or (holding_b and _prev_player_vy <= -9.5)
		)
	)
	if landed_heavy:
		_player_slam_cooldown = 0.45
		player_slam_noise_count += 1
		_on_camera_shake(0.18, 0.12)
		if audio_chime != null:
			audio_chime.play_heavy_clash_boom()
		if _is_claw_ready():
			# 玩家重砸巨响会直接惊动就绪的盲爪锁定自己！（高风险高回报，慎用 B 下砸！）
			_spawn_noise_ring(player.global_position.x, Color(1.0, 0.34, 0.22))
			trigger_laser_lock_player(&"player_slam")
		else:
			_spawn_noise_ring(player.global_position.x, Color(1.0, 0.72, 0.24))
	_prev_player_on_floor = on_floor_now
	_prev_player_vy = player.velocity.y
	_prev_player_heavy = heavy_now


func _is_player_high_speed_burst() -> bool:
	if player == null:
		return false
	if (
		player.current_state == EevoPlayer.MoveState.DASH
		or player.current_state == EevoPlayer.MoveState.IRON_JET
		or player.current_state == EevoPlayer.MoveState.SWING
		or player.is_pinball_rally_active()
		or player._last_orange_bounce_type != &""
	):
		return true
	return absf(player.velocity.x) >= BREAK_LOCK_SPEED_THRESHOLD or player.velocity.y >= BREAK_LOCK_VERTICAL_BURST_SPEED


## ── 7. 闪白金窗内玩家 LB 滑脱 / B+LB 荡偏反抓 Boss（公开可测，支持斜刺落点！）──
func try_parry_claw(tier: StringName, player_pos: Vector3) -> bool:
	if not is_in_claw_parry_flash():
		return false
	_recompute_aim_endpoints()
	var near_target: bool = absf(player_pos.x - grab_target_pos.x) <= CLAW_GRAB_HALF_WIDTH + 0.65 and player_pos.y <= 5.5
	var near_tip: bool = Vector2(player_pos.x - claw_tip_pos.x, player_pos.y - claw_tip_pos.y).length() <= CLAW_GRAB_HALF_WIDTH + 0.95
	if not near_target and not near_tip:
		return false

	if player != null:
		player._consume_parry_success()
		player._invuln_timer = maxf(player._invuln_timer, 0.45)
		player._refill_normal_energy(player.max_normal_energy)
		player.gain_overcharge(1)
		player._flash_parry_ring(true, tier)
		player.stats_changed.emit()

	if tier == &"heavy":
		heavy_deflect_count += 1
		var origin_x: float = grab_target_pos.x
		var swing_dir: float = 1.0
		if boss != null and not boss.is_defeated:
			swing_dir = 1.0 if boss.global_position.x >= origin_x else -1.0
		var deflected_x: float = clampf(origin_x + swing_dir * CLAW_PARRY_DEFLECT_DIST, CLAW_MIN_X, CLAW_MAX_X)
		_pendulum_swing_dir = swing_dir
		_pendulum_swing_timer = 0.36
		if audio_chime != null:
			audio_chime.play_heavy_clash_boom()
			audio_chime.play_bounce_boing()
		_on_camera_shake(0.36, 0.22)
		_on_hitstop(0.06)

		var boss_hit_by_deflect: bool = false
		if boss != null and boss.is_grabbable_by_claw():
			var bx: float = boss.global_position.x
			var dist_end: float = absf(deflected_x - bx)
			var dist_origin: float = absf(origin_x - bx)
			var min_arc: float = minf(origin_x, deflected_x) - 0.9
			var max_arc: float = maxf(origin_x, deflected_x) + 0.9
			boss_hit_by_deflect = dist_end <= CLAW_GRAB_HALF_WIDTH + 0.9 or (dist_origin <= 5.5 and bx >= min_arc and bx <= max_arc)
		if boss_hit_by_deflect:
			_begin_drag_boss(boss.global_position.x)
			_show_toast("当——！B+LB 重钟荡偏巨爪，反抓修船机甲拖入槽位！", Color(1.0, 0.88, 0.26))
		else:
			claw_x = clampf(deflected_x, CLAW_MIN_X, CLAW_MAX_X)
			_enter_cooldown(COOLDOWN_PLAYER_OR_PARRIED)
			_show_toast("当——！B+LB 荡偏巨爪！（Boss 稍远未夹中，冷却 4.0s）", Color(1.0, 0.84, 0.34))
		return true

	parry_dodge_count += 1
	_enter_cooldown(COOLDOWN_PLAYER_OR_PARRIED)
	if audio_chime != null:
		audio_chime.play_parry_ding()
	_on_camera_shake(0.18, 0.12)
	_on_hitstop(0.04)
	_show_toast("叮！LB 轻弹反无伤滑脱！满蓝 +1 爆槽，爪冷却 4.0s！", Color(0.46, 0.98, 1.0))
	return true


## ── 8. 唯一中立巨爪 7 状态机（巡逻/听声直垂走动 ↔ 锁定停步旋转斜瞄伸爪！）──
func _tick_claw(delta: float) -> void:
	var p2: bool = boss != null and boss.phase == 2
	_pendulum_swing_timer = maxf(0.0, _pendulum_swing_timer - delta)
	_overhead_bell_cd = maxf(0.0, _overhead_bell_cd - delta)

	match claw_state:
		ClawState.PATROL:
			is_angled_lock = false
			var spd: float = CLAW_PATROL_SPEED_P2 if p2 else CLAW_PATROL_SPEED_P1
			claw_x += claw_patrol_dir * spd * delta
			if claw_x >= DECK_SAFE_MAX_X:
				claw_x = DECK_SAFE_MAX_X
				claw_patrol_dir = -1.0
			elif claw_x <= DECK_SAFE_MIN_X:
				claw_x = DECK_SAFE_MIN_X
				claw_patrol_dir = 1.0
			claw_aim_angle = move_toward(claw_aim_angle, 0.0, 3.8 * delta)
			claw_ext_len = move_toward(claw_ext_len, CLAW_REST_LENGTH, CLAW_RISE_SPEED * delta)
			_recompute_aim_endpoints()

		ClawState.SEEK_NOISE:
			is_angled_lock = false
			var s_spd: float = CLAW_SEEK_SPEED_P2 if p2 else CLAW_SEEK_SPEED_P1
			claw_patrol_dir = 1.0 if claw_noise_target_x >= claw_x else -1.0
			claw_x = move_toward(claw_x, claw_noise_target_x, s_spd * delta)
			claw_aim_angle = move_toward(claw_aim_angle, 0.0, 4.5 * delta)
			claw_ext_len = move_toward(claw_ext_len, CLAW_REST_LENGTH, CLAW_RISE_SPEED * delta)
			_recompute_aim_endpoints()
			if absf(claw_x - claw_noise_target_x) <= 0.14:
				_seek_hold_timer -= delta
				if _seek_hold_timer <= 0.0:
					claw_state = ClawState.PATROL

		ClawState.LASER_LOCK_PLAYER:
			# 锁定瞬间天车滑车停止水平移动！改由旋转爪头与红激光斜瞄跟踪目标
			_lock_break_grace_timer = maxf(0.0, _lock_break_grace_timer - delta)
			if player != null and not claw_laser_pinned:
				if _lock_break_grace_timer <= 0.0 and _is_player_high_speed_burst():
					# D-83 / D-84：高速爆发摆脱锁定，冻结旋转角与斜向激光并摇铃伸爪！
					claw_laser_pinned = true
					laser_break_count += 1
					_recompute_aim_endpoints()
					_show_toast("高速甩脱！斜向激光钉死，瞬间落爪！", Color(0.46, 0.98, 1.0))
					_start_drop_windup(true, true)
					return
				var aim_y: float = 0.0 if player.is_on_floor() else maxf(0.0, player.global_position.y)
				var target_ang: float = _compute_angle_to_point(player.global_position.x, aim_y)
				claw_aim_angle = move_toward(claw_aim_angle, target_ang, CLAW_ANGLE_TRACK_SPEED * delta)
				claw_patrol_dir = 1.0 if player.global_position.x >= claw_x else -1.0
			claw_ext_len = move_toward(claw_ext_len, CLAW_REST_LENGTH, CLAW_RISE_SPEED * delta)
			_recompute_aim_endpoints()
			claw_lock_timer -= delta
			if claw_lock_timer <= 0.0:
				claw_laser_pinned = true
				_start_drop_windup(true)

		ClawState.DROP_WINDUP:
			# 滑车与角度均冻结不动；垂直落爪时若 Boss 未硬直且在落点内则闪避，斜瞄诱偏时仅直指胸口才闪
			_recompute_aim_endpoints()
			if not claw_descending and boss != null and not boss.is_defeated:
				var dodge_rad: float = 1.65 if is_angled_lock else (CLAW_GRAB_HALF_WIDTH + 1.05)
				boss.try_dodge_claw(grab_target_pos.x, dodge_rad)
			var now_in_flash: bool = is_in_claw_parry_flash()
			if now_in_flash and not _parry_flash_pinged:
				_parry_flash_pinged = true
				if audio_chime != null:
					audio_chime.play_orb_pickup()
			if player != null and now_in_flash:
				var p_tier: StringName = player.get_active_parry_tier()
				if p_tier != &"":
					if try_parry_claw(p_tier, player.global_position):
						return
			if not claw_descending:
				claw_drop_windup_left = maxf(0.0, claw_drop_windup_left - delta)
				if claw_drop_windup_left <= 0.0:
					claw_descending = true
			else:
				claw_ext_len = move_toward(claw_ext_len, _target_ext_len, CLAW_DESCEND_SPEED * delta)
				_recompute_aim_endpoints()
				if claw_ext_len >= _target_ext_len - 0.05:
					claw_ext_len = _target_ext_len
					_recompute_aim_endpoints()
					claw_state = ClawState.GRAB_CHECK

		ClawState.GRAB_CHECK:
			_resolve_grab_check()

		ClawState.DRAG_TO_PIT:
			claw_drag_elapsed += delta
			var t: float = clampf(claw_drag_elapsed / DRAG_DURATION, 0.0, 1.0)
			var obj_x: float = lerpf(claw_drag_start_x, claw_drag_target_pit_x, t)
			# 滑车高速跟上并保持钢索绷直连在被抓对象上（零瞬移断裂！）
			claw_x = move_toward(claw_x, obj_x, 28.0 * delta)
			var vec := Vector2(obj_x - claw_x, CLAW_DRAG_Y - RAIL_Y)
			claw_aim_angle = atan2(vec.x, -vec.y)
			claw_ext_len = maxf(CLAW_REST_LENGTH, vec.length())
			claw_tip_pos = Vector3(obj_x, CLAW_DRAG_Y, 0.0)
			claw_y = CLAW_DRAG_Y
			grab_target_pos = Vector3(obj_x, 0.0, 0.0)
			claw_patrol_dir = 1.0 if claw_drag_target_pit_x >= claw_drag_start_x else -1.0

			_spark_timer -= delta
			if _spark_timer <= 0.0:
				_spark_timer = 0.07
				_spawn_spark_burst(Vector3(obj_x, 0.25, 0.35), 3, Color(1.0, 0.72, 0.22))

			if claw_holding == &"boss" and boss != null:
				boss.global_position = Vector3(obj_x, 0.0, 0.0)
			elif claw_holding == &"crate" and claw_held_crate_idx >= 0 and claw_held_crate_idx < _crates.size():
				var cr: Dictionary = _crates[claw_held_crate_idx]
				cr["x"] = obj_x
				cr["y"] = 0.45
				_crates[claw_held_crate_idx] = cr

			if t >= 1.0:
				_finish_pit_drag()

		ClawState.COOLDOWN:
			is_angled_lock = false
			claw_cooldown_timer = maxf(0.0, claw_cooldown_timer - delta)
			claw_ext_len = move_toward(claw_ext_len, CLAW_REST_LENGTH, CLAW_RISE_SPEED * delta)
			claw_aim_angle = move_toward(claw_aim_angle, 0.0, 4.2 * delta)
			_recompute_aim_endpoints()
			if claw_cooldown_timer <= 0.0:
				claw_state = ClawState.PATROL

	_try_opportunistic_overhead_bell()


## 空闲巨爪滑过玩家头顶时，Boss 主动摇响胸铃并立即垂落/微斜落爪抓人（受冷却与忙碌互斥约束）
func _try_opportunistic_overhead_bell() -> void:
	if _overhead_bell_cd > 0.0 or not _is_claw_ready():
		return
	if claw_state == ClawState.DRAG_TO_PIT:
		return
	if player == null or player.current_state == EevoPlayer.MoveState.RESPAWN:
		return
	if boss == null or boss.is_defeated or boss.is_claw_vulnerable():
		return
	if (
		boss.state == BossClaw.BossState.DORMANT
		or boss.state == BossClaw.BossState.CHARGE_LASER
		or boss.state == BossClaw.BossState.CHARGE_RUSH
		or boss.state == BossClaw.BossState.WRENCH_SWING
		or boss.state == BossClaw.BossState.BELL_WINDUP
		or boss.state == BossClaw.BossState.JUMP_RISE
		or boss.state == BossClaw.BossState.JUMP_SLAM_DROP
		or boss.state == BossClaw.BossState.DODGE_CLAW
		or boss.state == BossClaw.BossState.PHASE_TRANSITION
		or boss.state == BossClaw.BossState.CLAW_CARRIED
	):
		return
	if absf(claw_x - player.global_position.x) > OVERHEAD_BELL_RADIUS:
		return

	var p2: bool = boss.phase == 2
	_overhead_bell_cd = OVERHEAD_BELL_COOLDOWN_P2 if p2 else OVERHEAD_BELL_COOLDOWN_P1
	boss.trigger_forced_bell_ring()
	claw_aim_angle = _compute_angle_to_point(player.global_position.x, 0.0)
	is_angled_lock = absf(claw_aim_angle) > 0.02
	_start_drop_windup(false)
	_show_toast("头顶有爪！Boss 主动摇铃落爪抓你！（闪白金 [LB] / [B+LB]！）", Color(1.0, 0.84, 0.28))


## 抓取优先级（严格对齐 grab_target_pos 落点！）：1. Boss（橙肩环优先！）→ 2. 玩家 → 3. 废料箱 → 4. 空抓
func _resolve_grab_check() -> void:
	_recompute_aim_endpoints()
	var target_x: float = grab_target_pos.x
	var boss_in: bool = boss != null and boss.is_grabbable_by_claw() and absf(boss.global_position.x - target_x) <= CLAW_GRAB_HALF_WIDTH and boss.global_position.y <= 4.5
	if boss_in:
		_begin_drag_boss(boss.global_position.x)
		return

	var player_in: bool = (
		player != null
		and player.current_state != EevoPlayer.MoveState.RESPAWN
		and absf(player.global_position.x - target_x) <= CLAW_GRAB_HALF_WIDTH
		and player.global_position.y <= 4.2
	)
	if player_in:
		if player._invuln_timer > 0.0 or _is_player_high_speed_burst():
			_enter_cooldown(COOLDOWN_PLAYER_OR_PARRIED)
			_show_toast("闪开巨爪！爪子进入 4.0s 冷却！", Color(0.46, 0.98, 1.0))
			return
		_handle_player_grabbed()
		return

	for i in range(_crates.size()):
		var cr: Dictionary = _crates[i]
		if bool(cr["active"]) and not bool(cr["held"]) and absf(float(cr["x"]) - target_x) <= CLAW_GRAB_HALF_WIDTH:
			_begin_drag_crate(i, float(cr["x"]))
			return

	var miss_cd: float = COOLDOWN_MISS_P2 if (boss != null and boss.phase == 2) else COOLDOWN_MISS_P1
	_enter_cooldown(miss_cd)
	if audio_chime != null:
		audio_chime.play_iron_clang()
	_show_toast("空抓！爪子收回冷却 %.1fs" % miss_cd, Color(0.76, 0.80, 0.86))


func _begin_drag_boss(grab_x: float = NAN) -> void:
	var start_x: float = grab_target_pos.x if is_nan(grab_x) else grab_x
	boss_grab_count += 1
	claw_holding = &"boss"
	claw_drag_start_x = clampf(start_x, CLAW_MIN_X, CLAW_MAX_X)
	claw_drag_target_pit_x = PIT_LEFT_X if claw_drag_start_x < 0.0 else PIT_RIGHT_X
	claw_drag_elapsed = 0.0
	claw_state = ClawState.DRAG_TO_PIT
	if boss != null:
		boss.begin_claw_drag()
	if audio_chime != null:
		audio_chime.play_parry_ding()
	_on_camera_shake(0.26, 0.16)
	_show_toast("咔嚓！抓中修船机甲！低空拖向槽位（快跳砍 +2 HP！）", Color(1.0, 0.86, 0.24))


func _begin_drag_crate(idx: int, grab_x: float = NAN) -> void:
	var start_x: float = grab_target_pos.x if is_nan(grab_x) else grab_x
	crate_grab_count += 1
	claw_holding = &"crate"
	claw_held_crate_idx = idx
	claw_drag_start_x = clampf(start_x, CLAW_MIN_X, CLAW_MAX_X)
	claw_drag_target_pit_x = PIT_LEFT_X if claw_drag_start_x < 0.0 else PIT_RIGHT_X
	claw_drag_elapsed = 0.0
	claw_state = ClawState.DRAG_TO_PIT
	var cr: Dictionary = _crates[idx]
	cr["held"] = true
	cr["vx"] = 0.0
	_crates[idx] = cr
	if audio_chime != null:
		audio_chime.play_iron_clang()
	_show_toast("夹住废料箱拖入槽位！（冷却 4.5s）", Color(1.0, 0.72, 0.26))


## 误抓玩家：黄灯警告 + 轻擦 1 HP（绝不致死 / 绝不扔坑！）+ 轻抛回安全中央并给 0.6s 无敌！
func _handle_player_grabbed() -> void:
	player_grab_count += 1
	if player != null:
		if player.hp > 1:
			player.hp -= 1
		player._invuln_timer = 0.60
		player.global_position = PLAYER_SAFE_CENTER
		player.velocity = Vector3(0.0, 6.2, 0.0)
		player.stats_changed.emit()
	if audio_chime != null:
		audio_chime.play_hit()
	_spawn_spark_burst(Vector3(grab_target_pos.x, 1.4, 0.4), 8, Color(1.0, 0.86, 0.20))
	_on_camera_shake(0.24, 0.16)
	_enter_cooldown(COOLDOWN_PLAYER_OR_PARRIED)
	_show_toast("误抓黄灯！轻擦 1 HP 并弹回中央（0.6s 无敌，绝不扔坑！）", Color(1.0, 0.82, 0.22))


func _finish_pit_drag() -> void:
	var pit_pos := Vector3(claw_drag_target_pit_x, 0.8, 0.0)
	var held_kind: StringName = claw_holding
	claw_holding = &""

	if held_kind == &"boss" and boss != null:
		var dmg: int = get_overloaded_pit_damage(claw_drag_target_pit_x)
		pit_slam_count += 1
		last_pit_slam_damage = boss.apply_pit_slam(dmg, claw_drag_target_pit_x)
		_spawn_spark_burst(pit_pos, 18, Color(1.0, 0.46, 0.12) if claw_drag_target_pit_x > 0.0 else Color(0.28, 0.92, 1.0))
		if audio_chime != null:
			audio_chime.play_heavy_clash_boom()
			if dmg > BossClaw.PIT_SLAM_DAMAGE:
				audio_chime.play_jackpot_chime()
		_on_camera_shake(0.46, 0.28)
		_on_hitstop(0.065)
		_enter_cooldown(COOLDOWN_BOSS)
		_show_toast("轰隆！！入槽重摔 -%d HP！Boss 跪地硬直！" % last_pit_slam_damage, Color(1.0, 0.68, 0.20))
	elif held_kind == &"crate" and claw_held_crate_idx >= 0 and claw_held_crate_idx < _crates.size():
		_destroy_crate(claw_held_crate_idx, pit_pos, false)
		claw_held_crate_idx = -1
		_enter_cooldown(COOLDOWN_CRATE)
	else:
		_enter_cooldown(COOLDOWN_MISS_P1)


func _enter_cooldown(duration: float) -> void:
	claw_state = ClawState.COOLDOWN
	claw_cooldown_timer = duration
	claw_descending = false
	claw_laser_pinned = false
	claw_holding = &""
	claw_held_crate_idx = -1


## ── 9. P2 每 ~6s 轮流过载左/右槽位（18 → 22 HP！）──
func _tick_overload_pits(delta: float) -> void:
	if boss != null and boss.phase == 2 and not boss.is_defeated:
		if overloaded_pit_idx < 0:
			overloaded_pit_idx = 0
			overload_switch_timer = OVERLOAD_SWITCH_INTERVAL
		overload_switch_timer -= delta
		if overload_switch_timer <= 0.0:
			overload_switch_timer = OVERLOAD_SWITCH_INTERVAL
			overloaded_pit_idx = 1 - overloaded_pit_idx
	else:
		overloaded_pit_idx = -1

	for i in range(_pit_mats.size()):
		var is_ov: bool = (i == overloaded_pit_idx)
		var is_drag_target: bool = (
			claw_state == ClawState.DRAG_TO_PIT
			and claw_holding == &"boss"
			and ((i == 0 and claw_drag_target_pit_x < 0.0) or (i == 1 and claw_drag_target_pit_x >= 0.0))
		)
		var pulse: float = 2.0 + 0.5 * sin(_anim_time * (18.0 if (is_ov or is_drag_target) else 3.5))
		var base_em: float = 5.4 if is_drag_target else (4.2 if is_ov else 2.0)
		_pit_mats[i].emission_energy_multiplier = base_em + pulse * 0.35
		var base_name: String = "高压电弧槽" if i == 0 else "高温压机槽"
		_pit_labels[i].text = "%s (-%d%s)" % [base_name, 22 if is_ov else 18, " ★过载!" if is_ov else ""]


## ── 10. 带轮废料箱物理推进、撞爆 Boss (6 HP) 与 D-60 吞弹引爆 ──
func _tick_crates(delta: float) -> void:
	var attack_down: bool = Input.is_action_pressed(&"attack")
	var attack_edge: bool = attack_down and not _prev_attack_down
	_prev_attack_down = attack_down

	for i in range(_crates.size()):
		var cr: Dictionary = _crates[i]
		var node := cr["node"] as Node3D
		if not bool(cr["active"]):
			cr["respawn_timer"] = float(cr["respawn_timer"]) - delta
			if float(cr["respawn_timer"]) <= 0.0:
				cr["active"] = true
				cr["held"] = false
				cr["x"] = float(cr["spawn_x"])
				cr["y"] = 0.0
				cr["vx"] = 0.0
				node.visible = true
			node.position = Vector3(float(cr["x"]), float(cr["y"]), 0.0)
			_crates[i] = cr
			continue

		if bool(cr["held"]):
			node.position = Vector3(float(cr["x"]), float(cr["y"]), 0.0)
			_crates[i] = cr
			continue

		var cx: float = float(cr["x"])
		var vx: float = float(cr["vx"])

		# 玩家 X/J 抽击也可利落抽飞带轮废料箱（不耗蓝、随时能借箱子炸 Boss！）
		if (
			attack_edge
			and player != null
			and player.current_state != EevoPlayer.MoveState.RESPAWN
			and not player.is_parry_whiff_locked()
		):
			var w_dx: float = cx - player.global_position.x
			var w_dy: float = absf(player.global_position.y - CRATE_HALF_H)
			var facing_crate: bool = (w_dx * player.facing >= -0.4) and absf(w_dx) <= CRATE_HALF_W + 2.35
			if facing_crate and w_dy <= 1.85:
				var kick_dir: float = (1.0 if player.facing >= 0.0 else -1.0) if absf(w_dx) < 0.15 else (1.0 if w_dx >= 0.0 else -1.0)
				vx = kick_dir * maxf(absf(vx), 8.6)
				_spawn_spark_burst(Vector3(cx - kick_dir * CRATE_HALF_W, CRATE_HALF_H + 0.2, 0.35), 4, Color(1.0, 0.84, 0.36))
				if audio_chime != null:
					audio_chime.play_iron_clang()

		# 玩家 B+RB / 高速滚 B / 冲刺推箱滑行
		if player != null and player.current_state != EevoPlayer.MoveState.RESPAWN:
			var dx: float = cx - player.global_position.x
			var dy: float = absf(player.global_position.y - CRATE_HALF_H)
			if absf(dx) <= CRATE_HALF_W + 0.56 and dy <= 1.15:
				var push_dir: float = signf(player.velocity.x) if absf(player.velocity.x) > 0.5 else signf(dx)
				if absf(push_dir) < 0.1:
					push_dir = 1.0
				var p_spd: float = absf(player.velocity.x)
				var pushing_hard: bool = (
					player.current_state == EevoPlayer.MoveState.IRON_JET
					or player.current_state == EevoPlayer.MoveState.DASH
					or (player.is_holding_iron_ball() and p_spd >= 2.2)
				)
				if pushing_hard:
					vx = push_dir * maxf(12.5, p_spd * 1.15)
				elif p_spd >= 1.5:
					vx = push_dir * maxf(absf(vx), 5.6)

		# 允许 D-60 吞弹反吐引爆废料箱！
		for pnode in get_tree().get_nodes_in_group(&"enemy_projectiles"):
			if pnode is EnemyProjectile and (pnode as EnemyProjectile).is_player_reflected:
				var proj := pnode as EnemyProjectile
				if absf(proj.global_position.x - cx) <= CRATE_HALF_W + 0.48 and absf(proj.global_position.y - CRATE_HALF_H) <= CRATE_HALF_H + 0.48:
					proj.queue_free()
					_destroy_crate(i, Vector3(cx, CRATE_HALF_H, 0.0), true)
					cx = float(_crates[i]["x"])
					vx = 0.0
					break

		if not bool(_crates[i]["active"]):
			continue

		cx += vx * delta
		vx = move_toward(vx, 0.0, 9.5 * delta)
		# D-40 防滚挡边保护废料箱不乱掉槽！
		var min_cx: float = CURB_LEFT_X + CRATE_HALF_W + 0.25
		var max_cx: float = CURB_RIGHT_X - CRATE_HALF_W - 0.25
		if cx < min_cx:
			cx = min_cx
			vx = absf(vx) * 0.25
		elif cx > max_cx:
			cx = max_cx
			vx = -absf(vx) * 0.25

		cr["x"] = cx
		cr["vx"] = vx
		node.position = Vector3(cx, 0.0, 0.0)
		_crates[i] = cr

		# 高速滑行的废料箱撞击 Boss → 爆炸 6 HP + 触发红激光锁！
		if absf(vx) >= CRATE_HIT_BOSS_SPEED and boss != null and not boss.is_defeated and not boss.is_claw_carried:
			if absf(cx - boss.global_position.x) <= CRATE_HALF_W + 1.15 and boss.global_position.y <= 2.4:
				_destroy_crate(i, Vector3(cx, 1.0, 0.0), true)


func _destroy_crate(idx: int, origin: Vector3, blast_boss: bool) -> void:
	var cr: Dictionary = _crates[idx]
	cr["active"] = false
	cr["held"] = false
	cr["vx"] = 0.0
	cr["respawn_timer"] = CRATE_RESPAWN_DELAY
	(cr["node"] as Node3D).visible = false
	_crates[idx] = cr

	_spawn_spark_burst(origin, 14, Color(1.0, 0.56, 0.14))
	if audio_chime != null:
		audio_chime.play_brittle_shatter()
	_on_camera_shake(0.28, 0.18)

	if blast_boss and boss != null and not boss.is_defeated and absf(boss.global_position.x - origin.x) <= 3.6:
		crate_boss_hit_count += 1
		boss.take_damage(BossClaw.CRATE_BLAST_DAMAGE, Vector3.ZERO, true, true, &"crate_blast")
	if _is_claw_ready():
		notify_noise(origin.x)
	else:
		_spawn_noise_ring(origin.x, Color(1.0, 0.78, 0.24))


## 公开辅助：允许测试直接对指定箱子施力推向 Boss
func push_crate(idx: int, vel_x: float) -> void:
	if idx >= 0 and idx < _crates.size() and bool(_crates[idx]["active"]):
		var cr: Dictionary = _crates[idx]
		cr["vx"] = vel_x
		_crates[idx] = cr


func get_active_crate_count() -> int:
	var c: int = 0
	for cr in _crates:
		if bool(cr["active"]):
			c += 1
	return c


## ── 11. 跳砸低矮地波（D-87 原生 BossGroundWave：can_parry=false，只能跳躲！）与火花粒子 ──
func _spawn_floor_shockwave(origin: Vector3) -> void:
	for dir in [-1.0, 1.0]:
		var wave := BossGroundWave.new()
		wave.name = "JumpSlamGroundWave_%s" % ("L" if dir < 0.0 else "R")
		wave.setup_wave(dir, 11.5, boss, HALL_MIN_X + 0.5, HALL_MAX_X - 0.5)
		add_child(wave)
		wave.global_position = Vector3(origin.x + dir * 0.65, 0.0, 0.0)


func _spawn_spark_burst(origin: Vector3, count: int, col: Color) -> void:
	var bm := BoxMesh.new()
	bm.size = Vector3(0.22, 0.22, 0.22)
	for _k in range(count):
		var sp := MeshInstance3D.new()
		sp.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = col
		sp.set_surface_override_material(0, mat)
		add_child(sp)
		sp.global_position = origin + Vector3(randf_range(-0.4, 0.4), randf_range(0.0, 0.4), 0.3)
		var v := Vector3(randf_range(-7.5, 7.5), randf_range(4.0, 13.0), randf_range(-1.0, 1.0))
		_sparks.append({"node": sp, "vel": v, "life": 0.55})


func _tick_sparks(delta: float) -> void:
	var i: int = _sparks.size() - 1
	while i >= 0:
		var item: Dictionary = _sparks[i]
		var n: MeshInstance3D = item["node"]
		item["life"] = float(item["life"]) - delta
		if not is_instance_valid(n) or float(item["life"]) <= 0.0:
			if is_instance_valid(n):
				n.queue_free()
			_sparks.remove_at(i)
			i -= 1
			continue
		var v: Vector3 = item["vel"]
		v.y -= 26.0 * delta
		n.global_position += v * delta
		item["vel"] = v
		var s: float = clampf(float(item["life"]) / 0.35, 0.1, 1.0)
		n.scale = Vector3.ONE * s
		_sparks[i] = item
		i -= 1


func _spawn_noise_ring(world_x: float, col: Color) -> void:
	# 双层地面扩散声波环 + 直指顶部导轨的声响光柱（零文字一眼看懂巨响引爪！）
	var tm := TorusMesh.new()
	tm.inner_radius = 0.78
	tm.outer_radius = 1.02
	tm.rings = 40
	tm.ring_segments = 10
	for k in range(2):
		var ring := MeshInstance3D.new()
		ring.mesh = tm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(col.r, col.g, col.b, 0.92 if k == 0 else 0.75)
		ring.set_surface_override_material(0, mat)
		add_child(ring)
		ring.global_position = Vector3(world_x, 0.16 + float(k) * 0.08, 0.0)
		ring.scale = Vector3(0.5, 0.5, 0.5)
		_noise_rings.append({
			"node": ring,
			"mat": mat,
			"elapsed": -float(k) * 0.12,
			"duration": 0.68,
			"is_beam": false,
		})
	var beam := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.14
	bm.bottom_radius = 0.36
	bm.height = RAIL_Y
	beam.mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.albedo_color = Color(col.r, col.g, col.b, 0.34)
	beam.set_surface_override_material(0, bmat)
	add_child(beam)
	beam.global_position = Vector3(world_x, RAIL_Y * 0.5, -0.1)
	_noise_rings.append({
		"node": beam,
		"mat": bmat,
		"elapsed": 0.0,
		"duration": 0.42,
		"is_beam": true,
	})


func _tick_noise_rings(delta: float) -> void:
	var i: int = _noise_rings.size() - 1
	while i >= 0:
		var nr: Dictionary = _noise_rings[i]
		var n: MeshInstance3D = nr["node"]
		var mat: StandardMaterial3D = nr["mat"]
		var elapsed: float = float(nr["elapsed"]) + delta
		var dur: float = float(nr["duration"])
		nr["elapsed"] = elapsed
		if not is_instance_valid(n) or elapsed >= dur:
			if is_instance_valid(n):
				n.queue_free()
			_noise_rings.remove_at(i)
			i -= 1
			continue
		if elapsed < 0.0:
			n.visible = false
		else:
			n.visible = true
			var t: float = clampf(elapsed / dur, 0.0, 1.0)
			if bool(nr["is_beam"]):
				var bw: float = lerpf(1.2, 0.18, t)
				n.scale = Vector3(bw, 1.0, bw)
				mat.albedo_color.a = (1.0 - t) * 0.34
			else:
				var s: float = lerpf(0.55, 7.2, 1.0 - pow(1.0 - t, 2.0))
				n.scale = Vector3(s, 0.45, s)
				mat.albedo_color.a = (1.0 - t) * 0.90
		_noise_rings[i] = nr
		i -= 1


## ── 12. 视觉更新（滑车、旋转炮塔、伸缩斜臂、红激光、白金双闪环、地面框、荡偏弧影、导轨箭头）──
func _update_claw_visuals(delta: float) -> void:
	if _claw_carriage == null or _claw_turret == null or _claw_root == null:
		return
	if claw_state != ClawState.DRAG_TO_PIT:
		_recompute_aim_endpoints()
	_claw_carriage.position = Vector3(claw_x, RAIL_Y, 0.0)
	var swing_rot: float = 0.0
	if _pendulum_swing_timer > 0.0:
		swing_rot = sin(_pendulum_swing_timer * 20.0) * 0.32 * _pendulum_swing_dir
	_claw_turret.rotation.z = claw_aim_angle + swing_rot

	# 伸缩钢索/主臂杆在炮塔局部精确从 (0, 0) 连到 (0, -claw_ext_len)
	_claw_cable.scale = Vector3(1.0, maxf(0.4, claw_ext_len), 1.0)
	_claw_cable.position = Vector3(0.0, -claw_ext_len * 0.5, 0.0)
	_claw_root.position = Vector3(0.0, -claw_ext_len, 0.0)
	_claw_root.rotation.z = 0.0

	var closed: bool = claw_state == ClawState.GRAB_CHECK or claw_state == ClawState.DRAG_TO_PIT
	var target_jaw: float = 0.18 if closed else -0.44
	_claw_jaw_l.rotation.z = lerp_angle(_claw_jaw_l.rotation.z, target_jaw, minf(1.0, delta * 20.0))
	_claw_jaw_r.rotation.z = lerp_angle(_claw_jaw_r.rotation.z, -target_jaw, minf(1.0, delta * 20.0))

	# 指示灯色：就绪=青亮（寻声脉冲更快）；锁定/落爪=炽红；白金窗=爆白金；忙碌/冷却=暗灰琥珀！
	var in_flash: bool = is_in_claw_parry_flash()
	if in_flash:
		_claw_beacon_mat.albedo_color = Color(1.0, 0.96, 0.78)
		_claw_beacon_mat.emission = Color(1.0, 0.94, 0.68)
		_claw_beacon_mat.emission_energy_multiplier = 4.6
	elif claw_state == ClawState.LASER_LOCK_PLAYER or claw_state == ClawState.DROP_WINDUP:
		_claw_beacon_mat.albedo_color = Color(1.0, 0.18, 0.14)
		_claw_beacon_mat.emission = Color(1.0, 0.14, 0.12)
		_claw_beacon_mat.emission_energy_multiplier = 3.2
	elif claw_state == ClawState.SEEK_NOISE:
		var sp: float = 2.6 + 1.4 * sin(_anim_time * 18.0)
		_claw_beacon_mat.albedo_color = Color(0.26, 0.98, 1.0)
		_claw_beacon_mat.emission = Color(0.20, 0.96, 1.0)
		_claw_beacon_mat.emission_energy_multiplier = sp
	elif claw_state == ClawState.COOLDOWN or claw_state == ClawState.DRAG_TO_PIT:
		_claw_beacon_mat.albedo_color = Color(0.36, 0.34, 0.30)
		_claw_beacon_mat.emission = Color(0.68, 0.46, 0.16)
		_claw_beacon_mat.emission_energy_multiplier = 0.38
	else:
		_claw_beacon_mat.albedo_color = Color(0.32, 0.96, 1.0)
		_claw_beacon_mat.emission = Color(0.26, 0.94, 1.0)
		_claw_beacon_mat.emission_energy_multiplier = 2.2

	# 沿炮塔轴线直出的斜向/垂直红激光束（严格对齐 claw_aim_angle 直达 grab_target_pos！）
	var show_laser: bool = claw_state == ClawState.LASER_LOCK_PLAYER or claw_state == ClawState.DROP_WINDUP
	_claw_laser_col.visible = show_laser
	if show_laser:
		var laser_len: float = maxf(0.8, Vector2(grab_target_pos.x - claw_x, grab_target_pos.y - RAIL_Y).length())
		var beam_thick: float = 1.45 if in_flash else 1.0
		_claw_laser_col.scale = Vector3(beam_thick, laser_len, beam_thick)
		_claw_laser_col.position = Vector3(0.0, -laser_len * 0.5, 0.0)
		_claw_laser_mat.albedo_color = Color(1.0, 0.95, 0.72, 0.62) if in_flash else Color(1.0, 0.14, 0.12, 0.44 + 0.12 * sin(_anim_time * 32.0))

	# 末段白金弹反双闪环：1 个围绕爪头，1 个围绕地面落点！
	_claw_parry_ring.visible = in_flash
	_claw_parry_ring_target.visible = in_flash
	if in_flash:
		var ps: float = 1.0 + 0.18 * sin(_anim_time * 42.0)
		_claw_parry_ring.scale = Vector3(ps, ps, 1.0)
		_claw_parry_ring_target.position = Vector3(grab_target_pos.x, maxf(0.22, grab_target_pos.y + 0.22), 0.0)
		_claw_parry_ring_target.scale = Vector3(ps, ps, 1.0)

	# 地面微弱黄铜目标框（4.2m 宽，严格跟随 grab_target_pos！）
	_claw_floor_frame.position = Vector3(grab_target_pos.x, 0.0, 0.0)
	if show_laser:
		_claw_floor_frame_mat.albedo_color = Color(1.0, 0.94, 0.68, 0.92) if in_flash else Color(1.0, 0.22, 0.18, 0.84)
	else:
		_claw_floor_frame_mat.albedo_color = Color(0.92, 0.72, 0.28, 0.34 if _is_claw_ready() else 0.14)

	# B+LB 荡偏弧影阴影提示（闪白金且 Boss 在荡偏范围内时显示淡黄铜轨迹）
	var show_arc: bool = (
		boss != null
		and not boss.is_defeated
		and in_flash
		and absf(boss.global_position.x - grab_target_pos.x) <= CLAW_PARRY_DEFLECT_DIST + CLAW_GRAB_HALF_WIDTH
	)
	_claw_brass_arc.visible = show_arc
	if show_arc:
		var origin_x: float = grab_target_pos.x
		var dir_x: float = 1.0 if boss.global_position.x >= origin_x else -1.0
		var end_x: float = clampf(origin_x + dir_x * CLAW_PARRY_DEFLECT_DIST, CLAW_MIN_X, CLAW_MAX_X)
		_claw_brass_arc.position = Vector3((origin_x + end_x) * 0.5, 0.10, 0.18)
		_claw_brass_arc.scale = Vector3(maxf(0.4, absf(end_x - origin_x)), 1.0, 1.0)

	# [Y] 无文字脉动提示（空闲正对 Boss 或开场 3.5s 扫过中央废料箱时）
	var over_boss: bool = boss != null and not boss.is_defeated and absf(boss.global_position.x - claw_x) <= CLAW_GRAB_HALF_WIDTH
	var over_intro_crate: bool = _intro_timer > 0.0 and absf(claw_x) <= 2.8
	_claw_y_hint.visible = _is_claw_ready() and (over_boss or over_intro_crate)
	if _claw_y_hint.visible:
		var hs: float = 1.0 + 0.14 * sin(_anim_time * 12.0)
		_claw_y_hint.scale = Vector3(hs, hs, 1.0)

	# 开场 1.85s 非阻塞演示导光柱 & 短标
	var demo_active: bool = _opening_demo_timer > 0.0 and claw_state == ClawState.PATROL
	if _demo_guide_beam != null:
		_demo_guide_beam.visible = demo_active
		if demo_active:
			var df: float = clampf(_opening_demo_timer / OPENING_DEMO_DURATION, 0.0, 1.0)
			_demo_guide_beam.position = Vector3(claw_x, (RAIL_Y - CLAW_REST_LENGTH) * 0.5, -0.25)
			if _demo_guide_mat != null:
				_demo_guide_mat.albedo_color.a = df * (0.20 + 0.08 * sin(_anim_time * 14.0))
	if _demo_badge != null:
		_demo_badge.visible = demo_active
		if demo_active:
			_demo_badge.modulate.a = clampf(_opening_demo_timer / 0.6, 0.0, 1.0)


func _update_rail_arrows(_delta: float) -> void:
	if _rail_arrows.is_empty():
		return
	var pointing_down: bool = claw_state == ClawState.DROP_WINDUP or claw_state == ClawState.LASER_LOCK_PLAYER
	if _rail_arrow_mat != null:
		if pointing_down:
			_rail_arrow_mat.albedo_color = Color(1.0, 0.28, 0.22, 0.96)
		elif claw_state == ClawState.SEEK_NOISE:
			_rail_arrow_mat.albedo_color = Color(0.32, 0.98, 1.0, 0.96)
		else:
			_rail_arrow_mat.albedo_color = Color(1.0, 0.94, 0.58, 0.95)
	for i in range(_rail_arrows.size()):
		var a := _rail_arrows[i]
		if pointing_down:
			a.rotation.z = PI
		else:
			a.rotation.z = -PI * 0.5 if claw_patrol_dir >= 0.0 else PI * 0.5
		var wave: float = 0.55 + 0.45 * sin(_anim_time * 9.0 - float(i) * 0.7 * claw_patrol_dir)
		a.scale = Vector3.ONE * lerpf(0.75, 1.15, wave)


func _update_hall_lighting(delta: float) -> void:
	if hall_light == null:
		return
	var target_col: Color = Color(1.0, 0.78, 0.68) if (boss != null and boss.phase == 2) else _base_light_color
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


## ── 13. 秒重打 / 高位 RT 撤离 / 信号回调 ──
func reset_fight() -> void:
	Engine.time_scale = 1.0
	_hitstop_active = false

	for sp in _sparks:
		var pn = sp.get("node")
		if pn != null and is_instance_valid(pn):
			pn.queue_free()
	_sparks.clear()
	for nr in _noise_rings:
		var nn = nr.get("node")
		if nn != null and is_instance_valid(nn):
			nn.queue_free()
	_noise_rings.clear()
	for p in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if is_instance_valid(p):
			p.queue_free()

	claw_state = ClawState.PATROL
	claw_x = 0.0
	claw_y = CLAW_IDLE_Y
	claw_aim_angle = 0.0
	claw_ext_len = CLAW_REST_LENGTH
	is_angled_lock = false
	claw_tip_pos = Vector3(0.0, CLAW_IDLE_Y, 0.0)
	grab_target_pos = Vector3(0.0, 0.0, 0.0)
	claw_patrol_dir = 1.0
	claw_holding = &""
	claw_cooldown_timer = 0.0
	claw_noise_target_x = 0.0
	claw_drop_windup_left = 0.0
	claw_descending = false
	claw_laser_pinned = false
	claw_lock_timer = 0.0
	claw_drag_elapsed = 0.0
	claw_drag_start_x = 0.0
	claw_drag_target_pit_x = PIT_RIGHT_X
	claw_held_crate_idx = -1
	overloaded_pit_idx = -1
	overload_switch_timer = OVERLOAD_SWITCH_INTERVAL
	_seek_hold_timer = 0.0
	_target_ext_len = 12.75
	_lock_break_grace_timer = 0.0
	_pendulum_swing_timer = 0.0
	_prev_player_on_floor = true
	_prev_player_vy = 0.0
	_prev_player_heavy = false
	_prev_attack_down = false
	_parry_flash_pinged = false
	_opening_demo_timer = OPENING_DEMO_DURATION
	_player_slam_cooldown = 0.0
	_overhead_bell_cd = 0.0
	_escape_hold_timer = 0.0
	if escape_text_label != null:
		escape_text_label.text = "按住 RT 撤离"
	_intro_timer = 3.5

	claw_drop_count = 0
	chime_ignored_busy_count = 0
	laser_lock_count = 0
	laser_break_count = 0
	noise_seek_count = 0
	player_slam_noise_count = 0
	parry_dodge_count = 0
	heavy_deflect_count = 0
	boss_grab_count = 0
	player_grab_count = 0
	crate_grab_count = 0
	crate_boss_hit_count = 0
	pit_slam_count = 0
	last_pit_slam_damage = 0

	for i in range(_crates.size()):
		var cr: Dictionary = _crates[i]
		cr["active"] = true
		cr["held"] = false
		cr["x"] = float(cr["spawn_x"])
		cr["y"] = 0.0
		cr["vx"] = 0.0
		cr["respawn_timer"] = 0.0
		(cr["node"] as Node3D).visible = true
		(cr["node"] as Node3D).position = Vector3(float(cr["spawn_x"]), 0.0, 0.0)
		_crates[i] = cr

	if player != null:
		player.reset_for_playground(PLAYER_START_POS)
		player.collision_mask = 1
	if boss != null:
		boss.force_retry_reset()
	set_chamber_gravity(1.0)
	set_vacuum_mode(false)

	_update_claw_visuals(0.016)
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("已重置！单只中立摇铃巨爪 · 撞击触发红激光锁！", Color(1.0, 0.88, 0.34))


func _on_escape_entered(body: Node3D) -> void:
	if body == player:
		_player_in_escape_zone = true
		_show_toast("高位撤离龛：按住 [RT] 0.6s 返回总菜单", Color(0.46, 0.96, 1.0))


func _on_escape_exited(body: Node3D) -> void:
	if body == player:
		_player_in_escape_zone = false
		_escape_hold_timer = 0.0


func _escape_to_hub() -> void:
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


func _on_boss_phase_changed(new_phase: int) -> void:
	if new_phase == 2:
		overloaded_pit_idx = 0
		overload_switch_timer = OVERLOAD_SWITCH_INTERVAL
	_refresh_boss_hud()


func _on_boss_defeated() -> void:
	_refresh_boss_hud()
	_spawn_spark_burst(Vector3(boss.global_position.x, 2.0, 0.5), 18, Color(0.32, 0.98, 0.62))
	_show_toast("✓ 胜利！失控修船机甲温和跪地、绿眸安息（按 R 再战）", Color(0.46, 0.98, 0.68))


## ── 14. HUD 刷新 ──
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
			boss_phase_label.text = "✓ 绿眸安息"
			boss_phase_label.add_theme_color_override("font_color", Color(0.46, 0.98, 0.68))
		elif boss.phase == 2:
			boss_phase_label.text = "P2 · 轮流过载"
			boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.38, 0.22))
		else:
			boss_phase_label.text = "P1 · 单爪中立"
			boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.34))
	if claw_status_label != null:
		match claw_state:
			ClawState.PATROL:
				claw_status_label.text = "天车爪：巡逻就绪 ([Y] 垂直落)"
				claw_status_label.add_theme_color_override("font_color", Color(0.42, 0.96, 1.0))
			ClawState.SEEK_NOISE:
				claw_status_label.text = "天车爪：听声赶路中！"
				claw_status_label.add_theme_color_override("font_color", Color(0.32, 0.98, 1.0))
			ClawState.LASER_LOCK_PLAYER:
				claw_status_label.text = "天车爪：停步斜瞄锁定!"
				claw_status_label.add_theme_color_override("font_color", Color(1.0, 0.26, 0.22))
			ClawState.DROP_WINDUP:
				var drop_tag: String = "斜刺抓!" if is_angled_lock else "垂直落!"
				claw_status_label.text = "天车爪：闪白金! LB/B+LB!" if is_in_claw_parry_flash() else ("天车爪：" + drop_tag)
				claw_status_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.62) if is_in_claw_parry_flash() else Color(1.0, 0.32, 0.22))
			ClawState.DRAG_TO_PIT:
				claw_status_label.text = "天车爪：火花低空拖行!"
				claw_status_label.add_theme_color_override("font_color", Color(1.0, 0.68, 0.20))
			ClawState.COOLDOWN:
				claw_status_label.text = "天车爪：冷却 %.1fs" % claw_cooldown_timer
				claw_status_label.add_theme_color_override("font_color", Color(0.68, 0.68, 0.64))
			_:
				claw_status_label.text = "天车爪：判定中"
	if pit_status_label != null:
		var l_dmg: int = 22 if overloaded_pit_idx == 0 else 18
		var r_dmg: int = 22 if overloaded_pit_idx == 1 else 18
		pit_status_label.text = "槽位：电弧(-%d) / 压机(-%d)" % [l_dmg, r_dmg]
	if boss_state_label != null:
		boss_state_label.text = boss.get_state_display_text()
	_refresh_primary_hint()


func _refresh_primary_hint() -> void:
	if primary_hint_label == null or boss == null:
		return
	if boss.is_defeated:
		primary_hint_label.text = "✓ 修船机甲已绿眸安息 · 按 [R] 再战或左上按住 [RT] 离开"
		primary_hint_label.add_theme_color_override("font_color", Color(0.46, 0.98, 0.68))
	elif is_in_claw_parry_flash():
		primary_hint_label.text = "★ 白金闪窗！按 [B+LB] 荡偏反抓 Boss（-18/22 HP）· 或单按 [LB] 无伤滑脱！"
		primary_hint_label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.42))
	elif claw_state == ClawState.LASER_LOCK_PLAYER:
		primary_hint_label.text = "红激光死锁！高速爆发 [RB/B+RB/RT] 钉角 → 闪白金按 [B+LB] 反抓！"
		primary_hint_label.add_theme_color_override("font_color", Color(1.0, 0.38, 0.32))
	elif claw_state == ClawState.DRAG_TO_PIT and claw_holding == &"boss":
		primary_hint_label.text = "★ 拖向槽位！快跳起来 [X/J] 追砍白赚 +2 HP/刀！"
		primary_hint_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.28))
	elif boss.is_claw_vulnerable() and _is_claw_ready():
		primary_hint_label.text = "★ Boss 硬直破绽！等巨爪移到它头顶按 [Y] 垂直抓摔（-18/22 HP）！"
		primary_hint_label.add_theme_color_override("font_color", Color(0.46, 0.98, 1.0))
	elif boss.state == BossClaw.BossState.CHARGE_LASER:
		primary_hint_label.text = "水平红激光冲锋！按 [B+LB] 借力滑退 4.5m 或高速躲开！"
		primary_hint_label.add_theme_color_override("font_color", Color(1.0, 0.36, 0.30))
	elif boss.state == BossClaw.BossState.WRENCH_WINDUP:
		primary_hint_label.text = "重管钳轻扫（无激光）！单按 [LB] 弹反打 1.1s 破绽！"
		primary_hint_label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.72))
	elif boss.state == BossClaw.BossState.FAKE_BELL:
		primary_hint_label.text = "假摇铃冒灰烟！别慌按 LB，免费 [X/J] 猛砍！"
		primary_hint_label.add_theme_color_override("font_color", Color(0.82, 0.86, 0.90))
	elif chamber_in_vacuum:
		primary_hint_label.text = "真空环境：须踩稳甲板 [Y] 骨导摇铃 · 或诱红激光白金闪窗 [B+LB] 反抓"
		primary_hint_label.add_theme_color_override("font_color", Color(0.46, 0.94, 1.0))
	else:
		primary_hint_label.text = "最优先：红激光白金闪窗 [B+LB] 荡偏反抓摔槽（-18/22 HP）· 或打硬直后 [Y] 抓"
		primary_hint_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.42))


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
	_apply_font_recursive(self)


func _apply_font_recursive(node: Node) -> void:
	if node is Label:
		(node as Label).add_theme_font_override("font", _sys_font)
	elif node is Button:
		(node as Button).add_theme_font_override("font", _sys_font)
	elif node is Label3D:
		(node as Label3D).font = _sys_font
	for child in node.get_children():
		_apply_font_recursive(child)
