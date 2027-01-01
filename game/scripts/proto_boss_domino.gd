extends Node3D

## W-3「千骨牌督工 · 实时多米诺百连倒」（F11）总控脚本
## 严守工程纪律：
## - 绝对不使用 RigidBody3D 模拟百块骨牌（防穿模卡死炸帧）！
## - 使用确定性链表状态机 + 4 个 MultiMeshInstance3D 渲染 96 块黄铜巨牌 + 1 块 4 吨黑曜锚牌，稳跑 60fps！
## - 四周厚 1.5m SOLID(0) 实体墙（36m × 20m），零 BRITTLE 承重墙、零尖刺、零深渊！
## - 高位 D-72 带护栏退门位于 (-16.6, 16.5)，按 T 脱战，按 R 秒重打，退出恢复 Engine.time_scale = 1.0！

const HALL_MIN_X: float = -18.0
const HALL_MAX_X: float = 18.0
const HALL_MIN_Y: float = 0.0
const HALL_MAX_Y: float = 20.0
const HALL_OUTER_MIN_X: float = -19.5
const HALL_OUTER_MAX_X: float = 19.5
const HALL_OUTER_MIN_Y: float = -1.5
const HALL_OUTER_MAX_Y: float = 21.5

# 镜头参数（平时战斗适中跟镜 ↔ 百牌齐倒自动拉远全景！）
const CAM_FOV_DEG: float = 42.0
const CAM_BATTLE_Z: float = 25.0
const CAM_PANORAMA_Z: float = 33.8
const CAM_PANORAMA_POS := Vector3(0.0, 9.6, CAM_PANORAMA_Z)

# 多米诺骨牌确定性参数（96 块 + 1 块 4 吨锚牌）
const TOTAL_DOMINOES: int = 96
const STEP_DELAY: float = 0.032 # 每块连锁间隔 ~0.032s
const AUTO_RESET_DELAY: float = 4.5 # 倒完/断链 4.5s 自动“哗啦”重立
const CROSS_CHUTE_DELAY: float = 0.20 # 跨中层铜桥导流脉冲耗时
const DEFAULT_GAP_INDICES: Array[int] = [18, 28, 60, 70, 86] # 开局固定 5 处缺口（4~6 范围内，易读可达）
const EXTRA_GAP_POOL: Array[int] = [8, 14, 20, 26, 28, 40, 46, 52, 58, 60, 69, 71, 74, 76, 85, 88, 91, 93]
const MAX_GAPS: int = 8
const SEGMENT_CHIP_DAMAGE: int = 2
const SEGMENT_CHIP_CAP: int = 2 # 每波连续倒牌顺带擦砸 Boss 最多 2 次 × 2 HP = 4 HP
const ANCHOR_DAMAGE: int = 18
const ANCHOR_STUN_SEC: float = 2.2

enum DominoState {
	STANDING,
	GAP,
	FALLING,
	DOWN,
	RESETTING,
}

# 单向落脚铜木栈桥（每层落差均 ≤ 2.8m，纯 0 耗蓝单跳即可轻松可达！）
const ONEWAY_SPECS: Array[Dictionary] = [
	{"name": "StepLowL", "pos": Vector3(-7.2, 2.8, 0.0), "size": Vector3(4.6, 0.24, 2.2)},
	{"name": "StepLowR", "pos": Vector3(7.2, 2.8, 0.0), "size": Vector3(4.6, 0.24, 2.2)},
	{"name": "MidDeckL", "pos": Vector3(-9.4, 5.5, 0.0), "size": Vector3(7.0, 0.24, 2.2)},
	{"name": "MidDeckC", "pos": Vector3(0.0, 5.5, 0.0), "size": Vector3(5.6, 0.24, 2.2)},
	{"name": "MidDeckR", "pos": Vector3(9.4, 5.5, 0.0), "size": Vector3(7.0, 0.24, 2.2)},
	{"name": "StepUpL", "pos": Vector3(-4.6, 8.0, 0.0), "size": Vector3(4.2, 0.24, 2.2)},
	{"name": "StepUpR", "pos": Vector3(4.6, 8.0, 0.0), "size": Vector3(4.2, 0.24, 2.2)},
	{"name": "UpperDeckL", "pos": Vector3(-9.1, 10.5, 0.0), "size": Vector3(14.4, 0.24, 2.2)},
	{"name": "UpperDeckR", "pos": Vector3(9.1, 10.5, 0.0), "size": Vector3(14.4, 0.24, 2.2)},
	{"name": "ExitStepL", "pos": Vector3(-14.0, 13.0, 0.0), "size": Vector3(3.6, 0.24, 2.2)},
]

const STARTER_POS := Vector3(0.0, 0.0, 0.0)
const DIVERTER_L_POS := Vector3(-9.2, 5.6, 0.0)
const DIVERTER_R_POS := Vector3(9.2, 5.6, 0.0)
const ANCHOR_HOME_POS := Vector3(0.0, 5.2, 0.0)

@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: BossDomino = $BossDomino
@onready var camera: Camera3D = $Camera3D
@onready var audio_chime: AudioChime = $AudioChime
@onready var escape_zone: Area3D = $Arena/EscapeZone

# 动态场景容器
@onready var decor_root: Node3D = $HallDecor
@onready var domino_root: Node3D = $DominoSystem
@onready var oneway_root: Node3D = $OneWayPlatforms

# HUD 节点
@onready var hp_row: HBoxContainer = $HUD/TopLeft/Panel/VBox/HpRow
@onready var energy_bar: ProgressBar = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyBar
@onready var energy_label: Label = $HUD/TopLeft/Panel/VBox/EnergyRow/EnergyValue
@onready var overcharge_text: Label = $HUD/TopLeft/Panel/VBox/OverchargeText
@onready var state_label: Label = $HUD/TopLeft/Panel/VBox/StateLabel
@onready var toast_label: Label = $HUD/TopLeft/Panel/VBox/ToastLabel

@onready var boss_hp_bar: ProgressBar = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpBar
@onready var boss_hp_text: Label = $HUD/BossBarWrap/Panel/VBox/HpBarWrap/BossHpText
@onready var boss_phase_label: Label = $HUD/BossBarWrap/Panel/VBox/Header/PhaseLabel
@onready var domino_stat_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/DominoStatLabel
@onready var gap_stat_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/GapStatLabel
@onready var diverter_stat_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/DiverterStatLabel
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var retry_button: Button = $HUD/TopRight/RetryButton
@onready var flash_overlay: ColorRect = $HUD/FlashOverlay

# 96 块确定性骨牌状态数组（零 RigidBody3D！）
var _dominoes: Array[Dictionary] = []
var _active_pulses: Array[Dictionary] = [] # {idx, timer, wing}
var _conduit_pulses: Array[Dictionary] = [] # {from, to, t, dur, target_idx, mesh}
var _lower_wing_triggered: Array[bool] = [false, false] # [lower_l, lower_r]

# 道闸方向：-1 = 导向左半场，+1 = 导向右半场（2 处中层黄铜道闸）
var diverter_dirs: Array[int] = [-1, -1]

# 公开遥测状态（供 HUD 与冒烟测试核验）
var cascade_active: bool = false
var cascade_broken_at: int = -1
var cascade_fallen_count: int = 0
var anchor_dropped: bool = false
var anchor_last_side: int = 0
var anchor_last_hit_boss: bool = false
var anchor_last_damage: int = 0
var segment_hits_this_wave: int = 0
var domino_reset_timer: float = 0.0
var total_cascades_launched: int = 0
var gaps_repaired_total: int = 0
var diverter_switches_total: int = 0

# MultiMesh 高性能渲染（3+1 个 DrawCall 稳跑 60fps）
var _mm_brass: MultiMeshInstance3D = null
var _mm_porcelain: MultiMeshInstance3D = null
var _mm_ghost: MultiMeshInstance3D = null
var _mm_rail_pad: MultiMeshInstance3D = null

# 关键舞台部件引用
var _starter_visual: Node3D = null
var _starter_mat: StandardMaterial3D = null
var _diverter_arrows: Array[Node3D] = []
var _diverter_mats: Array[StandardMaterial3D] = []
var _rail_glow_l: StandardMaterial3D = null
var _rail_glow_r: StandardMaterial3D = null
var _anchor_node: Node3D = null
var _anchor_anim_active: bool = false
var _anchor_anim_phase: int = 0 # 0=平移 1=下砸 2=驻留 3=升回
var _anchor_anim_timer: float = 0.0
var _anchor_target_side: int = -1
var _anchor_target_x: float = -6.0
var _oneway_bodies: Array[Dictionary] = []
var _gear_nodes: Array[Node3D] = []
var _gear_speeds: Array[float] = []

