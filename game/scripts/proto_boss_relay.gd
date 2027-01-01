extends Node3D

## C-02 / 12 · 跳电高塔 Boss「律钟继电塔」彩绘玻璃继电大厅总控
## 场地：34.0m × 18.0m，0.5g 增压（gravity_strength = 17.0, in_vacuum = false, SOLID(0)）
## 机关与核心循环：
## - 左/中/右 3 座高位蓝白断路支闸：同一时刻仅 1 座亮蓝，其余 2 座暗青铜灰；切闸立即跳闸断电并提前 1.0s 铜线跑灯预告切换至最远支闸！
## - 2 座中层炽橙电容炮桩 + 3 座右侧/地面翠青泄压小桩（均经铜母排直连中央高塔）
## - 5 枚高空黄铜 GrappleAnchor 拉环（RT）横贯 34m 大厅，配合 0.5g 丝滑荡跳！
## - 双向中立：Boss 贴地扫电弧（BossGroundWave, D-87 can_parry=false, 0.55s 地面预警轨）擦过橙/青桩 → 反向给 Boss 聚能加速！
## - 4 种反击：
##   1) X/J 砍塔脚 2 HP；Y 远敲蓝闸 (≤9.0m，真空须落地骨导) 5 HP 断招无串联窗无硬直
##   2) 单按 LB 吞过载电球（D-60/D-87）：时停期间冷却暗桩亮起青金虚线提示，喂进瞬间满充 100%（轰塔 4 HP）
##   3) B+LB 弹偏红激光白瓷摆锤球：9 HP（8–10 HP 适中）+ 金色弧线震亮近旁电桩
##   4) ★ 贴身 X/J 剪断亮蓝闸 (12 HP + 2.8s 串联窗) → 跑/荡/挥击串联橙青桩触发白炽母排连爆
##      (18–22 HP!) → Boss 绝不瘫倒，赠送 eevo 3.5s 满蓝 + 移速提升 + 冲刺半耗青辉超频窗！
## - B（黑铁球）：蹲压冷却暗桩可 2.5× 加速恢复；LT（1 格爆槽）：无视串联窗强连 ≥50% 电桩！
## - D-77 高位撤离阀：左上壁龛按住 B 泄压 0.6s（完全错开 RT 抓钩主操作）
## - 生态兼容（D-85 / exp-29）：预留 set_chamber_gravity(g_ratio) 与 set_vacuum_mode(vac)
## - 击败：温和日晷灯转翡翠绿 + 全厅永久通电区。

const HALL_MIN_X: float = -17.0
const HALL_MAX_X: float = 17.0
const BASE_FULL_GRAVITY: float = 34.0
const HALL_GRAVITY: float = 17.0 # 0.5g 增压
const DEFAULT_GRAVITY_RATIO: float = 0.5

const BREAKER_POSITIONS: Array[Vector3] = [
	Vector3(-11.5, 6.95, 0.0),
	Vector3(0.0, 12.15, 0.0),
	Vector3(11.5, 6.95, 0.0),
]
const BREAKER_PLATFORM_POSITIONS: Array[Vector3] = [
	Vector3(-11.5, 5.8, 0.0),
	Vector3(0.0, 11.0, 0.0),
	Vector3(11.5, 5.8, 0.0),
]
const BREAKER_PREVIEW_DURATION: float = 1.0
const BREAKER_CLOSE_RADIUS: float = 3.1
const BREAKER_REMOTE_RADIUS: float = 9.0 # 禁止站中场无脑摇铃，迫使跑动/拉环靠近该侧！
const BREAKER_CLOSE_DMG: int = 12
const BREAKER_REMOTE_DMG: int = 5
const CHAIN_WINDOW_DURATION: float = 2.8

const PYLON_SPECS: Array[Dictionary] = [
	{"kind": &"orange", "pos": Vector3(-6.2, 3.1, 0.0), "pedestal": true, "ped_y": 2.8, "label": "橙电容"},
	{"kind": &"orange", "pos": Vector3(6.2, 3.1, 0.0), "pedestal": true, "ped_y": 2.8, "label": "橙电容"},
	{"kind": &"cyan", "pos": Vector3(4.2, 0.0, 0.0), "pedestal": false, "ped_y": 0.0, "label": "青泄压"},
	{"kind": &"cyan", "pos": Vector3(8.6, 0.0, 0.0), "pedestal": false, "ped_y": 0.0, "label": "青泄压"},
	{"kind": &"cyan", "pos": Vector3(12.8, 0.0, 0.0), "pedestal": false, "ped_y": 0.0, "label": "青泄压"},
]
const GRAPPLE_POSITIONS: Array[Vector3] = [
	Vector3(-11.5, 10.4, 0.0),
	Vector3(-5.8, 9.6, 0.0),
	Vector3(0.0, 13.8, 0.0),
	Vector3(5.8, 9.6, 0.0),
	Vector3(11.5, 10.4, 0.0),
]

const PYLON_LINK_TOUCH_RADIUS: float = 2.35
const PYLON_LINK_SLASH_RADIUS: float = 3.15
const PYLON_COOLING_RECHARGE_PER_SEC: float = 11.2 # ~9s 自然满充；按 B 蹲桩 2.5× 加速；D-60 喂弹瞬满！
const PYLON_IRON_CHARGE_RADIUS: float = 2.25
const PYLON_IRON_CHARGE_MULT: float = 2.5
const CASCADE_STEP_INTERVAL: float = 0.12
const OVERCLOCK_DURATION: float = 3.5
const OVERCLOCK_SPEED_MULT: float = 1.32
const SWALLOW_PYLON_HIT_RADIUS: float = 1.85
const SWALLOW_TOWER_HIT_RADIUS: float = 2.35
const ARC_SPEED_P1: float = 10.5
const ARC_SPEED_P2: float = 12.6
const ARC_PYLON_TOUCH_RADIUS: float = 0.95
const ESCAPE_HOLD_DURATION: float = 0.60
const PLAYER_START_POS := Vector3(-8.5, 0.85, 0.0)
const SKY_BOLT_XS: Array[float] = [-14.0, -8.5, -3.5, 3.5, 8.5, 14.0]

@onready var camera: Camera3D = $Camera3D
@onready var hall_light: DirectionalLight3D = $DirectionalLight3D
@onready var audio_chime: AudioChime = $AudioChime
@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: BossRelay = $BossRelay
@onready var decor_root: Node3D = $HallDecor
@onready var parts_root: Node3D = $RelayParts
@onready var escape_zone: Area3D = $RelayParts/EscapeZone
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
@onready var relay_status_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/RelayStatusLabel
@onready var overclock_status_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/OverclockStatusLabel
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var retry_button: Button = $HUD/TopRight/RetryButton

# 公开核心状态（供冒烟测试与 HUD 直接校验）
var active_breaker_idx: int = 0
var preview_breaker_idx: int = -1
var breaker_preview_timer: float = 0.0
var breaker_preview_progress: float = 0.0

var chain_window_active: bool = false
var chain_window_timer: float = 0.0
var linked_pylon_indices: Array[int] = []
var cascade_active: bool = false
var last_cascade_damage: int = 0
var last_cascade_count: int = 0

var overclock_active: bool = false
var overclock_timer: float = 0.0
var permanent_power_zone_active: bool = false
var chamber_gravity_ratio: float = DEFAULT_GRAVITY_RATIO
var chamber_in_vacuum: bool = false

# 统计指标
var close_breaker_cuts: int = 0
var remote_breaker_cuts: int = 0
var cascade_count: int = 0
var lt_cascades_triggered: int = 0
var swallow_pylon_refills: int = 0
var boss_arc_pylon_hits: int = 0
var arm_deflect_pylon_lights: int = 0
var arc_telegraphs_shown: int = 0
var iron_charge_boost_ticks: int = 0

# 数据池
var breakers: Array[Dictionary] = []
var pylons: Array[Dictionary] = []
var grapple_rings: Array[GrappleAnchor] = []
var ground_arcs: Array[Dictionary] = []
var _drop_bar_mats: Dictionary = {} # pylon_idx -> StandardMaterial3D
var _bolt_beams: Array[Dictionary] = []
var _arc_warn_left: MeshInstance3D
var _arc_warn_right: MeshInstance3D
var _arc_warn_mat: StandardMaterial3D
var _arc_warn_left_timer: float = 0.0
var _arc_warn_right_timer: float = 0.0
var _sky_bolts: Array[MeshInstance3D] = []
var _sky_bolt_mat: StandardMaterial3D
var _sky_warning_active: bool = false
var _sky_strike_flash_timer: float = 0.0
var _first_wave_hint_shown: bool = false
var _visit_mid_next: bool = true

var _cascade_queue: Array[Dictionary] = []
var _cascade_step_timer: float = 0.0
var _pending_restore_oc: float = -1.0
var _prev_attack_down: bool = false
var _prev_ultimate_down: bool = false
var _prev_retry_down: bool = false
var _player_in_escape_zone: bool = false
var _escape_hold_timer: float = 0.0
var _toast_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_duration: float = 0.0
var _shake_strength: float = 0.0
var _hitstop_active: bool = false
var _anim_time: float = 0.0
var _base_light_energy: float = 1.18

# 玩家基线属性备份（超频结束与重打时严密还原）
var _base_run_speed: float = 9.4
var _base_dash_cost: float = 38.0
var _base_jet_cost: float = 50.0
var _base_jet_drain: float = 210.0
var _base_iron_jet_drain: float = 250.0

var _hp_pips: Array[ColorRect] = []
var _sys_font: SystemFont
var _preview_bead: MeshInstance3D
var _preview_bead_mat: StandardMaterial3D
var _overclock_aura: MeshInstance3D
var _overclock_aura_mat: StandardMaterial3D
var _overclock_light: OmniLight3D
var _sundial_floor_glow: MeshInstance3D
var _sundial_floor_mat: StandardMaterial3D
var _lightning_flash_rect_timer: float = 0.0


