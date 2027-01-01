extends Node3D

## #1 Boss「赤铜弹球试航大厅」（F6）总控脚本
## 严格保留 F5 原版不动，方便玩家 F5 vs F6 直接对比手感！
##
## 升级完整机关清单（全部实装真实物理碰撞/反弹，零假板！）：
## 1. 5 颗赤铜圆蘑菇撞柱（上弧 3 + 中腰 2，r=0.92m）：双向全弹，每球独立 0.15s 冷却，五声音阶爬升，1 HP / 狂热 2 HP，+10 蓝，防水平死弹，单波上限 12
## 2. 4 块斜角导流板（StaticBody3D + 亮柿子橙包边，视觉/碰撞一致）：顶角 ±45° 折射向金钟，下侧 ∓30° 漏斗导向拨板
## 3. 2 块中低三角弹射板 Slingshots（(-7.2, 3.8) / (7.2, 3.8)，1:1 ConvexPolygonShape3D 棱柱）：斜面向厅心弹射 24 m/s + 短震闪光 + +6 蓝 + Boss 1 伤
## 4. 2 块左右侧墙青瓷「只弹玩家」回蓝弹簧板（(±11.82, 5.8)）：Boss 忽略，玩家碰上 24 m/s 弹回中场 + 瞬回 +30 蓝
## 5. 2 组高处锻铁「只弹 Boss」破甲灯靶（(±9.2, 8.9)）：玩家直接穿过，Boss 砸亮灯 + 2 HP (狂热 3 HP)，2 盏全亮升倍金钟 (14 HP / 8.0s 狂热) 并重置灯靶
## 6. 2 块 Y 键底槽黄铜拨板 + 底中软弹簧垫 + 顶棚 JACKPOT 金钟 + G+E 分层工业大厅（巨型旋转古铜齿轮/纵钢桁架/暖阳体积光片/流动导向虚线灯带）

const CAM_BASE_POS := Vector3(0.0, 6.4, 21.5)
const CAM_FOLLOW_MAX: float = 0.6

# 1. 5 颗赤铜圆蘑菇撞柱（上弧 3 + 中腰 2）
const BUMPER_POSITIONS: Array[Vector3] = [
	Vector3(-5.6, 8.2, 0.0),
	Vector3(0.0, 7.6, 0.0),
	Vector3(5.6, 8.2, 0.0),
	Vector3(-3.2, 5.2, 0.0),
	Vector3(3.2, 5.2, 0.0),
]
const BUMPER_RADIUS: float = 0.92
const BUMPER_COOLDOWN: float = 0.15
const BUMPER_WAVE_HIT_CAP: int = 12

# 2. 4 块斜角导流板碰撞参数（与 .tscn 中 4 个 StaticBody3D 1:1 严格对齐！）
const DEFLECTOR_SPECS: Array[Dictionary] = [
	{
		"center": Vector3(-11.507, 12.307, 0.0),
		"normal": Vector3(0.707107, -0.707107, 0.0),
		"tangent": Vector3(0.707107, 0.707107, 0.0),
		"half_len": 1.80,
		"half_thick": 1.00,
	},
	{
		"center": Vector3(11.507, 12.307, 0.0),
		"normal": Vector3(-0.707107, -0.707107, 0.0),
		"tangent": Vector3(0.707107, -0.707107, 0.0),
		"half_len": 1.80,
		"half_thick": 1.00,
	},
	{
		"center": Vector3(-11.05, 1.22, 0.0),
		"normal": Vector3(0.500000, 0.866025, 0.0),
		"tangent": Vector3(0.866025, -0.500000, 0.0),
		"half_len": 1.75,
		"half_thick": 0.90,
	},
	{
		"center": Vector3(11.05, 1.22, 0.0),
		"normal": Vector3(-0.500000, 0.866025, 0.0),
		"tangent": Vector3(0.866025, 0.500000, 0.0),
		"half_len": 1.75,
		"half_thick": 0.90,
	},
]

# 3. 2 块中低三角弹射板 Slingshots（斜面向厅心弹射 23~25 m/s）
const SLINGSHOT_POSITIONS: Array[Vector3] = [
	Vector3(-7.2, 3.8, 0.0),
	Vector3(7.2, 3.8, 0.0),
]
const SLINGSHOT_COOLDOWN: float = 0.18
const SLINGSHOT_ENERGY_GAIN: float = 6.0

# 4. 2 块左右青瓷「只弹玩家」回蓝弹簧板
const PLAYER_SPRING_POSITIONS: Array[Vector3] = [
	Vector3(-11.82, 5.8, 0.0),
	Vector3(11.82, 5.8, 0.0),
]
const PLAYER_SPRING_HALF_SIZE := Vector2(0.45, 1.45)
const PLAYER_SPRING_SPEED: float = 24.0
const PLAYER_SPRING_ENERGY: float = 30.0
const PLAYER_SPRING_COOLDOWN: float = 0.22

# 5. 2 组高处锻铁「只弹 Boss」破甲灯靶（双亮升倍金钟 14 HP / 8.0s 狂热！）
const BOSS_TARGET_POSITIONS: Array[Vector3] = [
	Vector3(-9.2, 8.9, 0.0),
	Vector3(9.2, 8.9, 0.0),
]
const BOSS_TARGET_RADIUS: float = 0.92
const BOSS_TARGET_COOLDOWN: float = 0.35
const BOSS_TARGET_DAMAGE: int = 2
const BOSS_TARGET_FEVER_DAMAGE: int = 3

# 6. 底槽黄铜拨板、底中软弹簧垫、顶棚 JACKPOT 金钟
const FLIPPER_L_POS := Vector3(-3.6, 1.35, 0.0)
const FLIPPER_R_POS := Vector3(3.6, 1.35, 0.0)
const FLIPPER_HALF_SPAN := Vector2(1.55, 0.85)
const FLIPPER_ACTIVE_WINDOW: float = 0.25
const FLIPPER_AUTO_RESCUE_TIME: float = 0.35
const FLIPPER_SHOT_SPEED: float = 28.0
const FLIPPER_AUTO_SPEED: float = 18.0

const SPRING_PAD_POS := Vector3(0.0, 0.28, 0.0)
const SPRING_PAD_HALF_W: float = 2.1

const JACKPOT_POS := Vector3(0.0, 10.7, 0.0)
const JACKPOT_RADIUS: float = 1.48
const JACKPOT_COOLDOWN: float = 4.0
const JACKPOT_DAMAGE_BASE: int = 10
const JACKPOT_DAMAGE_BOOSTED: int = 14
const JACKPOT_HITSTOP: float = 0.09
const JACKPOT_PARTICLE_CAP: int = 18
const FEVER_DURATION_BASE: float = 6.0
const FEVER_DURATION_BOOSTED: float = 8.0

const STUCK_TIME_LIMIT: float = 0.35
const STUCK_DISP_LIMIT: float = 0.25
const HALL_CENTER := Vector3(0.0, 5.5, 0.0)

@onready var player: EevoPlayer = $EevoPlayer
@onready var boss: BossPinballBeetle = $BossPinballBeetle
@onready var camera: Camera3D = $Camera3D
@onready var audio_chime: AudioChime = $AudioChime
@onready var hall_light: DirectionalLight3D = $DirectionalLight3D

@onready var hall_decor_root: Node3D = $HallDecor
@onready var bumper_root: Node3D = $PinballParts/Bumpers
@onready var slingshot_root: Node3D = $PinballParts/Slingshots
@onready var player_spring_root: Node3D = $PinballParts/PlayerSpringWalls
@onready var boss_target_root: Node3D = $PinballParts/BossTargets
@onready var flipper_l: Node3D = $PinballParts/FlipperL
@onready var flipper_r: Node3D = $PinballParts/FlipperR
@onready var spring_pad_mesh: Node3D = $PinballParts/SpringPad
@onready var jackpot_bell: Node3D = $PinballParts/JackpotBell
@onready var jackpot_ring_mat_node: MeshInstance3D = $PinballParts/JackpotBell/GlowRing
@onready var escape_door_area: Area3D = $PinballParts/EscapeZone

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
@onready var combo_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/ComboLabel
@onready var target_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/TargetLabel
@onready var fever_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/FeverLabel
@onready var jackpot_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/JackpotLabel
@onready var boss_state_label: Label = $HUD/BossBarWrap/Panel/VBox/MetaRow/BossStateLabel
@onready var retry_button: Button = $HUD/TopRight/RetryButton
@onready var flash_overlay: ColorRect = $HUD/FlashOverlay