# 五音阶木块骨牌预烘焙音库（16 音阶，零外部音频文件）
var _domino_wavs: Array[AudioStreamWAV] = []
var _domino_players: Array[AudioStreamPlayer] = []
var _domino_player_cursor: int = 0

# 通用 UI / 镜头 / 震动状态
var _prev_player_attack_cd: float = 0.0
var _segment_hit_cd: float = 0.0
var _starter_hit_cd: float = 0.0
var _diverter_switch_cd: float = 0.0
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
var _wave_round: int = 0
var _rising_anim_active: bool = false
var _rising_anim_timer: float = 0.0


func _ready() -> void:
	_sys_font = _create_cjk_system_font()
	_build_hp_pips()
	_build_domino_sound_bank()
	_build_domino_graph()
	_build_domino_multimeshes()
	_build_stage_props()
	_build_oneway_platforms()
	_build_hall_decor()
	_apply_cjk_system_font()

	player.audio_chime = audio_chime
	player.flipper_override_active = false
	player.respawn_position = Vector3(-11.0, 0.85, 0.0)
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
	boss.knock_dominos_requested.connect(_on_boss_knock_dominos)
	boss.starter_hit_by_boss.connect(_on_boss_hit_starter)
	boss.defeated_signal.connect(_on_boss_defeated)
	boss.boss_feedback.connect(_show_toast)
	boss.camera_shake_requested.connect(_on_camera_shake)
	boss.hitstop_requested.connect(_on_hitstop)

	if escape_zone != null:
		escape_zone.body_entered.connect(_on_escape_zone_entered)
	if retry_button != null:
		retry_button.pressed.connect(full_retry_reset)

	_apply_initial_gaps(DEFAULT_GAP_INDICES)
	_sync_all_multimeshes()
	_update_diverter_visuals()
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("W-3 千骨牌试炼长廊！X/J 拍立 5 处青金缺口 · Y 切道闸 · B+LB 撞首牌引爆百连倒！", Color(1.0, 0.88, 0.42))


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
	_segment_hit_cd = maxf(0.0, _segment_hit_cd - delta)
	_starter_hit_cd = maxf(0.0, _starter_hit_cd - delta)
	_diverter_switch_cd = maxf(0.0, _diverter_switch_cd - delta)

	_update_oneway_platforms()
	_check_player_whip_interactions()
	_check_player_iron_ball_interactions()
	_check_reflected_projectiles()
	_tick_cascade(delta)
	_tick_conduit_pulses(delta)
	_tick_anchor_animation(delta)
	_tick_auto_reset(delta)

	if cascade_active or _anchor_anim_active or _rising_anim_active:
		_sync_all_multimeshes()
	else:
		_sync_gap_ghosts_only()


func _process(delta: float) -> void:
	_update_camera(delta)
	_update_hall_decor(delta)
	_update_starter_visual()

	if boss != null and boss_state_label != null:
		boss_state_label.text = boss.get_state_label()
	_refresh_domino_hud()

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


# ── 1. 确定性 96 块多米诺图构建（零 RigidBody3D）──

func _build_domino_graph() -> void:
	_dominoes.clear()

	# A) 上左翼 0..23（24 块，y=10.6，x=-16.0 → -2.2，向右倒）
	for i in range(24):
		var t: float = float(i) / 23.0
		var pos := Vector3(lerpf(-16.0, -2.2, t), 10.62, -0.25)
		var next_arr: Array[int] = [i + 1]
		_dominoes.append(_make_domino(i, pos, 1.95, 1.0, 0.0, 0, next_arr, i))

	# B) 左弯坡导落 24..31（8 块，从上左翼端斜滑汇入左道闸 D0 (-9.2, 5.6)）
	for k in range(8):
		var idx: int = 24 + k
		var u: float = float(k + 1) / 8.0
		var p := _quad_bezier(Vector2(-2.0, 10.35), Vector2(-1.6, 6.4), Vector2(-8.2, 5.62), u)
		var next_arr: Array[int] = []
		if k != 7:
			next_arr.append(idx + 1)
		var slope_tilt: float = lerpf(-0.18, 0.0, u)
		_dominoes.append(_make_domino(idx, Vector3(p.x, p.y, -0.25), 1.85, -1.0, slope_tilt, 0, next_arr, 24 + k))

	# C) 上右翼 32..55（24 块，y=10.6，x=+16.0 → +2.2，向左倒）
	for i in range(24):
		var idx: int = 32 + i
		var t: float = float(i) / 23.0
		var pos := Vector3(lerpf(16.0, 2.2, t), 10.62, -0.25)
		var next_arr: Array[int] = [idx + 1]
		_dominoes.append(_make_domino(idx, pos, 1.95, -1.0, 0.0, 1, next_arr, i))

	# D) 右弯坡导落 56..63（8 块，从上右翼端斜滑汇入右道闸 D1 (+9.2, 5.6)）
	for k in range(8):
		var idx: int = 56 + k
		var u: float = float(k + 1) / 8.0
		var p := _quad_bezier(Vector2(2.0, 10.35), Vector2(1.6, 6.4), Vector2(8.2, 5.62), u)
		var next_arr: Array[int] = []
		if k != 7:
			next_arr.append(idx + 1)
		var slope_tilt: float = lerpf(0.18, 0.0, u)
		_dominoes.append(_make_domino(idx, Vector3(p.x, p.y, -0.25), 1.85, 1.0, slope_tilt, 1, next_arr, 24 + k))

	# E) 下左攻击轨 64..79（16 块：5 块滑道 + 11 块地面横扫 → 左 4 吨锚牌落点）
	for k in range(5):
		var idx: int = 64 + k
		var u: float = float(k) / 4.0
		var p := _quad_bezier(Vector2(-10.2, 5.10), Vector2(-14.6, 3.8), Vector2(-13.8, 0.85), u)
		var chute_next: Array[int] = [idx + 1]
		_dominoes.append(_make_domino(idx, Vector3(p.x, p.y, -0.25), 1.90, -1.0, 0.14 * (1.0 - u), 2, chute_next, 32 + k))
	for k in range(11):
		var idx: int = 69 + k
		var t: float = float(k) / 10.0
		var pos := Vector3(lerpf(-12.8, -4.8, t), 0.0, -0.25)
		var next_arr: Array[int] = []
		if k != 10:
			next_arr.append(idx + 1)
		_dominoes.append(_make_domino(idx, pos, 2.25, 1.0, 0.0, 2, next_arr, 37 + k))

	# F) 下右攻击轨 80..95（16 块：5 块滑道 + 11 块地面横扫 → 右 4 吨锚牌落点）
	for k in range(5):
		var idx: int = 80 + k
		var u: float = float(k) / 4.0
		var p := _quad_bezier(Vector2(10.2, 5.10), Vector2(14.6, 3.8), Vector2(13.8, 0.85), u)
		var chute_next: Array[int] = [idx + 1]
		_dominoes.append(_make_domino(idx, Vector3(p.x, p.y, -0.25), 1.90, 1.0, -0.14 * (1.0 - u), 3, chute_next, 32 + k))
	for k in range(11):
		var idx: int = 85 + k
		var t: float = float(k) / 10.0
		var pos := Vector3(lerpf(12.8, 4.8, t), 0.0, -0.25)
		var next_arr: Array[int] = []
		if k != 10:
			next_arr.append(idx + 1)
		_dominoes.append(_make_domino(idx, pos, 2.25, -1.0, 0.0, 3, next_arr, 37 + k))


func _make_domino(idx: int, pos: Vector3, h: float, fall_dir: float, base_tilt: float, wing: int, next_indices: Array[int], chain_step: int) -> Dictionary:
	return {
		"idx": idx,
		"pos": pos,
		"height": h,
		"fall_dir": fall_dir,
		"base_tilt": base_tilt,
		"wing": wing,
		"next": next_indices,
		"chain_step": chain_step,
		"state": DominoState.STANDING,
		"fall_angle": 0.0,
		"gap_error_flash": 0.0,
	}


func _quad_bezier(p0: Vector2, p1: Vector2, p2: Vector2, t: float) -> Vector2:
	var inv: float = 1.0 - t
	return p0 * (inv * inv) + p1 * (2.0 * inv * t) + p2 * (t * t)


# ── 2. 高性能 MultiMesh 渲染（96 块骨牌仅 4 个 DrawCall）──