func _ready() -> void:
	_sys_font = _create_cjk_system_font()
	_base_light_energy = hall_light.light_energy if hall_light != null else 1.18

	_build_stained_glass_hall()
	_build_platforms_and_grapple_rings()
	_build_blue_breakers()
	_build_pylons_and_busbars()
	_build_telegraph_and_lightning_fx()
	_build_overclock_aura_and_sundial()
	_build_hp_pips()
	_apply_cjk_system_font()

	if player != null:
		player.collision_mask = 1
		player.gravity_strength = BASE_FULL_GRAVITY * chamber_gravity_ratio
		player.set_in_vacuum(chamber_in_vacuum)
		player.audio_chime = audio_chime
		_base_run_speed = player.run_speed
		_base_dash_cost = player.dash_cost
		_base_jet_cost = player.jet_cost
		_base_jet_drain = player.jet_continuous_drain
		_base_iron_jet_drain = player.iron_jet_continuous_drain
		player.stats_changed.connect(_refresh_player_hud)
		player.state_feedback.connect(_show_toast)
		player.chime_started.connect(_on_player_chime_started)
		player.camera_shake_requested.connect(_on_camera_shake)
		player.hitstop_requested.connect(_on_hitstop)
		player.respawn_flash_requested.connect(_on_respawn_flash)

	if boss != null:
		boss.audio_chime = audio_chime
		boss.set_player_ref(player)
		boss.set_vacuum_mode(chamber_in_vacuum)
		boss.hp_changed.connect(_on_boss_hp_changed)
		boss.phase_changed.connect(_on_boss_phase_changed)
		boss.opening_demo_started.connect(_on_opening_demo_started)
		boss.cast_started.connect(_on_boss_cast_started)
		boss.sky_warning_changed.connect(_on_sky_warning_changed)
		boss.room_lightning_fired.connect(_on_boss_room_lightning)
		boss.ball_deflected.connect(_on_boss_ball_deflected)
		boss.ground_arc_telegraph_requested.connect(_on_ground_arc_telegraph)
		boss.ground_arc_telegraph_cancelled.connect(_on_ground_arc_telegraph_cancelled)
		boss.ground_arc_spawned.connect(_spawn_ground_arc)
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

	if camera != null:
		camera.position = Vector3(0.0, 9.0, 29.0)
		camera.rotation = Vector3.ZERO
		camera.fov = 42.0

	_apply_active_breaker_visuals()
	_refresh_pylon_visuals()
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("0.5g 彩绘继电大厅：贴身 X/J 剪亮蓝闸 (12) → 串联橙青桩爆 18–22 HP + 3.5s 超频！", Color(0.46, 0.96, 1.0))


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	_restore_player_baseline_stats()


func _process(_delta: float) -> void:
	# D-60 真时停 (Engine.time_scale == 0.0) 时依然实时刷新虚线提示与青辉光环！
	_update_swallow_target_lines()
	_update_overclock_aura_visual()


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_toast_timer = maxf(0.0, _toast_timer - delta)
	_lightning_flash_rect_timer = maxf(0.0, _lightning_flash_rect_timer - delta)
	if _toast_timer <= 0.0 and toast_label != null and toast_label.text != "":
		toast_label.text = ""

	# R 秒重打边沿检测
	var r_down: bool = Input.is_physical_key_pressed(KEY_R)
	if r_down and not _prev_retry_down:
		reset_fight()
		_prev_retry_down = r_down
		return
	_prev_retry_down = r_down

	# D-77 高位撤离泄压阀：按住 B（黑铁球）0.6s 退出，彻底错开 RT 拉环与 X/J 剪闸！
	if _player_in_escape_zone and Input.is_action_pressed(&"iron_ball"):
		_escape_hold_timer += delta
		if _escape_hold_timer >= ESCAPE_HOLD_DURATION:
			_escape_to_hub()
			return
	else:
		_escape_hold_timer = 0.0

	# 拦截 LT（1 格爆槽）：强行接入全部 ≥50% 电桩立即爆发白炽母排连爆！
	var holding_ult: bool = Input.is_action_pressed(&"ultimate")
	var just_ult: bool = (not _prev_ultimate_down) and (holding_ult or Input.is_action_just_pressed(&"ultimate"))
	_prev_ultimate_down = holding_ult
	if just_ult and player != null and player.overcharge_energy >= 100.0 - 0.001 and not player.has_swallowed_projectile and player.current_state != EevoPlayer.MoveState.RESPAWN:
		if trigger_lt_force_cascade():
			_pending_restore_oc = maxf(0.0, player.overcharge_energy - 100.0)
			player.overcharge_energy = 0.0
			call_deferred("_restore_player_overcharge")

	# D-60 真时停时冻结舞台逻辑（虚线提示由 _process 持续绘制）
	if player != null and player.has_swallowed_projectile:
		_update_camera_shake(delta)
		return

	# X/J 近战边沿检测：贴身剪亮蓝闸 / 挥击链接橙青电桩
	var holding_atk: bool = Input.is_action_pressed(&"attack")
	var just_atk: bool = (not _prev_attack_down) and (holding_atk or Input.is_action_just_pressed(&"attack"))
	_prev_attack_down = holding_atk
	if just_atk and player != null and player.current_state != EevoPlayer.MoveState.RESPAWN:
		_check_player_attack_interactions()

	_tick_breaker_preview(delta)
	_tick_chain_window(delta)
	_tick_pylons(delta)
	_tick_cascade(delta)
	_tick_overclock(delta)
	_tick_ground_arcs(delta)
	_tick_telegraph_and_bolts(delta)
	_check_swallow_orb_hits()
	_refresh_pylon_visuals()
	_update_hall_lighting(delta)
	_update_camera_shake(delta)
	_refresh_boss_hud()


func _restore_player_overcharge() -> void:
	if _pending_restore_oc >= 0.0 and player != null:
		player.overcharge_energy = minf(float(player.overcharge_max) * 100.0, player.overcharge_energy + _pending_restore_oc)
		_pending_restore_oc = -1.0
		player.stats_changed.emit()
		_refresh_player_hud()


## 对外生态接口（D-85 / exp-29）：调节舱室重力比例（0.5 = 0.5g，0.0 = 0.0g，1.0 = 1.0g）
func set_chamber_gravity(g_ratio: float) -> void:
	chamber_gravity_ratio = clampf(g_ratio, 0.0, 2.5)
	if player != null:
		player.gravity_strength = BASE_FULL_GRAVITY * chamber_gravity_ratio
	_refresh_boss_hud()


## 对外生态接口（D-85 / exp-29）：切换真空态（真空半空 Y 远敲失效，须落地骨导或贴身 X/J 剪断）
func set_vacuum_mode(vac: bool) -> void:
	chamber_in_vacuum = vac
	if player != null:
		player.set_in_vacuum(vac)
	if boss != null:
		boss.set_vacuum_mode(vac)
	_refresh_boss_hud()


## ── 1. 构建 34×18m 彩绘玻璃继电大厅背景与铜构拱廊 ──
func _build_stained_glass_hall() -> void:
	if decor_root == null:
		return
	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color(0.18, 0.22, 0.24)
	pillar_mat.metallic = 0.58
	pillar_mat.roughness = 0.42

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.76, 0.56, 0.22)
	brass_mat.metallic = 0.78
	brass_mat.roughness = 0.34

	# 高挑彩绘玻璃拱窗（青釉 / 暖琥珀 / 苍蓝 / 淡朱砂交错透光）
	var glass_colors: Array[Color] = [
		Color(0.16, 0.68, 0.72, 0.30),
		Color(0.92, 0.62, 0.24, 0.26),
		Color(0.24, 0.54, 0.84, 0.30),
		Color(0.84, 0.40, 0.32, 0.24),
		Color(0.20, 0.72, 0.64, 0.30),
	]
	var pane_mesh := BoxMesh.new()
	pane_mesh.size = Vector3(3.6, 11.8, 0.12)
	var xs: Array[float] = [-12.0, -6.0, 0.0, 6.0, 12.0]
	for i in range(xs.size()):
		var gmat := StandardMaterial3D.new()
		gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gmat.albedo_color = glass_colors[i]

		var pane := MeshInstance3D.new()
		pane.mesh = pane_mesh
		pane.position = Vector3(xs[i], 8.8, -4.6)
		pane.set_surface_override_material(0, gmat)
		decor_root.add_child(pane)

		# 窗格黄铜竖棂
		var mull := MeshInstance3D.new()
		var mm := BoxMesh.new()
		mm.size = Vector3(0.14, 12.2, 0.22)
		mull.mesh = mm
		mull.position = Vector3(xs[i], 8.8, -4.45)
		mull.set_surface_override_material(0, brass_mat)
		decor_root.add_child(mull)

		# 拱窗横框
		for hy in [5.5, 9.2, 13.0]:
			var bar := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(3.8, 0.14, 0.22)
			bar.mesh = bm
			bar.position = Vector3(xs[i], hy, -4.45)
			bar.set_surface_override_material(0, brass_mat)
			decor_root.add_child(bar)

	# 拱廊承重铁柱
	var pmesh := BoxMesh.new()
	pmesh.size = Vector3(0.76, 18.0, 0.80)
	for px in [-15.2, -9.0, -3.0, 3.0, 9.0, 15.2]:
		var p := MeshInstance3D.new()
		p.mesh = pmesh
		p.position = Vector3(px, 9.0, -4.0)
		p.set_surface_override_material(0, pillar_mat)
		decor_root.add_child(p)