# 机关运行态（供冒烟测试与 HUD 查询）
var bumper_hits_this_wave: int = 0
var jackpot_cooldown_timer: float = 0.0
var jackpot_boosted: bool = false
var fever_timer: float = 0.0
var flipper_active_timer: float = 0.0
var flipper_slap_count: int = 0
var jackpot_hit_count: int = 0
var last_jackpot_damage: int = 0
var last_jackpot_fever_dur: float = 0.0
var last_jackpot_particle_count: int = 0
var slingshot_hit_count: int = 0
var player_spring_hit_count: int = 0
var target_lit: Array[bool] = [false, false]
var target_boost_triggers: int = 0
var player_stuck_rescues: int = 0

var _bumper_nodes: Array[Node3D] = []
var _bumper_mats: Array[StandardMaterial3D] = []
var _bumper_player_cd: Array[float] = []
var _bumper_boss_cd: Array[float] = []

var _slingshot_nodes: Array[Node3D] = []
var _slingshot_strip_mats: Array[StandardMaterial3D] = []
var _slingshot_player_cd: Array[float] = [0.0, 0.0]
var _slingshot_boss_cd: Array[float] = [0.0, 0.0]
var _slingshot_specs: Array[Dictionary] = []

var _player_spring_nodes: Array[Node3D] = []
var _player_spring_cd: Array[float] = [0.0, 0.0]

var _target_nodes: Array[Node3D] = []
var _target_bulb_mats: Array[Array] = []
var _target_boss_cd: Array[float] = [0.0, 0.0]
var _target_flash_timer: float = 0.0

var _gear_nodes: Array[Node3D] = []
var _gear_speeds: Array[float] = []
var _guide_dash_mats: Array[StandardMaterial3D] = []
var _guide_phase: float = 0.0

var _flipper_rest_player: float = 0.0
var _flipper_rest_boss: float = 0.0
var _flipper_cd_player: float = 0.0
var _flipper_cd_boss: float = 0.0
var _spring_cd_player: float = 0.0
var _spring_cd_boss: float = 0.0
var _player_stuck_timer: float = 0.0
var _player_stuck_anchor: Vector3 = Vector3.ZERO
var _jackpot_mat: StandardMaterial3D = null
var _jackpot_ring_mat: StandardMaterial3D = null
var _sys_font: SystemFont = null
var _toast_timer: float = 0.0
var _quit_confirm_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_strength: float = 0.0
var _shake_duration: float = 0.16
var _hitstop_active: bool = false
var _hp_pips: Array[ColorRect] = []
var _base_light_color: Color = Color(1.0, 0.95, 0.86)
var _base_light_energy: float = 1.24


func _ready() -> void:
	_sys_font = _create_cjk_system_font()
	_build_hp_pips()
	_setup_bumper_refs()
	_build_slingshots()
	_build_player_spring_walls()
	_build_boss_targets()
	_build_hall_decor()
	_setup_jackpot_mats()
	_apply_cjk_system_font()

	if hall_light != null:
		_base_light_color = hall_light.light_color
		_base_light_energy = hall_light.light_energy

	player.audio_chime = audio_chime
	player.flipper_override_active = true
	player.respawn_position = Vector3(-7.6, 0.85, 0.0)
	player.stats_changed.connect(_refresh_player_hud)
	player.state_feedback.connect(_show_toast)
	player.flipper_pulse_triggered.connect(trigger_flippers)
	player.camera_shake_requested.connect(_on_camera_shake)
	player.hitstop_requested.connect(_on_hitstop)
	player.respawn_flash_requested.connect(_on_respawn_flash)

	boss.audio_chime = audio_chime
	boss.set_player_ref(player)
	boss.set_arena_deflectors(DEFLECTOR_SPECS)
	boss.hp_changed.connect(_on_boss_hp_changed)
	boss.phase_changed.connect(_on_boss_phase_changed)
	boss.heavy_clash_started.connect(_on_heavy_clash_started)
	boss.defeated_signal.connect(_on_boss_defeated)
	boss.boss_feedback.connect(_show_toast)
	boss.camera_shake_requested.connect(_on_camera_shake)
	boss.hitstop_requested.connect(_on_hitstop)

	if escape_door_area != null:
		escape_door_area.body_entered.connect(_on_escape_zone_entered)
	if retry_button != null:
		retry_button.pressed.connect(full_retry_reset)

	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("赤铜弹球厅升级完毕！5撞柱+斜坡+弹射板+青板回蓝+红靶升金钟14伤！", Color(0.35, 0.96, 1.0))


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _physics_process(delta: float) -> void:
	_tick_arena_timers(delta)
	_check_bumpers()
	_check_slingshots()
	_check_player_spring_walls()
	_check_boss_targets()
	_check_flippers(delta)
	_check_spring_pad()
	_check_jackpot_bell()
	_check_player_anti_stuck(delta)


func _process(delta: float) -> void:
	_update_camera(delta)
	_update_visuals(delta)

	if boss != null and boss_state_label != null:
		boss_state_label.text = boss.get_state_label()
	_refresh_meta_hud()

	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer == 0.0:
			toast_label.text = ""

	if _quit_confirm_timer > 0.0:
		_quit_confirm_timer = maxf(0.0, _quit_confirm_timer - delta)

	if Input.is_action_just_pressed(&"pause"):
		if _quit_confirm_timer > 0.0:
			get_tree().quit()
			return
		_quit_confirm_timer = 1.5
		_show_toast("1.5 秒内再按一次 Esc / Start 退出（脱战回血请按 T）", Color(1.0, 0.82, 0.36))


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


func _tick_arena_timers(delta: float) -> void:
	for i in range(_bumper_player_cd.size()):
		_bumper_player_cd[i] = maxf(0.0, _bumper_player_cd[i] - delta)
		_bumper_boss_cd[i] = maxf(0.0, _bumper_boss_cd[i] - delta)
	for i in range(2):
		_slingshot_player_cd[i] = maxf(0.0, _slingshot_player_cd[i] - delta)
		_slingshot_boss_cd[i] = maxf(0.0, _slingshot_boss_cd[i] - delta)
		_player_spring_cd[i] = maxf(0.0, _player_spring_cd[i] - delta)
		_target_boss_cd[i] = maxf(0.0, _target_boss_cd[i] - delta)
	_target_flash_timer = maxf(0.0, _target_flash_timer - delta)
	jackpot_cooldown_timer = maxf(0.0, jackpot_cooldown_timer - delta)
	fever_timer = maxf(0.0, fever_timer - delta)
	flipper_active_timer = maxf(0.0, flipper_active_timer - delta)
	_flipper_cd_player = maxf(0.0, _flipper_cd_player - delta)
	_flipper_cd_boss = maxf(0.0, _flipper_cd_boss - delta)
	_spring_cd_player = maxf(0.0, _spring_cd_player - delta)
	_spring_cd_boss = maxf(0.0, _spring_cd_boss - delta)


func _on_heavy_clash_started(_b_vel: Vector3, _p_vel: Vector3) -> void:
	bumper_hits_this_wave = 0
	_player_stuck_timer = 0.0
	_player_stuck_anchor = player.global_position
	_refresh_meta_hud()


## ── 1. 5 颗赤铜圆蘑菇撞柱（双向全弹，单波上限 12）──
func compute_bumper_bounce_dir(raw_dir: Vector3, apply_random: bool = true) -> Vector3:
	var d := Vector3(raw_dir.x, raw_dir.y, 0.0)
	if d.length_squared() < 0.0001:
		d = Vector3(0.0, 1.0, 0.0)
	d = d.normalized()
	if apply_random:
		var jitter_rad: float = deg_to_rad(randf_range(-15.0, 15.0))
		d = d.rotated(Vector3.BACK, jitter_rad)
	if absf(d.y) < 0.28:
		var sign_y: float = signf(d.y)
		if absf(sign_y) < 0.01:
			sign_y = 1.0 if randf() >= 0.4 else -1.0
		d.y = sign_y * 0.35
	return d.normalized()


func _check_bumpers() -> void:
	var p_pos := Vector3(player.global_position.x, player.global_position.y, 0.0)
	var b_pos: Vector3 = boss.get_hit_center() if boss != null else Vector3(999.0, 999.0, 0.0)
	var boss_can_bounce: bool = boss != null and not boss.is_defeated and boss.is_in_high_speed_attack()

	for i in range(BUMPER_POSITIONS.size()):
		var c: Vector3 = BUMPER_POSITIONS[i]
		if _bumper_player_cd[i] <= 0.0 and player.current_state != EevoPlayer.MoveState.RESPAWN:
			var p_diff: Vector3 = p_pos - c
			p_diff.z = 0.0
			if p_diff.length() <= BUMPER_RADIUS + 0.48:
				apply_bumper_hit_to_player(i, p_diff)

		if boss_can_bounce and _bumper_boss_cd[i] <= 0.0:
			var b_diff: Vector3 = b_pos - c
			b_diff.z = 0.0
			if b_diff.length() <= BUMPER_RADIUS + BossPinballBeetle.PINBALL_RADIUS:
				apply_bumper_hit_to_boss(i, b_diff)