func _build_domino_multimeshes() -> void:
	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.88, 0.68, 0.28)
	brass_mat.metallic = 0.78
	brass_mat.roughness = 0.28

	var porcelain_mat := StandardMaterial3D.new()
	porcelain_mat.albedo_color = Color(0.95, 0.92, 0.85)
	porcelain_mat.roughness = 0.34
	porcelain_mat.emission_enabled = true
	porcelain_mat.emission = Color(0.95, 0.84, 0.56)
	porcelain_mat.emission_energy_multiplier = 0.14

	var ghost_mat := StandardMaterial3D.new()
	ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ghost_mat.vertex_color_use_as_albedo = true
	ghost_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)

	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.55, 0.42, 0.20)
	pad_mat.metallic = 0.65
	pad_mat.roughness = 0.40

	_mm_brass = _create_multimesh("DominoBrassMM", Vector3(0.28, 1.0, 0.92), brass_mat, false)
	_mm_porcelain = _create_multimesh("DominoPorcelainMM", Vector3(0.18, 0.84, 0.98), porcelain_mat, false)
	_mm_ghost = _create_multimesh("DominoGapGhostMM", Vector3(0.38, 1.06, 1.08), ghost_mat, true)
	_mm_rail_pad = _create_multimesh("DominoRailPadMM", Vector3(0.64, 0.10, 1.15), pad_mat, false)


func _create_multimesh(node_name: String, box_size: Vector3, mat: StandardMaterial3D, use_colors: bool = false) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = use_colors
	mm.instance_count = TOTAL_DOMINOES
	var box := BoxMesh.new()
	box.size = box_size
	mm.mesh = box
	mmi.multimesh = mm
	mmi.material_override = mat
	domino_root.add_child(mmi)
	return mmi


func _sync_all_multimeshes() -> void:
	if _mm_brass == null:
		return
	var pulse: float = 0.55 + 0.45 * sin(_anim_time * 7.5)
	for i in range(_dominoes.size()):
		var d: Dictionary = _dominoes[i]
		var st: int = int(d["state"])
		var pos: Vector3 = d["pos"]
		var h: float = float(d["height"])
		var fdir: float = float(d["fall_dir"])
		var tilt: float = float(d["base_tilt"])
		var fang: float = float(d["fall_angle"])

		# 底座金垫始终可见，标明该位置属于骨牌槽位
		var pad_tf := Transform3D(Basis.IDENTITY, pos + Vector3(0.0, 0.04, 0.0))
		_mm_rail_pad.multimesh.set_instance_transform(i, pad_tf)

		if st == DominoState.GAP:
			# 倒伏/缺失态：本体藏起或平躺，青金虚影明显闪烁提示 X/J 拍立补齐！
			var hidden_tf := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), pos)
			_mm_brass.multimesh.set_instance_transform(i, hidden_tf)
			_mm_porcelain.multimesh.set_instance_transform(i, hidden_tf)
			var ghost_basis := Basis(Vector3.BACK, tilt).scaled(Vector3(1.0 + 0.14 * pulse, h * (0.94 + 0.06 * pulse), 1.0))
			var ghost_tf := Transform3D(ghost_basis, pos + Vector3(0.0, h * 0.5, 0.0))
			_mm_ghost.multimesh.set_instance_transform(i, ghost_tf)
			var err_t: float = float(d["gap_error_flash"])
			if err_t > 0.0:
				_mm_ghost.multimesh.set_instance_color(i, Color(1.0, 0.28, 0.16, 0.96))
			else:
				_mm_ghost.multimesh.set_instance_color(i, Color(0.28, 0.96, 0.92, 0.42 + 0.36 * pulse))
		else:
			# 正常/倒落中/已倒：绕底部枢轴旋转 -fdir * fang（+X 右倒为负 Z 旋转）
			var rot_z: float = tilt - fdir * fang
			var b_rot := Basis(Vector3.BACK, rot_z)
			var center_offset: Vector3 = b_rot * Vector3(0.0, h * 0.5, 0.0)
			var brass_tf := Transform3D(b_rot.scaled(Vector3(1.0, h, 1.0)), pos + center_offset)
			var porc_tf := Transform3D(b_rot.scaled(Vector3(1.0, h, 1.0)), pos + center_offset + Vector3(0.0, 0.0, 0.01))
			_mm_brass.multimesh.set_instance_transform(i, brass_tf)
			_mm_porcelain.multimesh.set_instance_transform(i, porc_tf)
			_mm_ghost.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), pos))


func _sync_gap_ghosts_only() -> void:
	if _mm_ghost == null:
		return
	var pulse: float = 0.55 + 0.45 * sin(_anim_time * 7.5)
	for i in range(_dominoes.size()):
		var d: Dictionary = _dominoes[i]
		if int(d["state"]) == DominoState.GAP:
			var pos: Vector3 = d["pos"]
			var h: float = float(d["height"])
			var tilt: float = float(d["base_tilt"])
			var ghost_basis := Basis(Vector3.BACK, tilt).scaled(Vector3(1.0 + 0.14 * pulse, h * (0.94 + 0.06 * pulse), 1.0))
			_mm_ghost.multimesh.set_instance_transform(i, Transform3D(ghost_basis, pos + Vector3(0.0, h * 0.5, 0.0)))
			var err_t: float = float(d["gap_error_flash"])
			if err_t > 0.0:
				d["gap_error_flash"] = maxf(0.0, err_t - get_physics_process_delta_time())
				_mm_ghost.multimesh.set_instance_color(i, Color(1.0, 0.28, 0.16, 0.96))
			else:
				_mm_ghost.multimesh.set_instance_color(i, Color(0.28, 0.96, 0.92, 0.42 + 0.36 * pulse))


# ── 3. 首牌发射器 / 双黄铜道闸 / 4 吨黑曜锚牌 ──