## ── 2. 构建蓝闸高位平台（SOLID(0)）+ 5 枚高空黄铜 RT 抓钩环 ──
func _build_platforms_and_grapple_rings() -> void:
	var plat_mat := StandardMaterial3D.new()
	plat_mat.albedo_color = Color(0.20, 0.25, 0.28)
	plat_mat.metallic = 0.56
	plat_mat.roughness = 0.44

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.84, 0.64, 0.24)
	trim_mat.metallic = 0.78
	trim_mat.roughness = 0.28

	for i in range(BREAKER_PLATFORM_POSITIONS.size()):
		var pos: Vector3 = BREAKER_PLATFORM_POSITIONS[i]
		var w: float = 5.4 if i == 1 else 5.0
		var plat := WallSurface.new()
		plat.name = "BreakerPlatform_%d" % i
		plat.surface_kind = WallSurface.SurfaceKind.SOLID
		plat.position = pos
		parts_root.add_child(plat)

		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(w, 0.52, 2.8)
		col.shape = box
		plat.add_child(col)

		var mesh := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(w, 0.52, 2.8)
		mesh.mesh = bm
		mesh.set_surface_override_material(0, plat_mat)
		plat.add_child(mesh)

		var lip := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(w + 0.14, 0.12, 2.92)
		lip.mesh = lm
		lip.position = Vector3(0.0, 0.24, 0.0)
		lip.set_surface_override_material(0, trim_mat)
		plat.add_child(lip)

	# 2 座中层炽橙电容桩底座平台（y = 2.8）
	for i in range(PYLON_SPECS.size()):
		var sp: Dictionary = PYLON_SPECS[i]
		if not bool(sp["pedestal"]):
			continue
		var ppos: Vector3 = sp["pos"]
		var plat := WallSurface.new()
		plat.name = "OrangePedestal_%d" % i
		plat.surface_kind = WallSurface.SurfaceKind.SOLID
		plat.position = Vector3(ppos.x, float(sp["ped_y"]), 0.0)
		parts_root.add_child(plat)

		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.8, 0.48, 2.4)
		col.shape = box
		plat.add_child(col)

		var mesh := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.8, 0.48, 2.4)
		mesh.mesh = bm
		mesh.set_surface_override_material(0, plat_mat)
		plat.add_child(mesh)

		# 垂直铜收集立柱直通地面：使扫地电弧擦过底部时物理诚实地充入该中层电容桩，并同步爆红提示！
		var drop_mat := trim_mat.duplicate() as StandardMaterial3D
		drop_mat.emission_enabled = true
		drop_mat.emission = Color(1.0, 0.34, 0.14)
		drop_mat.emission_energy_multiplier = 0.0
		_drop_bar_mats[i] = drop_mat
		var drop_bar := MeshInstance3D.new()
		var dbm := BoxMesh.new()
		dbm.size = Vector3(0.28, float(sp["ped_y"]), 0.28)
		drop_bar.mesh = dbm
		drop_bar.position = Vector3(0.0, -float(sp["ped_y"]) * 0.5, -0.35)
		drop_bar.set_surface_override_material(0, drop_mat)
		plat.add_child(drop_bar)

	# 5 枚高空黄铜 RT 抓钩拉环（横跨 34m 大厅，配合 0.5g 荡跳！）
	grapple_rings.clear()
	for i in range(GRAPPLE_POSITIONS.size()):
		var ring := GrappleAnchor.new()
		ring.name = "GrappleAnchor_%d" % i
		ring.position = GRAPPLE_POSITIONS[i]
		parts_root.add_child(ring)
		grapple_rings.append(ring)


## ── 3. 构建左/中/右 3 座高位蓝白断路支闸 + 1.0s 铜线跑灯预告光珠 ──
func _build_blue_breakers() -> void:
	breakers.clear()
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.22, 0.20, 0.16)
	frame_mat.metallic = 0.72
	frame_mat.roughness = 0.36

	var wire_base_mat := StandardMaterial3D.new()
	wire_base_mat.albedo_color = Color(0.68, 0.42, 0.18)
	wire_base_mat.metallic = 0.80
	wire_base_mat.roughness = 0.32

	var names: Array[String] = ["左蓝闸", "中蓝闸", "右蓝闸"]
	for i in range(BREAKER_POSITIONS.size()):
		var pos: Vector3 = BREAKER_POSITIONS[i]
		var holder := Node3D.new()
		holder.name = "BlueBreaker_%d" % i
		holder.add_to_group(&"blue_breakers")
		holder.position = pos
		parts_root.add_child(holder)

		var housing := MeshInstance3D.new()
		var hm := BoxMesh.new()
		hm.size = Vector3(1.15, 1.75, 0.65)
		housing.mesh = hm
		housing.set_surface_override_material(0, frame_mat)
		holder.add_child(housing)

		var core_mat := StandardMaterial3D.new()
		core_mat.albedo_color = Color(0.28, 0.26, 0.22)
		core_mat.emission_enabled = true
		core_mat.emission = Color(0.18, 0.56, 0.92)
		core_mat.emission_energy_multiplier = 0.1

		var core := MeshInstance3D.new()
		core.name = "BreakerCore"
		var cm := BoxMesh.new()
		cm.size = Vector3(0.76, 1.30, 0.74)
		core.mesh = cm
		core.set_surface_override_material(0, core_mat)
		holder.add_child(core)

		# 实体铜闸刀拨杆（亮蓝合闸向上，剪断跳闸瞬甩向下！）
		var lever_pivot := Node3D.new()
		lever_pivot.name = "BladeLever"
		lever_pivot.position = Vector3(0.0, 0.0, 0.44)
		holder.add_child(lever_pivot)
		var lever_arm := MeshInstance3D.new()
		var lvm := BoxMesh.new()
		lvm.size = Vector3(0.20, 0.95, 0.16)
		lever_arm.mesh = lvm
		lever_arm.position = Vector3(0.0, 0.42, 0.0)
		lever_arm.set_surface_override_material(0, wire_base_mat)
		lever_pivot.add_child(lever_arm)
		var lever_grip := MeshInstance3D.new()
		var lgm := BoxMesh.new()
		lgm.size = Vector3(0.68, 0.20, 0.24)
		lever_grip.mesh = lgm
		lever_grip.position = Vector3(0.0, 0.88, 0.06)
		lever_grip.set_surface_override_material(0, core_mat)
		lever_pivot.add_child(lever_grip)

		var halo_mat := StandardMaterial3D.new()
		halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		halo_mat.albedo_color = Color(0.32, 0.86, 1.0, 0.78)
		var halo := MeshInstance3D.new()
		var rtm := TorusMesh.new()
		rtm.inner_radius = 1.05
		rtm.outer_radius = 1.22
		rtm.rings = 32
		rtm.ring_segments = 10
		halo.mesh = rtm
		halo.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		halo.set_surface_override_material(0, halo_mat)
		halo.visible = false
		holder.add_child(halo)

		var lbl := Label3D.new()
		lbl.text = names[i]
		lbl.position = Vector3(0.0, 1.52, 0.48)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.font_size = 24
		lbl.pixel_size = 0.01
		lbl.outline_size = 6
		lbl.outline_modulate = Color(0.04, 0.06, 0.10, 0.95)
		lbl.add_to_group(&"cjk_label3d")
		holder.add_child(lbl)

		# 铜导线回连中央高塔
		_add_copper_segment(pos + Vector3(0.0, -0.4, -0.42), Vector3(0.0, 5.9, -0.42), 0.11, wire_base_mat)

		breakers.append({
			"idx": i,
			"name": names[i],
			"pos": pos,
			"active": (i == 0),
			"node": holder,
			"core_mat": core_mat,
			"lever_pivot": lever_pivot,
			"halo": halo,
			"label": lbl,
		})

	# 1.0s 铜线跑灯预告光珠（切换前沿铜线亮蓝金奔向下一座蓝闸！）
	_preview_bead_mat = StandardMaterial3D.new()
	_preview_bead_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_preview_bead_mat.albedo_color = Color(0.62, 0.98, 1.0)
	_preview_bead = MeshInstance3D.new()
	_preview_bead.name = "BreakerPreviewBead"
	var pbm := SphereMesh.new()
	pbm.radius = 0.34
	pbm.height = 0.68
	_preview_bead.mesh = pbm
	_preview_bead.set_surface_override_material(0, _preview_bead_mat)
	_preview_bead.visible = false
	parts_root.add_child(_preview_bead)