func apply_bumper_hit_to_player(idx: int, outward_dir: Vector3) -> bool:
	if idx < 0 or idx >= BUMPER_POSITIONS.size() or _bumper_player_cd[idx] > 0.0:
		return false
	_bumper_player_cd[idx] = BUMPER_COOLDOWN
	var dir: Vector3 = compute_bumper_bounce_dir(outward_dir, true)
	var spd: float = randf_range(24.0, 26.0) if player.is_pinball_rally_active() else 16.5
	player.velocity = dir * spd
	var push_n: Vector3 = outward_dir.normalized() if outward_dir.length_squared() > 0.001 else Vector3.UP
	player.global_position = BUMPER_POSITIONS[idx] + push_n * (BUMPER_RADIUS + 0.56)
	player.global_position.z = 0.0
	_pulse_bumper(idx)

	if bumper_hits_this_wave < BUMPER_WAVE_HIT_CAP:
		bumper_hits_this_wave += 1
		player._refill_normal_energy(10.0)
		if audio_chime != null:
			audio_chime.play_bumper_pentatonic(bumper_hits_this_wave - 1)
		_refresh_meta_hud()
		return true
	if audio_chime != null:
		audio_chime.play_bounce_boing()
	return false


func apply_bumper_hit_to_boss(idx: int, outward_dir: Vector3) -> bool:
	if idx < 0 or idx >= BUMPER_POSITIONS.size() or boss == null or boss.is_defeated:
		return false
	if _bumper_boss_cd[idx] > 0.0:
		return false
	_bumper_boss_cd[idx] = BUMPER_COOLDOWN
	var dir: Vector3 = compute_bumper_bounce_dir(outward_dir, true)
	var spd: float = randf_range(24.0, 26.0)
	if boss.state == BossPinballBeetle.BossState.PINBALL_FLIGHT:
		boss.set_pinball_velocity(dir * spd)
	else:
		# 斜上蹿射/俯冲擦过撞柱也真实弹折，并保留原有攻击节奏
		boss.velocity = dir * spd
		if boss.state == BossPinballBeetle.BossState.UPWARD_RICOCHET and boss.ricochet_bounces_left > 0:
			boss.ricochet_bounces_left -= 1
	var push_n: Vector3 = outward_dir.normalized() if outward_dir.length_squared() > 0.001 else Vector3.UP
	var pushed: Vector3 = BUMPER_POSITIONS[idx] + push_n * (BUMPER_RADIUS + BossPinballBeetle.PINBALL_RADIUS + 0.14)
	boss.global_position = Vector3(
		clampf(pushed.x, BossPinballBeetle.ARENA_MIN_X, BossPinballBeetle.ARENA_MAX_X),
		clampf(pushed.y - BossPinballBeetle.HIT_CENTER_OFFSET_Y, BossPinballBeetle.ARENA_MIN_Y, BossPinballBeetle.ARENA_MAX_Y),
		0.0
	)
	_pulse_bumper(idx)

	if bumper_hits_this_wave < BUMPER_WAVE_HIT_CAP:
		bumper_hits_this_wave += 1
		var dmg: int = 2 if fever_timer > 0.0 else 1
		boss.apply_damage_with_phase_lock(dmg, &"bumper")
		player._refill_normal_energy(10.0)
		if audio_chime != null:
			audio_chime.play_bumper_pentatonic(bumper_hits_this_wave - 1)
		_on_camera_shake(0.14, 0.09)
		_refresh_meta_hud()
		return true
	if audio_chime != null:
		audio_chime.play_bounce_boing()
	return false


func _pulse_bumper(idx: int) -> void:
	if idx < 0 or idx >= _bumper_nodes.size():
		return
	var node: Node3D = _bumper_nodes[idx]
	node.scale = Vector3(1.26, 1.26, 1.15)
	var tw := create_tween()
	tw.tween_property(node, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## ── 2. 构建 2 块中低三角弹射板 Slingshots（1:1 ConvexPolygonShape3D + ArrayMesh 棱柱）──
func _build_slingshots() -> void:
	if slingshot_root == null:
		return
	_slingshot_nodes.clear()
	_slingshot_strip_mats.clear()
	_slingshot_specs.clear()

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.24, 0.28, 0.34)
	body_mat.metallic = 0.55
	body_mat.roughness = 0.38

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.88, 0.68, 0.30)
	brass_mat.metallic = 0.80
	brass_mat.roughness = 0.25

	for i in range(SLINGSHOT_POSITIONS.size()):
		var pos: Vector3 = SLINGSHOT_POSITIONS[i]
		var is_left: bool = (i == 0)
		var sx: float = 1.0 if is_left else -1.0
		# 三个顶点（左侧斜面朝右上厅心，右侧镜像朝左上厅心）
		var p_outer_bot := Vector3(-0.85 * sx, -0.75, 0.0)
		var p_outer_top := Vector3(-0.85 * sx, 0.95, 0.0)
		var p_inner_bot := Vector3(0.95 * sx, -0.75, 0.0)
		var face_dir: Vector3 = (p_inner_bot - p_outer_top).normalized()
		var face_n := Vector3(0.686 * sx, 0.727, 0.0).normalized()

		var body := StaticBody3D.new()
		body.name = "SlingshotL" if is_left else "SlingshotR"
		body.position = pos
		body.set_script(preload("res://scripts/wall_surface.gd"))
		body.set("surface_kind", WallSurface.SurfaceKind.ORANGE_BOUNCE)
		slingshot_root.add_child(body)

		# 1:1 棱柱碰撞体
		var hz: float = 0.95
		var pts := PackedVector3Array([
			p_outer_bot + Vector3(0, 0, -hz), p_outer_top + Vector3(0, 0, -hz), p_inner_bot + Vector3(0, 0, -hz),
			p_outer_bot + Vector3(0, 0, hz), p_outer_top + Vector3(0, 0, hz), p_inner_bot + Vector3(0, 0, hz),
		])
		var col := CollisionShape3D.new()
		var convex := ConvexPolygonShape3D.new()
		convex.points = pts
		col.shape = convex
		body.add_child(col)

		# 1:1 可视化三角棱柱
		var visual := Node3D.new()
		visual.name = "VisualRoot"
		body.add_child(visual)

		var mesh_inst := MeshInstance3D.new()
		mesh_inst.mesh = _build_triangle_prism_mesh(p_outer_bot, p_outer_top, p_inner_bot, hz)
		mesh_inst.set_surface_override_material(0, body_mat)
		visual.add_child(mesh_inst)

		# 斜面亮柿子橙高弹橡胶条
		var strip_mat := StandardMaterial3D.new()
		strip_mat.albedo_color = Color(1.0, 0.48, 0.14)
		strip_mat.emission_enabled = true
		strip_mat.emission = Color(1.0, 0.46, 0.12)
		strip_mat.emission_energy_multiplier = 1.45
		var strip := MeshInstance3D.new()
		var strip_len: float = p_outer_top.distance_to(p_inner_bot)
		var sb := BoxMesh.new()
		sb.size = Vector3(strip_len, 0.20, hz * 2.04)
		strip.mesh = sb
		strip.position = (p_outer_top + p_inner_bot) * 0.5 + face_n * 0.06
		strip.rotation.z = atan2(face_dir.y, face_dir.x)
		strip.set_surface_override_material(0, strip_mat)
		visual.add_child(strip)

		# 3 颗黄铜角落柱帽
		for corner in [p_outer_bot, p_outer_top, p_inner_bot]:
			var post := MeshInstance3D.new()
			var pc := CylinderMesh.new()
			pc.top_radius = 0.14
			pc.bottom_radius = 0.14
			pc.height = hz * 2.12
			post.mesh = pc
			post.rotation.x = PI * 0.5
			post.position = corner
			post.set_surface_override_material(0, brass_mat)
			visual.add_child(post)

		_slingshot_nodes.append(visual)
		_slingshot_strip_mats.append(strip_mat)
		_slingshot_specs.append({
			"a": pos + p_outer_top,
			"b": pos + p_inner_bot,
			"normal": face_n,
		})