func _build_stage_props() -> void:
	# A) 中央朱红首牌发射器（StarterPedestal）
	_starter_visual = Node3D.new()
	_starter_visual.name = "StarterPedestal"
	_starter_visual.position = STARTER_POS
	domino_root.add_child(_starter_visual)

	_starter_mat = StandardMaterial3D.new()
	_starter_mat.albedo_color = Color(0.92, 0.28, 0.18)
	_starter_mat.emission_enabled = true
	_starter_mat.emission = Color(1.0, 0.48, 0.18)
	_starter_mat.emission_energy_multiplier = 1.6

	var starter_plate := MeshInstance3D.new()
	var spm := BoxMesh.new()
	spm.size = Vector3(1.5, 2.35, 0.65)
	starter_plate.mesh = spm
	starter_plate.position = Vector3(0.0, 1.18, -0.35)
	starter_plate.set_surface_override_material(0, _starter_mat)
	_starter_visual.add_child(starter_plate)

	var starter_lbl := Label3D.new()
	starter_lbl.text = "首牌\n(B+LB/砸)"
	starter_lbl.font_size = 30
	starter_lbl.pixel_size = 0.011
	starter_lbl.position = Vector3(0.0, 2.95, 0.25)
	starter_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	starter_lbl.no_depth_test = true
	starter_lbl.modulate = Color(1.0, 0.90, 0.36)
	starter_lbl.outline_size = 6
	starter_lbl.outline_modulate = Color(0.06, 0.06, 0.10)
	if _sys_font != null:
		starter_lbl.font = _sys_font
	_starter_visual.add_child(starter_lbl)

	# 两条金光导管：首牌发射器 → 上左 #0 与上右 #32
	_add_conduit_beam(Vector3(0.0, 2.2, -0.55), Vector3(-16.0, 11.4, -0.55), Color(0.96, 0.78, 0.26))
	_add_conduit_beam(Vector3(0.0, 2.2, -0.55), Vector3(16.0, 11.4, -0.55), Color(0.96, 0.78, 0.26))

	# B) 2 处中层黄铜道闸（D0 左 / D1 右，Y 敲钟 0 耗蓝实时切向！）
	_diverter_arrows.clear()
	_diverter_mats.clear()
	for idx in range(2):
		var gpos: Vector3 = DIVERTER_L_POS if idx == 0 else DIVERTER_R_POS
		var gate := Node3D.new()
		gate.name = "DiverterGate_%d" % idx
		gate.position = gpos
		domino_root.add_child(gate)

		var hub := MeshInstance3D.new()
		var hm := CylinderMesh.new()
		hm.top_radius = 0.65
		hm.bottom_radius = 0.75
		hm.height = 0.55
		hub.mesh = hm
		hub.rotation.x = PI * 0.5
		var hub_mat := StandardMaterial3D.new()
		hub_mat.albedo_color = Color(0.86, 0.66, 0.28)
		hub_mat.metallic = 0.80
		hub_mat.roughness = 0.28
		hub.set_surface_override_material(0, hub_mat)
		gate.add_child(hub)

		var arrow_pivot := Node3D.new()
		var amat := StandardMaterial3D.new()
		amat.albedo_color = Color(0.32, 0.96, 0.96)
		amat.emission_enabled = true
		amat.emission = Color(0.28, 0.92, 0.92)
		amat.emission_energy_multiplier = 2.4
		var shaft := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(1.6, 0.34, 0.32)
		shaft.mesh = sm
		shaft.position = Vector3(0.45, 0.0, 0.32)
		shaft.set_surface_override_material(0, amat)
		arrow_pivot.add_child(shaft)
		var tip := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.0
		tm.bottom_radius = 0.45
		tm.height = 0.72
		tip.mesh = tm
		tip.rotation.z = -PI * 0.5
		tip.position = Vector3(1.45, 0.0, 0.32)
		tip.set_surface_override_material(0, amat)
		arrow_pivot.add_child(tip)
		gate.add_child(arrow_pivot)
		_diverter_arrows.append(arrow_pivot)
		_diverter_mats.append(amat)

		var glbl := Label3D.new()
		glbl.text = "道闸(Y)"
		glbl.font_size = 28
		glbl.pixel_size = 0.011
		glbl.position = Vector3(0.0, 1.35, 0.45)
		glbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		glbl.no_depth_test = true
		glbl.modulate = Color(0.38, 0.96, 0.98)
		glbl.outline_size = 5
		glbl.outline_modulate = Color(0.04, 0.06, 0.10)
		if _sys_font != null:
			glbl.font = _sys_font
		gate.add_child(glbl)

	# 左右道闸高亮底轨指示（一眼看出当前骨牌洪流将汇入左/右半场！）
	_rail_glow_l = StandardMaterial3D.new()
	_rail_glow_l.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rail_glow_l.albedo_color = Color(0.32, 0.96, 0.98)
	_rail_glow_r = StandardMaterial3D.new()
	_rail_glow_r.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rail_glow_r.albedo_color = Color(0.28, 0.34, 0.42)
	_add_floor_rail(Vector3(-8.8, 0.06, 0.0), 8.8, _rail_glow_l)
	_add_floor_rail(Vector3(8.8, 0.06, 0.0), 8.8, _rail_glow_r)

	# C) 1 块 4 吨黑曜锚牌（悬于地面滑轨上方，汇入时高速下砸轰扁 Boss！）
	_anchor_node = Node3D.new()
	_anchor_node.name = "FourTonAnchor"
	_anchor_node.position = ANCHOR_HOME_POS
	domino_root.add_child(_anchor_node)

	var anchor_mat := StandardMaterial3D.new()
	anchor_mat.albedo_color = Color(0.14, 0.15, 0.20) # 黑曜锻铁
	anchor_mat.metallic = 0.82
	anchor_mat.roughness = 0.26

	var anchor_trim := StandardMaterial3D.new()
	anchor_trim.albedo_color = Color(0.95, 0.76, 0.28) # 熔金镶边
	anchor_trim.metallic = 0.85
	anchor_trim.roughness = 0.22
	anchor_trim.emission_enabled = true
	anchor_trim.emission = Color(0.98, 0.74, 0.20)
	anchor_trim.emission_energy_multiplier = 0.45

	var abody := MeshInstance3D.new()
	var abm := BoxMesh.new()
	abm.size = Vector3(3.1, 3.5, 1.5)
	abody.mesh = abm
	abody.position = Vector3(0.0, 1.75, 0.0)
	abody.set_surface_override_material(0, anchor_mat)
	_anchor_node.add_child(abody)

	var aborder := MeshInstance3D.new()
	var bdm := BoxMesh.new()
	bdm.size = Vector3(3.32, 0.44, 1.66)
	aborder.mesh = bdm
	aborder.position = Vector3(0.0, 0.35, 0.0)
	aborder.set_surface_override_material(0, anchor_trim)
	_anchor_node.add_child(aborder)

	var albl := Label3D.new()
	albl.text = "4t"
	albl.font_size = 64
	albl.pixel_size = 0.014
	albl.position = Vector3(0.0, 1.9, 0.84)
	albl.modulate = Color(1.0, 0.86, 0.30)
	albl.outline_size = 8
	albl.outline_modulate = Color(0.04, 0.05, 0.08)
	if _sys_font != null:
		albl.font = _sys_font
	_anchor_node.add_child(albl)


func _add_conduit_beam(from_p: Vector3, to_p: Vector3, color: Color) -> void:
	var diff: Vector3 = to_p - from_p
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(diff.length(), 0.14, 0.14)
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(color.r, color.g, color.b, 0.42)
	mesh.set_surface_override_material(0, mat)
	mesh.position = (from_p + to_p) * 0.5
	mesh.rotation.z = atan2(diff.y, diff.x)
	domino_root.add_child(mesh)


func _add_floor_rail(pos: Vector3, width: float, mat: StandardMaterial3D) -> void:
	var rail := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(width, 0.12, 1.6)
	rail.mesh = bm
	rail.position = pos
	rail.set_surface_override_material(0, mat)
	domino_root.add_child(rail)


# ── 4. 缺口补齐 / 道闸改向 / 连锁状态机 ──

func _apply_initial_gaps(indices: Array[int]) -> void:
	for d in _dominoes:
		d["state"] = DominoState.STANDING
		d["fall_angle"] = 0.0
		d["gap_error_flash"] = 0.0
	for gi in indices:
		if gi >= 0 and gi < _dominoes.size():
			_dominoes[gi]["state"] = DominoState.GAP


func _spawn_wave_gaps(count: int) -> void:
	# 先全部立正，再从可达位置抽样 4~6 处缺口（保证至少左右各 1 处）
	for d in _dominoes:
		d["state"] = DominoState.STANDING
		d["fall_angle"] = 0.0
		d["gap_error_flash"] = 0.0
	var chosen: Array[int] = []
	var guaranteed: Array[int] = [18, 28, 60, 70, 86]
	for g in guaranteed:
		if chosen.size() < count and not chosen.has(g):
			chosen.append(g)
	var extra_cursor: int = (_wave_round * 3) % EXTRA_GAP_POOL.size()
	while chosen.size() < count:
		var cand: int = EXTRA_GAP_POOL[extra_cursor % EXTRA_GAP_POOL.size()]
		extra_cursor += 1
		if not chosen.has(cand):
			chosen.append(cand)
	for gi in chosen:
		_dominoes[gi]["state"] = DominoState.GAP


func get_domino_count() -> int:
	return _dominoes.size()


func get_domino_state(idx: int) -> int:
	if idx < 0 or idx >= _dominoes.size():
		return -1
	return int(_dominoes[idx]["state"])


func set_domino_gap(idx: int, is_gap: bool) -> bool:
	if idx < 0 or idx >= _dominoes.size():
		return false
	_dominoes[idx]["state"] = DominoState.GAP if is_gap else DominoState.STANDING
	_dominoes[idx]["fall_angle"] = 0.0
	_dominoes[idx]["gap_error_flash"] = 0.0
	_sync_all_multimeshes()
	return true


func get_gap_indices() -> Array[int]:
	var out: Array[int] = []
	for i in range(_dominoes.size()):
		if int(_dominoes[i]["state"]) == DominoState.GAP:
			out.append(i)
	return out


func get_gap_count() -> int:
	return get_gap_indices().size()


func get_diverter_dir(gate_idx: int = 0) -> int:
	var idx: int = clampi(gate_idx, 0, diverter_dirs.size() - 1)
	return diverter_dirs[idx]


## 统一设置两处道闸方向（-1 左半场 / +1 右半场）
func set_diverters(dir: int) -> void:
	var clean: int = -1 if dir < 0 else 1
	diverter_dirs[0] = clean
	diverter_dirs[1] = clean
	_update_diverter_visuals()


func set_diverter_gate(gate_idx: int, dir: int) -> void:
	var idx: int = clampi(gate_idx, 0, diverter_dirs.size() - 1)
	diverter_dirs[idx] = -1 if dir < 0 else 1
	_update_diverter_visuals()


## Y 敲钟（0 耗蓝）实时切换两处黄铜道闸方向！
func toggle_diverters() -> int:
	var next_dir: int = 1 if diverter_dirs[0] < 0 else -1
	set_diverters(next_dir)
	diverter_switches_total += 1
	if audio_chime != null:
		audio_chime.play_flipper_snap()
	var msg: String = "道闸改向：→ 右半场！" if next_dir > 0 else "道闸改向：← 左半场！"
	_show_toast(msg, Color(0.38, 0.98, 0.94))
	return next_dir


