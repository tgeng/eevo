extends Node3D

## 05 · 砸锤监工 Boss「应力督工压铆箱」（F11 · D-75 去皮重制 · 32m × 19m 工业铜铁配重竖井）
## 彻底移除 96 块玩具骨牌与爬墙骨牌，回归 100% 物理诚实的工业配重链：
## - 2 枚红色剪切栓（x = ±9.2m, y = 5.9m）：可被近战 X/J、D-60 反吐弹、或 Boss 自身瞄准热铆钉打断！
## - 顶层水平剪切梁链（y = 13.0m，14 根厚 ~1.0m 黄铜剪切梁依次倾倒 + 金色火星 + 升调金属 TING-TING-CLANG！）
## - 中段悬吊黄铜道岔钟铃（Y 键 0 耗蓝）：可提前预切，也可在 0.95s 崩塌窗口内实时改道左(-6.5m)/右(+6.5m)/P2中(0.0m)！
## - 3 块黄黑警示条纹 4t 配重块（含气压助落缸，~6.0s 自动绞盘复位）：显式不可弹反（红黑警示阴影 + 拒绝 LB/B+LB 弹反！）
## - 四周厚 1.5m SOLID(0) 墙，零 BRITTLE、零尖刺、零 RigidBody3D！退出与 R 重打均恢复 Engine.time_scale = 1.0。

const HALL_MIN_X: float = -16.0
const HALL_MAX_X: float = 16.0
const HALL_MIN_Y: float = 0.0
const HALL_MAX_Y: float = 19.0
const HALL_OUTER_MIN_X: float = -17.5
const HALL_OUTER_MAX_X: float = 17.5
const HALL_OUTER_MIN_Y: float = -1.5
const HALL_OUTER_MAX_Y: float = 20.5

const CAM_FOV_DEG: float = 42.0
const CAM_BATTLE_Z: float = 24.5
const CAM_PANORAMA_Z: float = 30.8
const CAM_PANORAMA_POS := Vector3(0.0, 9.2, CAM_PANORAMA_Z)

# 核心工业配重机关参数
const BEAM_COUNT: int = 14
const BEAM_Y: float = 13.0
const BEAM_FIRST_X: float = -9.1
const BEAM_LAST_X: float = 9.1
const BEAM_STEP_DELAY: float = 0.068 # 14 * 0.068s = 0.952s 顺序倾倒 + 金色火星升调金属音！
const REROUTE_WINDOW_SEC: float = 0.95 # 宽裕 0.95s 崩塌中段改道窗口
const PNEUMATIC_TELEGRAPH_SEC: float = 0.24
const WEIGHT_DROP_SEC: float = 0.20
const WEIGHT_DWELL_SEC: float = 0.85
const WEIGHT_WINCH_RESET_SEC: float = 6.0 # ~6s 自动绞盘复位全系统（块升回 + 14 梁复立 + 双红栓插回）

const BOLT_POSITIONS: Array[Vector3] = [
	Vector3(-9.2, 5.9, 0.0),
	Vector3(9.2, 5.9, 0.0),
]

const WELL_X: Array[float] = [-6.5, 0.0, 6.5] # 0=左井(-6.5m), 1=P2中井(0.0m), 2=右井(+6.5m)
const WELL_NAMES: Array[String] = ["← 左井 -6.5m", "● 中井 0.0m", "→ 右井 +6.5m"]
const WEIGHT_HOME_Y: float = 8.4

const BELL_POS := Vector3(0.0, 9.8, -0.38)

const PLAYER_SPAWN := Vector3(-12.2, 0.85, 0.0)

# 单向钢格栅栈桥（每层落差 ≤ 2.6m，0 耗单跳轻松触及两枚红栓与 D-72 高位退门，且绝不遮挡三口配重井！）
const ONEWAY_SPECS: Array[Dictionary] = [
	{"name": "StepLowL", "pos": Vector3(-13.2, 2.4, 0.0), "size": Vector3(3.8, 0.24, 2.2)},
	{"name": "BoltDeckL", "pos": Vector3(-10.2, 4.8, 0.0), "size": Vector3(3.4, 0.24, 2.2)},
	{"name": "StepLowR", "pos": Vector3(13.2, 2.4, 0.0), "size": Vector3(3.8, 0.24, 2.2)},
	{"name": "BoltDeckR", "pos": Vector3(10.2, 4.8, 0.0), "size": Vector3(3.4, 0.24, 2.2)},
	{"name": "EscapeStep1", "pos": Vector3(-13.4, 7.4, 0.0), "size": Vector3(3.2, 0.24, 2.2)},
	{"name": "EscapeStep2", "pos": Vector3(-13.4, 10.0, 0.0), "size": Vector3(3.2, 0.24, 2.2)},
	{"name": "EscapeStep3", "pos": Vector3(-13.4, 12.6, 0.0), "size": Vector3(3.2, 0.24, 2.2)},
]

enum BeamState {
	UPRIGHT,
	TIPPING,
	DOWN,
}

@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: BossDomino = $BossDomino
@onready var camera: Camera3D = $Camera3D
@onready var audio_chime: AudioChime = $AudioChime
@onready var escape_zone: Area3D = $Arena/EscapeZone

@onready var decor_root: Node3D = $ShaftDecor
@onready var cw_root: Node3D = $CounterweightSystem
@onready var oneway_root: Node3D = $OneWayPlatforms

@onready var hp_row: HBoxContainer = $HUD/TopLeft/Panel/VBox/HpRow
@onready var energy_bar: ProgressBar = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyBar
@onready var energy_label: Label = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyValue
@onready var overcharge_text: Label = $HUD/TopLeft/Panel/VBox/OverchargeText
@onready var state_label: Label = $HUD/TopLeft/Panel/VBox/StateLabel
@onready var toast_label: Label = $HUD/TopLeft/Panel/VBox/ToastLabel

@onready var boss_hp_bar: ProgressBar = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpBar
@onready var boss_hp_text: Label = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpText
@onready var boss_phase_label: Label = $HUD/BossBarWrap/Panel/VBox/Header/PhaseLabel
@onready var shaft_stat_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/ShaftStatLabel
@onready var bolt_stat_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BoltStatLabel
@onready var switch_stat_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/SwitchStatLabel
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var retry_button: Button = $HUD/TopRight/RetryButton
@onready var flash_overlay: ColorRect = $HUD/FlashOverlay

# 公开遥测状态（供 HUD 与冒烟测试核验）
var bolt_intact: Array[bool] = [true, true]
var active_well_idx: int = 0 # 0=左(-6.5m), 1=P2中(0.0m), 2=右(+6.5m)
var well_unlocked: Array[bool] = [true, false, true] # P1 解锁左右井，P2 解锁中央 4t+ 主井
var collapse_active: bool = false
var collapse_dir: int = 1 # +1 从左栓倒向右，-1 从右栓倒向左
var collapse_source: String = ""
var reroute_window_timer: float = 0.0
var reroute_count_this_collapse: int = 0
var total_collapses_triggered: int = 0
var boss_bolt_triggers_total: int = 0
var switch_bells_rung_total: int = 0
var weight_dropped: bool = false
var last_drop_well_idx: int = -1
var last_drop_hit_boss: bool = false
var last_drop_damage: int = 0
var winch_reset_timer: float = 0.0
var player_parry_rejected_by_weight: bool = false

# 14 根顶层黄铜剪切梁状态
var _beam_nodes: Array[Node3D] = []
var _beam_states: Array[int] = []
var _beam_angles: Array[float] = []
var _beam_tip_queue_cursor: int = 0
var _beam_step_timer: float = 0.0
var _beam_tips_done: bool = false