## ── 4. 构建 2 座炽橙电容炮桩 + 3 座翠青泄压小桩 + 可见铜母排 + D-60 虚线引导 ──
func _build_pylons_and_busbars() -> void:
	pylons.clear()
	for i in range(PYLON_SPECS.size()):
		var sp: Dictionary = PYLON_SPECS[i]
		var kind: StringName = sp["kind"]
		var base_pos: Vector3 = sp["pos"]
		var is_orange: bool = (kind == &"orange")
		var pylon_h: float = 2.05 if is_orange else 1.65
		var hit_c := Vector3(base_pos.x, base_pos.y + pylon_h * 0.55, 0.0)

		var holder := Node3D.new()
		holder.name = "RelayPylon_%s_%d" % [String(kind), i]
		holder.add_to_group(&"relay_pylons")
		holder.add_to_group(&"orange_pylons" if is_orange else &"cyan_pylons")
		holder.position = base_pos
		parts_root.add_child(holder)

		var stand_mat := StandardMaterial3D.new()
		stand_mat.albedo_color = Color(0.32, 0.25, 0.16)
		stand_mat.metallic = 0.72
		stand_mat.roughness = 0.34
		var stand := MeshInstance3D.new()
		var stm := CylinderMesh.new()
		stm.top_radius = 0.34 if is_orange else 0.26
		stm.bottom_radius = 0.48 if is_orange else 0.38
		stm.height = pylon_h * 0.52
		stm.radial_segments = 8
		stand.mesh = stm
		stand.position = Vector3(0.0, pylon_h * 0.26, 0.0)
		stand.set_surface_override_material(0, stand_mat)
		holder.add_child(stand)

		var bulb_color: Color = Color(1.0, 0.54, 0.12) if is_orange else Color(0.18, 0.94, 0.80)
		var bulb_mat := StandardMaterial3D.new()
		bulb_mat.albedo_color = bulb_color
		bulb_mat.emission_enabled = true
		bulb_mat.emission = bulb_color
		bulb_mat.emission_energy_multiplier = 2.4

		var bulb := MeshInstance3D.new()
		bulb.name = "PylonBulb"
		var b_mesh: Mesh
		if is_orange:
			var sm := CylinderMesh.new()
			sm.top_radius = 0.38
			sm.bottom_radius = 0.42
			sm.height = 0.92
			sm.radial_segments = 12
			b_mesh = sm
		else:
			var sph := SphereMesh.new()
			sph.radius = 0.38
			sph.height = 0.76
			b_mesh = sph
		bulb.mesh = b_mesh
		bulb.position = Vector3(0.0, pylon_h * 0.78, 0.0)
		bulb.set_surface_override_material(0, bulb_mat)
		holder.add_child(bulb)

		# 充能比例细条
		var bar_mat := StandardMaterial3D.new()
		bar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bar_mat.albedo_color = bulb_color
		var charge_bar := MeshInstance3D.new()
		var cbm := BoxMesh.new()
		cbm.size = Vector3(0.95, 0.12, 0.10)
		charge_bar.mesh = cbm
		charge_bar.position = Vector3(0.0, pylon_h + 0.34, 0.35)
		charge_bar.set_surface_override_material(0, bar_mat)
		holder.add_child(charge_bar)

		var state_lbl := Label3D.new()
		state_lbl.position = Vector3(0.0, pylon_h + 0.72, 0.45)
		state_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		state_lbl.no_depth_test = true
		state_lbl.font_size = 22
		state_lbl.pixel_size = 0.01
		state_lbl.outline_size = 6
		state_lbl.outline_modulate = Color(0.04, 0.06, 0.10, 0.95)
		state_lbl.visible = false
		state_lbl.add_to_group(&"cjk_label3d")
		holder.add_child(state_lbl)

		# 可见铜母排直连中央高塔底部（连爆时依次炽白闪亮！）
		var bus_mat := StandardMaterial3D.new()
		bus_mat.albedo_color = Color(0.76, 0.46, 0.18)
		bus_mat.metallic = 0.80
		bus_mat.roughness = 0.30
		bus_mat.emission_enabled = true
		bus_mat.emission = Color(0.76, 0.46, 0.18)
		bus_mat.emission_energy_multiplier = 0.12
		var bus_segs: Array[MeshInstance3D] = []
		var elbow := Vector3(base_pos.x, 0.30, -0.36)
		if base_pos.y > 0.2:
			bus_segs.append(_add_copper_segment(base_pos + Vector3(0.0, 0.4, -0.36), elbow, 0.16, bus_mat))
		bus_segs.append(_add_copper_segment(elbow, Vector3(0.0, 0.55, -0.36), 0.18, bus_mat))

		# D-60 吞弹时停虚线引导容器（仅冷却暗桩显示！）
		var dash_root := Node3D.new()
		dash_root.name = "SwallowDashGuide_%d" % i
		dash_root.visible = false
		parts_root.add_child(dash_root)
		var dash_mat := StandardMaterial3D.new()
		dash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dash_mat.albedo_color = Color(0.46, 0.98, 1.0, 0.94)
		var dash_segs: Array[MeshInstance3D] = []
		var d_mesh := BoxMesh.new()
		d_mesh.size = Vector3(0.48, 0.11, 0.08)
		for _d in range(9):
			var seg := MeshInstance3D.new()
			seg.mesh = d_mesh
			seg.set_surface_override_material(0, dash_mat)
			dash_root.add_child(seg)
			dash_segs.append(seg)

		# 供 eevo_player.gd D-60 软瞄准识别的代理节点（仅冷却中才加入 swallow_targets！）
		var proxy := Node3D.new()
		proxy.name = "SwallowProxy_%d" % i
		proxy.position = hit_c
		parts_root.add_child(proxy)

		pylons.append({
			"idx": i,
			"kind": kind,
			"label": String(sp["label"]),
			"pos": base_pos,
			"hit_center": hit_c,
			"charge": 100.0,
			"cooling": false,
			"linked": false,
			"boss_boost_flash": 0.0,
			"busbar_flash": 0.0,
			"node": holder,
			"bulb_mat": bulb_mat,
			"bar_mesh": charge_bar,
			"bar_mat": bar_mat,
			"state_lbl": state_lbl,
			"iron_boost_active": false,
			"bus_mat": bus_mat,
			"bus_segs": bus_segs,
			"base_color": bulb_color,
			"dash_root": dash_root,
			"dash_segs": dash_segs,
			"dash_mat": dash_mat,
			"proxy": proxy,
		})


func _add_copper_segment(a: Vector3, b: Vector3, thickness: float, mat: StandardMaterial3D) -> MeshInstance3D:
	var seg := MeshInstance3D.new()
	var diff: Vector3 = b - a
	var length: float = maxf(0.15, diff.length())
	var bm := BoxMesh.new()
	bm.size = Vector3(length, thickness, thickness)
	seg.mesh = bm
	seg.position = (a + b) * 0.5
	seg.rotation = Vector3(0.0, 0.0, atan2(diff.y, diff.x))
	seg.set_surface_override_material(0, mat)
	parts_root.add_child(seg)
	return seg


## ── 4b. 构建地面预警轨、高空落雷柱与电弧光束特效 ──
func _build_telegraph_and_lightning_fx() -> void:
	_arc_warn_mat = StandardMaterial3D.new()
	_arc_warn_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_arc_warn_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_arc_warn_mat.albedo_color = Color(1.0, 0.62, 0.16, 0.72)
	var warn_mesh := BoxMesh.new()
	warn_mesh.size = Vector3(14.8, 0.16, 0.55)
	_arc_warn_left = MeshInstance3D.new()
	_arc_warn_left.mesh = warn_mesh
	_arc_warn_left.position = Vector3(-8.8, 0.12, 0.25)
	_arc_warn_left.set_surface_override_material(0, _arc_warn_mat)
	_arc_warn_left.visible = false
	parts_root.add_child(_arc_warn_left)

	_arc_warn_right = MeshInstance3D.new()
	_arc_warn_right.mesh = warn_mesh
	_arc_warn_right.position = Vector3(8.8, 0.12, 0.25)
	_arc_warn_right.set_surface_override_material(0, _arc_warn_mat)
	_arc_warn_right.visible = false
	parts_root.add_child(_arc_warn_right)

	_sky_bolt_mat = StandardMaterial3D.new()
	_sky_bolt_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sky_bolt_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sky_bolt_mat.albedo_color = Color(0.75, 0.94, 1.0, 0.28)
	_sky_bolts.clear()
	var bolt_mesh := BoxMesh.new()
	bolt_mesh.size = Vector3(0.45, 18.0, 0.30)
	for bx in SKY_BOLT_XS:
		var bolt := MeshInstance3D.new()
		bolt.mesh = bolt_mesh
		bolt.position = Vector3(bx, 9.0, -0.35)
		bolt.set_surface_override_material(0, _sky_bolt_mat)
		bolt.visible = false
		parts_root.add_child(bolt)
		_sky_bolts.append(bolt)


func _spawn_bolt_beam(from_pos: Vector3, to_pos: Vector3, color: Color, thickness: float, duration: float) -> void:
	var beam := MeshInstance3D.new()
	var diff: Vector3 = to_pos - from_pos
	var length: float = maxf(0.2, diff.length())
	var bm := BoxMesh.new()
	bm.size = Vector3(length, thickness, thickness)
	beam.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.r, color.g, color.b, 0.95)
	beam.set_surface_override_material(0, mat)
	beam.position = (from_pos + to_pos) * 0.5 + Vector3(0.0, 0.0, 0.55)
	beam.rotation = Vector3(0.0, 0.0, atan2(diff.y, diff.x))
	parts_root.add_child(beam)
	_bolt_beams.append({"node": beam, "mat": mat, "timer": duration, "dur": duration})


func _tick_telegraph_and_bolts(delta: float) -> void:
	_arc_warn_left_timer = maxf(0.0, _arc_warn_left_timer - delta)
	_arc_warn_right_timer = maxf(0.0, _arc_warn_right_timer - delta)
	if _arc_warn_left != null:
		_arc_warn_left.visible = _arc_warn_left_timer > 0.0
	if _arc_warn_right != null:
		_arc_warn_right.visible = _arc_warn_right_timer > 0.0
	if _arc_warn_mat != null and (_arc_warn_left_timer > 0.0 or _arc_warn_right_timer > 0.0):
		_arc_warn_mat.albedo_color.a = 0.42 + 0.48 * absf(sin(_anim_time * 28.0))

	_sky_strike_flash_timer = maxf(0.0, _sky_strike_flash_timer - delta)
	var show_sky: bool = _sky_warning_active or _sky_strike_flash_timer > 0.0
	for i in range(_sky_bolts.size()):
		var bolt := _sky_bolts[i]
		bolt.visible = show_sky
		if _sky_strike_flash_timer > 0.0:
			bolt.scale = Vector3(2.8, 1.0, 1.2)
		elif _sky_warning_active:
			bolt.scale = Vector3(0.55 + 0.35 * absf(sin(_anim_time * 24.0 + float(i))), 1.0, 1.0)
	if _sky_bolt_mat != null:
		if _sky_strike_flash_timer > 0.0:
			_sky_bolt_mat.albedo_color = Color(1.0, 0.98, 0.90, clampf(_sky_strike_flash_timer * 3.5, 0.0, 0.95))
		elif _sky_warning_active:
			_sky_bolt_mat.albedo_color = Color(1.0, 0.62, 0.24, 0.22 + 0.26 * absf(sin(_anim_time * 22.0)))

	var keep_bolts: Array[Dictionary] = []
	for item in _bolt_beams:
		var t: float = float(item["timer"]) - delta
		var node := item["node"] as MeshInstance3D
		if t <= 0.0:
			if node != null:
				node.queue_free()
		else:
			item["timer"] = t
			var frac: float = t / maxf(0.01, float(item["dur"]))
			(item["mat"] as StandardMaterial3D).albedo_color.a = frac
			if node != null:
				node.scale.y = maxf(0.25, frac)
			keep_bolts.append(item)
	_bolt_beams = keep_bolts