func _on_player_chime_started() -> void:
	# 防同一帧内 Input.is_action_just_pressed 与边沿检测双重触发导致道闸来回闪切
	if _diverter_switch_cd > 0.0:
		return
	_diverter_switch_cd = 0.12
	toggle_diverters()


func _update_diverter_visuals() -> void:
	for i in range(_diverter_arrows.size()):
		var dir: int = diverter_dirs[i]
		# 左箭头朝向 -X（180°），右箭头朝向 +X（0°）
		_diverter_arrows[i].rotation.z = -0.35 if dir > 0 else (PI + 0.35)
		if _diverter_mats[i] != null:
			var col := Color(1.0, 0.72, 0.24) if dir > 0 else Color(0.32, 0.96, 0.98)
			_diverter_mats[i].albedo_color = col
			_diverter_mats[i].emission = col
	if _rail_glow_l != null and _rail_glow_r != null:
		var point_l: bool = diverter_dirs[0] < 0 or diverter_dirs[1] < 0
		var point_r: bool = diverter_dirs[0] > 0 or diverter_dirs[1] > 0
		_rail_glow_l.albedo_color = Color(0.32, 0.96, 0.98) if point_l else Color(0.24, 0.28, 0.36)
		_rail_glow_r.albedo_color = Color(1.0, 0.74, 0.24) if point_r else Color(0.24, 0.28, 0.36)


## 拍立指定下标缺口骨牌
func repair_gap_at(idx: int) -> bool:
	if idx < 0 or idx >= _dominoes.size():
		return false
	if int(_dominoes[idx]["state"]) != DominoState.GAP:
		return false
	_dominoes[idx]["state"] = DominoState.STANDING
	_dominoes[idx]["fall_angle"] = 0.0
	_dominoes[idx]["gap_error_flash"] = 0.0
	gaps_repaired_total += 1
	_spawn_spark_burst(_dominoes[idx]["pos"] + Vector3(0.0, 1.1, 0.25), Color(0.42, 0.98, 0.90), 8)
	_spawn_world_popup("+补齐", Color(0.46, 0.98, 0.92), _dominoes[idx]["pos"] + Vector3(0.0, 2.5, 0.4))
	if audio_chime != null:
		audio_chime.play_bumper_pentatonic(mini(9, gaps_repaired_total % 10))
	_sync_all_multimeshes()
	return true


## 拍立距世界坐标最近的一块缺口骨牌（供 X/J、D-60 吞弹、B 铁球复用）
func repair_nearest_gap(world_pos: Vector3, max_radius: float = 2.6) -> int:
	var best_idx: int = -1
	var best_dist: float = max_radius
	for i in range(_dominoes.size()):
		if int(_dominoes[i]["state"]) != DominoState.GAP:
			continue
		var center: Vector3 = _dominoes[i]["pos"] + Vector3(0.0, float(_dominoes[i]["height"]) * 0.5, 0.0)
		var d: float = Vector2(center.x - world_pos.x, center.y - world_pos.y).length()
		if d <= best_dist:
			best_dist = d
			best_idx = i
	if best_idx >= 0:
		repair_gap_at(best_idx)
	return best_idx


func repair_all_gaps() -> int:
	var repaired: int = 0
	for i in range(_dominoes.size()):
		if int(_dominoes[i]["state"]) == DominoState.GAP:
			_dominoes[i]["state"] = DominoState.STANDING
			_dominoes[i]["fall_angle"] = 0.0
			_dominoes[i]["gap_error_flash"] = 0.0
			repaired += 1
	gaps_repaired_total += repaired
	_sync_all_multimeshes()
	return repaired


## 引爆百连多米诺骨牌浪潮！（从首牌发射器同时点亮上左 #0 与上右 #32）
func trigger_domino_cascade(_source_label: String = "manual") -> bool:
	if cascade_active or _anchor_anim_active or boss.is_defeated:
		return false
	if _starter_hit_cd > 0.0:
		return false
	_starter_hit_cd = 0.35
	cascade_active = true
	cascade_broken_at = -1
	cascade_fallen_count = 0
	anchor_dropped = false
	anchor_last_hit_boss = false
	anchor_last_damage = 0
	segment_hits_this_wave = 0
	domino_reset_timer = 0.0
	_rising_anim_active = false
	_lower_wing_triggered = [false, false]
	_active_pulses.clear()
	_clear_conduit_pulses()
	total_cascades_launched += 1
	boss.cascade_panic_active = true

	# 从首牌发射器发射双束脉冲至上左 #0 与上右 #32
	_spawn_conduit_pulse(STARTER_POS + Vector3(0.0, 2.0, 0.2), _dominoes[0]["pos"] + Vector3(0.0, 1.0, 0.2), 0.14, 0)
	_spawn_conduit_pulse(STARTER_POS + Vector3(0.0, 2.0, 0.2), _dominoes[32]["pos"] + Vector3(0.0, 1.0, 0.2), 0.14, 32)
	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()
	_on_camera_shake(0.32, 0.22)
	_show_toast("啪咔咔咔——！百连骨牌浪潮启动！", Color(1.0, 0.90, 0.34))
	return true


func _enqueue_domino_fall(idx: int) -> void:
	if idx < 0 or idx >= _dominoes.size():
		return
	var d: Dictionary = _dominoes[idx]
	var st: int = int(d["state"])
	if st == DominoState.GAP:
		# 精准断链停在缺口处！红闪 + 弹窗提示补牌！
		cascade_broken_at = idx
		d["gap_error_flash"] = 2.4
		_spawn_world_popup("缺口断链！用 X/J 拍立", Color(1.0, 0.38, 0.22), d["pos"] + Vector3(0.0, 2.6, 0.5))
		_spawn_spark_burst(d["pos"] + Vector3(0.0, 1.1, 0.3), Color(1.0, 0.34, 0.20), 10)
		_show_toast("骨牌链断在第 %d 块缺口处！用 X/J 拍立补齐！" % (idx + 1), Color(1.0, 0.44, 0.26))
		if audio_chime != null:
			audio_chime.play_guard_break_clack()
		return
	if st != DominoState.STANDING:
		return
	d["state"] = DominoState.FALLING
	cascade_fallen_count += 1
	_play_domino_clack(int(d["chain_step"]))
	_active_pulses.append({"idx": idx, "timer": STEP_DELAY})
	_check_domino_segment_hit_boss(d)


func _tick_cascade(delta: float) -> void:
	# 更新倒落动画角度（独立平滑旋转，100% 确定性不卡模）
	for d in _dominoes:
		if int(d["state"]) == DominoState.FALLING:
			var ang: float = float(d["fall_angle"]) + delta * 11.5
			if ang >= 1.24:
				d["fall_angle"] = 1.24
				d["state"] = DominoState.DOWN
			else:
				d["fall_angle"] = ang

	if not cascade_active:
		return

	var i: int = _active_pulses.size() - 1
	while i >= 0:
		var pulse: Dictionary = _active_pulses[i]
		pulse["timer"] = float(pulse["timer"]) - delta
		if float(pulse["timer"]) <= 0.0:
			var cur_idx: int = int(pulse["idx"])
			_active_pulses.remove_at(i)
			_advance_from_domino(cur_idx)
		else:
			_active_pulses[i] = pulse
		i -= 1

	# 所有脉冲与导流球都跑完且未触发锚牌（通常说明断在缺口）→ 启动 4.5s 自动重立！
	if _active_pulses.is_empty() and _conduit_pulses.is_empty() and not _anchor_anim_active and domino_reset_timer <= 0.0:
		if anchor_dropped or cascade_broken_at >= 0:
			domino_reset_timer = AUTO_RESET_DELAY
			boss.cascade_panic_active = false
			cascade_active = false