func _build_triangle_prism_mesh(a: Vector3, b: Vector3, c: Vector3, hz: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var af := a + Vector3(0, 0, hz)
	var bf := b + Vector3(0, 0, hz)
	var cf := c + Vector3(0, 0, hz)
	var ab := a + Vector3(0, 0, -hz)
	var bb := b + Vector3(0, 0, -hz)
	var cb := c + Vector3(0, 0, -hz)
	# 确保前后三角面绕序朝外
	if (b - a).cross(c - a).z >= 0.0:
		_add_tri(st, af, bf, cf)
		_add_tri(st, ab, cb, bb)
	else:
		_add_tri(st, af, cf, bf)
		_add_tri(st, ab, bb, cb)
	_add_quad(st, af, ab, bb, bf)
	_add_quad(st, bf, bb, cb, cf)
	_add_quad(st, cf, cb, ab, af)
	st.generate_normals()
	return st.commit()


func _add_tri(st: SurfaceTool, v0: Vector3, v1: Vector3, v2: Vector3) -> void:
	st.add_vertex(v0)
	st.add_vertex(v1)
	st.add_vertex(v2)


func _add_quad(st: SurfaceTool, v0: Vector3, v1: Vector3, v2: Vector3, v3: Vector3) -> void:
	st.add_vertex(v0)
	st.add_vertex(v1)
	st.add_vertex(v2)
	st.add_vertex(v0)
	st.add_vertex(v2)
	st.add_vertex(v3)


func _closest_point_on_segment_xy(p: Vector3, a: Vector3, b: Vector3) -> Vector3:
	var ab := Vector3(b.x - a.x, b.y - a.y, 0.0)
	var ap := Vector3(p.x - a.x, p.y - a.y, 0.0)
	var len_sq: float = ab.length_squared()
	if len_sq < 0.0001:
		return a
	var t: float = clampf(ap.dot(ab) / len_sq, 0.0, 1.0)
	return Vector3(a.x + ab.x * t, a.y + ab.y * t, 0.0)


func _check_slingshots() -> void:
	var p_pos := Vector3(player.global_position.x, player.global_position.y, 0.0)
	var b_pos: Vector3 = boss.get_hit_center() if boss != null else Vector3(999.0, 999.0, 0.0)
	var boss_can_sling: bool = boss != null and not boss.is_defeated and boss.is_in_high_speed_attack()

	for i in range(_slingshot_specs.size()):
		var spec: Dictionary = _slingshot_specs[i]
		var a: Vector3 = spec["a"]
		var b: Vector3 = spec["b"]
		var n: Vector3 = spec["normal"]

		# 玩家触发弹射板斜面
		if _slingshot_player_cd[i] <= 0.0 and player.current_state != EevoPlayer.MoveState.RESPAWN:
			var cp_p: Vector3 = _closest_point_on_segment_xy(p_pos, a, b)
			var diff_p: Vector3 = p_pos - cp_p
			if diff_p.length() <= 0.72 and diff_p.dot(n) >= -0.15:
				apply_slingshot_hit_to_player(i)

		# Boss 高速命中弹射板斜面
		if boss_can_sling and _slingshot_boss_cd[i] <= 0.0:
			var cp_b: Vector3 = _closest_point_on_segment_xy(b_pos, a, b)
			var diff_b: Vector3 = b_pos - cp_b
			if diff_b.length() <= BossPinballBeetle.PINBALL_RADIUS + 0.16 and diff_b.dot(n) >= -0.25:
				apply_slingshot_hit_to_boss(i)


func apply_slingshot_hit_to_player(idx: int) -> bool:
	if idx < 0 or idx >= _slingshot_specs.size() or _slingshot_player_cd[idx] > 0.0:
		return false
	_slingshot_player_cd[idx] = SLINGSHOT_COOLDOWN
	slingshot_hit_count += 1
	var n: Vector3 = _slingshot_specs[idx]["normal"]
	var spd: float = randf_range(23.0, 25.0)
	player.velocity = n * spd
	player._refill_normal_energy(SLINGSHOT_ENERGY_GAIN)
	_flash_slingshot(idx)
	if audio_chime != null:
		audio_chime.play_bounce_boing()
	_on_camera_shake(0.16, 0.09)
	return true


func apply_slingshot_hit_to_boss(idx: int) -> bool:
	if idx < 0 or idx >= _slingshot_specs.size() or boss == null or boss.is_defeated:
		return false
	if _slingshot_boss_cd[idx] > 0.0:
		return false
	_slingshot_boss_cd[idx] = SLINGSHOT_COOLDOWN
	slingshot_hit_count += 1
	var n: Vector3 = _slingshot_specs[idx]["normal"]
	var spd: float = randf_range(23.0, 25.0)
	if boss.state == BossPinballBeetle.BossState.PINBALL_FLIGHT:
		boss.set_pinball_velocity(n * spd)
	else:
		boss.velocity = n * spd
	var pushed: Vector3 = SLINGSHOT_POSITIONS[idx] + n * 1.45
	boss.global_position = Vector3(
		clampf(pushed.x, BossPinballBeetle.ARENA_MIN_X, BossPinballBeetle.ARENA_MAX_X),
		clampf(pushed.y - BossPinballBeetle.HIT_CENTER_OFFSET_Y, BossPinballBeetle.ARENA_MIN_Y, BossPinballBeetle.ARENA_MAX_Y),
		0.0
	)
	boss.apply_damage_with_phase_lock(1, &"slingshot")
	player._refill_normal_energy(SLINGSHOT_ENERGY_GAIN)
	_flash_slingshot(idx)
	if audio_chime != null:
		audio_chime.play_bounce_boing()
	_on_camera_shake(0.18, 0.10)
	return true


func _flash_slingshot(idx: int) -> void:
	if idx < 0 or idx >= _slingshot_nodes.size():
		return
	var vis: Node3D = _slingshot_nodes[idx]
	vis.scale = Vector3(1.16, 1.16, 1.08)
	var tw := create_tween()
	tw.tween_property(vis, "scale", Vector3.ONE, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var mat: StandardMaterial3D = _slingshot_strip_mats[idx]
	mat.emission_energy_multiplier = 4.2
	var mtw := create_tween()
	mtw.tween_property(mat, "emission_energy_multiplier", 1.45, 0.18)


## ── 3. 构建 2 块左右青瓷「只弹玩家」回蓝弹簧板（Area3D，Boss 彻底无视！）──
func _build_player_spring_walls() -> void:
	if player_spring_root == null:
		return
	_player_spring_nodes.clear()

	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.32, 0.90, 0.88)
	pad_mat.roughness = 0.25
	pad_mat.emission_enabled = true
	pad_mat.emission = Color(0.30, 0.94, 0.96)
	pad_mat.emission_energy_multiplier = 1.45

	var coil_mat := StandardMaterial3D.new()
	coil_mat.albedo_color = Color(0.84, 0.94, 0.96)
	coil_mat.metallic = 0.72
	coil_mat.roughness = 0.28

	for i in range(PLAYER_SPRING_POSITIONS.size()):
		var pos: Vector3 = PLAYER_SPRING_POSITIONS[i]
		var inward_x: float = 1.0 if i == 0 else -1.0
		var area := Area3D.new()
		area.name = "PlayerSpringL" if i == 0 else "PlayerSpringR"
		area.position = pos
		player_spring_root.add_child(area)

		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.75, 2.8, 2.2)
		col.shape = box
		area.add_child(col)

		var visual := Node3D.new()
		area.add_child(visual)

		var plate := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.32, 2.8, 2.0)
		plate.mesh = pm
		plate.set_surface_override_material(0, pad_mat)
		visual.add_child(plate)

		for cy in [-0.85, 0.0, 0.85]:
			var coil := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.14
			cm.bottom_radius = 0.14
			cm.height = 0.36
			coil.mesh = cm
			coil.rotation.z = PI * 0.5
			coil.position = Vector3(-inward_x * 0.24, cy, 0.0)
			coil.set_surface_override_material(0, coil_mat)
			visual.add_child(coil)

		var tag := Label3D.new()
		tag.text = "玩家\n+30蓝"
		tag.font_size = 28
		tag.pixel_size = 0.011
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.no_depth_test = true
		tag.outline_size = 6
		tag.outline_modulate = Color(0.04, 0.08, 0.12, 0.95)
		tag.modulate = Color(0.46, 0.98, 1.0)
		tag.position = Vector3(inward_x * 0.95, 0.0, 0.55)
		tag.add_to_group(&"cjk_label3d")
		visual.add_child(tag)

		_player_spring_nodes.append(visual)


func _check_player_spring_walls() -> void:
	if player.current_state == EevoPlayer.MoveState.RESPAWN:
		return
	var p := player.global_position
	for i in range(PLAYER_SPRING_POSITIONS.size()):
		if _player_spring_cd[i] > 0.0:
			continue
		var sp: Vector3 = PLAYER_SPRING_POSITIONS[i]
		if absf(p.x - sp.x) <= PLAYER_SPRING_HALF_SIZE.x + 0.42 and absf(p.y - sp.y) <= PLAYER_SPRING_HALF_SIZE.y:
			apply_player_spring_wall_hit(i)