## ── 5. 超频青辉光环与击败后永久通电日晷地面光带 ──
func _build_overclock_aura_and_sundial() -> void:
	_overclock_aura_mat = StandardMaterial3D.new()
	_overclock_aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_overclock_aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_overclock_aura_mat.albedo_color = Color(0.28, 0.98, 1.0, 0.85)
	_overclock_aura = MeshInstance3D.new()
	_overclock_aura.name = "OverclockCyanAura"
	var am := TorusMesh.new()
	am.inner_radius = 0.72
	am.outer_radius = 0.92
	am.rings = 32
	am.ring_segments = 10
	_overclock_aura.mesh = am
	_overclock_aura.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	_overclock_aura.set_surface_override_material(0, _overclock_aura_mat)
	_overclock_aura.visible = false
	parts_root.add_child(_overclock_aura)

	_overclock_light = OmniLight3D.new()
	_overclock_light.light_color = Color(0.32, 0.98, 1.0)
	_overclock_light.light_energy = 2.4
	_overclock_light.omni_range = 8.5
	_overclock_light.visible = false
	parts_root.add_child(_overclock_light)

	_sundial_floor_mat = StandardMaterial3D.new()
	_sundial_floor_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sundial_floor_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sundial_floor_mat.albedo_color = Color(0.30, 0.96, 0.72, 0.24)
	_sundial_floor_glow = MeshInstance3D.new()
	var sgm := BoxMesh.new()
	sgm.size = Vector3(33.5, 0.08, 3.2)
	_sundial_floor_glow.mesh = sgm
	_sundial_floor_glow.position = Vector3(0.0, 0.05, 0.0)
	_sundial_floor_glow.set_surface_override_material(0, _sundial_floor_mat)
	_sundial_floor_glow.visible = false
	parts_root.add_child(_sundial_floor_glow)


## ── 6. 蓝闸轮换（智能挑较远支闸 + 1.0s 铜线跑灯预告）与切断反击 ──
func queue_next_breaker_rotation(target_idx: int = -1, trip_current: bool = false) -> void:
	var next_i: int = target_idx
	if next_i < 0 or next_i >= breakers.size() or next_i == active_breaker_idx:
		# exp-26 R2：翼位交替跳转「顶梁中蓝闸(1)」与「最远翼位」，中闸跳最远翼位——确保 3 座高台都被充分利用！
		if active_breaker_idx != 1 and _visit_mid_next:
			next_i = 1
			_visit_mid_next = false
		else:
			if active_breaker_idx != 1:
				_visit_mid_next = true
			var best_dist: float = -1.0
			var fallback_i: int = (active_breaker_idx + 1) % breakers.size()
			for i in range(breakers.size()):
				if i == active_breaker_idx or (active_breaker_idx != 1 and i == 1):
					continue
				if player != null:
					var bp: Vector3 = breakers[i]["pos"]
					var d: float = absf(bp.x - player.global_position.x)
					if d > best_dist:
						best_dist = d
						next_i = i
				else:
					next_i = fallback_i
					break
			if next_i < 0 or next_i == active_breaker_idx:
				next_i = fallback_i
	if trip_current and active_breaker_idx >= 0 and active_breaker_idx < breakers.size():
		breakers[active_breaker_idx]["active"] = false
		_apply_active_breaker_visuals()
	preview_breaker_idx = next_i
	breaker_preview_timer = BREAKER_PREVIEW_DURATION
	breaker_preview_progress = 0.0
	if next_i >= 0 and next_i < breakers.size():
		var dest_lbl := breakers[next_i]["label"] as Label3D
		if dest_lbl != null:
			dest_lbl.text = "→ 跳电!"
			dest_lbl.modulate = Color(0.68, 0.98, 1.0)


func _tick_breaker_preview(delta: float) -> void:
	if preview_breaker_idx < 0:
		if _preview_bead != null:
			_preview_bead.visible = false
		return
	breaker_preview_timer = maxf(0.0, breaker_preview_timer - delta)
	breaker_preview_progress = 1.0 - (breaker_preview_timer / BREAKER_PREVIEW_DURATION)
	if _preview_bead != null:
		var from_p: Vector3 = (breakers[active_breaker_idx]["pos"] as Vector3) + Vector3(0.0, -0.3, 0.45)
		var to_p: Vector3 = (breakers[preview_breaker_idx]["pos"] as Vector3) + Vector3(0.0, -0.3, 0.45)
		var mid := Vector3((from_p.x + to_p.x) * 0.5, 5.9, 0.45)
		var t: float = breaker_preview_progress
		var pos: Vector3 = from_p.lerp(mid, t * 2.0) if t < 0.5 else mid.lerp(to_p, (t - 0.5) * 2.0)
		_preview_bead.position = pos
		_preview_bead.visible = true

	if breaker_preview_timer <= 0.0:
		active_breaker_idx = preview_breaker_idx
		preview_breaker_idx = -1
		breaker_preview_progress = 0.0
		if _preview_bead != null:
			_preview_bead.visible = false
		_apply_active_breaker_visuals(true)


func _apply_active_breaker_visuals(force_slot_active: bool = false) -> void:
	var boss_dead: bool = (boss != null and boss.is_defeated)
	for i in range(breakers.size()):
		var b: Dictionary = breakers[i]
		var is_act: bool = (not boss_dead) and (i == active_breaker_idx) and (force_slot_active or bool(b["active"]))
		b["active"] = is_act
		var cmat := b["core_mat"] as StandardMaterial3D
		var lever := b.get("lever_pivot") as Node3D
		var halo := b["halo"] as MeshInstance3D
		var lbl := b["label"] as Label3D
		if is_act:
			cmat.albedo_color = Color(0.28, 0.88, 1.0)
			cmat.emission = Color(0.24, 0.86, 1.0)
			cmat.emission_energy_multiplier = 3.2
			if lever != null:
				lever.rotation.x = 0.25 # 合闸昂起
			halo.visible = true
			lbl.text = String(b["name"]) + " [X/J剪!]"
			lbl.modulate = Color(0.46, 0.98, 1.0)
		else:
			# 非激活/已跳闸蓝闸调暗成暗青铜灰并压下闸刀
			cmat.albedo_color = Color(0.32, 0.30, 0.27)
			cmat.emission = Color(0.24, 0.22, 0.20)
			cmat.emission_energy_multiplier = 0.08
			if lever != null:
				lever.rotation.x = 1.95 # 跳闸折下
			halo.visible = false
			lbl.text = String(b["name"])
			lbl.modulate = Color(0.56, 0.54, 0.48)
		breakers[i] = b


## 贴身 X/J 剪断当前亮蓝闸：12 HP + 2.8s 串联窗 + 立即跳闸并 1.0s 预告轮换至下一座蓝闸！
func cut_active_breaker_close() -> bool:
	if boss == null or boss.is_defeated:
		return false
	if preview_breaker_idx >= 0 or not bool(breakers[active_breaker_idx]["active"]):
		_show_toast("蓝闸已跳闸！快追铜线光珠前往下一座蓝闸！", Color(0.62, 0.88, 0.96))
		return false
	var cut_pos: Vector3 = breakers[active_breaker_idx]["pos"]
	_spawn_bolt_beam(cut_pos, Vector3(0.0, 5.2, 0.0), Color(0.42, 0.98, 1.0), 0.34, 0.35)
	close_breaker_cuts += 1
	boss.interrupt_cast(BREAKER_CLOSE_DMG, &"breaker_close")
	chain_window_active = true
	chain_window_timer = CHAIN_WINDOW_DURATION
	linked_pylon_indices.clear()
	for i in range(pylons.size()):
		pylons[i]["linked"] = false
	queue_next_breaker_rotation(-1, true)
	_show_toast("✂ 剪断亮蓝闸 -12 HP！2.8s 内跑/荡接触橙青电桩触发母排连爆！", Color(0.40, 0.98, 1.0))
	return true


## Y 键远敲急救切断（≤9.0m；真空须落地骨导）：5 HP 打断读条，无串联窗、无眩晕硬直！
func try_remote_cut_breaker() -> bool:
	if boss == null or boss.is_defeated or player == null:
		return false
	if chamber_in_vacuum and not player.is_on_floor():
		_show_toast("真空半空无法传音！请落地借甲板敲 Y，或贴身 X/J 剪断！", Color(1.0, 0.62, 0.34))
		return false
	if preview_breaker_idx >= 0 or not bool(breakers[active_breaker_idx]["active"]):
		_show_toast("当前蓝闸已断开！追光珠切下一座！", Color(0.62, 0.88, 0.96))
		return false
	var b_pos: Vector3 = breakers[active_breaker_idx]["pos"]
	var dist: float = Vector2(player.global_position.x - b_pos.x, player.global_position.y - b_pos.y).length()
	if dist > BREAKER_REMOTE_RADIUS:
		_show_toast("距亮蓝闸 %.1fm（> %.0fm），请靠近再按 Y！" % [dist, BREAKER_REMOTE_RADIUS], Color(0.95, 0.62, 0.36))
		return false
	_spawn_bolt_beam(player.global_position + Vector3(0.0, 0.35, 0.0), b_pos, Color(0.76, 0.96, 1.0), 0.18, 0.28)
	remote_breaker_cuts += 1
	boss.interrupt_cast(BREAKER_REMOTE_DMG, &"breaker_remote")
	chain_window_active = false
	chain_window_timer = 0.0
	queue_next_breaker_rotation(-1, true)
	_show_toast("Y 远敲断闸 -5 HP（保命断招，无串联窗）", Color(0.72, 0.92, 1.0))
	return true


func _on_player_chime_started() -> void:
	try_remote_cut_breaker()


func _check_player_attack_interactions() -> void:
	if player == null:
		return
	var p_pos := Vector2(player.global_position.x, player.global_position.y)
	# 优先判定贴身剪断当前亮蓝闸
	var b_pos: Vector3 = breakers[active_breaker_idx]["pos"]
	if p_pos.distance_to(Vector2(b_pos.x, b_pos.y)) <= BREAKER_CLOSE_RADIUS:
		cut_active_breaker_close()
		return
	# 串联窗期间挥击链接橙/青电桩
	if chain_window_active:
		for i in range(pylons.size()):
			var hc: Vector3 = pylons[i]["hit_center"]
			if p_pos.distance_to(Vector2(hc.x, hc.y)) <= PYLON_LINK_SLASH_RADIUS:
				try_link_pylon(i)