func _advance_from_domino(cur_idx: int) -> void:
	# 1. 上左翼终点 #31 → 实时读取左道闸 D0 方向决定导向哪条底层轨！
	if cur_idx == 31:
		var dir0: int = diverter_dirs[0]
		var target_idx: int = 64 if dir0 < 0 else 80
		_spawn_conduit_pulse(_dominoes[31]["pos"] + Vector3(0.0, 1.0, 0.2), _dominoes[target_idx]["pos"] + Vector3(0.0, 1.0, 0.2), CROSS_CHUTE_DELAY, target_idx)
		return
	# 2. 上右翼终点 #63 → 实时读取右道闸 D1 方向决定导向哪条底层轨！
	if cur_idx == 63:
		var dir1: int = diverter_dirs[1]
		var target_idx: int = 64 if dir1 < 0 else 80
		_spawn_conduit_pulse(_dominoes[63]["pos"] + Vector3(0.0, 1.0, 0.2), _dominoes[target_idx]["pos"] + Vector3(0.0, 1.0, 0.2), CROSS_CHUTE_DELAY, target_idx)
		return
	# 3. 下左攻击轨终点 #79 → 轰击左半场 4 吨锚牌！
	if cur_idx == 79:
		_trigger_anchor_slam(-1)
		return
	# 4. 下右攻击轨终点 #95 → 轰击右半场 4 吨锚牌！
	if cur_idx == 95:
		_trigger_anchor_slam(1)
		return

	var next_list: Array = _dominoes[cur_idx]["next"]
	for nxt in next_list:
		_enqueue_domino_fall(int(nxt))


func _spawn_conduit_pulse(from_p: Vector3, to_p: Vector3, dur: float, target_idx: int) -> void:
	var ball := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.34
	sph.height = 0.68
	ball.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.90, 0.28)
	ball.set_surface_override_material(0, mat)
	ball.position = from_p
	domino_root.add_child(ball)
	_conduit_pulses.append({
		"from": from_p,
		"to": to_p,
		"t": 0.0,
		"dur": dur,
		"target_idx": target_idx,
		"mesh": ball,
	})


func _tick_conduit_pulses(delta: float) -> void:
	var i: int = _conduit_pulses.size() - 1
	while i >= 0:
		var cp: Dictionary = _conduit_pulses[i]
		cp["t"] = float(cp["t"]) + delta
		var ratio: float = clampf(float(cp["t"]) / maxf(0.01, float(cp["dur"])), 0.0, 1.0)
		var mesh := cp["mesh"] as MeshInstance3D
		if mesh != null and is_instance_valid(mesh):
			var arc_y: float = sin(ratio * PI) * 1.4
			mesh.position = (cp["from"] as Vector3).lerp(cp["to"] as Vector3, ratio) + Vector3(0.0, arc_y, 0.0)
		if ratio >= 1.0:
			var target_idx: int = int(cp["target_idx"])
			if mesh != null and is_instance_valid(mesh):
				mesh.queue_free()
			_conduit_pulses.remove_at(i)
			# 下层轨若已被另一翼提前触发，只炸一团金火花增压，不重复起链！
			if target_idx == 64:
				if not _lower_wing_triggered[0]:
					_lower_wing_triggered[0] = true
					_enqueue_domino_fall(64)
				else:
					_spawn_spark_burst(_dominoes[64]["pos"] + Vector3(0.0, 1.2, 0.3), Color(1.0, 0.92, 0.34), 8)
			elif target_idx == 80:
				if not _lower_wing_triggered[1]:
					_lower_wing_triggered[1] = true
					_enqueue_domino_fall(80)
				else:
					_spawn_spark_burst(_dominoes[80]["pos"] + Vector3(0.0, 1.2, 0.3), Color(1.0, 0.92, 0.34), 8)
			else:
				_enqueue_domino_fall(target_idx)
		else:
			_conduit_pulses[i] = cp
		i -= 1


func _clear_conduit_pulses() -> void:
	for cp in _conduit_pulses:
		var m := cp.get("mesh") as Node
		if m != null and is_instance_valid(m):
			m.queue_free()
	_conduit_pulses.clear()


func _check_domino_segment_hit_boss(d: Dictionary) -> void:
	if boss == null or boss.is_defeated or segment_hits_this_wave >= SEGMENT_CHIP_CAP or _segment_hit_cd > 0.0:
		return
	var dpos: Vector3 = d["pos"]
	if dpos.y > 2.4:
		return
	if absf(dpos.x - boss.global_position.x) <= 1.8:
		segment_hits_this_wave += 1
		_segment_hit_cd = 0.25
		boss.take_damage(SEGMENT_CHIP_DAMAGE, Vector3(float(d["fall_dir"]), 0.0, 0.0), false, true, &"domino_segment")
		_spawn_spark_burst(boss.global_position + Vector3(0.0, 1.4, 0.35), Color(1.0, 0.86, 0.28), 8)


# ── 5. 4 吨黑曜锚牌下砸结算 ──

func _trigger_anchor_slam(side: int) -> void:
	if _anchor_anim_active or anchor_dropped:
		return
	anchor_dropped = true
	anchor_last_side = side
	_anchor_target_side = side
	_anchor_anim_active = true
	_anchor_anim_phase = 0
	_anchor_anim_timer = 0.24
	# 若 Boss 恰好在该半场，锚牌沿着顶轨精准对准他砸下！
	var boss_in_side: bool = (side < 0 and boss.global_position.x <= 1.0) or (side > 0 and boss.global_position.x >= -1.0)
	if boss_in_side:
		_anchor_target_x = clampf(boss.global_position.x, -12.0 if side < 0 else 3.2, -3.2 if side < 0 else 12.0)
	else:
		_anchor_target_x = -6.8 if side < 0 else 6.8


func _tick_anchor_animation(delta: float) -> void:
	if not _anchor_anim_active or _anchor_node == null:
		return
	_anchor_anim_timer -= delta
	match _anchor_anim_phase:
		0: # 滑向目标半场上方
			_anchor_node.position.x = lerpf(_anchor_node.position.x, _anchor_target_x, minf(1.0, delta * 14.0))
			_anchor_node.position.y = lerpf(_anchor_node.position.y, 6.2, minf(1.0, delta * 10.0))
			if _anchor_anim_timer <= 0.0:
				_anchor_node.position.x = _anchor_target_x
				_anchor_anim_phase = 1
				_anchor_anim_timer = 0.18
		1: # 4 吨重砸落地！
			var frac: float = clampf(1.0 - _anchor_anim_timer / 0.18, 0.0, 1.0)
			_anchor_node.position.y = lerpf(6.2, 0.0, frac * frac)
			if _anchor_anim_timer <= 0.0:
				_anchor_node.position.y = 0.0
				_resolve_anchor_impact()
				_anchor_anim_phase = 2
				_anchor_anim_timer = 1.15
		2: # 压在地板/Boss 身上一瞬余震
			if _anchor_anim_timer <= 0.0:
				_anchor_anim_phase = 3
				_anchor_anim_timer = 0.55
		3: # 吊回中央上方待命
			_anchor_node.position = _anchor_node.position.lerp(ANCHOR_HOME_POS, minf(1.0, delta * 6.5))
			if _anchor_anim_timer <= 0.0:
				_anchor_node.position = ANCHOR_HOME_POS
				_anchor_anim_active = false
				cascade_active = false
				boss.cascade_panic_active = false
				domino_reset_timer = AUTO_RESET_DELAY


func _resolve_anchor_impact() -> void:
	_spawn_spark_burst(Vector3(_anchor_target_x, 0.5, 0.5), Color(1.0, 0.88, 0.28), 22)
	_on_camera_shake(0.58, 0.36)
	if audio_chime != null:
		audio_chime.play_heavy_clash_boom()
		audio_chime.play_jackpot_chime()

	# D-06：若玩家正巧站在锚牌底下，零伤害温柔弹起方便立刻接 X/J 连斩！
	if player != null and absf(player.global_position.x - _anchor_target_x) <= 2.4 and player.global_position.y <= 3.6:
		player.velocity.y = maxf(player.velocity.y, 11.2)

	var hit_boss: bool = false
	if boss != null and not boss.is_defeated:
		var in_half: bool = (_anchor_target_side < 0 and boss.global_position.x <= 1.0) or (_anchor_target_side > 0 and boss.global_position.x >= -1.0)
		if in_half:
			hit_boss = boss.apply_anchor_slam(ANCHOR_DAMAGE, ANCHOR_STUN_SEC)
	anchor_last_hit_boss = hit_boss
	anchor_last_damage = ANCHOR_DAMAGE if hit_boss else 0
	if not hit_boss:
		_spawn_world_popup("砸偏啦！敲 Y 改向", Color(0.96, 0.84, 0.42), Vector3(_anchor_target_x, 4.2, 0.5))
		_show_toast("4 吨锚牌砸空啦！下次敲 Y 把道闸改向 Boss 所在半场（无惩罚，4.5s 自动重立！）", Color(0.96, 0.86, 0.44))


# ── 6. 倒完 4.5s 自动“哗啦”整齐重立 ──