func apply_player_spring_wall_hit(idx: int) -> bool:
	if idx < 0 or idx >= PLAYER_SPRING_POSITIONS.size() or _player_spring_cd[idx] > 0.0:
		return false
	_player_spring_cd[idx] = PLAYER_SPRING_COOLDOWN
	player_spring_hit_count += 1
	var inward_x: float = 1.0 if idx == 0 else -1.0
	var launch_dir := Vector3(inward_x * 0.90, 0.44, 0.0).normalized()
	player.velocity = launch_dir * PLAYER_SPRING_SPEED
	player._refill_normal_energy(PLAYER_SPRING_ENERGY)
	player._air_dash_available = true
	if idx < _player_spring_nodes.size():
		var vis: Node3D = _player_spring_nodes[idx]
		vis.scale = Vector3(1.45, 0.90, 1.0)
		var tw := create_tween()
		tw.tween_property(vis, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	if audio_chime != null:
		audio_chime.play_orb_pickup()
		audio_chime.play_bounce_boing()
	_show_toast("青瓷弹簧板！弹回中场 +30 蓝！", Color(0.42, 0.98, 1.0))
	return true


## ── 4. 构建 2 组高处锻铁「只弹 Boss」破甲灯靶（玩家直接穿过，双亮升倍金钟 14 HP / 8.0s！）──
func _build_boss_targets() -> void:
	if boss_target_root == null:
		return
	_target_nodes.clear()
	_target_bulb_mats.clear()

	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_color = Color(0.20, 0.20, 0.23)
	iron_mat.metallic = 0.85
	iron_mat.roughness = 0.34

	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.86, 0.46, 0.20)
	rim_mat.metallic = 0.65
	rim_mat.roughness = 0.28

	for i in range(BOSS_TARGET_POSITIONS.size()):
		var pos: Vector3 = BOSS_TARGET_POSITIONS[i]
		var area := Area3D.new()
		area.name = "BossTargetL" if i == 0 else "BossTargetR"
		area.position = pos
		area.collision_layer = 0
		area.collision_mask = 0
		boss_target_root.add_child(area)

		var visual := Node3D.new()
		area.add_child(visual)

		var plate := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.82
		pm.bottom_radius = 0.82
		pm.height = 0.28
		pm.radial_segments = 16
		plate.mesh = pm
		plate.rotation.x = PI * 0.5
		plate.set_surface_override_material(0, iron_mat)
		visual.add_child(plate)

		var rim := MeshInstance3D.new()
		var rm := TorusMesh.new()
		rm.inner_radius = 0.72
		rm.outer_radius = 0.88
		rm.rings = 24
		rm.ring_segments = 8
		rim.mesh = rm
		rim.rotation.x = PI * 0.5
		rim.position = Vector3(0.0, 0.0, 0.08)
		rim.set_surface_override_material(0, rim_mat)
		visual.add_child(rim)

		# 3 颗圆形灯珠（亮灯时爆金光！）
		var bulbs: Array[StandardMaterial3D] = []
		for bi in range(3):
			var ang: float = deg_to_rad(90.0 + float(bi) * 120.0)
			var bulb := MeshInstance3D.new()
			var bm := SphereMesh.new()
			bm.radius = 0.20
			bm.height = 0.40
			bulb.mesh = bm
			bulb.position = Vector3(cos(ang) * 0.36, sin(ang) * 0.36, 0.18)
			var bmat := StandardMaterial3D.new()
			bmat.albedo_color = Color(0.45, 0.26, 0.18)
			bmat.emission_enabled = true
			bmat.emission = Color(0.85, 0.38, 0.14)
			bmat.emission_energy_multiplier = 0.45
			bulb.set_surface_override_material(0, bmat)
			visual.add_child(bulb)
			bulbs.append(bmat)

		var tag := Label3D.new()
		tag.text = "Boss\n破甲靶"
		tag.font_size = 28
		tag.pixel_size = 0.011
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.no_depth_test = true
		tag.outline_size = 6
		tag.outline_modulate = Color(0.05, 0.05, 0.08, 0.95)
		tag.modulate = Color(1.0, 0.68, 0.28)
		tag.position = Vector3(0.0, 1.18, 0.35)
		tag.add_to_group(&"cjk_label3d")
		visual.add_child(tag)

		_target_nodes.append(visual)
		_target_bulb_mats.append(bulbs)


func _check_boss_targets() -> void:
	if boss == null or boss.is_defeated or not boss.is_in_high_speed_attack():
		return
	var b_pos: Vector3 = boss.get_hit_center()
	for i in range(BOSS_TARGET_POSITIONS.size()):
		if _target_boss_cd[i] > 0.0:
			continue
		if (b_pos - BOSS_TARGET_POSITIONS[i]).length() <= BOSS_TARGET_RADIUS + BossPinballBeetle.PINBALL_RADIUS:
			apply_boss_target_hit(i)


func apply_boss_target_hit(idx: int) -> bool:
	if idx < 0 or idx >= BOSS_TARGET_POSITIONS.size() or boss == null or boss.is_defeated:
		return false
	if _target_boss_cd[idx] > 0.0:
		return false
	_target_boss_cd[idx] = BOSS_TARGET_COOLDOWN
	target_lit[idx] = true

	var dmg: int = BOSS_TARGET_FEVER_DAMAGE if fever_timer > 0.0 else BOSS_TARGET_DAMAGE
	boss.apply_damage_with_phase_lock(dmg, &"boss_target")

	# 弹回厅心
	var to_center: Vector3 = (HALL_CENTER - BOSS_TARGET_POSITIONS[idx]).normalized()
	if boss.state == BossPinballBeetle.BossState.PINBALL_FLIGHT:
		boss.set_pinball_velocity(to_center * 24.0)
	else:
		boss.velocity = to_center * 24.0

	if audio_chime != null:
		audio_chime.play_iron_clang()
		audio_chime.play_parry_ding()
	_on_camera_shake(0.24, 0.14)
	_spawn_target_sparks(BOSS_TARGET_POSITIONS[idx])

	if idx < _target_nodes.size():
		var vis: Node3D = _target_nodes[idx]
		vis.scale = Vector3(1.28, 1.28, 1.15)
		var tw := create_tween()
		tw.tween_property(vis, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

	# 2 盏全亮 → 自动引爆金钟倍率加成（10→14 伤，狂热 6→8s）并重置灯靶！
	if target_lit[0] and target_lit[1]:
		jackpot_boosted = true
		target_boost_triggers += 1
		target_lit[0] = false
		target_lit[1] = false
		_target_flash_timer = 0.55
		if audio_chime != null:
			audio_chime.play_star_pickup()
		_show_toast("双破甲灯靶全亮！！JACKPOT 金钟升倍（14 伤 / 8.0s 狂热）！", Color(1.0, 0.92, 0.28))
	else:
		_show_toast("破甲灯靶命中！-%d HP（再亮 1 盏升倍金钟！）" % dmg, Color(1.0, 0.72, 0.26))
	_refresh_meta_hud()
	return true


func _spawn_target_sparks(origin: Vector3) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.16, 0.16, 0.08)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.80, 0.24)
	for i in range(10):
		var sp := MeshInstance3D.new()
		sp.mesh = mesh
		sp.set_surface_override_material(0, mat)
		add_child(sp)
		sp.global_position = origin + Vector3(0.0, 0.0, 0.4)
		var ang: float = TAU * float(i) / 10.0 + randf_range(-0.2, 0.2)
		var target: Vector3 = origin + Vector3(cos(ang), sin(ang), 0.0) * randf_range(1.6, 3.0) + Vector3(0.0, 0.0, 0.4)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(sp, "global_position", target, 0.34)
		tw.tween_property(sp, "scale", Vector3.ZERO, 0.34)
		tw.chain().tween_callback(sp.queue_free)