## ── 7. 串联窗、白炽母排连爆（18–22 HP）与 3.5s 满蓝青辉超频窗 ──
func _tick_chain_window(delta: float) -> void:
	if not chain_window_active:
		return
	chain_window_timer = maxf(0.0, chain_window_timer - delta)
	# 跑动或 RT 荡环经过就绪电桩即可接入母排！
	if player != null:
		var p_pos := Vector2(player.global_position.x, player.global_position.y)
		for i in range(pylons.size()):
			var hc: Vector3 = pylons[i]["hit_center"]
			if p_pos.distance_to(Vector2(hc.x, hc.y)) <= PYLON_LINK_TOUCH_RADIUS:
				try_link_pylon(i)
	if chain_window_timer <= 0.0:
		chain_window_active = false
		if linked_pylon_indices.size() > 0:
			trigger_cascade_from_indices(linked_pylon_indices.duplicate())
		linked_pylon_indices.clear()


func try_link_pylon(idx: int) -> bool:
	if idx < 0 or idx >= pylons.size() or not chain_window_active:
		return false
	var py: Dictionary = pylons[idx]
	if bool(py["linked"]) or float(py["charge"]) < 99.9:
		return false
	py["linked"] = true
	py["busbar_flash"] = 0.75
	pylons[idx] = py
	linked_pylon_indices.append(idx)
	if audio_chime != null:
		audio_chime.play_bumper_pentatonic(mini(linked_pylon_indices.size(), 4))
	# 串满 3 座立即触发炽白母排连爆，爽快不拖沓！
	if linked_pylon_indices.size() >= 3:
		chain_window_active = false
		chain_window_timer = 0.0
		var batch: Array[int] = linked_pylon_indices.duplicate()
		linked_pylon_indices.clear()
		trigger_cascade_from_indices(batch)
	return true


## 计算串联白炽连爆每段伤害（确保 2+ 桩精准落入 18–22 HP 区间！）
func _build_cascade_step_damages(count: int) -> Array[int]:
	match count:
		0:
			return []
		1:
			return [10]
		2:
			return [9, 9] # 18 HP
		3:
			return [7, 7, 6] # 20 HP
		4:
			return [6, 6, 5, 5] # 22 HP
		_:
			return [5, 5, 4, 4, 4] # 22 HP


func trigger_cascade_from_indices(indices: Array[int]) -> int:
	if indices.is_empty() or boss == null or boss.is_defeated:
		return 0
	var dmg_steps: Array[int] = _build_cascade_step_damages(indices.size())
	var planned_total: int = 0
	_cascade_queue.clear()
	for k in range(indices.size()):
		var p_idx: int = indices[k]
		var step_dmg: int = dmg_steps[k]
		planned_total += step_dmg
		# 排入连爆后立刻进入暗态冷却（待自然恢复或 D-60 喂弹瞬满！）
		var py: Dictionary = pylons[p_idx]
		py["charge"] = 0.0
		py["cooling"] = true
		py["linked"] = false
		py["busbar_flash"] = 1.0
		pylons[p_idx] = py
		_cascade_queue.append({"idx": p_idx, "dmg": step_dmg, "is_final": (k == indices.size() - 1)})

	cascade_active = true
	cascade_count += 1
	last_cascade_count = indices.size()
	last_cascade_damage = planned_total
	_cascade_step_timer = 0.0
	_show_toast("⚡ 白炽母排连爆！（%d 桩 → %d HP！）" % [indices.size(), planned_total], Color(0.45, 0.98, 1.0))
	return planned_total


## LT（耗 1 格爆槽）：无视串联窗，强行把所有充能 ≥50% 的电桩直接拉入白炽连爆！
func trigger_lt_force_cascade() -> bool:
	if boss == null or boss.is_defeated or cascade_active:
		return false
	var ready_indices: Array[int] = []
	for i in range(pylons.size()):
		if float(pylons[i]["charge"]) >= 50.0:
			ready_indices.append(i)
	if ready_indices.is_empty():
		_show_toast("暂无充能 ≥50% 的电桩可接入 LT！", Color(0.95, 0.56, 0.36))
		return false
	lt_cascades_triggered += 1
	chain_window_active = false
	chain_window_timer = 0.0
	linked_pylon_indices.clear()
	trigger_cascade_from_indices(ready_indices)
	return true


func _tick_cascade(delta: float) -> void:
	if _cascade_queue.is_empty():
		cascade_active = false
		return
	_cascade_step_timer -= delta
	if _cascade_step_timer <= 0.0:
		var item: Dictionary = _cascade_queue.pop_front()
		var p_idx: int = int(item["idx"])
		var dmg: int = int(item["dmg"])
		var is_final: bool = bool(item["is_final"])
		pylons[p_idx]["busbar_flash"] = 1.0
		_spawn_bolt_beam(pylons[p_idx]["hit_center"] as Vector3, Vector3(0.0, 2.5 if not is_final else 3.8, 0.0), Color(0.78, 1.0, 1.0), 0.36 if is_final else 0.24, 0.28)
		if boss != null and not boss.is_defeated:
			boss.apply_cascade_pulse(dmg, is_final)
		if is_final:
			cascade_active = false
			if boss != null and not boss.is_defeated:
				activate_overclock_window()
		else:
			_cascade_step_timer = CASCADE_STEP_INTERVAL


## 授予 3.5s 满蓝 + 移速提升 + 冲刺半耗青辉超频窗！
func activate_overclock_window() -> void:
	overclock_active = true
	overclock_timer = OVERCLOCK_DURATION
	if player != null:
		player.in_power_zone = true
		player.normal_energy = player.max_normal_energy
		player.energy_exhausted = false
		player.run_speed = _base_run_speed * OVERCLOCK_SPEED_MULT
		player.dash_cost = _base_dash_cost * 0.5
		player.jet_cost = _base_jet_cost * 0.5
		player.jet_continuous_drain = _base_jet_drain * 0.5
		player.iron_jet_continuous_drain = _base_iron_jet_drain * 0.5
		player.stats_changed.emit()
	_show_toast("⚡ 超频 3.5s！满蓝 + 移速提升 + 冲刺半耗！", Color(0.36, 0.98, 1.0))


func _tick_overclock(delta: float) -> void:
	if not overclock_active:
		return
	overclock_timer = maxf(0.0, overclock_timer - delta)
	if player != null:
		player.in_power_zone = true
		player.normal_energy = player.max_normal_energy
		player.energy_exhausted = false
	if overclock_timer <= 0.0:
		overclock_active = false
		_restore_player_baseline_stats()
		if player != null and permanent_power_zone_active:
			player.in_power_zone = true
			player.normal_energy = player.max_normal_energy


func _restore_player_baseline_stats() -> void:
	if player == null:
		return
	player.run_speed = _base_run_speed
	player.dash_cost = _base_dash_cost
	player.jet_cost = _base_jet_cost
	player.jet_continuous_drain = _base_jet_drain
	player.iron_jet_continuous_drain = _base_iron_jet_drain
	if not permanent_power_zone_active:
		player.in_power_zone = false
	player.stats_changed.emit()


func _update_overclock_aura_visual() -> void:
	var show_aura: bool = (overclock_active or permanent_power_zone_active) and player != null
	if _overclock_aura != null:
		_overclock_aura.visible = show_aura
		if show_aura:
			_overclock_aura.position = player.global_position + Vector3(0.0, -0.25, 0.15)
			var p: float = 1.0 + 0.10 * sin(_anim_time * 14.0)
			_overclock_aura.scale = Vector3(p, p, p)
	if _overclock_light != null:
		_overclock_light.visible = show_aura
		if show_aura:
			_overclock_light.position = player.global_position + Vector3(0.0, 0.4, 0.9)


## ── 8. 电桩自然回充、按 B 蹲桩 ×2.5 充能、D-60 喂弹满充与 B+LB 震亮近旁电桩 ──
func _tick_pylons(delta: float) -> void:
	var iron_holding: bool = (player != null and not player.energy_exhausted and player.has_method("is_holding_iron_ball") and bool(player.call("is_holding_iron_ball")))
	var p_xy := Vector2(player.global_position.x, player.global_position.y) if player != null else Vector2(999.0, 999.0)
	for i in range(pylons.size()):
		var py: Dictionary = pylons[i]
		py["boss_boost_flash"] = maxf(0.0, float(py["boss_boost_flash"]) - delta * 2.2)
		py["busbar_flash"] = maxf(0.0, float(py["busbar_flash"]) - delta * 2.2)
		var boosting: bool = false
		if float(py["charge"]) < 100.0:
			var rate: float = PYLON_COOLING_RECHARGE_PER_SEC
			if iron_holding and p_xy.distance_to(Vector2((py["hit_center"] as Vector3).x, (py["hit_center"] as Vector3).y)) <= PYLON_IRON_CHARGE_RADIUS:
				rate *= PYLON_IRON_CHARGE_MULT
				boosting = true
				iron_charge_boost_ticks += 1
			py["charge"] = minf(100.0, float(py["charge"]) + rate * delta)
			py["cooling"] = float(py["charge"]) < 100.0
		else:
			py["cooling"] = false
		py["iron_boost_active"] = boosting
		var proxy := py["proxy"] as Node3D
		if proxy != null:
			if bool(py["cooling"]):
				if not proxy.is_in_group(&"swallow_targets"):
					proxy.add_to_group(&"swallow_targets")
			else:
				if proxy.is_in_group(&"swallow_targets"):
					proxy.remove_from_group(&"swallow_targets")
		pylons[i] = py