# 3 块 4t / 4t+ 黄黑条纹配重块 + 警示阴影
var _weight_nodes: Array[Node3D] = []
var _weight_shadow_nodes: Array[Node3D] = []
var _weight_shadow_mats: Array[StandardMaterial3D] = []
var _weight_shadow_labels: Array[Label3D] = []
var _weight_lock_bars: Node3D = null
var _weight_anim_active: bool = false
var _weight_anim_phase: int = 0 # 0=气压释放预警 1=高速坠落 2=砸地驻留 3=绞盘升回
var _weight_anim_timer: float = 0.0
var _dropping_well_idx: int = -1

# 2 枚红栓可视化 & 中段道岔钟可视化
var _bolt_nodes: Array[Node3D] = []
var _bolt_mats: Array[StandardMaterial3D] = []
var _bolt_labels: Array[Label3D] = []
var _bell_pivot: Node3D = null
var _bell_swing_vel: float = 0.0
var _bell_swing_angle: float = 0.0
var _switch_pointer: Node3D = null
var _well_arrow_mats: Array[StandardMaterial3D] = []

# 工业背景动画
var _pulley_nodes: Array[Node3D] = []
var _pulley_speeds: Array[float] = []
var _oneway_bodies: Array[Dictionary] = []

# 升调金属 TING-TING-CLANG 预烘焙音库（14 音阶）
var _beam_wavs: Array[AudioStreamWAV] = []
var _beam_players: Array[AudioStreamPlayer] = []
var _beam_player_cursor: int = 0

# 通用状态
var _prev_player_attack_cd: float = 0.0
var _switch_bell_cd: float = 0.0
var _cam_zoom_t: float = 0.0
var _shake_timer: float = 0.0
var _shake_strength: float = 0.0
var _shake_duration: float = 0.16
var _hitstop_active: bool = false
var _toast_timer: float = 0.0
var _quit_confirm_timer: float = 0.0
var _hp_pips: Array[ColorRect] = []
var _sys_font: SystemFont = null
var _anim_time: float = 0.0
var _hazard_tex: ImageTexture = null


func _ready() -> void:
	_sys_font = _create_cjk_system_font()
	_hazard_tex = _build_yellow_black_stripe_texture()
	_build_hp_pips()
	_build_beam_clang_sound_bank()
	_build_shaft_decor()
	_build_beam_chain()
	_build_shear_bolts()
	_build_track_switch_bell()
	_build_counterweights()
	_build_oneway_platforms()
	_apply_cjk_system_font()

	player.audio_chime = audio_chime
	player.flipper_override_active = false
	player.respawn_position = PLAYER_SPAWN
	player.stats_changed.connect(_refresh_player_hud)
	player.state_feedback.connect(_show_toast)
	player.chime_started.connect(_on_player_chime_started)
	player.camera_shake_requested.connect(_on_camera_shake)
	player.hitstop_requested.connect(_on_hitstop)
	player.respawn_flash_requested.connect(_on_respawn_flash)

	boss.audio_chime = audio_chime
	boss.set_player_ref(player)
	boss.hp_changed.connect(_on_boss_hp_changed)
	boss.phase_changed.connect(_on_boss_phase_changed)
	boss.defeated_signal.connect(_on_boss_defeated)
	boss.boss_feedback.connect(_show_toast)
	boss.camera_shake_requested.connect(_on_camera_shake)
	boss.hitstop_requested.connect(_on_hitstop)
	boss.mortar_target_marked.connect(_on_mortar_target_marked)
	boss.swing_hit_check.connect(_on_boss_swing_hit_check)
	boss.steam_drop_triggered.connect(_on_boss_steam_drop)
	boss.skid_settled.connect(_on_boss_skid_settled)

	if escape_zone != null:
		escape_zone.body_entered.connect(_on_escape_zone_entered)
	if retry_button != null:
		retry_button.pressed.connect(full_retry_reset)

	_sync_boss_bolt_context()
	_update_switch_visuals()
	_refresh_player_hud()
	_refresh_boss_hud()
	_refresh_shaft_hud()
	_show_toast("F11 铜铁配重竖井！砍红栓 / 抢 Boss 弹 → Y 敲道岔钟(0.95s 窗) 落 4t 砸扁！", Color(1.0, 0.88, 0.40))


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if ke.physical_keycode == KEY_R:
		full_retry_reset()
		get_viewport().set_input_as_handled()
	elif ke.physical_keycode == KEY_T:
		escape_reset()
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_switch_bell_cd = maxf(0.0, _switch_bell_cd - delta)

	_sync_boss_bolt_context()
	_update_oneway_platforms()
	_check_player_whip_bolt_cuts()
	_check_projectile_bolt_hits()
	_tick_beam_collapse(delta)
	_tick_weight_animation(delta)
	_tick_winch_reset(delta)
	_tick_bell_swing(delta)
	_update_danger_shadows()


func _process(delta: float) -> void:
	_update_camera(delta)
	_update_shaft_decor(delta)
	if boss != null and boss_state_label != null:
		boss_state_label.text = boss.get_state_label()
	_refresh_shaft_hud()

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
		_show_toast("1.5 秒内再按一次 Esc / Start 退出", Color(1.0, 0.82, 0.36))


# ── 1. 程序化黄黑斜纹贴图（4t 配重块）──

func _build_yellow_black_stripe_texture() -> ImageTexture:
	const SZ: int = 128
	var img := Image.create(SZ, SZ, false, Image.FORMAT_RGBA8)
	var yellow := Color(0.98, 0.78, 0.12, 1.0)
	var charcoal := Color(0.10, 0.10, 0.12, 1.0)
	for y in range(SZ):
		for x in range(SZ):
			var stripe: int = int(floorf(float(x + y) / 22.0)) % 2
			img.set_pixel(x, y, yellow if stripe == 0 else charcoal)
	return ImageTexture.create_from_image(img)


# ── 2. 工业铜铁配重竖井背景装饰 ──

func _build_shaft_decor() -> void:
	if decor_root == null:
		return
	var copper_dark := StandardMaterial3D.new()
	copper_dark.albedo_color = Color(0.42, 0.24, 0.16)
	copper_dark.metallic = 0.68
	copper_dark.roughness = 0.44

	var iron_rail := StandardMaterial3D.new()
	iron_rail.albedo_color = Color(0.24, 0.26, 0.30)
	iron_rail.metallic = 0.78
	iron_rail.roughness = 0.38

	var brass_wheel := StandardMaterial3D.new()
	brass_wheel.albedo_color = Color(0.74, 0.54, 0.22)
	brass_wheel.metallic = 0.78
	brass_wheel.roughness = 0.34

	# 左右与中央 3 条竖井导轨柱
	for wx in WELL_X:
		for sx in [-1.52, 1.52]:
			var rail := MeshInstance3D.new()
			var rm := BoxMesh.new()
			rm.size = Vector3(0.26, 19.0, 0.45)
			rail.mesh = rm
			rail.position = Vector3(wx + sx, 9.5, -1.35)
			rail.set_surface_override_material(0, iron_rail)
			decor_root.add_child(rail)

	# 顶层水平支撑大工字梁（承托 14 根黄铜剪切梁）
	var top_girder := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(22.5, 0.48, 1.45)
	top_girder.mesh = gm
	top_girder.position = Vector3(0.0, BEAM_Y - 0.24, -0.45)
	top_girder.set_surface_override_material(0, iron_rail)
	decor_root.add_child(top_girder)

	# 两侧竖直铜管与背景大型铆接铜柱
	for px in [-13.6, -10.8, 10.8, 13.6]:
		var col := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.38
		cm.bottom_radius = 0.38
		cm.height = 19.0
		col.mesh = cm
		col.position = Vector3(px, 9.5, -2.9)
		col.set_surface_override_material(0, copper_dark)
		decor_root.add_child(col)

	# 3 只缓慢旋转的顶层黄铜滑轮
	_pulley_nodes.clear()
	_pulley_speeds.clear()
	for i in range(WELL_X.size()):
		var wheel := Node3D.new()
		wheel.position = Vector3(WELL_X[i], 16.8, -1.8)
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 1.15
		tm.outer_radius = 1.48
		tm.rings = 24
		tm.ring_segments = 8
		ring.mesh = tm
		ring.rotation.x = PI * 0.5
		ring.set_surface_override_material(0, brass_wheel)
		wheel.add_child(ring)
		for sp in range(4):
			var bar := MeshInstance3D.new()
			var bbm := BoxMesh.new()
			bbm.size = Vector3(2.5, 0.22, 0.18)
			bar.mesh = bbm
			bar.rotation.z = float(sp) * (PI / 4.0)
			bar.set_surface_override_material(0, brass_wheel)
			wheel.add_child(bar)
		decor_root.add_child(wheel)
		_pulley_nodes.append(wheel)
		_pulley_speeds.append(0.32 if (i % 2 == 0) else -0.26)