## ── 5. G+E 工业弹球大厅视觉层次（巨型旋转古铜齿轮 + 纵钢桁架 + 暖阳光束 + 流动导向灯带）──
func _build_hall_decor() -> void:
	if hall_decor_root == null:
		return
	_gear_nodes.clear()
	_gear_speeds.clear()
	_guide_dash_mats.clear()

	# 1) 3 座缓慢旋转的巨型古铜齿轮（远景 z = -3.8 ~ -4.8）
	var gear_configs: Array[Dictionary] = [
		{"pos": Vector3(-7.4, 7.6, -4.4), "radius": 3.4, "teeth": 14, "speed": 0.14},
		{"pos": Vector3(7.6, 7.2, -4.6), "radius": 4.1, "teeth": 18, "speed": -0.11},
		{"pos": Vector3(0.0, 2.4, -4.8), "radius": 3.0, "teeth": 12, "speed": 0.16},
	]
	var bronze_mat := StandardMaterial3D.new()
	bronze_mat.albedo_color = Color(0.24, 0.18, 0.13)
	bronze_mat.metallic = 0.72
	bronze_mat.roughness = 0.42
	for cfg in gear_configs:
		var gear := _create_bronze_gear(float(cfg["radius"]), int(cfg["teeth"]), bronze_mat)
		gear.position = cfg["pos"]
		hall_decor_root.add_child(gear)
		_gear_nodes.append(gear)
		_gear_speeds.append(float(cfg["speed"]))

	# 2) 纵向铆钉钢桁架柱与斜撑（z = -2.6）
	var truss_mat := StandardMaterial3D.new()
	truss_mat.albedo_color = Color(0.11, 0.16, 0.22)
	truss_mat.metallic = 0.65
	truss_mat.roughness = 0.50
	var col_mesh := BoxMesh.new()
	col_mesh.size = Vector3(0.55, 13.6, 0.55)
	var rib_mesh := BoxMesh.new()
	rib_mesh.size = Vector3(24.0, 0.28, 0.42)
	for tx in [-10.4, -5.2, 0.0, 5.2, 10.4]:
		var col := MeshInstance3D.new()
		col.mesh = col_mesh
		col.position = Vector3(tx, 6.4, -2.8)
		col.set_surface_override_material(0, truss_mat)
		hall_decor_root.add_child(col)
	for ry in [2.6, 6.6, 10.6]:
		var rib := MeshInstance3D.new()
		rib.mesh = rib_mesh
		rib.position = Vector3(0.0, ry, -3.1)
		rib.set_surface_override_material(0, truss_mat)
		hall_decor_root.add_child(rib)

	# 3) 3 道天窗斜射暖阳光束（G+E 标志性冷蓝厅 vs 暖阳体积光片）
	var beam_mat := StandardMaterial3D.new()
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.albedo_color = Color(1.0, 0.88, 0.60, 0.075)
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var beam_mesh := BoxMesh.new()
	beam_mesh.size = Vector3(2.8, 16.5, 0.05)
	for bx in [-6.8, 0.0, 6.8]:
		var beam := MeshInstance3D.new()
		beam.mesh = beam_mesh
		beam.position = Vector3(bx, 6.8, -1.7)
		beam.rotation.z = deg_to_rad(18.0)
		beam.set_surface_override_material(0, beam_mat)
		hall_decor_root.add_child(beam)

	# 4) 沿地面、侧墙与顶棚指向金钟的流动发光虚线灯带
	var dash_mesh := BoxMesh.new()
	dash_mesh.size = Vector3(0.9, 0.08, 0.14)
	for di in range(-9, 10, 2):
		var m := _make_guide_dash_mat()
		var d := MeshInstance3D.new()
		d.mesh = dash_mesh
		d.position = Vector3(float(di), 0.05, 0.20)
		d.set_surface_override_material(0, m)
		hall_decor_root.add_child(d)
		_guide_dash_mats.append(m)

	var vdash_mesh := BoxMesh.new()
	vdash_mesh.size = Vector3(0.08, 0.72, 0.14)
	for sx in [-11.94, 11.94]:
		for vy in [3.2, 4.4, 7.6, 8.8, 10.0]:
			var mv := _make_guide_dash_mat()
			var dv := MeshInstance3D.new()
			dv.mesh = vdash_mesh
			dv.position = Vector3(sx, vy, 0.20)
			dv.set_surface_override_material(0, mv)
			hall_decor_root.add_child(dv)
			_guide_dash_mats.append(mv)


func _make_guide_dash_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.32, 0.88, 0.94)
	return m


func _create_bronze_gear(radius: float, teeth: int, mat: Material) -> Node3D:
	var g := Node3D.new()
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = radius * 0.78
	tm.outer_radius = radius
	tm.rings = 32
	tm.ring_segments = 8
	ring.mesh = tm
	ring.rotation.x = PI * 0.5
	ring.set_surface_override_material(0, mat)
	g.add_child(ring)

	var hub := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = radius * 0.26
	hm.bottom_radius = radius * 0.26
	hm.height = 0.45
	hub.mesh = hm
	hub.rotation.x = PI * 0.5
	hub.set_surface_override_material(0, mat)
	g.add_child(hub)

	var spoke_mesh := BoxMesh.new()
	spoke_mesh.size = Vector3(radius * 1.65, radius * 0.14, 0.28)
	for si in range(3):
		var sp := MeshInstance3D.new()
		sp.mesh = spoke_mesh
		sp.rotation.z = deg_to_rad(float(si) * 60.0)
		sp.set_surface_override_material(0, mat)
		g.add_child(sp)

	var tooth_mesh := BoxMesh.new()
	tooth_mesh.size = Vector3(radius * 0.20, radius * 0.24, 0.34)
	for ti in range(teeth):
		var ang: float = TAU * float(ti) / float(teeth)
		var tooth := MeshInstance3D.new()
		tooth.mesh = tooth_mesh
		tooth.position = Vector3(cos(ang) * (radius + radius * 0.08), sin(ang) * (radius + radius * 0.08), 0.0)
		tooth.rotation.z = ang - PI * 0.5
		tooth.set_surface_override_material(0, mat)
		g.add_child(tooth)
	return g


## ── 6. 底槽双黄铜拨板 ──
func trigger_flippers() -> void:
	flipper_active_timer = FLIPPER_ACTIVE_WINDOW
	_try_slap_balls_on_flippers()


func _check_flippers(delta: float) -> void:
	var p_in: bool = _is_point_in_flipper(player.global_position)
	var b_in: bool = boss != null and not boss.is_defeated and boss.state == BossPinballBeetle.BossState.PINBALL_FLIGHT and _is_point_in_flipper(boss.get_hit_center())

	if flipper_active_timer > 0.0:
		_try_slap_balls_on_flippers()

	if p_in and flipper_active_timer <= 0.0 and player.velocity.length() < 6.0:
		_flipper_rest_player += delta
		if _flipper_rest_player >= FLIPPER_AUTO_RESCUE_TIME:
			_flipper_rest_player = 0.0
			_launch_player_from_flipper(FLIPPER_AUTO_SPEED, 0.0)
	else:
		_flipper_rest_player = 0.0

	if b_in and flipper_active_timer <= 0.0:
		_flipper_rest_boss += delta
		if _flipper_rest_boss >= FLIPPER_AUTO_RESCUE_TIME:
			_flipper_rest_boss = 0.0
			_launch_boss_from_flipper(FLIPPER_AUTO_SPEED, 0.0)
	else:
		_flipper_rest_boss = 0.0


func _try_slap_balls_on_flippers() -> void:
	if _flipper_cd_player <= 0.0 and _is_point_in_flipper(player.global_position):
		_flipper_cd_player = 0.28
		_flipper_rest_player = 0.0
		flipper_slap_count += 1
		_launch_player_from_flipper(FLIPPER_SHOT_SPEED, 1.0)
		_show_toast("拨板暴拍！28 m/s 瞄准大奖钟（+1.0s）", Color(1.0, 0.88, 0.34))

	if _flipper_cd_boss <= 0.0 and boss != null and not boss.is_defeated:
		var allowed_state: bool = (
			boss.state == BossPinballBeetle.BossState.PINBALL_FLIGHT
			or boss.state == BossPinballBeetle.BossState.STUN_FLIPPED
			or boss.state == BossPinballBeetle.BossState.PATROL
		)
		if allowed_state and _is_point_in_flipper(boss.get_hit_center()):
			_flipper_cd_boss = 0.28
			_flipper_rest_boss = 0.0
			flipper_slap_count += 1
			_launch_boss_from_flipper(FLIPPER_SHOT_SPEED, 1.0)
			_show_toast("全垒打！Boss 28 m/s 直奔顶棚金钟！（+1.0s）", Color(1.0, 0.86, 0.28))


func _is_point_in_flipper(pos: Vector3) -> bool:
	for fp in [FLIPPER_L_POS, FLIPPER_R_POS]:
		if absf(pos.x - fp.x) <= FLIPPER_HALF_SPAN.x and absf(pos.y - fp.y) <= FLIPPER_HALF_SPAN.y:
			return true
	return false


func _launch_player_from_flipper(speed: float, extend_sec: float) -> void:
	var dir := Vector3(JACKPOT_POS.x - player.global_position.x, JACKPOT_POS.y - player.global_position.y, 0.0)
	if dir.length_squared() < 0.04:
		dir = Vector3.UP
	var launch_vel: Vector3 = dir.normalized() * speed
	if player.is_pinball_rally_active():
		player.velocity = launch_vel
		if extend_sec > 0.0:
			player.extend_pinball_rally(extend_sec)
	else:
		player.velocity = launch_vel


func _launch_boss_from_flipper(speed: float, extend_sec: float) -> void:
	var dir := Vector3(JACKPOT_POS.x - boss.get_hit_center().x, JACKPOT_POS.y - boss.get_hit_center().y, 0.0)
	if dir.length_squared() < 0.04:
		dir = Vector3.UP
	boss.set_pinball_velocity(dir.normalized() * speed, extend_sec)