func _tick_auto_reset(delta: float) -> void:
	if _rising_anim_active:
		_rising_anim_timer -= delta
		var t: float = clampf(1.0 - _rising_anim_timer / 0.45, 0.0, 1.0)
		for d in _dominoes:
			if int(d["state"]) == DominoState.RESETTING:
				d["fall_angle"] = lerpf(1.24, 0.0, t)
		if _rising_anim_timer <= 0.0:
			_rising_anim_active = false
			if not boss.is_defeated:
				_wave_round += 1
				_spawn_wave_gaps(5)
				_sync_all_multimeshes()
				_show_toast("哗啦——！96 块骨牌整齐重立！补齐新缺口准备下一波！", Color(0.56, 0.96, 0.90))
			else:
				for d in _dominoes:
					d["state"] = DominoState.STANDING
					d["fall_angle"] = 0.0
				_sync_all_multimeshes()
		return

	if domino_reset_timer > 0.0:
		domino_reset_timer = maxf(0.0, domino_reset_timer - delta)
		if domino_reset_timer <= 0.0 and not boss.is_defeated:
			_begin_domino_rise_reset()


func _begin_domino_rise_reset() -> void:
	_rising_anim_active = true
	_rising_anim_timer = 0.45
	cascade_broken_at = -1
	anchor_dropped = false
	for d in _dominoes:
		if int(d["state"]) == DominoState.DOWN or int(d["state"]) == DominoState.FALLING:
			d["state"] = DominoState.RESETTING


func force_reset_dominos(spawn_gaps: bool = true) -> void:
	cascade_active = false
	cascade_broken_at = -1
	cascade_fallen_count = 0
	anchor_dropped = false
	anchor_last_side = 0
	anchor_last_hit_boss = false
	anchor_last_damage = 0
	segment_hits_this_wave = 0
	domino_reset_timer = 0.0
	_rising_anim_active = false
	_anchor_anim_active = false
	_lower_wing_triggered = [false, false]
	_active_pulses.clear()
	_clear_conduit_pulses()
	if _anchor_node != null:
		_anchor_node.position = ANCHOR_HOME_POS
	if spawn_gaps:
		_apply_initial_gaps(DEFAULT_GAP_INDICES)
	else:
		for d in _dominoes:
			d["state"] = DominoState.STANDING
			d["fall_angle"] = 0.0
			d["gap_error_flash"] = 0.0
	_sync_all_multimeshes()


# ── 7. 玩家 X/J 拍立补牌 / B 铁球砸首牌 / D-60 吞弹补远端缺口 ──

func _check_player_whip_interactions() -> void:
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

	# 1. X/J 挥鞭拍立缺口骨牌！
	var fixed_idx: int = repair_nearest_gap(whip_center, 2.75)
	if fixed_idx >= 0:
		player._refill_normal_energy(8.0)

	# 2. 若已补齐全部缺口，X/J 挥打中央首牌发射器亦可顺手推倒！
	if absf(whip_center.x - STARTER_POS.x) <= 1.85 and absf(whip_center.y - 1.2) <= 1.85:
		if get_gap_count() == 0:
			trigger_domino_cascade("whip")
		else:
			_show_toast("还差 %d 处青金缺口（用 X/J 拍立）！强行 B 铁球砸会断在缺口处" % get_gap_count(), Color(1.0, 0.78, 0.30))


func _check_player_iron_ball_interactions() -> void:
	if player == null:
		return
	var is_iron: bool = player.current_state == EevoPlayer.MoveState.IRON_BALL or player.current_state == EevoPlayer.MoveState.IRON_JET
	if not is_iron or player.velocity.length() < 4.5:
		return
	# 黑铁球滚过缺口也能顺手扶立骨牌！
	repair_nearest_gap(player.global_position, 1.8)
	# 黑铁球重砸中央首牌发射器 → 直接引爆百连倒！
	if absf(player.global_position.x - STARTER_POS.x) <= 1.45 and player.global_position.y <= 2.7:
		trigger_domino_cascade("iron_ball")


func _check_reflected_projectiles() -> void:
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		var proj := node as EnemyProjectile
		if proj == null or not is_instance_valid(proj) or not proj.is_player_reflected:
			continue
		# D-60 吞弹反吐飞过缺口 → 远程补齐！
		var fixed_idx: int = repair_nearest_gap(proj.global_position, 1.85)
		if fixed_idx >= 0:
			proj.queue_free()
			continue
		# 命中中央首牌发射器 → 远程引爆百连倒！
		if absf(proj.global_position.x - STARTER_POS.x) <= 1.35 and proj.global_position.y <= 2.6:
			trigger_domino_cascade("swallow_shot")
			proj.queue_free()


func _on_boss_knock_dominos(impact_x: float, count: int) -> void:
	if get_gap_count() >= MAX_GAPS:
		return
	var candidates: Array[int] = []
	for i in range(64, TOTAL_DOMINOES):
		if int(_dominoes[i]["state"]) == DominoState.STANDING:
			candidates.append(i)
	candidates.sort_custom(func(a: int, b: int) -> bool:
		var da: float = absf(_dominoes[a]["pos"].x - impact_x)
		var db: float = absf(_dominoes[b]["pos"].x - impact_x)
		return da < db
	)
	var knocked: int = 0
	for ci in candidates:
		if knocked >= count or get_gap_count() >= MAX_GAPS:
			break
		_dominoes[ci]["state"] = DominoState.GAP
		_dominoes[ci]["fall_angle"] = 0.0
		_spawn_spark_burst(_dominoes[ci]["pos"] + Vector3(0.0, 1.1, 0.35), Color(1.0, 0.56, 0.22), 8)
		knocked += 1
	if knocked > 0:
		_sync_all_multimeshes()
		_show_toast("工头砸塌了 %d 块骨牌！快用 X/J 拍立补齐！" % knocked, Color(1.0, 0.62, 0.26))


func _on_boss_hit_starter() -> void:
	trigger_domino_cascade("boss_heavy_parry")


# ── 8. 单向栈桥 / 氛围齿轮 / 五音木块音库 ──

func _build_oneway_platforms() -> void:
	if oneway_root == null:
		return
	_oneway_bodies.clear()
	var deck_mat := StandardMaterial3D.new()
	deck_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	deck_mat.albedo_color = Color(0.56, 0.44, 0.26, 0.80)
	deck_mat.metallic = 0.55
	deck_mat.roughness = 0.40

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
			"half_w": sz.x * 0.5,
			"cx": pos.x,
		})


func _update_oneway_platforms() -> void:
	if player == null:
		return
	var foot_y: float = player.global_position.y - 0.56
	var drop_through: bool = Input.is_action_pressed(&"move_down") and Input.is_action_just_pressed(&"jump_glide")
	for info in _oneway_bodies:
		var col := info["col"] as CollisionShape3D
		var top_y: float = float(info["top_y"])
		var allow_solid: bool = (foot_y >= top_y - 0.16) and (player.velocity.y <= 0.8) and not drop_through
		if col != null:
			col.disabled = not allow_solid


func _build_hall_decor() -> void:
	if decor_root == null:
		return
	# 巨大鎏金背景拱环与缓慢旋转的钟表齿轮，呈现温暖阳光长廊纵深！
	var brass_bg := StandardMaterial3D.new()
	brass_bg.albedo_color = Color(0.56, 0.42, 0.22)
	brass_bg.metallic = 0.70
	brass_bg.roughness = 0.42

	var sunbeam_mat := StandardMaterial3D.new()
	sunbeam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sunbeam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sunbeam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sunbeam_mat.albedo_color = Color(1.0, 0.88, 0.56, 0.10)

	for sx in [-10.0, 0.0, 10.0]:
		var beam := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(3.2, 22.0, 0.1)
		beam.mesh = bm
		beam.position = Vector3(sx, 10.5, -3.5)
		beam.rotation.z = -0.18
		beam.set_surface_override_material(0, sunbeam_mat)
		decor_root.add_child(beam)

	_gear_nodes.clear()
	_gear_speeds.clear()
	var gear_specs: Array[Dictionary] = [
		{"pos": Vector3(-12.0, 14.5, -4.6), "r": 3.4, "spd": 0.18},
		{"pos": Vector3(0.0, 13.8, -5.2), "r": 5.0, "spd": -0.12},
		{"pos": Vector3(12.0, 14.5, -4.6), "r": 3.4, "spd": 0.20},
	]
	for gs in gear_specs:
		var pivot := Node3D.new()
		pivot.position = gs["pos"]
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		var r: float = float(gs["r"])
		tm.inner_radius = r * 0.86
		tm.outer_radius = r
		tm.rings = 32
		tm.ring_segments = 8
		ring.mesh = tm
		ring.rotation.x = PI * 0.5
		ring.set_surface_override_material(0, brass_bg)
		pivot.add_child(ring)
		for spoke in range(6):
			var bar := MeshInstance3D.new()
			var bbm := BoxMesh.new()
			bbm.size = Vector3(r * 1.9, 0.22, 0.18)
			bar.mesh = bbm
			bar.rotation.z = float(spoke) * (PI / 6.0)
			bar.set_surface_override_material(0, brass_bg)
			pivot.add_child(bar)
		decor_root.add_child(pivot)
		_gear_nodes.append(pivot)
		_gear_speeds.append(float(gs["spd"]))