func _update_shaft_decor(delta: float) -> void:
	for i in range(_pulley_nodes.size()):
		var mult: float = 4.2 if (_weight_anim_active and _weight_anim_phase == 3) else 1.0
		_pulley_nodes[i].rotation.z += _pulley_speeds[i] * mult * delta


# ── 3. 顶层水平剪切梁链（y = 13.0m，14 根厚 ~1.0m 黄铜梁）──

func _build_beam_chain() -> void:
	var chain_root := Node3D.new()
	chain_root.name = "BeamChainRoot"
	cw_root.add_child(chain_root)

	var brass_beam_mat := StandardMaterial3D.new()
	brass_beam_mat.albedo_color = Color(0.90, 0.68, 0.24)
	brass_beam_mat.metallic = 0.84
	brass_beam_mat.roughness = 0.24
	brass_beam_mat.emission_enabled = true
	brass_beam_mat.emission = Color(0.88, 0.62, 0.14)
	brass_beam_mat.emission_energy_multiplier = 0.18

	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = Color(0.24, 0.22, 0.20)
	cap_mat.metallic = 0.72
	cap_mat.roughness = 0.36

	_beam_nodes.clear()
	_beam_states.clear()
	_beam_angles.clear()

	for i in range(BEAM_COUNT):
		var t: float = float(i) / float(BEAM_COUNT - 1)
		var bx: float = lerpf(BEAM_FIRST_X, BEAM_LAST_X, t)
		var pivot := Node3D.new()
		pivot.name = "ShearBeam_%02d" % i
		pivot.position = Vector3(bx, BEAM_Y, -0.35)
		chain_root.add_child(pivot)

		# 厚 ~1.0m 工业黄铜剪切梁主体
		var beam_mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.94, 1.52, 1.04)
		beam_mesh.mesh = box
		beam_mesh.position = Vector3(0.0, 0.76, 0.0)
		beam_mesh.set_surface_override_material(0, brass_beam_mat)
		pivot.add_child(beam_mesh)

		var cap := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(1.06, 0.22, 1.12)
		cap.mesh = cm
		cap.position = Vector3(0.0, 1.48, 0.0)
		cap.set_surface_override_material(0, cap_mat)
		pivot.add_child(cap)

		_beam_nodes.append(pivot)
		_beam_states.append(BeamState.UPRIGHT)
		_beam_angles.append(0.0)


# ── 4. 左右 2 枚红色剪切栓（x = ±9.2m, y = 5.9m，含垂直红连杆接通顶梁！）──

func _build_shear_bolts() -> void:
	_bolt_nodes.clear()
	_bolt_mats.clear()
	_bolt_labels.clear()

	var rod_mat := StandardMaterial3D.new()
	rod_mat.albedo_color = Color(0.68, 0.22, 0.16)
	rod_mat.metallic = 0.60
	rod_mat.roughness = 0.40

	for i in range(2):
		var bpos: Vector3 = BOLT_POSITIONS[i]
		# 垂直拉杆直通 y = 13.0m 顶层黄铜梁链
		var rod := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.09
		rm.bottom_radius = 0.09
		var h: float = BEAM_Y - bpos.y
		rm.height = h
		rod.mesh = rm
		rod.position = Vector3(bpos.x, bpos.y + h * 0.5, -0.35)
		rod.set_surface_override_material(0, rod_mat)
		cw_root.add_child(rod)

		var node := Node3D.new()
		node.name = "RedShearBolt_%d" % i
		node.position = bpos
		cw_root.add_child(node)

		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color(0.96, 0.22, 0.16)
		bmat.emission_enabled = true
		bmat.emission = Color(1.0, 0.28, 0.12)
		bmat.emission_energy_multiplier = 2.4

		var bolt_body := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.34
		cyl.bottom_radius = 0.34
		cyl.height = 1.08
		bolt_body.mesh = cyl
		bolt_body.rotation.z = PI * 0.5
		bolt_body.set_surface_override_material(0, bmat)
		node.add_child(bolt_body)

		var head_hex := MeshInstance3D.new()
		var hx := CylinderMesh.new()
		hx.top_radius = 0.46
		hx.bottom_radius = 0.46
		hx.height = 0.28
		hx.radial_segments = 6
		head_hex.mesh = hx
		head_hex.rotation.x = PI * 0.5
		head_hex.position = Vector3(0.0, 0.0, 0.46)
		head_hex.set_surface_override_material(0, bmat)
		node.add_child(head_hex)

		var lbl := Label3D.new()
		lbl.text = "红栓\nX/J·D-60"
		lbl.font_size = 28
		lbl.pixel_size = 0.011
		lbl.position = Vector3(0.0, 0.96, 0.55)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.modulate = Color(1.0, 0.54, 0.36)
		lbl.outline_size = 6
		lbl.outline_modulate = Color(0.06, 0.06, 0.08)
		if _sys_font != null:
			lbl.font = _sys_font
		node.add_child(lbl)

		_bolt_nodes.append(node)
		_bolt_mats.append(bmat)
		_bolt_labels.append(lbl)


# ── 5. 中段悬吊黄铜道岔钟铃（Y 键 0 耗蓝，可预切或在 0.95s 崩塌窗口内改道！）──

func _build_track_switch_bell() -> void:
	var bell_root := Node3D.new()
	bell_root.name = "TrackSwitchBell"
	bell_root.position = BELL_POS
	cw_root.add_child(bell_root)

	# 悬吊钢杆接顶
	var stem := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.08
	sm.bottom_radius = 0.08
	sm.height = 3.2
	stem.mesh = sm
	stem.position = Vector3(0.0, 1.6, 0.0)
	var stem_mat := StandardMaterial3D.new()
	stem_mat.albedo_color = Color(0.45, 0.38, 0.28)
	stem_mat.metallic = 0.80
	stem.set_surface_override_material(0, stem_mat)
	bell_root.add_child(stem)

	_bell_pivot = Node3D.new()
	bell_root.add_child(_bell_pivot)

	var bell_mat := StandardMaterial3D.new()
	bell_mat.albedo_color = Color(0.98, 0.78, 0.24)
	bell_mat.metallic = 0.88
	bell_mat.roughness = 0.20
	bell_mat.emission_enabled = true
	bell_mat.emission = Color(1.0, 0.78, 0.18)
	bell_mat.emission_energy_multiplier = 0.65

	var bell_cone := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.42
	cm.bottom_radius = 0.92
	cm.height = 1.15
	cm.radial_segments = 24
	bell_cone.mesh = cm
	bell_cone.position = Vector3(0.0, -0.58, 0.0)
	bell_cone.set_surface_override_material(0, bell_mat)
	_bell_pivot.add_child(bell_cone)

	# 道岔指针箭头（实时指向当前选中落井：-6.5 / 0.0 / +6.5）
	_switch_pointer = Node3D.new()
	_switch_pointer.position = Vector3(0.0, -1.42, 0.35)
	bell_root.add_child(_switch_pointer)

	var ptr_mat := StandardMaterial3D.new()
	ptr_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ptr_mat.albedo_color = Color(0.32, 0.98, 0.94)
	var ptr_mesh := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.0
	pm.bottom_radius = 0.36
	pm.height = 0.95
	ptr_mesh.mesh = pm
	ptr_mesh.position = Vector3(0.0, -0.45, 0.0)
	ptr_mesh.rotation.z = PI # 尖端朝下指向落井方向
	ptr_mesh.set_surface_override_material(0, ptr_mat)
	_switch_pointer.add_child(ptr_mesh)

	var blbl := Label3D.new()
	blbl.text = "道岔钟 [Y]"
	blbl.font_size = 32
	blbl.pixel_size = 0.012
	blbl.position = Vector3(0.0, 0.52, 0.65)
	blbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	blbl.no_depth_test = true
	blbl.modulate = Color(1.0, 0.92, 0.42)
	blbl.outline_size = 6
	blbl.outline_modulate = Color(0.04, 0.05, 0.08)
	if _sys_font != null:
		blbl.font = _sys_font
	bell_root.add_child(blbl)