## ── 7. 底中软弹簧垫 ──
func _check_spring_pad() -> void:
	if _spring_cd_player <= 0.0 and absf(player.global_position.x - SPRING_PAD_POS.x) <= SPRING_PAD_HALF_W and player.global_position.y <= 1.05 and player.velocity.y <= 1.5:
		_spring_cd_player = 0.25
		player.velocity.y = 14.0
		player._refill_normal_energy(15.0)
		if audio_chime != null:
			audio_chime.play_bounce_boing()
		_pulse_spring_pad()

	if _spring_cd_boss <= 0.0 and boss != null and not boss.is_defeated and boss.state == BossPinballBeetle.BossState.PINBALL_FLIGHT:
		if absf(boss.global_position.x - SPRING_PAD_POS.x) <= SPRING_PAD_HALF_W and boss.global_position.y <= 0.85 and boss.velocity.y < 2.0:
			_spring_cd_boss = 0.25
			var bx: float = boss.velocity.x
			if absf(bx) < 3.0:
				bx = -signf(boss.global_position.x) * 6.0 if absf(boss.global_position.x) > 0.2 else 6.0
			boss.set_pinball_velocity(Vector3(bx, 14.0, 0.0))
			if audio_chime != null:
				audio_chime.play_bounce_boing()
			_pulse_spring_pad()