func refill_pylon_full(idx: int, reason: StringName) -> void:
	if idx < 0 or idx >= pylons.size():
		return
	var py: Dictionary = pylons[idx]
	py["charge"] = 100.0
	py["cooling"] = false
	py["busbar_flash"] = 0.85
	pylons[idx] = py
	var proxy := py["proxy"] as Node3D
	if proxy != null and proxy.is_in_group(&"swallow_targets"):
		proxy.remove_from_group(&"swallow_targets")
	if reason == &"swallow":
		swallow_pylon_refills += 1
		_show_toast("D-60 喂弹成功！%s 瞬间满充 100%%！" % String(py["label"]), Color(0.42, 0.98, 1.0))
	elif reason == &"arm_deflect":
		arm_deflect_pylon_lights += 1
	if audio_chime != null:
		audio_chime.play_orb_pickup()


func _on_boss_ball_deflected(hit_x: float) -> void:
	var best_idx: int = -1
	var best_dist: float = INF
	# 优先震亮最近的冷却暗桩；若全部已满则点亮最近电桩给予反馈闪光
	for pass_cooling_only in [true, false]:
		for i in range(pylons.size()):
			var py: Dictionary = pylons[i]
			if pass_cooling_only and not bool(py["cooling"]):
				continue
			var d: float = absf((py["pos"] as Vector3).x - hit_x)
			if d < best_dist:
				best_dist = d
				best_idx = i
		if best_idx >= 0:
			break
	if best_idx >= 0:
		_spawn_bolt_beam(Vector3(hit_x, 1.8, 0.0), pylons[best_idx]["hit_center"] as Vector3, Color(1.0, 0.88, 0.28), 0.30, 0.34)
		refill_pylon_full(best_idx, &"arm_deflect")


## 防隧道扫描 D-60 吞弹反吐球：喂冷却桩瞬满 100% / 直击塔身 4 HP！
func _check_swallow_orb_hits() -> void:
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if not (node is EnemyProjectile) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var proj := node as EnemyProjectile
		if not proj.is_player_reflected or proj.hit_source != &"swallow_shot":
			continue
		var p_xy := Vector2(proj.global_position.x, proj.global_position.y)
		var consumed: bool = false
		for i in range(pylons.size()):
			var py: Dictionary = pylons[i]
			if not bool(py["cooling"]):
				continue
			var hc: Vector3 = py["hit_center"]
			if p_xy.distance_to(Vector2(hc.x, hc.y)) <= SWALLOW_PYLON_HIT_RADIUS:
				refill_pylon_full(i, &"swallow")
				proj.queue_free()
				consumed = true
				break
		if consumed:
			continue
		if boss != null and not boss.is_defeated:
			if p_xy.distance_to(Vector2(0.0, 2.6)) <= SWALLOW_TOWER_HIT_RADIUS:
				boss.take_damage(4, proj.velocity.normalized(), false, true, &"swallow_shot")
				proj.queue_free()


## D-60 时停期间为所有冷却暗桩绘制亮青金虚线瞄准提示！
func _update_swallow_target_lines() -> void:
	var show_guides: bool = (player != null and player.has_swallowed_projectile)
	var origin: Vector3 = (player.global_position + Vector3(0.0, 0.25, 0.48)) if player != null else Vector3.ZERO
	for i in range(pylons.size()):
		var py: Dictionary = pylons[i]
		var dash_root := py["dash_root"] as Node3D
		if dash_root == null:
			continue
		var is_cool: bool = bool(py["cooling"]) or float(py["charge"]) < 100.0
		var vis: bool = show_guides and is_cool
		dash_root.visible = vis
		if not vis:
			continue
		var target: Vector3 = (py["hit_center"] as Vector3) + Vector3(0.0, 0.0, 0.48)
		var diff: Vector3 = target - origin
		var angle: float = atan2(diff.y, diff.x)
		var segs: Array = py["dash_segs"]
		var count: int = segs.size()
		for k in range(count):
			var seg := segs[k] as MeshInstance3D
			var frac: float = (float(k) + 0.5) / float(count)
			seg.position = origin.lerp(target, frac)
			seg.rotation = Vector3(0.0, 0.0, angle)
		var dmat := py["dash_mat"] as StandardMaterial3D
		if dmat != null:
			dmat.albedo_color.a = 0.65 + 0.30 * sin(Time.get_ticks_msec() * 0.018)


## ── 9. 双向中立贴地扫电弧波（D-87 BossGroundWave, can_parry=false + 0.55s 预警轨）──
func _on_ground_arc_telegraph(dir_x: float, warn_duration: float) -> void:
	arc_telegraphs_shown += 1
	if dir_x < 0.0:
		_arc_warn_left_timer = maxf(_arc_warn_left_timer, warn_duration)
	else:
		_arc_warn_right_timer = maxf(_arc_warn_right_timer, warn_duration)
	if not _first_wave_hint_shown:
		_first_wave_hint_shown = true
		_show_toast("⚠ 贴地电波不可弹反！按 A 跳躲（防蹭桩给高塔加速！）", Color(1.0, 0.72, 0.24))


func _on_ground_arc_telegraph_cancelled() -> void:
	_arc_warn_left_timer = 0.0
	_arc_warn_right_timer = 0.0


func _spawn_ground_arc(dir_x: float) -> void:
	if dir_x < 0.0:
		_arc_warn_left_timer = 0.0
	else:
		_arc_warn_right_timer = 0.0
	var spd: float = ARC_SPEED_P2 if (boss != null and boss.phase == 2) else ARC_SPEED_P1
	var wave := BossGroundWave.new()
	wave.name = "RelayGroundArc_%s" % ("R" if dir_x > 0.0 else "L")
	wave.setup_wave(dir_x, spd, boss, HALL_MIN_X + 0.5, HALL_MAX_X - 0.5)
	wave.position = Vector3(dir_x * 1.4, 0.0, 0.0)
	parts_root.add_child(wave)
	ground_arcs.append({
		"node": wave,
		"dir": dir_x,
		"hit_pylons": {},
	})


func _tick_ground_arcs(_delta: float) -> void:
	var keep: Array[Dictionary] = []
	for arc in ground_arcs:
		var node := arc["node"] as BossGroundWave
		if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var x: float = node.global_position.x
		# 擦过橙/青中立电桩（含橙桩垂直铜收集柱）→ 反向加速 Boss 充能并回传红橙脉冲！
		var hit_map: Dictionary = arc["hit_pylons"]
		for i in range(pylons.size()):
			if hit_map.has(i):
				continue
			var py_x: float = (pylons[i]["pos"] as Vector3).x
			if absf(x - py_x) <= ARC_PYLON_TOUCH_RADIUS:
				hit_map[i] = true
				boss_arc_pylon_hits += 1
				pylons[i]["boss_boost_flash"] = 1.0
				_spawn_bolt_beam(pylons[i]["hit_center"] as Vector3, Vector3(0.0, 3.3, 0.0), Color(1.0, 0.30, 0.14), 0.24, 0.30)
				if boss != null and not boss.is_defeated:
					boss.boost_charge_speed()
		keep.append(arc)
	ground_arcs = keep


func _refresh_pylon_visuals() -> void:
	var in_swallow: bool = (player != null and player.has_swallowed_projectile)
	for i in range(pylons.size()):
		var py: Dictionary = pylons[i]
		var charge_ratio: float = clampf(float(py["charge"]) / 100.0, 0.0, 1.0)
		var bmat := py["bulb_mat"] as StandardMaterial3D
		var base_c: Color = py["base_color"]
		var boost_f: float = float(py["boss_boost_flash"])
		var bus_f: float = float(py["busbar_flash"])
		var is_linked: bool = bool(py["linked"])
		var iron_boost: bool = bool(py.get("iron_boost_active", false))

		if boost_f > 0.05:
			bmat.albedo_color = Color(1.0, 0.24, 0.14)
			bmat.emission = Color(1.0, 0.28, 0.12)
			bmat.emission_energy_multiplier = 3.8
		elif is_linked:
			bmat.albedo_color = Color(0.86, 1.0, 1.0)
			bmat.emission = Color(0.45, 0.98, 1.0)
			bmat.emission_energy_multiplier = 4.2
		elif charge_ratio >= 0.99:
			bmat.albedo_color = base_c
			bmat.emission = base_c
			bmat.emission_energy_multiplier = 2.8 if chain_window_active else 2.0
		elif iron_boost:
			bmat.albedo_color = Color(1.0, 0.88, 0.36)
			bmat.emission = Color(1.0, 0.80, 0.24)
			bmat.emission_energy_multiplier = 2.4
		else:
			# 冷却暗桩明显变暗（引导 D-60 喂弹或按 B 蹲充！）
			var dim := Color(0.24, 0.24, 0.26).lerp(base_c, charge_ratio * 0.65)
			bmat.albedo_color = dim
			bmat.emission = dim
			bmat.emission_energy_multiplier = 0.15 + charge_ratio * 0.6

		var drop_mat := _drop_bar_mats.get(i) as StandardMaterial3D
		if drop_mat != null:
			drop_mat.emission_energy_multiplier = boost_f * 4.5 if boost_f > 0.05 else 0.0

		var state_lbl := py.get("state_lbl") as Label3D
		if state_lbl != null:
			if in_swallow and charge_ratio < 0.99:
				state_lbl.text = "喂弹!"
				state_lbl.modulate = Color(0.46, 1.0, 1.0)
				state_lbl.visible = true
			elif chain_window_active and not is_linked and charge_ratio >= 0.99:
				state_lbl.text = "串!"
				state_lbl.modulate = Color(0.72, 1.0, 1.0)
				state_lbl.visible = true
			elif iron_boost:
				state_lbl.text = "B×2.5 充!"
				state_lbl.modulate = Color(1.0, 0.88, 0.32)
				state_lbl.visible = true
			else:
				state_lbl.visible = false

		var bar_mesh := py["bar_mesh"] as MeshInstance3D
		if bar_mesh != null:
			bar_mesh.scale = Vector3(maxf(0.05, charge_ratio), 1.0, 1.0)
		var bus_mat := py["bus_mat"] as StandardMaterial3D
		if bus_f > 0.05:
			bus_mat.albedo_color = Color(0.92, 1.0, 1.0)
			bus_mat.emission = Color(0.68, 0.98, 1.0)
			bus_mat.emission_energy_multiplier = lerpf(0.2, 4.8, bus_f)
		elif boost_f > 0.05:
			bus_mat.albedo_color = Color(1.0, 0.34, 0.14)
			bus_mat.emission = Color(1.0, 0.30, 0.12)
			bus_mat.emission_energy_multiplier = 3.2
		else:
			bus_mat.albedo_color = Color(0.76, 0.46, 0.18)
			bus_mat.emission = Color(0.76, 0.46, 0.18)
			bus_mat.emission_energy_multiplier = 0.14