# ── 6. 3 块黄黑条纹 4t / 4t+ 配重块 + 气压助落缸 + 红黑不可弹反阴影 ──

func _build_counterweights() -> void:
	_weight_nodes.clear()
	_weight_shadow_nodes.clear()
	_weight_shadow_mats.clear()
	_weight_shadow_labels.clear()
	_well_arrow_mats.clear()

	var hazard_mat := StandardMaterial3D.new()
	hazard_mat.albedo_texture = _hazard_tex
	hazard_mat.uv1_scale = Vector3(2.0, 2.0, 1.0)
	hazard_mat.roughness = 0.44
	hazard_mat.metallic = 0.30

	var cyl_mat := StandardMaterial3D.new()
	cyl_mat.albedo_color = Color(0.32, 0.36, 0.42)
	cyl_mat.metallic = 0.85
	cyl_mat.roughness = 0.28

	var trim_iron := StandardMaterial3D.new()
	trim_iron.albedo_color = Color(0.14, 0.14, 0.16)
	trim_iron.metallic = 0.80
	trim_iron.roughness = 0.35

	for i in range(3):
		var wx: float = WELL_X[i]
		var is_center: bool = (i == 1)
		var blk_w: float = 3.0 if is_center else 2.6
		var blk_h: float = 3.3 if is_center else 3.0

		# 气压助落钢缸（顶棚直插配重上方）
		var cyl_node := MeshInstance3D.new()
		cyl_node.name = "PneumaticCylinder_%d" % i
		var cm := CylinderMesh.new()
		cm.top_radius = 0.36
		cm.bottom_radius = 0.36
		cm.height = 7.6
		cyl_node.mesh = cm
		cyl_node.position = Vector3(wx, 15.2, -0.35)
		cyl_node.set_surface_override_material(0, cyl_mat)
		cw_root.add_child(cyl_node)

		# 4t / 4t+ 配重块本体（显式标记 unparryable = true！）
		var wnode := Node3D.new()
		wnode.name = "Counterweight_%d" % i
		wnode.position = Vector3(wx, WEIGHT_HOME_Y, 0.0)
		wnode.add_to_group(&"unparryable_hazards")
		wnode.set_meta("unparryable", true)
		wnode.set_meta("well_idx", i)
		cw_root.add_child(wnode)

		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(blk_w, blk_h, 1.55)
		body.mesh = bm
		body.position = Vector3(0.0, blk_h * 0.5, 0.0)
		body.set_surface_override_material(0, hazard_mat)
		wnode.add_child(body)

		var cap := MeshInstance3D.new()
		var cbm := BoxMesh.new()
		cbm.size = Vector3(blk_w + 0.22, 0.34, 1.66)
		cap.mesh = cbm
		cap.position = Vector3(0.0, blk_h - 0.16, 0.0)
		cap.set_surface_override_material(0, trim_iron)
		wnode.add_child(cap)

		var wlbl := Label3D.new()
		wlbl.text = "4t+" if is_center else "4t"
		wlbl.font_size = 64
		wlbl.pixel_size = 0.014
		wlbl.position = Vector3(0.0, blk_h * 0.52, 0.88)
		wlbl.modulate = Color(1.0, 0.90, 0.26)
		wlbl.outline_size = 9
		wlbl.outline_modulate = Color(0.04, 0.04, 0.06)
		if _sys_font != null:
			wlbl.font = _sys_font
		wnode.add_child(wlbl)

		# P2 中央主井初始铁封锁十字条
		if is_center:
			_weight_lock_bars = Node3D.new()
			_weight_lock_bars.name = "P2LockBars"
			for ang in [-0.55, 0.55]:
				var bar := MeshInstance3D.new()
				var barm := BoxMesh.new()
				barm.size = Vector3(3.8, 0.28, 0.20)
				bar.mesh = barm
				bar.position = Vector3(0.0, blk_h * 0.5, 0.95)
				bar.rotation.z = ang
				bar.set_surface_override_material(0, trim_iron)
				_weight_lock_bars.add_child(bar)
			var lock_lbl := Label3D.new()
			lock_lbl.text = "P2 解锁"
			lock_lbl.font_size = 34
			lock_lbl.pixel_size = 0.012
			lock_lbl.position = Vector3(0.0, blk_h * 0.5 - 0.72, 1.05)
			lock_lbl.modulate = Color(0.95, 0.54, 0.34)
			lock_lbl.outline_size = 6
			lock_lbl.outline_modulate = Color(0.04, 0.04, 0.06)
			if _sys_font != null:
				lock_lbl.font = _sys_font
			_weight_lock_bars.add_child(lock_lbl)
			wnode.add_child(_weight_lock_bars)

		_weight_nodes.append(wnode)

		# 地面红黑不可弹反警示阴影 + 弱指示轨道垫
		var smat := StandardMaterial3D.new()
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.albedo_color = Color(0.28, 0.14, 0.14, 0.24)
		var sh := Node3D.new()
		sh.name = "UnparryableShadow_%d" % i
		sh.position = Vector3(wx, 0.05, 0.0)
		sh.set_meta("unparryable", true)
		var sh_mesh := MeshInstance3D.new()
		var shm := BoxMesh.new()
		shm.size = Vector3(blk_w + 0.5, 0.10, 2.2)
		sh_mesh.mesh = shm
		sh_mesh.set_surface_override_material(0, smat)
		sh.add_child(sh_mesh)

		var slbl := Label3D.new()
		slbl.text = "✕ 不可弹反"
		slbl.font_size = 32
		slbl.pixel_size = 0.012
		slbl.position = Vector3(0.0, 0.55, 0.85)
		slbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		slbl.no_depth_test = true
		slbl.modulate = Color(1.0, 0.22, 0.18)
		slbl.outline_size = 6
		slbl.outline_modulate = Color(0.04, 0.04, 0.06)
		slbl.visible = false
		if _sys_font != null:
			slbl.font = _sys_font
		sh.add_child(slbl)

		cw_root.add_child(sh)
		_weight_shadow_nodes.append(sh)
		_weight_shadow_mats.append(smat)
		_weight_shadow_labels.append(slbl)

		# 井口弱选中指示条
		var arrow_mat := StandardMaterial3D.new()
		arrow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		arrow_mat.albedo_color = Color(0.32, 0.96, 0.92)
		var bar_top := MeshInstance3D.new()
		var btm := BoxMesh.new()
		btm.size = Vector3(blk_w + 0.2, 0.18, 0.45)
		bar_top.mesh = btm
		bar_top.position = Vector3(wx, 12.25, 0.2)
		bar_top.set_surface_override_material(0, arrow_mat)
		cw_root.add_child(bar_top)
		_well_arrow_mats.append(arrow_mat)