func _pulse_spring_pad() -> void:
	if spring_pad_mesh == null:
		return
	spring_pad_mesh.scale = Vector3(1.15, 0.55, 1.0)
	var tw := create_tween()
	tw.tween_property(spring_pad_mesh, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## ── 8. 顶棚 JACKPOT 金钟（基础 10 HP / 6s；双红靶全亮升倍 14 HP / 8s！）──
func _check_jackpot_bell() -> void:
	if boss != null and not boss.is_defeated and boss.state == BossPinballBeetle.BossState.PINBALL_FLIGHT and jackpot_cooldown_timer <= 0.0:
		var dist: float = (boss.get_hit_center() - JACKPOT_POS).length()
		if dist <= JACKPOT_RADIUS + BossPinballBeetle.PINBALL_RADIUS:
			trigger_boss_jackpot()


func trigger_boss_jackpot() -> bool:
	if jackpot_cooldown_timer > 0.0 or boss == null or boss.is_defeated:
		return false
	jackpot_cooldown_timer = JACKPOT_COOLDOWN
	jackpot_hit_count += 1
	var dmg: int = JACKPOT_DAMAGE_BOOSTED if jackpot_boosted else JACKPOT_DAMAGE_BASE
	var fever_dur: float = FEVER_DURATION_BOOSTED if jackpot_boosted else FEVER_DURATION_BASE
	var was_boosted: bool = jackpot_boosted
	jackpot_boosted = false
	last_jackpot_damage = dmg
	last_jackpot_fever_dur = fever_dur
	fever_timer = fever_dur

	boss.apply_damage_with_phase_lock(dmg, &"jackpot")
	player.normal_energy = player.max_normal_energy
	player.energy_exhausted = false
	player.gain_overcharge(1)
	if not boss.is_defeated and boss.state == BossPinballBeetle.BossState.PINBALL_FLIGHT:
		boss.set_pinball_velocity(Vector3(randf_range(-10.0, 10.0), -18.0, 0.0))
	if audio_chime != null:
		audio_chime.play_jackpot_chime()
	_on_hitstop(JACKPOT_HITSTOP)
	_on_camera_shake(0.45, 0.28)
	last_jackpot_particle_count = _spawn_jackpot_gold_flakes(JACKPOT_POS)
	if was_boosted:
		_show_toast("SUPER JACKPOT！！14 HP 巨伤 · 满蓝+1爆槽 · 8.0s 双倍狂热！", Color(1.0, 0.94, 0.34))
	else:
		_show_toast("JACKPOT！！10 HP 巨伤 · 满蓝+1爆槽 · 6.0s 撞柱双倍狂热！", Color(1.0, 0.90, 0.26))
	_refresh_meta_hud()
	return true


func _spawn_jackpot_gold_flakes(origin: Vector3) -> int:
	var count: int = JACKPOT_PARTICLE_CAP
	var flake_mesh := BoxMesh.new()
	flake_mesh.size = Vector3(0.24, 0.14, 0.05)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.88, 0.26, 0.95)
	for i in range(count):
		var flake := MeshInstance3D.new()
		flake.mesh = flake_mesh
		flake.set_surface_override_material(0, mat)
		add_child(flake)
		flake.global_position = origin + Vector3(0.0, 0.0, 0.4)
		var ang: float = (TAU * float(i) / float(count)) + randf_range(-0.15, 0.15)
		var dist: float = randf_range(2.2, 5.2)
		var target: Vector3 = origin + Vector3(cos(ang) * dist, sin(ang) * dist - 1.2, 0.4)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(flake, "global_position", target, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(flake, "rotation:z", randf_range(-6.0, 6.0), 0.65)
		tw.tween_property(flake, "scale", Vector3(0.15, 0.15, 0.15), 0.65)
		tw.chain().tween_callback(flake.queue_free)
	return count


## ── 9. 主角防卡死保底 ──
func _check_player_anti_stuck(delta: float) -> void:
	if not player.is_pinball_rally_active():
		_player_stuck_timer = 0.0
		_player_stuck_anchor = player.global_position
		return
	if player.global_position.distance_to(_player_stuck_anchor) < STUCK_DISP_LIMIT:
		_player_stuck_timer += delta
		if _player_stuck_timer >= STUCK_TIME_LIMIT:
			rescue_player_to_center()
	else:
		_player_stuck_timer = 0.0
		_player_stuck_anchor = player.global_position


func rescue_player_to_center() -> void:
	_player_stuck_timer = 0.0
	_player_stuck_anchor = player.global_position
	player_stuck_rescues += 1
	var to_center := Vector3(HALL_CENTER.x - player.global_position.x, HALL_CENTER.y - player.global_position.y, 0.0)
	if to_center.length_squared() < 0.04:
		to_center = Vector3(-1.0, 1.0, 0.0)
	player.velocity = to_center.normalized() * 18.0


## ── 脱战 & R 秒重打 ──
func _on_escape_zone_entered(body: Node3D) -> void:
	if body.is_in_group(&"player") and not player.is_pinball_rally_active():
		escape_reset()


func escape_reset() -> void:
	Engine.time_scale = 1.0
	_hitstop_active = false
	_clear_projectiles()
	player.reset_for_playground(Vector3(-7.6, 0.85, 0.0))
	if boss != null:
		boss.reset_to_full()
	bumper_hits_this_wave = 0
	jackpot_cooldown_timer = 0.0
	jackpot_boosted = false
	target_lit[0] = false
	target_lit[1] = false
	fever_timer = 0.0
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("已脱战回满血（D-32）· 已击败的 Boss 不会误复活", Color(0.64, 0.90, 0.98))


func full_retry_reset() -> void:
	Engine.time_scale = 1.0
	_hitstop_active = false
	_clear_projectiles()
	bumper_hits_this_wave = 0
	jackpot_cooldown_timer = 0.0
	jackpot_boosted = false
	last_jackpot_damage = 0
	last_jackpot_fever_dur = 0.0
	fever_timer = 0.0
	flipper_active_timer = 0.0
	flipper_slap_count = 0
	jackpot_hit_count = 0
	slingshot_hit_count = 0
	player_spring_hit_count = 0
	target_boost_triggers = 0
	target_lit[0] = false
	target_lit[1] = false
	_flipper_rest_player = 0.0
	_flipper_rest_boss = 0.0
	player.reset_for_playground(Vector3(-7.6, 0.85, 0.0))
	player.flipper_override_active = true
	boss.force_retry_reset()
	_refresh_player_hud()
	_refresh_boss_hud()
	_show_toast("已重打！60/60 HP 秒开（F5/F6 可随时对比手感）", Color(0.35, 0.96, 1.0))


func _clear_projectiles() -> void:
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		node.queue_free()


## ── 视觉、镜头与 HUD ──
func _setup_bumper_refs() -> void:
	if bumper_root == null:
		return
	_bumper_nodes.clear()
	_bumper_mats.clear()
	_bumper_player_cd.clear()
	_bumper_boss_cd.clear()
	for child in bumper_root.get_children():
		if child is Node3D:
			var n := child as Node3D
			_bumper_nodes.append(n)
			_bumper_player_cd.append(0.0)
			_bumper_boss_cd.append(0.0)
			var cap := n.get_node_or_null("Cap") as MeshInstance3D
			if cap != null:
				var m := cap.get_surface_override_material(0) as StandardMaterial3D
				if m != null:
					var dup := m.duplicate() as StandardMaterial3D
					cap.set_surface_override_material(0, dup)
					_bumper_mats.append(dup)


func _setup_jackpot_mats() -> void:
	if jackpot_bell != null:
		var body_mesh := jackpot_bell.get_node_or_null("BellBody") as MeshInstance3D
		if body_mesh != null:
			_jackpot_mat = body_mesh.get_surface_override_material(0) as StandardMaterial3D
	if jackpot_ring_mat_node != null:
		_jackpot_ring_mat = jackpot_ring_mat_node.get_surface_override_material(0) as StandardMaterial3D


func _update_camera(delta: float) -> void:
	var follow_x: float = clampf(player.global_position.x * 0.05, -CAM_FOLLOW_MAX, CAM_FOLLOW_MAX)
	var follow_y: float = clampf((player.global_position.y - 6.4) * 0.05, -CAM_FOLLOW_MAX, CAM_FOLLOW_MAX)
	var desired := CAM_BASE_POS + Vector3(follow_x, follow_y, 0.0)
	camera.position = camera.position.lerp(desired, minf(1.0, delta * 5.0))
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var falloff: float = _shake_timer / maxf(0.01, _shake_duration)
		camera.h_offset = randf_range(-1.0, 1.0) * _shake_strength * falloff
		camera.v_offset = randf_range(-1.0, 1.0) * _shake_strength * falloff
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0


func _update_visuals(delta: float) -> void:
	# 背景巨型古铜齿轮缓慢旋转
	for i in range(_gear_nodes.size()):
		_gear_nodes[i].rotation.z += _gear_speeds[i] * delta

	# 拨板挥拍旋转反馈
	var active_lift: float = 1.0 if flipper_active_timer > 0.0 else 0.0
	if flipper_l != null:
		flipper_l.rotation.z = lerp_angle(flipper_l.rotation.z, deg_to_rad(32.0 if active_lift > 0.5 else -18.0), minf(1.0, delta * 26.0))
	if flipper_r != null:
		flipper_r.rotation.z = lerp_angle(flipper_r.rotation.z, deg_to_rad(-32.0 if active_lift > 0.5 else 18.0), minf(1.0, delta * 26.0))

	# 狂热氛围与撞柱金光
	var in_fever: bool = fever_timer > 0.0
	for m in _bumper_mats:
		if in_fever:
			m.albedo_color = Color(1.0, 0.88, 0.24)
			m.emission = Color(1.0, 0.78, 0.16)
			m.emission_energy_multiplier = 2.6
		else:
			m.albedo_color = Color(0.86, 0.36, 0.18)
			m.emission = Color(0.95, 0.42, 0.16)
			m.emission_energy_multiplier = 0.72

	# 流动导向虚线灯带
	_guide_phase += delta * (7.5 if in_fever else 3.2)
	for i in range(_guide_dash_mats.size()):
		var wave: float = 0.45 + 0.55 * maxf(0.0, sin(_guide_phase - float(i) * 0.6))
		if in_fever:
			_guide_dash_mats[i].albedo_color = Color(1.0, 0.88, 0.26).lerp(Color(1.0, 0.56, 0.12), 1.0 - wave)
		else:
			_guide_dash_mats[i].albedo_color = Color(0.14, 0.38, 0.46).lerp(Color(0.38, 0.96, 1.0), wave)

	# 锻铁破甲灯靶亮灯更新
	for i in range(_target_bulb_mats.size()):
		var lit: bool = target_lit[i] or _target_flash_timer > 0.0
		for bmat in _target_bulb_mats[i]:
			if lit:
				bmat.albedo_color = Color(1.0, 0.94, 0.42)
				bmat.emission = Color(1.0, 0.84, 0.22)
				bmat.emission_energy_multiplier = 3.8 if _target_flash_timer > 0.0 else 2.6
			else:
				bmat.albedo_color = Color(0.45, 0.26, 0.18)
				bmat.emission = Color(0.85, 0.38, 0.14)
				bmat.emission_energy_multiplier = 0.45

	if hall_light != null:
		if in_fever:
			hall_light.light_color = hall_light.light_color.lerp(Color(1.0, 0.90, 0.56), minf(1.0, delta * 6.0))
			hall_light.light_energy = lerpf(hall_light.light_energy, 1.62, minf(1.0, delta * 6.0))
		else:
			hall_light.light_color = hall_light.light_color.lerp(_base_light_color, minf(1.0, delta * 4.0))
			hall_light.light_energy = lerpf(hall_light.light_energy, _base_light_energy, minf(1.0, delta * 4.0))

	# 大奖钟就绪/升倍/冷却指示
	if _jackpot_mat != null:
		if jackpot_cooldown_timer <= 0.0:
			var base_e: float = 2.9 if jackpot_boosted else 1.6
			_jackpot_mat.emission = Color(1.0, 0.94, 0.52) if jackpot_boosted else Color(1.0, 0.82, 0.22)
			_jackpot_mat.emission_energy_multiplier = base_e + 0.5 * sin(Time.get_ticks_msec() * 0.010)
		else:
			_jackpot_mat.emission_energy_multiplier = 0.22
	if _jackpot_ring_mat != null:
		_jackpot_ring_mat.albedo_color = Color(1.0, 0.98, 0.62, 0.96) if jackpot_boosted else Color(1.0, 0.90, 0.34, 0.92 if jackpot_cooldown_timer <= 0.0 else 0.18)


func _on_camera_shake(strength: float, duration: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = duration
	_shake_timer = maxf(_shake_timer, duration)


func _on_hitstop(duration: float) -> void:
	if _hitstop_active or player.has_swallowed_projectile or (boss != null and boss.is_tutorial_slowmo_active):
		return
	_hitstop_active = true
	Engine.time_scale = 0.08
	await get_tree().create_timer(duration, true, false, true).timeout
	_hitstop_active = false
	if not player.has_swallowed_projectile and (boss == null or not boss.is_tutorial_slowmo_active):
		Engine.time_scale = 1.0


func _on_respawn_flash() -> void:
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


func _build_hp_pips() -> void:
	for child in hp_row.get_children():
		if child is ColorRect:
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
	var oc_float: float = player.overcharge_energy / 100.0
	overcharge_text.text = "爆槽 %.1f / %d" % [oc_float, player.overcharge_max]
	if player.is_pinball_rally_active():
		state_label.text = "状态：双向弹球狂欢！（摇杆香蕉弧 · Y 拍板）"
	else:
		state_label.text = "状态：" + player.get_state_label_text()


func _refresh_boss_hud() -> void:
	if boss == null:
		return
	boss_hp_bar.max_value = boss.max_hp
	boss_hp_bar.value = boss.hp
	boss_hp_text.text = "%d / %d" % [boss.hp, boss.max_hp]
	if boss.is_defeated:
		boss_phase_label.text = "✓ 试航合格"
		boss_phase_label.add_theme_color_override("font_color", Color(0.98, 0.96, 0.80))
	elif boss.phase == 2:
		boss_phase_label.text = "P2 · 朱红✗加速"
		boss_phase_label.add_theme_color_override("font_color", Color(1.0, 0.38, 0.22))
	else:
		boss_phase_label.text = "P1 · 黄旗测航"
		boss_phase_label.add_theme_color_override("font_color", Color(0.96, 0.86, 0.44))
	_refresh_meta_hud()


func _refresh_meta_hud() -> void:
	if combo_label != null:
		combo_label.text = "连撞 %d / %d" % [bumper_hits_this_wave, BUMPER_WAVE_HIT_CAP]
	if target_label != null:
		var lit_count: int = (1 if target_lit[0] else 0) + (1 if target_lit[1] else 0)
		if jackpot_boosted:
			target_label.text = "灯靶 UP!"
			target_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.34))
		else:
			target_label.text = "灯靶 %d / 2" % lit_count
			target_label.add_theme_color_override("font_color", Color(1.0, 0.68, 0.30))
	if fever_label != null:
		if fever_timer > 0.0:
			fever_label.text = "狂热 %.1fs (×2伤)" % fever_timer
			fever_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.26))
		else:
			fever_label.text = "狂热 0.0s"
			fever_label.add_theme_color_override("font_color", Color(0.68, 0.76, 0.84))
	if jackpot_label != null:
		if jackpot_cooldown_timer > 0.0:
			jackpot_label.text = "金钟 %.1fs" % jackpot_cooldown_timer
			jackpot_label.add_theme_color_override("font_color", Color(0.74, 0.72, 0.64))
		elif jackpot_boosted:
			jackpot_label.text = "金钟 14伤/8s!"
			jackpot_label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.42))
		else:
			jackpot_label.text = "金钟 就绪!"
			jackpot_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.28))


func _show_toast(message: String, color: Color) -> void:
	if toast_label == null:
		return
	toast_label.text = message
	toast_label.add_theme_color_override("font_color", color)
	_toast_timer = 2.8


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