func _update_hall_decor(delta: float) -> void:
	for i in range(_gear_nodes.size()):
		_gear_nodes[i].rotation.z += _gear_speeds[i] * delta


func _update_starter_visual() -> void:
	if _starter_mat == null:
		return
	var ready_clean: bool = get_gap_count() == 0
	var pulse: float = 0.5 + 0.5 * sin(_anim_time * (8.0 if ready_clean else 3.0))
	if ready_clean:
		_starter_mat.albedo_color = Color(1.0, 0.86, 0.24)
		_starter_mat.emission = Color(1.0, 0.78, 0.18)
		_starter_mat.emission_energy_multiplier = 2.6 + pulse * 1.4
	else:
		_starter_mat.albedo_color = Color(0.88, 0.26, 0.18)
		_starter_mat.emission = Color(1.0, 0.40, 0.18)
		_starter_mat.emission_energy_multiplier = 1.0 + pulse * 0.6


func _build_domino_sound_bank() -> void:
	_domino_wavs.clear()
	_domino_players.clear()
	const FREQS: Array[float] = [
		261.63, 293.66, 329.63, 392.00, 440.00,
		523.25, 587.33, 659.25, 783.99, 880.00,
		1046.50, 1174.66, 1318.51, 1567.98, 1760.00, 2093.00,
	]
	const SAMPLE_RATE: int = 22050
	const NUM_SAMPLES: int = 1450 # ~0.065s 清脆短木块声
	for f in FREQS:
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = SAMPLE_RATE
		wav.stereo = false
		var buf := PackedByteArray()
		buf.resize(NUM_SAMPLES * 2)
		for s in range(NUM_SAMPLES):
			var t: float = float(s) / float(SAMPLE_RATE)
			var env: float = minf(1.0, t / 0.002) * exp(-t * 52.0)
			# 基音 + 木块脆泛音，模拟“啪咔咔咔！”
			var val: float = (sin(TAU * f * t) * 0.72 + sin(TAU * f * 2.75 * t) * 0.28) * env * 0.55
			var iv: int = clampi(int(val * 32767.0), -32767, 32767)
			buf.encode_s16(s * 2, iv)
		wav.data = buf
		_domino_wavs.append(wav)
	for _p in range(6):
		var ap := AudioStreamPlayer.new()
		ap.volume_db = -7.0
		add_child(ap)
		_domino_players.append(ap)


func _play_domino_clack(chain_step: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _domino_wavs.is_empty() or _domino_players.is_empty():
		return
	var idx: int = clampi(int(floorf(float(chain_step) / 3.0)), 0, _domino_wavs.size() - 1)
	var ap: AudioStreamPlayer = _domino_players[_domino_player_cursor % _domino_players.size()]
	_domino_player_cursor += 1
	ap.stream = _domino_wavs[idx]
	ap.play()


# ── 9. 重打 / D-72 高位退门脱战 / 镜头与粒子 ──

func full_retry_reset() -> void:
	Engine.time_scale = 1.0
	_hitstop_active = false
	_clear_projectiles()
	_wave_round = 0
	boss.force_retry_reset()
	player.reset_for_playground(Vector3(-11.0, 0.85, 0.0))
	player.respawn_position = Vector3(-11.0, 0.85, 0.0)
	set_diverters(-1)
	force_reset_dominos(true)
	_prev_player_attack_cd = 0.0
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("已重打！千骨牌督工 84/84 HP · 96 块骨牌就位！", Color(1.0, 0.88, 0.36))


func escape_reset() -> void:
	Engine.time_scale = 1.0
	_hitstop_active = false
	_clear_projectiles()
	if not boss.permanently_defeated:
		boss.reset_on_escape()
		force_reset_dominos(true)
		_show_toast("已从 D-72 高位退门脱战，督工恢复 84/84 HP", Color(0.76, 0.92, 0.98))
	else:
		_show_toast("已退回起点！已击败的千骨牌督工不会复活", Color(0.62, 0.98, 0.76))
	player.reset_for_playground(Vector3(-11.0, 0.85, 0.0))
	_refresh_player_hud()
	_refresh_boss_hud()


func _on_escape_zone_entered(body: Node3D) -> void:
	if body.is_in_group(&"player"):
		_show_toast("抵达 D-72 高位退门！按 T 键安全脱战", Color(0.42, 0.96, 1.0))


func _clear_projectiles() -> void:
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		node.queue_free()


func _update_camera(delta: float) -> void:
	var want_panorama: bool = cascade_active or _anchor_anim_active or _rising_anim_active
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

	var focus_x: float = lerpf(player.global_position.x, boss.global_position.x, 0.32)
	var focus_y: float = lerpf(player.global_position.y + 4.8, 7.6, 0.45)
	var bx: float = 0.0 if half_w >= (HALL_OUTER_MAX_X - HALL_OUTER_MIN_X) * 0.5 else clampf(focus_x, HALL_OUTER_MIN_X + half_w, HALL_OUTER_MAX_X - half_w)
	var by: float = 10.0 if half_h >= (HALL_OUTER_MAX_Y - HALL_OUTER_MIN_Y) * 0.5 else clampf(focus_y, HALL_OUTER_MIN_Y + half_h, HALL_OUTER_MAX_Y - half_h)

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
		domino_root.add_child(sp)
		sp.global_position = pos
		var vel := Vector3(randf_range(-4.5, 4.5), randf_range(1.2, 6.5), randf_range(-0.6, 0.6))
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(sp, "global_position", pos + vel * 0.36, 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(sp, "scale", Vector3.ZERO, 0.36)
		tw.chain().tween_callback(sp.queue_free)


func _spawn_world_popup(text: String, color: Color, pos: Vector3) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 38
	lbl.pixel_size = 0.011
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.modulate = color
	lbl.outline_size = 7
	lbl.outline_modulate = Color(0.04, 0.06, 0.10, 0.95)
	if _sys_font != null:
		lbl.font = _sys_font
	lbl.top_level = true
	domino_root.add_child(lbl)
	lbl.global_position = pos
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", pos.y + 1.1, 0.95)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.95).set_delay(0.35)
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
	if not player.has_swallowed_projectile:
		Engine.time_scale = 1.0


func _on_respawn_flash() -> void:
	if flash_overlay == null:
		return
	var tw := create_tween()
	flash_overlay.color = Color(0.92, 0.96, 1.0, 0.0)
	tw.tween_property(flash_overlay, "color:a", 0.72, 0.14)
	tw.tween_property(flash_overlay, "color:a", 0.0, 0.24)


# ── 10. HUD 刷新 ──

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
		boss_phase_label.text = "✓ 准许倒完啦"
		boss_phase_label.add_theme_color_override("font_color", Color(0.56, 0.98, 0.74))
	elif boss.phase == 2:
		boss_phase_label.text = "P2 · 狂暴督工"
		boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.22))
	else:
		boss_phase_label.text = "P1 · 严禁碰倒"
		boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.34))


func _refresh_domino_hud() -> void:
	if domino_stat_label != null:
		domino_stat_label.text = "骨牌 %d 块 + 4t 锚" % _dominoes.size()
	if gap_stat_label != null:
		var gc: int = get_gap_count()
		if gc == 0:
			gap_stat_label.text = "缺口 0（可引爆!）"
			gap_stat_label.add_theme_color_override("font_color", Color(0.46, 0.98, 0.78))
		else:
			gap_stat_label.text = "缺口 %d（X/J 拍立）" % gc
			gap_stat_label.add_theme_color_override("font_color", Color(0.32, 0.96, 0.98))
	if diverter_stat_label != null:
		diverter_stat_label.text = "道闸 → 右半场 (Y)" if diverter_dirs[0] > 0 else "道闸 ← 左半场 (Y)"


func _on_boss_hp_changed(_hp: int, _max_hp: int, _phase: int) -> void:
	_refresh_boss_hud()


func _on_boss_phase_changed(_new_phase: int) -> void:
	_refresh_boss_hud()


func _on_boss_defeated() -> void:
	cascade_active = false
	domino_reset_timer = 0.0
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