func is_counterweight_unparryable() -> bool:
	return true


# ── 7. 红栓切断 / 道岔钟改道 / 14 梁崩塌 / 4t 配重砸落 / 6s 绞盘复位 ──

func get_bolt_intact(idx: int) -> bool:
	if idx < 0 or idx >= 2:
		return false
	return bolt_intact[idx]


func is_well_unlocked(well_idx: int) -> bool:
	if well_idx < 0 or well_idx >= well_unlocked.size():
		return false
	return well_unlocked[well_idx]


func get_active_well_x() -> float:
	return WELL_X[clampi(active_well_idx, 0, WELL_X.size() - 1)]


func set_active_well(well_idx: int) -> bool:
	var clamped: int = clampi(well_idx, 0, WELL_X.size() - 1)
	if not well_unlocked[clamped]:
		return false
	active_well_idx = clamped
	_update_switch_visuals()
	return true


func unlock_phase_2_center_well() -> void:
	well_unlocked[1] = true
	if _weight_lock_bars != null:
		_weight_lock_bars.visible = false
	_update_switch_visuals()
	_refresh_shaft_hud()


## Y 键敲响道岔钟（0 耗蓝，可预切 OR 在 0.95s 崩塌窗口内实时改道，同步吓飞 Boss 安全帽！）
func toggle_track_switch() -> int:
	# 顺序循环所有已解锁配重井：P1 (0 <-> 2) / P2 (0 -> 1 -> 2 -> 0)
	var unlocked_list: Array[int] = []
	for i in range(well_unlocked.size()):
		if well_unlocked[i]:
			unlocked_list.append(i)
	var cur_pos: int = unlocked_list.find(active_well_idx)
	var next_well: int = unlocked_list[(cur_pos + 1) % unlocked_list.size()]
	active_well_idx = next_well
	switch_bells_rung_total += 1
	_bell_swing_vel = 8.5 if (next_well >= 1) else -8.5

	if collapse_active or (_weight_anim_active and _weight_anim_phase == 0):
		reroute_count_this_collapse += 1
		if collapse_source == "boss_rivet":
			_show_toast("反手敲钟反转！→ %s 扣扁督工！" % WELL_NAMES[next_well], Color(0.42, 1.0, 0.84))
		else:
			_show_toast("改道成功！→ %s！" % WELL_NAMES[next_well], Color(0.42, 0.98, 0.96))
	else:
		_show_toast("道岔预切：→ %s" % WELL_NAMES[next_well], Color(0.46, 0.96, 0.98))

	if audio_chime != null:
		audio_chime.play_parry_ding()
	if boss != null and is_instance_valid(boss):
		boss.on_bell_chimed()
	_update_switch_visuals()
	return next_well


func _on_player_chime_started() -> void:
	if _switch_bell_cd > 0.0:
		return
	_switch_bell_cd = 0.08
	toggle_track_switch()


func _tick_bell_swing(delta: float) -> void:
	if _bell_pivot == null:
		return
	var spring_acc: float = -28.0 * _bell_swing_angle - 4.2 * _bell_swing_vel
	_bell_swing_vel += spring_acc * delta
	_bell_swing_angle += _bell_swing_vel * delta
	_bell_pivot.rotation.z = _bell_swing_angle


func _update_switch_visuals() -> void:
	var target_x: float = get_active_well_x()
	if _switch_pointer != null:
		var ang: float = clampf((target_x - BELL_POS.x) / 10.0, -0.68, 0.68)
		_switch_pointer.rotation.z = ang
	for i in range(_well_arrow_mats.size()):
		if not well_unlocked[i]:
			_well_arrow_mats[i].albedo_color = Color(0.24, 0.22, 0.22)
		elif i == active_well_idx:
			_well_arrow_mats[i].albedo_color = Color(1.0, 0.86, 0.24)
		else:
			_well_arrow_mats[i].albedo_color = Color(0.28, 0.36, 0.42)


## 剪断左(0)或右(1)红色剪切栓，启动 14 根黄铜剪切梁顺序崩塌 + 0.95s 改道窗口！
func cut_shear_bolt(bolt_idx: int, source: String = "player_whip") -> bool:
	if bolt_idx < 0 or bolt_idx >= 2:
		return false
	if not bolt_intact[bolt_idx]:
		return false
	if collapse_active or _weight_anim_active or (boss != null and boss.is_defeated):
		return false

	bolt_intact[bolt_idx] = false
	_bolt_nodes[bolt_idx].visible = false
	collapse_active = true
	collapse_dir = 1 if bolt_idx == 0 else -1
	collapse_source = source
	reroute_window_timer = REROUTE_WINDOW_SEC
	reroute_count_this_collapse = 0
	total_collapses_triggered += 1
	weight_dropped = false
	last_drop_hit_boss = false
	last_drop_damage = 0
	winch_reset_timer = 0.0
	_beam_tip_queue_cursor = 0
	_beam_step_timer = 0.0
	_beam_tips_done = false
	if boss != null:
		boss.panic_active = true

	_spawn_spark_burst(BOLT_POSITIONS[bolt_idx], Color(1.0, 0.46, 0.16), 16)
	_spawn_world_popup("红栓崩断！", Color(1.0, 0.42, 0.20), BOLT_POSITIONS[bolt_idx] + Vector3(0.0, 1.0, 0.5))

	# 若是 Boss 自己射断红栓，Boss 会企图把配重引向玩家当前所在井位！逼玩家按 Y 反转砸 Boss！
	if source == "boss_rivet":
		boss_bolt_triggers_total += 1
		var target_well: int = _pick_well_closest_to_x(player.global_position.x)
		active_well_idx = target_well
		_update_switch_visuals()
		_show_toast("Boss 打断红栓想砸你！快按 Y (0.95s 窗) 反转扣扁它！", Color(1.0, 0.36, 0.20))
	else:
		_show_toast("剪切梁连锁崩塌！0.95s 内可按 Y 切换落井（4t 不可弹反！）", Color(1.0, 0.88, 0.30))

	if audio_chime != null:
		audio_chime.play_iron_clang()
	_on_camera_shake(0.28, 0.18)
	return true


func _pick_well_closest_to_x(x_pos: float) -> int:
	var best_i: int = 0
	var best_d: float = 999.0
	for i in range(3):
		if not well_unlocked[i]:
			continue
		var d: float = absf(x_pos - WELL_X[i])
		if d < best_d:
			best_d = d
			best_i = i
	return best_i


func _tick_beam_collapse(delta: float) -> void:
	# 推进已倾倒黄铜梁的旋转动画
	for i in range(_beam_nodes.size()):
		if _beam_states[i] == BeamState.TIPPING:
			var ang: float = _beam_angles[i] + delta * 10.5
			if ang >= 1.24:
				ang = 1.24
				_beam_states[i] = BeamState.DOWN
			_beam_angles[i] = ang
			_beam_nodes[i].rotation.z = -float(collapse_dir) * ang

	if not collapse_active:
		return

	if reroute_window_timer > 0.0:
		reroute_window_timer = maxf(0.0, reroute_window_timer - delta)

	if not _beam_tips_done:
		_beam_step_timer -= delta
		if _beam_step_timer <= 0.0:
			var beam_idx: int = _beam_tip_queue_cursor if collapse_dir > 0 else (BEAM_COUNT - 1 - _beam_tip_queue_cursor)
			if _beam_tip_queue_cursor < BEAM_COUNT:
				_beam_states[beam_idx] = BeamState.TIPPING
				_play_beam_clang(_beam_tip_queue_cursor)
				_spawn_spark_burst(_beam_nodes[beam_idx].global_position + Vector3(0.0, 1.1, 0.45), Color(1.0, 0.88, 0.30), 6)
				_beam_tip_queue_cursor += 1
				_beam_step_timer = BEAM_STEP_DELAY
			else:
				_beam_tips_done = true
				# 所有 14 根剪切梁顺序倾倒完毕，等到改道窗走完立刻启动气压释放 4t 配重！
	elif reroute_window_timer <= 0.0 and not _weight_anim_active:
		collapse_active = false
		_start_weight_drop(active_well_idx)