## ── 10. 灯光、震屏、事件与秒重打 ──
func _on_opening_demo_started() -> void:
	if breakers.size() > 0:
		_spawn_bolt_beam(breakers[active_breaker_idx]["pos"] as Vector3, Vector3(0.0, 5.2, 0.0), Color(0.45, 0.96, 1.0), 0.22, 0.95)
	_show_toast("看铜线 → 追亮蓝闸按 X/J 剪断(12) 再串橙青桩爆 18–22 HP！", Color(0.46, 0.96, 1.0))


func _on_boss_cast_started(_duration: float) -> void:
	_show_toast("⚠ 塔腰三环开始聚能 (2.8s)！快切亮蓝闸！", Color(1.0, 0.78, 0.28))


func _on_sky_warning_changed(active: bool) -> void:
	_sky_warning_active = active


func _on_boss_room_lightning() -> void:
	_lightning_flash_rect_timer = 0.28
	_sky_strike_flash_timer = 0.32


func _on_boss_hp_changed(_hp: int, _max_hp: int, _phase: int) -> void:
	_refresh_boss_hud()


func _on_boss_phase_changed(_new_phase: int) -> void:
	queue_next_breaker_rotation(-1, false)
	_refresh_boss_hud()


func _on_boss_defeated() -> void:
	permanent_power_zone_active = true
	overclock_active = false
	chain_window_active = false
	chain_window_timer = 0.0
	_sky_warning_active = false
	_arc_warn_left_timer = 0.0
	_arc_warn_right_timer = 0.0
	_cascade_queue.clear()
	cascade_active = false
	for arc in ground_arcs:
		if arc["node"] != null and is_instance_valid(arc["node"]):
			(arc["node"] as Node).queue_free()
	ground_arcs.clear()
	_apply_active_breaker_visuals()
	if _sundial_floor_glow != null:
		_sundial_floor_glow.visible = true
	if player != null:
		player.in_power_zone = true
		player.normal_energy = player.max_normal_energy
		player.energy_exhausted = false
		player.stats_changed.emit()
	_refresh_boss_hud()
	_show_toast("✓ 胜利！律钟继电塔化作温和日晷灯，大厅永久通电（按 R 再战）", Color(0.42, 0.98, 0.74))


func _update_hall_lighting(_delta: float) -> void:
	if hall_light != null:
		if boss != null and boss.state == BossRelay.BossState.RING_CHARGE_CAST:
			hall_light.light_energy = _base_light_energy * (1.0 - boss.cast_progress * 0.28)
		elif permanent_power_zone_active:
			hall_light.light_energy = _base_light_energy * 1.15
		else:
			hall_light.light_energy = _base_light_energy
	if flash_overlay != null:
		if _lightning_flash_rect_timer > 0.0:
			flash_overlay.color = Color(0.95, 0.96, 1.0, clampf(_lightning_flash_rect_timer * 2.4, 0.0, 0.65))
		elif flash_overlay.color.a > 0.001 and not _hitstop_active:
			flash_overlay.color.a = move_toward(flash_overlay.color.a, 0.0, 0.08)


func _update_camera_shake(delta: float) -> void:
	if camera == null:
		return
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var amp: float = _shake_strength * (_shake_timer / maxf(0.01, _shake_duration))
		camera.position = Vector3(randf_range(-amp, amp), 9.0 + randf_range(-amp, amp), 29.0)
	else:
		camera.position = Vector3(0.0, 9.0, 29.0)


func reset_fight() -> void:
	Engine.time_scale = 1.0
	_hitstop_active = false
	permanent_power_zone_active = false
	overclock_active = false
	overclock_timer = 0.0
	active_breaker_idx = 0
	preview_breaker_idx = -1
	breaker_preview_timer = 0.0
	breaker_preview_progress = 0.0
	chain_window_active = false
	chain_window_timer = 0.0
	linked_pylon_indices.clear()
	_cascade_queue.clear()
	cascade_active = false
	last_cascade_damage = 0
	last_cascade_count = 0
	_pending_restore_oc = -1.0
	_escape_hold_timer = 0.0
	_lightning_flash_rect_timer = 0.0
	_arc_warn_left_timer = 0.0
	_arc_warn_right_timer = 0.0
	_sky_warning_active = false
	_sky_strike_flash_timer = 0.0
	_first_wave_hint_shown = false
	_visit_mid_next = true

	close_breaker_cuts = 0
	remote_breaker_cuts = 0
	cascade_count = 0
	lt_cascades_triggered = 0
	swallow_pylon_refills = 0
	boss_arc_pylon_hits = 0
	arm_deflect_pylon_lights = 0
	arc_telegraphs_shown = 0
	iron_charge_boost_ticks = 0

	for arc in ground_arcs:
		if arc["node"] != null and is_instance_valid(arc["node"]):
			(arc["node"] as Node).queue_free()
	ground_arcs.clear()

	for item in _bolt_beams:
		if item["node"] != null and is_instance_valid(item["node"]):
			(item["node"] as Node).queue_free()
	_bolt_beams.clear()
	if _arc_warn_left != null:
		_arc_warn_left.visible = false
	if _arc_warn_right != null:
		_arc_warn_right.visible = false
	for bolt in _sky_bolts:
		bolt.visible = false

	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		if is_instance_valid(node):
			node.queue_free()

	for i in range(pylons.size()):
		var py: Dictionary = pylons[i]
		py["charge"] = 100.0
		py["cooling"] = false
		py["linked"] = false
		py["boss_boost_flash"] = 0.0
		py["busbar_flash"] = 0.0
		py["iron_boost_active"] = false
		var proxy := py["proxy"] as Node3D
		if proxy != null and proxy.is_in_group(&"swallow_targets"):
			proxy.remove_from_group(&"swallow_targets")
		(py["dash_root"] as Node3D).visible = false
		pylons[i] = py

	if _preview_bead != null:
		_preview_bead.visible = false
	if _sundial_floor_glow != null:
		_sundial_floor_glow.visible = false
	if flash_overlay != null:
		flash_overlay.color.a = 0.0

	if player != null:
		_restore_player_baseline_stats()
		player.reset_for_playground(PLAYER_START_POS)
		player.gravity_strength = BASE_FULL_GRAVITY * chamber_gravity_ratio
		player.set_in_vacuum(chamber_in_vacuum)
		player.in_power_zone = false
		player.collision_mask = 1
	if boss != null:
		boss.set_vacuum_mode(chamber_in_vacuum)
		boss.force_retry_reset()

	_apply_active_breaker_visuals(true)
	_refresh_pylon_visuals()
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("已重置！12 · 跳电高塔 Boss（%.1fg %s · 102 HP = 51+51）" % [chamber_gravity_ratio, "真空" if chamber_in_vacuum else "增压"], Color(0.46, 0.96, 1.0))


func _on_escape_entered(body: Node3D) -> void:
	if body == player:
		_player_in_escape_zone = true
		_show_toast("高位泄压阀：按住 [B] 黑铁球 0.6s 返回总菜单", Color(1.0, 0.56, 0.44))


func _on_escape_exited(body: Node3D) -> void:
	if body == player:
		_player_in_escape_zone = false
		_escape_hold_timer = 0.0


func _escape_to_hub() -> void:
	Engine.time_scale = 1.0
	_restore_player_baseline_stats()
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
	tw.tween_property(flash_overlay, "color:a", 0.70, 0.14)
	tw.tween_property(flash_overlay, "color:a", 0.0, 0.24)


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
		var suffix: String = " ⚡超频" if overclock_active else (" ☀永久通电" if permanent_power_zone_active else "")
		state_label.text = "状态：" + player.get_state_label_text() + suffix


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
			boss_phase_label.text = "✓ 日晷安息"
			boss_phase_label.add_theme_color_override("font_color", Color(0.42, 0.98, 0.74))
		elif boss.phase == 2:
			boss_phase_label.text = "P2 · 双环并发"
			boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.36, 0.20))
		else:
			boss_phase_label.text = "P1 · 轮换蓝闸"
			boss_phase_label.add_theme_color_override("font_color", Color(0.42, 0.96, 1.0))
	if relay_status_label != null:
		var ready_cnt: int = 0
		for py in pylons:
			if float(py["charge"]) >= 100.0:
				ready_cnt += 1
		var bname: String = String(breakers[active_breaker_idx]["name"]) if active_breaker_idx >= 0 and active_breaker_idx < breakers.size() else "-"
		if chain_window_active:
			relay_status_label.text = "串联窗 %.1fs！（已串 %d 桩）" % [chain_window_timer, linked_pylon_indices.size()]
			relay_status_label.add_theme_color_override("font_color", Color(0.45, 1.0, 1.0))
		else:
			relay_status_label.text = "亮闸：%s | 就绪桩 %d/5" % [bname, ready_cnt]
			relay_status_label.add_theme_color_override("font_color", Color(0.56, 0.92, 0.96))
	if overclock_status_label != null:
		if permanent_power_zone_active:
			overclock_status_label.text = "永久通电区"
			overclock_status_label.add_theme_color_override("font_color", Color(0.42, 0.98, 0.74))
		elif overclock_active:
			overclock_status_label.text = "超频 %.1fs" % overclock_timer
			overclock_status_label.add_theme_color_override("font_color", Color(0.36, 0.98, 1.0))
		else:
			overclock_status_label.text = "%.1fg %s" % [chamber_gravity_ratio, "真空" if chamber_in_vacuum else "增压"]
			overclock_status_label.add_theme_color_override("font_color", Color(0.92, 0.78, 0.42))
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