func _start_weight_drop(well_idx: int) -> void:
	_dropping_well_idx = clampi(well_idx, 0, 2)
	last_drop_well_idx = _dropping_well_idx
	_weight_anim_active = true
	_weight_anim_phase = 0
	_weight_anim_timer = PNEUMATIC_TELEGRAPH_SEC
	if audio_chime != null:
		audio_chime.play_beetle_steam_chug()


func _tick_weight_animation(delta: float) -> void:
	if not _weight_anim_active:
		return
	_weight_anim_timer -= delta
	var wnode: Node3D = _weight_nodes[_dropping_well_idx]
	match _weight_anim_phase:
		0: # 气压释放预警
			if _weight_anim_timer <= 0.0:
				_weight_anim_phase = 1
				_weight_anim_timer = WEIGHT_DROP_SEC
		1: # 4t 块高速砸落
			var frac: float = clampf(1.0 - _weight_anim_timer / WEIGHT_DROP_SEC, 0.0, 1.0)
			wnode.position.y = lerpf(WEIGHT_HOME_Y, 0.0, frac * frac)
			if _weight_anim_timer <= 0.0:
				wnode.position.y = 0.0
				_resolve_weight_impact(_dropping_well_idx)
				_weight_anim_phase = 2
				_weight_anim_timer = WEIGHT_DWELL_SEC
		2: # 压底停留
			if _weight_anim_timer <= 0.0:
				_weight_anim_phase = 3
				_weight_anim_timer = 1.0
				winch_reset_timer = WEIGHT_WINCH_RESET_SEC
		3: # 绞盘升回原位
			var frac2: float = clampf(1.0 - _weight_anim_timer / 1.0, 0.0, 1.0)
			wnode.position.y = lerpf(0.0, WEIGHT_HOME_Y, frac2)
			if _weight_anim_timer <= 0.0:
				wnode.position.y = WEIGHT_HOME_Y
				_weight_anim_active = false
				if boss != null:
					boss.panic_active = false


func _resolve_weight_impact(well_idx: int) -> void:
	weight_dropped = true
	var wx: float = WELL_X[well_idx]
	var is_center: bool = (well_idx == 1)
	_spawn_spark_burst(Vector3(wx, 0.4, 0.6), Color(1.0, 0.84, 0.22), 20)
	_on_camera_shake(0.58, 0.34)
	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()

	# 诚实物理：4t 配重显式不可弹反！若玩家硬站井下即使按了 LB/B+LB 也拒绝弹反并轻擦 1 HP 推开不卡模！
	var half_hit_w: float = 1.95 if is_center else 1.75
	if player != null and absf(player.global_position.x - wx) <= half_hit_w and player.global_position.y <= 3.6:
		var tried_parry: bool = (player._parry_window_timer > 0.0 or player.current_state == EevoPlayer.MoveState.BELL_TUCK)
		if tried_parry:
			player_parry_rejected_by_weight = true
			if audio_chime != null:
				audio_chime.play_guard_break_clack()
			_show_toast("4t 配重不可弹反！请闪开或提前敲 Y 改道！", Color(1.0, 0.28, 0.22))
		else:
			_show_toast("被 4t 配重擦中！注意红黑警示阴影！", Color(1.0, 0.42, 0.26))
		var push_x: float = -1.0 if player.global_position.x <= wx else 1.0
		player.take_damage(1, Vector3(push_x, 0.65, 0.0), &"unparryable_weight")
		player.global_position.x = wx + push_x * (half_hit_w + 0.85)

	# Boss 判定（边井 16 HP / P2 中井 18 HP + 2.0s 压扁眩晕！）
	var hit_boss: bool = false
	var boss_reach: float = 2.75 if is_center else 2.55
	if boss != null and not boss.is_defeated and absf(boss.global_position.x - wx) <= boss_reach:
		hit_boss = boss.apply_weight_slam(is_center)
		last_drop_damage = BossDomino.WEIGHT_CENTER_DAMAGE if is_center else BossDomino.WEIGHT_SIDE_DAMAGE
	else:
		last_drop_damage = 0
		_spawn_world_popup("落空！留意督工位置", Color(0.96, 0.82, 0.42), Vector3(wx, 4.0, 0.5))

	last_drop_hit_boss = hit_boss
	if hit_boss and audio_chime != null:
		audio_chime.play_jackpot_chime()


func _update_danger_shadows() -> void:
	var warn_active: bool = collapse_active or (_weight_anim_active and _weight_anim_phase <= 1)
	var target_well: int = _dropping_well_idx if _weight_anim_active else active_well_idx
	var pulse: float = 0.5 + 0.5 * sin(_anim_time * 24.0)
	for i in range(3):
		var is_danger: bool = warn_active and i == target_well
		if is_danger:
			# 醒目红黑闪烁不可弹反警示阴影
			_weight_shadow_mats[i].albedo_color = Color(0.96, 0.10, 0.10, 0.55 + 0.35 * pulse) if (int(_anim_time * 12.0) % 2 == 0) else Color(0.08, 0.06, 0.06, 0.78)
			_weight_shadow_labels[i].visible = true
		elif i == active_well_idx and well_unlocked[i]:
			_weight_shadow_mats[i].albedo_color = Color(0.98, 0.78, 0.18, 0.24)
			_weight_shadow_labels[i].visible = false
		else:
			_weight_shadow_mats[i].albedo_color = Color(0.18, 0.14, 0.14, 0.12)
			_weight_shadow_labels[i].visible = false


func _tick_winch_reset(delta: float) -> void:
	if winch_reset_timer <= 0.0:
		return
	winch_reset_timer = maxf(0.0, winch_reset_timer - delta)
	if winch_reset_timer <= 0.0 and (boss == null or not boss.is_defeated):
		reset_shaft_mechanism()
		_show_toast("绞盘复位完成！14 梁与双红栓重新就位！", Color(0.56, 0.96, 0.92))


func reset_shaft_mechanism() -> void:
	collapse_active = false
	collapse_source = ""
	reroute_window_timer = 0.0
	reroute_count_this_collapse = 0
	_beam_tips_done = false
	_beam_tip_queue_cursor = 0
	_weight_anim_active = false
	winch_reset_timer = 0.0
	weight_dropped = false
	if boss != null:
		boss.panic_active = false
	for i in range(BEAM_COUNT):
		_beam_states[i] = BeamState.UPRIGHT
		_beam_angles[i] = 0.0
		_beam_nodes[i].rotation.z = 0.0
	for b in range(2):
		bolt_intact[b] = true
		_bolt_nodes[b].visible = true
	for w in range(3):
		_weight_nodes[w].position.y = WEIGHT_HOME_Y


# ── 8. 玩家 X/J 砍栓 / D-60 远狙红栓 / Boss 自己射栓触发 ──

func _check_player_whip_bolt_cuts() -> void:
	if player == null:
		return
	var cur_cd: float = float(player._attack_cooldown)
	var just_swung: bool = cur_cd > _prev_player_attack_cd + 0.05
	_prev_player_attack_cd = cur_cd
	if not just_swung:
		return

	var aim_2d: Vector2 = player.get_dash_aim_vector()
	var whip_center: Vector3 = player.global_position + Vector3(player.facing * 1.25, 0.2, 0.0)
	if Input.is_action_pressed(&"move_up") or aim_2d.y > 0.5:
		whip_center = player.global_position + Vector3(0.0, 1.35, 0.0)
	elif (Input.is_action_pressed(&"move_down") or aim_2d.y < -0.5) and not player.is_on_floor():
		whip_center = player.global_position + Vector3(0.0, -1.1, 0.0)

	for i in range(2):
		if not bolt_intact[i]:
			continue
		if Vector2(whip_center.x - BOLT_POSITIONS[i].x, whip_center.y - BOLT_POSITIONS[i].y).length() <= 2.35:
			cut_shear_bolt(i, "player_whip")
			break


func _check_projectile_bolt_hits() -> void:
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		var proj := node as EnemyProjectile
		if proj == null or not is_instance_valid(proj) or proj.is_queued_for_deletion():
			continue
		if proj.is_player_reflected:
			# D-60 吞弹反吐远程崩断红栓！
			for i in range(2):
				if bolt_intact[i] and Vector2(proj.global_position.x - BOLT_POSITIONS[i].x, proj.global_position.y - BOLT_POSITIONS[i].y).length() <= 1.40:
					cut_shear_bolt(i, "player_d60")
					proj.queue_free()
					break
		elif bool(proj.get_meta("targets_bolt_idx", -1) >= 0):
			var target_b: int = int(proj.get_meta("targets_bolt_idx", -1))
			if target_b >= 0 and target_b < 2 and bolt_intact[target_b]:
				if Vector2(proj.global_position.x - BOLT_POSITIONS[target_b].x, proj.global_position.y - BOLT_POSITIONS[target_b].y).length() <= 0.90:
					cut_shear_bolt(target_b, "boss_rivet")
					proj.queue_free()


func _sync_boss_bolt_context() -> void:
	if boss != null:
		boss.set_bolt_context(bolt_intact[0], bolt_intact[1], BOLT_POSITIONS[0], BOLT_POSITIONS[1])


# ── 9. Boss 招式回调 ──

func _on_boss_swing_hit_check(center: Vector3, half_extents: Vector2) -> void:
	if player == null:
		return
	if absf(player.global_position.x - center.x) <= half_extents.x + 0.35 and absf(player.global_position.y - center.y) <= half_extents.y + 0.62:
		if player._parry_window_timer <= 0.0:
			var push_x: float = signf(player.global_position.x - boss.global_position.x)
			if absf(push_x) < 0.1:
				push_x = -1.0
			player.take_damage(1, Vector3(push_x, 0.45, 0.0), &"rivet_swing")


func _on_mortar_target_marked(land_x: float) -> void:
	var marker := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.72
	rm.bottom_radius = 0.72
	rm.height = 0.08
	marker.mesh = rm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.36, 0.16, 0.68)
	marker.set_surface_override_material(0, mat)
	cw_root.add_child(marker)
	marker.global_position = Vector3(land_x, 0.06, 0.35)
	var tw := create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.96)
	tw.tween_callback(marker.queue_free)


func _on_boss_steam_drop(boss_pos: Vector3, is_p2: bool) -> void:
	_spawn_spark_burst(boss_pos + Vector3(0.0, 0.25, 0.4), Color(0.86, 0.94, 1.0), 14)
	if is_p2:
		_on_camera_shake(0.35, 0.22)


func _on_boss_skid_settled(boss_pos: Vector3, hit_wall: bool, _dmg: int) -> void:
	_spawn_spark_burst(boss_pos + Vector3(0.0, 1.0, 0.5), Color(1.0, 0.76, 0.20), 18 if hit_wall else 12)


# ── 10. 单向钢格栅栈桥与升调金属 TING-TING-CLANG 音库 ──

func _build_oneway_platforms() -> void:
	if oneway_root == null:
		return
	_oneway_bodies.clear()
	var deck_mat := StandardMaterial3D.new()
	deck_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	deck_mat.albedo_color = Color(0.42, 0.34, 0.24, 0.86)
	deck_mat.metallic = 0.68
	deck_mat.roughness = 0.38

	for spec in ONEWAY_SPECS:
		var pos: Vector3 = spec["pos"]
		var sz: Vector3 = spec["size"]
		var body := StaticBody3D.new()
		body.name = String(spec["name"])
		body.position = pos
		body.set_script(preload("res://scripts/wall_surface.gd"))
		body.set("surface_kind", WallSurface.SurfaceKind.SOLID)
		oneway_root.add_child(body)

		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = sz
		col.shape = box
		body.add_child(col)

		var vis := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = sz
		vis.mesh = bm
		vis.set_surface_override_material(0, deck_mat)
		body.add_child(vis)

		_oneway_bodies.append({
			"col": col,
			"top_y": pos.y + sz.y * 0.5,
		})


func _update_oneway_platforms() -> void:
	if player == null:
		return
	var foot_y: float = player.global_position.y - 0.56
	var drop_through: bool = Input.is_action_pressed(&"move_down") and Input.is_action_just_pressed(&"jump_glide")
	for info in _oneway_bodies:
		var col := info["col"] as CollisionShape3D
		var top_y: float = float(info["top_y"])
		if col != null:
			col.disabled = not ((foot_y >= top_y - 0.16) and (player.velocity.y <= 0.8) and not drop_through)


func _build_beam_clang_sound_bank() -> void:
	_beam_wavs.clear()
	_beam_players.clear()
	const SAMPLE_RATE: int = 22050
	const NUM_SAMPLES: int = 2600 # ~0.12s 清脆黄铜撞击 TING → CLANG!
	for i in range(BEAM_COUNT):
		var f: float = 420.0 * pow(1.075, float(i))
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = SAMPLE_RATE
		wav.stereo = false
		var buf := PackedByteArray()
		buf.resize(NUM_SAMPLES * 2)
		for s in range(NUM_SAMPLES):
			var t: float = float(s) / float(SAMPLE_RATE)
			var env: float = minf(1.0, t / 0.002) * exp(-t * 28.0)
			var sig: float = (sin(TAU * f * t) * 0.55 + sin(TAU * f * 2.41 * t) * 0.30 + sin(TAU * f * 3.92 * t) * 0.15) * env * 0.52
			var iv: int = clampi(int(sig * 32767.0), -32767, 32767)
			buf.encode_s16(s * 2, iv)
		wav.data = buf
		_beam_wavs.append(wav)
	for _p in range(6):
		var ap := AudioStreamPlayer.new()
		ap.volume_db = -6.0
		add_child(ap)
		_beam_players.append(ap)


func _play_beam_clang(step_idx: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _beam_wavs.is_empty() or _beam_players.is_empty():
		return
	var idx: int = clampi(step_idx, 0, _beam_wavs.size() - 1)
	var ap: AudioStreamPlayer = _beam_players[_beam_player_cursor % _beam_players.size()]
	_beam_player_cursor += 1
	ap.stream = _beam_wavs[idx]
	ap.play()


# ── 11. 重打 / D-72 退门 / 镜头震动 / HUD ──

func full_retry_reset() -> void:
	Engine.time_scale = 1.0
	_hitstop_active = false
	_clear_projectiles()
	well_unlocked = [true, false, true]
	active_well_idx = 0
	if _weight_lock_bars != null:
		_weight_lock_bars.visible = true
	total_collapses_triggered = 0
	boss_bolt_triggers_total = 0
	switch_bells_rung_total = 0
	last_drop_well_idx = -1
	last_drop_hit_boss = false
	last_drop_damage = 0
	player_parry_rejected_by_weight = false
	reset_shaft_mechanism()
	boss.force_retry_reset()
	player.reset_for_playground(PLAYER_SPAWN)
	player.respawn_position = PLAYER_SPAWN
	_prev_player_attack_cd = 0.0
	_update_switch_visuals()
	_refresh_player_hud()
	_refresh_boss_hud()
	_refresh_shaft_hud()
	_show_toast("已重打！应力督工 92/92 HP · 14 梁与 3×4t 就位！", Color(1.0, 0.88, 0.36))


func escape_reset() -> void:
	Engine.time_scale = 1.0
	_hitstop_active = false
	_clear_projectiles()
	if not boss.permanently_defeated:
		well_unlocked = [true, false, true]
		active_well_idx = 0
		if _weight_lock_bars != null:
			_weight_lock_bars.visible = true
		reset_shaft_mechanism()
		boss.reset_on_escape()
		_update_switch_visuals()
		_show_toast("已从 D-72 高位退门脱战，督工恢复 92/92 HP", Color(0.76, 0.92, 0.98))
	else:
		_show_toast("已退回起点！已击败的督工不会复活", Color(0.62, 0.98, 0.76))
	player.reset_for_playground(PLAYER_SPAWN)
	_refresh_player_hud()
	_refresh_boss_hud()
	_refresh_shaft_hud()


func _on_escape_zone_entered(body: Node3D) -> void:
	if body.is_in_group(&"player"):
		_show_toast("抵达 D-72 高位退门！按 T 键安全脱战", Color(0.42, 0.96, 1.0))


func _clear_projectiles() -> void:
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		node.queue_free()


func _update_camera(delta: float) -> void:
	var want_panorama: bool = collapse_active or _weight_anim_active
	if want_panorama:
		_cam_zoom_t = move_toward(_cam_zoom_t, 1.0, delta / 0.32)
	else:
		_cam_zoom_t = move_toward(_cam_zoom_t, 0.0, delta / 0.65)
	var eased: float = _cam_zoom_t * _cam_zoom_t * (3.0 - 2.0 * _cam_zoom_t)
	var cur_z: float = lerpf(CAM_BATTLE_Z, CAM_PANORAMA_Z, eased)
	var half_h: float = tan(deg_to_rad(CAM_FOV_DEG * 0.5)) * cur_z
	var half_w: float = half_h * (16.0 / 9.0)
	var vp := get_viewport()
	if vp != null and vp.get_visible_rect().size.y > 1.0:
		half_w = half_h * (vp.get_visible_rect().size.x / vp.get_visible_rect().size.y)

	var focus_x: float = lerpf(player.global_position.x, boss.global_position.x, 0.36)
	var focus_y: float = lerpf(player.global_position.y + 4.4, 8.2, 0.50)
	var bx: float = 0.0 if half_w >= (HALL_OUTER_MAX_X - HALL_OUTER_MIN_X) * 0.5 else clampf(focus_x, HALL_OUTER_MIN_X + half_w, HALL_OUTER_MAX_X - half_w)
	var by: float = 9.5 if half_h >= (HALL_OUTER_MAX_Y - HALL_OUTER_MIN_Y) * 0.5 else clampf(focus_y, HALL_OUTER_MIN_Y + half_h, HALL_OUTER_MAX_Y - half_h)

	var desired := Vector3(lerpf(bx, CAM_PANORAMA_POS.x, eased), lerpf(by, CAM_PANORAMA_POS.y, eased), cur_z)
	camera.position = camera.position.lerp(desired, minf(1.0, delta * 8.5))
	camera.position.z = cur_z

	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var falloff: float = _shake_timer / maxf(0.01, _shake_duration)
		camera.h_offset = randf_range(-1.0, 1.0) * _shake_strength * falloff
		camera.v_offset = randf_range(-1.0, 1.0) * _shake_strength * falloff
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0


func _spawn_spark_burst(pos: Vector3, color: Color, count: int) -> void:
	for _i in range(count):
		var sp := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.16, 0.16, 0.16)
		sp.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = color
		sp.set_surface_override_material(0, mat)
		cw_root.add_child(sp)
		sp.global_position = pos
		var vel := Vector3(randf_range(-4.2, 4.2), randf_range(1.0, 6.2), randf_range(-0.6, 0.6))
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(sp, "global_position", pos + vel * 0.34, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(sp, "scale", Vector3.ZERO, 0.34)
		tw.chain().tween_callback(sp.queue_free)


func _spawn_world_popup(text: String, color: Color, pos: Vector3) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 36
	lbl.pixel_size = 0.011
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.modulate = color
	lbl.outline_size = 7
	lbl.outline_modulate = Color(0.04, 0.05, 0.08, 0.95)
	if _sys_font != null:
		lbl.font = _sys_font
	lbl.top_level = true
	cw_root.add_child(lbl)
	lbl.global_position = pos
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", pos.y + 1.0, 0.92)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.92).set_delay(0.32)
	tw.chain().tween_callback(lbl.queue_free)


func _on_camera_shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = duration
	_shake_timer = maxf(_shake_timer, duration)


func _on_hitstop(duration: float) -> void:
	if _hitstop_active or player.has_swallowed_projectile:
		return
	_hitstop_active = true
	Engine.time_scale = 0.08
	await get_tree().create_timer(duration, true, false, true).timeout
	_hitstop_active = false
	if is_instance_valid(player) and not player.has_swallowed_projectile:
		Engine.time_scale = 1.0


func _on_respawn_flash() -> void:
	if flash_overlay == null:
		return
	var tw := create_tween()
	flash_overlay.color = Color(0.92, 0.96, 1.0, 0.0)
	tw.tween_property(flash_overlay, "color:a", 0.72, 0.14)
	tw.tween_property(flash_overlay, "color:a", 0.0, 0.24)


func _build_hp_pips() -> void:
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
	for i in range(_hp_pips.size()):
		_hp_pips[i].color = Color(0.92, 0.35, 0.26) if i < player.hp else Color(0.22, 0.25, 0.32, 0.7)
	energy_bar.max_value = maxf(1.0, player.max_normal_energy)
	energy_bar.value = player.normal_energy
	energy_label.text = "%d" % int(roundf(player.normal_energy))
	overcharge_text.text = "爆槽 %.1f / %d" % [player.overcharge_energy / 100.0, player.overcharge_max]
	state_label.text = "状态：" + player.get_state_label_text()


func _refresh_boss_hud() -> void:
	if boss == null:
		return
	boss_hp_bar.max_value = boss.max_hp
	boss_hp_bar.value = boss.hp
	boss_hp_text.text = "%d / %d" % [boss.hp, boss.max_hp]
	if boss.is_defeated:
		boss_phase_label.text = "✓ 准压! ^_^"
		boss_phase_label.add_theme_color_override("font_color", Color(0.56, 0.98, 0.74))
	elif boss.phase == 2:
		boss_phase_label.text = "P2 · 中井 4t+ 解锁"
		boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.22))
	else:
		boss_phase_label.text = "P1 · 剪切配重井"
		boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.34))


func _refresh_shaft_hud() -> void:
	if shaft_stat_label != null:
		shaft_stat_label.text = "配重 3×4t%s (14 梁)" % ("+" if well_unlocked[1] else "")
	if bolt_stat_label != null:
		if winch_reset_timer > 0.0:
			bolt_stat_label.text = "绞盘复位 %.1fs" % winch_reset_timer
		else:
			bolt_stat_label.text = "红栓 L%s R%s" % [("✓" if bolt_intact[0] else "✕"), ("✓" if bolt_intact[1] else "✕")]
	if switch_stat_label != null:
		if collapse_active and reroute_window_timer > 0.0:
			switch_stat_label.text = "改道窗 %.2fs → %s (Y)" % [reroute_window_timer, WELL_NAMES[active_well_idx]]
			switch_stat_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.24))
		else:
			switch_stat_label.text = "道岔 %s (Y)" % WELL_NAMES[active_well_idx]
			switch_stat_label.add_theme_color_override("font_color", Color(0.38, 0.96, 0.98))


func _on_boss_hp_changed(_hp: int, _max_hp: int, _phase: int) -> void:
	_refresh_boss_hud()


func _on_boss_phase_changed(new_phase: int) -> void:
	if new_phase >= 2:
		unlock_phase_2_center_well()
	_refresh_boss_hud()


func _on_boss_defeated() -> void:
	collapse_active = false
	winch_reset_timer = 0.0
	_refresh_boss_hud()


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
